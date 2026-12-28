extends SceneTree
## Builds the rocks (#417; docs/design/trees-and-foliage.md, "Rocks"), which RockField draws: of each of [constant KINDS] a scene,
## res://assets/rocks/<id>.scn, with three meshes from the most to the least detail (*_LOD0 to *_LOD2), and the first of them as the shape in which it is solid, so
## that one stands on what one sees.
##
## Some are CC0 scans, of which this takes the models from the cache of tools/generate_rock_scans.py: run that first. The others are
## shapes that tools/generate_rock_shapes.py makes; this runs it for one that is not in its cache.
##
## The ground at each is y = 0; what is below that is for a slope. How large each is, and the mossy ones of assets/fallen/ too, goes to
## res://assets/rocks/sizes.json, for tools/worldgen/rocks.py.
##
## Each is an asset of its own (tools/asset_manifest.json), with the rules for --only, --all and --force of tools/asset_manifest.gd.
## Run from the repo root:
##
##     godot --headless -s tools/generate_rocks.gd -- --only slate_rib

const AssetManifest := preload("res://tools/asset_manifest.gd")
const Fallen := preload("res://tools/generate_fallen.gd")
const OUT := "res://assets/rocks/%s.scn"
const MATERIAL := "res://assets/rocks/%s.tres"
const SIZES := "res://assets/rocks/sizes.json"
const SHAPES := ".cache/rpg-worldgen/shapes"
## The most triangles of the three meshes: of a stone, of a block, of what is as large as a house, and of what one sees from afar.
const STONE: Array[int] = [1500, 420, 110]
const BLOCK: Array[int] = [5200, 1600, 420]
const HOUSE: Array[int] = [13000, 4200, 1100]
const LANDMARK: Array[int] = [24000, 8000, 2600]
## How much of a scanned one is in the ground.
const BURIED := 0.22
## Id -> its triangles, and for a scan which one, the node in it, how much larger than life it is made and its material. The material of the others is that of their family, the first part of their id.
const KINDS := {
	"granite_a": {"triangles": BLOCK, "scan": "namaqualand_boulder_03"},
	"granite_b": {"triangles": BLOCK, "scan": "namaqualand_boulder_04"},
	"granite_c": {"triangles": BLOCK, "scan": "namaqualand_boulder_02"},
	"granite_d": {"triangles": STONE, "grown": 2.0, "scan": "namaqualand_boulders_01", "node": "_a"},
	"granite_e": {"triangles": STONE, "grown": 2.0, "scan": "namaqualand_boulders_01", "node": "_b", "material": "granite_d"},
	"granite_tor": {"triangles": HOUSE},
	"granite_split": {"triangles": BLOCK},
	"granite_house": {"triangles": HOUSE},
	"granite_spire": {"triangles": HOUSE},
	"granite_balance": {"triangles": LANDMARK},
	"granite_arch": {"triangles": LANDMARK},
	"slate_plate_a": {"triangles": STONE},
	"slate_plate_b": {"triangles": STONE},
	"slate_stone": {"triangles": STONE},
	"slate_upright_a": {"triangles": STONE},
	"slate_upright_b": {"triangles": BLOCK},
	"slate_rib": {"triangles": HOUSE},
	"slate_needle": {"triangles": HOUSE},
	"iron_a": {"triangles": BLOCK, "scan": "boulder_01"},
	"iron_b": {"triangles": STONE, "scan": "namaqualand_boulder_06"},
	"iron_c": {"triangles": STONE, "grown": 3.5, "scan": "rock_07"},
	"iron_d": {"triangles": STONE, "grown": 7.0, "scan": "rock_09"},
	"iron_block": {"triangles": BLOCK},
	"iron_ledge": {"triangles": HOUSE},
	"iron_butte": {"triangles": HOUSE},
	"iron_arch": {"triangles": LANDMARK},
	"sand_a": {"triangles": STONE, "scan": "namaqualand_boulder_05"},
	"sand_slab": {"triangles": STONE},
	"sand_hoodoo_a": {"triangles": HOUSE},
	"sand_hoodoo_b": {"triangles": HOUSE},
	"sand_mushroom": {"triangles": HOUSE},
	"sand_yardang": {"triangles": HOUSE},
	"sand_dome": {"triangles": HOUSE},
	"sand_arch": {"triangles": LANDMARK},
	"sand_balance": {"triangles": LANDMARK},
	"coast_a": {"triangles": BLOCK, "scan": "coast_rocks_05"},
	"coast_round_a": {"triangles": STONE},
	"coast_round_b": {"triangles": STONE},
	"coast_ledge": {"triangles": HOUSE},
	"coast_stack_a": {"triangles": HOUSE},
	"coast_stack_b": {"triangles": LANDMARK},
	"coast_arch": {"triangles": LANDMARK},
}
## The mossy ones of the woods (tools/generate_fallen.gd), which also lie where no tree does.
const MOSSY: Array[String] = ["boulder_a", "boulder_b", "boulder_c", "boulder_d", "boulder_e", "boulder_f", "boulder_g", "boulder_h", "crag_a", "crag_b", "crag_c"]
## In how many directions from its origin the foot of one is measured, and up to how high above the ground.
const WAYS := 16
const FOOT := 0.4


func _init() -> void:
	var owned := {}
	for id: String in KINDS:
		owned[id] = [OUT % id]
	var manifest: RefCounted = AssetManifest.open()
	var build: Variant = manifest.select("generate_rocks.gd", owned, OS.get_cmdline_user_args())
	if build == null:
		quit(1)
		return
	var written: Array = []
	for id: String in build:
		var rock := make(id)
		if rock == null:
			quit(1)
			return
		var scene := PackedScene.new()
		scene.pack(rock)
		if ResourceSaver.save(scene, OUT % id, ResourceSaver.FLAG_COMPRESS) != OK:
			printerr("generate_rocks.gd: could not write %s" % OUT % id)
			quit(1)
			return
		written.append(OUT % id)
		var triangles := TreeField.meshes_of(rock).map(func(mesh: ArrayMesh) -> int: return mesh.surface_get_array_index_len(0) / 3)
		var box: AABB = TreeField.meshes_of(rock)[0].get_aabb()
		print("generate_rocks.gd: wrote %s, %s triangles, from %.2v to %.2v" % [id, triangles, box.position, box.end])
		rock.free()
	var sizes := {}
	for id: String in KINDS.keys() + MOSSY:
		var path := RockField.scene_of(id)
		if ResourceLoader.exists(path):
			var rock: Node3D = (ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
			sizes[id] = measured(TreeField.meshes_of(rock)[0])
			rock.free()
	var file := FileAccess.open(SIZES, FileAccess.WRITE)
	file.store_string("{\n%s\n}\n" % ",\n".join(sizes.keys().map(func(id: String) -> String: return "\t\"%s\": %s" % [id, JSON.stringify(sizes[id])])))
	file.close()
	manifest.record(written + [SIZES], "res://tools/generate_rocks.gd")
	quit()


## The scene of the kind [param id], or null when it can't be made.
static func make(id: String) -> Node3D:
	var how: Dictionary = KINDS[id]
	var arrays := _scanned(how) if how.has("scan") else _shape(id)
	if arrays.is_empty():
		return null
	var root := Node3D.new()
	root.name = id.to_pascal_case()
	for level in 3:
		var few := Fallen._simplified(arrays, how.triangles[level])
		few[Mesh.ARRAY_COLOR] = null
		var mesh := ArrayMesh.new()
		var tool := SurfaceTool.new()
		tool.create_from_arrays(few)
		if how.has("scan"):
			tool.generate_tangents()
		tool.commit(mesh)
		mesh.surface_set_material(0, load(MATERIAL % how.get("material", id if how.has("scan") else id.get_slice("_", 0))))
		var part := MeshInstance3D.new()
		part.name = "%s_LOD%d" % [root.name, level]
		part.mesh = mesh
		part.visible = level == 0
		root.add_child(part)
		part.owner = root
	var body := StaticBody3D.new()
	body.name = "Solid"
	root.add_child(body)
	body.owner = root
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	shape.shape = (root.get_child(0) as MeshInstance3D).mesh.create_trimesh_shape()
	body.add_child(shape)
	shape.owner = root
	return root


static func _scanned(how: Dictionary) -> Array:
	var arrays: Array = Fallen._scan(how.scan, how.get("node", ""))
	if arrays.is_empty():
		printerr("generate_rocks.gd: %s is not in ~/%s. Run tools/generate_rock_scans.py --all first." % [how.scan, Fallen.SCANS])
		return []
	var places: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var box := AABB(places[0], Vector3.ZERO)
	for i in places.size():
		places[i] *= how.get("grown", 1.0)
		box = box.expand(places[i]) if i > 0 else AABB(places[0], Vector3.ZERO)
	var off := -box.get_center()
	off.y = -box.position.y - BURIED * box.size.y
	for i in places.size():
		places[i] += off
	arrays[Mesh.ARRAY_VERTEX] = places
	return arrays


## What tools/generate_rock_shapes.py made, with how much sky each corner sees and how much it is an edge in its UV.
static func _shape(id: String) -> Array:
	var path := OS.get_environment("HOME").path_join(SHAPES).path_join(id + ".shape")
	if not FileAccess.file_exists(path):
		var said := []
		if OS.execute(ProjectSettings.globalize_path("res://tools/generate_rock_shapes.py"), ["--only", id], said, true) != 0:
			printerr("generate_rocks.gd: tools/generate_rock_shapes.py --only %s failed: %s" % [id, said])
			return []
	var file := FileAccess.open(path, FileAccess.READ)
	var corners := file.get_32()
	var faces := file.get_32()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = file.get_buffer(12 * corners).to_vector3_array()
	arrays[Mesh.ARRAY_NORMAL] = file.get_buffer(12 * corners).to_vector3_array()
	arrays[Mesh.ARRAY_TEX_UV] = file.get_buffer(8 * corners).to_vector2_array()
	arrays[Mesh.ARRAY_INDEX] = file.get_buffer(12 * faces).to_int32_array()
	return arrays


## How large a rock is, in metres: from where to where it reaches, how far from its origin it reaches at all, and how far near the
## ground, in [constant WAYS] directions, the first along x and then towards z.
static func measured(mesh: ArrayMesh) -> Dictionary:
	var box := mesh.get_aabb()
	var foot := PackedFloat32Array()
	foot.resize(WAYS)
	var reach := 0.0
	for at in mesh.get_faces():
		var away := Vector2(at.x, at.z)
		reach = maxf(reach, away.length())
		if at.y < FOOT and at.y > -FOOT:
			for way in WAYS:
				foot[way] = maxf(foot[way], away.dot(Vector2.from_angle(TAU * way / WAYS)))
	var rounded := func(some: float) -> float: return snappedf(some, 0.01)
	return {
		"high": rounded.call(box.end.y), "deep": rounded.call(-box.position.y), "reach": rounded.call(reach),
		"box": [rounded.call(box.position.x), rounded.call(box.position.z), rounded.call(box.end.x), rounded.call(box.end.z)],
		"foot": Array(foot).map(rounded),
	}
