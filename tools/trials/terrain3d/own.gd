extends SceneTree
## The other path (#247): how long our own Terrain (scripts/world/terrain/)
## takes to build one 512 m chunk, and how long the parts a chunk of a larger
## world would need take. It runs in the game's project, not in this one:
##
##     godot --headless --path <repo> -s tools/trials/terrain3d/own.gd

const SIDE := 512.0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var result := {}
	for cell: float in [2.0, 1.0]:
		var terrain: Node3D = load("res://scripts/world/terrain/terrain.gd").new()
		terrain.size = Vector2(SIDE, SIDE)
		terrain.cell_size = cell
		terrain.playable_area = Rect2(-SIDE, -SIDE, 2 * SIDE, 2 * SIDE)
		var ram := _ram_mb()
		var start := Time.get_ticks_usec()
		root.add_child(terrain)
		result["today_%d_m_cells" % cell] = {"seconds": _since(start), "ram_mb": _ram_mb() - ram}
		terrain.free()
		result["from_a_heightmap_%d_m_cells" % cell] = _chunk(cell)
	print("RESULT ", JSON.stringify({"step": "own", "result": result}))
	quit()


func _since(start: int) -> float:
	return (Time.get_ticks_usec() - start) / 1e6


func _ram_mb() -> float:
	var status := FileAccess.open("/proc/self/status", FileAccess.READ)
	for i in 40:
		var line := status.get_line()
		if line.begins_with("VmRSS:"):
			return line.to_int() / 1024.0
	return NAN


## A chunk whose heights are there already, as the world tool would store
## them: a smooth-shaded mesh with shared vertices, and a HeightMapShape3D.
func _chunk(cell: float) -> Dictionary:
	var n := int(SIDE / cell) + 1
	var noise := FastNoiseLite.new()
	var heights := PackedFloat32Array()
	heights.resize(n * n)
	for i in n * n:
		heights[i] = 8.0 * noise.get_noise_2d(i % n * cell, i / n * cell)
	var start := Time.get_ticks_usec()
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	vertices.resize(n * n)
	normals.resize(n * n)
	for row in n:
		for column in n:
			var i := row * n + column
			vertices[i] = Vector3(column * cell, heights[i], row * cell)
			var west := heights[i - 1] if column > 0 else heights[i]
			var east := heights[i + 1] if column < n - 1 else heights[i]
			var north := heights[i - n] if row > 0 else heights[i]
			var south := heights[i + n] if row < n - 1 else heights[i]
			normals[i] = Vector3(west - east, 2.0 * cell, north - south).normalized()
	var indices := PackedInt32Array()
	indices.resize((n - 1) * (n - 1) * 6)
	var at := 0
	for row in n - 1:
		for column in n - 1:
			var i := row * n + column
			for corner: int in [i, i + 1, i + n + 1, i, i + n + 1, i + n]:
				indices[at] = corner
				at += 1
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mesh_s := _since(start)
	start = Time.get_ticks_usec()
	var shape := HeightMapShape3D.new()
	shape.map_width = n
	shape.map_depth = n
	shape.map_data = heights
	return {"mesh_s": mesh_s, "collision_s": _since(start)}
