class_name FallingWeather
extends Node3D
## What falls out of the sky round the camera (#387; docs/design/sky-and-weather.md, "What falls"): rain and snow, as much of each as
## the [Weather] says, with the one [Wind]. Near by each drop and flake is drawn, farther away sheets of them, and rain splashes
## on what it hits. Nothing falls under a roof, in a cave or below water: [OpenSky] knows where.
##
## The shaders move them by themselves; this only adds up how far they have fallen, so that nothing jumps when the wind changes.
## Something else that falls is an entry in [constant LOOKS], and in [constant Weather.FAIR] and [constant Weather.FALLS].

## The group of these nodes, for GraphicsApplier.
const GROUP := &"falling_weather"
const NEAR_SHADER := preload("res://scenes/env/falling.gdshader")
const FAR_SHADER := preload("res://scenes/env/falling_far.gdshader")
const SPLASH_SHADER := preload("res://scenes/env/splash.gdshader")
## The player's graphics setting "weather" -> how many there are at most of the drops or flakes near by, of the sheets farther away, and
## of the splashes.
const QUALITY := {
	"low": {"near": 3000, "far": 160, "splashes": 0},
	"medium": {"near": 9000, "far": 400, "splashes": 300},
	"high": {"near": 15000, "far": 700, "splashes": 600},
	"ultra": {"near": 24000, "far": 1100, "splashes": 1000},
}
## What each looks like. "falls" is how fast it comes down and how much faster half of it does, "drifts" how fast it goes with a wind
## of strength 1, all in m/s; "box" the metres round the camera in which it is, near by and farther away; "size" and "longer" how wide
## and long it is in metres, in a calm and what a storm adds to that; "thick" how opaque, near by and farther away; "cell" the size of the
## squares in a sheet that have one each, and "drop" how much of its square that takes; "shine" how much of the light it has.
const LOOKS := {
	"rain": {"falls": Vector2(8.5, 1.2), "drifts": 7.5, "box": [Vector3(18, 12, 18), Vector3(100, 32, 100)], "size": Vector2(0.003, 0.3),
			"longer": 0.15, "thick": Vector2(0.4, 0.22), "cell": Vector2(0.1, 0.9), "drop": Vector2(0.13, 0.34), "sways": 0.0, "shine": 1.15, "splashes": true},
	"snow": {"falls": Vector2(1.25, 1.35), "drifts": 7.0, "box": [Vector3(16, 10, 16), Vector3(80, 32, 80)], "size": Vector2(0.017, 0.0),
			"longer": 0.05, "thick": Vector2(0.95, 0.55), "cell": Vector2(0.17, 0.17), "drop": Vector2(0.13, 0.13), "sways": 0.22, "shine": 1.35, "splashes": false},
}
## In a stronger wind than this flakes are drawn out along their way.
const DRAWN_OUT := 0.6
## Metres after which the way it has fallen begins again: as often as the boxes of all fit in it.
const FAR := 14400.0
## The amount above which it is worth drawing.
const LEAST := 0.01

## A key of [constant QUALITY].
var quality := "medium":
	set(value):
		if value != quality:
			quality = value
			_make()
var weather: Weather
var wind: Wind
var sun_cycle: SunCycle
var water: WaterLevel
var open_sky := OpenSky.new()

## What falls -> its parts: "near", "far" and "splashes".
var _parts := {}
## What falls -> how far it has fallen, and the faster half of it.
var _fallen := {}
var _time := 0.0


func _init() -> void:
	name = "FallingWeather"
	add_to_group(GROUP)
	# After the camera, the wind and what lights the world.
	process_priority = 1002
	for what: String in LOOKS:
		_fallen[what] = [Vector3.ZERO, Vector3.ZERO]
	_make()


## Has it fall on [param terrain] and on the water of [param on_water], either of which may be null. [param who] is no roof.
func begin(terrain: Terrain3D, on_water: WaterLevel, who: CollisionObject3D) -> void:
	open_sky.terrain = terrain
	open_sky.water = on_water
	open_sky.exclude = [who.get_rid()]
	water = on_water


## The meshes that show [param what] falls.
func parts_of(what: String) -> Dictionary:
	return _parts[what]


func _physics_process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera != null and is_instance_valid(weather) and LOOKS.keys().any(func(what: String) -> bool: return weather.now[what] > 0.0):
		open_sky.look(get_world_3d().direct_space_state, camera.global_position)


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not is_instance_valid(weather) or camera == null:
		return
	_time = fposmod(_time + delta, 1000.0)
	var strength := wind.strength if is_instance_valid(wind) else 0.3
	var there := water.at(camera.global_position) if is_instance_valid(water) else null
	var under := there != null and camera.global_position.y < there.surface
	for what: String in LOOKS:
		var look: Dictionary = LOOKS[what]
		var drifts := Vector3(Wind.WAY.x, 0.0, Wind.WAY.y) * float(look.drifts) * strength
		var fallen: Array = _fallen[what]
		for i in 2:
			fallen[i] = (fallen[i] + (drifts + Vector3.DOWN * (look.falls.x + i * look.falls.y)) * delta).posmod(FAR)
		var amount: float = 0.0 if under else weather.now[what]
		var all: Dictionary = _parts[what]
		for part: MeshInstance3D in all.values():
			part.visible = amount > LEAST
		if amount <= LEAST:
			continue
		var way: Vector3 = drifts + Vector3.DOWN * (look.falls.x + 0.5 * look.falls.y)
		var light: Vector3 = _light() * float(look.shine)
		for part: String in all:
			_tell(all[part], "amount", amount)
			_tell(all[part], "light", light)
			_tell(all[part], "time", _time)
		_tell(all.near, "size", look.size + Vector2(0.0, look.longer * smoothstep(DRAWN_OUT, 1.0, strength)))
		for i in 2:
			var shown: MeshInstance3D = [all.near, all.far][i]
			_tell(shown, "way", way)
			_tell(shown, "fallen", fallen[0].posmodv(look.box[i]))
			_tell(shown, "fallen_fast", fallen[1].posmodv(look.box[i]))
		_tell(all.far, "blown", Vector2(fallen[0].x, fallen[0].z))


func _light() -> Vector3:
	if not is_instance_valid(sun_cycle):
		return Vector3.ONE * 0.7
	var light := sun_cycle.light_in_air()
	# At night one sees it only by the little light that it catches.
	light *= lerpf(2.4, 1.0, clampf(4.0 * light.get_luminance(), 0.0, 1.0))
	return Vector3(light.r, light.g, light.b)


func _make() -> void:
	for part in get_children():
		remove_child(part)
		part.queue_free()
	var most: Dictionary = QUALITY[quality]
	for what: String in LOOKS:
		var look: Dictionary = LOOKS[what]
		var all := {"near": _show(NEAR_SHADER, most.near), "far": _show(FAR_SHADER, most.far)}
		_tell(all.near, "box", look.box[0])
		_tell(all.near, "thick", look.thick.x)
		_tell(all.near, "sways", look.sways)
		_tell(all.far, "box", look.box[1])
		_tell(all.far, "thick", look.thick.y)
		_tell(all.far, "cell", look.cell)
		_tell(all.far, "drop", look.drop)
		if look.splashes and most.splashes > 0:
			all.splashes = _show(SPLASH_SHADER, most.splashes)
		_parts[what] = all


func _show(shader: Shader, count: int) -> MeshInstance3D:
	var shown := MeshInstance3D.new()
	shown.mesh = _mesh(count)
	var material := ShaderMaterial.new()
	material.shader = shader
	# Over the water and what else one sees through.
	material.render_priority = 30
	material.set_shader_parameter(&"tops", open_sky.picture)
	shown.material_override = material
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shown.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# It is wherever the camera is.
	shown.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	shown.visible = false
	add_child(shown)
	return shown


static func _tell(shown: MeshInstance3D, what: StringName, value: Variant) -> void:
	(shown.material_override as ShaderMaterial).set_shader_parameter(what, value)


## So many squares: in VERTEX the place of each in the box, 0 to 1, in UV its corner and in UV2 its chance.
static func _mesh(count: int) -> ArrayMesh:
	var random := RandomNumberGenerator.new()
	random.seed = 387
	var places := PackedVector3Array()
	var corners := PackedVector2Array()
	var chances := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in count:
		var place := Vector3(random.randf(), random.randf(), random.randf())
		var chance := Vector2((i + 0.5) / count, random.randf())
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			places.append(place)
			corners.append(corner)
			chances.append(chance)
		for corner: int in [0, 1, 2, 0, 2, 3]:
			indices.append(4 * i + corner)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = places
	arrays[Mesh.ARRAY_TEX_UV] = corners
	arrays[Mesh.ARRAY_TEX_UV2] = chances
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
