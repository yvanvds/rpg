extends GutTest
## Long procedural hair as the game wears it (#203; docs/DESIGN.md, "Hair and
## beards"): the styles tools/blender/build_hair.py wrote to assets/hair/
## (tests/test_build_hair.gd tests the tool).
##
## - Each is soft and drawn in strands, with its levels of detail within the
##   budget, each skinned to the body, drawn over its stretch of distance
##   and in the hair colour; bake bakes each.
## - Each rides the joints the body shapes move (#215): it keeps the
##   unshaped body's skin however often the appearance is applied, and a
##   slider whose shapes it leaves to the joints (leg length) still carries
##   it with the head.
## - The ids of the bust-cut styles they replaced still name them: an
##   appearance (a save, an NPC's sheet) that names one wears the new style
##   and keeps its new id. Brannoc wears the new receding hair.
## - Head pieces hide it, as they hid the bust cuts.
## - Above the chin it stays rigid on the head; below the collar it follows
##   the neck, the shoulders and the chest, not the head: turned, the head
##   takes the one along and leaves the other.
## - It follows the sliders that move the neck, the shoulders and the chest,
##   and stays out of the body and the chest pieces at either end of them.
## - How much of it lies inside the body, and inside each chest piece in
##   assets/gear/ (the iron breastplate is the thickest), on the human, elf
##   and dwarf presets: standing, with the head turned either way, and at
##   four points of the walk. A vertex is inside the body when it lies more
##   than [constant DEPTH] under the skin nearest it, and inside a piece when
##   the piece's surface lies over it, more than [constant DEPTH] and less
##   than [constant REACH] out along that skin's normal. The limits are
##   [constant INSIDE_BODY] and [constant UNDER_PIECE] of a level's
##   vertices.
## - Over the iron breastplate's collar (#213): as built (the bind pose) and
##   standing, on each preset, the hair lies on the breastplate, within
##   tighter limits than the chest pieces' above ([constant COLLAR_AT_REST],
##   [constant COLLAR_STANDING]).
## - The owner's renders (tools/render_hair.gd) read their command line and
##   show the procedural styles by default, or their close-ups, or all of
##   them on one sheet (#204).

const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
## The poses the owner's renders show (tools/render_hair.gd).
const RENDER := preload("res://tools/render_hair.gd")
const STYLES: Array[String] = ["hair_receding_long", "hair_side_braid", "hair_wild_mane"]
## The bust cuts each replaced (#203).
const OLD_IDS := {"hair_receding_long_3": "hair_receding_long", "hair_side_braid_1": "hair_side_braid",
		"hair_wild_mane_3": "hair_wild_mane"}
const RACES: Array[String] = ["human", "elf", "dwarf"]
## The most triangles a style may have at each level of detail
## (docs/DESIGN.md, "Hair and beards"; approved with #202's look).
const BUDGET: Array[int] = [25000, 8000, 2500]
## How far (metres) a vertex may lie under the skin or a piece's surface
## before it counts as inside.
const DEPTH := 0.003
## How far out along the skin's normal a chest piece's surface may lie and
## still be over a vertex (metres): further out, it is another part of the
## piece (a pauldron's flare past hair on the shoulder).
const REACH := 0.03
## The most of a level's vertices that may lie inside the body, and inside
## a chest piece, in any of the poses, at LOD0, LOD1 and LOD2. Measured
## when they were set (#203): inside the body at most 0.38%, 0.43% (the side
## braid on the elf, head turned to its right) and 1.4% (the receding hair
## on the dwarf, head turned to its right); inside a chest piece at most
## 4.5%, 9.4% and 13.2%, all the receding hair on the dwarf in the
## breastplate, head turned to its left: the hair that lies along the
## breastplate's collar, nearly all of it less than 1 cm under it. The lower
## levels are drawn from 3 and 12 m away (HairStyle.LOD_DISTANCES), where
## 1 cm is two pixels or less of a screen 1080 high.
const INSIDE_BODY: Array[float] = [0.005, 0.005, 0.025]
const UNDER_PIECE: Array[float] = [0.05, 0.12, 0.15]
## The most of LOD0's vertices that may lie under the iron breastplate on
## any preset, in the bind pose (as build_hair.py makes the hair) and
## standing (#213). #203's styles had up to 0.99% and 3.3% (the receding
## hair on the dwarf: the edges of its wide locks under the collar); settled
## onto it, they have at most 0.20% and 1.01%. What is left standing comes of the
## pose: below the collar the hair follows the spine and the collarbones,
## the breastplate the arms too.
const COLLAR_AT_REST := 0.005
const COLLAR_STANDING := 0.015
## The poses measured: the idle pose's first frame, with the head turned 45
## degrees to the character's left and to its right, and the walk at each
## quarter of its cycle.
const POSES: Array[Dictionary] = [
	{"name": "standing", "pose": &"idle", "share": 0.0, "head": 0.0},
	{"name": "head turned left", "pose": &"idle", "share": 0.0, "head": 45.0},
	{"name": "head turned right", "pose": &"idle", "share": 0.0, "head": -45.0},
	{"name": "walking, 0%", "pose": &"walk", "share": 0.0, "head": 0.0},
	{"name": "walking, 25%", "pose": &"walk", "share": 0.25, "head": 0.0},
	{"name": "walking, 50%", "pose": &"walk", "share": 0.5, "head": 0.0},
	{"name": "walking, 75%", "pose": &"walk", "share": 0.75, "head": 0.0},
]
## The neutral body's chin and collar (y, metres; build_hair.py's
## HEAD_DOWN_TO and BODY_FROM).
const CHIN := 1.64
const COLLAR := 1.49
## Turned, the head carries the hair above the chin with it, to within
## RIGID (metres) of where it sat on the head; the hair below the collar
## moves at most FOLLOWS_CHEST on average, the hair above the chin at least
## FOLLOWS_HEAD.
const RIGID := 0.0005
const FOLLOWS_CHEST := 0.01
const FOLLOWS_HEAD := 0.04
## The sliders that move the neck, the shoulders and the chest, and how far
## (metres) the hair below the chin must move with at least one of their
## ends.
const BODY_SLIDERS: Array[String] = ["neck_length", "neck_thickness", "shoulders", "chest"]
const SLIDER_MOVES := 0.005
## How much the pieces are scaled up before segments are cast at them:
## Godot's segment-triangle test (Geometry3D, TriangleMesh, the physics
## server's trimeshes) takes a segment for parallel to a triangle when a
## product of their lengths is below an absolute epsilon, so at their own
## size a 1 cm segment meets hardly any of the body's 5 mm triangles.
const SCALE := 100.0
## The cell of the grid the nearest skin is looked up in (metres): a vertex
## further than this from every skin vertex is outside the body.
const CELL := 0.03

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


## The chest pieces in assets/gear/.
func _chest_pieces() -> Array[String]:
	var found: Array[String] = []
	for id in GearPiece.ids():
		if GearPiece.find(id).slot == "chest":
			found.append(id)
	return found


## Puts [param model] in [param pose] (one of [constant POSES]).
func _pose(model: Node3D, pose: Dictionary) -> void:
	RENDER.pose_at(model, pose.pose, pose.share)
	if pose.head != 0.0:
		RENDER.turn_head(model, pose.head)


func test_the_renderer_reads_its_command_line_and_shows_the_long_styles() -> void:
	var options := RENDER.parse_args(PackedStringArray(["--out", "/x", "--only", "hair_wild_mane", "--tile", "200"]))
	assert_eq(options.error, "")
	assert_eq([options.out, options.only, options.tile, options.sheet],
			["/x", ["hair_wild_mane"] as Array[String], 200, "worn"])
	var closeups := RENDER.parse_args(PackedStringArray(["--out", "/x", "--sheet", "closeups"]))
	assert_eq([closeups.error, closeups.sheet], ["", "closeups"], "--sheet closeups renders the close-ups")
	assert_string_contains(RENDER.parse_args(PackedStringArray(["--out", "/x", "--sheet", "nape"])).error, "--sheet")
	for name: String in RENDER.SHEETS:
		if name != "overview":
			assert_true(RENDER.SHEETS[name].gear.has("iron_breastplate"), "every sheet but the overview shows the breastplate")
	var overview := RENDER.parse_args(PackedStringArray(["--out", "/x", "--sheet", "overview"]))
	assert_eq([overview.error, overview.sheet], ["", "overview"], "--sheet overview renders every style on one sheet")
	assert_eq(RENDER.SHEETS.overview.kind, "hair")
	assert_ne(RENDER.parse_args(PackedStringArray(["--only", "hair_wild_mane"])).error, "", "--out is required")
	assert_string_contains(RENDER.parse_args(PackedStringArray(["--out", "/x", "--only", "hair_bald_9"])).error, "hair_bald_9")
	assert_ne(RENDER.parse_args(PackedStringArray(["--out", "/x", "--tile", "8"])).error, "")
	assert_ne(RENDER.parse_args(PackedStringArray(["--out", "/x", "--bogus", "1"])).error, "")
	var shown := RENDER.styles([] as Array[String])
	shown.sort()
	var procedural: Array[String] = []
	for file in DirAccess.get_files_at("res://tools/blender/hair/"):
		if file.ends_with(".json") and file.begins_with("hair_"):
			procedural.append(file.get_basename())
	procedural.sort()
	assert_eq(shown, procedural, "by default, the styles drawn in strands: the procedural ones")
	for id in STYLES:
		assert_true(id in shown, "%s is among them" % id)
	assert_eq(RENDER.styles(["hair_side_braid_1"] as Array[String]), ["hair_side_braid"] as Array[String],
			"an old id renders its new style")


func test_each_long_style_is_soft_in_strands_and_within_its_budget() -> void:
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
			var mesh := style.get_lod_mesh(lod)
			assert_not_null(mesh, "%s's LOD%d loads" % [id, lod])
			if mesh == null:
				continue
			var triangles: int = mesh.surface_get_array_index_len(0) / 3
			assert_eq(triangles, style.lods[lod], "%s's sidecar counts LOD%d's triangles" % [id, lod])
			assert_lte(triangles, BUDGET[lod], "%s's LOD%d is within its budget" % [id, lod])
			var material := mesh.surface_get_material(0) as ShaderMaterial
			assert_eq(material.shader.resource_path, "res://scenes/characters/painterly_hair_strands.gdshader")
		assert_true(CharacterGear._same_binds(body.skin, style.get_skin()), "%s's skin follows the body's" % id)


func test_long_hair_is_worn_in_its_levels_of_detail_and_baked() -> void:
	var looks := _wear(_model, "dwarf", "hair_wild_mane")
	looks.hair_color = Color.html("#a8542c")
	looks.apply(_model)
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
	assert_eq(levels[0].visibility_range_end_margin, HairStyle.LOD_MARGIN, "the hand-over is blended")
	assert_true(looks.bake(_model))
	for level in CharacterHair.style_meshes(_model, "hair"):
		assert_eq(level.mesh.get_blend_shape_count(), 0, "%s is baked" % level.name)
		assert_eq(level.get_instance_shader_parameter(&"hair_color"), looks.hair_color)
	assert_true(CharacterHair.wear(_model, HairStyle.find("hair_side_braid")), "long hair put on a baked model")
	for level in CharacterHair.style_meshes(_model, "hair"):
		assert_eq(level.mesh.get_blend_shape_count(), 0, "is baked at once")


func test_the_old_ids_name_the_new_styles() -> void:
	for old: String in OLD_IDS:
		assert_false(FileAccess.file_exists(HairStyle.HAIR_DIR + old + ".json"), "%s's bust cut is gone" % old)
		assert_eq(HairStyle.canonical_id(old), OLD_IDS[old])
		assert_true(HairStyle.exists(old, "hair"), "%s still names a hairstyle" % old)
		assert_false(HairStyle.exists(old, "beard"))
		assert_eq(HairStyle.find(old), HairStyle.find(OLD_IDS[old]), "%s is the new style" % old)
		assert_false(old in HairStyle.ids(), "the creator does not list %s" % old)
		assert_true(old in HairStyle.find(OLD_IDS[old]).replaces)
	assert_eq(HairStyle.canonical_id(""), "")
	assert_eq(HairStyle.canonical_id("hair_chin_bob_1"), "hair_chin_bob_1", "a style still cut from a bust is itself")
	assert_eq(HairStyle.canonical_id("hair_bald_spot_9"), "", "an unknown id names nothing")


func test_a_save_naming_an_old_id_wears_the_new_style_and_keeps_its_id() -> void:
	var saved := CharacterAppearance.preset("dwarf").to_dict()
	saved.hair = "hair_wild_mane_3"
	assert_eq(CharacterAppearance.dict_problem(saved), "", "an old id is a valid appearance")
	var looks := CharacterAppearance.from_dict(saved)
	assert_eq(looks.hair, "hair_wild_mane", "it reads as the new style")
	assert_eq(looks.to_dict().hair, "hair_wild_mane", "and is saved under its new id")
	assert_true(looks.apply(_model))
	assert_eq(CharacterHair.worn(_model).hair.id, "hair_wild_mane")


func test_brannoc_wears_the_new_receding_hair() -> void:
	var sheet: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/npcs/brannoc.json"))
	assert_eq(sheet.body.hair, "hair_receding_long")
	for hair: String in ["hair_receding_long", "hair_receding_long_3"]:
		sheet.body.hair = hair
		var parent := Node3D.new()
		add_child_autofree(parent)
		var model := NpcBody.build(sheet, null, parent)
		assert_true(NpcBody.is_base_body(model), "Brannoc is on the base body")
		var worn := CharacterHair.worn(model)
		assert_true(worn.has("hair") and worn.hair.id == "hair_receding_long", "a sheet naming %s wears the new hair" % hair)
		assert_eq(CharacterHair.style_meshes(model, "hair").size(), 3, "in its levels of detail")
		assert_true(CharacterHair.style_mesh(model, "hair").is_visible_in_tree())


func test_head_pieces_hide_long_hair() -> void:
	for id in STYLES:
		_wear(_model, "human", id)
		var hair := CharacterHair.style_node(_model, "hair")
		assert_true(hair.visible, "%s shows bare-headed" % id)
		for piece: String in ["full_helm", "cap", "open_helmet", "headscarf"]:
			CharacterGear.wear(_model, GearPiece.find(piece))
			assert_false(hair.is_visible_in_tree(), "the %s hides %s" % [piece, id])
			for level in CharacterHair.style_meshes(_model, "hair"):
				assert_false(level.is_visible_in_tree(), "and every level of it")
		CharacterGear.take_off(_model, "head")
		assert_true(hair.is_visible_in_tree(), "%s shows again" % id)
		CharacterGear.wear(_model, GearPiece.find("cap"))
		_wear(_model, "human", STYLES[(STYLES.find(id) + 1) % STYLES.size()])
		assert_false(CharacterHair.style_node(_model, "hair").visible, "long hair put on under a cap is hidden")
		CharacterGear.take_off(_model, "head")


func test_above_the_chin_hair_follows_the_head_and_below_the_collar_the_chest() -> void:
	for id in STYLES:
		_wear(_model, "human", id)
		var mesh := CharacterHair.style_mesh(_model, "hair")
		var rest: PackedVector3Array = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		_pose(_model, POSES[0])
		var standing := _on_the_head(mesh)
		var straight := GearClipping.posed(mesh, _skeleton()).positions as PackedVector3Array
		for pose: Dictionary in [POSES[1], POSES[2], POSES[5]]:
			_pose(_model, pose)
			var on_head := _on_the_head(mesh)
			var posed := GearClipping.posed(mesh, _skeleton()).positions as PackedVector3Array
			var off_head := 0.0
			var head_moved := 0.0
			var chest_moved := 0.0
			var above := 0
			var below := 0
			for i in rest.size():
				if rest[i].y > CHIN:
					off_head = maxf(off_head, on_head[i].distance_to(standing[i]))
					head_moved += posed[i].distance_to(straight[i])
					above += 1
				elif rest[i].y < COLLAR:
					chest_moved += posed[i].distance_to(straight[i])
					below += 1
			assert_lt(off_head, RIGID, "%s, %s: above the chin it stays on the head (%.2f mm off)"
					% [id, pose.name, off_head * 1000.0])
			if pose.head != 0.0:
				assert_gt(head_moved / above, FOLLOWS_HEAD, "%s, %s: the head takes the hair above the chin along" % [id, pose.name])
				assert_lt(chest_moved / below, FOLLOWS_CHEST, "%s, %s: below the collar it stays with the chest (%.1f mm)"
						% [id, pose.name, chest_moved / below * 1000.0])


func test_long_hair_rides_the_joints_the_shapes_move() -> void:
	for id in STYLES:
		var looks := _wear(_model, "human", id)
		var mesh := CharacterHair.style_mesh(_model, "hair")
		for shape in ["leg_length_neg", "leg_length_pos"]:
			assert_eq(mesh.find_blend_shape_by_name(shape), -1, "%s leaves %s to the joints" % [id, shape])
		var rest: PackedVector3Array = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		_pose(_model, POSES[0])
		var neutral := _on_the_head(mesh)
		var head := _skeleton().get_bone_global_pose(_skeleton().find_bone(CharacterGear.HEAD_BONE)).origin
		for end in looks.races.slider_range("human", "leg_length"):
			var shaped := CharacterAppearance.preset("human")
			shaped.hair = id
			assert_eq(shaped.set_value("leg_length", end), "")
			shaped.apply(_model)
			_pose(_model, POSES[0])
			var moved := _skeleton().get_bone_global_pose(_skeleton().find_bone(CharacterGear.HEAD_BONE)).origin
			var on_head := _on_the_head(mesh)
			var off_head := 0.0
			for i in rest.size():
				if rest[i].y > CHIN:
					off_head = maxf(off_head, on_head[i].distance_to(neutral[i]))
			assert_gt(absf(moved.y - head.y), SLIDER_MOVES, "leg length at %.1f moves the head" % end)
			assert_lt(off_head, RIGID, "%s, leg length at %.1f: above the chin it stays on the head (%.2f mm off)"
					% [id, end, off_head * 1000.0])
			assert_eq(mesh.skin, CharacterAppearance.original_skin(_model), "%s keeps the unshaped body's skin" % id)
		looks.apply(_model)


## [param mesh]'s vertices in the head bone's space, as posed.
func _on_the_head(mesh: MeshInstance3D) -> PackedVector3Array:
	var skeleton := _skeleton()
	var head := skeleton.get_bone_global_pose(skeleton.find_bone(CharacterGear.HEAD_BONE)).affine_inverse()
	var points := GearClipping.posed(mesh, skeleton).positions as PackedVector3Array
	for i in points.size():
		points[i] = head * points[i]
	return points


func test_long_hair_follows_the_neck_shoulder_and_chest_sliders() -> void:
	var pieces := _chest_pieces()
	for id in STYLES:
		var looks := _wear(_model, "human", id)
		_pose(_model, POSES[0])
		var mesh := CharacterHair.style_mesh(_model, "hair")
		var rest: PackedVector3Array = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var neutral := GearClipping.posed(mesh, _skeleton()).positions as PackedVector3Array
		for slider in BODY_SLIDERS:
			var moved := 0.0
			for end in looks.races.slider_range("human", slider):
				var shaped := CharacterAppearance.preset("human")
				shaped.hair = id
				assert_eq(shaped.set_value(slider, end), "", slider)
				shaped.apply(_model)
				_pose(_model, POSES[0])
				var posed := GearClipping.posed(mesh, _skeleton()).positions as PackedVector3Array
				for i in rest.size():
					if rest[i].y < CHIN:
						moved = maxf(moved, posed[i].distance_to(neutral[i]))
				var what := "%s, %s at %.2f" % [id, slider, end]
				var found: Dictionary = _clipping(_model, [0], pieces)[0]
				_assert_within(found, 0, what)
			assert_gt(moved, SLIDER_MOVES, "%s follows %s below the chin (%.1f mm)" % [id, slider, moved * 1000.0])
		looks.apply(_model)


func test_long_hair_stays_out_of_the_body_and_the_chest_pieces() -> void:
	var pieces := _chest_pieces()
	assert_true("iron_breastplate" in pieces, "the thickest chest piece is measured")
	var worst := {}
	for race in RACES:
		var model: Node3D = BASE_BODY.instantiate()
		add_child_autofree(model)
		for id in STYLES:
			_wear(model, race, id)
			for pose in POSES:
				_pose(model, pose)
				var levels := _clipping(model, range(BUDGET.size()), pieces)
				for lod: int in levels:
					var found: Dictionary = levels[lod]
					var what := "%s on the %s, %s, LOD%d" % [id, race, pose.name, lod]
					_assert_within(found, lod, what)
					for kind: String in found.shares:
						var key := "%s LOD%d %s" % [id, lod, kind]
						if found.shares[kind] >= worst.get(key, [-1.0])[0]:
							worst[key] = [found.shares[kind], "%s, %s" % [race, pose.name]]
	var keys := worst.keys()
	keys.sort()
	for key: String in keys:
		gut.p("%s: at most %.2f%% (%s)" % [key, worst[key][0] * 100.0, worst[key][1]])


func test_long_hair_lies_on_the_breastplate_not_under_its_collar() -> void:
	var worst := {}
	for race in RACES:
		var model: Node3D = BASE_BODY.instantiate()
		add_child_autofree(model)
		for id in STYLES:
			_wear(model, race, id)
			for pose: Dictionary in [{"name": "bind pose"}, POSES[0]]:
				if pose.has("pose"):
					_pose(model, pose)
				else:
					CharacterAnimations.find_player(model).stop()
					_skeleton(model).reset_bone_poses()
				var under: float = _clipping(model, [0], ["iron_breastplate"])[0].shares.iron_breastplate
				var limit := COLLAR_STANDING if pose.has("pose") else COLLAR_AT_REST
				assert_lte(under, limit, "%s on the %s, %s: %.2f%% of LOD0 under the breastplate (at most %.1f%%)"
						% [id, race, pose.name, under * 100.0, limit * 100.0])
				if under >= worst.get(pose.name, [-1.0])[0]:
					worst[pose.name] = [under, "%s on the %s" % [id, race]]
	for name: String in worst:
		gut.p("under the breastplate, %s: at most %.2f%% (%s)" % [name, worst[name][0] * 100.0, worst[name][1]])


## [param found] ([method _clipping]) is within the limits of level
## [param lod].
func _assert_within(found: Dictionary, lod: int, what: String) -> void:
	for kind: String in found.shares:
		var limit := INSIDE_BODY[lod] if kind == "body" else UNDER_PIECE[lod]
		assert_lte(found.shares[kind], limit, "%s: %.2f%% of its %d vertices inside the %s (at most %.1f%%)"
				% [what, found.shares[kind] * 100.0, found.vertices, kind.replace("_", " "), limit * 100.0])


## How much of [param model]'s style of [param kind] (its hairstyle unless
## said) lies inside its body, and inside each of [param pieces] when it
## wears it, in the pose the skeleton is in, at each of the levels of detail
## [param lods]: lod -> {"vertices": its count, "shares": {"body": share,
## <piece id>: share...}}. It puts the chest pieces on in turn, then takes
## the chest piece off. tests/test_beards.gd measures the beards with it.
static func _clipping(model: Node3D, lods: Array, pieces: Array[String], kind := "hair") -> Dictionary:
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var body := GearClipping.posed(skeleton.find_child("Body", true, false), skeleton)
	var levels := CharacterHair.style_meshes(model, kind)
	var found := {}
	var hair := {}
	for lod: int in lods:
		var points := GearClipping.posed(levels[lod], skeleton).positions as PackedVector3Array
		var nearest := _nearest(points, body.positions)
		var inside := 0
		for n in points.size():
			var i := nearest[n]
			if i >= 0 and (points[n] - body.positions[i]).dot(body.normals[i]) < -DEPTH:
				inside += 1
		hair[lod] = [points, nearest]
		found[lod] = {"vertices": points.size(), "shares": {"body": float(inside) / points.size()}}
	for piece_id in pieces:
		CharacterGear.wear(model, GearPiece.find(piece_id))
		var piece := GearClipping.posed(CharacterGear.piece_mesh(model, "chest"), skeleton)
		var under := _under(hair, body, piece)
		for lod: int in lods:
			found[lod].shares[piece_id] = float(under[lod]) / found[lod].vertices
	CharacterGear.take_off(model, "chest")
	return found


## For each level in [param hair] (lod -> [its posed points, the index of
## each one's nearest skin in [param body]]), how many of its points lie
## under [param piece]'s surface (posed): a segment from each, out along the
## normal of that skin, from [constant DEPTH] to [constant REACH], meets the
## piece.
static func _under(hair: Dictionary, body: Dictionary, piece: Dictionary) -> Dictionary:
	var faces := PackedVector3Array()
	var indices: PackedInt32Array = piece.indices
	faces.resize(indices.size())
	for i in indices.size():
		faces[i] = piece.positions[indices[i]] * SCALE
	var surface := TriangleMesh.new()
	surface.create_from_faces(faces)
	var under := {}
	for lod: int in hair:
		var points: PackedVector3Array = hair[lod][0]
		var nearest: PackedInt32Array = hair[lod][1]
		under[lod] = 0
		for n in points.size():
			if nearest[n] < 0:
				continue
			var normal: Vector3 = body.normals[nearest[n]]
			var from := (points[n] + normal * DEPTH) * SCALE
			if not surface.intersect_segment(from, (points[n] + normal * REACH) * SCALE).is_empty():
				under[lod] += 1
	return under


## For each of [param points], the index of the nearest of [param skin]
## within [constant CELL], or -1.
static func _nearest(points: PackedVector3Array, skin: PackedVector3Array) -> PackedInt32Array:
	var bounds := AABB(points[0], Vector3.ZERO)
	for point in points:
		bounds = bounds.expand(point)
	bounds = bounds.grow(CELL)
	var grid := {}
	for i in skin.size():
		if bounds.has_point(skin[i]):
			var key := Vector3i((skin[i] / CELL).floor())
			if not grid.has(key):
				grid[key] = PackedInt32Array()
			grid[key].append(i)
	var found := PackedInt32Array()
	found.resize(points.size())
	for n in points.size():
		var point := points[n]
		var cell := Vector3i((point / CELL).floor())
		var best := CELL * CELL
		var at := -1
		for x in range(-1, 2):
			for y in range(-1, 2):
				for z in range(-1, 2):
					var bucket: Variant = grid.get(cell + Vector3i(x, y, z))
					if bucket == null:
						continue
					for i: int in bucket:
						var distance := point.distance_squared_to(skin[i])
						if distance < best:
							best = distance
							at = i
		found[n] = at
	return found
