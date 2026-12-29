extends GutTest
## The other shapes of the trees of the forests (#439; docs/design/trees-and-foliage.md, "Shapes of the same kind"): trunks that wind, lean and fork are solid as they are
## drawn, for the real player.

const PLAYER := preload("res://scenes/player/player.tscn")
const WORLD := "user://test_tree_shapes"
const FASTER := 3
const SIDES := 3
const FROM := 3.6
const TICKS := 100
## Of each way that a trunk can grow one: thick, leaning, winding, forked, and two on one foot; and the flat windharps (#457).
const KINDS: Array[String] = ["oak_burly", "oak_leaning", "oak_crooked", "beech_gnarled", "beech_forked", "beech_slender_twin", "beech_slender_bent", "birch_leaning", "windharp", "windharp_low", "windharp_twin"]

var _ticks := Engine.physics_ticks_per_second


func after_each() -> void:
	Input.action_release(&"move_forward")
	Engine.physics_ticks_per_second = _ticks
	Engine.time_scale = 1.0


func test_one_walks_up_to_the_bark_that_one_sees_and_not_into_it() -> void:
	Engine.physics_ticks_per_second = _ticks * FASTER
	Engine.time_scale = FASTER
	var trees := {}
	for i in KINDS.size():
		# The plane that is the ground ends 1000 m from its middle.
		trees[KINDS[i]] = [Vector3(50.0 * i, 0, 0)]
	SmallForest.write(WORLD, trees)
	var ground := StaticBody3D.new()
	var plane := CollisionShape3D.new()
	plane.shape = WorldBoundaryShape3D.new()
	ground.add_child(plane)
	add_child_autofree(ground)
	var player: Player = PLAYER.instantiate()
	player.capture_mouse = false
	add_child_autofree(player)
	var field := TreeField.open(WORLD)
	add_child_autofree(field)
	field.begin(player.get_node(^"%Camera3D"), null, player)
	for kind in KINDS:
		assert_true(TreeField.is_as_drawn(kind), kind)
		var tree: Node3D = (load(TreeField.TREES % kind) as PackedScene).instantiate()
		var seen := TreeField.meshes_of(tree)[0].generate_triangle_mesh()
		tree.free()
		var stands: Vector3 = trees[kind][0]
		for side in SIDES:
			var way := Vector3.BACK.rotated(Vector3.UP, TAU * side / SIDES)
			player.velocity = Vector3.ZERO
			player.global_position = stands + way * FROM + Vector3.UP * 0.1
			Input.action_press(&"move_forward")
			for tick in TICKS:
				var goal := stands - player.global_position
				player.camera_yaw = atan2(-goal.x, -goal.z)
				await get_tree().physics_frame
			Input.action_release(&"move_forward")
			var stops := player.global_position - stands
			var toward := Vector3(-stops.x, 0, -stops.z).normalized()
			var nearest := INF
			for height: float in [0.1, 0.3, 0.6, 1.0, 1.5]:
				for aside: float in [-0.3, 0.0, 0.3]:
					var from := Vector3(stops.x, stops.y + height, stops.z) + toward.cross(Vector3.UP) * aside
					var hit := seen.intersect_ray(from - toward * 0.05, toward)
					if not hit.is_empty():
						nearest = minf(nearest, from.distance_to(hit.position))
			assert_lt(nearest, 0.75, "%s, side %d: up to the bark that one sees, at %.1f m" % [kind, side, Vector2(stops.x, stops.z).length()])
			assert_gt(Vector2(stops.x, stops.z).length(), 0.25, "%s, side %d: and not into it" % [kind, side])
