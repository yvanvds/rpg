extends RefCounted
## How one goes round what stands in a room, for who sends the real player through a house: tools/worldgen/walk_towns.gd and tests/house_test.gd.


## Where one turns on the way to [param point] on the same floor, when something stands between: a chimney, a stair, the end of a wall. [] when nothing does.
static func turns(player: CollisionObject3D, point: Vector3) -> Array[Vector3]:
	var space := player.get_world_3d().direct_space_state
	var from := player.global_position
	var body := PhysicsShapeQueryParameters3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.31
	# From what one steps over to the head of the tallest.
	shape.height = 2.02
	body.shape = shape
	body.exclude = [player.get_rid()]
	var is_free := func(at: Vector3) -> bool:
		body.transform.origin = at + Vector3.UP * (0.4 + shape.height / 2.0)
		if not space.intersect_shape(body, 1).is_empty():
			return false
		# And there is a floor under it: no well of a stair.
		return not space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.4, at + Vector3.DOWN * 0.5, 1, [player.get_rid()])).is_empty()
	var is_clear := func(a: Vector3, b: Vector3) -> bool:
		var parts := ceili(a.distance_to(b) / 0.15)
		for i in range(1, parts):
			if not is_free.call(a.lerp(b, float(i) / parts)):
				return false
		return true
	if is_clear.call(from, point):
		return []
	const CELL := 0.125
	var grid := AStarGrid2D.new()
	var box := Rect2(from.x, from.z, 0.0, 0.0).expand(Vector2(point.x, point.z)).grow(4.0)
	grid.region = Rect2i(0, 0, ceili(box.size.x / CELL), ceili(box.size.y / CELL))
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	var at_cell := func(cell: Vector2i) -> Vector3: return Vector3(box.position.x + cell.x * CELL, maxf(from.y, point.y), box.position.y + cell.y * CELL)
	var cell_of := func(at: Vector3) -> Vector2i: return Vector2i(((Vector2(at.x, at.z) - box.position) / CELL).round())
	var ends: Array[Vector2i] = [cell_of.call(from), cell_of.call(point)]
	for x in grid.region.size.x:
		for y in grid.region.size.y:
			var cell := Vector2i(x, y)
			grid.set_point_solid(cell, cell not in ends and not is_free.call(at_cell.call(cell)))
	var ways: Array[Vector3] = []
	ways.assign(grid.get_id_path(ends[0], ends[1]).map(at_cell))
	# Straight on for as long as one can.
	var found: Array[Vector3] = []
	var here := from
	while not ways.is_empty() and not is_clear.call(here, point):
		var next := 0
		for i in ways.size():
			if is_clear.call(here, ways[i]):
				next = i
		here = ways[next]
		found.append(here)
		ways = ways.slice(next + 1)
	return found
