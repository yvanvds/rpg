extends GutTest
## Gear fitting (#39; scripts/characters/character_gear.gd, gear_piece.gd;
## docs/DESIGN.md, "Gear"). Covered here:
##
## - A soft piece takes the body's blend-shape weights, is baked with the
##   body and still animates.
## - Wearing a piece hides exactly its zones, and taking it off shows them
##   again. The full helm hides hair, ears and face; the cap and the
##   headscarf only hair.
## - A weapon sits under the right-hand bone, with its grip at the grip
##   point, in the palm, the handle slanted across it (#56).
## - A held weapon closes the hand round its handle (a WeaponHold), and
##   taking it off opens it again (#56).
## - Carried, a weapon points forwards and down, and through idle, walk and
##   run at the race presets it never passes through the body nor reaches
##   the ground (#56; GearClipping.weapon_through). Walking and running it
##   stays below the horizontal as the arm swings: running, the arm's swing
##   is eased in so the wrist can point it down (#58). Nor, walking or
##   running, does it point more than WeaponHold.MAX_ACROSS across the front
##   of the hips (#63). The wrist keeps the whole weapon off the ground,
##   not only the end of its axis: a short dwarf's hammer head too (#74).
## - The arm's swing is kept up to its knee and eased in past it, never more
##   than its span further (#58).
## - A staff is carried upright like a walking staff (#70): at the race
##   presets, through idle, walk and run, it stands in the fist at about
##   chest height, leaning a little forwards, its foot just off the ground
##   and never below it, clear of the body. It slides in the fist to that
##   height, never past its handle.
## - A weapon's carry comes from its sidecar.
## - A head piece follows the head fit.
## - The tints reach the material.
## - The sidecars are valid, and every soft piece's skin matches the body's.
## - At the three race presets, standing and mid-walk, no body shows through
##   a chest piece (GearClipping).
## - The chest pieces' belt and hem bands end along a level line, not a
##   staircase of whole faces (#57).
## - The open helmet and full helm have their rim all along their lower
##   edge, however far the wrap onto the head lifted it (#60).

const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
const PIECES := ["leather_jerkin", "iron_breastplate", "cap", "headscarf", "open_helmet", "full_helm", "sword", "hammer",
	"staff"]
const CHEST_PIECES := ["leather_jerkin", "iron_breastplate"]
const RACES := ["human", "elf", "dwarf"]
## The weapons carried down along the leg; the staff is carried upright.
const WEAPONS := ["sword", "hammer"]
## The fist holds the handle: the hand's own faces are not checked.
const HOLDING_ZONES: PackedStringArray = ["hands"]
## How many frames of each clip the weapon checks sample.
const SHARES := 8
## The heights the edge between a chest piece's body and its bottom band
## (the breastplate's belt, the jerkin's hem band) may span, in metres. The
## band is cut along a level plane, so only the thickness, pushed out along
## the sloping normals, spreads it (2 to 3 mm). A band painted by whole
## faces spans about a face (15 to 18 mm).
const BAND_EDGE_SPREAD := 0.006
## The head pieces with a rim (secondary) along their lower edge.
const RIMMED_HEAD_PIECES := ["open_helmet", "full_helm"]
## How many slices round its vertical axis a head piece's lower edge is
## checked in, and how far up from a slice's lowest face centre (metres) its
## faces count as the edge's: well within the 15 mm rim.
const RIM_SLICES := 24
const RIM_DEPTH := 0.006
## Body zones whose contact with a piece is the arm meeting a sleeve's cuff
## or an armhole's rim as it moves. Those hits are reported, not failed.
const OPENING_ZONES := ["shoulders", "upper_arms"]

var _model: Node3D


func before_each() -> void:
	_model = BASE_BODY.instantiate()
	add_child_autofree(_model)


func _skeleton(model: Node3D = _model) -> Skeleton3D:
	return model.find_children("*", "Skeleton3D", true, false)[0]


func _mesh(part: String, model: Node3D = _model) -> MeshInstance3D:
	return _skeleton(model).find_child(part, true, false)


func _random(seed_value: int, race := "human") -> CharacterAppearance:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return CharacterAppearance.random(rng, race)


func test_every_piece_loads_with_a_valid_sidecar() -> void:
	var ids := GearPiece.ids()
	for id in PIECES:
		assert_true(id in ids, "%s is in assets/gear/" % id)
		var piece := GearPiece.find(id)
		assert_not_null(piece, id)
		if piece == null:
			continue
		var text := FileAccess.get_file_as_string("res://assets/gear/%s.json" % id)
		assert_eq(GearPiece.dict_problem(JSON.parse_string(text)), "", "%s.json is valid" % id)
		assert_not_null(piece.get_mesh(), "%s has a mesh" % id)
		for zone in piece.zones:
			assert_true(zone in GearPiece.zone_names(), "%s: %s is a body zone" % [id, zone])
	assert_eq(GearPiece.find("leather_jerkin").slot, "chest")
	assert_eq(GearPiece.find("full_helm").kind, "rigid")
	assert_eq(GearPiece.find("sword").kind, "weapon")


func test_a_bad_sidecar_is_refused_with_a_reason() -> void:
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/gear/cap.json"))
	assert_eq(GearPiece.dict_problem(good), "")
	var bad := good.duplicate(true)
	bad.slot = "feet"
	assert_string_contains(GearPiece.dict_problem(bad), "slot")
	bad = good.duplicate(true)
	bad.zones = ["tail"]
	assert_ne(GearPiece.dict_problem(bad), "")
	bad = good.duplicate(true)
	bad.hides = ["shoes"]
	assert_ne(GearPiece.dict_problem(bad), "")
	assert_ne(GearPiece.dict_problem("not a dictionary"), "")


func test_every_soft_piece_skin_matches_the_body() -> void:
	var body_skin := _mesh("Body").skin
	for id in CHEST_PIECES:
		var piece := GearPiece.find(id)
		assert_true(CharacterGear._same_binds(body_skin, piece.get_skin()), "%s binds the body's bones in its order" % id)


func test_a_soft_piece_takes_the_bodys_weights() -> void:
	var looks := _random(39)
	assert_true(CharacterGear.wear(_model, GearPiece.find("leather_jerkin")))
	looks.apply(_model)
	_assert_weights_match("after apply")
	# Worn after the look: it takes the weights at once.
	CharacterGear.take_off(_model, "chest")
	assert_true(CharacterGear.wear(_model, GearPiece.find("iron_breastplate")))
	_assert_weights_match("worn after apply")
	_random(40, "dwarf").apply(_model)
	_assert_weights_match("after a new look")


func _assert_weights_match(when: String) -> void:
	var body := _mesh("Body")
	var piece := CharacterGear.piece_mesh(_model, "chest")
	assert_not_null(piece)
	assert_true(piece.get_parent() is Skeleton3D, "a soft piece hangs on the skeleton")
	assert_eq(piece.skin, body.skin, "with the body's skin")
	assert_eq(piece.skeleton, NodePath(".."), "and the skeleton to skin it with")
	var shapes := 0
	for index in piece.get_blend_shape_count():
		var shape := String(piece.mesh.get_blend_shape_name(index))
		var body_index := body.find_blend_shape_by_name(shape)
		assert_gt(body_index, -1, "%s is a body shape" % shape)
		assert_almost_eq(piece.get_blend_shape_value(index), body.get_blend_shape_value(body_index), 0.00001,
				"%s: %s" % [when, shape])
		shapes += 1
	assert_gt(shapes, 10, "the piece has the shapes that move it")


func test_a_soft_piece_is_baked_with_the_body_and_still_animates() -> void:
	assert_true(CharacterGear.wear(_model, GearPiece.find("leather_jerkin")))
	var looks := _random(41)
	looks.apply(_model)
	var skeleton := _skeleton()
	var piece := CharacterGear.piece_mesh(_model, "chest")
	var live := piece.bake_mesh_from_current_blend_shape_mix().surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
	assert_true(looks.bake(_model))
	piece = CharacterGear.piece_mesh(_model, "chest")
	assert_eq(piece.mesh.get_blend_shape_count(), 0, "baked: no blend shapes left")
	assert_eq(piece.skin, _mesh("Body").skin, "baked with the body's fitted skin")
	var baked: PackedVector3Array = piece.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	assert_eq(baked.size(), live.size())
	var worst := 0.0
	for i in baked.size():
		worst = maxf(worst, baked[i].distance_to(live[i]))
	assert_lt(worst, 0.0005, "the baked piece matches the live one")

	# Worn on a baked model: shaped and baked at once.
	CharacterGear.take_off(_model, "chest")
	assert_true(CharacterGear.wear(_model, GearPiece.find("iron_breastplate")))
	assert_eq(CharacterGear.piece_mesh(_model, "chest").mesh.get_blend_shape_count(), 0)

	var player := CharacterAnimations.find_player(_model)
	CharacterAnimations.play(player, &"walk")
	player.seek(0.0, true)
	var first := GearClipping.posed(CharacterGear.piece_mesh(_model, "chest"), skeleton).positions as PackedVector3Array
	player.seek(player.current_animation_length * 0.5, true)
	var second := GearClipping.posed(CharacterGear.piece_mesh(_model, "chest"), skeleton).positions as PackedVector3Array
	var moved := 0.0
	for i in first.size():
		moved = maxf(moved, first[i].distance_to(second[i]))
	assert_gt(moved, 0.02, "the baked piece moves with the walk")


func test_a_piece_hides_exactly_its_zones() -> void:
	var body := _mesh("Body")
	var underwear := _mesh("Underwear")
	for id in PIECES:
		var piece := GearPiece.find(id)
		assert_true(CharacterGear.wear(_model, piece))
		var expected := piece.zones.duplicate()
		for part in ["ears", "face"]:
			if part in piece.hides:
				expected.append(part)
		var mask := CharacterGear.zone_mask(expected)
		assert_eq(body.get_instance_shader_parameter(&"hidden_zones"), mask, "%s hides %s" % [id, expected])
		assert_eq(underwear.get_instance_shader_parameter(&"hidden_zones"), mask, "on the underwear too")
		CharacterGear.take_off(_model, piece.slot)
		assert_eq(body.get_instance_shader_parameter(&"hidden_zones"), 0, "%s off: all shown" % id)
	# Two pieces: both pieces' zones.
	CharacterGear.wear(_model, GearPiece.find("leather_jerkin"))
	CharacterGear.wear(_model, GearPiece.find("full_helm"))
	assert_eq(body.get_instance_shader_parameter(&"hidden_zones"),
			CharacterGear.zone_mask(["torso", "shoulders", "head", "ears", "face"]))
	CharacterGear.take_off(_model, "head")
	assert_eq(body.get_instance_shader_parameter(&"hidden_zones"), CharacterGear.zone_mask(["torso", "shoulders"]))


func test_the_full_helm_hides_hair_ears_and_face_and_the_cap_only_hair() -> void:
	var hair := MeshInstance3D.new()
	hair.name = "HairShort"
	_skeleton().add_child(hair)
	var face: Array[Node3D] = []
	for part in CharacterGear.FACE_MESHES:
		face.append(_mesh(part))
		assert_not_null(face[-1], "the body has %s" % part)

	CharacterGear.wear(_model, GearPiece.find("full_helm"))
	assert_true(CharacterGear.hides(_model, "hair"))
	assert_true(CharacterGear.hides(_model, "ears"))
	assert_true(CharacterGear.hides(_model, "face"))
	assert_false(hair.visible, "the full helm hides the hair")
	for mesh in face:
		assert_false(mesh.visible, "the full helm hides %s" % mesh.name)
	assert_true(CharacterGear.zone_mask(["ears", "face"]) & _mesh("Body").get_instance_shader_parameter(&"hidden_zones") != 0)

	CharacterGear.wear(_model, GearPiece.find("cap"))
	assert_true(CharacterGear.hides(_model, "hair"))
	assert_false(CharacterGear.hides(_model, "ears"))
	assert_false(CharacterGear.hides(_model, "face"))
	assert_false(hair.visible, "the cap hides the hair")
	for mesh in face:
		assert_true(mesh.visible, "the cap shows %s" % mesh.name)
	assert_eq(_mesh("Body").get_instance_shader_parameter(&"hidden_zones"), 0, "the cap hides no body zone")

	CharacterGear.wear(_model, GearPiece.find("headscarf"))
	assert_true(CharacterGear.hides(_model, "hair"), "the headscarf hides the hair")
	assert_false(CharacterGear.hides(_model, "ears"), "but not the ears: it covers only their tops")
	assert_false(CharacterGear.hides(_model, "face"))

	CharacterGear.wear(_model, GearPiece.find("open_helmet"))
	assert_true(CharacterGear.hides(_model, "ears"))
	assert_false(CharacterGear.hides(_model, "face"))
	CharacterGear.take_off(_model, "head")
	assert_true(hair.visible, "bare-headed: the hair shows again")


func test_a_weapon_sits_in_the_right_hand_with_its_grip_at_the_grip_point() -> void:
	CharacterAppearance.preset("human").bake(_model)
	var skeleton := _skeleton()
	for id in ["sword", "hammer"]:
		var piece := GearPiece.find(id)
		assert_true(CharacterGear.wear(_model, piece))
		var attachment := CharacterGear.piece_node(_model, "weapon") as BoneAttachment3D
		assert_not_null(attachment, "%s hangs on a BoneAttachment3D" % id)
		assert_eq(attachment.get_parent(), skeleton)
		assert_eq(attachment.bone_name, "RightHand")
		var grip: Node3D = attachment.get_node("Grip")
		var mesh_instance := CharacterGear.piece_mesh(_model, "weapon")
		assert_eq(mesh_instance.get_parent(), grip)
		assert_eq(mesh_instance.transform, Transform3D.IDENTITY, "the mesh's origin is its grip")
		assert_eq(grip.transform, CharacterGear.held_transform(skeleton))
		assert_eq(grip.transform.origin, CharacterGear.grip_transform(skeleton).origin, "at the grip point")
		# The handle slants from across the palm towards the fingers.
		var square := CharacterGear.grip_transform(skeleton).basis
		var axis := grip.transform.basis.y.normalized()
		assert_almost_eq(rad_to_deg(axis.angle_to(square.y)), CharacterGear.HANDLE_SLANT, 0.01, "%s slants in the fist" % id)
		assert_gt(axis.dot(square.z), 0.0, "%s: towards the fingers" % id)

		# The grip point lies in the palm: between the wrist and the
		# knuckles, near the hand's middle line.
		var hand := skeleton.get_bone_global_rest(skeleton.find_bone("RightHand"))
		var middle := skeleton.get_bone_global_rest(skeleton.find_bone("RightMiddleProximal")).origin
		var point := hand * grip.transform.origin
		var along := (middle - hand.origin)
		var share := (point - hand.origin).dot(along) / along.length_squared()
		assert_between(share, 0.5, 1.0, "%s: the grip is between the wrist and the knuckles" % id)
		assert_lt((point - hand.origin - along * share).length(), 0.04, "and within the hand")

		# The grip end is at the origin: the handle starts there and runs
		# along +Y to the tip.
		var vertices: PackedVector3Array = mesh_instance.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var low := INF
		var high := -INF
		for vertex in vertices:
			low = minf(low, vertex.y)
			high = maxf(high, vertex.y)
		assert_almost_eq(-low, piece.grip_from_end, 0.005, "%s: the grip lies grip_from_end above the pommel" % id)
		assert_almost_eq(high - low, piece.length, 0.005, "%s: its length runs along +Y" % id)
		assert_lt(-low, high, "%s: most of it lies past the grip" % id)


func test_a_held_weapon_closes_the_hand_round_its_handle() -> void:
	CharacterAppearance.preset("human").bake(_model)
	var skeleton := _skeleton()
	var player := CharacterAnimations.find_player(_model)
	CharacterAnimations.play(player, &"idle")
	player.pause()
	var open := await _finger_ends(skeleton)
	for id in WEAPONS:
		var piece := GearPiece.find(id)
		assert_true(CharacterGear.wear(_model, piece))
		var hold := skeleton.get_node_or_null(CharacterGear.HOLD_NODE) as WeaponHold
		assert_not_null(hold, "%s: a WeaponHold on the skeleton" % id)
		assert_eq(skeleton.find_children("*", "WeaponHold", false, false).size(), 1, "only one")
		assert_almost_eq(hold.handle_radius, piece.handle_radius(), 0.0001)
		assert_between(piece.handle_radius(), 0.01, 0.025, "%s: a handle a hand can hold" % id)
		var closed := await _finger_ends(skeleton)
		var grip := CharacterGear.held_transform(skeleton)
		for finger: String in closed:
			# Each fingertip comes round to the handle: near its axis, and
			# nearer than the open hand's.
			var near := _distance_to_line(closed[finger], grip.origin, grip.basis.y.normalized())
			var was := _distance_to_line(open[finger], grip.origin, grip.basis.y.normalized())
			assert_lt(near, piece.handle_radius() + 0.04, "%s: the %s fingertip wraps round the handle" % [id, finger])
			assert_lt(near, was, "%s: the %s finger is closed" % [id, finger])
		CharacterGear.take_off(_model, "weapon")
		assert_null(skeleton.get_node_or_null(CharacterGear.HOLD_NODE), "%s off: the hand lets go" % id)
	var again := await _finger_ends(skeleton)
	for finger: String in open:
		assert_almost_eq(again[finger].distance_to(open[finger]), 0.0, 0.0005, "the %s finger opens again" % finger)


## The fingertips (a tip past each finger's distal joint, as WeaponHold
## reckons it) in the right hand bone's space, as the skeleton is next
## drawn: with a WeaponHold on it, inside the skeleton's update (which a
## skeleton without one may skip).
func _finger_ends(skeleton: Skeleton3D) -> Dictionary:
	await wait_process_frames(1)
	if skeleton.get_node_or_null(CharacterGear.HOLD_NODE) != null:
		await skeleton.skeleton_updated
	var hand := skeleton.get_bone_global_pose(skeleton.find_bone("RightHand"))
	var ends := {}
	for finger in WeaponHold.FINGERS:
		var middle := skeleton.get_bone_global_pose(skeleton.find_bone("Right%sIntermediate" % finger))
		var distal := skeleton.get_bone_global_pose(skeleton.find_bone("Right%sDistal" % finger))
		var tip := distal.origin + (distal.origin - middle.origin) * WeaponHold.TIP_SHARE
		ends[finger] = hand.affine_inverse() * tip
	await wait_process_frames(1)
	return ends


static func _distance_to_line(point: Vector3, origin: Vector3, direction: Vector3) -> float:
	var offset := point - origin
	return (offset - direction * offset.dot(direction)).length()


func test_a_carried_weapon_points_forwards_and_down_and_clears_the_body() -> void:
	for race in RACES:
		var model: Node3D = BASE_BODY.instantiate()
		add_child_autofree(model)
		_model.visible = false
		CharacterAppearance.preset(race).bake(model)
		var player := CharacterAnimations.find_player(model)
		for id in WEAPONS:
			var piece := GearPiece.find(id)
			CharacterGear.wear(model, piece)
			var target := CharacterGear.carry_direction(piece)
			for clip: StringName in [&"idle", &"walk", &"run"]:
				CharacterAnimations.play(player, clip)
				player.pause()
				var lowest := INF
				for i in SHARES:
					player.seek(player.current_animation_length * i / float(SHARES), true)
					var hits: Dictionary = await GearClipping.weapon_through(model, get_tree(), HOLDING_ZONES)
					var label := "%s with the %s, %s at %d%%" % [race, id, clip, 100 * i / SHARES]
					assert_eq(hits, {}, "%s: clear of the body" % label)
					lowest = minf(lowest, GearClipping.last_weapon_low)
					var axis := GearClipping.last_weapon_axis
					if clip == &"idle":
						# Standing, the wrist reaches the carry, or near it,
						# unless that would put the tip on the ground (a
						# dwarf's sword).
						var grounded := GearClipping.last_weapon_low < WeaponHold.GROUND_CLEARANCE + 0.03
						assert_true(rad_to_deg(axis.angle_to(target)) < 15.0 or grounded,
								"%s: carried as its sidecar says (%.0f° off)" % [label, rad_to_deg(axis.angle_to(target))])
						assert_lt(axis.y, -0.5, "%s: pointing down" % label)
						assert_gt(axis.z, 0.3, "%s: and forwards" % label)
					else:
						assert_lt(axis.y, -0.1, "%s: below the horizontal as the arm swings" % label)
						# The right hand is on the skeleton's -x side: +x
						# points across the front of the body.
						assert_lt(rad_to_deg(asin(axis.x)), rad_to_deg(WeaponHold.MAX_ACROSS) + 1.0,
								"%s: not across the front of the hips (%.0f° in)" % [label, rad_to_deg(asin(axis.x))])
				assert_gt(lowest, 0.02, "%s with the %s, %s: above the ground" % [race, id, clip])
		model.visible = false


## A short-legged, short-armed dwarf (Brannoc's build, #69): his hammer's
## head stuck out below the end of its axis, at the back of the walk's
## swing, past the ground (#74).
const SHORT_DWARF := {"height": -0.7, "weight": 0.5, "muscle": 0.75, "masculinity": 0.8, "shoulders": 0.85,
	"leg_length": -0.55, "arm_length": -0.35, "hand_size": 0.7, "foot_size": 0.35, "head_size": 1.1,
	"dwarf_build": 1.0}


func test_the_wrist_keeps_a_weapons_whole_extent_off_the_ground() -> void:
	var model: Node3D = BASE_BODY.instantiate()
	add_child_autofree(model)
	_model.visible = false
	var looks := CharacterAppearance.preset("dwarf")
	for slider: String in SHORT_DWARF:
		assert_eq(looks.set_value(slider, SHORT_DWARF[slider]), "", slider)
	looks.bake(model)
	var skeleton := _skeleton(model)
	var player := CharacterAnimations.find_player(model)
	for id in WEAPONS:
		var piece := GearPiece.find(id)
		CharacterGear.wear(model, piece)
		var hold := skeleton.get_node(CharacterGear.HOLD_NODE) as WeaponHold
		# The extent is the corners of the weapon's hull, in the hand's
		# space: some lie well off the handle's axis (a hammer's head).
		assert_gt(hold.extent.size(), 4, "%s: the hold knows the weapon's extent" % id)
		var widest := 0.0
		for point in hold.extent:
			widest = maxf(widest, _distance_to_line(point, hold.handle_point, hold.handle_axis))
		assert_gt(widest, 0.02, "%s: its extent reaches off the axis" % id)
		CharacterAnimations.play(player, &"walk")
		player.pause()
		var lowest := INF
		for i in SHARES * 3:
			player.seek(player.current_animation_length * i / float(SHARES * 3), true)
			await GearClipping.weapon_through(model, get_tree(), HOLDING_ZONES)
			lowest = minf(lowest, GearClipping.last_weapon_low)
		assert_gt(lowest, WeaponHold.GROUND_CLEARANCE - 0.005,
				"%s, walking: no part of it nearer the ground than the wrist allows (%.3f m)" % [id, lowest])
	model.visible = false


func test_a_staff_is_carried_upright_and_clears_the_body() -> void:
	var piece := GearPiece.find("staff")
	assert_true(piece.carry_upright, "the staff's sidecar carries it upright")
	var target := CharacterGear.carry_direction(piece)
	assert_gt(target.y, 0.95, "its head up")
	assert_almost_eq(rad_to_deg(atan2(target.z, target.y)), piece.carry_lean, 0.01, "leaning forwards")
	for race in RACES:
		var model: Node3D = BASE_BODY.instantiate()
		add_child_autofree(model)
		_model.visible = false
		CharacterAppearance.preset(race).bake(model)
		var skeleton := _skeleton(model)
		var player := CharacterAnimations.find_player(model)
		assert_true(CharacterGear.wear(model, piece))
		var hold := skeleton.get_node(CharacterGear.HOLD_NODE) as WeaponHold
		assert_true(hold.upright, "%s: held upright" % race)
		# It slides in the fist, along its axis, to the height of the hold,
		# but no further than its handle.
		var mesh_instance := CharacterGear.piece_mesh(model, "weapon")
		var slide := -mesh_instance.position.y
		assert_eq(mesh_instance.transform.basis, Basis.IDENTITY, "%s: slid, not turned" % race)
		assert_eq(Vector2(mesh_instance.position.x, mesh_instance.position.z), Vector2.ZERO)
		assert_gt(slide, 0.5, "%s: held well up the haft" % race)
		assert_lt(piece.grip_from_end + slide, piece.handle_length - CharacterGear.UPRIGHT_FIST_ROOM + 0.001,
				"%s: the fist stays on the handle, below the head" % race)
		assert_almost_eq(hold.handle_radius, piece.handle_radius_at(slide), 0.0001, "%s: the fist fits the haft there" % race)
		var shoulder := skeleton.get_bone_global_rest(skeleton.find_bone(WeaponHold.UPPER_ARM)).origin
		for clip: StringName in [&"idle", &"walk", &"run"]:
			CharacterAnimations.play(player, clip)
			player.pause()
			var lowest := INF
			for i in SHARES:
				player.seek(player.current_animation_length * i / float(SHARES), true)
				var hits: Dictionary = await GearClipping.weapon_through(model, get_tree(), HOLDING_ZONES)
				var label := "%s with the staff, %s at %d%%" % [race, clip, 100 * i / SHARES]
				assert_eq(hits, {}, "%s: clear of the body" % label)
				lowest = minf(lowest, GearClipping.last_weapon_low)
				var axis := GearClipping.last_weapon_axis
				assert_lt(rad_to_deg(axis.angle_to(target)), 1.0, "%s: upright, as its sidecar says" % label)
				var grip := GearClipping.last_weapon_grip
				assert_between(grip.y, shoulder.y - 0.4, shoulder.y + 0.05, "%s: the fist at about chest height" % label)
				# The right hand is on the skeleton's -x side.
				assert_lt(grip.x, shoulder.x, "%s: beside the body" % label)
				assert_gt(grip.z, shoulder.z, "%s: in front of the shoulder" % label)
			assert_between(lowest, 0.0, CharacterGear.UPRIGHT_CLEARANCE + 0.01,
					"%s with the staff, %s: its foot just off the ground" % [race, clip])
		model.visible = false


func test_the_arm_swing_is_eased_in_past_its_knee() -> void:
	var knee := WeaponHold.UPPER_ARM_KNEE
	var span := WeaponHold.UPPER_ARM_SPAN
	assert_eq(WeaponHold.ease_swing(0.3, knee, span), 0.3, "below the knee: kept")
	assert_eq(WeaponHold.ease_swing(knee, knee, span), knee, "at the knee: kept")
	var last := knee
	for degrees in range(int(rad_to_deg(knee)) + 1, 181, 5):
		var eased := WeaponHold.ease_swing(deg_to_rad(degrees), knee, span)
		assert_lt(eased, deg_to_rad(degrees), "%d°: brought nearer" % degrees)
		assert_gt(eased, last, "%d°: still further than a smaller swing" % degrees)
		assert_lt(eased, knee + span + 0.0001, "%d°: never past the span" % degrees)
		last = eased


func test_a_weapon_carry_comes_from_its_sidecar() -> void:
	var sword: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/gear/sword.json"))
	assert_eq(GearPiece.find("sword").carry_down, float(sword.carry.down))
	assert_gt(GearPiece.find("hammer").carry_down, GearPiece.find("sword").carry_down, "the short hammer hangs lower")
	var bare := sword.duplicate(true)
	bare.erase("carry")
	assert_eq(GearPiece.from_dict(bare).carry_down, GearPiece.DEFAULT_CARRY_DOWN, "no carry: the default")
	var target := CharacterGear.carry_direction(GearPiece.find("sword"))
	assert_almost_eq(rad_to_deg(asin(-target.y)), float(sword.carry.down), 0.01, "that far below the horizontal")
	assert_gt(target.z, 0.0, "forwards")
	var staff: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/gear/staff.json"))
	assert_true(GearPiece.find("staff").carry_upright, "the staff: upright")
	assert_eq(GearPiece.find("staff").carry_lean, float(staff.carry.upright))
	assert_eq(GearPiece.find("staff").handle_length, float(staff.handle_length))
	assert_false(GearPiece.find("sword").carry_upright, "the sword: down")
	assert_eq(GearPiece.find("sword").handle_length, 0.0, "only an upright weapon gives its handle's length")
	for carry: Variant in [{"down": 120}, {"down": "low"}, {"out": 10}, "down", {"down": 50, "upright": 10},
			{"upright": 100}]:
		var bad := sword.duplicate(true)
		bad.carry = carry
		assert_string_contains(GearPiece.dict_problem(bad), "carry", "%s is refused" % JSON.stringify(carry))
	var cap: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/gear/cap.json"))
	cap.carry = {"down": 30}
	assert_string_contains(GearPiece.dict_problem(cap), "only a weapon")


func test_a_head_piece_follows_the_head_fit() -> void:
	var piece := GearPiece.find("open_helmet")
	assert_true(CharacterGear.wear(_model, piece))
	var attachment := CharacterGear.piece_node(_model, "head") as BoneAttachment3D
	assert_eq(attachment.bone_name, "Head")
	var mesh_instance := CharacterGear.piece_mesh(_model, "head")
	var neutral := mesh_instance.transform
	assert_eq(neutral, CharacterGear.head_transform(_model, {}))

	var tall := CharacterAppearance.new()
	tall.set_value("height", 1.0)
	tall.apply(_model)
	var fit := CharacterAppearance.head_fit(CharacterAppearance.applied_weights(_model))
	assert_gt(fit.scale, 1.05, "a tall body has a bigger head")
	assert_almost_eq(mesh_instance.transform.basis.get_scale().x, neutral.basis.get_scale().x * fit.scale, 0.001,
			"the helmet grows with it")
	var short := CharacterAppearance.new()
	short.set_value("height", -1.0)
	short.apply(_model)
	assert_lt(mesh_instance.transform.basis.get_scale().x, neutral.basis.get_scale().x, "and shrinks with a short one")


func test_tints_reach_the_material() -> void:
	var colors := [Color(0.8, 0.1, 0.1), Color(0.1, 0.7, 0.2), Color(0.2, 0.3, 0.9)]
	assert_true(CharacterGear.wear(_model, GearPiece.find("leather_jerkin"), colors))
	var mesh_instance := CharacterGear.piece_mesh(_model, "chest")
	var seen := []
	for i in GearPiece.CHANNELS.size():
		var parameter: StringName = CharacterGear.TINT_PARAMETERS[GearPiece.CHANNELS[i]]
		assert_eq(mesh_instance.get_instance_shader_parameter(parameter), colors[i], "%s tint" % GearPiece.CHANNELS[i])
		seen.append(mesh_instance.get_instance_shader_parameter(parameter))
	assert_ne(seen[0], seen[1])
	assert_ne(seen[1], seen[2])
	assert_ne(seen[0], seen[2])
	CharacterGear.set_tints(_model, "chest", {"trim": Color.WHITE})
	assert_eq(mesh_instance.get_instance_shader_parameter(&"tint_trim"), Color.WHITE)
	assert_eq(mesh_instance.get_instance_shader_parameter(&"tint_primary"),
			GearPiece.find("leather_jerkin").tints.primary, "the channels left out take the piece's defaults")

	var material := mesh_instance.mesh.surface_get_material(0) as ShaderMaterial
	assert_not_null(material)
	assert_eq(material.shader.resource_path, "res://scenes/characters/painterly_gear.gdshader")
	var mask := material.get_shader_parameter(&"tint_mask") as Texture2D
	assert_not_null(mask, "the tint mask is set")
	assert_not_null(material.get_shader_parameter(&"albedo_texture"), "the albedo is set")
	# The jerkin's mask uses all three channels.
	var image := mask.get_image()
	if image.is_compressed():
		image.decompress()
	var used := [0, 0, 0]
	for y in range(0, image.get_height(), 4):
		for x in range(0, image.get_width(), 4):
			var pixel := image.get_pixel(x, y)
			if pixel.r > 0.5:
				used[0] += 1
			if pixel.g > 0.5:
				used[1] += 1
			if pixel.b > 0.5:
				used[2] += 1
	for i in 3:
		assert_gt(used[i], 20, "the mask's %s channel is painted" % GearPiece.CHANNELS[i])


func test_the_chest_pieces_bottom_bands_end_along_a_level_line() -> void:
	for id: String in CHEST_PIECES:
		var heights := _band_edge_heights(GearPiece.find(id))
		assert_gt(heights.size(), 50, "%s: the primary meets its bottom band" % id)
		if heights.is_empty():
			continue
		heights.sort()
		# The few slivers the cut leaves too thin to be told apart in the
		# mask's texels are let off: 2% at each end.
		var trim := heights.size() / 50
		var spread := heights[heights.size() - 1 - trim] - heights[trim]
		assert_lt(spread, BAND_EDGE_SPREAD, "%s: the bottom band's edge spans %.1f mm" % [id, spread * 1000.0])


func test_the_rimmed_head_pieces_have_their_rim_all_along_their_lower_edge() -> void:
	for id: String in RIMMED_HEAD_PIECES:
		var slices := _lowest_faces_channels(GearPiece.find(id))
		assert_gt(slices.size(), RIM_SLICES / 2, "%s: its lower edge runs round the head" % id)
		var bare := []
		for slice: int in slices:
			var channels: Array = slices[slice]
			# Primary, or the rim (secondary) or a trim piece (the open
			# helmet's nasal) at the front: the edge is bare where most of
			# its faces are primary.
			if channels.count(0) * 2 > channels.size():
				bare.append(slice)
		assert_eq(bare, [], "%s: the slices round the head where its lower edge has no rim" % id)


## The channels (0 primary, 1 secondary, 2 trim, -1 none; read from the
## tint mask at each face's centre) of the faces along the lower edge of
## [param piece], by slice round its vertical axis: the faces whose centres
## lie less than RIM_DEPTH above the slice's lowest face centre.
func _lowest_faces_channels(piece: GearPiece) -> Dictionary:
	var mask: Image = load(GearPiece.GEAR_DIR + piece.id + "_mask.png").get_image()
	var arrays := piece.get_mesh().surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var bounds := AABB(vertices[0], Vector3.ZERO)
	for vertex in vertices:
		bounds = bounds.expand(vertex)
	var axis := bounds.get_center()
	var faces := {}
	for i in range(0, indices.size(), 3):
		var centre := (vertices[indices[i]] + vertices[indices[i + 1]] + vertices[indices[i + 2]]) / 3.0
		var uv := (uvs[indices[i]] + uvs[indices[i + 1]] + uvs[indices[i + 2]]) / 3.0
		var texel := Vector2i((uv * Vector2(mask.get_size())).floor()).clamp(Vector2i.ZERO, mask.get_size() - Vector2i.ONE)
		var colour := mask.get_pixelv(texel)
		var channel := 0 if colour.r > 0.5 else 1 if colour.g > 0.5 else 2 if colour.b > 0.5 else -1
		var angle := atan2(centre.z - axis.z, centre.x - axis.x)
		var slice := posmod(int(floor((angle + PI) / TAU * RIM_SLICES)), RIM_SLICES)
		if not faces.has(slice):
			faces[slice] = []
		faces[slice].append([centre.y, channel])
	var slices := {}
	for slice: int in faces:
		var lowest := INF
		for face: Array in faces[slice]:
			lowest = minf(lowest, face[0])
		slices[slice] = []
		for face: Array in faces[slice]:
			if face[0] < lowest + RIM_DEPTH:
				slices[slice].append(face[1])
	return slices


## The heights of the mesh edges between a primary face and a secondary
## face in the lower third of [param piece] (the channel read from its tint
## mask at each face's centre): where its body meets its bottom band.
func _band_edge_heights(piece: GearPiece) -> PackedFloat32Array:
	var mask: Image = load(GearPiece.GEAR_DIR + piece.id + "_mask.png").get_image()
	var arrays := piece.get_mesh().surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var bounds := AABB(vertices[0], Vector3.ZERO)
	for vertex in vertices:
		bounds = bounds.expand(vertex)
	var low := bounds.position.y + bounds.size.y / 3.0
	# Each edge, by its ends' positions (the file splits vertices along UV
	# seams), and the channels of the faces on it.
	var edges := {}
	for i in range(0, indices.size(), 3):
		var uv := (uvs[indices[i]] + uvs[indices[i + 1]] + uvs[indices[i + 2]]) / 3.0
		var texel := Vector2i((uv * Vector2(mask.get_size())).floor()).clamp(Vector2i.ZERO, mask.get_size() - Vector2i.ONE)
		var colour := mask.get_pixelv(texel)
		var channel := 0 if colour.r > 0.5 else 1 if colour.g > 0.5 else -1
		for k in 3:
			var a := vertices[indices[i + k]]
			var b := vertices[indices[i + (k + 1) % 3]]
			var key := [a.snappedf(1e-5), b.snappedf(1e-5)]
			if key[1] < key[0]:
				key.reverse()
			if not edges.has(key):
				edges[key] = {}
			edges[key][channel] = true
	var heights := PackedFloat32Array()
	for key: Array in edges:
		var height: float = (key[0].y + key[1].y) / 2.0
		if edges[key].has(0) and edges[key].has(1) and height < low:
			heights.append(height)
	return heights


func test_no_body_shows_through_the_chest_pieces_at_the_presets() -> void:
	for race in RACES:
		# A fresh model per race: bake shapes the unshaped body.
		var model: Node3D = BASE_BODY.instantiate()
		add_child_autofree(model)
		_model.visible = false
		CharacterAppearance.preset(race).bake(model)
		var player := CharacterAnimations.find_player(model)
		for id in CHEST_PIECES:
			CharacterGear.wear(model, GearPiece.find(id))
			for clip: StringName in [&"idle", &"walk"]:
				CharacterAnimations.play(player, clip)
				# Held still, so the frames GearClipping waits for do not play
				# the clip on past the share (by the frame's time, which varies).
				player.pause()
				for share in [0.0, 0.25, 0.5, 0.75]:
					player.seek(player.current_animation_length * share, true)
					var hits: PackedVector3Array = await GearClipping.find(model, "chest", get_tree())
					var through := PackedStringArray()
					var at_openings := 0
					for i in hits.size():
						if GearClipping.last_zones[i] in OPENING_ZONES:
							at_openings += 1
						else:
							through.append(GearClipping.last_zones[i])
					assert_eq(through.size(), 0, "%s in %s, %s at %d%%: no body shows through (%s)" % [
							race, id, clip, share * 100, ", ".join(through)])
					if at_openings > 0:
						gut.p("%s in %s, %s at %d%%: the arm meets the opening at %d vertices (up to %.1f mm)" % [
								race, id, clip, share * 100, at_openings, Array(GearClipping.last_depths).max() * 1000.0])
		model.visible = false
