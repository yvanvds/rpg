extends GutTest
## The giants of the Gloamwood (#412; docs/design/trees-and-foliage.md, "The trees of the Gloamwood"): the real player walks in between the roots of one, up to its
## trunk, and out again on every side; and goes up along one that fell, which is how one gets onto it.

const PLAYER := preload("res://scenes/player/player.tscn")
const WORLD := "user://test_giants"
## One that stands, with ivy on it, which is "like" another; and one that fell.
const STANDS := Vector3(0, 0, 0)
const FELL := Vector3(300, 0, 0)
const FASTER := 3
const SIDES := 12

var _ticks := Engine.physics_ticks_per_second
var _field: TreeField
var _player: Player


func before_all() -> void:
	Engine.physics_ticks_per_second = _ticks * FASTER
	Engine.time_scale = FASTER
	SmallForest.write(WORLD, {"giant_vines": [STANDS], "giant": [Vector3(0, 0, 900)]}, "small", {"giant_trunk": [Transform3D(Basis.IDENTITY, FELL)]})


func after_all() -> void:
	Engine.physics_ticks_per_second = _ticks
	Engine.time_scale = 1.0


func before_each() -> void:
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
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")


func _flat(of: Vector3) -> Vector2:
	return Vector2(of.x, of.z)


## Has the player walk to [param goal], steering, for at most [param ticks]. Returns whether they came there.
func _walk_to(goal: Vector3, ticks: int, near := 0.6) -> bool:
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	for i in ticks:
		var way := _flat(goal) - _flat(_player.global_position)
		if way.length() < near:
			return true
		_player.camera_yaw = atan2(-way.x, -way.y)
		await get_tree().physics_frame
	return false


func test_one_walks_in_between_the_roots_and_out_again_on_every_side() -> void:
	var deepest := INF
	var roomy := 0
	for side in SIDES:
		var way := Vector3.BACK.rotated(Vector3.UP, TAU * side / SIDES)
		_player.velocity = Vector3.ZERO
		_player.global_position = STANDS + way * 12.0 + Vector3.UP * 0.1
		await _walk_to(STANDS, 150)
		var nearest := _flat(_player.global_position).length()
		deepest = minf(deepest, nearest)
		roomy += int(nearest < 4.5)
		assert_gt(nearest, 1.2, "not into the trunk, from side %d" % side)
		assert_true(await _walk_to(STANDS + way * 12.0, 240, 1.5), "and out again, from side %d: %s" % [side, _player.global_position])
	assert_lt(deepest, 3.4, "up to the trunk, between two roots")
	assert_gt(roomy, SIDES / 3, "and on more than one side")


func test_one_goes_up_along_a_giant_that_fell() -> void:
	# The middle of its back, at some places along it.
	var piece: Node3D = (load(FallenField.PIECES % "giant_trunk") as PackedScene).instantiate()
	var seen: TriangleMesh = TreeField.meshes_of(piece)[0].generate_triangle_mesh()
	piece.free()
	var back := PackedVector3Array()
	for along: float in [31.0, 28.0, 25.0, 22.0, 19.0, 16.0, 13.0, 10.0, 7.0]:
		var highest := Vector3.DOWN * INF
		for aside in 41:
			var hit := seen.intersect_ray(Vector3(along, 9.0, (aside - 20) * 0.15), Vector3.DOWN)
			if not hit.is_empty() and (hit.position as Vector3).y > highest.y and (hit.position as Vector3).y < 3.6:
				highest = hit.position
		back.append(highest)
	_player.global_position = FELL + Vector3(37.0, 0.1, back[0].z)
	for place in back:
		assert_true(await _walk_to(FELL + place, 150), "to %s, came to %s" % [place, _player.global_position - FELL])
	assert_gt(_player.global_position.y, 2.0, "as high as its roots")
	assert_true(_player.is_on_floor())


func test_which_trees_are_solid_as_they_are_drawn() -> void:
	for id: String in ["giant", "giant_vines", "oak_hollow"]:
		assert_true(TreeField.is_as_drawn(id), id)
	for id: String in ["oak_tall", "oak_tall_ivy", "duskleaf"]:
		assert_false(TreeField.is_as_drawn(id), id)


## One stands below a giant while its crown is far away: it is a tree for longer than an oak is, and there is room for that in the lists.
func test_a_giant_is_a_tree_from_farther_away() -> void:
	assert_string_contains(FileAccess.get_file_as_string("res://scenes/world/trees.glsl"), "const float TALL = %.1f;" % TreeField.TALL)
	if RenderingServer.get_rendering_device() == null:
		return  # Trees are listed only with a display.
	var camera := Camera3D.new()
	add_child_autofree(camera)
	camera.fov = 40.0
	var away: float = TreeField.QUALITY.medium.ends.z * 1.25
	camera.look_at_from_position(STANDS + Vector3(0, 20, away), STANDS + Vector3(0, 20, 0))
	_field.set_camera(camera)
	await wait_process_frames(3)
	var drawn := _field.drawn()
	assert_eq([drawn[2], drawn[4]], [1, 0], "a tree, and no picture: %s" % drawn)
