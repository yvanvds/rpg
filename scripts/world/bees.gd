class_name Bees
extends Node3D
## The bees of a hive (#498; docs/design/plots.md, "Bees"): they come out of a hole and go off to the flowers, come home again, and some hang before it, for they have only just learned where they live. They fly by day, and
## stay in at night and when it rains; and one hears them.
##
## It stands where the hole is, and its +Z is the way out. All of them are one mesh, and where each is is worked out by scenes/world/bees.gdshader, so they cost next to nothing.
##
## A town has many hives (#531), so none of them does anything by itself: [method go_round] goes past all of them, ten times in a second. One that is far off sleeps: it has no bees, no sound and nothing to do. And only the
## few that one hears best hum, together not much louder than one alone.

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
## It wakes so many metres before one could see them, and sleeps again when one is so many metres past where one saw them.
const WAKES := Vector2(1.5, 4.0)
## Seconds from one round past all hives to the next.
const ROUND := 0.1
const LOUD := -15.0
## Metres at which a hum is as loud as that.
const UNIT := 1.6
## At most so many hives hum at a time, and together they have at most so many times the power of the loudest of them: 3 is 5 dB, and what one hears at most in the museum.
const MOST_HUMS := 6
const TOGETHER := 3.0
## Seconds in which a hum comes and goes when others are nearer.
const FADES := 0.6
## Of a hive with something of its [member own]: how much sooner or later than others its bees go out and home, in light, and how much slower at most; which part of them is out at its quietest; and the seconds that its two tides take.
const APART := 0.06
const SLOWER := 1.2
const QUIET := 0.5
const TIDES := Vector2(61.0, 23.0)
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
## How many of them there are to go out, 0 to 1: one hive is stronger than the next.
@export var busy := 1.0
## Which way most of them go, in radians from the way out, and how wide they fan out, 1 for all ways before the hive.
@export var toward := 0.0
@export var fans := 1.0
## A number of chance above 0, up to 1, for one that stands among others: then it is busier at one time than at another, at other times than those. 0 for one that always does the same.
@export var own := 0.0

## How many of those that go out are out, 0 to 1.
var out := 0.0
var is_awake := false

var _mesh: MeshInstance3D
var _hum: AudioStreamPlayer3D
var _began := false
## How many are seen, 0 to 1; how much of its hum the others leave it; and that times the first is what one hears.
var _share := 0.0
var _leaves := 0.0

## Those in the world.
static var _hives: Array[Bees] = []
static var _last := 0
## What is alike is drawn from one mesh and one material: by how many there are, and by how they fly.
static var _meshes: Dictionary[int, ArrayMesh] = {}
static var _looks: Dictionary[Array, ShaderMaterial] = {}
static var _sound: AudioStreamWAV
## The task that works out the hum, or -1, and what it makes: only that task touches it until it is done.
static var _making := -1
static var _made := PackedByteArray()


func _enter_tree() -> void:
	if _hives.is_empty():
		get_tree().process_frame.connect(_on_frame)
	_hives.append(self)


func _exit_tree() -> void:
	_hives.erase(self)
	if _hives.is_empty():
		get_tree().process_frame.disconnect(_on_frame)


static func _on_frame() -> void:
	var now := Time.get_ticks_usec()
	var passed := (now - _last) / 1000000.0
	# The last one can have gone in this frame.
	if passed < ROUND or _hives.is_empty() or _hives[0].get_tree().paused:
		return
	_last = now
	var camera := _hives[0].get_viewport().get_camera_3d()
	if camera != null:
		go_round(camera.global_position, minf(passed, 0.5))


## Has all hives of the world do what they do in [param delta] seconds, with somebody at [param at] who sees and hears them.
static func go_round(at: Vector3, delta: float) -> void:
	var heard: Array[Bees] = []
	var powers: Dictionary[Bees, float] = {}
	for one in _hives:
		var away := one.global_position.distance_to(at)
		one._go_by(away, delta)
		var power := pow(one._share * heard_at(away), 2.0) if one.is_awake else 0.0
		if power > 0.0:
			heard.append(one)
			powers[one] = power
	heard.sort_custom(func(a: Bees, b: Bees) -> bool: return powers[a] > powers[b])
	heard.resize(mini(heard.size(), MOST_HUMS))
	var sum := 0.0
	for one in heard:
		sum += powers[one]
	var each := sqrt(minf(1.0, TOGETHER * powers[heard[0]] / sum)) if not heard.is_empty() else 0.0
	for one in _hives:
		if one.is_awake:
			one._hum_at(each if one in heard else 0.0, delta)


## How loud a hum is so many metres off, against what it is at [constant UNIT], as Godot has it.
static func heard_at(away: float) -> float:
	return minf(UNIT / maxf(away, 0.01), db_to_linear(3.0)) * maxf(1.0 - away / HEARD, 0.0)


func _go_by(away: float, delta: float) -> void:
	if is_awake != (away < SEEN + (WAKES.y if is_awake else WAKES.x)):
		is_awake = not is_awake
		if is_awake:
			_wake()
		else:
			_sleep()
	if not is_awake:
		return
	var wants := wish()
	out = move_toward(out, wants, delta / (TURNS * (1.0 + SLOWER * own))) if _began else wants
	_began = true
	_share = out * busy * _tide(Time.get_ticks_msec() / 1000.0)
	_mesh.visible = _share > 0.0
	_mesh.set_instance_shader_parameter(&"share", _share)


func _wake() -> void:
	_began = false
	if _mesh == null:
		_mesh = swarm()
		add_child(_mesh)


func _sleep() -> void:
	_share = 0.0
	_mesh.visible = false
	_hum_at(0.0, INF)


## Goes towards [param leaves] of its hum, 0 to 1.
func _hum_at(leaves: float, delta: float) -> void:
	_leaves = move_toward(_leaves, leaves, delta / FADES)
	var loud := _share * _leaves
	if loud <= 0.0:
		if _hum != null and _hum.playing:
			_hum.stop()
		return
	if _hum == null:
		_hum = AudioStreamPlayer3D.new()
		_hum.name = "Hum"
		_hum.stream = sound()
		_hum.bus = BUS
		_hum.unit_size = UNIT
		_hum.max_distance = HEARD
		# No two hives sing the same note.
		_hum.pitch_scale = 0.92 + 0.16 * fposmod(global_position.x * 0.37 + global_position.z * 0.61, 1.0)
		add_child(_hum)
	_hum.volume_db = LOUD + linear_to_db(maxf(loud, 0.001))
	if not _hum.playing:
		_hum.play(randf() * SECONDS)


## How many of them want to be out, 0 to 1.
func wish() -> float:
	var weather := get_tree().get_first_node_in_group(Weather.GROUP) as Weather
	var wet := 0.0
	if weather != null:
		for part in WET_FROM:
			wet = maxf(wet, weather.now[part])
	var later := APART * (2.0 * fposmod(own * 7.0, 1.0) - 1.0) if own > 0.0 else 0.0
	return smoothstep(LIGHT.x + later, LIGHT.y + later, SunCycle.shown_twilight) * (1.0 - smoothstep(0.0, TOO_WET, wet))


## Which part of them is out at [param time], in seconds: now more, now fewer.
func _tide(time: float) -> float:
	if own <= 0.0:
		return 1.0
	return lerpf(QUIET, 1.0, 0.5 + 0.3 * sin(TAU * (time / TIDES.x + own)) + 0.2 * sin(TAU * (time / TIDES.y + own * 5.0)))


## All of them, as they are drawn.
func swarm() -> MeshInstance3D:
	if not _meshes.has(count):
		_meshes[count] = _cards(count)
	if not _looks.has([reach, home]):
		var looks := ShaderMaterial.new()
		looks.shader = SHADER
		looks.set_shader_parameter(&"reach", reach)
		looks.set_shader_parameter(&"home", home)
		_looks[[reach, home]] = looks
	var all := MeshInstance3D.new()
	all.name = "All"
	all.mesh = _meshes[count]
	all.material_override = _looks[[reach, home]]
	all.custom_aabb = AABB(Vector3.ONE * -reach * 1.3, Vector3.ONE * reach * 2.6)
	all.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	all.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	all.visibility_range_end = SEEN
	all.set_instance_shader_parameter(&"ways", Vector3(own * 600.0, toward, fans))
	return all


## A card for each of [param count_], with two numbers of chance.
static func _cards(count_: int) -> ArrayMesh:
	var chance := RandomNumberGenerator.new()
	chance.seed = count_
	var points := PackedVector3Array()
	var uvs := PackedVector2Array()
	var lots := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in count_:
		var lot := Vector2((i + chance.randf()) / count_, chance.randf())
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
