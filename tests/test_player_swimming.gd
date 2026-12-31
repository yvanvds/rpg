extends GutTest
## The player in the water (#295), with physics stepping: a lake whose bed goes down from a
## beach to 5 m, and a river of 2 m deep beside it, made here. They wade, swim, dive, come up
## and come ashore; nothing jumps; the body stays out of the bed and the camera out of the
## surface; the river carries them; a weapon is away meanwhile, and a lantern out. The walk on the continent
## does it on Terrain3D's ground (tests/assets/test_world_walk.gd).

const PLAYER := preload("res://scenes/player/player.tscn")
const ACTIONS: Array[StringName] = [&"move_forward", &"move_back", &"move_left", &"move_right", &"sprint", &"jump", &"dive"]
const RIVER_X := 100.0
const BOTTOM := -5.0
## The game runs so many times as fast, in steps as long as they always are.
const FAST := 5
## Microseconds that a frame waits where there have to be more of them than steps. Without a
## window it is 6900 by itself, which is less than half as many frames as steps here.
const SHORT_WAIT := 500
## The same as on a slow or busy machine: about six steps in a frame.
const LONG_WAIT := 20000
## Seconds of the game in which the camera has to be through the surface and settled. Coming up
## takes it 2.0 to 2.6 (#357).
const MOST_SEC := 10.0


class Pool:
	extends WaterLevel

	## How high waves go over it, all of it at once, in metres.
	var heave := 0.0

	## Beach at z > 0, and from there down, 1 in 4. The river has steep banks.
	static func bed(x: float, z: float) -> float:
		if x > 50.0:
			return -2.0 if absf(x - RIVER_X) < 10.0 else 1.0
		return clampf(z * 0.25 + 0.5, BOTTOM, 1.0)

	func ground_at(place: Vector3) -> float:
		return bed(place.x, place.z)

	func at(place: Vector3) -> Water:
		var found := super(place)
		if found != null:
			found.surface += heave * sin(time * 2.0)
		return found


## Has its turn after every other node of a frame: what one finds then is what is drawn.
class LastOfFrame:
	extends Node
	signal processed

	func _init() -> void:
		process_priority = 1000

	func _process(_delta: float) -> void:
		processed.emit()


var _player: Player
var _water: Pool


var _ticks := Engine.physics_ticks_per_second
var _max_fps := Engine.max_fps
var _wait := OS.low_processor_usage_mode_sleep_usec


func before_all() -> void:
	_run_at(FAST)
	Engine.max_fps = 0


func after_all() -> void:
	_run_at(1)
	Engine.max_fps = _max_fps


func before_each() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var corners := PackedVector3Array()
	for part: Array in [[-40.0, 40.0], [60.0, 90.0], [90.0, 110.0], [110.0, 140.0]]:
		for z in range(-100, 100, 2):
			var a := Vector3(part[0], Pool.bed((part[0] + part[1]) / 2, z), z)
			var b := Vector3(part[1], a.y, z)
			var c := Vector3(part[1], Pool.bed((part[0] + part[1]) / 2, z + 2), z + 2)
			var d := Vector3(part[0], c.y, z + 2)
			corners.append_array([a, b, c, a, c, d])
	shape.shape = ConcavePolygonShape3D.new()
	(shape.shape as ConcavePolygonShape3D).set_faces(corners)
	(shape.shape as ConcavePolygonShape3D).backface_collision = true
	ground.add_child(shape)
	add_child_autofree(ground)
	_water = Pool.new()
	add_child_autofree(_water)
	_add(Rect2(-40, -100, 80, 200), Vector2.ZERO)
	_add(Rect2(90, -100, 20, 200), Vector2(0, 1.0))
	_player = PLAYER.instantiate()
	_player.capture_mouse = false
	_player.position = Vector3(0, 1.0, 4)
	add_child_autofree(_player)
	_player.water = _water


func after_each() -> void:
	for action in ACTIONS:
		Input.action_release(action)
	OS.low_processor_usage_mode_sleep_usec = _wait
	_run_at(FAST)
	get_node("/root/GameSettings").reset()


## Runs the game [param times] as fast, in steps as long as they always are.
func _run_at(times: int) -> void:
	Engine.physics_ticks_per_second = _ticks * times
	Engine.time_scale = times


func _add(over: Rect2, flow: Vector2) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3(over.size.x, 0, 0), Vector3(over.size.x, 0, over.size.y), Vector3(0, 0, over.size.y)])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([flow, flow, flow, flow])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	_water.add_mesh(Vector3(over.position.x, 0, over.position.y), AABB(Vector3.ZERO, Vector3(over.size.x, 0, over.size.y)), arrays)


func _hold(actions: Array) -> void:
	for action in ACTIONS:
		if action in actions:
			Input.action_press(action)
		else:
			Input.action_release(action)


## Steps until [param done], for [param most] ticks. Returns whether it was.
func _until(done: Callable, most: int) -> bool:
	for tick in most:
		if done.call():
			return true
		await get_tree().physics_frame
	return done.call()


func _put(at: Vector3, ticks := 60) -> void:
	_player.global_position = at
	_player.velocity = Vector3.ZERO
	await wait_physics_frames(ticks)


## Goes on for [param ticks] physics steps, and until the frame they end in is done. The camera is
## put in its place once in a frame, and where drawn frames take long all those steps are in one:
## before its end the camera still is where the frame before showed it (#354).
func _until_drawn(frame: LastOfFrame, ticks: int) -> void:
	await wait_physics_frames(ticks)
	await frame.processed


func _lift() -> float:
	return (_player.get_node(^"%Visual") as Node3D).position.y


## How many physics steps long this frame is, and at least one: the camera is put in its place once
## in a frame, however many steps it has (#354).
func _steps_in_frame() -> float:
	return maxf(get_process_delta_time() * _ticks, 1.0)


## Where a bone is now, in the world.
func _joint(bone: StringName) -> Vector3:
	var skeleton: Skeleton3D = _player.get_model().find_children("*", "Skeleton3D", true, false)[0]
	return (skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone))).origin


func test_wading_gets_slower_and_becomes_swimming_and_back_without_a_jump() -> void:
	_hold([&"move_forward"])
	await wait_physics_frames(20)
	var on_land := -_player.velocity.z
	var knee := NAN
	var changes := 0
	var was := false
	# So that the body is measured once for each step of the player.
	_player._animation_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	var began := NAN
	var ended := NAN
	var last_y := _player.global_position.y
	var last_hips := NAN
	var most_y := 0.0
	var most_hips := 0.0
	var turned := false
	for tick in 3000:
		await get_tree().physics_frame
		var at := _player.global_position
		if is_nan(knee) and at.y < -0.6:
			knee = -_player.velocity.z
		if _player.swimming != was:
			was = _player.swimming
			changes += 1
			if was:
				began = -at.y
			else:
				ended = -at.y
		most_y = maxf(most_y, absf(at.y - last_y))
		last_y = at.y
		var hips := _joint(&"Hips").y
		if is_finite(last_hips):
			most_hips = maxf(most_hips, absf(hips - last_hips))
		last_hips = hips
		if not turned and at.z < -14.0:
			turned = true
			assert_almost_eq(at.y, -_player.get_float_depth(), 0.03, "it floats at one depth")
			assert_almost_eq(-_player.velocity.z, _player.swim_speed, 0.05)
			assert_eq(_player.current_animation, &"swim")
			_hold([&"move_back"])
		if turned and at.z > 3.0:
			break
	assert_eq(changes, 2, "in once and out once")
	assert_almost_eq(on_land, _player.walk_speed, 0.05)
	assert_lt(knee, on_land * 0.95, "slower in the water")
	assert_almost_eq(began, _player.get_float_depth(), 0.05, "to the chest")
	assert_between(began - ended, 0.15, 0.4, "a margin between the two")
	assert_lt(most_y, 0.03, "metres in a step: no jump")
	assert_lt(most_hips, 0.07, "nor of the body")
	assert_false(_player.swimming)
	await wait_physics_frames(30)
	assert_almost_eq(_lift(), 0.0, 0.0001)
	assert_eq(_player.motion_mode, CharacterBody3D.MOTION_MODE_GROUNDED)


## How wet the player's [param mesh] is at [param height] metres above the soles, as its shader is told.
func _wet_at(mesh: String, height: float) -> float:
	var part: MeshInstance3D = _player.get_model().find_children(mesh, "MeshInstance3D", true, false)[0]
	var lines: Variant = part.get_instance_shader_parameter(CharacterWetness.LINES_PARAMETER)
	var amounts: Variant = part.get_instance_shader_parameter(CharacterWetness.AMOUNTS_PARAMETER)
	for i in 4:
		if lines != null and height <= lines[i]:
			return amounts[i]
	return 0.0


## Out of the water skin and clothes are wet, and the skin dries in about a minute; a new look doesn't dry it (#301, #361).
func test_a_swimmer_comes_out_wet_and_dries() -> void:
	const PARTS: Array[String] = ["Body", "Gear_under_bottom"]
	var dries: float = CharacterWetness.MATERIALS[CharacterWetness.SKIN].dries
	assert_between(dries, 40.0, 90.0)
	for part in PARTS:
		assert_eq(_wet_at(part, 1.0), 0.0)
	await _put(Vector3(0, -1.3, -18), 90)
	assert_true(_player.swimming)
	for part in PARTS:
		assert_eq(_wet_at(part, 1.8), 1.0, part)
	await _put(Vector3(0, 1.0, 4), roundi(dries / 4.0 * _ticks))
	assert_false(_player.swimming)
	assert_almost_eq(_wet_at("Body", 1.0), 0.75, 0.05, "after a quarter")
	assert_gt(_wet_at("Gear_under_bottom", 1.0), _wet_at("Body", 1.0), "linen takes longer")
	var looks := CharacterAppearance.preset("elf")
	looks.hair = "hair_wavy_long"
	assert_true(_player.set_appearance(looks))
	assert_almost_eq(_wet_at("Body", 1.0), 0.75, 0.05)
	assert_almost_eq(_wet_at("Face", 1.7), 0.75, 0.05)
	assert_gt(_amount_of_hair(), 0.8, "and the hair it has now")
	_player._wetness.step(dries * 0.7, 0.0)
	await wait_physics_frames(roundi(dries * 0.1 * _ticks))
	assert_eq(_wet_at("Body", 1.0), 0.0, "dry in the end")


func _amount_of_hair() -> float:
	return CharacterHair.style_mesh(_player.get_model(), "hair").get_instance_shader_parameter(CharacterWetness.AMOUNTS_PARAMETER).x


## Who wades is wet up to where the water came, and not above it, on skin and linen alike (#361).
func test_wading_wets_what_was_under_water() -> void:
	await _put(Vector3(0, -0.85, -5.4), 60)
	assert_false(_player.swimming)
	var depth := -_player.global_position.y
	assert_between(depth, 0.7, 0.95, "to the hips")
	await _put(Vector3(0, 1.0, 4), 30)
	for part: String in ["Body", "Gear_under_bottom"]:
		assert_gt(_wet_at(part, depth - 0.05), 0.9, part)
		assert_eq(_wet_at(part, depth + 0.1), 0.0, part)
	# A saved game is of someone dry.
	_player.load_state(_player.save_state())
	await wait_physics_frames(2)
	assert_eq(_wet_at("Body", 0.1), 0.0)


## #507: the flame doesn't burn in the water, where a swimmer has no hand for it either, and it comes on again after.
func test_a_lantern_goes_out_in_the_water_and_comes_on_again() -> void:
	assert_true(_player.inventory.add(Item.from_data(get_node("/root/WorldData"), "brass_lantern"), 1, false))
	assert_true(_player.equip("brass_lantern"))
	assert_true(_player.switch_lantern())
	var lantern := CharacterGear.lantern_of(_player.get_model())
	await _put(Vector3(0, -0.4, -3.6), 60)
	assert_false(_player.swimming)
	assert_eq(lantern.get_lit(), 1.0, "it burns while one wades to the knees")
	await _put(Vector3(0, -1.3, -18), 90)
	assert_true(_player.swimming)
	assert_false(lantern.light.visible, "out")
	assert_false(lantern.is_visible_in_tree(), "and out of the way of the strokes")
	assert_true(_player.lantern_lit, "but not put out")
	await _put(Vector3(0, 1.0, 4), 90)
	assert_eq(lantern.get_lit(), 1.0, "ashore it burns")
	assert_true(lantern.is_visible_in_tree())
	# In the hand of who wades, under a wave.
	_water.heave = 3.0
	await _put(Vector3(0, -0.4, -3.6), 1)
	assert_true(await _until(func() -> bool: return not lantern.burning, 300), "a wave puts it out too")


func test_between_the_two_depths_nothing_changes() -> void:
	# Deep enough to go on swimming, and not to begin.
	var depth := (_player.get_float_depth() + 1.54 * PlayerSwimming.STAND_SHARE) / 2.0
	var there := Vector3(0, -depth, (-depth - 0.5) * 4.0)
	await _put(there)
	assert_false(_player.swimming)
	_player._set_swimming(true)
	await wait_physics_frames(60)
	assert_true(_player.swimming)


func test_treading_water_and_sprinting() -> void:
	await _put(Vector3(0, -1.3, -18), 90)
	assert_true(_player.swimming)
	assert_eq(_player.current_animation, &"swim_idle")
	assert_gt(_joint(&"Head").y, 0.05, "the head is above water")
	assert_lt(_joint(&"Hips").y, -0.3, "and the body in it")
	_hold([&"move_forward", &"sprint"])
	await wait_physics_frames(80)
	assert_almost_eq(-_player.velocity.z, _player.swim_sprint_speed, 0.05)
	assert_gt(_joint(&"Head").y, -0.05)
	assert_lt(_joint(&"Hips").y, -0.1, "it lies in the water and not on it")
	assert_gt(_joint(&"Hips").y, -0.4)


func test_diving_with_the_key_floating_up_and_coming_up_with_jump() -> void:
	await _put(Vector3(0, -1.3, -40))
	_hold([&"dive"])
	assert_true(await _until(func() -> bool: return _player.global_position.y < -3.0, 180))
	assert_true(_player.diving)
	_hold([])
	await wait_physics_frames(60)
	var before := _player.global_position.y
	await wait_physics_frames(60)
	assert_almost_eq(_player.global_position.y - before, _player.float_up_speed, 0.05, "slowly up when nothing is pressed")
	assert_true(_player.diving)
	_hold([&"jump"])
	assert_true(await _until(func() -> bool: return not _player.diving, 240))
	_hold([])
	await wait_physics_frames(40)
	assert_almost_eq(_player.global_position.y, -_player.get_float_depth(), 0.03, "at the surface, and it stays there")
	assert_true(_player.swimming)


func test_looking_down_dives_unless_the_setting_is_off() -> void:
	await _put(Vector3(0, -1.3, -30))
	_player.camera_pitch = deg_to_rad(-55.0)
	get_node("/root/GameSettings").set_value("look_to_dive", false)
	_hold([&"move_forward"])
	await wait_physics_frames(60)
	assert_false(_player.diving)
	get_node("/root/GameSettings").set_value("look_to_dive", true)
	await wait_physics_frames(90)
	assert_true(_player.diving)
	assert_lt(_player.global_position.y, -1.8)
	assert_gt((_player.get_node(^"%Visual") as Node3D).rotation.x, 0.3, "nose down")
	# And up again the same way.
	_player.camera_pitch = deg_to_rad(25.0)
	assert_true(await _until(func() -> bool: return not _player.diving, 400))


## Over the steps of a landing stage (#500), which end in the deep: a slope for who swims, and nobody has to jump.
func test_one_swims_onto_steps_and_walks_out() -> void:
	const PITCH := deg_to_rad(40.0)
	var steps := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(1.2, 0.3, 4.0)
	steps.add_child(shape)
	steps.rotation.x = PITCH
	add_child_autofree(steps)
	# Its upper end is half a metre over the water, and its lower end 2 m under it.
	steps.position = Vector3(0, 0.5 - 2.0 * sin(PITCH), -30 - 2.0 * cos(PITCH)) - steps.basis.y * 0.15
	for race: String in ["human", "gnome"]:
		_hold([])
		assert_true(_player.set_appearance(CharacterAppearance.preset(race)))
		_player.camera_yaw = 0.0
		await _put(Vector3(0, -_player.get_float_depth(), -26))
		assert_true(_player.swimming, "it is deep there")
		_player.look_toward(Vector3.FORWARD)
		_hold([&"move_forward"])
		assert_true(await _until(func() -> bool: return not _player.swimming and _player.global_position.y > 0.2, 600), "%s got to %s" % [race, _player.global_position])


func test_every_body_stays_out_of_the_bed() -> void:
	for race: String in ["human", "elf", "dwarf", "gnome"]:
		_hold([])
		assert_true(_player.set_appearance(CharacterAppearance.preset(race)))
		# So that the body is measured once for each step of the player.
		_player._animation_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
		await _put(Vector3(0, -3.0, -30), 30)
		var lowest := INF
		var deepest := 0.0
		# Down to the bed, along it up to the beach, and to a stop halfway.
		for part: Array in [[[&"dive"], 150], [[&"move_back"], 200], [[], 90], [[&"dive", &"move_back"], 200]]:
			_hold(part[0])
			for tick: int in part[1]:
				await get_tree().physics_frame
				deepest = maxf(deepest, -_player.global_position.y)
				if not _player.swimming:
					break
				for bone: StringName in [&"LeftToes", &"RightToes", &"LeftHand", &"RightHand", &"Head", &"Hips"]:
					var at := _joint(bone)
					lowest = minf(lowest, at.y - _water.ground_at(at))
		assert_gt(deepest, 4.8, "%s was on the bed" % race)
		assert_gt(lowest, 0.0, "%s: metres of a joint above the bed" % race)


func test_a_river_carries_the_swimmer_along() -> void:
	await _put(Vector3(RIVER_X, -1.3, -50), 90)
	assert_true(_player.swimming)
	assert_almost_eq(_player.velocity.z, 1.0, 0.02, "as fast as it runs")
	assert_eq(_player.current_animation, &"swim_idle", "without a stroke")
	_hold([&"move_forward"])
	await wait_physics_frames(60)
	assert_almost_eq(_player.velocity.z, 1.0 - _player.swim_speed, 0.05, "against it one hardly gets on")
	for meshes: Array in _water._meshes.values():
		for mesh: WaterLevel._Mesh in meshes:
			if not mesh.flow[0].is_zero_approx():
				mesh.flow.fill(Vector2(0, 4.0))
	await wait_physics_frames(80)
	assert_gt(_player.velocity.z, 2.0, "and a torrent is too strong")
	_hold([&"move_forward", &"sprint"])
	await wait_physics_frames(80)
	assert_gt(_player.velocity.z, 1.0, "also with sprint")


func test_falling_in_is_braked() -> void:
	_player.global_position = Vector3(0, 12, -40)
	var deepest := 0.0
	var went_under := false
	for tick in 360:
		await get_tree().physics_frame
		deepest = minf(deepest, _player.global_position.y)
		went_under = went_under or _player._camera_goes_under
	assert_between(deepest, BOTTOM - 0.05, -1.8, "it goes under")
	assert_false(went_under, "but the camera stays")
	assert_almost_eq(_player.global_position.y, -_player.get_float_depth(), 0.05, "and it comes up by itself")


func test_the_camera_never_lies_in_the_surface() -> void:
	var camera: Camera3D = _player.get_node(^"%Camera3D")
	var frame := LastOfFrame.new()
	add_child_autofree(frame)
	await _put(Vector3(0, -1.3, -40))
	# At the surface, wherever one looks: also up.
	for pitch in range(-70, 31, 10):
		_player.camera_pitch = deg_to_rad(pitch)
		await _until_drawn(frame, 3)
		assert_almost_eq(camera.global_rotation.x, deg_to_rad(pitch), 0.01, "one can look at %d degrees" % pitch)
		assert_gt(camera.global_position.y, 0.2, "at %d degrees" % pitch)
	_player.camera_pitch = deg_to_rad(-15)
	await wait_physics_frames(60)
	var crossed := 0
	var last := camera.global_position.y
	var most := 0.0
	var nearest := INF
	for part: Array in [[[&"dive"], 100], [[&"move_forward"], 100], [[&"jump"], 160], [[], 60]]:
		_hold(part[0])
		var until := Engine.get_physics_frames() + int(part[1])
		while Engine.get_physics_frames() < until:
			await frame.processed
			var now := camera.global_position.y
			crossed += int((now < 0.0) != (last < 0.0))
			most = maxf(most, absf(now - last) / _steps_in_frame())
			nearest = minf(nearest, absf(now))
			last = now
	assert_eq(crossed, 2, "down once and up once")
	assert_gt(nearest, Player.CAMERA_CUT - 0.005, "metres: the surface never cuts through the near plane")
	assert_lt(most, 0.15, "metres in a step")
	# Close under the surface, whichever way.
	await _put(Vector3(0, -2.6, -40), 1)
	_player.diving = true
	_hold([&"dive"])
	await wait_physics_frames(50)
	_hold([])
	for pitch in range(-70, 31, 10):
		_player.camera_pitch = deg_to_rad(pitch)
		await _until_drawn(frame, 3)
		assert_true(_player.diving)
		assert_lt(camera.global_position.y, -0.1, "at %d degrees" % pitch)
	assert_almost_eq(_player.get_zoom(), 3.5, 0.001, "what the player asked for stays")
	await get_tree().process_frame  # The signal has to be done before its node goes.


## With more frames than physics steps the mouse turns the camera also between two steps (#322).
## What counts is each frame as it is drawn, so this looks after every node had its turn. The
## mouse turns it after the last step of a frame, so frames with steps in them count as well.
## None of it depends on how long a frame takes (#338): how far the camera goes is measured
## by the steps that a frame is long, and in no frame does the mouse turn it further than it
## would in a step. Each dive and each way up goes on until the camera is through and settled:
## how long that takes depends on the waves and on how long a frame is (#357).
func test_nor_when_the_mouse_turns_it_between_two_steps() -> void:
	# As on the continent, where the water comes after the player.
	move_child(_water, -1)
	var camera: Camera3D = _player.get_node(^"%Camera3D")
	var last := LastOfFrame.new()
	add_child_autofree(last)
	# How high the camera was above the surface at the last look, and the furthest it went
	# from one look to the next.
	var seen := {}
	var look := func() -> void:
		var now := camera.global_position.y - _water.at(camera.global_position).surface
		var through: bool = (now < 0.0) != (seen.height < 0.0)
		seen.most = maxf(seen.most, (absf(now - seen.height) - (2.0 * Player.CAMERA_CUT if through else 0.0)) / _steps_in_frame())
		seen.height = now
	# Degrees per second, the height of the waves, and how long a frame waits.
	for part: Array in [[30.0, 0.0, SHORT_WAIT], [120.0, 0.0, SHORT_WAIT], [60.0, 0.2, SHORT_WAIT], [60.0, 0.2, LONG_WAIT]]:
		var how := "at %d degrees per second, with waves of %.1f m, in frames that wait %d us" % part
		var speed: float = part[0]
		_water.heave = part[1]
		OS.low_processor_usage_mode_sleep_usec = part[2]
		await _put(Vector3(0, -1.3, -40))
		_player.camera_pitch = deg_to_rad(-15.0)
		await wait_physics_frames(60)
		var way := 1.0
		var crossed := 0
		var nearest := INF
		seen.height = camera.global_position.y - _water.at(camera.global_position).surface
		seen.most = 0.0
		var under: bool = seen.height < 0.0
		for doing: Array in [[&"dive", 2.0], [&"jump", 2.5], [&"dive", 2.0], [&"jump", 2.5]]:
			_hold([doing[0]])
			var down: bool = doing[0] == &"dive"
			var least: float = doing[1]
			var gone := 0.0
			var settled := false
			while gone < least or (not settled and gone < MOST_SEC):
				await get_tree().process_frame
				var delta := get_process_delta_time()
				gone += delta
				if _player.camera_pitch < deg_to_rad(-60.0):
					way = 1.0
				elif _player.camera_pitch > deg_to_rad(20.0):
					way = -1.0
				_player.rotate_camera(Vector2(0, -way * deg_to_rad(speed) * minf(delta, 1.0 / _ticks) / _player.mouse_sensitivity))
				await last.processed
				look.call()
				crossed += int((seen.height < 0.0) != under)
				under = seen.height < 0.0
				nearest = minf(nearest, absf(seen.height))
				settled = under == down and _player._camera_under == (1.0 if down else 0.0)
			assert_true(settled, "the camera is through after %.1f s of %s, %s" % [gone, doing[0], how])
		assert_eq(crossed, 4, "once for each way, " + how)
		assert_gt(nearest, Player.CAMERA_CUT - 0.0002, "metres from the surface, " + how)
		assert_lt(seen.most, 0.3, "metres in a step, " + how)
	# The signal has to be done before its node goes.
	await get_tree().process_frame


## On its way through the camera would be above the surface looking down and below it looking up.
## Once through it stays there, also when the mouse is so fast that each frame looks the other
## way (#363). Without that it went back and forth, from about 240 degrees per second.
func test_nor_does_a_fast_mouse_take_it_back_through() -> void:
	move_child(_water, -1)
	var camera: Camera3D = _player.get_node(^"%Camera3D")
	var last := LastOfFrame.new()
	add_child_autofree(last)
	await _put(Vector3(0, -1.3, -40))
	# As fast as one plays, for enough frames in the 0.6 s that it is on its way.
	_run_at(1)
	OS.low_processor_usage_mode_sleep_usec = SHORT_WAIT
	var under := false
	var looks_up := false
	for doing: StringName in [&"dive", &"jump"]:
		_hold([doing])
		var goal := 1.0 if doing == &"dive" else 0.0
		var crossed := 0
		var gone := 0.0
		while gone < 0.5 or (_player._camera_under != goal and gone < MOST_SEC):
			await get_tree().process_frame
			gone += get_process_delta_time()
			looks_up = not looks_up
			var pitch := deg_to_rad(20.0 if looks_up else -60.0)
			_player.rotate_camera(Vector2(0, (_player.camera_pitch - pitch) / _player.mouse_sensitivity))
			await last.processed
			var is_under := camera.global_position.y < 0.0
			crossed += int(is_under != under)
			under = is_under
		assert_eq(_player._camera_under, goal, "the camera is through after %.1f s of %s" % [gone, doing])
		assert_eq(crossed, 1, "once through the surface with %s" % doing)
	# The signal has to be done before its node goes.
	await get_tree().process_frame


## Looking up at the surface the camera is lifted out of the water. Looking down again it goes
## straight to its own place, and not over it (#296).
func test_the_camera_does_not_fly_up_when_one_looks_down_fast() -> void:
	var camera: Camera3D = _player.get_node(^"%Camera3D")
	await _put(Vector3(0, -1.3, -40))
	_player.camera_pitch = deg_to_rad(-15)
	await wait_physics_frames(90)
	var own := camera.global_position.y
	assert_gt(own, 1.0)
	for steps: int in [1, 6, 15]:
		_player.camera_pitch = deg_to_rad(30)
		await wait_physics_frames(90)
		assert_almost_eq(camera.global_position.y, Player.CAMERA_CLEARANCE, 0.02)
		var highest := 0.0
		for tick in steps + 60:
			_player.camera_pitch = deg_to_rad(maxf(30.0 - 45.0 * (tick + 1) / steps, -15.0))
			await get_tree().physics_frame
			highest = maxf(highest, camera.global_position.y)
		assert_lt(highest, own + 0.05, "in %d steps" % steps)
		assert_almost_eq(camera.global_position.y, own, 0.05)


## Who flies off (the walk on the continent) has no more steps to put the camera right (#323).
func test_leaving_the_water_puts_the_camera_back_at_once() -> void:
	var arm: SpringArm3D = _player.get_node(^"%SpringArm3D")
	await _put(Vector3(0, -1.3, -40))
	_player.camera_pitch = deg_to_rad(30)
	await wait_physics_frames(90)
	assert_gt(arm.position.length(), 1.0, "lifted out of the water")
	var camera: Camera3D = _player.get_node(^"%Camera3D")
	assert_gt(camera.global_position.y, 0.2)
	_player.leave_water()
	_player.set_physics_process(false)
	assert_eq(arm.position, Vector3.ZERO)
	await wait_process_frames(3)
	assert_eq(arm.position, Vector3.ZERO, "and nothing lifts it again")
	assert_lt(camera.global_position.y, -1.0, "nor the camera, which no longer hangs on the arm (#354)")


func test_the_weapon_is_away_in_the_water() -> void:
	CharacterGear.wear(_player.get_model(), GearPiece.find("staff"))
	var node := CharacterGear.piece_node(_player.get_model(), "weapon")
	var hold: WeaponHold = node.get_parent().get_node(CharacterGear.HOLD_NODE)
	await _put(Vector3(0, -1.3, -20))
	assert_true(_player.swimming)
	assert_false(node.visible)
	assert_false(hold.active, "the hand is open")
	assert_true(CharacterGear.worn(_player.get_model()).has("weapon"), "it is still worn")
	_player.leave_water()
	await _put(Vector3(0, 1.0, 10))
	assert_true(node.visible)
	assert_true(hold.active)


func test_a_place_in_the_water_is_saved_and_loaded() -> void:
	await _put(Vector3(0, -1.3, -20), 90)
	var saved := _player.save_state()
	await _put(Vector3(0, 1.0, 10))
	assert_false(_player.swimming)
	_player.load_state(saved)
	await wait_physics_frames(60)
	assert_true(_player.swimming)
	assert_almost_eq(_player.global_position, Vector3(0, -_player.get_float_depth(), -20), Vector3.ONE * 0.05)


## In a world that tells of no water, as the village, all is as it was: one walks on the bed.
func test_without_water_one_walks() -> void:
	_player.water = null
	await _put(Vector3(0, -4.0, -30), 90)
	assert_false(_player.swimming)
	assert_true(_player.is_on_floor())
	_hold([&"move_forward"])
	await wait_physics_frames(40)
	assert_almost_eq(-_player.velocity.z, _player.walk_speed, 0.05)


func test_the_controls() -> void:
	assert_eq(Player.action_key_label(&"dive"), "C")
	var setting := SettingsCatalog.find("look_to_dive")
	assert_eq(setting.tab, SettingsCatalog.CONTROLS)
	assert_string_contains(setting.hint, "(%s)" % Player.action_key_label(&"dive"))
