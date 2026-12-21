extends GutTest
## The long and braided procedural hairstyles (#221; docs/DESIGN.md, "Long
## and braided procedural hairstyles"): the styles tools/blender/
## build_hair.py wrote to assets/hair/ from their data files in
## tools/blender/hair/, as the game wears them (tests/test_build_hair.gd
## tests the tool, the twin braids' mirrored braid too;
## tests/test_short_hair.gd the old ids they replaced, with the short and
## tied-up styles').
##
## - Each is soft and drawn in strands, rides the joints the body shapes
##   move, and has its levels of detail within the budget, skinned to the
##   body.
## - Head pieces hide them.
## - Above the chin they stay rigid on the head as it turns, as the body
##   walks and as a slider moves the head (leg length); the hair that hangs
##   below the collar stays there with the chest as the head turns, and the
##   head takes the hair on it along.
## - They follow the head size slider, and over the cranium stay out of the
##   head at either end of it.
## - How much of each lies inside the body, and inside the chest pieces
##   (the styles that hang past the collar: every chest piece; the bob: the
##   iron breastplate), on the human, elf and dwarf presets, standing, with
##   the head turned either way and walking (tests/test_long_hair.gd's
##   limits); the hanging hair lies on the breastplate's collar, not under
##   it.
## - Their shapes: the bob is cut level at the chin, above the collar, with
##   a fringe over the forehead; no other stops at the shoulders: the long
##   braid hangs down the middle of the back, the twin braids in front of
##   either shoulder, and the straight and the wavy hair down the back and
##   over both shoulders.
## - Elowen, whose sheet named the bust's straight hair, wears the new one,
##   with her long elf ears, and it stays out of her head.

const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
const LONG_HAIR := preload("res://tests/test_long_hair.gd")
const SHORT_HAIR := preload("res://tests/test_short_hair.gd")
const BUILD_HAIR := preload("res://tests/test_build_hair.gd")
const RENDER := preload("res://tools/render_hair.gd")
const STYLES: Array[String] = ["hair_chin_bob", "hair_long_braid", "hair_straight_long", "hair_twin_braids",
		"hair_wavy_long"]
const RACES: Array[String] = ["human", "elf", "dwarf"]
const BUDGET: Array[int] = [25000, 8000, 2500]
const POSES: Array[Dictionary] = [
	{"name": "standing", "pose": &"idle", "share": 0.0, "head": 0.0},
	{"name": "head turned left", "pose": &"idle", "share": 0.0, "head": 45.0},
	{"name": "head turned right", "pose": &"idle", "share": 0.0, "head": -45.0},
	{"name": "walking, 25%", "pose": &"walk", "share": 0.25, "head": 0.0},
]
## The neutral body's chin and collar (y, metres; build_hair.py's
## HEAD_DOWN_TO and BODY_FROM), and how far hair above the chin may move
## on the head (metres).
const CHIN := 1.64
const COLLAR := 1.49
const RIGID := 0.0005
## The styles that hang below the collar: all but the bob.
const HANGING: Array[String] = ["hair_long_braid", "hair_straight_long", "hair_twin_braids", "hair_wavy_long"]
const BOB := "hair_chin_bob"
## How far below the collar (metres) the hanging styles reach at least: well
## past the shoulders, which a cut stopped at.
const PAST_SHOULDERS := 0.15
## How far below the collar (metres) a vertex counts as hanging on the back
## or the chest, and how far either side of the middle (x, metres) it lies
## over a shoulder rather than down the middle. Behind BEHIND (z, metres) it
## is on the back, in front of FRONT on the chest.
const LOW := 0.08
const SIDE := 0.05
const BEHIND := -0.04
const FRONT := 0.0
## The long braid hangs within MIDDLE of the middle (x, metres).
const MIDDLE := 0.05
## The twin braids hang alike: each side has at least this share of the
## other's vertices below the collar.
const ALIKE := 0.8
## The head size slider must move the hair this far at one of its ends
## (metres), at least.
const SLIDER_MOVES := 0.005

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


## [param mesh]'s vertices in the head bone's space, as posed.
func _on_the_head(mesh: MeshInstance3D) -> PackedVector3Array:
	var skeleton := _skeleton()
	var head := skeleton.get_bone_global_pose(skeleton.find_bone(CharacterGear.HEAD_BONE)).affine_inverse()
	var points := GearClipping.posed(mesh, skeleton).positions as PackedVector3Array
	for i in points.size():
		points[i] = head * points[i]
	return points


## The vertices of style [param id]'s LOD0, as built (the neutral body's
## space).
static func _rest(id: String) -> PackedVector3Array:
	return HairStyle.find(id).get_lod_mesh(0).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]


func test_each_style_is_soft_in_strands_and_within_its_budget() -> void:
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


func test_head_pieces_hide_them() -> void:
	for id in STYLES:
		_wear(_model, "human", id)
		var hair := CharacterHair.style_node(_model, "hair")
		assert_true(hair.is_visible_in_tree(), "%s shows bare-headed" % id)
		for piece: String in ["full_helm", "cap", "open_helmet", "headscarf"]:
			CharacterGear.wear(_model, GearPiece.find(piece))
			assert_false(hair.is_visible_in_tree(), "the %s hides %s" % [piece, id])
		CharacterGear.take_off(_model, "head")
		assert_true(hair.is_visible_in_tree(), "%s shows again" % id)


func test_on_the_head_it_stays_rigid_and_below_the_collar_with_the_chest() -> void:
	for id in STYLES:
		var looks := _wear(_model, "human", id)
		var mesh := CharacterHair.style_mesh(_model, "hair")
		var rest: PackedVector3Array = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		_pose(_model, POSES[0])
		var standing := _on_the_head(mesh)
		var straight := GearClipping.posed(mesh, _skeleton()).positions as PackedVector3Array
		for pose: Dictionary in [POSES[1], POSES[2], POSES[3]]:
			_pose(_model, pose)
			assert_lt(SHORT_HAIR._off_head(rest, standing, _on_the_head(mesh)), RIGID,
					"%s, %s: it stays on the head" % [id, pose.name])
			if pose.head == 0.0 or not id in HANGING:
				continue
			var posed := GearClipping.posed(mesh, _skeleton()).positions as PackedVector3Array
			var head_moved := 0.0
			var chest_moved := 0.0
			var above := 0
			var below := 0
			for i in rest.size():
				if rest[i].y > CHIN:
					head_moved += posed[i].distance_to(straight[i])
					above += 1
				elif rest[i].y < COLLAR:
					chest_moved += posed[i].distance_to(straight[i])
					below += 1
			assert_gt(head_moved / above, LONG_HAIR.FOLLOWS_HEAD, "%s, %s: the head takes the hair on it along" % [id, pose.name])
			assert_lt(chest_moved / below, LONG_HAIR.FOLLOWS_CHEST, "%s, %s: below the collar it stays with the chest (%.1f mm)"
					% [id, pose.name, chest_moved / below * 1000.0])
		for end in looks.races.slider_range("human", "leg_length"):
			var shaped := CharacterAppearance.preset("human")
			shaped.hair = id
			assert_eq(shaped.set_value("leg_length", end), "")
			shaped.apply(_model)
			_pose(_model, POSES[0])
			assert_lt(SHORT_HAIR._off_head(rest, standing, _on_the_head(mesh)), RIGID,
					"%s, leg length at %.1f: it rides the joints, on the head" % [id, end])
		looks.apply(_model)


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
			var inside := _inside_cranium(mesh, posed)
			assert_lte(inside, LONG_HAIR.INSIDE_BODY[0], "%s, head size at %.2f: %.2f%% of it on the cranium inside it"
					% [id, end, inside * 100.0])
		assert_gt(moved, SLIDER_MOVES, "%s follows the head size (%.1f mm)" % [id, moved * 1000.0])
		looks.apply(_model)


## The share of [param mesh]'s vertices (posed: [param points]) over the
## cranium, above the ears (as built), that lie more than LONG_HAIR.DEPTH
## under the skin of [param model]'s body (as tests/test_tied_hair.gd's).
func _inside_cranium(mesh: MeshInstance3D, points: PackedVector3Array, model: Node3D = _model) -> float:
	var skeleton := _skeleton(model)
	var body := GearClipping.posed(skeleton.find_child("Body", true, false), skeleton)
	var rest: PackedVector3Array = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var nearest: PackedInt32Array = LONG_HAIR._nearest(points, body.positions)
	var over := 0
	var inside := 0
	for n in points.size():
		if rest[n].y < SHORT_HAIR.EAR_TOP or nearest[n] < 0:
			continue
		over += 1
		if (points[n] - body.positions[nearest[n]]).dot(body.normals[nearest[n]]) < -LONG_HAIR.DEPTH:
			inside += 1
	return float(inside) / maxi(over, 1)


func test_they_stay_out_of_the_body_and_the_chest_pieces() -> void:
	var pieces: Array[String] = []
	for piece in GearPiece.ids():
		if GearPiece.find(piece).slot == "chest":
			pieces.append(piece)
	var worst := {}
	for race in RACES:
		var model: Node3D = BASE_BODY.instantiate()
		add_child_autofree(model)
		for id in STYLES:
			_wear(model, race, id)
			for pose in POSES:
				_pose(model, pose)
				# The hair that hangs past the collar in every chest piece;
				# the bob in the thickest.
				var worn: Array[String] = pieces if id in HANGING else (["iron_breastplate"] as Array[String])
				var levels: Dictionary = LONG_HAIR._clipping(model, range(BUDGET.size()), worn)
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


## As the long styles (tests/test_long_hair.gd, #213): the hair that hangs
## past the collar lies on the iron breastplate's collar, not under it, as
## built and standing.
func test_hanging_hair_lies_on_the_breastplate_not_under_its_collar() -> void:
	for race in RACES:
		var model: Node3D = BASE_BODY.instantiate()
		add_child_autofree(model)
		for id in HANGING:
			_wear(model, race, id)
			for pose: Dictionary in [{"name": "bind pose"}, POSES[0]]:
				if pose.has("pose"):
					_pose(model, pose)
				else:
					CharacterAnimations.find_player(model).stop()
					_skeleton(model).reset_bone_poses()
				var under: float = LONG_HAIR._clipping(model, [0], ["iron_breastplate"] as Array[String])[0].shares.iron_breastplate
				var limit: float = LONG_HAIR.COLLAR_STANDING if pose.has("pose") else LONG_HAIR.COLLAR_AT_REST
				assert_lte(under, limit, "%s on the %s, %s: %.2f%% of LOD0 under the breastplate (at most %.1f%%)"
						% [id, race, pose.name, under * 100.0, limit * 100.0])
				gut.p("%s on the %s, %s: %.2f%% under the breastplate" % [id, race, pose.name, under * 100.0])


func test_the_bob_is_cut_at_the_chin_with_a_fringe() -> void:
	var low := INF
	for point in _rest(BOB):
		low = minf(low, point.y)
	assert_lt(low, CHIN, "the bob reaches the chin (to y %.3f)" % low)
	assert_gt(low, COLLAR, "and ends above the collar (to y %.3f)" % low)
	assert_gt(BUILD_HAIR.on_forehead(_rest(BOB)), 20, "its fringe falls over the forehead")


func test_no_other_stops_at_the_shoulders() -> void:
	for id in HANGING:
		var low := INF
		for point in _rest(id):
			low = minf(low, point.y)
		assert_lt(low, COLLAR - PAST_SHOULDERS, "%s hangs well past the shoulders (to y %.3f)" % [id, low])


func test_the_braids_hang_where_they_are_braided() -> void:
	# The long braid: down the middle of the back, none of it on the chest.
	var back := 0
	for point in _rest("hair_long_braid"):
		if point.y < COLLAR - LOW:
			back += 1
			assert_lt(point.z, BEHIND, "the long braid hangs on the back (z %.3f)" % point.z)
			assert_lt(absf(point.x), MIDDLE, "down its middle (x %.3f)" % point.x)
			if point.z >= BEHIND or absf(point.x) >= MIDDLE:
				break
	assert_gt(back, 0, "the long braid hangs past the collar")
	# The twin braids: one in front of each shoulder, alike.
	var sides := {"left": 0, "right": 0}
	for point in _rest("hair_twin_braids"):
		if point.y < COLLAR - LOW:
			assert_gt(point.z, FRONT, "the twin braids hang in front (z %.3f)" % point.z)
			assert_gt(absf(point.x), SIDE, "over the shoulders, not the middle (x %.3f)" % point.x)
			if point.z <= FRONT or absf(point.x) <= SIDE:
				break
			sides["left" if point.x > 0.0 else "right"] += 1
	assert_gt(sides.left, 0, "a braid hangs on the left")
	assert_gt(sides.right, 0, "and one on the right")
	assert_gt(float(mini(sides.left, sides.right)) / maxi(sides.left, sides.right), ALIKE,
			"the two are alike: %s" % [sides])


func test_the_straight_and_the_wavy_hair_fall_down_the_back_and_over_both_shoulders() -> void:
	for id: String in ["hair_straight_long", "hair_wavy_long"]:
		var found := {"back": 0, "left": 0, "right": 0}
		for point in _rest(id):
			if point.y > COLLAR - LOW:
				continue
			if point.z < BEHIND:
				found.back += 1
			elif point.z > FRONT and absf(point.x) > SIDE:
				found["left" if point.x > 0.0 else "right"] += 1
		for where: String in found:
			assert_gt(found[where], 0, "%s hangs %s: %s" % [id, "down the back" if where == "back" else "over the %s shoulder" % where, found])


func test_elowen_wears_the_new_straight_hair() -> void:
	var sheet: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/npcs/elowen.json"))
	assert_eq(sheet.body.hair, "hair_straight_long")
	for hair: String in ["hair_straight_long", "hair_straight_shoulder_3"]:
		sheet.body.hair = hair
		var parent := Node3D.new()
		add_child_autofree(parent)
		var model := NpcBody.build(sheet, null, parent)
		assert_true(NpcBody.is_base_body(model), "Elowen is on the base body")
		var worn := CharacterHair.worn(model)
		assert_true(worn.has("hair") and worn.hair.id == "hair_straight_long", "a sheet naming %s wears the new hair" % hair)
		assert_true(CharacterHair.style_mesh(model, "hair").is_visible_in_tree(), "bare-headed, it shows")
		# Her long elf ears and her slender neck: the hair tucked behind the
		# ears stays out of her head and her body.
		var mesh := CharacterHair.style_mesh(model, "hair")
		var posed := GearClipping.posed(mesh, _skeleton(model)).positions as PackedVector3Array
		var inside := _inside_cranium(mesh, posed, model)
		assert_lte(inside, LONG_HAIR.INSIDE_BODY[0], "%.2f%% of it on her cranium inside it" % (inside * 100.0))
		var body: float = LONG_HAIR._clipping(model, [0], [] as Array[String])[0].shares.body
		assert_lte(body, LONG_HAIR.INSIDE_BODY[0], "%.2f%% of it inside her body" % (body * 100.0))
