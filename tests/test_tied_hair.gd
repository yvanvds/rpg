extends GutTest
## The tied-up procedural hairstyles (#220; docs/DESIGN.md, "Tied-up
## procedural hairstyles"): the styles tools/blender/build_hair.py wrote to
## assets/hair/ from their data files in tools/blender/hair/, with the
## tool's buns, tails and ties, as the game wears them
## (tests/test_build_hair.gd tests the tool; tests/test_short_hair.gd the
## old ids they replaced, with the short styles').
##
## - Each is soft and drawn in strands, rides the joints the body shapes
##   move, and has its levels of detail within the budget, skinned to the
##   body.
## - Head pieces hide them.
## - Above the chin they stay rigid on the head as it turns, as the body
##   walks and as a slider moves the head (leg length); the tails that hang
##   below the collar stay there with the chest as the head turns, and the
##   head takes the hair on it along.
## - They follow the head size slider, and over the cranium stay out of the
##   head at either end of it.
## - How much of each lies inside the body, and inside the iron
##   breastplate (the styles that hang past the collar: every chest piece),
##   on the human, elf and dwarf presets, standing, with the head turned
##   either way and walking (tests/test_long_hair.gd's limits); the hanging
##   hair lies on the breastplate's collar, not under it.
## - Their shapes: the knots and the bun stand on top of the head, the
##   ponytails hang down the back of the head and past the collar, the
##   braided crown goes all round the head, the half-up knot's hair falls
##   past the collar under its knot, and the shaved topknot's sides are
##   stubble; the knots' hair runs across the coil they are wound in, not
##   round it (#226).
## - Marta, whose sheet named the bust's top bun, wears the new one.

const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
const LONG_HAIR := preload("res://tests/test_long_hair.gd")
const SHORT_HAIR := preload("res://tests/test_short_hair.gd")
const RENDER := preload("res://tools/render_hair.gd")
const STYLES: Array[String] = ["hair_braided_crown", "hair_half_up_knot", "hair_high_ponytail", "hair_low_ponytail",
		"hair_top_bun", "hair_topknot", "hair_topknot_shaved"]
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
## The styles that hang below the collar.
const HANGING: Array[String] = ["hair_half_up_knot", "hair_low_ponytail"]
## The neutral body's crown (y, metres), and how far above it a knot or a
## bun reaches at least (metres).
const CROWN := 1.798
const KNOTS := {"hair_topknot": 0.06, "hair_topknot_shaved": 0.06, "hair_top_bun": 0.08, "hair_half_up_knot": 0.02}
## The knots that stand up (#226): over the top [constant WOUND_TOP] of their
## height above the crown, how closely their hair may run round them, at most,
## on the whole (the mean of |the strands' way . round the knot|, a triangle
## at a time). Wound in coils stacked up the knot (#220) it was 0.91 to 0.93;
## as the strands of a rope, 0.82 to 0.84.
const WOUND := {"hair_topknot": 0.875, "hair_topknot_shaved": 0.875, "hair_top_bun": 0.875}
const WOUND_TOP := 0.6
## How far back the ponytails reach at least (z, metres; the front is +z,
## and the back of the cranium at z -0.053), and how low behind the head
## (y, metres; behind BEHIND).
const PONYTAILS := {"hair_high_ponytail": [-0.075, 1.53], "hair_low_ponytail": [-0.075, 1.44]}
const BEHIND := -0.04
## The braided crown: in the band from the ears' top to the crown (y,
## metres), in each quarter round the head, some of it stands at least
## BRAID_LIFT off the skin (metres).
const BAND := [1.70, 1.80]
const BRAID_LIFT := 0.02
## The shaved topknot's sides: further than SIDE from the middle (x,
## metres), in SIDES (y, metres), its hair lies within STUBBLE_LIFT of the
## skin.
const SIDE := 0.065
const SIDES := [1.70, 1.76]
const STUBBLE_LIFT := 0.003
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


func test_each_tied_style_is_soft_in_strands_and_within_its_budget() -> void:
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


func test_head_pieces_hide_tied_hair() -> void:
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
## under the skin of the model's body (as tests/test_short_hair.gd's).
func _inside_cranium(mesh: MeshInstance3D, points: PackedVector3Array) -> float:
	var skeleton := _skeleton()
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


func test_tied_hair_stays_out_of_the_body_and_the_chest_pieces() -> void:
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
				# the rest in the thickest.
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


func test_the_knots_stand_on_top_and_the_tails_hang() -> void:
	for id: String in KNOTS:
		var top := -INF
		for point in _rest(id):
			top = maxf(top, point.y)
		assert_gt(top, CROWN + KNOTS[id], "%s's knot stands %.1f cm over the crown" % [id, (top - CROWN) * 100.0])
	for id: String in PONYTAILS:
		var back := INF
		var low := INF
		for point in _rest(id):
			back = minf(back, point.z)
			if point.z < BEHIND:
				low = minf(low, point.y)
		assert_lt(back, PONYTAILS[id][0], "%s's tail stands out behind the head (to z %.3f)" % [id, back])
		assert_lt(low, PONYTAILS[id][1], "%s's tail hangs down behind (to y %.3f)" % [id, low])
	for id in HANGING:
		var low := INF
		for point in _rest(id):
			low = minf(low, point.y)
		assert_lt(low, COLLAR - LONG_HAIR.REACH, "%s hangs past the collar" % id)


func test_the_knots_are_wound_as_a_rope_not_in_stacked_coils() -> void:
	for id: String in WOUND:
		var arrays := HairStyle.find(id).get_lod_mesh(0).surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var top := -INF
		for point in points:
			top = maxf(top, point.y)
		var low := top - WOUND_TOP * (top - CROWN)
		var middle := Vector3.ZERO
		var above := 0
		for point in points:
			if point.y >= low:
				middle += point
				above += 1
		middle /= maxi(above, 1)
		var round_it := 0.0
		var counted := 0
		for t in range(0, indices.size(), 3):
			var corners := [indices[t], indices[t + 1], indices[t + 2]]
			if corners.any(func(i: int) -> bool: return points[i].y < low):
				continue
			# The strands run along the texture's v: the way v grows on the
			# triangle.
			var edge_1 := points[corners[1]] - points[corners[0]]
			var edge_2 := points[corners[2]] - points[corners[0]]
			var uv_1 := uvs[corners[1]] - uvs[corners[0]]
			var uv_2 := uvs[corners[2]] - uvs[corners[0]]
			var determinant := uv_1.x * uv_2.y - uv_2.x * uv_1.y
			var out := (points[corners[0]] + points[corners[1]] + points[corners[2]]) / 3.0 - middle
			out.y = 0.0
			if absf(determinant) < 1e-12 or out.length() < 0.01:
				continue
			var along := (edge_2 * uv_1.x - edge_1 * uv_2.x) / determinant
			if along.length() < 1e-9:
				continue
			round_it += absf(along.normalized().dot(Vector3.UP.cross(out.normalized())))
			counted += 1
		assert_gt(counted, 300, "%s's knot has hair over the crown" % id)
		var mean := round_it / maxi(counted, 1)
		assert_lt(mean, WOUND[id], "%s's knot is wound as a rope, its hair across it (%.3f)" % [id, mean])


func test_the_braid_goes_round_the_head_and_the_topknot_has_shaved_sides() -> void:
	var body: MeshInstance3D = _skeleton().find_child("Body", true, false)
	var skin := {"positions": PackedVector3Array(), "normals": PackedVector3Array()}
	for surface in body.mesh.get_surface_count():
		var arrays := body.mesh.surface_get_arrays(surface)
		skin.positions.append_array(arrays[Mesh.ARRAY_VERTEX])
		skin.normals.append_array(arrays[Mesh.ARRAY_NORMAL])
	var crown := SHORT_HAIR._lift(HairStyle.find("hair_braided_crown").get_lod_mesh(0), skin)
	var quarters := {}
	for i in crown.points.size():
		var point: Vector3 = crown.points[i]
		if point.y > BAND[0] and point.y < BAND[1] and crown.lifts[i] > BRAID_LIFT:
			# The quarter round the head it lies in: front, left, back, right.
			var angle := atan2(point.x, point.z - 0.05)
			quarters[int(floor(fposmod(angle + PI / 4.0, TAU) / (PI / 2.0)))] = true
	assert_eq(quarters.size(), 4, "the braid stands off the head in every quarter round it: %s" % [quarters.keys()])
	var shaved := SHORT_HAIR._lift(HairStyle.find("hair_topknot_shaved").get_lod_mesh(0), skin)
	var sides := 0
	var close := 0
	for i in shaved.points.size():
		var point: Vector3 = shaved.points[i]
		if absf(point.x) > SIDE and point.y > SIDES[0] and point.y < SIDES[1]:
			sides += 1
			close += 1 if shaved.lifts[i] < STUBBLE_LIFT else 0
	assert_gt(sides, 0, "the shaved topknot has hair on the sides")
	assert_eq(close, sides, "its sides are stubble: %d of %d vertices lie close to the skin" % [close, sides])


func test_marta_wears_the_new_top_bun() -> void:
	var sheet: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/npcs/marta.json"))
	assert_eq(sheet.body.hair, "hair_top_bun")
	for hair: String in ["hair_top_bun", "hair_top_bun_1"]:
		sheet.body.hair = hair
		sheet.body.equipment = {}
		var parent := Node3D.new()
		add_child_autofree(parent)
		var model := NpcBody.build(sheet, null, parent)
		var worn := CharacterHair.worn(model)
		assert_true(worn.has("hair") and worn.hair.id == "hair_top_bun", "a sheet naming %s wears the new top bun" % hair)
		assert_true(CharacterHair.style_mesh(model, "hair").is_visible_in_tree(), "bare-headed, it shows")
