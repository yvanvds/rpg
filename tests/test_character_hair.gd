extends GutTest
## Hairstyles and beards (#43; scripts/characters/hair_style.gd,
## character_hair.gd; docs/DESIGN.md, "Hair and beards"). Covered here:
##
## - Every style with a data file in tools/blender/hair/ (the procedural
##   styles, #203) is in assets/hair/ with a valid sidecar, and nothing else
##   is; each loads and attaches to a base body: a rigid hairstyle on the
##   head bone, a soft one skinned with the body's skin (a procedural one
##   the unshaped body's, as it rides the joints, #215; only a soft style
##   may).
## - CharacterAppearance.apply puts on its hairstyle and beard, swaps them
##   when they change and takes them off for "", in the hair colour.
## - A rigid hairstyle follows the head fit, as a head piece does (none in
##   assets/hair/ is rigid since #221).
## - A beard's blend shapes take the face sliders' weights after apply, so
##   it follows the jaw and chin; bake bakes it to match. The beards are
##   procedural since #205 (tests/test_beards.gd), and ride the joints.
## - The full helm and the cap hide the hairstyle; the open helmet hides
##   the hairstyle but not the beard; the full helm hides the beard too.
## - A long beard on a dwarf lies on the breastplate, not under it,
##   standing and mid-walk.
## - NpcBody.top (where an NPC's nameplate floats) counts the hairstyle
##   where it sits on the head as soon as the model is built, and not
##   when a head piece hides it.
## - No hairstyle comes in front of the throat (#170; kept when #206
##   retired the bust cut's own tests).

const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
## The procedural styles' data files (tools/blender/build_hair.py).
const PROCEDURAL_DIR := "res://tools/blender/hair/"
## How close a baked beard vertex must be to the live one, in metres.
const BAKE_TOLERANCE := 0.0005
## The long beard the breastplate checks use.
const LONG_BEARD := "beard_wild_long"
## How far a ray looks for the breastplate in front of a beard vertex
## (metres).
const PLATE_REACH := 0.1
## The share of a beard's vertices the breastplate may cover, mid-walk: the
## arms and the chest move under the beard, the beard with the head.
const COVERED_SHARE := 0.02
## The height of the neutral body's chin (y, metres).
const CHIN := 1.54
## In front of the throat: below the chin, in front of the neck's middle
## and this close to the middle (metres). The ends of long strands lie on
## the collarbones beside it.
const THROAT_FRONT := 0.03
const THROAT_HALF_WIDTH := 0.03

var _model: Node3D


func before_each() -> void:
	_model = BASE_BODY.instantiate()
	add_child_autofree(_model)


func _skeleton(model: Node3D = _model) -> Skeleton3D:
	return model.find_children("*", "Skeleton3D", true, false)[0]


## Every style the tool builds: build_hair.py's data files, as {id, name,
## kind}.
func _catalogue() -> Array:
	var styles := []
	for file in DirAccess.get_files_at(PROCEDURAL_DIR):
		if file.ends_with(".json"):
			var style: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PROCEDURAL_DIR + file))
			styles.append({"id": style.id, "name": style.name, "kind": style.get("kind", "hair")})
	return styles


func test_the_catalogue_and_assets_hair_hold_the_same_styles() -> void:
	var listed := {}
	for style: Dictionary in _catalogue():
		listed[style.id] = style
	assert_gt(listed.size(), 0, "%s lists styles" % PROCEDURAL_DIR)
	var found := HairStyle.ids()
	assert_eq(found.size(), listed.size(), "assets/hair/ holds every listed style and no other")
	for id: String in listed:
		assert_true(id in found, "%s is in assets/hair/" % id)
		var text := FileAccess.get_file_as_string(HairStyle.HAIR_DIR + id + ".json")
		assert_eq(HairStyle.dict_problem(JSON.parse_string(text)), "", "%s.json is valid" % id)
		var style := HairStyle.find(id)
		if style == null:
			continue
		assert_eq(style.kind, listed[id].kind, "%s's kind" % id)
		assert_eq(style.name, listed[id].name, "%s's name" % id)
		assert_true(ResourceLoader.exists(style.albedo), "%s's albedo %s exists" % [id, style.albedo])
	assert_eq(HairStyle.ids("hair").size() + HairStyle.ids("beard").size(), found.size())
	assert_gt(HairStyle.ids("beard").size(), 0)


func test_only_a_soft_style_rides_the_joints() -> void:
	var sidecar: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HairStyle.HAIR_DIR + "hair_wild_mane.json"))
	assert_eq(HairStyle.dict_problem(sidecar), "")
	var bad := sidecar.duplicate()
	bad.rides_joints = "yes"
	assert_string_contains(HairStyle.dict_problem(bad), "\"rides_joints\" must be true or false")
	bad = sidecar.duplicate()
	bad.fit = "rigid"
	bad.bone = "head"
	assert_string_contains(HairStyle.dict_problem(bad), "only a soft style rides the joints")
	bad.erase("rides_joints")
	assert_eq(HairStyle.dict_problem(bad), "", "a rigid style that does not ride them is valid")
	assert_false(HairStyle.from_dict(bad).rides_joints)


func test_every_style_loads_and_attaches() -> void:
	CharacterAppearance.preset("human").apply(_model)
	var skeleton := _skeleton()
	var body: MeshInstance3D = skeleton.find_child("Body", true, false)
	for id in HairStyle.ids():
		var style := HairStyle.find(id)
		assert_not_null(style.get_mesh(), "%s has a mesh" % id)
		assert_true(CharacterHair.wear(_model, style), "%s is worn" % id)
		var node := CharacterHair.style_node(_model, style.kind)
		var mesh := CharacterHair.style_mesh(_model, style.kind)
		assert_not_null(mesh, "%s has its mesh on the model" % id)
		if mesh == null:
			continue
		assert_eq(node.get_parent(), skeleton, "%s is under the skeleton" % id)
		assert_eq(CharacterHair.worn(_model)[style.kind], style)
		var material := mesh.mesh.surface_get_material(0) as ShaderMaterial
		var shader := "painterly_hair_strands" if style.strands else "painterly_hair"
		assert_eq(material.shader.resource_path, "res://scenes/characters/%s.gdshader" % shader, "%s's material" % id)
		assert_eq(material.get_shader_parameter(&"shade"), style.shade)
		if style.fit == "rigid":
			assert_eq(style.kind, "hair", "only a hairstyle is rigid")
			assert_true(node is BoneAttachment3D and node.bone_name == &"Head", "%s is on the head bone" % id)
			assert_null(mesh.skin, "%s is rigid" % id)
		else:
			if style.rides_joints:
				assert_eq(mesh.skin, CharacterAppearance.original_skin(_model),
						"%s takes the unshaped body's skin, to ride the joints" % id)
			else:
				assert_eq(mesh.skin, body.skin, "%s takes the body's skin" % id)
			assert_eq(style.rides_joints, style.strands, "%s rides the joints if it is procedural" % id)
			assert_true(CharacterGear._same_binds(body.skin, style.get_skin()), "%s's skin follows the body's" % id)
			assert_gt(mesh.mesh.get_blend_shape_count(), 0, "%s carries body shapes" % id)
	assert_eq(CharacterHair.worn(_model).size(), 2, "one hairstyle and one beard at a time")
	assert_eq(_skeleton().get_children().filter(func(n: Node) -> bool: return n.name == "Hair").size(), 1)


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


## Since #221 no hairstyle in assets/hair/ is rigid (the last bust cuts
## became procedural), so a rigid one is made from a procedural style's
## sidecar, its mesh worn on the head bone.
func test_a_rigid_hairstyle_follows_the_head_fit() -> void:
	var looks := CharacterAppearance.preset("dwarf")
	looks.hair = ""
	looks.apply(_model)
	var sidecar: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HairStyle.HAIR_DIR + "hair_chin_bob.json"))
	sidecar.fit = "rigid"
	sidecar.bone = "head"
	sidecar.erase("rides_joints")
	sidecar.erase("lods")
	var rigid := HairStyle.from_dict(sidecar)
	assert_not_null(rigid, HairStyle.dict_problem(sidecar))
	assert_true(CharacterHair.wear(_model, rigid), "a rigid hairstyle is worn")
	assert_true(CharacterHair.style_node(_model, "hair") is BoneAttachment3D, "on the head bone")
	var mesh := CharacterHair.style_mesh(_model, "hair")
	var expected := CharacterGear.head_transform(_model, CharacterAppearance.applied_weights(_model))
	assert_true(mesh.transform.is_equal_approx(expected), "placed by the dwarf's head fit")
	assert_ne(expected, CharacterGear.head_transform(_model, {}), "which is not the neutral head's")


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
	assert_eq(beard.mesh.get_blend_shape_count(), 0, "the baked beard has no blend shapes")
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
	assert_eq(CharacterHair.style_mesh(_model, "beard").mesh.get_blend_shape_count(), 0)


func test_no_hairstyle_comes_in_front_of_the_throat() -> void:
	for id: String in HairStyle.ids("hair"):
		var found := 0
		for point in _style_points(id):
			if point.y < CHIN and point.z > THROAT_FRONT and absf(point.x) < THROAT_HALF_WIDTH:
				found += 1
		assert_eq(found, 0, "%s has %d vertices in front of the throat" % [id, found])


## The vertices of every level of [param id]'s committed mesh, in the
## body's space (Godot's y up, +z the front).
func _style_points(id: String) -> PackedVector3Array:
	var scene: Node = (load(HairStyle.HAIR_DIR + id + ".glb") as PackedScene).instantiate()
	var points := PackedVector3Array()
	for mesh_instance: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var placed := Transform3D.IDENTITY
		var node: Node = mesh_instance
		while node != scene:
			placed = (node as Node3D).transform * placed
			node = node.get_parent()
		for surface in mesh_instance.mesh.get_surface_count():
			for vertex: Vector3 in mesh_instance.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
				points.append(placed * vertex)
	scene.free()
	return points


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
	# skeleton has moved the hairstyle's BoneAttachment3D to the dwarf's
	# head: the hairstyle counts where it will sit, not at the unshaped
	# body's head (#43).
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


func test_a_long_beard_lies_on_the_breastplate_standing_and_mid_walk() -> void:
	for race in ["dwarf", "human"]:
		var model: Node3D = BASE_BODY.instantiate()
		add_child_autofree(model)
		var looks := CharacterAppearance.preset(race)
		looks.beard = LONG_BEARD
		CharacterGear.wear(model, GearPiece.find("iron_breastplate"))
		looks.bake(model)
		var player := CharacterAnimations.find_player(model)
		CharacterAnimations.play(player, &"walk")
		for share in [0.0, 0.25, 0.5, 0.75]:
			player.seek(player.current_animation_length * share, true)
			var covered := _covered_by_plate(model)
			gut.p("%s, %d%% of the walk: %d of %d beard vertices under the breastplate"
					% [race, int(share * 100), covered.x, covered.y])
			assert_lt(covered.x, covered.y * COVERED_SHARE,
					"%s at %d%% of the walk: %d of %d beard vertices under the breastplate"
					% [race, int(share * 100), covered.x, covered.y])


## How many of [param model]'s beard vertices (x) of how many (y) have the
## breastplate in front of them: under it, not on it.
func _covered_by_plate(model: Node3D) -> Vector2i:
	var skeleton := _skeleton(model)
	var plate := GearClipping.posed(CharacterGear.piece_mesh(model, "chest"), skeleton)
	var beard := GearClipping.posed(CharacterHair.style_mesh(model, "beard"), skeleton)
	var faces := PackedVector3Array()
	var indices: PackedInt32Array = plate.indices
	for i in indices.size():
		faces.append(plate.positions[indices[i]])
	var surface := GearClipping.surface(faces)
	# The rays are cast in the skeleton's space, where the plate's faces
	# are, and the character faces +Z.
	var covered := 0
	for point: Vector3 in beard.positions:
		if not GearClipping.cross(surface, point, point + Vector3.BACK * PLATE_REACH).is_empty():
			covered += 1
	return Vector2i(covered, beard.positions.size())


func _live_vertices(mesh: MeshInstance3D) -> PackedVector3Array:
	return mesh.bake_mesh_from_current_blend_shape_mix().surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
