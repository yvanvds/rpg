extends SceneTree
## What stands and walks on the terrain (#247): collision near the camera and
## far from it, asking for the height of the ground, holes and navigation.
##
##     godot --headless --fixed-fps 60 -s ground.gd -- <world> <spacing>

const T := preload("trial.gd")
## Mossbrook, where the measurements are made.
const HOME := Vector3(-900, 0, -300)
const CALLS := 200000
const TOWN := 500.0

var _terrain: Terrain3D
var _spot := Node3D.new()


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	root.add_child(_spot)
	_terrain = T.open_world(root, args[0], float(args[1]))
	_terrain.set_collision_target(_spot)
	_terrain.set_clipmap_target(_spot)
	await _go(HOME)
	T.report("heights", _heights())
	T.report("collision", await _collision())
	T.report("npc", await _npc_far_away())
	T.report("hole", _hole())
	T.report("navigation", await _navigation())
	T.report("full_collision", await _full_collision())
	quit()


func _go(to: Vector3) -> void:
	_spot.global_position = _on_ground(to)
	for frame in 3:
		await physics_frame


func _on_ground(at: Vector3) -> Vector3:
	return Vector3(at.x, _terrain.data.get_surface_height(at), at.z)


## The height of whatever a ray from above hits, or NAN.
func _ray(at: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(Vector3(at.x, 1500, at.z), Vector3(at.x, -200, at.z))
	var hit := _terrain.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position.y if hit else NAN


## Nanoseconds for one call, the loop's own time taken off.
func _cost(ask: Callable) -> float:
	var points := PackedVector3Array()
	seed(247)
	for i in CALLS:
		points.append(Vector3(randf_range(-5000, 5000), 0, randf_range(-5000, 3000)))
	var start := Time.get_ticks_usec()
	for at in points:
		pass
	var empty := Time.get_ticks_usec() - start
	start = Time.get_ticks_usec()
	for at in points:
		ask.call(at)
	return (Time.get_ticks_usec() - start - empty) * 1000.0 / CALLS


func _heights() -> Dictionary:
	return {
		"get_height_ns": _cost(_terrain.data.get_height),
		"get_surface_height_ns": _cost(_terrain.data.get_surface_height),
		"get_normal_ns": _cost(_terrain.data.get_normal),
	}


func _collision() -> Dictionary:
	var result := {"radius_m": _terrain.collision.radius * _terrain.vertex_spacing}
	var worst := {"get_surface_height": 0.0, "get_height": 0.0}
	for i in 4000:
		var at := HOME + Vector3(randf_range(-40, 40), 0, randf_range(-40, 40))
		var hit := _ray(at)
		for ask: String in worst:
			worst[ask] = maxf(worst[ask], absf(hit - _terrain.data.call(ask, at)))
	result["ray_differs_most_m"] = worst
	for distance: float in [50, 100, 150, 200, 1000]:
		result["ray_hits_at_%d_m" % distance] = is_finite(_ray(HOME + Vector3(distance, 0, 0)))
	# What a step to the next 16 cells costs, and a jump to somewhere else.
	for step: Array in [["step", 16.0 * _terrain.vertex_spacing], ["jump", 700.0]]:
		var total := 0
		for i in 20:
			_spot.global_position.x += step[1]
			var start := Time.get_ticks_usec()
			_terrain.collision.update()
			total += Time.get_ticks_usec() - start
		result[step[0] + "_ms"] = total / 20000.0
	await _go(HOME)
	return result


## An NPC with the game's body, 1 km from the player, left to physics.
func _npc_far_away() -> Dictionary:
	var npc := CharacterBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.shape.radius = 0.4
	shape.shape.height = 2.0
	shape.position.y = 1.0
	npc.add_child(shape)
	root.add_child(npc)
	var start := _on_ground(HOME + Vector3(1000, 0, 0))
	npc.global_position = start
	for frame in 120:
		npc.velocity.y -= 9.8 / 60.0
		npc.move_and_slide()
		await physics_frame
	var fell := start.y - npc.global_position.y
	npc.queue_free()
	return {"falls_in_2_s_m": fell}


func _hole() -> Dictionary:
	var middle := T.HOLE + Vector3(5, 0, 5)
	_spot.global_position = Vector3(middle.x, 80, middle.z)
	_terrain.collision.update()
	var inside := AABB(Vector3(middle.x - 1.5, 0, middle.z - 1.5), Vector3(3, 200, 3))
	return {"navigation_triangles_in_hole": _terrain.generate_nav_mesh_source_geometry(inside, false).size() / 3,
			"ray_in_hole": str(_ray(middle)), "ray_beside_it": _ray(T.HOLE + Vector3(0.5, 0, 0.5)),
			"surface_height_in_hole": str(_terrain.data.get_surface_height(middle))}


func _nav_mesh(at: Vector3, side: float) -> NavigationMesh:
	var mesh := NavigationMesh.new()
	# As the village's.
	mesh.cell_size = 0.25
	mesh.cell_height = 0.25
	mesh.agent_height = 2.0
	mesh.agent_radius = 0.5
	mesh.agent_max_climb = 0.25
	mesh.agent_max_slope = 45.0
	mesh.filter_ledge_spans = true
	mesh.filter_baking_aabb = AABB(Vector3(at.x - side / 2, -200, at.z - side / 2), Vector3(side, 1500, side))
	return mesh


func _navigation() -> Dictionary:
	var result := {}
	for side: float in [TOWN, 256.0, 128.0]:
		var mesh := _nav_mesh(HOME, side)
		var start := Time.get_ticks_usec()
		var faces := _terrain.generate_nav_mesh_source_geometry(mesh.filter_baking_aabb, false)
		var source := (Time.get_ticks_usec() - start) / 1000.0
		var geometry := NavigationMeshSourceGeometryData3D.new()
		geometry.add_faces(faces, Transform3D.IDENTITY)
		start = Time.get_ticks_usec()
		NavigationServer3D.bake_from_source_geometry_data(mesh, geometry)
		var bake := (Time.get_ticks_usec() - start) / 1000.0
		# Putting it in the world: what the frame pays on the main thread.
		var region := NavigationRegion3D.new()
		root.add_child(region)
		start = Time.get_ticks_usec()
		region.navigation_mesh = mesh
		var hand_over := (Time.get_ticks_usec() - start) / 1000.0
		# The map takes it in on a thread of its own.
		var path := PackedVector3Array()
		start = Time.get_ticks_usec()
		while path.is_empty() and Time.get_ticks_usec() - start < 5e6:
			await physics_frame
			path = NavigationServer3D.map_get_path(region.get_navigation_map(),
					_on_ground(HOME + Vector3(-side, 0, -side) * 0.45), _on_ground(HOME + Vector3(side, 0, side) * 0.45), true)
		result["%d_m" % side] = {"triangles": faces.size() / 3, "source_ms": source, "bake_ms": bake,
				"polygons": mesh.get_polygon_count(), "hand_over_ms": hand_over, "path_points": path.size(),
				"usable_after_ms": (Time.get_ticks_usec() - start) / 1000.0}
		region.queue_free()
		await physics_frame
	return result


## A shape for every region, for the whole world.
func _full_collision() -> Dictionary:
	var ram := T.ram_mb().x
	var start := Time.get_ticks_usec()
	_terrain.collision.mode = Terrain3DCollision.FULL_GAME
	var took := (Time.get_ticks_usec() - start) / 1e6
	await physics_frame
	return {"seconds": took, "ram_mb": T.ram_mb().x - ram, "ray_hits_at_1000_m": is_finite(_ray(HOME + Vector3(1000, 0, 0)))}
