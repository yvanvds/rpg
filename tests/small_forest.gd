class_name SmallForest
extends RefCounted
## A few trees at given places, in the files that tools/worldgen/build_trees.py writes (docs/design/world-building.md, "The
## trees"), for the tests of what the game does with them (#408).

const CELL := 32.0


## Writes them in the folder [param world], for that [param ground]. [param trees] is a kind -> where such trees stand, each
## as large as its kind is and turned like that.
static func write(world: String, trees: Dictionary, ground := "small") -> void:
	var table := PackedInt32Array()
	var numbers := PackedFloat32Array()
	var count := 0
	for kind: int in trees.size():
		var squares := {}
		for place: Vector3 in trees.values()[kind]:
			squares.get_or_add(Vector2i((Vector2(place.x, place.z) / CELL).floor()), []).append(place)
		for square: Vector2i in squares:
			table.append_array([square.x, square.y, kind, 0, count, squares[square].size()])
			for place: Vector3 in squares[square]:
				numbers.append_array([place.x, place.y, place.z, 0.0, 1.0, 1.0, 1.0, 0.5, 0.4, 0.2, 0.05, 0.0])
				count += 1
	var folder := world.path_join("trees")
	DirAccess.make_dir_recursive_absolute(folder)
	FileAccess.open(folder.path_join("trees.bin"), FileAccess.WRITE).store_buffer(table.to_byte_array() + numbers.to_byte_array())
	# No crown takes any light.
	var roof := PackedByteArray()
	roof.resize(4 * 4)
	FileAccess.open(folder.path_join("canopy.bin"), FileAccess.WRITE).store_buffer(roof)
	FileAccess.open(folder.path_join("trees.json"), FileAccess.WRITE).store_string(JSON.stringify({"ground": ground, "cell": CELL, "count": count,
			"squares": table.size() / TreeField.ROW, "kinds": trees.keys(), "canopy": {"x": -64.0, "z": -64.0, "cell": 64.0, "columns": 2, "rows": 2}}))
