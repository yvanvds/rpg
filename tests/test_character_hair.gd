extends GutTest
## Hairstyles and beards as the game wears them (#43;
## scripts/characters/hair_style.gd, character_hair.gd; docs/design/hair.md), on
## one or two styles. The styles themselves, which tools/blender/build_hair.py
## wrote to assets/hair/, are approved and not measured again (#269); a new one
## is, by hand, with tools/check_asset.gd. Covered here:
##
## - A sidecar must say it is soft and drawn in strands: the rigid fit and
##   the material without strands, the bust cuts', are gone (#228). And it
##   must say it rides the joints: the body's fitted skin, which no style
##   had taken since #215, is gone too (#231).
## - A hairstyle and a beard attach to a base body, under its skeleton,
##   skinned with the unshaped body's skin, as they ride the joints (#215),
##   and drawn in strands.
## - Both are worn in their levels of detail, each skinned to the body,
##   drawn over its stretch of distance and in the hair colour; bake bakes
##   each, and a style put on a baked model is baked at once. The import
##   thinned none of them out further (#315).
## - CharacterAppearance.apply puts on its hairstyle and beard, swaps them
##   when they change and takes them off for "", in the hair colour.
## - A beard's blend shapes take the face sliders' weights after apply, so
##   it follows the jaw and chin; bake bakes it to match.
## - The full helm and the cap hide the hairstyle, every level of it; the
##   open helmet hides the hairstyle but not the beard; the full helm hides
##   the beard too.
## - NpcBody.top (where an NPC's nameplate floats) counts the hairstyle
##   where it sits on the head as soon as the model is built, and not
##   when a head piece hides it.
## - The ids of the bust cuts the procedural styles replaced (#203 to #205,
##   #220, #221) still name them: an appearance (a save, an NPC's sheet)
##   that names one wears the new style and keeps its new id. Every one of
##   the 25 hairstyle ids the creator offered before #203 still names a
##   hairstyle. Brannoc wears the receding hair and the braided beard,
##   Marta the top bun and Elowen the straight hair.

const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
## How close a baked beard vertex must be to the live one, in metres.
const BAKE_TOLERANCE := 0.0005
## The hairstyle and the beard worn here.
const HAIR := "hair_wild_mane"
const BEARD := "beard_braided"
## The bust cuts each procedural style replaced, by kind: the short styles
## (#204; the two tousled cuts became one style), the long ones (#203), the
## tied-up ones (#220; the two top buns became one style), the long and
## braided ones (#221) and the beards (#205; the short boxed beard is new).
const OLD_IDS := {
	"hair": {"hair_buzz_cut_3": "hair_buzz_cut", "hair_crest_1": "hair_crest",
		"hair_crop_side_part_3": "hair_crop_side_part", "hair_pixie_cut_2": "hair_pixie_cut",
		"hair_short_curls_1": "hair_short_curls", "hair_short_curls_2": "hair_springy_curls",
		"hair_slicked_back_4": "hair_slicked_back", "hair_tousled_short_1": "hair_tousled",
		"hair_tousled_short_4": "hair_tousled",
		"hair_receding_long_3": "hair_receding_long", "hair_side_braid_1": "hair_side_braid",
		"hair_wild_mane_3": "hair_wild_mane",
		"hair_topknot_shaved_sides_2": "hair_topknot", "hair_topknot_shaved_sides_4": "hair_topknot_shaved",
		"hair_top_bun_1": "hair_top_bun", "hair_top_bun_4": "hair_top_bun",
		"hair_braided_crown_1": "hair_braided_crown", "hair_half_up_knot_3": "hair_half_up_knot",
		"hair_high_ponytail_4": "hair_high_ponytail", "hair_low_ponytail_3": "hair_low_ponytail",
		"hair_chin_bob_1": "hair_chin_bob", "hair_long_braid_1": "hair_long_braid",
		"hair_twin_braids_1": "hair_twin_braids", "hair_straight_shoulder_3": "hair_straight_long",
		"hair_wavy_shoulder_3": "hair_wavy_long"},
	"beard": {"beard_boxed_short_3": "beard_boxed", "beard_forked_1": "beard_forked",
		"beard_full_round_2": "beard_full", "beard_goatee_4": "beard_goatee",
		"beard_handlebar_moustache_3": "beard_handlebar_moustache", "beard_spade_4": "beard_spade",
		"beard_twin_braided_2": "beard_braided", "beard_wild_long_2": "beard_wild_long"},
}
## The styles each NPC's sheet names, and an old id of each, which a sheet
## may name too.
const NPC_STYLES := {
	"brannoc": {"hair": ["hair_receding_long", "hair_receding_long_3"], "beard": ["beard_braided", "beard_twin_braided_2"]},
	"marta": {"hair": ["hair_top_bun", "hair_top_bun_1"]},
	"elowen": {"hair": ["hair_straight_long", "hair_straight_shoulder_3"]},
}

var _model: Node3D


func before_each() -> void:
	_model = BASE_BODY.instantiate()
	add_child_autofree(_model)


func _skeleton(model: Node3D = _model) -> Skeleton3D:
	return model.find_children("*", "Skeleton3D", true, false)[0]


func test_a_sidecar_is_soft_drawn_in_strands_and_rides_the_joints() -> void:
	var sidecar: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HairStyle.HAIR_DIR + "hair_wild_mane.json"))
	assert_eq(HairStyle.dict_problem(sidecar), "")
	var bad := {}
	for rides: Variant in [false, null, "yes"]:
		bad = sidecar.duplicate()
		bad.rides_joints = rides
		assert_string_contains(HairStyle.dict_problem(bad), "\"rides_joints\" must be true", "rides_joints %s" % rides)
		assert_null(HairStyle.from_dict(bad), "rides_joints %s" % rides)
	bad = sidecar.duplicate()
	bad.erase("rides_joints")
	assert_string_contains(HairStyle.dict_problem(bad), "\"rides_joints\" must be true", "a sidecar that does not say it rides the joints")
	for fit: Variant in ["rigid", null, 1]:
		bad = sidecar.duplicate()
		bad.fit = fit
		bad.bone = "head"
		assert_string_contains(HairStyle.dict_problem(bad), "\"fit\" must be \"soft\"", "fit %s" % fit)
		assert_null(HairStyle.from_dict(bad), "fit %s" % fit)
	bad = sidecar.duplicate()
	bad.erase("fit")
	assert_string_contains(HairStyle.dict_problem(bad), "\"fit\" must be \"soft\"", "a sidecar without a fit")
	for strands: Variant in [false, null, "yes"]:
		bad = sidecar.duplicate()
		bad.strands = strands
		assert_string_contains(HairStyle.dict_problem(bad), "\"strands\" must be true", "strands %s" % strands)
	bad = sidecar.duplicate()
	bad.erase("strands")
	assert_string_contains(HairStyle.dict_problem(bad), "\"strands\" must be true", "a sidecar without strands")
	assert_false(ResourceLoader.exists("res://assets/hair/hair.tres"), "the material without strands is gone")
	assert_false(ResourceLoader.exists("res://scenes/characters/painterly_hair.gdshader"), "and its shader")


func test_a_hairstyle_and_a_beard_attach_riding_the_joints() -> void:
	CharacterAppearance.preset("human").apply(_model)
	var skeleton := _skeleton()
	for id: String in [HAIR, BEARD]:
		var style := HairStyle.find(id)
		assert_true(CharacterHair.wear(_model, style), "%s is worn" % id)
		var node := CharacterHair.style_node(_model, style.kind)
		var mesh := CharacterHair.style_mesh(_model, style.kind)
		assert_not_null(mesh, "%s has its mesh on the model" % id)
		if mesh == null:
			continue
		assert_eq(node.get_parent(), skeleton, "%s is under the skeleton" % id)
		assert_false(node is BoneAttachment3D, "%s is not on a bone" % id)
		assert_eq(CharacterHair.worn(_model)[style.kind], style)
		var material := mesh.mesh.surface_get_material(0) as ShaderMaterial
		assert_eq(material.shader.resource_path, "res://scenes/characters/painterly_hair_strands.gdshader", "%s's material" % id)
		assert_eq(material.get_shader_parameter(&"shade"), style.shade)
		assert_eq(mesh.skin, CharacterAppearance.original_skin(_model),
				"%s takes the unshaped body's skin, to ride the joints" % id)
		assert_true(mesh.get_meta(CharacterAppearance.META_RIDES_JOINTS, false), "%s is marked as riding the joints" % id)
	assert_eq(CharacterHair.worn(_model).size(), 2, "one hairstyle and one beard at a time")
	assert_eq(_skeleton().get_children().filter(func(n: Node) -> bool: return n.name == "Hair").size(), 1)


## How many blend shapes of [param mesh] a bake should have left out: all but the
## expressions, which a beard follows (test_character_face.gd).
func _slider_shapes(mesh: MeshInstance3D) -> int:
	var count := 0
	for index in mesh.mesh.get_blend_shape_count():
		count += int(not ExpressionBake.is_expression(mesh.mesh.get_blend_shape_name(index)))
	return count


func test_hair_and_beard_are_worn_in_their_levels_of_detail_and_baked() -> void:
	var looks := CharacterAppearance.preset("dwarf")
	looks.hair = HAIR
	looks.beard = BEARD
	looks.hair_color = Color.html("#a8542c")
	assert_true(looks.apply(_model))
	var node := CharacterHair.style_node(_model, "hair")
	assert_eq(node.get_parent(), _skeleton(), "the hair is on the skeleton")
	assert_false(node is BoneAttachment3D, "not on the head bone")
	var levels := CharacterHair.style_meshes(_model, "hair")
	assert_eq(levels.size(), 3)
	var body: MeshInstance3D = _skeleton().find_child("Body", true, false)
	var ends: Array[float] = [0.0]
	for lod in levels.size():
		var level := levels[lod]
		assert_eq(String(level.name), CharacterHair.LOD_NODES[lod])
		assert_eq(level.skin, CharacterAppearance.original_skin(_model), "LOD%d takes the unshaped body's skin" % lod)
		assert_ne(level.skin, body.skin, "LOD%d rides the joints: not the body's fitted skin" % lod)
		assert_eq(level.get_node_or_null(level.skeleton), _skeleton(), "LOD%d is skinned to the skeleton" % lod)
		assert_eq(level.get_instance_shader_parameter(&"hair_color"), looks.hair_color, "LOD%d is in the hair colour" % lod)
		assert_eq(level.visibility_range_begin, ends[-1], "LOD%d begins where the one before ends" % lod)
		ends.append(level.visibility_range_end)
		var weights := CharacterAppearance.applied_weights(_model)
		var driven := 0
		for i in level.mesh.get_blend_shape_count():
			var shape: StringName = level.mesh.get_blend_shape_name(i)
			assert_almost_eq(level.get_blend_shape_value(i), float(weights.get(String(shape), 0.0)), 0.00001)
			driven += 1 if absf(weights.get(String(shape), 0.0)) > 0.0 else 0
		assert_gt(driven, 0, "LOD%d takes the preset's shapes" % lod)
	assert_eq(ends.slice(1), [HairStyle.LOD_DISTANCES[0], HairStyle.LOD_DISTANCES[1], 0.0],
			"LOD0 is drawn up close, LOD1 to the middle distance and LOD2 beyond")
	var beard_levels := CharacterHair.style_meshes(_model, "beard")
	assert_eq(beard_levels.size(), 3, "the beard too is worn in its levels of detail")
	for level in beard_levels:
		assert_eq(level.skin, CharacterAppearance.original_skin(_model), "the beard's %s takes the unshaped body's skin" % level.name)
	for level in levels + beard_levels:
		var surface := RenderingServer.mesh_get_surface(level.mesh.get_rid(), 0)
		assert_gt(int(surface.get("index_count", 0)), 0)
		assert_eq(surface.get("lods", []).size(), 0, "the import thinned %s out further" % level.name)
	assert_true(looks.bake(_model))
	for kind: String in ["hair", "beard"]:
		for level in CharacterHair.style_meshes(_model, kind):
			assert_eq(_slider_shapes(level), 0, "the %s's %s is baked" % [kind, level.name])
			assert_eq(level.get_instance_shader_parameter(&"hair_color"), looks.hair_color)
	assert_true(CharacterHair.wear(_model, HairStyle.find("hair_side_braid")), "long hair put on a baked model")
	for level in CharacterHair.style_meshes(_model, "hair"):
		assert_eq(level.mesh.get_blend_shape_count(), 0, "is baked at once")


## A gnome's head is larger for its body (#384), and its beard goes with it all the way down, though the lower part
## hangs on other bones: it is as much larger as the head.
func test_a_beard_grows_with_a_gnomes_head() -> void:
	var tips: Array[float] = []
	for race: String in ["human", "gnome"]:
		var model: Node3D = BASE_BODY.instantiate()
		add_child_autofree(model)
		var looks := CharacterAppearance.preset(race)
		looks.beard = "beard_wild_long"
		assert_true(looks.apply(model))
		var large: float = CharacterAppearance.applied_weights(model).get(CharacterAppearance.LARGE_HEAD_SHAPE, 0.0)
		assert_almost_eq(large, 1.0 if race == "gnome" else 0.0, 0.0001)
		for level in CharacterHair.style_meshes(model, "beard"):
			var shape := level.find_blend_shape_by_name(CharacterAppearance.LARGE_HEAD_SHAPE)
			assert_eq(level.get_blend_shape_value(shape), large, "%s's %s" % [race, level.name])
		assert_true(looks.bake(model))
		var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
		var head := skeleton.get_bone_global_rest(skeleton.find_bone(&"Head")).origin.y
		tips.append((head - _lowest(CharacterHair.style_meshes(model, "beard")[0], skeleton)) / CharacterAppearance.head_size_of(model))
	assert_almost_eq(tips[1], tips[0], 0.06, "as long for the head")


## How high the lowest vertex of [param mesh] is, as [param skeleton] poses it.
func _lowest(mesh: MeshInstance3D, skeleton: Skeleton3D) -> float:
	var arrays := mesh.mesh.surface_get_arrays(0)
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var carried: Array[Transform3D] = []
	for bind in mesh.skin.get_bind_count():
		var bone := skeleton.find_bone(mesh.skin.get_bind_name(bind))
		carried.append(skeleton.get_bone_global_pose(bone if bone >= 0 else mesh.skin.get_bind_bone(bind)) * mesh.skin.get_bind_pose(bind))
	var each := bones.size() / (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var lowest := INF
	for i in arrays[Mesh.ARRAY_VERTEX].size():
		var y := 0.0
		for k in each:
			y += (carried[bones[i * each + k]] * arrays[Mesh.ARRAY_VERTEX][i]).y * weights[i * each + k]
		lowest = minf(lowest, y)
	return lowest


func test_apply_puts_on_swaps_and_takes_off_the_hair_in_its_colour() -> void:
	var looks := CharacterAppearance.preset("dwarf")
	looks.hair = "hair_top_bun"
	looks.beard = "beard_spade"
	looks.hair_color = Color.html("#a8542c")
	assert_true(looks.apply(_model))
	var worn := CharacterHair.worn(_model)
	assert_eq(worn.hair.id, "hair_top_bun")
	assert_eq(worn.beard.id, "beard_spade")
	for kind in ["hair", "beard"]:
		assert_eq(CharacterHair.style_mesh(_model, kind).get_instance_shader_parameter(&"hair_color"), looks.hair_color,
				"the %s is in the hair colour" % kind)
	var beard_node := CharacterHair.style_node(_model, "beard")
	looks.hair_color = Color.html("#d8c08e")
	looks.apply(_model)
	assert_eq(CharacterHair.style_node(_model, "beard"), beard_node, "the same beard is not put on again")
	assert_eq(CharacterHair.style_mesh(_model, "beard").get_instance_shader_parameter(&"hair_color"), looks.hair_color)
	looks.hair = "hair_buzz_cut"
	looks.beard = ""
	looks.apply(_model)
	worn = CharacterHair.worn(_model)
	assert_eq(worn.hair.id, "hair_buzz_cut", "a new hairstyle in place of the old")
	assert_false(worn.has("beard"), "no beard")
	assert_null(_skeleton().get_node_or_null("Beard"))
	assert_eq(CharacterHair.style_mesh(_model, "hair").get_instance_shader_parameter(&"hair_color"), looks.hair_color)


func test_a_beard_follows_the_face_sliders_and_survives_bake() -> void:
	var looks := CharacterAppearance.preset("human")
	looks.beard = "beard_full"
	looks.apply(_model)
	var beard := CharacterHair.style_mesh(_model, "beard")
	var neutral := _live_vertices(beard)
	for id in ["jaw_width", "chin_length", "chin_width"]:
		var span := looks.races.slider_range("human", id)
		assert_eq(looks.set_value(id, span[1]), "", id)
	looks.apply(_model)
	var weights := CharacterAppearance.applied_weights(_model)
	var driven := 0
	for i in beard.mesh.get_blend_shape_count():
		var shape := String(beard.mesh.get_blend_shape_name(i))
		assert_almost_eq(beard.get_blend_shape_value(i), float(weights.get(shape, 0.0)), 0.00001, shape)
		driven += 1 if absf(weights.get(shape, 0.0)) > 0.0 else 0
	assert_gt(driven, 0, "the face sliders drive some of the beard's shapes")
	var shaped := _live_vertices(beard)
	var moved := 0.0
	for i in neutral.size():
		moved = maxf(moved, neutral[i].distance_to(shaped[i]))
	assert_gt(moved, 0.005, "a wide, long jaw moves the beard (%.1f mm)" % (moved * 1000.0))

	assert_true(looks.bake(_model))
	beard = CharacterHair.style_mesh(_model, "beard")
	assert_eq(_slider_shapes(beard), 0, "the baked beard has none of the sliders' blend shapes")
	var baked: PackedVector3Array = beard.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var worst := 0.0
	for i in mini(baked.size(), shaped.size()):
		worst = maxf(worst, baked[i].distance_to(shaped[i]))
	assert_eq(baked.size(), shaped.size())
	assert_lt(worst, BAKE_TOLERANCE, "baked within 0.5 mm of live (%.3f mm)" % (worst * 1000.0))
	assert_eq(beard.get_instance_shader_parameter(&"hair_color"), looks.hair_color, "keeps the hair colour")
	assert_eq(beard.skin, CharacterAppearance.original_skin(_model), "keeps the unshaped body's skin: it rides the joints")


func test_a_beard_put_on_a_baked_model_is_baked_at_once() -> void:
	var looks := CharacterAppearance.preset("dwarf")
	looks.bake(_model)
	assert_true(CharacterHair.wear(_model, HairStyle.find("beard_goatee")))
	assert_eq(_slider_shapes(CharacterHair.style_mesh(_model, "beard")), 0)


func test_head_pieces_hide_the_hair_and_the_full_helm_the_beard() -> void:
	var looks := CharacterAppearance.preset("human")
	looks.hair = "hair_wavy_long"
	looks.beard = "beard_forked"
	looks.apply(_model)
	var hair := CharacterHair.style_node(_model, "hair")
	var beard := CharacterHair.style_node(_model, "beard")
	assert_true(hair.visible and beard.visible, "bare-headed: both show")
	var cases := {"full_helm": [false, false], "cap": [false, true], "open_helmet": [false, true],
			"headscarf": [false, true]}
	for piece: String in cases:
		CharacterGear.wear(_model, GearPiece.find(piece))
		assert_eq(hair.visible, cases[piece][0], "the %s %s the hairstyle" % [piece, "shows" if cases[piece][0] else "hides"])
		assert_eq(beard.visible, cases[piece][1], "the %s %s the beard" % [piece, "shows" if cases[piece][1] else "hides"])
		for level in CharacterHair.style_meshes(_model, "hair"):
			assert_false(level.is_visible_in_tree(), "the %s hides every level of the hairstyle" % piece)
	CharacterGear.take_off(_model, "head")
	assert_true(hair.visible and beard.visible, "taken off: both show again")

	CharacterGear.wear(_model, GearPiece.find("full_helm"))
	looks.hair = "hair_pixie_cut"
	looks.beard = "beard_spade"
	looks.apply(_model)
	assert_false(CharacterHair.style_node(_model, "hair").visible, "a hairstyle put on under a helm is hidden")
	assert_false(CharacterHair.style_node(_model, "beard").visible, "and a beard under a full helm")


func test_the_top_of_a_model_counts_its_hairstyle_on_its_head_at_once() -> void:
	# A dwarf with a top bun, measured right after it is baked, before the
	# skeleton has updated: the hairstyle counts where it will sit on the
	# dwarf's head, not at the unshaped body's head (#43).
	var looks := CharacterAppearance.preset("dwarf")
	looks.hair = "hair_top_bun"
	looks.bake(_model)
	var skeleton := _skeleton()
	var head := (skeleton.global_transform * skeleton.get_bone_global_pose(
			skeleton.find_bone(CharacterGear.HEAD_BONE))).origin.y - _model.global_position.y
	var body: MeshInstance3D = skeleton.find_child("Body", true, false)
	var body_top := (_model.global_transform.affine_inverse() * body.global_transform * body.get_aabb()).end.y
	var top := NpcBody.top(_model)
	assert_gt(top, body_top, "the bun stands over the dwarf's head")
	assert_lt(top - head, 0.35, "and sits on it, not at a human's height (%.2f m over the head joint)" % (top - head))
	await wait_physics_frames(2)
	assert_almost_eq(NpcBody.top(_model), top, 0.001, "the same once the skeleton has updated")
	CharacterGear.wear(_model, GearPiece.find("cap"))
	var cap := CharacterGear.piece_mesh(_model, "head")
	var cap_top := (_model.global_transform.affine_inverse() * cap.global_transform * cap.get_aabb()).end.y
	assert_almost_eq(NpcBody.top(_model), maxf(body_top, cap_top), 0.001, "under a cap, the hidden bun does not count")


func test_the_old_ids_name_the_new_styles() -> void:
	assert_eq(OLD_IDS.hair.size(), 25, "every hairstyle id the creator offered before #203")
	for kind: String in OLD_IDS:
		var other := "beard" if kind == "hair" else "hair"
		for old: String in OLD_IDS[kind]:
			var now: String = OLD_IDS[kind][old]
			assert_false(FileAccess.file_exists(HairStyle.HAIR_DIR + old + ".json"), "%s's bust cut is gone" % old)
			assert_eq(HairStyle.canonical_id(old), now)
			assert_true(HairStyle.exists(old, kind), "%s still names a %s" % [old, kind])
			assert_false(HairStyle.exists(old, other), "%s names no %s" % [old, other])
			assert_eq(HairStyle.find(old), HairStyle.find(now), "%s is the new style" % old)
			assert_false(old in HairStyle.ids(), "the creator does not list %s" % old)
			assert_true(old in HairStyle.find(now).replaces, "%s names %s" % [now, old])
	assert_eq(HairStyle.canonical_id(""), "")
	assert_eq(HairStyle.canonical_id(HAIR), HAIR, "a style's own id is itself")
	assert_eq(HairStyle.canonical_id("hair_bald_spot_9"), "", "an unknown id names nothing")


func test_a_save_naming_an_old_id_wears_the_new_style_and_keeps_its_id() -> void:
	for kind: String in OLD_IDS:
		for old: String in OLD_IDS[kind]:
			var saved := CharacterAppearance.preset("human").to_dict()
			saved[kind] = old
			assert_eq(CharacterAppearance.dict_problem(saved), "", "%s is a valid appearance" % old)
			var looks := CharacterAppearance.from_dict(saved)
			assert_eq(looks.get(kind), OLD_IDS[kind][old], "%s reads as the new style" % old)
			assert_eq(looks.to_dict()[kind], OLD_IDS[kind][old], "and is saved under its new id")
	var saved := CharacterAppearance.preset("dwarf").to_dict()
	saved.hair = "hair_wild_mane_3"
	saved.beard = "beard_twin_braided_2"
	assert_true(CharacterAppearance.from_dict(saved).apply(_model))
	var worn := CharacterHair.worn(_model)
	assert_eq(worn.hair.id, HAIR, "the new hairstyle is worn")
	assert_eq(worn.beard.id, BEARD, "and the new beard")


func test_the_npcs_wear_the_new_styles_whichever_id_their_sheet_names() -> void:
	for npc: String in NPC_STYLES:
		var sheet: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/npcs/%s.json" % npc))
		sheet.body.equipment = {}
		for kind: String in NPC_STYLES[npc]:
			var named: Array = NPC_STYLES[npc][kind]
			assert_eq(sheet.body[kind], named[0], "%s's sheet names the %s" % [npc, named[0]])
			sheet.body[kind] = named[1]
		var parent := Node3D.new()
		add_child_autofree(parent)
		var model := NpcBody.build(sheet, null, parent)
		assert_true(NpcBody.is_base_body(model), "%s is on the base body" % npc)
		var worn := CharacterHair.worn(model)
		for kind: String in NPC_STYLES[npc]:
			var named: Array = NPC_STYLES[npc][kind]
			assert_true(worn.has(kind) and worn[kind].id == named[0], "a sheet naming %s wears %s" % [named[1], named[0]])
			assert_eq(CharacterHair.style_meshes(model, kind).size(), 3, "in its levels of detail")
			assert_true(CharacterHair.style_mesh(model, kind).is_visible_in_tree(), "bare-headed, %s's %s shows" % [npc, kind])


func _live_vertices(mesh: MeshInstance3D) -> PackedVector3Array:
	return mesh.bake_mesh_from_current_blend_shape_mix().surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
