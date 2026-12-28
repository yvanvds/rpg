class_name SmallRocks
extends RefCounted
## A few rocks at given places, in the files that tools/worldgen/build_rocks.py writes (docs/design/world-building.md, "The rocks"), for the tests of what the
## game does with them (#417).

const CELL := 64.0


## Writes them in the folder [param world], for that [param ground]: [param rocks] is a kind -> where such rocks lie, each a [Transform3D] with one scale. With
## "wonders" for [param what] they are those of tools/worldgen/build_wonders.py (#419).
static func write(world: String, rocks: Dictionary, ground := "small", landmarks: Array = [], what := "rocks") -> void:
	var table := PackedInt32Array()
	var numbers := PackedFloat32Array()
	for kind: int in rocks.size():
		for lies: Transform3D in rocks.values()[kind]:
			var square := Vector2i((Vector2(lies.origin.x, lies.origin.z) / CELL).floor())
			var turned := lies.basis.get_rotation_quaternion()
			table.append_array([square.x, square.y, kind, 0, numbers.size() / FallenField.NUMBERS, 1])
			numbers.append_array([lies.origin.x, lies.origin.y, lies.origin.z, lies.basis.get_scale().x, turned.x, turned.y, turned.z, turned.w, 1.0, 0.9, 0.1])
			# No snow, and level ground: 0, 128 and 128.
			numbers.append_array(PackedByteArray([0, 128, 128, 0x3f]).to_float32_array())
	var folder := world.path_join(what)
	DirAccess.make_dir_recursive_absolute(folder)
	FileAccess.open(folder.path_join(what + ".bin"), FileAccess.WRITE).store_buffer(table.to_byte_array() + numbers.to_byte_array())
	FileAccess.open(folder.path_join("tones.bin"), FileAccess.WRITE).store_buffer(PackedByteArray([127, 127, 127, 200, 100, 50, 127, 127, 127, 127, 127, 127]))
	FileAccess.open(folder.path_join(what + ".json"), FileAccess.WRITE).store_string(JSON.stringify({"ground": ground, "trees": "", "cell": CELL,
			"count": numbers.size() / FallenField.NUMBERS, "squares": table.size() / TreeField.ROW, "kinds": rocks.keys(), "landmarks": landmarks,
			"tones": {"x": -64.0, "z": -64.0, "cell": 64.0, "count": 2}}))
