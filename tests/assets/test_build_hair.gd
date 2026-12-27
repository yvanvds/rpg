extends CleanupTest
## The procedural hair tool, tools/blender/build_hair.py (#203;
## docs/design/hair.md), run by Blender into a scratch directory (skipped when
## Blender is not installed). It builds two small styles of its own,
## tests/fixtures/hair/, never the game's: those are approved, so no test
## builds or measures them again (#269). To check one by hand:
## tools/check_asset.gd.
##
## - It builds a valid sidecar for each style (soft, in strands, riding the
##   joints, naming the old ids it replaces), the strand texture they share,
##   and a .glb with the levels of detail the sidecar counts, each within its
##   budget, lighter than the one before, skinned to the base body's rig and
##   carrying body shapes, but none that only move joints (#215). LOD0 thins
##   out to nothing in places. The file is quantized (#211).
##   Its .import tells Godot to make no levels of detail of its own (#315).
## - Hair above the chin follows the head bone alone; below the collar it
##   follows the neck, the spine and the collarbones, not the head or the
##   arms. A beard on the face follows the head (#205).
## - A beard's soft edge is drawn in dots (#225), and a hairstyle without a cap
##   in dots has none. A braid with "mirror" is made on either side (#221).
##   The scalp cap lies off the skin (#222).
## - The same data always gives the same files.
## - A data file with a field it does not know (in a layer, its "cap", a tail's
##   tie, #220), a bun without its rope (#226), a beard's "back" line that does
##   not run from the bottom up (#218), an id that is not its file's name, or a
##   style it does not have, is refused, and says which.

const TOOL := "res://tools/blender/build_hair.py"
const STYLES := "res://tests/fixtures/hair/"
const HAIR := "hair_sample"
const BEARD := "beard_sample"
## Where the two are built once, for the tests that read them (the scratch
## directory is emptied before each test).
const BUILT := "user://test_build_hair/"
## The most triangles a style may have at each level of detail
## (docs/design/hair.md; approved with #202's look).
const BUDGET: Array[int] = [25000, 8000, 2500]
## The neutral body's chin and collar (y, metres; build_hair.py's
## HEAD_DOWN_TO and BODY_FROM): rigid on the head above the one, following
## the body below the other.
const CHIN := 1.64
const COLLAR := 1.49
## The bones hair below the collar may follow (the base body's rig).
const BODY_BONES: Array[String] = ["neck_01", "spine_03", "spine_02", "spine_01", "clavicle_l", "clavicle_r"]
## How far below the collar the sample's braids hang at least (metres), clear of
## its tail, and how far apart the middles of their ends may lie from mirror
## images.
const HANGS := 0.15
const BRAID_SIDE := 0.05
const MIRRORED := 0.01
## The body shapes whose whole move the joints carry, under the hair (#215):
## a style keeps none of them.
const JOINTS_ONLY: Array[String] = ["leg_length_neg", "leg_length_pos", "foot_size_neg", "foot_size_pos"]
## The neutral body's mouth (y, metres): above it, in front of FACE_FRONT
## (z), a beard lies on the face, and follows the head alone.
const MOUTH := 1.60
const FACE_FRONT := 0.1
## The least a hairstyle's scalp cap lies off the skin (metres; build_hair.py
## prints it; #222).
const CAP_CLEAR := 0.0003

static var _built := ""
static var _run_output := []


func before_all() -> void:
	if OS.get_name() == "Windows" or not _has_blender():
		return
	_built = ProjectSettings.globalize_path(BUILT)
	OS.execute("rm", PackedStringArray(["-rf", _built]))
	_run_output = _build(STYLES, _built)


func after_all() -> void:
	super.after_all()
	if _built != "":
		OS.execute("rm", PackedStringArray(["-rf", _built]))


## Builds the styles in [param styles] into [param out]: [exit code, output].
func _build(styles: String, out: String, more: Array = []) -> Array:
	return _blender(TOOL, ["--out", out, "--styles", ProjectSettings.globalize_path(styles)] + more)


func _data(id: String, dir := STYLES) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join(id + ".json")))
	return parsed if parsed is Dictionary else {}


## The meshes of the .glb at [param path] by name: {"arrays", "binds": the
## name of the bone each skin bind follows, "shapes"}. Loaded at run time,
## a skin's binds name no bones, only their index in the skeleton.
func _meshes(path: String) -> Dictionary:
	# The styles are quantized (KHR_mesh_quantization, #211).
	KhrMeshQuantization.ensure_registered()
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(path, state) != OK:
		return {}
	var scene: Node = document.generate_scene(state)
	var found := {}
	for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var binds := PackedStringArray()
		var skeleton := node.get_node_or_null(node.skeleton) as Skeleton3D
		if node.skin != null:
			for bind in node.skin.get_bind_count():
				var name := String(node.skin.get_bind_name(bind))
				if name == "" and skeleton != null and node.skin.get_bind_bone(bind) >= 0:
					name = skeleton.get_bone_name(node.skin.get_bind_bone(bind))
				binds.append(name)
		found[String(node.name)] = {"arrays": node.mesh.surface_get_arrays(0), "binds": binds,
				"shapes": node.mesh.get_blend_shape_count()}
	scene.free()
	return found


func _built_ok() -> bool:
	if _built == "":
		pending("Blender is not installed")
		return false
	assert_eq(_run_output[0], 0, _run_output[1])
	return _run_output[0] == 0


func test_it_builds_each_style_and_the_strand_texture() -> void:
	if not _built_ok():
		return
	var files := Array(DirAccess.get_files_at(_built))
	files.sort()
	assert_eq(files, ["beard_sample.glb", "beard_sample.glb.import", "beard_sample.json", "hair_sample.glb",
			"hair_sample.glb.import", "hair_sample.json", "hair_strands.png"],
			"a .glb, its import settings and a sidecar per style, and the strand texture")
	for id: String in [HAIR, BEARD]:
		var import := ConfigFile.new()
		assert_eq(import.load(_built.path_join(id + ".glb.import")), OK)
		assert_eq(import.get_value("params", "meshes/generate_lods", true), false,
				"%s brings its levels of detail: Godot makes none (#315)" % id)
		var sidecar := _data(id, _built)
		assert_eq(HairStyle.dict_problem(sidecar), "", "%s's sidecar is valid" % id)
		assert_eq([sidecar.get("kind"), sidecar.get("fit"), sidecar.get("strands")],
				[_data(id).get("kind", "hair"), "soft", true], id)
		assert_eq(sidecar.get("albedo"), "hair_strands.png", "%s takes the strand texture beside it" % id)
		assert_eq(sidecar.get("replaces"), _data(id).replaces, "%s names the old ids it replaces" % id)
		_assert_levels(_built.path_join(id + ".glb"), sidecar, id)
		_assert_quantized(_built.path_join(id + ".glb"))
		_assert_rides_joints(_built.path_join(id + ".glb"), sidecar, id)


## [param id]'s [param sidecar] says it rides the joints, and none of the
## meshes of the .glb at [param path] carries a shape of
## [constant JOINTS_ONLY], while each carries others.
func _assert_rides_joints(path: String, sidecar: Dictionary, id: String) -> void:
	assert_eq(sidecar.get("rides_joints"), true, "%s rides the joints" % id)
	var gltf := _gltf(path)
	assert_false(gltf.is_empty(), "%s is a glTF binary" % path)
	for mesh: Dictionary in gltf.get("meshes", []):
		var names: Array = mesh.get("extras", {}).get("targetNames", [])
		assert_gt(names.size(), 0, "%s names its shapes" % mesh.name)
		for shape in JOINTS_ONLY:
			assert_false(shape in names, "%s leaves %s to the joints" % [mesh.name, shape])
		assert_has(names, CharacterAppearance.LARGE_HEAD_SHAPE, "%s goes with a gnome's head (#384)" % mesh.name)


## The glTF JSON of the .glb at [param path].
func _gltf(path: String) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() < 20 or bytes.slice(0, 4).get_string_from_ascii() != "glTF":
		return {}
	var length := bytes.decode_u32(12)
	var parsed: Variant = JSON.parse_string(bytes.slice(20, 20 + length).get_string_from_utf8())
	return parsed if parsed is Dictionary else {}


## The .glb at [param path] requires KHR_mesh_quantization and stores every
## shape's moves as sparse normalized shorts, its normals as normalized
## shorts and its weights as normalized unsigned shorts.
func _assert_quantized(path: String) -> void:
	var gltf := _gltf(path)
	assert_false(gltf.is_empty(), "%s is a glTF binary" % path)
	if gltf.is_empty():
		return
	assert_has(gltf.get("extensionsRequired", []), "KHR_mesh_quantization", path)
	var accessors: Array = gltf.accessors
	var targets := 0
	for mesh: Dictionary in gltf.meshes:
		for primitive: Dictionary in mesh.primitives:
			var normal: Dictionary = accessors[int(primitive.attributes.NORMAL)]
			assert_eq([int(normal.componentType), normal.get("normalized")], [5122, true],
					"%s's normals are normalized shorts" % mesh.name)
			var weights: Dictionary = accessors[int(primitive.attributes.WEIGHTS_0)]
			assert_eq([int(weights.componentType), weights.get("normalized")], [5123, true],
					"%s's weights are normalized unsigned shorts" % mesh.name)
			for target: Dictionary in primitive.get("targets", []):
				var shape: Dictionary = accessors[int(target.POSITION)]
				if int(shape.componentType) != 5122 or not shape.get("normalized", false) or not shape.has("sparse") \
						or shape.has("bufferView"):
					assert_true(false, "%s's shapes are sparse normalized shorts: %s" % [mesh.name, shape])
					return
				targets += 1
	assert_gt(targets, 0, "%s carries shapes" % path)


## [param id]'s .glb at [param path] has the levels of detail its
## [param sidecar] counts, each within its budget and lighter than the one
## before, skinned to the base body's rig and carrying shapes; LOD0 thins
## out in places.
func _assert_levels(path: String, sidecar: Dictionary, id: String) -> void:
	var counts: Array = sidecar.get("lods", [])
	assert_eq(counts.size(), BUDGET.size(), "%s has every level of detail" % id)
	var meshes := _meshes(path)
	var model: Node = (load("res://scenes/characters/base_body.tscn") as PackedScene).instantiate()
	var body: MeshInstance3D = model.find_child("Body", true, false)
	for lod in mini(counts.size(), BUDGET.size()):
		var name := id if lod == 0 else "%s_lod%d" % [id, lod]
		assert_true(meshes.has(name), "%s holds the mesh %s" % [path, name])
		if not meshes.has(name):
			continue
		var arrays: Array = meshes[name].arrays
		var triangles: int = arrays[Mesh.ARRAY_INDEX].size() / 3
		assert_eq(triangles, int(counts[lod]), "the sidecar counts LOD%d's triangles" % lod)
		assert_lte(triangles, BUDGET[lod], "%s's LOD%d is within its budget" % [id, lod])
		if lod > 0:
			assert_lt(triangles, int(counts[lod - 1]), "%s's LOD%d is lighter than the one before" % [id, lod])
		var binds: PackedStringArray = meshes[name].binds
		var expected := PackedStringArray()
		var bone_map: BoneMap = load(GearPiece.BONE_MAP_PATH)
		for bind in body.skin.get_bind_count():
			expected.append(body.skin.get_bind_name(bind))
		var mapped := PackedStringArray()
		for bone in binds:
			var profile := bone_map.find_profile_bone_name(bone)
			mapped.append(String(profile) if profile != &"" else bone)
		assert_eq(mapped, expected, "%s is skinned to the base body's bones, in its order" % name)
		assert_gt(meshes[name].shapes, 0, "%s carries body shapes" % name)
		if lod == 0:
			assert_eq(meshes[name].shapes, int(sidecar.get("shapes", 0)), "the sidecar counts its shapes")
			var least := 1.0
			var most := 0.0
			for colour: Color in arrays[Mesh.ARRAY_COLOR]:
				least = minf(least, colour.g)
				most = maxf(most, colour.g)
			assert_lt(least, 0.1, "%s thins out to nothing" % id)
			assert_gt(most, 0.99, "%s is solid elsewhere" % id)
	model.free()


func test_a_beards_soft_edge_is_drawn_in_dots() -> void:
	if not _built_ok():
		return
	for id: String in [HAIR, BEARD]:
		var dots := 0
		var thin := 0
		for colour: Color in _meshes(_built.path_join(id + ".glb"))[id].arrays[Mesh.ARRAY_COLOR]:
			dots += int(colour.b < 0.05)
			thin += int(colour.b < 0.05 and colour.g < 0.99)
		if id == BEARD:
			assert_gt(thin, 0, "it thins out in dots along its edge")
		else:
			assert_eq(dots, 0, "a hairstyle with no cap in dots is drawn in strands")


func test_hair_follows_the_head_above_the_chin_and_the_body_below_the_collar() -> void:
	if not _built_ok():
		return
	var shares := _bone_shares(HAIR)
	var above := 0
	var head_only := 0
	var below := 0
	var on_body := 0
	for i: int in shares.points.size():
		if shares.points[i].y > CHIN:
			above += 1
			head_only += int(shares.head[i] > 0.999)
		elif shares.points[i].y < COLLAR:
			below += 1
			on_body += int(shares.body[i] > 0.999)
	assert_gt(above, 0, "it has hair above the chin")
	assert_eq(head_only, above, "which follows the head alone")
	assert_gt(below, 0, "it hangs below the collar")
	assert_eq(on_body, below, "where it follows the neck, spine and collarbones alone")

	shares = _bone_shares(BEARD)
	var face := 0
	head_only = 0
	for i: int in shares.points.size():
		if shares.points[i].y > MOUTH and shares.points[i].z > FACE_FRONT:
			face += 1
			head_only += int(shares.head[i] > 0.999)
	assert_gt(face, 0, "the beard has a moustache")
	assert_eq(head_only, face, "which follows the head alone")


## The LOD0 of built style [param id]: {"points", "head": each vertex's
## weight on the head bone, "body": on BODY_BONES}.
func _bone_shares(id: String) -> Dictionary:
	var mesh: Dictionary = _meshes(_built.path_join(id + ".glb"))[id]
	var points: PackedVector3Array = mesh.arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = mesh.arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = mesh.arrays[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / points.size()
	var shares := {"points": points, "head": PackedFloat32Array(), "body": PackedFloat32Array()}
	for i in points.size():
		var on_head := 0.0
		var on_body := 0.0
		for k in range(i * per, (i + 1) * per):
			var bone: String = mesh.binds[bones[k]]
			on_head += weights[k] if bone == "head" else 0.0
			on_body += weights[k] if bone in BODY_BONES else 0.0
		shares.head.append(on_head)
		shares.body.append(on_body)
	return shares


func test_a_mirrored_braid_is_made_on_either_side() -> void:
	if not _built_ok():
		return
	assert_true(_data(HAIR).braids.size() == 1 and _data(HAIR).braids[0].mirror, "its data gives one braid, mirrored")
	var sums := {"left": Vector3.ZERO, "right": Vector3.ZERO}
	var counts := {"left": 0, "right": 0}
	for point: Vector3 in _meshes(_built.path_join(HAIR + ".glb"))[HAIR].arrays[Mesh.ARRAY_VERTEX]:
		if point.y < COLLAR - HANGS and absf(point.x) > BRAID_SIDE:
			var side := "left" if point.x > 0.0 else "right"
			sums[side] += point
			counts[side] += 1
	assert_gt(mini(counts.left, counts.right), 0, "a braid hangs on each side")
	var left: Vector3 = sums.left / maxi(counts.left, 1)
	var right: Vector3 = sums.right / maxi(counts.right, 1)
	assert_lt(left.distance_to(Vector3(-right.x, right.y, right.z)), MIRRORED,
			"the two hang as mirror images: %s and %s" % [left, right])


func test_the_cap_lies_off_the_skin() -> void:
	if not _built_ok():
		return
	var found := RegEx.create_from_string("build_hair.py: %s: .*its cap (-?[0-9.]+) mm off the skin" % HAIR) \
			.search(_run_output[1])
	assert_not_null(found, "the tool says how far the cap lies off the skin")
	if found != null:
		assert_gt(found.get_string(1).to_float() / 1000.0, CAP_CLEAR)


func test_the_same_data_gives_the_same_files() -> void:
	if not _built_ok():
		return
	var again := _build(STYLES, _scratch("again"))
	assert_eq(again[0], 0, again[1])
	for file in DirAccess.get_files_at(_built):
		assert_eq(FileAccess.get_sha256(_scratch("again").path_join(file)),
				FileAccess.get_sha256(_built.path_join(file)), "%s is the same" % file)


func test_it_names_what_is_wrong_with_a_data_file() -> void:
	if not _has_blender():
		pending("Blender is not installed")
		return
	# What is changed in a sample -> what the refusal names.
	var cases := [
		[HAIR, "curls", func(style: Dictionary) -> void: style.layers[0]["curls"] = 2],
		[HAIR, "grit", func(style: Dictionary) -> void: style.cap["grit"] = 2],
		[HAIR, "rope", func(style: Dictionary) -> void: style.buns[0].erase("rope")],
		[HAIR, "colour", func(style: Dictionary) -> void: style.tails[0].tie["colour"] = "red"],
		[BEARD, "back", func(style: Dictionary) -> void: style.area["back"] = [[30, 80], [-30, 82]]],
		[HAIR, "hair_other", func(style: Dictionary) -> void: style.id = "hair_other"],
	]
	for case: Array in cases:
		var style := _data(case[0])
		case[2].call(style)
		var styles := SCRATCH.path_join("bad_" + case[1])
		_write(_scratch("bad_" + case[1]).path_join(case[0] + ".json"), JSON.stringify(style))
		var refused := _build(styles, _scratch("out"))
		assert_ne(refused[0], 0, "%s is refused" % case[1])
		assert_string_contains(refused[1], case[1])
	var unknown := _build(STYLES, _scratch("out"), ["--only", "hair_bald_spot"])
	assert_ne(unknown[0], 0)
	assert_string_contains(unknown[1], "hair_bald_spot")
