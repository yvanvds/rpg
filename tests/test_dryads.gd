extends GutTest
## Dryads (#385; docs/design/dryads.md): a race with a body of vines and leaves (DryadBody) instead of skin.
##
## - The body comes on the base body's skeleton in place of its skin, with the sliders, the bones and the expressions
##   that everyone has, and two dryads with other settings differ in all that one sees.
## - The kinds of tree are valid, and a sheet that gives a dryad clothes, hair or skin is reported.
## - In the village, an NPC of this race stands, walks, looks at the player, talks and shows moods, and
##   wears no gear and no underwear.

const SCENE := preload("res://scenes/world/village.tscn")
const TIMEOUT := 30.0
const OAK := {"race": "dryad", "tree": "oak", "eye_color": "#e0a030",
		"sliders": {"dryad_gnarl": 1.0, "dryad_leaves": 0.3, "dryad_season": 1.0, "dryad_branches": 0.9, "height": 0.5}}
const WILLOW := {"race": "dryad", "tree": "willow", "eye_color": "#b8d060",
		"sliders": {"dryad_gnarl": 0.0, "dryad_leaves": 0.9, "dryad_season": 0.0}}


func _built(body: Dictionary) -> Skeleton3D:
	var model := NpcBody.build({"age": 300, "race": "dryad", "body": body}, null, add_child_autofree(Node3D.new()))
	return Gaze.skeleton_of(model)


func _names(skeleton: Skeleton3D) -> Array:
	var names := skeleton.find_children("*", "MeshInstance3D", true, false).map(func(mesh: Node) -> String: return mesh.name)
	names.sort()
	return names


func test_the_kinds_of_tree_are_valid() -> void:
	assert_eq(DryadBody.problems(), PackedStringArray())
	assert_gte(DryadBody.kinds().size(), 2)


func test_a_dryad_has_a_grown_body_and_nothing_on() -> void:
	var skeleton := _built(OAK)
	assert_eq(_names(skeleton), ["Body", "Dryad_branches", "Dryad_leaves", "Dryad_wood", "Eyes", "Face"],
			"no skin, brows, lashes, teeth, gear or underwear")
	assert_eq(_names(_built(WILLOW)), ["Body", "Dryad_leaves", "Dryad_wood", "Eyes", "Face"], "this one has no branches")
	var wood: ShaderMaterial = load("res://assets/characters/dryad/bark_furrowed.tres")
	for part in ["Body", "Face", "Dryad_wood", "Dryad_branches"]:
		assert_eq((skeleton.get_node(part) as MeshInstance3D).get_surface_override_material(0), wood, part)
	var face: MeshInstance3D = skeleton.get_node("Face")
	for shape: StringName in CharacterFace.SHAPES:
		assert_ne(face.find_blend_shape_by_name(ExpressionBake.SHAPE_PREFIX + shape), -1, "%s moves the wood" % shape)
	assert_between(Gaze.head_radius_of(skeleton.get_parent()), 0.09, 0.15, "the head is as large as another's")


func test_a_live_dryad_can_be_changed_and_its_body_put_on_once() -> void:
	var model: Node3D = load(CharacterAnimations.BASE_BODY_SCENE).instantiate()
	add_child_autofree(model)
	var looks := CharacterAppearance.from_dict(OAK)
	assert_true(looks.apply(model))
	var skeleton := Gaze.skeleton_of(model)
	var parts := _names(skeleton)
	assert_false((skeleton.get_node("Body") as MeshInstance3D).visible, "the skin is hidden")
	var oak_wood: Mesh = (skeleton.get_node(DryadBody.WOOD_MESH) as MeshInstance3D).mesh
	looks.tree = "willow"
	looks.set_value("dryad_branches", 0.0)
	assert_true(looks.apply(model))
	assert_eq(_names(skeleton), parts)
	assert_ne((skeleton.get_node(DryadBody.WOOD_MESH) as MeshInstance3D).mesh, oak_wood)
	assert_false((skeleton.get_node(DryadBody.BRANCHES_MESH) as MeshInstance3D).visible)


func test_two_dryads_are_two_persons() -> void:
	var oak := _built(OAK)
	var willow := _built(WILLOW)
	var bark: Array[Color] = []
	var growth: Array[Vector3] = []
	var leaves: Array[Color] = []
	for skeleton: Skeleton3D in [oak, willow]:
		bark.append((skeleton.get_node("Face") as MeshInstance3D).get_instance_shader_parameter(&"bark_light"))
		var mesh: MeshInstance3D = skeleton.get_node("Dryad_leaves")
		growth.append(mesh.get_instance_shader_parameter(&"leaf_growth"))
		leaves.append(mesh.get_instance_shader_parameter(&"leaf_color"))
	assert_ne(bark[0], bark[1])
	assert_ne(leaves[0], leaves[1])
	assert_ne(growth[0].x, growth[1].x, "another leaf")
	assert_lt(growth[0].y, growth[1].y, "more of them")
	assert_eq(leaves[0], Color.html(DryadBody.kinds().oak.autumn), "in autumn")
	assert_eq(leaves[1], Color.html(DryadBody.kinds().willow.spring), "in spring")
	assert_gt(oak.get_bone_global_rest(oak.find_bone("Head")).origin.y, willow.get_bone_global_rest(willow.find_bone("Head")).origin.y)

	# The same tree, slender and gnarled.
	var slender := OAK.duplicate(true)
	slender.sliders.dryad_gnarl = 0.0
	var thick: PackedVector3Array = (oak.get_node("Dryad_wood") as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var thin: PackedVector3Array = (_built(slender).get_node("Dryad_wood") as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var apart := 0.0
	for i in thick.size():
		apart += thick[i].distance_to(thin[i]) / thick.size()
	assert_gt(apart, 0.002)


func test_an_appearance_keeps_its_tree_and_only_a_dryad_has_one() -> void:
	var looks := CharacterAppearance.from_dict(OAK)
	assert_true(looks.is_grown())
	var data := looks.to_dict()
	assert_eq(data.tree, "oak")
	assert_eq(CharacterAppearance.from_dict(data).to_dict(), data)
	assert_false(CharacterAppearance.preset("human").to_dict().has("tree"))
	var random := CharacterAppearance.random(RandomNumberGenerator.new(), "dryad")
	assert_eq(CharacterAppearance.dict_problem(random.to_dict()), "")
	for slider in ["masculinity", "chest", "hips", "nose_length", "body_hair_chest"]:
		assert_false(looks.races.applies("dryad", slider), "it has no %s" % slider)
	assert_string_contains(CharacterAppearance.dict_problem(OAK.merged({"tree": "plank"}, true)), "\"tree\" must be one of")
	assert_string_contains(CharacterAppearance.dict_problem(OAK.merged({"hair": "hair_topknot"})), "grows leaves")


func test_a_sheet_that_dresses_a_dryad_is_reported() -> void:
	var world: Node = load("res://scripts/world/world_data.gd").new()
	autofree(world)
	var errors := func(more: Dictionary) -> PackedStringArray:
		world.errors = PackedStringArray()
		world._check_body("npcs/oak.json", {"race": "dryad", "age": 300, "body": OAK.merged(more, true)})
		return world.errors
	assert_eq(errors.call({}), PackedStringArray(), "no skin colour, equipment or underwear is asked for")
	assert_eq(errors.call({"equipment": {"chest": "homespun_tunic", "under_bottom": "linen_drawers"}}), PackedStringArray([
		"npcs/oak.json: \"body.equipment.chest\": race \"dryad\" wears no clothes, underwear or gear",
		"npcs/oak.json: \"body.equipment.under_bottom\": race \"dryad\" wears no clothes, underwear or gear",
	]))
	assert_eq(errors.call({"hair": "hair_topknot"}).size(), 1)
	assert_string_contains(errors.call({"hair": "hair_topknot"})[0], "\"body.hair\": race \"dryad\" has bark and leaves")
	assert_string_contains(errors.call({"tree": "plank"})[0], "\"body.tree\" must be one of oak")


func test_a_dryad_lives_in_the_village() -> void:
	var clock: Node = get_tree().root.get_node("GameClock")
	var saved := {"paused": clock.paused, "hour": clock.hour}
	clock.paused = true
	clock.set_time(8.0)
	var village: Village = SCENE.instantiate()
	var player: Player = village.get_node("%Player")
	player.capture_mouse = false
	add_child(village)
	var fake := FakeAiProvider.new()
	village.add_child(fake)
	village.conversation.provider = fake
	await UnwatchedWaits.navigation(self, village, TIMEOUT)
	var world: Node = get_tree().root.get_node("WorldData")
	var sheet: Dictionary = world.get_npc("elowen").duplicate(true)
	sheet.merge({"id": "oak", "name": "Oak", "race": "dryad", "body": OAK}, true)
	world.npcs["oak"] = sheet
	var npc: Npc = load("res://scenes/npc/npc.tscn").instantiate()
	npc.setup("oak", sheet, village, player, clock)
	npc.equipment = NpcBody.equipment(sheet, world)
	village.npc_spawner.add_child(npc)

	for slot in Equipment.SLOTS:
		assert_null(npc.equipment.get_item(slot), "no %s" % slot)
	var model := npc.get_node("Visual").get_child(0)
	assert_eq(model.find_children("*", "", true, false).filter(func(node: Node) -> bool: return node.has_meta(CharacterGear.META_PIECE)), [])

	npc.global_position = village.get_place_position("square")
	npc._set_target(npc.global_position + Vector3(6.0, 0.0, 0.0), npc.body_walk_speed())
	npc.state = Npc.State.WANDERING
	var from := npc.global_position
	assert_true(await wait_until(func() -> bool: return npc.global_position.distance_to(from) > 1.5, 10.0), "it walks")
	assert_eq(npc.current_animation, &"walk")

	npc.current_place = npc.wanted_place()
	npc.state = Npc.State.AT_PLACE
	npc._pause_left = INF
	player.global_position = npc.global_position + Vector3(0.0, 0.5, 1.5)
	player.velocity = Vector3.ZERO
	player.look_toward(Vector3.FORWARD)
	await wait_physics_frames(3)
	fake.replies.append({"text": JSON.stringify({"mood": "angry", "speech": "You walk loudly, for something so small.", "actions": []}, "", false),
			"delay_sec": 2.0, "stream": true})
	assert_true(village.conversation.open(npc, player), "one can talk with it")
	assert_true(await wait_until(npc.gaze.is_looking, 5.0), "it looks at the player")
	village.conversation.send_message("Good day.")
	var face: MeshInstance3D = Gaze.skeleton_of(model).get_node(ExpressionBake.FACE_MESH)
	var shown := func(shape: String) -> float: return face.get_blend_shape_value(face.find_blend_shape_by_name(shape))
	assert_true(await wait_until(func() -> bool: return shown.call("ex_mouth_open") > 0.1, TIMEOUT), "its mouth moves")
	assert_true(await wait_until(func() -> bool: return shown.call("ex_brow_anger") > 0.7, TIMEOUT), "it looks angry")

	village.conversation.close()
	world.npcs.erase("oak")
	clock.set_time(saved.hour)
	clock.paused = saved.paused
	village.free()
