extends GutTest
## The short procedural hairstyles (#204; docs/DESIGN.md, "Hair and
## beards"): the styles tools/blender/build_hair.py wrote to assets/hair/
## from their data files in tools/blender/hair/, as the game wears them
## (tests/test_build_hair.gd tests the tool; tests/test_long_hair.gd the
## long styles).
##
## - Each is soft and drawn in strands, rides the joints the body shapes
##   move (#215), and has its levels of detail within the budget, skinned
##   to the body.
## - The ids of the bust cuts they replaced still name them: an appearance
##   (a save, an NPC's sheet) that names one wears the new style and keeps
##   its new id. The two tousled cuts became one style. So do the tied-up
##   styles' (#220), the two top buns one style, and the long and braided
##   styles' (#221). Every one of the 25
##   hairstyle ids the creator offered before #203 still names a
##   hairstyle.
## - Head pieces hide them.
## - On the head, they stay rigid as the head turns, and ride the joints as
##   a slider moves the head (leg length).
## - They follow the head size slider, and over the cranium stay out of the
##   head at either end of it.
## - How much of each lies inside the body, and inside the iron breastplate
##   (the slicked-back hair reaches the collar), on the human, elf and dwarf
##   presets, standing, with the head turned either way and walking
##   (tests/test_long_hair.gd measures it, within its limits).
## - The buzz cut is a thin layer on the scalp, and the crest's sides are
##   shaved to stubble while its middle stands up.

const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
const LONG_HAIR := preload("res://tests/test_long_hair.gd")
const RENDER := preload("res://tools/render_hair.gd")
const STYLES: Array[String] = ["hair_buzz_cut", "hair_crest", "hair_crop_side_part", "hair_pixie_cut",
		"hair_short_curls", "hair_slicked_back", "hair_springy_curls", "hair_tousled"]
## The bust cuts each replaced. The two tousled cuts were nearly the same,
## and are one style now. Then the tied-up styles' (#220; tests/
## test_tied_hair.gd tests them as worn): the two top buns were nearly the
## same too. Then the long and braided styles' (#221; tests/
## test_braided_hair.gd tests them as worn).
const OLD_IDS := {"hair_buzz_cut_3": "hair_buzz_cut", "hair_crest_1": "hair_crest",
		"hair_crop_side_part_3": "hair_crop_side_part", "hair_pixie_cut_2": "hair_pixie_cut",
		"hair_short_curls_1": "hair_short_curls", "hair_short_curls_2": "hair_springy_curls",
		"hair_slicked_back_4": "hair_slicked_back", "hair_tousled_short_1": "hair_tousled",
		"hair_tousled_short_4": "hair_tousled",
		"hair_topknot_shaved_sides_2": "hair_topknot", "hair_topknot_shaved_sides_4": "hair_topknot_shaved",
		"hair_top_bun_1": "hair_top_bun", "hair_top_bun_4": "hair_top_bun",
		"hair_braided_crown_1": "hair_braided_crown", "hair_half_up_knot_3": "hair_half_up_knot",
		"hair_high_ponytail_4": "hair_high_ponytail", "hair_low_ponytail_3": "hair_low_ponytail",
		"hair_chin_bob_1": "hair_chin_bob", "hair_long_braid_1": "hair_long_braid",
		"hair_twin_braids_1": "hair_twin_braids", "hair_straight_shoulder_3": "hair_straight_long",
		"hair_wavy_shoulder_3": "hair_wavy_long"}
## Every hairstyle the creator offered before #203, cut from the busts.
const BUST_IDS: Array[String] = ["hair_braided_crown_1", "hair_buzz_cut_3", "hair_chin_bob_1", "hair_crest_1",
		"hair_crop_side_part_3", "hair_half_up_knot_3", "hair_high_ponytail_4", "hair_long_braid_1",
		"hair_low_ponytail_3", "hair_pixie_cut_2", "hair_receding_long_3", "hair_short_curls_1",
		"hair_short_curls_2", "hair_side_braid_1", "hair_slicked_back_4", "hair_straight_shoulder_3",
		"hair_top_bun_1", "hair_top_bun_4", "hair_topknot_shaved_sides_2", "hair_topknot_shaved_sides_4",
		"hair_tousled_short_1", "hair_tousled_short_4", "hair_twin_braids_1", "hair_wavy_shoulder_3",
		"hair_wild_mane_3"]
const RACES: Array[String] = ["human", "elf", "dwarf"]
## The most triangles a style may have at each level of detail
## (docs/DESIGN.md, "Hair and beards"; approved with #202's look).
const BUDGET: Array[int] = [25000, 8000, 2500]
## The poses measured (as tests/test_long_hair.gd's).
const POSES: Array[Dictionary] = [
	{"name": "standing", "pose": &"idle", "share": 0.0, "head": 0.0},
	{"name": "head turned left", "pose": &"idle", "share": 0.0, "head": 45.0},
	{"name": "head turned right", "pose": &"idle", "share": 0.0, "head": -45.0},
	{"name": "walking, 25%", "pose": &"walk", "share": 0.25, "head": 0.0},
]
## The neutral body's chin (y, metres; build_hair.py's HEAD_DOWN_TO): above
## it, hair stays within RIGID (metres) of where it sat on the head.
const CHIN := 1.64
const RIGID := 0.0005
## How far (metres) the head size slider must move the hair at one of its
## ends, at least; and the neutral body's ears' top (y, metres), above
## which the hair lies on the cranium.
const SLIDER_MOVES := 0.005
const EAR_TOP := 1.70
## The buzz cut lies within BUZZ_LIFT of the skin (metres) at LOD0, as built.
const BUZZ_LIFT := 0.008
## The crest's sides: further than CREST_SIDE from the middle (x, metres),
## between the ears' top and the crown (y), its hair lies within
## STUBBLE_LIFT of the skin; its middle reaches CREST_HEIGHT above the
## crown at least (y, metres).
const CREST_SIDE := 0.055
const SIDES := [1.70, 1.78]
const STUBBLE_LIFT := 0.003
const CROWN := 1.798
const CREST_HEIGHT := 0.06

var _model: Node3D


func before_each() -> void:
	_model = BASE_BODY.instantiate()
	add_child_autofree(_model)


func _skeleton(model: Node3D = _model) -> Skeleton3D:
	return model.find_children("*", "Skeleton3D", true, false)[0]


func _wear(model: Node3D, race: String, style_id: String) -> CharacterAppearance:
	var looks := CharacterAppearance.preset(race)
	looks.hair = style_id
	looks.beard = ""
	assert_true(looks.apply(model), "%s on the %s" % [style_id, race])
	return looks


func _pose(model: Node3D, pose: Dictionary) -> void:
	RENDER.pose_at(model, pose.pose, pose.share)
	if pose.head != 0.0:
		RENDER.turn_head(model, pose.head)


func test_each_short_style_is_soft_in_strands_and_within_its_budget() -> void:
	var body: MeshInstance3D = _skeleton().find_child("Body", true, false)
	for id in STYLES:
		var style := HairStyle.find(id)
		assert_not_null(style, "%s is in assets/hair/" % id)
		if style == null:
			continue
		assert_eq([style.kind, style.fit, style.strands, style.rides_joints], ["hair", "soft", true, true], id)
		assert_true(id in HairStyle.ids("hair"), "the creator lists %s" % id)
		assert_eq(style.lod_count(), BUDGET.size(), "%s has every level of detail" % id)
		for lod in style.lod_count():
			var triangles: int = style.get_lod_mesh(lod).surface_get_array_index_len(0) / 3
			assert_eq(triangles, style.lods[lod], "%s's sidecar counts LOD%d's triangles" % [id, lod])
			assert_lte(triangles, BUDGET[lod], "%s's LOD%d is within its budget" % [id, lod])
			if lod > 0:
				assert_lt(triangles, style.lods[lod - 1], "%s's LOD%d is lighter than the one before" % [id, lod])
		assert_true(CharacterGear._same_binds(body.skin, style.get_skin()), "%s's skin follows the body's" % id)
		_wear(_model, "elf", id)
		var levels := CharacterHair.style_meshes(_model, "hair")
		assert_eq(levels.size(), BUDGET.size(), "%s is worn in its levels of detail" % id)
		for level in levels:
			assert_eq(level.skin, CharacterAppearance.original_skin(_model), "%s rides the joints" % level.name)


func test_the_old_ids_name_the_new_styles() -> void:
	for old: String in OLD_IDS:
		assert_false(FileAccess.file_exists(HairStyle.HAIR_DIR + old + ".json"), "%s's bust cut is gone" % old)
		assert_eq(HairStyle.canonical_id(old), OLD_IDS[old])
		assert_true(HairStyle.exists(old, "hair"), "%s still names a hairstyle" % old)
		assert_eq(HairStyle.find(old), HairStyle.find(OLD_IDS[old]), "%s is the new style" % old)
		assert_false(old in HairStyle.ids(), "the creator does not list %s" % old)
		assert_true(old in HairStyle.find(OLD_IDS[old]).replaces, "%s names %s" % [OLD_IDS[old], old])


func test_every_old_hairstyle_id_still_loads_and_is_worn() -> void:
	assert_eq(BUST_IDS.size(), 25)
	for old in BUST_IDS:
		var saved := CharacterAppearance.preset("human").to_dict()
		saved.hair = old
		assert_eq(CharacterAppearance.dict_problem(saved), "", "%s is a valid appearance" % old)
		var looks := CharacterAppearance.from_dict(saved)
		var now := HairStyle.canonical_id(old)
		assert_ne(now, "", "%s names a hairstyle" % old)
		assert_eq(looks.hair, now, "%s reads as %s" % [old, now])
		assert_eq(looks.to_dict().hair, now, "and is saved under that id")
		assert_true(looks.apply(_model), "%s is worn" % old)
		assert_eq(CharacterHair.worn(_model).hair.id, now)
		# Since #221 none is a bust cut any more: every one is procedural.
		assert_true(HairStyle.find(now).strands and HairStyle.find(now).fit == "soft", "%s is procedural" % now)


func test_head_pieces_hide_short_hair() -> void:
	for id in STYLES:
		_wear(_model, "human", id)
		var hair := CharacterHair.style_node(_model, "hair")
		assert_true(hair.is_visible_in_tree(), "%s shows bare-headed" % id)
		for piece: String in ["full_helm", "cap", "open_helmet", "headscarf"]:
			CharacterGear.wear(_model, GearPiece.find(piece))
			assert_false(hair.is_visible_in_tree(), "the %s hides %s" % [piece, id])
		CharacterGear.take_off(_model, "head")
		assert_true(hair.is_visible_in_tree(), "%s shows again" % id)


func test_on_the_head_it_stays_rigid_and_rides_the_joints() -> void:
	for id in STYLES:
		var looks := _wear(_model, "human", id)
		var mesh := CharacterHair.style_mesh(_model, "hair")
		var rest: PackedVector3Array = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		_pose(_model, POSES[0])
		var standing := _on_the_head(mesh)
		for pose: Dictionary in [POSES[1], POSES[2], POSES[3]]:
			_pose(_model, pose)
			assert_lt(_off_head(rest, standing, _on_the_head(mesh)), RIGID, "%s, %s: it stays on the head" % [id, pose.name])
		for end in looks.races.slider_range("human", "leg_length"):
			var shaped := CharacterAppearance.preset("human")
			shaped.hair = id
			assert_eq(shaped.set_value("leg_length", end), "")
			shaped.apply(_model)
			_pose(_model, POSES[0])
			assert_lt(_off_head(rest, standing, _on_the_head(mesh)), RIGID,
					"%s, leg length at %.1f: it rides the joints, on the head" % [id, end])
			var shapes := []
			for shape in mesh.mesh.get_blend_shape_count():
				shapes.append(String(mesh.mesh.get_blend_shape_name(shape)))
			assert_false("leg_length_pos" in shapes, "%s leaves leg length to the joints" % id)
		looks.apply(_model)


## How far (metres), at most, the vertices of [param rest] above the chin
## lie in [param posed] from [param standing] (both _on_the_head()).
static func _off_head(rest: PackedVector3Array, standing: PackedVector3Array, posed: PackedVector3Array) -> float:
	var worst := 0.0
	for i in rest.size():
		if rest[i].y > CHIN:
			worst = maxf(worst, posed[i].distance_to(standing[i]))
	return worst


## [param mesh]'s vertices in the head bone's space, as posed.
func _on_the_head(mesh: MeshInstance3D) -> PackedVector3Array:
	var skeleton := _skeleton()
	var head := skeleton.get_bone_global_pose(skeleton.find_bone(CharacterGear.HEAD_BONE)).affine_inverse()
	var points := GearClipping.posed(mesh, skeleton).positions as PackedVector3Array
	for i in points.size():
		points[i] = head * points[i]
	return points


func test_it_follows_the_head_size_and_stays_out_of_the_head() -> void:
	for id in STYLES:
		var looks := _wear(_model, "human", id)
		_pose(_model, POSES[0])
		var mesh := CharacterHair.style_mesh(_model, "hair")
		var neutral := GearClipping.posed(mesh, _skeleton()).positions as PackedVector3Array
		var moved := 0.0
		for end in looks.races.slider_range("human", "head_size"):
			var shaped := CharacterAppearance.preset("human")
			shaped.hair = id
			assert_eq(shaped.set_value("head_size", end), "")
			shaped.apply(_model)
			_pose(_model, POSES[0])
			var posed := GearClipping.posed(mesh, _skeleton()).positions as PackedVector3Array
			for i in posed.size():
				moved = maxf(moved, posed[i].distance_to(neutral[i]))
			var inside := _inside_cranium(_model, mesh, posed)
			assert_lte(inside, LONG_HAIR.INSIDE_BODY[0], "%s, head size at %.2f: %.2f%% of it on the cranium inside it"
					% [id, end, inside * 100.0])
		assert_gt(moved, SLIDER_MOVES, "%s follows the head size (%.1f mm)" % [id, moved * 1000.0])
		looks.apply(_model)


## The share of [param mesh]'s vertices (posed: [param points]) over the
## cranium, above the ears ([constant EAR_TOP], as built), that lie more than
## LONG_HAIR.DEPTH under the skin of [param model]'s body. Lower, around
## the ears, the head size slider's smallest end pulls the skin in under the
## hair (the approved long styles too).
func _inside_cranium(model: Node3D, mesh: MeshInstance3D, points: PackedVector3Array) -> float:
	var skeleton := _skeleton(model)
	var body := GearClipping.posed(skeleton.find_child("Body", true, false), skeleton)
	var rest: PackedVector3Array = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var nearest: PackedInt32Array = LONG_HAIR._nearest(points, body.positions)
	var over := 0
	var inside := 0
	for n in points.size():
		if rest[n].y < EAR_TOP or nearest[n] < 0:
			continue
		over += 1
		if (points[n] - body.positions[nearest[n]]).dot(body.normals[nearest[n]]) < -LONG_HAIR.DEPTH:
			inside += 1
	return float(inside) / maxi(over, 1)


func test_short_hair_stays_out_of_the_body_and_the_breastplate() -> void:
	var worst := {}
	for race in RACES:
		var model: Node3D = BASE_BODY.instantiate()
		add_child_autofree(model)
		for id in STYLES:
			_wear(model, race, id)
			for pose in POSES:
				_pose(model, pose)
				var levels: Dictionary = LONG_HAIR._clipping(model, range(BUDGET.size()), ["iron_breastplate"] as Array[String])
				for lod: int in levels:
					var found: Dictionary = levels[lod]
					for kind: String in found.shares:
						var limit: float = LONG_HAIR.INSIDE_BODY[lod] if kind == "body" else LONG_HAIR.UNDER_PIECE[lod]
						assert_lte(found.shares[kind], limit, "%s on the %s, %s, LOD%d: %.2f%% inside the %s (at most %.1f%%)"
								% [id, race, pose.name, lod, found.shares[kind] * 100.0, kind.replace("_", " "), limit * 100.0])
						var key := "%s LOD%d %s" % [id, lod, kind]
						if found.shares[kind] >= worst.get(key, [-1.0])[0]:
							worst[key] = [found.shares[kind], "%s, %s" % [race, pose.name]]
	var keys := worst.keys()
	keys.sort()
	for key: String in keys:
		gut.p("%s: at most %.2f%% (%s)" % [key, worst[key][0] * 100.0, worst[key][1]])


func test_the_buzz_cut_is_thin_and_the_crest_has_shaved_sides() -> void:
	var body: MeshInstance3D = _skeleton().find_child("Body", true, false)
	var skin := {"positions": PackedVector3Array(), "normals": PackedVector3Array()}
	for surface in body.mesh.get_surface_count():
		var arrays := body.mesh.surface_get_arrays(surface)
		skin.positions.append_array(arrays[Mesh.ARRAY_VERTEX])
		skin.normals.append_array(arrays[Mesh.ARRAY_NORMAL])
	var buzz := _lift(HairStyle.find("hair_buzz_cut").get_lod_mesh(0), skin)
	var thickest := 0.0
	for lift in buzz.lifts:
		thickest = maxf(thickest, lift)
	assert_lt(thickest, BUZZ_LIFT, "the buzz cut lies within %.0f mm of the scalp (%.1f mm)" % [BUZZ_LIFT * 1000.0, thickest * 1000.0])
	var crest := _lift(HairStyle.find("hair_crest").get_lod_mesh(0), skin)
	var sides := 0
	var shaved := 0
	var top := -INF
	for i in crest.points.size():
		var point: Vector3 = crest.points[i]
		top = maxf(top, point.y)
		if absf(point.x) > CREST_SIDE and point.y > SIDES[0] and point.y < SIDES[1]:
			sides += 1
			shaved += 1 if crest.lifts[i] < STUBBLE_LIFT else 0
	assert_gt(sides, 0, "the crest has hair on the sides")
	assert_eq(shaved, sides, "the crest's sides are stubble: %d of %d vertices lie close to the skin" % [shaved, sides])
	assert_gt(top, CROWN + CREST_HEIGHT, "the crest stands up off the crown")


## The vertices of [param mesh] (as built, the neutral body's space) and how
## far each lies off the nearest of [param skin] (the neutral body's
## "positions" and "normals"), along its normal.
static func _lift(mesh: Mesh, skin: Dictionary) -> Dictionary:
	var points: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var nearest: PackedInt32Array = LONG_HAIR._nearest(points, skin.positions)
	var lifts := PackedFloat32Array()
	for n in points.size():
		var i := nearest[n]
		lifts.append(INF if i < 0 else (points[n] - skin.positions[i]).dot(skin.normals[i]))
	return {"points": points, "lifts": lifts}
