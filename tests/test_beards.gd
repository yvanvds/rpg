extends GutTest
## The procedural beards (#205; docs/DESIGN.md, "Hair and beards"): the
## beards tools/blender/build_hair.py wrote to assets/hair/ from their data
## files in tools/blender/hair/, as the game wears them
## (tests/test_build_hair.gd tests the tool).
##
## - Each is soft and drawn in strands, rides the joints the body shapes move
##   (#215), and has its levels of detail within the budget, skinned to the
##   body. The creator lists exactly these beards.
## - The ids of the bust-cut beards they replaced still name them: an
##   appearance (a save, an NPC's sheet) that names one wears the new beard
##   and keeps its new id. Brannoc wears the braided beard.
## - Its moustache lies on the upper lip: across its middle, up to the base
##   of the nose and below its tip (#173, #176); no beard lies over the
##   nose.
## - The long wild beard hangs well down the chest; below the neck no beard
##   reaches out past the chest (the bust cuts kept flaps of the bust's).
## - It follows the jaw, chin and mouth sliders, and its face turns with the
##   head. The braided beard's braids follow the chin round (#225), and on
##   the dwarf the long beards keep the shape of their curls (#225).
## - How much of it lies inside the body (tests/test_long_hair.gd measures
##   it), and how much has a chest piece of assets/gear/ in front of it, on
##   the human, elf and dwarf presets, standing, with the head turned either
##   way and at two points of the walk: it lies on the piece, not under it
##   (the limits are [constant INSIDE_BODY] and [constant COVERED], and
##   with the head turned [constant INSIDE_BODY_HEAD_TURNED] and
##   [constant COVERED_HEAD_TURNED]). Under
##   the chin the skin faces the collar, so the hair's measure of what lies
##   under a piece (along the skin's normal) counted a beard lying on the
##   collar as under it.
## - The owner's renders (tools/render_hair.gd --sheet beards) read their
##   command line and show every beard by default.

const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
const RENDER := preload("res://tools/render_hair.gd")
const LONG_HAIR := preload("res://tests/test_long_hair.gd")
const BEARDS: Array[String] = ["beard_boxed", "beard_boxed_short", "beard_braided", "beard_forked", "beard_full",
		"beard_goatee", "beard_handlebar_moustache", "beard_spade", "beard_wild_long"]
## The bust cuts each replaced. The short boxed beard is new: its bust could
## not be cut (#170, #174).
const OLD_IDS := {"beard_boxed_short_3": "beard_boxed", "beard_forked_1": "beard_forked",
		"beard_full_round_2": "beard_full", "beard_goatee_4": "beard_goatee",
		"beard_handlebar_moustache_3": "beard_handlebar_moustache", "beard_spade_4": "beard_spade",
		"beard_twin_braided_2": "beard_braided", "beard_wild_long_2": "beard_wild_long"}
const RACES: Array[String] = ["human", "elf", "dwarf"]
## The most triangles a style may have at each level of detail
## (docs/DESIGN.md, "Hair and beards"; approved with #202's look).
const BUDGET: Array[int] = [25000, 8000, 2500]
## The neutral body's upper lip, under the nose and above the mouth, in the
## middle: no further to either side than MIDDLE, from UPPER_LIP_LOW to
## UPPER_LIP_HIGH high, in front of FACE_FRONT (x, y, z, metres; Godot's y
## up, +z the front). A moustache covers at least MOUSTACHE_AREA of it
## (square metres; as the bust cuts were held to, #173).
const MIDDLE := 0.012
const UPPER_LIP_LOW := 1.60
const UPPER_LIP_HIGH := 1.63
const FACE_FRONT := 0.12
const MOUSTACHE_AREA := 0.00015
## In the middle, a moustache reaches up to SUBNASALE (the neutral body's
## upper lip's top, under its nose), give or take UNDER_NOSE, and stays
## below the tip of its nose, NOSE_TIP (y, metres; #176).
const SUBNASALE := 1.625
const UNDER_NOSE := 0.01
const NOSE_TIP := 1.637
## The neutral body's base of the neck (y, metres). The long wild beard's
## lowest point lies at least LONG_BEARD_REACH below it; below it, a beard
## lies within BEARD_HALF_WIDTH of the middle (x, metres).
const NECK_BASE := 1.514
const LONG_BEARD := "beard_wild_long"
const LONG_BEARD_REACH := 0.07
const BEARD_HALF_WIDTH := 0.115
## Above the mouth and in front of this (z, metres) lies the face, which
## the head carries alone; further back the jaw's skin is the neck's too.
const FACE_FRONT_HEAD := 0.1
## The sliders a beard follows, and how far (metres) at least one end of
## each must move it: every beard has a moustache, which the mouth's move;
## all but the moustache alone grow on the jaw and the chin.
const MOUTH_SLIDERS: Array[String] = ["mouth_width", "upper_lip"]
const JAW_SLIDERS: Array[String] = ["jaw_width", "chin_length", "chin_projection"]
const MOUSTACHE_ONLY := "beard_handlebar_moustache"
const SLIDER_MOVES := 0.002
## Turned, the head carries the beard on the face (above MOUTH and in front
## of FACE_FRONT_HEAD, y and z, metres, on the neutral body) with it, to within RIGID (metres) of where it sat on
## the head.
const MOUTH := 1.60
const RIGID := 0.0005
## The poses measured: standing, the head turned 45 degrees either way, and
## two points of the walk.
const POSES: Array[Dictionary] = [
	{"name": "standing", "pose": &"idle", "share": 0.0, "head": 0.0},
	{"name": "head turned left", "pose": &"idle", "share": 0.0, "head": 45.0},
	{"name": "head turned right", "pose": &"idle", "share": 0.0, "head": -45.0},
	{"name": "walking, 25%", "pose": &"walk", "share": 0.25, "head": 0.0},
	{"name": "walking, 75%", "pose": &"walk", "share": 0.75, "head": 0.0},
]
## The most of a level's vertices that may lie inside the body, and have a
## chest piece in front of them (within PIECE_REACH, metres), in any of the
## poses, at LOD0, LOD1 and LOD2.
const INSIDE_BODY: Array[float] = [0.02, 0.02, 0.05]
const COVERED: Array[float] = [0.02, 0.02, 0.05]
const PIECE_REACH := 0.1
## With the head turned, the jaw swings out over the collar, and the long
## beards bend from the chin, rigid on the head, over the neck to the
## chest, which keeps the tip: on the dwarf, whose neck is short, the side
## of a beard dips behind the collar a little. Since #230 a beard is rigid
## on the head only on the face and on the chin's skin, eases onto the neck
## from higher up and, to the side, below the jaw line, onto the body sooner
## (tools/blender/build_hair.py): at most 2.7%, 3.7% and 5.2% covered, the
## long wild beard on the dwarf in the breastplate, and 0.3%, 0.4% and 1.4%
## of a beard inside the body. Before, the side under the chin swung out
## with the jaw behind the collar: 9.1%, 8.9% and 8.4% covered, 1.4%, 1.6%
## and 1.7% inside (#225; #218: 8.7%, 7.8% and 7.7%; #205: 10.0%, 9.9%
## and 9.4%). Its tip followed the head too (#205), it swung through the
## breastplate; followed by the skin nearest it all the way down, it
## folded.
const COVERED_HEAD_TURNED: Array[float] = [0.04, 0.05, 0.06]
const INSIDE_BODY_HEAD_TURNED: Array[float] = [0.01, 0.01, 0.02]

## Turned, the braided beard's braids follow the chin round (#225): the
## ends of its braids (below BRAID_ENDS, y on the neutral body) move to the
## side at least BRAID_FOLLOWS as far as its chin (from CHIN_LOW up to
## MOUTH, in front of FACE_FRONT_HEAD) does. Weighted by height alone, its
## top on the chin and its ends on the chest, they swung out diagonally
## (measured: 0.27 on the human, 0.30 on the dwarf; #225: 0.49 and 0.57;
## #230: 0.58 and 0.64).
const BRAIDED := "beard_braided"
const BRAID_ENDS := 1.40
const CHIN_LOW := 1.53
const BRAID_FOLLOWS := 0.4
## On the dwarf, whose neck is short, the long beards keep the shape of
## their curls and waves (#225): below CURLS_BELOW (y on the neutral body,
## where only their clumps and braids are), at most CURLS_KEPT of the edges
## of LOD0 are squashed or stretched by more than SQUASHED, against the
## beard's median. Moved as the skin nearest them, they were squashed up
## from the chin to the chest: 6.9%, 15.2% and 18.7% of the long wild,
## forked and spade beards' edges; sliding with their roots, 2.6%, 2.6% and
## 3.6%. The braided beard's braids keep their own anchors (4.9% before and
## after).
const LONG_BEARDS: Array[String] = ["beard_wild_long", "beard_forked", "beard_spade", "beard_braided"]
const CURLS_BELOW := 1.5
const SQUASHED := 1.4
const CURLS_KEPT := 0.05

var _model: Node3D


func before_each() -> void:
	_model = BASE_BODY.instantiate()
	add_child_autofree(_model)


func _skeleton(model: Node3D = _model) -> Skeleton3D:
	return model.find_children("*", "Skeleton3D", true, false)[0]


func _wear(model: Node3D, race: String, beard_id: String) -> CharacterAppearance:
	var looks := CharacterAppearance.preset(race)
	looks.hair = ""
	looks.beard = beard_id
	assert_true(looks.apply(model), "%s on the %s" % [beard_id, race])
	return looks


## The vertices of [param id]'s level of detail [param lod] in the neutral
## body's space, and its triangles.
func _rest(id: String, lod := 0) -> Dictionary:
	var arrays := HairStyle.find(id).get_lod_mesh(lod).surface_get_arrays(0)
	return {"points": arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array,
			"triangles": arrays[Mesh.ARRAY_INDEX] as PackedInt32Array}


func test_each_beard_is_soft_in_strands_and_within_its_budget() -> void:
	var listed := Array(HairStyle.ids("beard"))
	listed.sort()
	assert_eq(listed, BEARDS, "the creator lists the procedural beards")
	var body: MeshInstance3D = _skeleton().find_child("Body", true, false)
	for id in BEARDS:
		var style := HairStyle.find(id)
		assert_not_null(style, "%s is in assets/hair/" % id)
		if style == null:
			continue
		assert_eq([style.kind, style.rides_joints], ["beard", true], id)
		assert_eq(style.lod_count(), BUDGET.size(), "%s has every level of detail" % id)
		for lod in style.lod_count():
			var triangles: int = style.get_lod_mesh(lod).surface_get_array_index_len(0) / 3
			assert_eq(triangles, style.lods[lod], "%s's sidecar counts LOD%d's triangles" % [id, lod])
			assert_lte(triangles, BUDGET[lod], "%s's LOD%d is within its budget" % [id, lod])
		assert_true(CharacterGear._same_binds(body.skin, style.get_skin()), "%s's skin follows the body's" % id)


func test_a_beard_is_worn_in_its_levels_of_detail_riding_the_joints() -> void:
	var looks := _wear(_model, "dwarf", "beard_braided")
	var levels := CharacterHair.style_meshes(_model, "beard")
	assert_eq(levels.size(), 3)
	for level in levels:
		assert_eq(level.skin, CharacterAppearance.original_skin(_model), "%s takes the unshaped body's skin" % level.name)
	assert_true(looks.bake(_model))
	for level in CharacterHair.style_meshes(_model, "beard"):
		assert_eq(level.mesh.get_blend_shape_count(), 0, "%s is baked" % level.name)


func test_the_old_ids_name_the_new_beards() -> void:
	for old: String in OLD_IDS:
		assert_false(FileAccess.file_exists(HairStyle.HAIR_DIR + old + ".json"), "%s's bust cut is gone" % old)
		assert_eq(HairStyle.canonical_id(old), OLD_IDS[old])
		assert_true(HairStyle.exists(old, "beard"), "%s still names a beard" % old)
		assert_false(HairStyle.exists(old, "hair"))
		assert_eq(HairStyle.find(old), HairStyle.find(OLD_IDS[old]), "%s is the new beard" % old)
		assert_false(old in HairStyle.ids(), "the creator does not list %s" % old)
		assert_true(old in HairStyle.find(OLD_IDS[old]).replaces)


func test_a_save_naming_an_old_beard_wears_the_new_one_and_keeps_its_id() -> void:
	for old: String in OLD_IDS:
		var saved := CharacterAppearance.preset("human").to_dict()
		saved.beard = old
		assert_eq(CharacterAppearance.dict_problem(saved), "", "%s is a valid appearance" % old)
		var looks := CharacterAppearance.from_dict(saved)
		assert_eq(looks.beard, OLD_IDS[old], "%s reads as the new beard" % old)
		assert_eq(looks.to_dict().beard, OLD_IDS[old], "and is saved under its new id")
		assert_true(looks.apply(_model))
		assert_eq(CharacterHair.worn(_model).beard.id, OLD_IDS[old])


func test_brannoc_wears_the_braided_beard() -> void:
	var sheet: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/npcs/brannoc.json"))
	assert_eq(sheet.body.beard, "beard_braided")
	for beard: String in ["beard_braided", "beard_twin_braided_2"]:
		sheet.body.beard = beard
		var parent := Node3D.new()
		add_child_autofree(parent)
		var model := NpcBody.build(sheet, null, parent)
		var worn := CharacterHair.worn(model)
		assert_true(worn.has("beard") and worn.beard.id == "beard_braided", "a sheet naming %s wears the new beard" % beard)
		assert_true(CharacterHair.style_mesh(model, "beard").is_visible_in_tree())


func test_a_moustache_is_whole_and_on_the_upper_lip() -> void:
	for id in BEARDS:
		var mesh := _rest(id)
		var points: PackedVector3Array = mesh.points
		var triangles: PackedInt32Array = mesh.triangles
		var area := 0.0
		for t in range(0, triangles.size(), 3):
			var a := points[triangles[t]]
			var b := points[triangles[t + 1]]
			var c := points[triangles[t + 2]]
			var middle := (a + b + c) / 3.0
			if absf(middle.x) < MIDDLE and middle.y > UPPER_LIP_LOW and middle.y < UPPER_LIP_HIGH \
					and middle.z > FACE_FRONT:
				area += (b - a).cross(c - a).length() / 2.0
		assert_gt(area, MOUSTACHE_AREA, "%s covers %.1f cm² of the middle of the upper lip" % [id, area * 10000.0])
		var top := _middle_top(points)
		assert_between(top, SUBNASALE - UNDER_NOSE, NOSE_TIP,
				"%s reaches %.1f cm above the base of the nose in the middle" % [id, (top - SUBNASALE) * 100.0])


func test_no_beard_lies_over_the_nose() -> void:
	for id in BEARDS:
		for lod in BUDGET.size():
			var top := _middle_top(_rest(id, lod).points)
			assert_lt(top, NOSE_TIP, "%s's LOD%d reaches %.1f cm above the base of the nose in the middle"
					% [id, lod, (top - SUBNASALE) * 100.0])


## The highest of [param points] in the middle of the face, in front of
## FACE_FRONT.
static func _middle_top(points: PackedVector3Array) -> float:
	var top := -INF
	for point in points:
		if absf(point.x) < MIDDLE and point.z > FACE_FRONT:
			top = maxf(top, point.y)
	return top


func test_the_long_wild_beard_hangs_down_the_chest() -> void:
	var low := INF
	for point in _rest(LONG_BEARD).points:
		low = minf(low, point.y)
	assert_lt(low, NECK_BASE - LONG_BEARD_REACH,
			"%s reaches %.0f cm below the base of the neck" % [LONG_BEARD, (NECK_BASE - low) * 100.0])


func test_no_beard_reaches_out_past_the_chest() -> void:
	for id in BEARDS:
		var wide := 0.0
		for lod in BUDGET.size():
			for point in _rest(id, lod).points:
				if point.y < NECK_BASE:
					wide = maxf(wide, absf(point.x))
		assert_lt(wide, BEARD_HALF_WIDTH, "%s reaches %.1f cm to the side below the neck" % [id, wide * 100.0])


func test_a_beard_follows_the_jaw_chin_and_mouth_sliders() -> void:
	for id in BEARDS:
		var looks := _wear(_model, "human", id)
		var mesh := CharacterHair.style_mesh(_model, "beard")
		RENDER.stand(_model)
		var neutral := GearClipping.posed(mesh, _skeleton()).positions as PackedVector3Array
		var sliders := MOUTH_SLIDERS + ([] if id == MOUSTACHE_ONLY else JAW_SLIDERS)
		for slider in sliders:
			var moved := 0.0
			for end in looks.races.slider_range("human", slider):
				var shaped := CharacterAppearance.preset("human")
				shaped.hair = ""
				shaped.beard = id
				assert_eq(shaped.set_value(slider, end), "", slider)
				shaped.apply(_model)
				RENDER.stand(_model)
				var posed := GearClipping.posed(mesh, _skeleton()).positions as PackedVector3Array
				for i in posed.size():
					moved = maxf(moved, posed[i].distance_to(neutral[i]))
			assert_gt(moved, SLIDER_MOVES, "%s follows %s (%.1f mm)" % [id, slider, moved * 1000.0])
		looks.apply(_model)


func test_the_face_of_a_beard_turns_with_the_head() -> void:
	for id in BEARDS:
		_wear(_model, "human", id)
		var mesh := CharacterHair.style_mesh(_model, "beard")
		var rest: PackedVector3Array = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		RENDER.stand(_model)
		var standing := _on_the_head(mesh)
		for turn in [45.0, -45.0]:
			RENDER.stand(_model)
			RENDER.turn_head(_model, turn)
			var turned := _on_the_head(mesh)
			var off := 0.0
			var counted := 0
			for i in rest.size():
				if rest[i].y > MOUTH and rest[i].z > FACE_FRONT_HEAD:
					off = maxf(off, turned[i].distance_to(standing[i]))
					counted += 1
			assert_gt(counted, 0, "%s has a moustache above the mouth" % id)
			assert_lt(off, RIGID, "%s, head turned %d: above the mouth it stays on the head (%.2f mm off)"
					% [id, int(turn), off * 1000.0])


func test_the_braids_follow_the_chin_round() -> void:
	for race: String in ["human", "dwarf"]:
		_wear(_model, race, BRAIDED)
		var mesh := CharacterHair.style_mesh(_model, "beard")
		var rest: PackedVector3Array = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		RENDER.stand(_model)
		var standing := GearClipping.posed(mesh, _skeleton()).positions as PackedVector3Array
		RENDER.turn_head(_model, 45.0)
		var turned := GearClipping.posed(mesh, _skeleton()).positions as PackedVector3Array
		var chin := 0.0
		var chins := 0
		var ends := 0.0
		var count := 0
		for i in rest.size():
			var aside := turned[i].x - standing[i].x
			if rest[i].y > CHIN_LOW and rest[i].y < MOUTH and rest[i].z > FACE_FRONT_HEAD:
				chin += aside
				chins += 1
			elif rest[i].y < BRAID_ENDS:
				ends += aside
				count += 1
		assert_true(chins > 0 and count > 0, "%s has a chin and braids" % BRAIDED)
		if chins == 0 or count == 0:
			continue
		var share := (ends / count) / (chin / chins)
		gut.p("%s on the %s: its braids' ends follow the chin round by %.2f" % [BRAIDED, race, share])
		assert_gt(share, BRAID_FOLLOWS, "on the %s, the braids' ends follow the chin round by %.2f" % [race, share])


func test_the_long_beards_keep_their_curls_on_the_dwarf() -> void:
	for id in LONG_BEARDS:
		_wear(_model, "dwarf", id)
		var mesh := CharacterHair.style_mesh(_model, "beard")
		var arrays := mesh.mesh.surface_get_arrays(0)
		var rest: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		RENDER.stand(_model)
		var posed := GearClipping.posed(mesh, _skeleton()).positions as PackedVector3Array
		var ratios: Array[float] = []
		for t in range(0, indices.size(), 3):
			for k in 3:
				var a := indices[t + k]
				var b := indices[t + (k + 1) % 3]
				var length := rest[a].distance_to(rest[b])
				if rest[a].y < CURLS_BELOW and rest[b].y < CURLS_BELOW and length > 0.0005:
					ratios.append(posed[a].distance_to(posed[b]) / length)
		var sorted := ratios.duplicate()
		sorted.sort()
		var median: float = sorted[sorted.size() / 2]
		var off := 0
		for ratio in ratios:
			off += 1 if ratio / median > SQUASHED or ratio / median < 1.0 / SQUASHED else 0
		var share := float(off) / ratios.size()
		gut.p("%s on the dwarf: %.1f%% of its edges below the neck squashed or stretched" % [id, share * 100.0])
		assert_lte(share, CURLS_KEPT, "%s on the dwarf: %.1f%% of its edges below the neck squashed or stretched"
				% [id, share * 100.0])


## [param mesh]'s vertices in the head bone's space, as posed.
func _on_the_head(mesh: MeshInstance3D) -> PackedVector3Array:
	var skeleton := _skeleton()
	var head := skeleton.get_bone_global_pose(skeleton.find_bone(CharacterGear.HEAD_BONE)).affine_inverse()
	var points := GearClipping.posed(mesh, skeleton).positions as PackedVector3Array
	for i in points.size():
		points[i] = head * points[i]
	return points


func test_beards_stay_out_of_the_body_and_lie_on_the_chest_pieces() -> void:
	var pieces: Array[String] = []
	for piece_id in GearPiece.ids():
		if GearPiece.find(piece_id).slot == "chest":
			pieces.append(piece_id)
	assert_true("iron_breastplate" in pieces, "the thickest chest piece is measured")
	var worst := {}
	for race in RACES:
		var model: Node3D = BASE_BODY.instantiate()
		add_child_autofree(model)
		for id in BEARDS:
			_wear(model, race, id)
			for pose in POSES:
				RENDER.pose_at(model, pose.pose, pose.share)
				if pose.head != 0.0:
					RENDER.turn_head(model, pose.head)
				var levels: Dictionary = LONG_HAIR._clipping(model, range(BUDGET.size()), [] as Array[String], "beard")
				for lod: int in levels:
					levels[lod].shares.merge(_covered(model, lod, pieces))
				for lod: int in levels:
					var found: Dictionary = levels[lod]
					for kind: String in found.shares:
						var turned: bool = pose.head != 0.0
						var inside: Array[float] = INSIDE_BODY_HEAD_TURNED if turned else INSIDE_BODY
						var covered: Array[float] = COVERED_HEAD_TURNED if turned else COVERED
						var limit: float = inside[lod] if kind == "body" else covered[lod]
						assert_lte(found.shares[kind], limit, "%s on the %s, %s, LOD%d: %.2f%% of its %d vertices %s"
								% [id, race, pose.name, lod, found.shares[kind] * 100.0, found.vertices,
								"inside the body" if kind == "body" else "under the " + kind.replace("_", " ")])
						var key := "%s LOD%d %s%s" % [id, lod, kind, ", head turned" if pose.head != 0.0 else ""]
						if found.shares[kind] >= worst.get(key, [-1.0])[0]:
							worst[key] = [found.shares[kind], "%s, %s" % [race, pose.name]]
	var keys := worst.keys()
	keys.sort()
	for key: String in keys:
		gut.p("%s: at most %.2f%% (%s)" % [key, worst[key][0] * 100.0, worst[key][1]])


## The share of [param model]'s beard's level [param lod] that has each of
## [param pieces] in front of it, in the pose the skeleton is in: piece id
## -> share. It puts the pieces on in turn, then takes the chest piece off.
func _covered(model: Node3D, lod: int, pieces: Array[String]) -> Dictionary:
	var skeleton := _skeleton(model)
	var beard := GearClipping.posed(CharacterHair.style_meshes(model, "beard")[lod], skeleton)
	var shares := {}
	for piece_id in pieces:
		CharacterGear.wear(model, GearPiece.find(piece_id))
		var piece := GearClipping.posed(CharacterGear.piece_mesh(model, "chest"), skeleton)
		var faces := PackedVector3Array()
		var indices: PackedInt32Array = piece.indices
		for i in indices.size():
			faces.append(piece.positions[indices[i]])
		var surface := GearClipping.surface(faces)
		var covered := 0
		# In the skeleton's space, where the faces are, the character faces
		# +Z.
		for point: Vector3 in beard.positions:
			if not GearClipping.cross(surface, point, point + Vector3.BACK * PIECE_REACH).is_empty():
				covered += 1
		shares[piece_id] = float(covered) / beard.positions.size()
	CharacterGear.take_off(model, "chest")
	return shares


func test_the_renderer_shows_every_beard() -> void:
	var options := RENDER.parse_args(PackedStringArray(["--out", "/x", "--sheet", "beards", "--only", "beard_goatee",
			"--hair", "hair_side_braid"]))
	assert_eq(options.error, "")
	assert_eq([options.sheet, options.only, options.hair], ["beards", ["beard_goatee"] as Array[String], "hair_side_braid"])
	assert_eq(RENDER.parse_args(PackedStringArray(["--out", "/x", "--sheet", "beards"])).hair, RENDER.BEARD_HAIR,
			"shown with the receding long hair unless --hair says")
	assert_string_contains(RENDER.parse_args(PackedStringArray(["--out", "/x", "--sheet", "beards", "--only",
			"hair_side_braid"])).error, "hair_side_braid", "--only names a beard")
	assert_string_contains(RENDER.parse_args(PackedStringArray(["--out", "/x", "--sheet", "beards", "--hair",
			"beard_goatee"])).error, "beard_goatee", "--hair names a hairstyle")
	var shown := RENDER.styles([] as Array[String], "beard")
	shown.sort()
	assert_eq(shown, BEARDS, "by default, every beard")
	assert_eq(RENDER.styles(["beard_spade_4"] as Array[String], "beard"), ["beard_spade"] as Array[String],
			"an old id renders its new beard")
