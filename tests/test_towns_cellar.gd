extends "res://tests/towns_test.gd"
## A house with a cellar stands in the world (#510; docs/design/world-building.md, "The towns"): the Merrydews', in the game on a small world with a slope.
##
## - No earth is in the cellar, and right beside its walls there is all of it: what is solid and drawn ([CellarGround]), and what [GroundHeight] says.
## - One walks down its stair and up again, and a game saved there goes on there.

const WayRound := preload("res://tools/houses/way_round.gd")
## How near what is solid is to what is drawn (GroundHeight).
const NEAR := 0.06


func _init() -> void:
	_kind = "merrydew"


## What is solid from [param at] straight down to [param low]: {} when nothing is.
func _under(at: Vector3, low: float) -> Dictionary:
	return _continent.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at, Vector3(at.x, low, at.z), 1, [_continent.player.get_rid()]))


func _is_ground(hit: Dictionary) -> bool:
	return not hit.is_empty() and (hit.collider is Terrain3D or hit.collider.get_parent() is CellarGround)


func test_the_ground_is_left_out_in_the_cellar_and_nowhere_else() -> void:
	await _start("with", "merrydew.long_cellar")
	var house := _house()
	assert_eq(house.cellars().size(), 1)
	var cellar := house.cellars()[0]
	var in_it := 0
	var beside := 0
	var wrong := []
	for x in range(-24, 25):
		for z in range(-40, 1):
			var at := house.transform * Vector3(x * 0.4, 0.0, z * 0.4)
			var is_in := Geometry2D.is_point_in_polygon(Vector2(at.x, at.z), cellar)
			var ground := _ground(at.x)
			# All that is solid there, one under the other.
			var found := []
			var from := Vector3(at.x, ground + 3.0, at.z)
			for i in 12:
				var hit := _under(from, _level - 2.7)
				if hit.is_empty():
					break
				if _is_ground(hit):
					found.append(hit.position.y)
				from.y = hit.position.y - 0.01
			in_it += int(is_in)
			beside += int(not is_in)
			if is_in != found.is_empty() or not is_in and absf(found[0] - ground) > NEAR:
				wrong.append([x * 0.4, z * 0.4, found, ground])
			if absf(GroundHeight.at(_continent.terrain, at) - ground) > NEAR or not GroundHeight.normal_at(_continent.terrain, at).is_equal_approx(Vector3(-0.04, 1.0, 0.0).normalized()):
				wrong.append(["the height, or the way it faces", x * 0.4, z * 0.4])
	assert_gt(in_it, 250)
	assert_gt(beside, 1000)
	assert_eq(wrong, [])


func test_what_was_put_back_is_drawn_where_it_is_solid() -> void:
	await _start("with", "merrydew.long_cellar")
	var beside := _continent.towns.get_node(^"BesideCellars")
	assert_eq(beside.get_child_count(), 1, "one for the cellar")
	var body: StaticBody3D = beside.get_child(0)
	var solid := (body.get_child(0) as CollisionShape3D).shape as ConcavePolygonShape3D
	var seen := body.get_child(1) as MeshInstance3D
	assert_eq(seen.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX], solid.get_faces())
	assert_gt(seen.visibility_range_end, 104.0 * sqrt(2.0), "as far as the shader has the hole")


func test_kilometres_away_nothing_is_lost() -> void:
	# What is left of the ground in and beside a cellar is all that its holes took.
	var turned := Transform2D(0.3, Vector2(-7105.3, 6391.7))
	var cellar := turned * PackedVector2Array([Vector2(-3.7, -3.5), Vector2(3.8, -3.5), Vector2(3.8, 3.5), Vector2(-3.7, 3.5)])
	var holes: Dictionary[Vector2i, bool] = {}
	CellarGround._find_holes(cellar, SPACING, holes)
	var done := {}
	var in_it := 0.0
	var beside := 0.0
	for hole in holes:
		for triangle in CellarGround._triangles_at(hole):
			if done.has(triangle):
				continue
			done[triangle] = true
			var corners := PackedVector3Array(triangle.map(func(vertex: Vector2i) -> Vector3: return Vector3(vertex.x * SPACING, vertex.x * 0.1, vertex.y * SPACING)))
			for part in Geometry2D.intersect_polygons(PackedVector2Array(Array(corners).map(func(at: Vector3) -> Vector2: return Vector2(at.x, at.z))), cellar):
				in_it += CellarGround._area(part)
			var faces := PackedVector3Array()
			CellarGround._put_back(corners, [cellar], cellar[0], faces)
			for i in range(0, faces.size(), 3):
				var across := (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i])
				assert_gt(across.y, 0.0, "it is solid from above")
				beside += across.y / 2.0
	assert_almost_eq(in_it, 7.5 * 7.0, 0.05, "all of the cellar is open")
	assert_almost_eq(in_it + beside, done.size() * SPACING * SPACING / 2.0, 0.05)


## Walks to [param point], round what stands between when it [param goes_round]. Returns what went wrong, or "".
func _walk_to(point: Vector3, goes_round := false) -> String:
	var player := _continent.player
	for at: Vector3 in WayRound.turns(player, point) if goes_round else []:
		var wrong := await _walk_to(at)
		if not wrong.is_empty():
			return wrong
	Input.action_press(&"move_forward")
	var problem := ""
	for frame in 600:
		var to := point - player.global_position
		to.y = 0.0
		if to.length() < 0.2:
			Input.action_release(&"move_forward")
			return problem
		player.camera_yaw = atan2(-to.x, -to.z)
		await get_tree().physics_frame
		if _continent.falls > 0:
			problem = "fell through at %s" % player.global_position
	Input.action_release(&"move_forward")
	return "stuck at %s on the way to %s" % [player.global_position, point]


func test_one_walks_down_and_up_again_and_goes_on_there() -> void:
	await _start("with", "merrydew.brewhouse")
	var house := _house().house
	var stair: Dictionary = house.stairs.filter(func(one: Dictionary) -> bool: return one.from == "long_cellar")[0]
	var before: Vector3 = stair.top + (stair.top - stair.foot).slide(Vector3.UP).normalized() * 0.6
	var down := [house.to_global(before), house.to_global(stair.top), house.to_global(stair.foot), house.middle_of("long_cellar")]
	for i in down.size():
		# On the stair itself, straight.
		assert_eq(await _walk_to(down[i], i in [0, 3]), "")
	assert_eq(_in_room(), "long_cellar")
	assert_true(_continent.player.is_on_floor())
	assert_null(_continent.player.water.at(_continent.player.global_position))
	assert_almost_eq(_continent.player.global_position.y, _house().stand_in("long_cellar").y, 0.05)
	var place := _continent.player.global_position
	await _close_and_go_on()
	assert_almost_eq(_continent.player.global_position, place, Vector3.ONE * 0.03, "a game saved in the cellar goes on there")
	await wait_seconds(0.5)
	assert_eq(_in_room(), "long_cellar", "and there one stays")
	assert_true(_continent.player.is_on_floor())
	down.reverse()
	for i in down.size():
		# On the stair itself, straight.
		assert_eq(await _walk_to(down[i], i in [0, 1]), "")
	assert_eq(_in_room(), "brewhouse")
	assert_eq(_continent.falls, 0)
