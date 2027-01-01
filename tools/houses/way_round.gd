extends RefCounted
## How one goes round what stands in a room, for who sends the real player through a house: tools/worldgen/walk_towns.gd and tests/house_test.gd.


## How high the head of the tallest is.
const TALLEST := 2.42


## What says of a place whether one can stand there; [method turns] tells the rest.
static func freedom(player: CollisionObject3D, steps_over := 0.4, on_floor := Callable(), tall := TALLEST) -> Callable:
	var space := player.get_world_3d().direct_space_state
	var body := PhysicsShapeQueryParameters3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.31
	# From what one steps over to the head.
	shape.height = tall - steps_over
	body.shape = shape
	body.exclude = [player.get_rid()]
	return func(there: Vector3) -> bool:
		var at: Vector3 = on_floor.call(there) if on_floor.is_valid() else there
		if is_nan(at.y):
			return false
		body.transform.origin = at + Vector3.UP * (steps_over + shape.height / 2.0)
		if not space.intersect_shape(body, 1).is_empty():
			return false
		# And there is a floor under it: no well of a stair.
		return on_floor.is_valid() or not space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.4, at + Vector3.DOWN * 0.5, 1, [player.get_rid()])).is_empty()


## Whether one can go straight from [param a] to [param b], by what [param is_free] says of the places between.
static func is_clear(is_free: Callable, a: Vector3, b: Vector3) -> bool:
	var parts := ceili(a.distance_to(b) / 0.15)
	for i in range(1, parts):
		if not is_free.call(a.lerp(b, float(i) / parts)):
			return false
	return true


## Where one turns on the way to [param point] on the same floor, when something stands between: a chimney, a stair, the end of a wall. [] when nothing does. It looks [param looks_round] metres to the side, in
## squares of [param cell], and what is lower than [param steps_over] doesn't count. Out of doors [param on_floor] gives a place as high as the ground is there, or a y of NAN where there is none to walk on.
static func turns(player: CollisionObject3D, point: Vector3, looks_round := 4.0, cell := 0.125, steps_over := 0.4, on_floor := Callable(), tall := TALLEST) -> Array[Vector3]:
	var from := player.global_position
	var is_free := freedom(player, steps_over, on_floor, tall)
	if is_clear(is_free, from, point):
		return []
	var grid := AStarGrid2D.new()
	var box := Rect2(from.x, from.z, 0.0, 0.0).expand(Vector2(point.x, point.z)).grow(looks_round)
	grid.region = Rect2i(0, 0, ceili(box.size.x / cell), ceili(box.size.y / cell))
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	var at_cell := func(square: Vector2i) -> Vector3: return Vector3(box.position.x + square.x * cell, maxf(from.y, point.y), box.position.y + square.y * cell)
	var cell_of := func(at: Vector3) -> Vector2i: return Vector2i(((Vector2(at.x, at.z) - box.position) / cell).round())
	var ends: Array[Vector2i] = [cell_of.call(from), cell_of.call(point)]
	for x in grid.region.size.x:
		for y in grid.region.size.y:
			var square := Vector2i(x, y)
			grid.set_point_solid(square, square not in ends and not is_free.call(at_cell.call(square)))
	var ways: Array[Vector3] = []
	ways.assign(grid.get_id_path(ends[0], ends[1]).map(at_cell))
	# Straight on for as long as one can.
	var found: Array[Vector3] = []
	var here := from
	while not ways.is_empty() and not is_clear(is_free, here, point):
		var next := 0
		for i in ways.size():
			if is_clear(is_free, here, ways[i]):
				next = i
		here = ways[next]
		found.append(here)
		ways = ways.slice(next + 1)
	return found
