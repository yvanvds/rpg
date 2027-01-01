class_name WarmHeap
extends Node3D
## What rises from a heap or a yard that is warmer than the air (#579; docs/design/plots.md, "The far end of the Row"): a midden that steams, and ground where horses stood all night. There is most of it early in the
## morning, and hardly any by noon; in the rain it is gone.
##
## All of it is one mesh of cards that the shader of the chimneys moves. Every few seconds it is worked out again how much there is, and from some way off none is drawn.

const SHADER := preload("res://scenes/world/chimney_smoke.gdshader")
## The hour at which there is most, and how many hours before and after it that falls off to what there always is.
const AT := 6.3
const LASTS := Vector2(4.5, 4.0)
const SEEN := 55.0
## Seconds from one time that it looks at the clock to the next.
const LOOKS := 2.0
## How it goes up (the shader says what each is).
const LOOK := {&"rises": 1.5, &"lasts": 7.0, &"grows": Vector2(0.16, 0.7), &"drifts": 0.9, &"thick": 0.3}
const WET_FROM: Array[String] = ["rain", "snow", "embers"]

## Metres that it comes from, over x and z.
@export var size := Vector2(2.0, 1.6)
## How high that is in the middle.
@export var high := 0.5
## How much of it there is at that hour, and how much at noon.
@export var most := 1.0
@export var always := 0.0
@export var wisps := 18
## The GameClock (or a stand-in with an "hour").
var clock: Node

var _mesh := MeshInstance3D.new()
var _until := 0.0

static var _noise: NoiseTexture2D


func _ready() -> void:
	if clock == null:
		clock = get_node_or_null(^"/root/GameClock")
	var look := ShaderMaterial.new()
	look.shader = SHADER
	look.set_shader_parameter(&"noise_texture", _billows())
	for part: StringName in LOOK:
		look.set_shader_parameter(part, LOOK[part])
	_mesh.mesh = _cards()
	_mesh.material_override = look
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_mesh.custom_aabb = AABB(Vector3(-size.x / 2.0 - 1.5, 0, -size.y / 2.0 - 1.5), Vector3(size.x + 3.0, high + 2.6, size.y + 3.0))
	_mesh.visibility_range_end = SEEN
	add_child(_mesh)
	_show()


func _process(delta: float) -> void:
	_until -= delta
	if _until <= 0.0:
		_until = LOOKS
		_show()


## How much there is of it at [param hour], 0 to 1, when it is dry.
func much_at(hour: float) -> float:
	var away := fposmod(hour - AT + 12.0, 24.0) - 12.0
	return lerpf(always, most, smoothstep(1.0, 0.0, absf(away) / (LASTS.x if away < 0.0 else LASTS.y)))


## How much one sees now.
func much() -> float:
	return much_at(float(clock.hour) if clock != null else 12.0) * (1.0 - _wet())


func _wet() -> float:
	var weather := get_tree().get_first_node_in_group(Weather.GROUP) as Weather
	var wet := 0.0
	if weather != null:
		for part in WET_FROM:
			wet = maxf(wet, weather.now[part])
	return clampf(wet * 2.0, 0.0, 1.0)


func _show() -> void:
	var now := much()
	_mesh.visible = now > 0.02
	_mesh.set_instance_shader_parameter(&"smokes", now)


## Each card with all four corners where it comes from: UV is its corner, and UV2 two chances.
func _cards() -> ArrayMesh:
	var chance := RandomNumberGenerator.new()
	chance.seed = hash(size)
	var at := PackedVector3Array()
	var corners := PackedVector2Array()
	var chances := PackedVector2Array()
	var of := PackedInt32Array()
	for i in wisps:
		var out := sqrt(chance.randf())
		var turn := chance.randf() * TAU
		var from := Vector3(cos(turn) * out * size.x / 2.0, high * (1.0 - out * out), sin(turn) * out * size.y / 2.0)
		var own := Vector2(chance.randf(), (i + 0.5) / wisps)
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			at.append(from)
			corners.append(corner)
			chances.append(own)
		for k: int in [0, 1, 2, 0, 2, 3]:
			of.append(i * 4 + k)
	var all := []
	all.resize(Mesh.ARRAY_MAX)
	all[Mesh.ARRAY_VERTEX] = at
	all[Mesh.ARRAY_TEX_UV] = corners
	all[Mesh.ARRAY_TEX_UV2] = chances
	all[Mesh.ARRAY_INDEX] = of
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, all)
	return mesh


static func _billows() -> NoiseTexture2D:
	if _noise == null:
		var noise := FastNoiseLite.new()
		noise.frequency = 0.02
		noise.fractal_octaves = 4
		_noise = NoiseTexture2D.new()
		_noise.width = 128
		_noise.height = 128
		_noise.seamless = true
		_noise.generate_mipmaps = true
		_noise.noise = noise
	return _noise
