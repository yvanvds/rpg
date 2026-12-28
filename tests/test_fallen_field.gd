extends GutTest
## The dead wood and the boulders of the forests in the game (FallenField, #400; docs/design/world-building.md, "Dead wood and boulders"), on a
## flat floor with a few pieces on it: one can't walk through a trunk or a boulder, doesn't get stuck between them, walks over a branch, and only
## what is round about is solid, on any graphics setting. Which are drawn is worked out on the GPU by scenes/world/trees.glsl: that test
## needs a display (xvfb-run, and not --headless).

const PLAYER := preload("res://scenes/player/player.tscn")
const WORLD := "user://test_fallen_field"
## A trunk across the way, from west to east; a boulder; a boulder beside a tree as near as they may be; two that touch; a branch; and one far off.
const TRUNK := Vector3(-5, 0, -8)
const BOULDER := Vector3(30, 0, -8)
const BESIDE := Vector3(60, 0, -8)
const TREE := Vector3(63.6, 0, -8)
const TOUCHING: Array[Vector3] = [Vector3(90, 0, -8), Vector3(91.7, 0, -8)]
const BRANCH := Vector3(120, 0, -8)
const FAR_OFF := Vector3(0, 0, -200)

var _field: TreeField
var _player: Player


func before_all() -> void:
	var at := func(place: Vector3) -> Transform3D: return Transform3D(Basis.IDENTITY, place)
	SmallForest.write(WORLD, {"oak_tall": [TREE]}, "small", {
		"oak_trunk": [at.call(TRUNK)],
		"boulder_a": [Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.3), BOULDER), at.call(BESIDE), at.call(FAR_OFF)],
		"boulder_c": TOUCHING.map(at),
		"oak_branch": [Transform3D(Basis(Vector3.UP, 0.4), BRANCH)],
	})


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
	_field = TreeField.open(WORLD)
	add_child_autofree(_field)
	_field.begin(_player.get_node(^"%Camera3D"), null, _player)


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


func _solid() -> Array[Node]:
	return _field.fallen.find_children("*", "StaticBody3D", true, false).filter(func(body: Node) -> bool: return not body.is_queued_for_deletion())


func test_one_cannot_walk_through_a_trunk_or_a_boulder() -> void:
	# From where it is not solid yet, faster than a player is.
	_player.sprint_speed = 20.0
	for place: Vector3 in [Vector3(-2, 0, -8), Vector3(0, 0, -8)]:
		var came := await _run_north(place + Vector3(0, 0.1, 38), 180)
		assert_between(came.z, place.z, place.z + 4.0, "up to it at %s, not through it: %s" % [place, came])
	# One slides along a boulder, and so round it.
	await _run_north(BOULDER + Vector3(0, 0.1, 38), 1)
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	var nearest := INF
	for i in 180:
		await get_tree().physics_frame
		nearest = minf(nearest, Vector2(_player.global_position.x - BOULDER.x, _player.global_position.z - BOULDER.z).length())
	assert_between(nearest, 0.9, 3.0, "round it")


func test_one_does_not_get_stuck() -> void:
	var between := (BESIDE.x + 1.1 + TREE.x - 0.5) / 2.0
	var came := await _run_north(Vector3(between, 0.1, -3), 150)
	assert_lt(came.z, -11.0, "through between a boulder and a tree")
	var middle := (TOUCHING[0] + TOUCHING[1]) / 2.0
	came = await _run_north(middle + Vector3(0, 0.1, 5), 120)
	assert_gt(came.z, middle.z - 0.8, "not between two that touch")
	var back := await _run_north(came, 60, PI)
	assert_gt(back.z, came.z + 2.0, "and back out of there")
	came = await _run_north(BRANCH + Vector3(0, 0.1, 3), 90)
	assert_lt(came.z, BRANCH.z - 2.0, "over a branch")


func test_only_what_is_round_about_is_solid_on_any_setting() -> void:
	_player.set_physics_process(false)
	_player.global_position = Vector3(0, 0, 500)
	for quality: String in TreeField.QUALITY:
		_field.quality = quality
		assert_eq(_field.fallen.quality, quality)
		_field.solidify_near(Vector3(0, 0, 500))
		assert_eq(_solid().size(), 0)
		# By the end of the trunk, 10 m from where it begins.
		_field.solidify_near(TRUNK + Vector3(12, 0, 0))
		assert_eq(_solid().size(), 1)
		_field.solidify_near(BRANCH)
		assert_eq(_solid().size(), 0, "one steps over a branch")
		_field.solidify_near(FAR_OFF)
		assert_eq(_solid().size(), 1)


func test_it_knows_what_lies_where() -> void:
	var fallen := _field.fallen
	assert_eq(fallen.count(), 7)
	var found := fallen.near(BOULDER, 3.0)
	assert_eq(found.size(), 1)
	assert_eq(fallen.kind_of(found[0]), "boulder_a")
	assert_true(fallen.transform_of(found[0]).is_equal_approx(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.3), BOULDER)))
	var lying := fallen.lying_in(Rect2(TRUNK.x + 6.0, TRUNK.z - 1.0, 2.0, 2.0))
	assert_eq(lying.size(), 1, "a trunk reaches far from where it begins")
	assert_gt(lying[0][0].distance_to(lying[0][1]), 6.0)
	assert_eq(fallen.lying_in(Rect2(BRANCH.x - 1.0, BRANCH.z - 1.0, 2.0, 2.0)).size(), 0, "plants grow through a branch")


func test_a_forest_can_have_none() -> void:
	SmallForest.write("user://test_fallen_field_none", {"oak_tall": [TREE]})
	var field := TreeField.open("user://test_fallen_field_none")
	add_child_autofree(field)
	assert_null(field.fallen)
	field.begin(_player.get_node(^"%Camera3D"), null, null)
	field.solidify_near(TREE)
	assert_eq(field.find_children("*", "StaticBody3D", true, false).size(), 1)


## Worked out on the GPU, so only with a display.
func test_what_the_camera_sees_is_drawn_and_what_is_far_is_gone() -> void:
	if RenderingServer.get_rendering_device() == null:
		pass_test("headless: they are listed only with a display")
		return
	var camera := Camera3D.new()
	add_child_autofree(camera)
	_field.set_camera(camera)
	var seen := func(place: Vector3, away: float) -> PackedInt32Array:
		camera.look_at_from_position(place + Vector3(0, 2, away), place)
		await wait_process_frames(4)
		return _field.fallen.drawn()
	camera.fov = 20.0
	assert_eq(Array(await seen.call(BOULDER, 8.0)).slice(0, 3), [1, 0, 0], "near by whole")
	assert_eq(Array(await seen.call(BOULDER, 20.0)).slice(0, 3), [0, 1, 0], "farther with less")
	assert_eq(Array(await seen.call(BOULDER, 60.0)).slice(0, 3), [0, 0, 1])
	camera.look_at_from_position(FAR_OFF + Vector3(0, 2, -5), FAR_OFF + Vector3(0, 2, -20))
	await wait_process_frames(4)
	assert_eq(Array(_field.fallen.drawn()).slice(0, 3), [0, 0, 0], "not behind the camera")
	assert_eq(Array(await seen.call(FAR_OFF, 170.0)).slice(0, 3), [0, 0, 0], "gone")
	_field.visible = false
	assert_eq(_field.fallen.drawn().size(), 4)
