class_name Bees
extends Node3D
## The bees of a hive (#498; docs/design/plots.md, "Bees"): they come out of a hole and go off to the flowers, come home again, and some hang before it, for they have only just learned where they live. They fly by day, and
## stay in at night and when it rains; and one hears them.
##
## It stands where the hole is, and its +Z is the way out. All of them are one mesh, and where each is is worked out by scenes/world/bees.gdshader, so they cost next to nothing.

const SHADER := preload("res://scenes/world/bees.gdshader")
## They come out when it is so light, and go in when it is this dark ([member SunCycle.shown_twilight]).
const LIGHT := Vector2(0.55, 0.85)
## So much rain and they are all at home.
const TOO_WET := 0.12
const WET_FROM: Array[String] = ["rain", "snow", "embers"]
## Seconds that it takes until all are out or home.
const TURNS := 7.0
## Metres up to which one sees and hears them.
const SEEN := 32.0
const HEARD := 13.0
const LOUD := -15.0
## The bus of the sounds of the world (default_bus_layout.tres).
const BUS := &"World"
## The hum: how long until it begins again, and the wings that it is made of, in beats per second.
const RATE := 22050
const SECONDS := 2
const WINGS: Array[float] = [203.0, 217.5, 226.0, 238.5, 251.0]

@export var count := 34
## How far they go, and where they come home to, seen from the hole.
@export var reach := 5.0
@export var home := Vector3.ZERO

## How many of them are out, 0 to 1.
var out := 0.0

var _mesh: MeshInstance3D
var _hum: AudioStreamPlayer3D
var _began := false

static var _sound: AudioStreamWAV
## The task that works out the hum, or -1, and what it makes: only that task touches it until it is done.
static var _making := -1
static var _made := PackedByteArray()


func _ready() -> void:
	_mesh = swarm()
	add_child(_mesh)
	_hum = AudioStreamPlayer3D.new()
	_hum.name = "Hum"
	_hum.stream = sound()
	_hum.bus = BUS
	_hum.unit_size = 1.6
	_hum.max_distance = HEARD
	_hum.volume_db = LOUD
	# No two hives sing the same note.
	_hum.pitch_scale = 0.92 + 0.16 * fposmod(global_position.x * 0.37 + global_position.z * 0.61, 1.0)
	add_child(_hum)


## How many of them want to be out, 0 to 1.
func wish() -> float:
	var weather := get_tree().get_first_node_in_group(Weather.GROUP) as Weather
	var wet := 0.0
	if weather != null:
		for part in WET_FROM:
			wet = maxf(wet, weather.now[part])
	return smoothstep(LIGHT.x, LIGHT.y, SunCycle.shown_twilight) * (1.0 - smoothstep(0.0, TOO_WET, wet))


func _process(delta: float) -> void:
	out = move_toward(out, wish(), delta / TURNS) if _began else wish()
	_began = true
	_mesh.visible = out > 0.0
	_mesh.set_instance_shader_parameter(&"share", out)
	if out > 0.0 and not _hum.playing:
		_hum.play(randf() * SECONDS)
	elif out <= 0.0 and _hum.playing:
		_hum.stop()
	_hum.volume_db = LOUD + linear_to_db(maxf(out, 0.001))


## All of them, as they are drawn.
func swarm() -> MeshInstance3D:
	var all := MeshInstance3D.new()
	all.name = "All"
	all.mesh = _cards()
	var looks := ShaderMaterial.new()
	looks.shader = SHADER
	looks.set_shader_parameter(&"reach", reach)
	looks.set_shader_parameter(&"home", home)
	all.material_override = looks
	all.custom_aabb = AABB(Vector3.ONE * -reach * 1.3, Vector3.ONE * reach * 2.6)
	all.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	all.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	all.visibility_range_end = SEEN
	return all


## A card for each, with two numbers of chance.
func _cards() -> ArrayMesh:
	var chance := RandomNumberGenerator.new()
	chance.seed = count
	var points := PackedVector3Array()
	var uvs := PackedVector2Array()
	var lots := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in count:
		var lot := Vector2((i + chance.randf()) / count, chance.randf())
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			points.append(Vector3.ZERO)
			uvs.append(corner)
			lots.append(lot)
		for k: int in [0, 1, 2, 0, 2, 3]:
			indices.append(i * 4 + k)
	var all := []
	all.resize(Mesh.ARRAY_MAX)
	all[Mesh.ARRAY_VERTEX] = points
	all[Mesh.ARRAY_TEX_UV] = uvs
	all[Mesh.ARRAY_TEX_UV2] = lots
	all[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, all)
	return mesh


## Has another thread work out the hum, which takes 0.1 s, so that nobody waits for it at the first hive (#529). [Towns] asks for it when the world is opened.
static func prepare() -> void:
	if _making < 0 and _sound == null:
		_making = WorkerThreadPool.add_task(_make_hum, false, "the hum of the bees")


## Whether the hum is there, so that [method sound] doesn't take a moment.
static func is_prepared() -> bool:
	return _sound != null if _making < 0 else WorkerThreadPool.is_task_completed(_making)


## The hum of a hive, that goes on and on.
static func sound() -> AudioStreamWAV:
	prepare()
	if _making >= 0:
		WorkerThreadPool.wait_for_task_completion(_making)
		_making = -1
		_sound = AudioStreamWAV.new()
		_sound.format = AudioStreamWAV.FORMAT_16_BITS
		_sound.mix_rate = RATE
		_sound.data = _made
		_sound.loop_mode = AudioStreamWAV.LOOP_FORWARD
		_sound.loop_end = RATE * SECONDS
		_made = PackedByteArray()
	return _sound


## On another thread, so it only fills bytes. A few pairs of wings, each louder and softer as it comes and goes. Whatever is in it goes round a whole number of times, so that one doesn't hear where it begins.
static func _make_hum() -> void:
	var length := RATE * SECONDS
	var data := PackedByteArray()
	data.resize(length * 2)
	for i in length:
		var t := float(i) / RATE
		var sum := 0.0
		for k in WINGS.size():
			var beat := TAU * WINGS[k] * t + 1.6 * sin(TAU * (0.5 + 0.5 * (k % 3)) * t + k)
			sum += (sin(beat) + 0.55 * sin(2.0 * beat + k) + 0.3 * sin(3.0 * beat) + 0.14 * sin(5.0 * beat)) * (0.6 + 0.4 * sin(TAU * (0.5 * (k + 1)) * t + 1.7 * k))
		data.encode_s16(i * 2, int(clampf(sum / 6.0, -1.0, 1.0) * 30000.0))
	_made = data
