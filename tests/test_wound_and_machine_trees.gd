extends GutTest
## The twistwoods and the cogwoods (#456; docs/design/trees-and-foliage.md, "The trees that aren't of this earth"), on a flat floor with one of each shape: the player can't walk through
## what looks solid, gets stuck nowhere, and passes below what a cogwood lifted off the ground.

const PLAYER := preload("res://scenes/player/player.tscn")
const WORLD := "user://test_wound_and_machine_trees"
const TWISTED := {"twistwood": Vector3(0, 0, 0), "twistwood_tall": Vector3(60, 0, 0), "twistwood_low": Vector3(120, 0, 0), "twistwood_contrary": Vector3(180, 0, 0)}
const COGWOODS := {"cogwood": Vector3(0, 0, 90), "cogwood_boiler": Vector3(60, 0, 90), "cogwood_frame": Vector3(120, 0, 90)}
## The game runs so many times faster than the clock.
const FASTER := 4
## From how many sides one walks at each.
const SIDES := 6

var _ticks := Engine.physics_ticks_per_second
var _field: TreeField
var _player: Player


func before_all() -> void:
	Engine.physics_ticks_per_second = _ticks * FASTER
	Engine.time_scale = FASTER
	var trees := {}
	for some: Dictionary in [TWISTED, COGWOODS]:
		for shape: String in some:
			trees[shape] = [some[shape]]
	SmallForest.write(WORLD, trees)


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
	for key: StringName in [&"move_forward", &"sprint"]:
		Input.action_release(key)


## Has the player run in the direction [param way] for so many [param frames]. Returns how near that came to [param middle], seen from above.
func _run(way: Vector3, frames: int, middle := Vector3.ZERO) -> float:
	_player.camera_yaw = atan2(-way.x, -way.z)
	await wait_physics_frames(2)
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	var nearest := INF
	for i in frames:
		await wait_physics_frames(1)
		nearest = minf(nearest, ((_player.global_position - middle) * Vector3(1, 0, 1)).length())
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	return nearest


func _is_solid(from: Vector3, to: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(from, to, 0xffffffff, [_player.get_rid()])
	return not _field.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func test_one_cannot_walk_through_them_and_gets_stuck_nowhere() -> void:
	var all := TWISTED.merged(COGWOODS)
	for shape: String in all:
		var middle: Vector3 = all[shape]
		for side in SIDES:
			var out := Vector3.BACK.rotated(Vector3.UP, TAU * (side + 0.35) / SIDES)
			_player.global_position = middle + out * 4.5 + Vector3.UP * 0.05
			_player.velocity = Vector3.ZERO
			# One can slip round the trunk, but not through it.
			assert_gt(await _run(-out, 60, middle), 0.3 if TWISTED.has(shape) else 1.0, "%s, from side %d: one can't walk through it" % [shape, side])
			assert_lt(_player.global_position.y, 1.0, "%s, from side %d: nor up it" % [shape, side])
			# And from wherever one ended up, back the way one came.
			var before := _player.global_position
			await _run(out, 40)
			assert_gt((_player.global_position - before).dot(out), 1.5, "%s, from side %d: one can walk away again" % [shape, side])


func test_what_looks_solid_is() -> void:
	for shape: String in COGWOODS:
		var middle: Vector3 = COGWOODS[shape]
		_player.global_position = middle + Vector3(0, 0.05, 5)
		_field.solidify_near(middle)
		await wait_physics_frames(4)
		for side in SIDES:
			var out := Vector3.BACK.rotated(Vector3.UP, TAU * side / SIDES)
			assert_true(_is_solid(middle + out * 5.0 + Vector3.UP * 0.8, middle + Vector3.UP * 0.8), "%s from side %d" % [shape, side])
		if shape == "cogwood_boiler":
			# Between the roots that hold it too.
			assert_true(_is_solid(COGWOODS.cogwood_boiler + Vector3(4, 0.9, -0.7), COGWOODS.cogwood_boiler + Vector3(1.0, 0.9, -0.1)), "the boiler")
	# The last one is the frame, and the air below that is not.
	for at: Vector2 in [Vector2(2.0, 0.6), Vector2(2.0, -0.6), Vector2(-2.0, 0.6), Vector2(-2.0, -0.6)]:
		assert_false(_is_solid(COGWOODS.cogwood_frame + Vector3(at.x, 0.3, at.y), COGWOODS.cogwood_frame + Vector3(at.x, 1.95, at.y)), "one passes below its feet")


func test_there_is_metal_on_a_cogwood_near_by_and_from_afar() -> void:
	for shape: String in COGWOODS:
		var tree := (load("res://assets/trees/%s.scn" % shape) as PackedScene).instantiate()
		autofree(tree)
		for mesh in TreeField.meshes_of(tree):
			assert_ne((mesh as ArrayMesh).surface_find_by_name("metal"), -1, shape)
		assert_true(ResourceLoader.exists(TreeField.LOOKS % shape), "%s has its pictures" % shape)
