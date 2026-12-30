extends SceneTree
## Builds the bridges of living roots (#464; docs/design/trees-and-foliage.md, "The bridges of roots"), which [RootBridges] puts in the world: of each that is in
## data/world/root_bridges.json a scene, res://assets/bridges/<id>.scn, with its wood and its twigs in three levels of detail, and what is solid. Its shape is made by
## tools/root_bridge_shape.gd for its own place, so this needs the detailed ground of the built world (tools/worldgen/build_ground.py), in world_build/ground/. The trees at its ends are
## placed by tools/worldgen/build_groves.py.
##
## Each is an asset of its own (tools/asset_manifest.json), with the rules for --only, --all and --force of tools/asset_manifest.gd. Run from the repo root:
##
##     godot --headless -s tools/generate_root_bridges.gd -- --only tarnhold_roots

const AssetManifest := preload("res://tools/asset_manifest.gd")
const Shape := preload("res://tools/root_bridge_shape.gd")
const BuiltRegions := preload("res://tools/worldgen/built_regions.gd")
const GROUND := "res://world_build/ground"
## Metres from where on each level of detail is drawn, and to where the last one is.
const RANGES: Array[float] = [0.0, 32.0, 75.0, 320.0]


func _init() -> void:
	var owned := {}
	var all := {}
	for bridge in RootBridges.read():
		owned[bridge.id] = [RootBridges.SCENE % bridge.id]
		all[bridge.id] = bridge
	var manifest: RefCounted = AssetManifest.open()
	var ids: Variant = manifest.select("generate_root_bridges.gd", owned, OS.get_cmdline_user_args())
	if ids == null:
		quit(1)
		return
	var land := Land.new(GROUND)
	if not land.problem.is_empty():
		printerr("generate_root_bridges.gd: %s: build the ground first (tools/worldgen/build_ground.py)" % land.problem)
		quit(1)
		return
	var written: Array = []
	for id: String in ids:
		var bridge := make(all[id], land.high)
		var scene := PackedScene.new()
		scene.pack(bridge)
		if ResourceSaver.save(scene, RootBridges.SCENE % id, ResourceSaver.FLAG_COMPRESS) != OK:
			printerr("generate_root_bridges.gd: could not write %s" % RootBridges.SCENE % id)
			quit(1)
			return
		written.append(RootBridges.SCENE % id)
		print("generate_root_bridges.gd: wrote %s, triangles per LOD %s" % [id, TreeField.meshes_of(bridge).map(func(mesh: ArrayMesh) -> int:
				return range(mesh.get_surface_count()).reduce(func(sum: int, i: int) -> int: return sum + mesh.surface_get_array_index_len(i) / 3, 0))])
		bridge.free()
	manifest.record(written, "res://tools/generate_root_bridges.gd")
	quit()


## The bridge that [param data] describes, on ground whose height at (x, z) in the world [param high] gives.
static func make(data: Dictionary, high: Callable) -> ProceduralTree:
	var kinds: Dictionary = BuiltRegions.read_json(RootBridges.FILE).kinds
	var stands := RootBridges.place_of(data)
	var shape := Shape.new(data, func(x: float, z: float) -> float:
		var at := stands * Vector3(x, 0, z)
		return high.call(at.x, at.z) - stands.origin.y)
	var root := ProceduralTree.new()
	root.name = String(data.id).to_pascal_case()
	root.takes_leaf_palette = true
	root.leaf_palette = StringName(data.palette)
	root.set_meta(RootBridges.FLOOR, shape.line())
	for lod in 3:
		var mesh := ArrayMesh.new()
		var tool := SurfaceTool.new()
		tool.create_from_arrays(shape.wood(lod))
		tool.generate_tangents()
		tool.commit(mesh)
		mesh.surface_set_name(0, "wood")
		mesh.surface_set_material(0, load(kinds[data.kind].wood))
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, shape.twigs(lod))
		mesh.surface_set_name(1, "foliage")
		mesh.surface_set_material(1, load(kinds[data.kind].twigs))
		var part := MeshInstance3D.new()
		part.name = "Bridge_LOD%d" % lod
		part.mesh = mesh
		part.visibility_range_begin = RANGES[lod]
		part.visibility_range_end = RANGES[lod + 1]
		root.add_child(part)
		part.owner = root
	var body := StaticBody3D.new()
	body.name = "Body"
	root.add_child(body)
	body.owner = root
	var roots := ConcavePolygonShape3D.new()
	roots.set_faces(shape.solid_roots())
	roots.backface_collision = true
	var shapes: Array[Shape3D] = [roots]
	for corners in shape.blocks():
		var block := ConvexPolygonShape3D.new()
		block.points = corners
		shapes.append(block)
	for each in shapes:
		var solid := CollisionShape3D.new()
		solid.name = "Roots" if each == roots else "Block%d" % body.get_child_count()
		solid.shape = each
		body.add_child(solid)
		solid.owner = root
	return root


## The detailed ground in the files that tools/worldgen/tiles.py writes.
class Land:
	var problem := ""
	var _folder: String
	var _facts: Dictionary
	var _tiles: Dictionary[Vector2i, PackedFloat32Array] = {}

	func _init(folder: String) -> void:
		_folder = folder
		if not FileAccess.file_exists(folder.path_join("ground.json")):
			problem = "there is no ground in %s" % folder
			return
		_facts = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("ground.json")))

	## The height of the ground at a place in the world.
	func high(x: float, z: float) -> float:
		var at := Vector2(x, z) / float(_facts.pixel)
		var corner := at.floor()
		var part := at - corner
		return lerpf(lerpf(_at(corner), _at(corner + Vector2(1, 0)), part.x), lerpf(_at(corner + Vector2(0, 1)), _at(corner + Vector2(1, 1)), part.x), part.y)

	func _at(vertex: Vector2) -> float:
		var step := roundi(_facts.tile / _facts.pixel)
		var from := Vector2i(vertex) + Vector2i.ONE * roundi(_facts.size / 2.0 / _facts.pixel)
		var tile := from / step
		if tile not in _tiles:
			var file := FileAccess.open(_folder.path_join("height_x%dz%d.npy" % [tile.x, tile.y]), FileAccess.READ)
			# What NumPy writes: 8 bytes, how long its description is, that, and the numbers row by row.
			file.seek(8)
			var starts := 10 + file.get_16()
			file.seek(starts)
			_tiles[tile] = file.get_buffer(file.get_length() - starts).to_float32_array()
		var here := from - tile * step
		return _tiles[tile][here.y * (step + 1) + here.x]
