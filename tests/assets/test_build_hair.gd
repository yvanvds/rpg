extends CleanupTest
## The procedural hair tool, tools/blender/build_hair.py (#203;
## docs/design/hair.md), run by Blender into a scratch directory (skipped when
## Blender is not installed). The styles it wrote to assets/hair/ are tested as
## the game wears them in tests/assets/test_long_hair.gd.
##
## - It builds every style in tools/blender/hair/ and the strand texture they
##   share: a valid sidecar each (soft, in strands, naming the old ids it
##   replaces), and a .glb with the levels of detail the sidecar counts, each
##   within its budget, lighter than the one before, skinned to the base
##   body's rig and carrying body shapes. LOD0 thins out to nothing in
##   places.
## - Hair above the chin follows the head bone alone; below the collar it
##   follows the neck, the spine and the collarbones, not the head or the
##   arms.
## - The beards (#205; tests/assets/test_beards.gd tests them as the game wears
##   them): above the mouth, on the face, a beard follows the head; the
##   long wild beard, on the chest, follows the body, and under the chin
##   the neck bone (#218); the braided beard's braids hang from the neck
##   bone down the chest (#225). A beard's soft edge is drawn in dots
##   (#225), and a hairstyle without a cap in dots has none.
## - The side braid hangs past the shoulder; the mane falls over the
##   forehead, and the receding hair leaves it bare (#202). A braid with
##   "mirror" is made on either side (#221): the twin braids hang past the
##   shoulders, one each side, each the other's mirror image. On top of the
##   head no hair stands further off than [constant TOP_REACH] (#213: the
##   mane's flyaways stuck up off the crown), but for the crest's
##   ([constant CREST_REACH], #204). The short styles (#204) end above the
##   collar; the rest of the hair there follows the head alone.
## - The short styles' curls roll up at their ends, the buzz cut is its cap
##   alone, and the crest's sides are stubble (#204): each builds, and
##   tests/assets/test_short_hair.gd checks them as the game wears them.
## - The same data file always gives the same files, and the styles in
##   assets/hair/ are what it builds, byte for byte (#222: a tool change
##   must leave the approved ones as they are, unless its issue rebuilds
##   them, as #223 did, and every style is committed as it builds it; #225
##   and #230 rebuilt the beards, which went back to draft).
## - Every hairstyle's scalp cap lies off the skin (#222, #223): where a
##   coarse cap's flat face met the skin, it showed through a gap between
##   the clumps as a dot.
## - The files are quantized (KHR_mesh_quantization, #211): the shapes'
##   moves as sparse 16-bit integers, the normals and the weights as 16-bit
##   integers; the styles in assets/hair/ too.
## - The styles ride the joints the body shapes move (#215): their sidecars
##   say so, and they carry none of the shapes that only move joints
##   ([constant JOINTS_ONLY]); the styles in assets/hair/ too.
## - A data file with a field it does not know (in a layer, its "cap" or
##   its "stubble", a bun, a tail or a tie, #220), a beard's "back" line
##   that does not run from the bottom up (#218), or a style it does not
##   have, is refused, and says which.

const TOOL := "res://tools/blender/build_hair.py"
const STYLES := "res://tools/blender/hair/"
const STYLE := "hair_side_braid"
## A beard the tool's refusals are tried on, and a style with a bun and one
## with a tail (#220).
const BEARD := "beard_full"
const TIED := "hair_topknot"
const TAILED := "hair_low_ponytail"
## Where the whole set is built once, for the tests that read it (the
## scratch directory is emptied before each test).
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
## How far below the collar the braid hangs at least (metres).
const HANGS := 0.15
## The neutral body's crown (y, metres).
const CROWN := 1.798
## The neutral body's forehead: between the brows and a natural hairline (y,
## metres), this far either side of the middle, in front of this z. Its skin
## is at z 0.138 to 0.155.
const FOREHEAD := [1.70, 1.75]
const FOREHEAD_HALF_WIDTH := 0.05
const FOREHEAD_Z := 0.13
## The middle of the neutral body's cranium (hair_scalp.py's CENTRE, in
## Godot's axes), the height above which a vertex is on top of the head, and
## how far from that middle hair there may reach (metres). #203's mane
## reached 0.198 (its flyaways); since #213 it reaches 0.170, the other
## styles 0.135.
const CRANIUM := Vector3(0.0, 1.72, 0.05)
const TOP := 1.74
const TOP_REACH := 0.18
## The body shapes whose whole move the joints carry, under the hair (#215):
## a style that rides the joints keeps none of them.
const JOINTS_ONLY: Array[String] = ["leg_length_neg", "leg_length_pos", "foot_size_neg", "foot_size_pos"]
## How many styles of each kind have data files: the first three
## hairstyles (#203), the short ones (#204), the tied-up ones (#220), the
## long and braided ones (#221) and the beards (#205).
const COUNTS := {"hair": 23, "beard": 9}
## The hairstyles that hang below the collar (the others end above it).
const LONG: Array[String] = ["hair_receding_long", "hair_side_braid", "hair_wild_mane", "hair_half_up_knot",
		"hair_low_ponytail", "hair_long_braid", "hair_straight_long", "hair_twin_braids", "hair_wavy_long"]
## The style with a mirrored braid (#221), and how far apart (metres) the
## middles of its two braids' hanging ends may lie from mirror images.
const TWIN := "hair_twin_braids"
const MIRRORED := 0.005
## The crest stands up off the crown, by design: it may reach CREST_REACH
## from the cranium's middle (metres).
const CREST := "hair_crest"
const CREST_REACH := 0.22
## The neutral body's mouth (y, metres): above it, in front of FACE_FRONT
## (z), a beard lies on the face, and follows the head alone (at least
## FACE_HEAD).
const MOUTH := 1.60
const FACE_FRONT := 0.1
const FACE_HEAD := 0.999
## Below CHEST (y, metres: further below build_hair.py's BEARD_NECK_FROM
## than the 4 cm a curl or a wave takes a strand off its clump's line, by
## which it is weighted) the long wild beard follows the head by at most
## CHEST_HEAD: between there and the chin it eases from the one to the
## other. Under the chin, between NECK_LOW and NECK_HIGH (around
## BEARD_NECK_FROM: 1.47 and 1.49 before #230 raised it), it follows the
## neck bone by at least NECK_SHARE (#218): going from the head straight to
## the chest, its lower half swung sideways, and the braids far out, as the
## head turned.
const LONG_BEARD := "beard_wild_long"
const CHEST := 1.44
const CHEST_HEAD := 0.001
const NECK_LOW := 1.51
const NECK_HIGH := 1.53
const NECK_SHARE := 0.5
## The braided beard's braids hang (#225): below CHEST they follow the neck
## bone by at least BRAID_NECK, where the long wild beard follows the body
## (hair_clumps.py's BRAID_HANG: 0.6 at their ends).
const BRAIDED := "beard_braided"
const BRAID_NECK := 0.55
## The least a hairstyle's scalp cap lies off the skin (metres; build_hair.py
## prints it): the short styles' since #222, every style's since #223. The
## coarsest cap, which the long and tied-up styles keep, reached 0.07 mm
## under the skin behind the ear; the tool now makes it finer there.
const CAP_CLEAR := 0.0003
## Where the manifest says which styles are approved.
const MANIFEST := "res://tools/asset_manifest.json"

static var _built := ""
static var _run_output := []


func before_all() -> void:
	if OS.get_name() == "Windows" or not _has_blender():
		return
	_built = ProjectSettings.globalize_path(BUILT)
	OS.execute("rm", PackedStringArray(["-rf", _built]))
	_run_output = _blender(TOOL, ["--out", _built])


func after_all() -> void:
	super.after_all()
	if _built != "":
		OS.execute("rm", PackedStringArray(["-rf", _built]))


## The ids of the styles with data files, of [param kind] ("" for all).
func _style_ids(kind := "") -> PackedStringArray:
	var found := PackedStringArray()
	for file in DirAccess.get_files_at(STYLES):
		if file.ends_with(".json") and (kind == "" or _data(file.get_basename()).get("kind", "hair") == kind):
			found.append(file.get_basename())
	return found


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


func test_it_builds_every_style_and_the_strand_texture() -> void:
	if not _built_ok():
		return
	var ids := _style_ids()
	for kind: String in COUNTS:
		assert_eq(_style_ids(kind).size(), COUNTS[kind], "%d styles of %s have data files: %s" % [COUNTS[kind], kind, ids])
	var files := Array(DirAccess.get_files_at(_built))
	files.sort()
	var expected := ["hair_strands.png"]
	for id in ids:
		expected += [id + ".glb", id + ".json"]
	expected.sort()
	assert_eq(files, expected, "a .glb and a sidecar per style, and the strand texture")
	for id in ids:
		var sidecar := _data(id, _built)
		assert_eq(HairStyle.dict_problem(sidecar), "", "%s's sidecar is valid" % id)
		assert_eq([sidecar.get("kind"), sidecar.get("fit"), sidecar.get("strands")],
				[_data(id).get("kind", "hair"), "soft", true], id)
		assert_eq(sidecar.get("albedo"), "hair_strands.png", "%s takes the strand texture beside it" % id)
		assert_eq(sidecar.get("replaces"), _data(id).get("replaces", []), "%s names the old ids it replaces" % id)
		_assert_levels(_built.path_join(id + ".glb"), sidecar, id)
		_assert_quantized(_built.path_join(id + ".glb"))
		_assert_rides_joints(_built.path_join(id + ".glb"), sidecar, id)


func test_the_styles_the_game_wears_are_quantized() -> void:
	for id in _style_ids():
		_assert_quantized("res://assets/hair/%s.glb" % id)


func test_the_styles_the_game_wears_ride_the_joints() -> void:
	for id in _style_ids():
		_assert_rides_joints("res://assets/hair/%s.glb" % id, _data(id, "res://assets/hair/"), id)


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
	for id in _style_ids():
		var colours: PackedColorArray = _meshes(_built.path_join(id + ".glb"))[id].arrays[Mesh.ARRAY_COLOR]
		var dots := 0
		var thin := 0
		for colour in colours:
			dots += 1 if colour.b < 0.05 else 0
			thin += 1 if colour.b < 0.05 and colour.g < 0.99 else 0
		var data := _data(id)
		if data.get("kind", "hair") == "beard":
			assert_gt(thin, 0, "%s thins out in dots along its edge" % id)
		elif not data.get("cap", {}).get("dots", false) and not data.get("stubble", {}).get("dots", false):
			assert_eq(dots, 0, "%s, with no cap in dots, is drawn in strands" % id)


func test_hair_above_the_chin_follows_the_head_and_below_the_collar_the_body() -> void:
	if not _built_ok():
		return
	for id in _style_ids("hair"):
		var mesh: Dictionary = _meshes(_built.path_join(id + ".glb")).get(id, {})
		if mesh.is_empty():
			fail_test("%s has no LOD0" % id)
			continue
		var binds: PackedStringArray = mesh.binds
		var points: PackedVector3Array = mesh.arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = mesh.arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = mesh.arrays[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / points.size()
		var head_only := 0
		var above := 0
		var on_body := 0
		var below := 0
		for i in points.size():
			var head := 0.0
			var body := 0.0
			var other := 0.0
			for k in per:
				var weight := weights[i * per + k]
				var bone := binds[bones[i * per + k]]
				if bone == "head":
					head += weight
				elif bone in BODY_BONES:
					body += weight
				else:
					other += weight
			if points[i].y > CHIN:
				above += 1
				head_only += 1 if head > 0.999 else 0
			elif points[i].y < COLLAR:
				below += 1
				on_body += 1 if body > 0.999 and other == 0.0 else 0
		assert_gt(above, 0, "%s has hair above the chin" % id)
		assert_eq(head_only, above, "%s: %d of %d vertices above the chin follow the head alone" % [id, head_only, above])
		if id in LONG:
			assert_gt(below, 0, "%s hangs below the collar" % id)
		assert_eq(on_body, below,
				"%s: %d of %d vertices below the collar follow the neck, spine and collarbones alone" % [id, on_body, below])


func test_a_beard_follows_the_head_on_the_face_and_the_body_on_the_chest() -> void:
	if not _built_ok():
		return
	for id in _style_ids("beard"):
		var shares := _bone_shares(id)
		var points: PackedVector3Array = shares.points
		var face := 0
		var head_only := 0
		var below := 0
		var on_body := 0
		var middle := 0
		var on_neck := 0
		for i in points.size():
			if points[i].y > MOUTH and points[i].z > FACE_FRONT:
				face += 1
				head_only += 1 if shares.head[i] >= FACE_HEAD else 0
			elif points[i].y < CHEST:
				below += 1
				on_body += 1 if shares.head[i] <= CHEST_HEAD else 0
			if points[i].y > NECK_LOW and points[i].y < NECK_HIGH:
				middle += 1
				on_neck += 1 if shares.neck[i] >= NECK_SHARE else 0

		assert_gt(face, 0, "%s has a moustache" % id)
		assert_eq(head_only, face, "%s: %d of %d vertices on the face follow the head" % [id, head_only, face])
		if id == LONG_BEARD:
			assert_gt(below, 0, "%s hangs down the chest" % id)
			assert_eq(on_body, below, "%s: %d of %d vertices on the chest follow the body, not the head" % [id, on_body, below])
			assert_gt(middle, 0, "%s hangs past the neck" % id)
			assert_eq(on_neck, middle, "%s: %d of %d vertices under the chin follow the neck" % [id, on_neck, middle])
		if id == BRAIDED:
			var hanging := 0
			for i in points.size():
				if points[i].y < CHEST and shares.neck[i] >= BRAID_NECK:
					hanging += 1
			assert_gt(below, 0, "%s's braids hang down the chest" % id)
			assert_eq(hanging, below, "%s: %d of %d vertices of its braids below the neck follow the neck bone"
					% [id, hanging, below])


## The LOD0 of built style [param id]: {"points", "head": each vertex's
## weight on the head bone, "body": on BODY_BONES, "neck": on neck_01}.
func _bone_shares(id: String) -> Dictionary:
	var mesh: Dictionary = _meshes(_built.path_join(id + ".glb")).get(id, {})
	var binds: PackedStringArray = mesh.binds
	var points: PackedVector3Array = mesh.arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = mesh.arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = mesh.arrays[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / points.size()
	var head := PackedFloat32Array()
	var body := PackedFloat32Array()
	var neck := PackedFloat32Array()
	for i in points.size():
		var on_head := 0.0
		var on_body := 0.0
		var on_neck := 0.0
		for k in per:
			var bone := binds[bones[i * per + k]]
			if bone == "head":
				on_head += weights[i * per + k]
			elif bone in BODY_BONES:
				on_body += weights[i * per + k]
			if bone == "neck_01":
				on_neck += weights[i * per + k]
		head.append(on_head)
		body.append(on_body)
		neck.append(on_neck)
	return {"points": points, "head": head, "body": body, "neck": neck}


func test_the_braid_hangs_and_the_mane_falls_over_the_forehead() -> void:
	if not _built_ok():
		return
	var braid: PackedVector3Array = _meshes(_built.path_join("hair_side_braid.glb")).hair_side_braid.arrays[Mesh.ARRAY_VERTEX]
	var low := INF
	var high := -INF
	for point in braid:
		low = minf(low, point.y)
		high = maxf(high, point.y)
	assert_lt(low, COLLAR - HANGS, "the braid hangs past the shoulder")
	assert_gt(high, CROWN, "the hair covers the crown")
	var mane: PackedVector3Array = _meshes(_built.path_join("hair_wild_mane.glb")).hair_wild_mane.arrays[Mesh.ARRAY_VERTEX]
	var receding: PackedVector3Array = _meshes(_built.path_join("hair_receding_long.glb")).hair_receding_long.arrays[Mesh.ARRAY_VERTEX]
	assert_gt(on_forehead(mane), 20, "the mane falls over the forehead")
	assert_eq(on_forehead(receding), 0, "the receding hair leaves it bare")


func test_a_mirrored_braid_is_made_on_either_side() -> void:
	if not _built_ok():
		return
	assert_true(_data(TWIN).braids.size() == 1 and _data(TWIN).braids[0].get("mirror", false),
			"%s's data gives one braid, mirrored" % TWIN)
	var points: PackedVector3Array = _meshes(_built.path_join(TWIN + ".glb"))[TWIN].arrays[Mesh.ARRAY_VERTEX]
	var sums := {"left": Vector3.ZERO, "right": Vector3.ZERO}
	var counts := {"left": 0, "right": 0}
	for point in points:
		if point.y < COLLAR - HANGS:
			var side := "left" if point.x > 0.0 else "right"
			sums[side] += point
			counts[side] += 1
	assert_gt(counts.left, 0, "a braid hangs past the left shoulder")
	assert_gt(counts.right, 0, "and one past the right")
	if counts.left == 0 or counts.right == 0:
		return
	var left: Vector3 = sums.left / counts.left
	var right: Vector3 = sums.right / counts.right
	assert_lt(left.distance_to(Vector3(-right.x, right.y, right.z)), MIRRORED,
			"the two hang as mirror images: %s and %s" % [left, right])


func test_no_hair_stands_far_off_the_top_of_the_head() -> void:
	if not _built_ok():
		return
	for id in _style_ids("hair"):
		var points: PackedVector3Array = _meshes(_built.path_join(id + ".glb"))[id].arrays[Mesh.ARRAY_VERTEX]
		var reach := 0.0
		for point in points:
			if point.y > TOP:
				reach = maxf(reach, point.distance_to(CRANIUM))
		var most := CREST_REACH if id == CREST else TOP_REACH
		assert_lt(reach, most, "%s: on top of the head, hair reaches %.3f m from the cranium's middle (at most %.2f)"
				% [id, reach, most])


func test_the_same_data_gives_the_same_files() -> void:
	if not _has_blender():
		pending("Blender is not installed")
		return
	for dir: String in ["first", "second"]:
		var run := _blender(TOOL, ["--out", _scratch(dir), "--only", STYLE])
		assert_eq(run[0], 0, run[1])
	var files := DirAccess.get_files_at(_scratch("first"))
	assert_eq(files.size(), 3, "the style's .glb and sidecar, and the strands: %s" % files)
	for file in files:
		assert_eq(FileAccess.get_sha256(_scratch("first").path_join(file)),
				FileAccess.get_sha256(_scratch("second").path_join(file)), "%s is the same" % file)


func test_the_styles_in_the_repo_are_what_it_builds() -> void:
	if not _built_ok():
		return
	var assets: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST)).assets
	var approved := 0
	# Their meshes: a sidecar built outside the repo names the texture beside it.
	for id in _style_ids():
		var file := id + ".glb"
		var status: String = assets.get("res://assets/hair/" + file, {}).get("status", "")
		approved += 1 if status == "approved" else 0
		assert_eq(_content_sha256(_built.path_join(file)), _content_sha256("res://assets/hair/" + file),
				"the %s %s is what the tool builds" % [status, file])
	assert_gt(approved, 0, "some styles are approved")


## The SHA-256 of what the .glb at [param path] holds: all its JSON but
## asset.generator, and every byte after it. The generator names the version
## of Blender's exporter, so it changes with a Blender upgrade when the style
## does not (#261).
func _content_sha256(path: String) -> String:
	var gltf := _gltf(path)
	if gltf.is_empty():
		return "no glTF in " + path
	gltf.asset.erase("generator")
	var bytes := FileAccess.get_file_as_bytes(path)
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(JSON.stringify(gltf, "", true, true).to_utf8_buffer())
	hashing.update(bytes.slice(20 + bytes.decode_u32(12)))
	return hashing.finish().hex_encode()


func test_every_styles_cap_lies_off_the_skin() -> void:
	if not _built_ok():
		return
	for id in _style_ids("hair"):
		var found := RegEx.create_from_string("build_hair.py: %s: .*its cap (-?[0-9.]+) mm off the skin" % id).search(
				_run_output[1])
		assert_not_null(found, "the tool says how far %s's cap lies off the skin" % id)
		if found != null:
			assert_gt(found.get_string(1).to_float() / 1000.0, CAP_CLEAR,
					"%s's cap lies %s mm off the skin (at least %.1f)" % [id, found.get_string(1), CAP_CLEAR * 1000.0])


func test_it_names_a_field_or_a_style_it_does_not_know() -> void:
	if not _has_blender():
		pending("Blender is not installed")
		return
	var style := _data(STYLE)
	style.layers[0]["curls"] = 2
	_write(_scratch("styles").path_join(STYLE + ".json"), JSON.stringify(style))
	var run := _blender(TOOL, ["--out", _scratch("typo"), "--styles", _scratch("styles")])
	assert_ne(run[0], 0)
	assert_string_contains(run[1], "curls")
	var unknown := _blender(TOOL, ["--out", _scratch("none"), "--only", "hair_bald_spot"])
	assert_ne(unknown[0], 0)
	assert_string_contains(unknown[1], "hair_bald_spot")
	for field: String in ["cap", "stubble"]:
		var capped := _data(STYLE)
		capped[field] = {"hairline": [[0, 22], [180, -56]], "grit": 2}
		_write(_scratch(field).path_join(STYLE + ".json"), JSON.stringify(capped))
		var refused := _blender(TOOL, ["--out", _scratch(field + "_out"), "--styles", _scratch(field)])
		assert_ne(refused[0], 0, "a %s with a field it does not know is refused" % field)
		assert_string_contains(refused[1], "grit")
	var bun := _data(TIED)
	bun.buns[0]["turn"] = 2
	_write(_scratch("bun").path_join(TIED + ".json"), JSON.stringify(bun))
	var bun_run := _blender(TOOL, ["--out", _scratch("bun_out"), "--styles", _scratch("bun")])
	assert_ne(bun_run[0], 0, "a bun with a field it does not know is refused")
	assert_string_contains(bun_run[1], "turn")
	var unroped := _data(TIED)
	unroped.buns[0].erase("rope")
	_write(_scratch("unroped").path_join(TIED + ".json"), JSON.stringify(unroped))
	var unroped_run := _blender(TOOL, ["--out", _scratch("unroped_out"), "--styles", _scratch("unroped")])
	assert_ne(unroped_run[0], 0, "a bun needs a rope (#226)")
	assert_string_contains(unroped_run[1], "rope")
	var tail := _data(TAILED)
	tail.tails[0].tie["colour"] = "red"
	_write(_scratch("tail").path_join(TAILED + ".json"), JSON.stringify(tail))
	var tail_run := _blender(TOOL, ["--out", _scratch("tail_out"), "--styles", _scratch("tail")])
	assert_ne(tail_run[0], 0, "a tail's tie with a field it does not know is refused")
	assert_string_contains(tail_run[1], "colour")
	var untied := _data(TAILED)
	untied.tails[0].erase("radius")
	_write(_scratch("untied").path_join(TAILED + ".json"), JSON.stringify(untied))
	var untied_run := _blender(TOOL, ["--out", _scratch("untied_out"), "--styles", _scratch("untied")])
	assert_ne(untied_run[0], 0, "a tail needs a radius")
	assert_string_contains(untied_run[1], "radius")
	var falling := _data(BEARD)
	falling.area.back = [[30, 80], [-30, 82]]
	_write(_scratch("falling").path_join(BEARD + ".json"), JSON.stringify(falling))
	var back := _blender(TOOL, ["--out", _scratch("falling_out"), "--styles", _scratch("falling")])
	assert_ne(back[0], 0, "a beard's \"back\" line runs from the bottom up")
	assert_string_contains(back[1], "back")
	var renamed := _data(STYLE)
	renamed.id = "hair_other"
	_write(_scratch("renamed").path_join(STYLE + ".json"), JSON.stringify(renamed))
	var mismatch := _blender(TOOL, ["--out", _scratch("mismatch"), "--styles", _scratch("renamed")])
	assert_ne(mismatch[0], 0, "a data file's id is its file's name")
	assert_string_contains(mismatch[1], "hair_other")


## How many of [param points] (a style in the neutral body's space) lie over
## its forehead.
static func on_forehead(points: PackedVector3Array) -> int:
	var count := 0
	for point in points:
		if point.y > FOREHEAD[0] and point.y < FOREHEAD[1] and point.z > FOREHEAD_Z \
				and absf(point.x) < FOREHEAD_HALF_WIDTH:
			count += 1
	return count
