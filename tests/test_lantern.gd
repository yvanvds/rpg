extends GutTest
## The lantern that everybody has (#507; docs/design/gear.md, "The lantern"), on the player as the game has them,
## on a floor of its own.
##
## - It is in the left hand while a weapon is in the right. The key lights it and puts it out, and does nothing without it.
## - It hangs upright from the hand, clear of the ground and the legs, on every race and in every gait.
## - Its light is where its flame is, goes evenly along, and stays when the camera hides the player's model.
## - It casts no shadow of the player, and shows none of its light to what bakes light.
## - Everybody gets one, once.
##
## In the water it is tested with the swimming (tests/test_player_swimming.gd), and through a save with the game
## (tests/test_continent.gd).

const PLAYER := preload("res://scenes/player/player.tscn")
## Each race, and the tallest there is.
const WHO := ["human", "elf", "tall elf", "dwarf", "gnome", "goblin"]
## How far under where the hand holds it its foot is, and how wide it is, in the model's space (metres).
const LONG := 0.394
const WIDE := 0.1

var _player: Player


func before_each() -> void:
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(shape)
	add_child_autofree(floor_body)
	_player = PLAYER.instantiate()
	_player.capture_mouse = false
	add_child_autofree(_player)


func after_each() -> void:
	for action: StringName in [&"move_forward", &"move_left", &"sprint"]:
		Input.action_release(action)


func _give(id: String) -> void:
	assert_true(_player.inventory.add(Item.from_data(get_node("/root/WorldData"), id), 1, false), id)


func _hold_lantern() -> Lantern:
	_give("brass_lantern")
	assert_true(_player.equip("brass_lantern"))
	return CharacterGear.lantern_of(_player.get_model())


func _press_key() -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_T
		event.pressed = pressed
		Input.parse_input_event(event)
		await wait_process_frames(2)


## How many lights of a lantern the player has.
func _lights() -> int:
	return _player.get_children().filter(func(node: Node) -> bool: return node is OmniLight3D).size()


func test_a_lantern_in_the_left_hand_and_a_sword_in_the_right() -> void:
	_give("iron_sword")
	assert_true(_player.equip("iron_sword"))
	var lantern := _hold_lantern()
	assert_not_null(lantern)
	assert_eq(_player.equipment.get_item("weapon").id, "iron_sword", "still in its slot")
	assert_eq(_player.equipment.get_item("off_hand").id, "brass_lantern")
	assert_true(_player.inventory.is_empty(), "both out of the pack")
	await wait_physics_frames(5)
	var model := _player.get_model()
	assert_true(CharacterGear.piece_mesh(model, "weapon").is_visible_in_tree(), "both are seen")
	assert_true(lantern.is_visible_in_tree())
	var skeleton := Gaze.skeleton_of(model)
	for slot: String in ["off_hand", "weapon"]:
		var hand := CharacterGear.piece_node(model, slot) as BoneAttachment3D
		assert_eq(hand.bone_name, "LeftHand" if slot == "off_hand" else "RightHand")
		var held: Node3D = lantern if slot == "off_hand" else CharacterGear.piece_mesh(model, slot).get_parent()
		assert_lt(held.global_position.distance_to(hand.global_position), 0.15, "%s: in that hand" % slot)
	assert_true(_player.unequip("off_hand"))
	assert_null(CharacterGear.lantern_of(model), "taken off")
	assert_null(skeleton.get_node_or_null(CharacterGear.LANTERN_HOLD_NODE), "and the arm swings again")
	assert_not_null(CharacterGear.piece_mesh(model, "weapon"), "the sword stays")


func test_the_key_lights_it_and_puts_it_out_and_does_nothing_without_it() -> void:
	assert_eq(Player.action_key_label(&"lantern"), "T")
	_give("brass_lantern")
	await _press_key()
	assert_false(_player.lantern_lit, "in the pack it can't be lit")
	assert_true(_player.equip("brass_lantern"))
	var lantern := CharacterGear.lantern_of(_player.get_model())
	await wait_seconds(0.5)
	assert_false(lantern.light.visible, "it is out when it is taken in the hand")
	await _press_key()
	assert_true(_player.lantern_lit)
	await wait_seconds(0.5)
	assert_true(lantern.light.visible)
	assert_eq(lantern.get_lit(), 1.0)
	# New clothes and a new look leave it burning.
	_give("iron_sword")
	assert_true(_player.equip("iron_sword"))
	assert_true(_player.set_appearance(CharacterAppearance.preset("dwarf")))
	await wait_seconds(0.5)
	lantern = CharacterGear.lantern_of(_player.get_model())
	assert_eq(lantern.get_lit(), 1.0)
	assert_eq(_lights(), 1, "one light, not that of the old model too")
	await _press_key()
	await wait_seconds(0.5)
	assert_false(lantern.light.visible, "out")
	await _press_key()
	assert_true(_player.unequip("off_hand"))
	await wait_process_frames(2)
	assert_eq(_lights(), 0, "in the pack it gives no light")
	assert_true(_player.equip("brass_lantern"))
	assert_false(_player.lantern_lit, "and it went out")


func test_it_hangs_upright_and_clear_of_the_ground_and_the_legs() -> void:
	_hold_lantern()
	_player.set_physics_process(false)
	for who: String in WHO:
		var looks := CharacterAppearance.preset(who.trim_prefix("tall "))
		if who.begins_with("tall"):
			looks.set_value("height", 1.0)
			looks.set_value("leg_length", 1.0)
		assert_true(_player.set_appearance(looks))
		var model := _player.get_model()
		var lantern := CharacterGear.lantern_of(model)
		var skeleton := Gaze.skeleton_of(model)
		for clip: StringName in [&"idle", &"walk", &"run"]:
			_player._play(clip, 0.0)
			var low := INF
			var near := INF
			var tilt := 0.0
			for frame in 60:
				await get_tree().process_frame
				if frame < 5:
					continue
				var size := lantern.global_basis.get_scale().x
				tilt = maxf(tilt, lantern.global_basis.y.angle_to(Vector3.UP))
				low = minf(low, lantern.to_global(Vector3.DOWN * LONG).y - model.global_position.y)
				for side: String in ["Left", "Right"]:
					var leg: Array = [side + "UpperLeg", side + "LowerLeg", side + "Foot"].map(func(bone: String) -> Vector3:
						return (skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone))).origin)
					for part in 5:
						var place := lantern.to_global(Vector3.DOWN * LONG * part / 4.0)
						for i in 2:
							var there := Geometry3D.get_closest_point_to_segment(place, leg[i], leg[i + 1])
							near = minf(near, place.distance_to(there) - WIDE * size)
			assert_lt(tilt, Lantern.LEANS + 0.01, "%s, %s: upright" % [who, clip])
			assert_gt(low, 0.12, "%s, %s: above the ground" % [who, clip])
			# A gnome's thigh is about 5 cm thick from its bone, the tall elf's 9.
			assert_gt(near, 0.09 * CharacterAppearance.size_of(model), "%s, %s: clear of the legs" % [who, clip])


func test_its_light_goes_evenly_along_and_stays_without_the_model() -> void:
	var lantern := _hold_lantern()
	_player.switch_lantern()
	await wait_physics_frames(30)
	var skeleton := Gaze.skeleton_of(_player.get_model())
	var hand := skeleton.find_bone("LeftHand")
	# Each frame as it is drawn, once the arm is posed: next to the body, and from the hand.
	var places := PackedVector3Array()
	var hangs := PackedFloat32Array()
	skeleton.skeleton_updated.connect(func() -> void:
		var body := skeleton.get_global_transform_interpolated()
		places.append(body.affine_inverse() * lantern.light.global_position)
		hangs.append(lantern.light.global_position.distance_to(body * skeleton.get_bone_global_pose(hand).origin)))
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	await wait_physics_frames(60)
	Input.action_press(&"move_left")
	await wait_physics_frames(60)
	assert_gt(places.size(), 20)
	var low := places[0]
	var high := places[0]
	for i in places.size():
		low = low.min(places[i])
		high = high.max(places[i])
		assert_between(hangs[i], 0.1, 0.35, "at the flame, under the hand")
	assert_lt((high - low).length(), 0.3, "metres: it keeps its place at the body in a run and a turn")
	_player._visual.visible = false
	await wait_process_frames(2)
	assert_true(lantern.light.is_visible_in_tree(), "the camera is too near for the model, but it is still light there")


func test_its_light_has_no_shadow_of_the_player_and_leaves_no_trail() -> void:
	_give("iron_sword")
	assert_true(_player.equip("iron_sword"))
	var lantern := _hold_lantern()
	assert_true(lantern.light.shadow_enabled)
	assert_eq(lantern.light.light_bake_mode, Light3D.BAKE_DISABLED)
	for part: GeometryInstance3D in _player.get_model().find_children("*", "GeometryInstance3D", true, false):
		assert_eq(part.layers & lantern.light.shadow_caster_mask, 0, "%s casts none" % part.name)
		assert_ne(part.layers & lantern.light.light_cull_mask, 0, "%s is lit" % part.name)
	assert_ne(1 & lantern.light.shadow_caster_mask, 0, "the world casts some")
	assert_eq(1 & lantern.back_light.light_cull_mask, 0, "what comes back is for the player alone")


func test_everybody_gets_one_and_only_once() -> void:
	_player.receive_kit()
	assert_eq(_player.inventory.count_of("brass_lantern"), 1)
	_player.receive_kit()
	assert_eq(_player.inventory.count_of("brass_lantern"), 1, "once")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(_player.save_state()))
	_player.inventory.clear()
	_player.load_state(saved)
	_player.receive_kit()
	assert_true(_player.inventory.is_empty(), "who gave it away doesn't get another")

	# A save from before there were lanterns, with a full pack.
	saved.erase("kit")
	saved.erase("lantern_lit")
	_player.load_state(saved)
	assert_false(_player.lantern_lit)
	for id: String in get_node("/root/WorldData").materials.keys() + get_node("/root/WorldData").items.keys():
		if _player.inventory.used_slots() < _player.inventory.max_slots:
			_give(id)
	assert_eq(_player.inventory.used_slots(), _player.inventory.max_slots, "full")
	_player.receive_kit()
	assert_eq(_player.equipment.get_item("off_hand").id, "brass_lantern", "so it is in the hand")
	assert_eq(_player.inventory.count_of("brass_lantern"), 0)


func test_its_card_says_the_key() -> void:
	var card: BvTooltip = autofree(BvTooltip.new())
	add_child(card)
	card.set_game_item(Item.from_data(get_node("/root/WorldData"), "brass_lantern"), get_node("/root/WorldData"))
	assert_string_contains(card.get_text(), "Held in the left hand")
	assert_string_contains(card.get_text(), "T lights it and puts it out")
	card.set_game_item(Item.from_data(get_node("/root/WorldData"), "iron_sword"), get_node("/root/WorldData"))
	assert_false(card.get_text().contains("lights it"))
