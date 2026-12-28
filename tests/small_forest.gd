class_name SmallForest
extends RefCounted
## A few trees at given places, in the files that tools/worldgen/build_trees.py writes (docs/design/world-building.md, "The
## trees"), for the tests of what the game does with them (#408).

const CELL := 32.0


## Writes them in the folder [param world], for that [param ground]. [param trees] is a kind -> where such trees stand, each
## as large as its kind is and turned like that. [param lying] is the same for the dead wood and the boulders (#400): a kind -> where such pieces lie,
## each a [Transform3D] with one scale. [param hollows] are those that something can hide in (#426), as trees.json has them.
static func write(world: String, trees: Dictionary, ground := "small", lying := {}, hollows: Array = []) -> void:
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
	var lying_table := PackedInt32Array()
	var pieces := PackedFloat32Array()
	for kind: int in lying.size():
		for lies: Transform3D in lying.values()[kind]:
			var square := Vector2i((Vector2(lies.origin.x, lies.origin.z) / CELL).floor())
			var turned := lies.basis.get_rotation_quaternion()
			lying_table.append_array([square.x, square.y, kind, 0, pieces.size() / FallenField.NUMBERS, 1])
			pieces.append_array([lies.origin.x, lies.origin.y, lies.origin.z, lies.basis.get_scale().x, turned.x, turned.y, turned.z, turned.w, 1.0, 0.9, 0.4, 0.3])
	var folder := world.path_join("trees")
	DirAccess.make_dir_recursive_absolute(folder)
	FileAccess.open(folder.path_join("trees.bin"), FileAccess.WRITE).store_buffer(table.to_byte_array() + numbers.to_byte_array())
	FileAccess.open(folder.path_join("fallen.bin"), FileAccess.WRITE).store_buffer(lying_table.to_byte_array() + pieces.to_byte_array())
	# No crown takes any light.
	var roof := PackedByteArray()
	roof.resize(4 * 4)
	FileAccess.open(folder.path_join("canopy.bin"), FileAccess.WRITE).store_buffer(roof)
	FileAccess.open(folder.path_join("trees.json"), FileAccess.WRITE).store_string(JSON.stringify({"ground": ground, "cell": CELL, "count": count,
			"squares": table.size() / TreeField.ROW, "kinds": trees.keys(), "hollows": hollows,
			"fallen": {"count": pieces.size() / FallenField.NUMBERS, "squares": lying_table.size() / TreeField.ROW, "kinds": lying.keys()}, "canopy": {"x": -64.0, "z": -64.0, "cell": 64.0, "columns": 2, "rows": 2}}))


## A hollow tree for those: at [param place], with its opening to the south.
static func hollow(id: String, place: Vector3, kind := "oak_hollow", holds := "person") -> Dictionary:
	return {"id": id, "forest": "elderwood", "part": "ancient_heart", "kind": kind, "x": place.x, "y": place.y, "z": place.z,
			"wide": 0.6, "high": 2.0, "holds": holds, "looks": [180.0]}
