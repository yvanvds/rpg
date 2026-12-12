extends GutTest
## Tests of the terrain building blocks on a small hand-made layout: the
## Terrain's height and collision, pads, paths, rivers, the rim of hills
## around the walkable area, ground snapping, and Scatter placement.

var _root: Node3D
var _terrain: Terrain
var _pad: TerrainPad
var _field: TerrainPad
var _path: TerrainPath
var _river: TerrainRiver
var _marker: Marker3D


func _curve(points: Array) -> Curve3D:
	var curve := Curve3D.new()
	for point in points:
		curve.add_point(point)
	return curve


func before_all() -> void:
	_root = Node3D.new()
	_pad = TerrainPad.new()
	_pad.position = Vector3(-20, 3.0, -20)
	_pad.radius = 5.0
	_pad.blend = 4.0
	_pad.surface = Terrain.Surface.COBBLE
	_root.add_child(_pad)
	_field = TerrainPad.new()
	_field.position = Vector3(20, 0, -20)
	_field.rotation.y = deg_to_rad(30.0)
	_field.size = Vector2(16, 8)
	_field.surface = Terrain.Surface.FIELD
	_field.flatten = false
	_root.add_child(_field)
	_path = TerrainPath.new()
	_path.curve = _curve([Vector3(-30, 0, 10), Vector3(30, 0, 10)])
	_path.width = 3.0
	_root.add_child(_path)
	_river = TerrainRiver.new()
	_river.curve = _curve([Vector3(30, 0, -80), Vector3(30, 0, 80)])
	_river.position.y = -0.2
	_root.add_child(_river)
	_marker = Marker3D.new()
	_marker.position = Vector3(5, 40, 25)
	_marker.add_to_group(Terrain.SNAP_GROUP)
	_root.add_child(_marker)
	_terrain = Terrain.new()
	_terrain.size = Vector2(120, 120)
	_terrain.playable_area = Rect2(-40, -40, 80, 80)
	_terrain.playable_corner_radius = 10.0
	_terrain.foothill_width = 8.0
	_root.add_child(_terrain)
	add_child(_root)
	await wait_physics_frames(2)


func after_all() -> void:
	_root.free()


func _ray_height(x: float, z: float) -> float:
	var space := _root.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 100, z), Vector3(x, -100, z)))
	return hit.position.y if hit else NAN


func test_builds_mesh_and_collision() -> void:
	assert_true(_terrain.is_built())
	var mesh: MeshInstance3D = _terrain.get_node("Mesh")
	assert_eq(mesh.mesh.get_faces().size(), 60 * 60 * 2 * 3, "two triangles per 2 m cell")


func test_height_matches_the_collision_everywhere() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 60:
		var x := rng.randf_range(-58, 58)
		var z := rng.randf_range(-58, 58)
		assert_almost_eq(_ray_height(x, z), _terrain.get_height(x, z), 0.01, "at %.1f, %.1f" % [x, z])


func test_a_pad_levels_the_ground_to_its_height() -> void:
	for offset in [Vector2.ZERO, Vector2(4, 0), Vector2(-2, 3)]:
		var at: Vector2 = Vector2(-20, -20) + offset
		assert_almost_eq(_terrain.get_height(at.x, at.y), 3.0, 0.01, "level inside the pad")
	assert_ne(snappedf(_terrain.get_height(-20, -10), 0.01), 3.0, "back to the land beyond the blend")


func test_rectangular_pads_turn_with_their_node() -> void:
	var along := Vector2(cos(deg_to_rad(30.0)), -sin(deg_to_rad(30.0)))
	var centre := Vector2(20, -20)
	assert_lt(_field.distance_to(centre + along * 7.5), 0.0, "inside along its turned x axis")
	assert_gt(_field.distance_to(centre + along * 8.5), 0.0, "outside past its half width")
	assert_almost_eq(_field.distance_to(centre + along * 10.0), 2.0, 0.001)


func test_scatter_keeps_clear_of_paths_pads_and_rivers() -> void:
	assert_false(_terrain.is_clear(0, 10, 0.5), "on the path")
	assert_false(_terrain.is_clear(0, 11.8, 0.5), "beside the path, inside the margin")
	assert_true(_terrain.is_clear(0, 14, 0.5), "clear of the path")
	assert_false(_terrain.is_clear(-20, -20, 0.5), "on a pad")
	assert_false(_terrain.is_clear(20, -20, 0.5), "on a field")
	assert_false(_terrain.is_clear(30, 0, 0.5), "in the river")
	assert_false(_terrain.is_clear(0, -39.8, 0.5, true), "at the edge of the walkable area")
	assert_true(_terrain.is_clear(0, -39.8, 0.5), "anywhere, when not limited to the walkable area")


func test_the_river_bed_is_under_water_and_its_banks_are_not() -> void:
	var water := _river.water_level()
	assert_lt(_terrain.get_height(30, 0), water - 1.0, "the bed is under water")
	assert_gt(_terrain.get_height(30 + _river.width * 0.5 + _river.bank + 1.0, 0), water, "the bank is dry")
	assert_not_null(_river.get_node_or_null("Water"), "the river shows its water")


func test_the_ground_rises_too_steeply_to_climb_outside_the_walkable_area() -> void:
	# Along each side, a few metres past the edge.
	for start in [Vector2(0, -41), Vector2(0, 41), Vector2(-41, 0), Vector2(41, 0)]:
		var outward: Vector2 = start.normalized()
		var near: Vector2 = start + outward * 1.0
		var far: Vector2 = start + outward * 3.0
		var rise := _terrain.get_height(far.x, far.y) - _terrain.get_height(near.x, near.y)
		assert_gt(rise / 2.0, 1.0, "steeper than 45 degrees past %s" % start)
	assert_lt(_terrain.playable_distance(0, 0), 0.0)
	assert_gt(_terrain.playable_distance(0, -45), 0.0)


func test_snapped_nodes_are_put_on_the_ground() -> void:
	assert_almost_eq(_marker.global_position.y, _terrain.get_height(5, 25), 0.001)
	assert_eq(Vector2(_marker.global_position.x, _marker.global_position.z), Vector2(5, 25))


func test_scatter_is_deterministic_and_keeps_its_distances() -> void:
	var grass := load("res://assets/kenney_survival_kit/grass.glb")
	var scatter := Scatter.new()
	scatter.models = [grass]
	scatter.terrain = _terrain
	scatter.area = Rect2(-38, -38, 76, 76)
	scatter.count = 120
	scatter.min_distance = 3.0
	scatter.clearance = 1.0
	scatter.playable_only = true
	scatter.collision_radius = 0.3
	_root.add_child(scatter)
	var first := scatter.transforms.duplicate()
	assert_eq(first.size(), 120, "all copies placed")
	scatter.build()
	assert_eq(scatter.transforms, first, "the same seed gives the same layout")
	var not_clear := 0
	var off_ground := 0
	var closest := INF
	for i in first.size():
		var at: Vector3 = first[i].origin
		if not _terrain.is_clear(at.x, at.z, 1.0, true):
			not_clear += 1
		if absf(at.y - (_terrain.get_height(at.x, at.z) - scatter.sink)) > 0.001:
			off_ground += 1
		for j in range(i + 1, first.size()):
			var other: Vector3 = first[j].origin
			closest = minf(closest, Vector2(at.x, at.z).distance_to(Vector2(other.x, other.z)))
	assert_eq(not_clear, 0, "every copy keeps clear")
	assert_eq(off_ground, 0, "every copy is on the ground")
	assert_true(closest >= 3.0, "copies are at least min_distance apart (closest: %.2f)" % closest)
	var colliders: StaticBody3D = scatter.get_node("Colliders")
	assert_eq(colliders.get_child_count(), 120, "a collider per copy")
	scatter.random_seed = 2
	scatter.build()
	assert_ne(scatter.transforms, first, "another seed gives another layout")
	scatter.free()
	assert_no_new_orphans("rebuilds free the copies they replace")


func test_a_terrain_can_sit_anywhere() -> void:
	var holder := Node3D.new()
	holder.position = Vector3(500, 7, -300)
	var terrain := Terrain.new()
	terrain.size = Vector2(20, 20)
	terrain.playable_area = Rect2(490, -310, 20, 20)
	terrain.features_root = ^""
	holder.add_child(terrain)
	_root.add_child(holder)
	await wait_physics_frames(2)
	var mesh: MeshInstance3D = terrain.get_node("Mesh")
	var bounds := mesh.global_transform * mesh.get_aabb()
	assert_almost_eq(bounds.get_center().x, 500.0, 0.01, "centred on the node's x")
	assert_almost_eq(bounds.get_center().z, -300.0, 0.01, "centred on the node's z")
	assert_almost_eq(_ray_height(503, -297), terrain.get_height(503, -297), 0.01, "collision in place")
	holder.free()
