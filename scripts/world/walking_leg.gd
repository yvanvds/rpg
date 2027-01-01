class_name WalkingLeg
extends Node3D
## The one leg of the Punctual that does something (#501; docs/design/plots.md, "The Punctual"). Now and then the boiler lets off steam, and mostly that is all. But sometimes the leg comes up after that, slowly, because it
## is heavy; it stretches, shakes its foot, and stamps.
##
## It stands at its hip, +X out from the hull, and has a "Thigh", a "Shin" on that, and a "Foot" on that. Each has a body of its own, so one walks into it and can stand on its foot; and because what moves could push
## somebody through the ground, it doesn't begin while there is somebody near ([method is_free]), and stops where it is when somebody comes.

## What it does, one after the other: seconds, and where its foot goes from where it stands (out, up), with how it gets there.
const SOFT := 0
const FALLS := 1
const MOVES := [
	# It lets off steam, and puts its weight on the others.
	[2.3, Vector2(0.0, 0.0), SOFT],
	[0.5, Vector2(-0.05, 0.03), SOFT],
	[2.4, Vector2(-0.2, 0.85), SOFT],
	[0.5, Vector2(-0.2, 0.82), SOFT],
	[1.9, Vector2(1.15, 1.35), SOFT],
	[1.5, Vector2(1.2, 1.3), SOFT],
	[1.8, Vector2(0.0, 0.95), SOFT],
	[0.45, Vector2(0.0, 1.0), SOFT],
	[0.3, Vector2(0.0, 0.0), FALLS],
	# It thinks about that, and does it again, less.
	[1.5, Vector2(0.0, 0.0), SOFT],
	[0.8, Vector2(0.03, 0.3), SOFT],
	[0.19, Vector2(0.0, 0.0), FALLS],
]
## Its steps in [constant MOVES] at whose end the foot comes down.
const STAMPS := [8, 11]
## The step in which it shakes its foot.
const SHAKES := 5
## Seconds from one time that it lets off steam to the next, and how often that is all.
const RESTS := Vector2(55.0, 130.0)
const ONLY_STEAM := Vector2i(1, 3)
## How high its ankle is over its sole, and how wide the foot is.
const ANKLE := 0.42
const FOOT := 0.72
## Metres from where its foot is or goes within which nobody may be.
const ROOM := 1.45
const HEARD := 90.0
const RATE := 22050
const STEAM := preload("res://scenes/world/steam_burst.gdshader")

## How long its two halves are, and where its ankle is when it stands: (out, up) from the hip.
@export var upper := 2.0
@export var lower := 2.4
@export var rest := Vector2(0.5, -3.6)
## Where the steam comes out of the boiler, seen from the hip.
@export var valve := Vector3(-3.0, 3.0, 1.0)

var _thigh: Node3D
var _shin: Node3D
var _foot: Node3D
var _until := 0.0
var _only_steam := 1
## Which of [constant MOVES] it is in, or -1, and seconds since that began.
var _step := -1
var _gone := 0.0
var _from := Vector2.ZERO
var _off := Vector2.ZERO
var _clouds: Dictionary[StringName, MeshInstance3D] = {}
var _since: Dictionary[StringName, float] = {}
var _voices: Dictionary[StringName, AudioStreamPlayer3D] = {}
var _chance := RandomNumberGenerator.new()

static var _sounds: Dictionary[StringName, AudioStreamWAV] = {}
static var _making := -1


## How far the thigh and the shin are turned out, of a leg whose ankle is at [param ankle], (out, up) from its hip. The knee goes out.
static func bent(ankle: Vector2, long: float, longer: float) -> Vector2:
	var away := clampf(ankle.length(), absf(long - longer) + 0.01, long + longer - 0.01)
	var thigh := atan2(ankle.x, -ankle.y) + acos(clampf((long * long + away * away - longer * longer) / (2.0 * long * away), -1.0, 1.0))
	var knee := Vector2(sin(thigh), -cos(thigh)) * long
	var down := ankle.normalized() * away - knee
	return Vector2(thigh, atan2(down.x, -down.y))


func _ready() -> void:
	_thigh = get_node(^"Thigh")
	_shin = _thigh.get_node(^"Shin")
	_foot = _shin.get_node(^"Foot")
	_chance.randomize()
	_until = _chance.randf_range(12.0, RESTS.y)
	_only_steam = _chance.randi_range(ONLY_STEAM.x - 1, ONLY_STEAM.y)
	_solid(_thigh, Vector3(0, -upper / 2.0, 0), Vector3(0.5, upper, 0.5))
	_solid(_shin, Vector3(0, -lower / 2.0 - 0.05, 0), Vector3(0.44, lower - 0.3, 0.44))
	var foot := CylinderShape3D.new()
	foot.radius = FOOT - 0.06
	foot.height = 0.24
	_body(_foot, Vector3(0, 0.12 - ANKLE, 0), foot)
	_cloud(&"Valve", self, valve, Vector3(0.25, 1.0, 0.1), 22, 0.35, {})
	_cloud(&"Knee", _shin, Vector3(0.0, 0.0, 0.4), Vector3(0.5, 0.25, 1.0), 9, 0.4, {"blows": 0.7, "stays": 1.9, "goes": 1.3, "rises": 1.1, "grows": 0.55})
	_cloud(&"Mud", _foot, Vector3(0, 0.1 - ANKLE, 0), Vector3.ZERO, 20, 0.0, {"blows": 0.08, "stays": 1.7, "goes": 1.3, "rises": 0.35, "grows": 0.6, "strong": 0.42, "colour": Color(0.42, 0.36, 0.27), "at_night": Color(0.05, 0.05, 0.05)})
	_prepare()
	_pose()
	set_physics_process(true)


static func _body(on: Node3D, at: Vector3, shape: Shape3D) -> void:
	var body := AnimatableBody3D.new()
	body.name = "Solid"
	# It goes where its bone goes; there is nobody near when it does.
	body.sync_to_physics = false
	var one := CollisionShape3D.new()
	one.shape = shape
	one.position = at
	body.add_child(one)
	on.add_child(body)


static func _solid(on: Node3D, at: Vector3, size: Vector3) -> void:
	var box := BoxShape3D.new()
	box.size = size
	_body(on, at, box)


func _physics_process(delta: float) -> void:
	for id in _clouds:
		if _since[id] < 30.0:
			_since[id] += delta
			_clouds[id].set_instance_shader_parameter(&"since", _since[id])
			_clouds[id].visible = _since[id] < 8.0
	if _step < 0:
		_until -= delta
		if _until <= 0.0:
			_until = _chance.randf_range(RESTS.x, RESTS.y)
			if _only_steam > 0 or not is_free():
				_only_steam -= 1
				let_off()
			else:
				_only_steam = _chance.randi_range(ONLY_STEAM.x, ONLY_STEAM.y)
				stretch()
		return
	# It waits for who is there: in the air as well, for that is where it then is.
	if not is_free():
		return
	_gone += delta
	var long: float = MOVES[_step][0]
	var to: Vector2 = MOVES[_step][1]
	var t := clampf(_gone / long, 0.0, 1.0)
	_off = _from.lerp(to, t * t if MOVES[_step][2] == FALLS else t * t * (3.0 - 2.0 * t))
	if _gone < long:
		_pose()
		return
	if _step in STAMPS:
		_blow(&"Mud")
		_blow(&"Knee")
		_say(&"thud", 0.0 if _step == STAMPS[0] else -6.0)
	_gone -= long
	_from = to
	_off = to
	_step += 1
	if _step == 2:
		_say(&"creak", 0.0)
		_blow(&"Knee")
	elif _step == 4:
		_say(&"creak", -4.0)
	if _step >= MOVES.size():
		_step = -1
		_off = Vector2.ZERO
	_pose()


## The boiler lets off steam.
func let_off() -> void:
	_blow(&"Valve")
	_say(&"hiss", 0.0)


## It comes up, stretches, and stamps; not when it is at that.
func stretch() -> void:
	if _step >= 0:
		return
	let_off()
	_step = 0
	_gone = 0.0
	_from = Vector2.ZERO


func is_moving() -> bool:
	return _step >= 0


## The middle of its sole, in the world.
func sole() -> Vector3:
	return _foot.global_position - Vector3.UP * ANKLE


## Whether nobody is where its foot is, was or goes to. Who is on the deck isn't near it.
func is_free() -> bool:
	var space := get_world_3d().direct_space_state
	var ground := rest.y - ANKLE
	var box := BoxShape3D.new()
	box.size = Vector3(1.4 + 2.0 * ROOM, -ground - 0.5 + 0.8, 2.0 * ROOM)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = global_transform.orthonormalized() * Transform3D(Basis.IDENTITY, Vector3(rest.x + 0.5, ground - 0.8 + box.size.y / 2.0, 0.0))
	# The ground and the boat are in it as well, and their pieces count one by one.
	var others: Array[RID] = []
	for i in 8:
		query.exclude = others
		var found := space.intersect_shape(query, 32)
		for one in found:
			if one.collider is CharacterBody3D:
				return false
			if one.rid not in others:
				others.append(one.rid)
		if found.size() < 32:
			break
	return true


func _pose() -> void:
	var turns := bent(rest + _off, upper, lower)
	_thigh.rotation.z = turns.x
	_shin.rotation.z = turns.y - turns.x
	var shakes := 0.0
	if _step == SHAKES:
		shakes = 0.24 * sin(_gone * 13.0) * sin(PI * clampf(_gone / float(MOVES[SHAKES][0]), 0.0, 1.0))
	# What hangs on it, hangs: but a little with the shin.
	_foot.rotation.z = -turns.y + shakes + 0.25 * clampf(_off.y, 0.0, 1.0) * (turns.y - bent(rest, upper, lower).y)
	_foot.rotation.x = shakes * 0.6 + 0.16 * clampf(_off.y, 0.0, 1.0)


# -- What one sees and hears of it -----------------------------------------------------------------

func _blow(id: StringName) -> void:
	_since[id] = 0.0


## Puffs that come out at [param at] and go [param way], or to all sides of it when that is nothing.
func _cloud(id: StringName, on: Node3D, at: Vector3, way: Vector3, count: int, wild: float, how: Dictionary) -> void:
	var made := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var places := PackedVector3Array()
	var ways := PackedVector3Array()
	var uvs := PackedVector2Array()
	var chances := PackedVector2Array()
	var corners := PackedInt32Array()
	for i in count:
		var chance := _chance.randf()
		var goes := way.normalized() + Vector3(_chance.randfn(0.0, wild), _chance.randfn(0.0, wild), _chance.randfn(0.0, wild))
		var from := Vector3.ZERO
		if way == Vector3.ZERO:
			var turn := TAU * (i + _chance.randf()) / count
			goes = Vector3(cos(turn), 0.12, sin(turn))
			from = Vector3(cos(turn), 0, sin(turn)) * FOOT * 0.8
		for k in 4:
			places.append(from)
			ways.append(goes.normalized())
			uvs.append(Vector2(-1.0 if k in [0, 3] else 1.0, -1.0 if k < 2 else 1.0))
			chances.append(Vector2((i + _chance.randf()) / count, chance))
		for k: int in [0, 1, 2, 0, 2, 3]:
			corners.append(i * 4 + k)
	arrays[Mesh.ARRAY_VERTEX] = places
	arrays[Mesh.ARRAY_NORMAL] = ways
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = chances
	arrays[Mesh.ARRAY_INDEX] = corners
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := ShaderMaterial.new()
	material.shader = STEAM
	material.set_shader_parameter(&"noise_texture", _billows())
	for key: String in how:
		material.set_shader_parameter(key, how[key])
	made.surface_set_material(0, material)
	var node := MeshInstance3D.new()
	node.name = id
	node.mesh = made
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.custom_aabb = AABB(Vector3(-5, -3, -5), Vector3(10, 10, 10))
	node.visible = false
	on.add_child(node)
	_clouds[id] = node
	_since[id] = 1000.0


static var _noise: NoiseTexture2D


static func _billows() -> NoiseTexture2D:
	if _noise == null:
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.02
		noise.fractal_octaves = 4
		_noise = NoiseTexture2D.new()
		_noise.width = 256
		_noise.height = 256
		_noise.seamless = true
		_noise.generate_mipmaps = true
		_noise.noise = noise
	return _noise


func _say(id: StringName, louder: float) -> void:
	var sound := _sound(id)
	if sound == null:
		return
	if not _voices.has(id):
		var voice := AudioStreamPlayer3D.new()
		voice.name = String(id).capitalize()
		voice.stream = sound
		voice.bus = Bees.BUS
		voice.unit_size = 9.0
		voice.max_distance = HEARD
		voice.position = valve if id == &"hiss" else Vector3(rest.x, rest.y * (1.0 if id == &"thud" else 0.4), 0.0)
		add_child(voice)
		_voices[id] = voice
	_voices[id].volume_db = louder - (7.0 if id == &"hiss" else 3.0)
	_voices[id].pitch_scale = _chance.randf_range(0.93, 1.06)
	_voices[id].play()


## Its sounds are worked out once, on another thread, when the first of them comes into the world.
static func _prepare() -> void:
	if _making < 0 and _sounds.is_empty():
		_making = WorkerThreadPool.add_task(_make_sounds)


static func _sound(id: StringName) -> AudioStreamWAV:
	_prepare()
	if _making >= 0:
		WorkerThreadPool.wait_for_task_completion(_making)
		_making = -1
	return _sounds.get(id)


static func _make_sounds() -> void:
	var chance := RandomNumberGenerator.new()
	chance.seed = 501
	# Steam: what is hoarse, and begins sooner than it ends.
	var low := 0.0
	var was := 0.0
	_sounds[&"hiss"] = _wave(2.9, func(t: float) -> float:
		var noise := chance.randf_range(-1.0, 1.0)
		low = lerpf(low, noise, 0.55)
		var high := low - was
		was = lerpf(was, low, 0.2)
		return high * 0.62 * smoothstep(0.0, 0.12, t) * (exp(-1.1 * t) + 0.1) * (1.0 - smoothstep(2.3, 2.9, t)) * (1.0 + 0.2 * sin(TAU * 17.0 * t)))
	# A foot as large as a barrel: low, and then whatever hangs on the leg.
	var dull := 0.0
	_sounds[&"thud"] = _wave(1.5, func(t: float) -> float:
		dull = lerpf(dull, chance.randf_range(-1.0, 1.0), 0.07)
		var beat := sin(TAU * (34.0 * t + 1.5 * (1.0 - exp(-22.0 * t)))) * exp(-6.5 * t)
		var rings := (sin(TAU * 311.0 * t) + 0.6 * sin(TAU * 523.7 * t) + 0.4 * sin(TAU * 847.0 * t)) * exp(-7.0 * t) * 0.06
		return 0.85 * beat + 1.6 * dull * exp(-9.0 * t) + rings)
	# Iron that has stood in the rain for three years.
	_sounds[&"creak"] = _wave(1.9, func(t: float) -> float:
		var pitch := 128.0 + 42.0 * sin(2.1 * t) + 16.0 * sin(7.0 * t)
		var tooth := fposmod(pitch * t, 1.0)
		var slips := 0.5 + 0.5 * sin(TAU * 6.3 * t + 2.0 * sin(3.0 * t))
		return (exp(-9.0 * tooth) - 0.11) * 0.34 * slips * smoothstep(0.0, 0.2, t) * (1.0 - smoothstep(1.3, 1.9, t)))


static func _wave(seconds: float, at: Callable) -> AudioStreamWAV:
	var count := roundi(seconds * RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		data.encode_s16(i * 2, int(clampf(at.call(float(i) / RATE), -1.0, 1.0) * 30000.0))
	var made := AudioStreamWAV.new()
	made.format = AudioStreamWAV.FORMAT_16_BITS
	made.mix_rate = RATE
	made.data = data
	return made
