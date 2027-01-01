extends GutTest
## The rocks in the game (RockField, #417; docs/design/world-building.md, "The rocks"), on a flat floor with a few of them: one can't walk through one, nor
## get stuck between two, a pebble is not in the way, and what is round about is solid on any graphics setting, also an arch whose middle is far off. Which are
## drawn is worked out on the GPU by scenes/world/trees.glsl: that test needs a display (xvfb-run, and not --headless).

const PLAYER := preload("res://scenes/player/player.tscn")
const WORLD := "user://test_rock_field"
const BLOCK := Vector3(0, 0, -20)
const PEBBLE := Vector3(40, 0, -8)
## Two that touch, and two with as much room between them as they may have.
const TOUCHING: Array[Vector3] = [Vector3(80, 0, -8), Vector3(81.6, 0, -8)]
const ARCH := Vector3(200, 0, -20)
const TONES := {"x": -64.0, "z": -64.0, "cell": 64.0, "count": 2}

var _field: RockField
var _player: Player


static func _at(place: Vector3, size := 1.0) -> Transform3D:
	return Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), place)


func before_all() -> void:
	SmallRocks.write(WORLD, {
		"slate_plate_a": [_at(PEBBLE, 0.04)],
		"granite_house": [_at(BLOCK)],
		"boulder_c": TOUCHING.map(func(place: Vector3) -> Transform3D: return _at(place)),
		"sand_arch": [_at(ARCH, 1.4)],
	}, "small", [{"id": "gate", "name": "The Gate", "kind": "sand_arch", "x": ARCH.x, "z": ARCH.z, "from": [200, 40]}])


func before_each() -> void:
	get_node(^"/root/GameSettings").reset()
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	body.add_child(shape)
	add_child_autofree(body)
	_player = PLAYER.instantiate()
	_player.capture_mouse = false
	add_child_autofree(_player)
	_field = RockField.open(WORLD)
	add_child_autofree(_field)
	_field.begin_for(_player.get_node(^"%Camera3D"), null, _player)


func after_each() -> void:
	for action: StringName in [&"move_forward", &"sprint"]:
		Input.action_release(action)
	get_node(^"/root/GameSettings").reset()


## Runs north for so many steps, from [param from]. Returns where the player is then.
func _run_north(from: Vector3, ticks: int, yaw := 0.0) -> Vector3:
	_player.global_position = from
	_player.velocity = Vector3.ZERO
	_player.camera_yaw = yaw
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	await wait_physics_frames(ticks)
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	return _player.global_position


func _solid() -> int:
	return _field.find_children("*", "StaticBody3D", true, false).filter(func(body: Node) -> bool: return not body.is_queued_for_deletion()).size()


func test_there_are_none_where_none_are_built() -> void:
	assert_null(RockField.open("user://test_rock_field_none"))
	assert_eq(_field.count(), 5)
	assert_eq(_field.kind_of(_field.near(BLOCK, 2.0)[0]), "granite_house")
	assert_eq(_field.landmarks[0].name, "The Gate")


func test_one_cannot_walk_through_a_block_the_size_of_a_house() -> void:
	# Faster than a player is.
	_player.sprint_speed = 20.0
	var came := await _run_north(BLOCK + Vector3(0, 0.1, 40), 170)
	assert_gt(came.z, BLOCK.z, "up to it, not through it: %s" % came)


func test_one_does_not_get_stuck_and_walks_over_a_pebble() -> void:
	var middle := (TOUCHING[0] + TOUCHING[1]) / 2.0
	var came := await _run_north(middle + Vector3(0, 0.1, 5), 120)
	assert_gt(came.z, middle.z, "not up between two that touch")
	var back := await _run_north(came, 60, PI)
	assert_gt(back.z, came.z + 2.0, "and back from between two that touch")
	came = await _run_north(PEBBLE + Vector3(0, 0.1, 3), 90)
	assert_lt(came.z, PEBBLE.z - 2.0, "over a pebble")


func test_what_is_round_about_is_solid_on_any_setting() -> void:
	_player.set_physics_process(false)
	_player.global_position = Vector3(0, 0, 500)
	for quality: String in TreeField.QUALITY:
		_field.quality = quality
		_field.solidify_near(Vector3(0, 0, 500))
		assert_eq(_solid(), 0)
		_field.solidify_near(PEBBLE)
		assert_eq(_solid(), 0, "one steps over a pebble")
		_field.solidify_near(BLOCK + Vector3(8, 0, 0))
		assert_eq(_solid(), 1)
		# By one foot of the arch.
		_field.solidify_near(ARCH + Vector3(18, 0, 0))
		assert_eq(_solid(), 1, "an arch by its foot")


func test_the_ground_gets_their_tone_only_while_they_are_there() -> void:
	assert_eq(_field.tones.get_width(), TONES.count)
	assert_true(_field.tones_lie.is_equal_approx(Vector4(-64, -64, 1.0 / 128.0, 1.0 / 128.0)))
	assert_eq(_field.tones.get_image().get_pixel(1, 0).r8, 200)
	# Which of the ground's families take it.
	var takes: PackedVector4Array = GroundMix.parameters(GroundMix.read(), load(GroundMix.TEXTURES)).family_finest
	var families: Array = GroundMix.read().families.keys()
	assert_eq(takes[families.find("rock")].y, 1.0)
	assert_eq(takes[families.find("snow")].y, 0.0)


func test_grass_does_not_grow_through_a_block() -> void:
	assert_eq(_field.lying_in(Rect2(BLOCK.x - 1.0, BLOCK.z - 1.0, 2.0, 2.0)).size(), 1)
	assert_eq(_field.lying_in(Rect2(PEBBLE.x - 1.0, PEBBLE.z - 1.0, 2.0, 2.0)).size(), 0)


## Worked out on the GPU, so only with a display.
func test_a_large_one_is_seen_from_far_away() -> void:
	if RenderingServer.get_rendering_device() == null:
		pass_test("headless: they are listed only with a display")
		return
	var camera := Camera3D.new()
	camera.fov = 8.0
	camera.far = 5000.0
	add_child_autofree(camera)
	_field.set_camera(camera)
	var seen := func(place: Vector3, away: float) -> Array:
		camera.look_at_from_position(place + Vector3(0, 2, away), place + Vector3(0, 1, 0))
		await wait_process_frames(4)
		return Array(_field.drawn()).slice(0, 3)
	assert_eq(await seen.call(ARCH, 40.0), [1, 0, 0], "near by whole")
	assert_eq(await seen.call(ARCH, 1500.0), [0, 0, 1], "far away with less")
	assert_eq(await seen.call(PEBBLE, 60.0), [0, 0, 0], "and a pebble is gone")
