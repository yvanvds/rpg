extends GutTest
## The base body's file, assets/characters/base_body/base_body.glb, as
## tools/blender/build_base_body.py wrote it (docs/DESIGN.md, "Player
## character"). An asset test (#237): the player's model is tested as the
## game uses it in tests/test_base_body.gd.

const BASE_BODY_GLB := "res://assets/characters/base_body/base_body.glb"


## Blender leaves the optional byteOffset out of sparse accessors; VTK's glTF
## loader (the f3d thumbnailer in file managers) then drops them and crashes.
## build_base_body.py writes it in (fill_sparse_byte_offsets(); #48).
func test_the_glb_gives_every_sparse_accessor_a_byte_offset() -> void:
	var data := FileAccess.get_file_as_bytes(BASE_BODY_GLB)
	assert_eq(data.slice(0, 4).get_string_from_ascii(), "glTF", "a binary glTF")
	assert_eq(data.slice(16, 20).get_string_from_ascii(), "JSON", "its first chunk is the JSON")
	var gltf: Dictionary = JSON.parse_string(data.slice(20, 20 + data.decode_u32(12)).get_string_from_utf8())
	var sparse := 0
	var missing: Array[String] = []
	for i in gltf.accessors.size():
		var accessor: Dictionary = gltf.accessors[i]
		if accessor.has("sparse"):
			sparse += 1
			for part in ["indices", "values"]:
				if not accessor.sparse[part].has("byteOffset"):
					missing.append("accessor %d %s" % [i, part])
	assert_gt(sparse, 0, "the blend shapes are sparse accessors")
	assert_eq(missing.size(), 0, "sparse parts without a byteOffset, e.g. %s" % [missing.slice(0, 3)])
