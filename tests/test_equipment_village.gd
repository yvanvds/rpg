extends GutTest
## End-to-end: crafted gear worn in the village (scenes/world/village.tscn;
## docs/design/items.md, docs/design/crafting.md and docs/design/gear.md), with
## a FakeAiProvider.
##
## - A jerkin crafted at the bench in the colours asked for comes out in
##   them: its icon at the bench and in the pack is tinted per channel.
## - In the inventory, double-clicking the jerkin and Equip on a helmet and
##   a sword put them in the worn slots (chest, head, weapon), out of the
##   pack; the player's model wears them at once, in their colours, with
##   the body zones, hair and ears they cover hidden.
## - Standing in the village, the player's hand holds the sword and carries
##   it pointing down and forwards, clear of the body.
## - Equipping a full helm swaps it with the helmet; Unequip with a full
##   pack is refused with a "Pack full" toast and the jerkin stays on.
## - A new look keeps the gear on; the equipment survives a save and a
##   load, and a save with no "equipment" section still loads.
##
## Run with a display (xvfb-run at 1920×1080, not --headless) to also save
## screenshots to user://screenshots/equipment_*.png: the crafted jerkin at
## the bench, the pack with its icon, the worn slots, and the player wearing
## the jerkin, the helmet and the sword in the village. Saves go to a
## test-only folder.

const SCENE := preload("res://scenes/world/village.tscn")
const TEST_ROOT := "user://test_saves/equipment_village"
const TIMEOUT := 30.0
const JERKIN_TINTS := {"primary": "#a02028", "secondary": "#2a2630", "trim": "#d8a848"}

var _saves: Node
var _clock: Node
var _saved := {}
var _fake: FakeAiProvider
var _village: Village
var _player: Player
var _inventory: InventoryScreen
var _panel: CraftingPanel
var _camera: Camera3D


func before_all() -> void:
	_saves = get_tree().root.get_node("SaveSystem")
	_clock = get_tree().root.get_node("GameClock")
	_saved = {"root": _saves.root_dir, "paused": _clock.paused, "hour": _clock.hour, "day": _clock.day}
	_saves.root_dir = TEST_ROOT
	_saves.delete_slot()
	_saves.new_game()
	_clock.paused = true
	_clock.day = 1
	_clock.set_time(8.0)  # Fizzwick is at the workshop, not the bench.
	_fake = FakeAiProvider.new()
	add_child(_fake)
	_village = SCENE.instantiate()
	_player = _village.get_node("%Player")
	_player.capture_mouse = false
	add_child(_village)
	_inventory = _village.inventory_screen
	_panel = _village.crafting_panel
	_panel.provider = _fake
	await UnwatchedWaits.navigation(self, _village, TIMEOUT)


func after_all() -> void:
	_panel.close()
	_inventory.close()
	_village.free()
	_saves.delete_slot()
	_saves.new_game()
	_saves.root_dir = _saved.root
	_clock.day = _saved.day
	_clock.set_time(_saved.hour)
	_clock.paused = _saved.paused
	_fake.free()
	ProjectSettings.set_setting(UiMotion.REDUCE_MOTION_SETTING, false)


func before_each() -> void:
	_panel.close()
	_inventory.close()
	_fake.replies.clear()
	_fake.received.clear()
	_player.inventory.clear()
	_player.recipe_book.clear()
	_player.equipment.clear()
	_clock.paused = true
	ProjectSettings.set_setting(UiMotion.REDUCE_MOTION_SETTING, true)
	if is_instance_valid(_camera):
		_camera.current = false


func _world() -> Node:
	return get_tree().root.get_node("WorldData")


func _add(id: String, count := 1) -> void:
	assert_true(_player.inventory.add(Item.from_data(_world(), id), count, false), "%d × %s in the pack" % [count, id])


func _send_action(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	await wait_process_frames(2)
	event = InputEventAction.new()
	event.action = action
	event.pressed = false
	Input.parse_input_event(event)
	await wait_process_frames(1)


## Stands the player in front of the bench and uses it.
func _use_bench() -> void:
	var bench: CraftingBench = _village.get_node("Mossbrook/Props/CraftingBench/Interactable")
	var front := bench.global_position + bench.global_basis.z * 0.8
	_player.global_position = Vector3(front.x, bench.global_position.y + 0.3, front.z)
	_player.velocity = Vector3.ZERO
	_player.look_toward(Vector3(bench.global_position.x - front.x, 0.0, bench.global_position.z - front.z).normalized())
	await wait_physics_frames(3)
	assert_eq(_player.current_interactable, bench, "the bench is offered")
	await _send_action(&"interact")
	assert_true(_panel.is_open(), "the workbench opens")


func _jerkin_reply() -> Dictionary:
	return {"text": JSON.stringify({"success": true,
			"flavour_text": "You stitch the silk over a shirt of fine rings and dye it the red of a forge-heart.",
			"item": {"base_type": "jerkin", "name": "Forge-red jerkin",
				"description": "Silk dyed forge-red over fine iron rings, laced in black, its edges bound in gold.",
				"tint": JERKIN_TINTS.primary, "tints": JERKIN_TINTS, "tier": 2, "stats": {"defense": 12, "speed": 6},
				"consumed": [{"material_id": "spider_silk", "count": 1}, {"material_id": "iron_ingot", "count": 1}]}})}


## The pack slot holding [param item_id], or -1.
func _pack_index(item_id: String) -> int:
	var stacks := _player.inventory.stacks()
	for i in stacks.size():
		if stacks[i].item.id == item_id:
			return i
	return -1


func _double_click(slot: Control) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.double_click = true
	click.position = slot.size / 2.0
	slot.gui_input.emit(click)
	await wait_process_frames(1)


func _assert_icon_tints(rect: TextureRect, tints: Dictionary, what: String) -> void:
	var shader_material := rect.material as ShaderMaterial
	assert_true(shader_material.get_shader_parameter(&"three_channels"), "%s: three channels" % what)
	assert_eq(shader_material.get_shader_parameter(&"tint"), Color.html(tints.primary), "%s: primary" % what)
	assert_eq(shader_material.get_shader_parameter(&"tint_secondary"), Color.html(tints.secondary),
			"%s: secondary" % what)
	assert_eq(shader_material.get_shader_parameter(&"tint_trim"), Color.html(tints.trim), "%s: trim" % what)


func _tints_html(colours: Dictionary) -> Dictionary:
	var result := {}
	for channel: String in colours:
		result[channel] = "#" + (colours[channel] as Color).to_html(false)
	return result


func _worn_ids() -> Dictionary:
	var result := {}
	for slot: String in _player.equipment.worn():
		result[slot] = _player.equipment.get_item(slot).id
	return result


func _model_pieces() -> Dictionary:
	var result := {}
	var worn := CharacterGear.worn(_player.get_model())
	for slot: String in worn:
		result[slot] = (worn[slot] as GearPiece).id
	return result


func test_a_jerkin_crafted_in_chosen_colours_is_worn_with_a_helmet_and_a_sword() -> void:
	_add("spider_silk")
	_add("iron_ingot")
	_add("open_helmet")
	_add("iron_sword")

	# Crafted at the bench, in the colours asked for.
	_fake.replies.append(_jerkin_reply())
	await _use_bench()
	_panel.choose("spider_silk")
	_panel.choose("iron_ingot")
	_panel.set_intent("a jerkin of silk over rings, dyed forge-red, laced in black with gold edging")
	_panel.get_craft_button().pressed.emit()
	var pack := _player.inventory
	await wait_until(func() -> bool: return pack.has("crafted_forge_red_jerkin") and not _panel.is_working(),
			TIMEOUT, "the judgement")
	assert_string_contains(_fake.received[0].system_prompt, "\"tints\"", "the AI is asked for the colours")
	var jerkin := _player.inventory.get_item("crafted_forge_red_jerkin")
	assert_not_null(jerkin, "the jerkin is in the pack")
	assert_eq(_tints_html(jerkin.gear_tints()), JERKIN_TINTS, "in the colours proposed")
	_assert_icon_tints(_panel.get_result_slot().get_icon(), JERKIN_TINTS, "the bench's result")
	await _shot("workbench")
	_panel.close()

	# Its icon in the pack.
	await _send_action(&"inventory")
	assert_true(_inventory.is_open())
	var index := _pack_index(jerkin.id)
	_inventory.select(index)
	_assert_icon_tints(_inventory.get_slot_icon(index), JERKIN_TINTS, "the pack's icon")
	assert_eq(_inventory.get_action_button().text, "EQUIP")
	assert_false(_inventory.get_action_button().disabled, "a jerkin can be worn")
	assert_string_contains(_inventory.get_tooltip().get_text(), "Tier 2 · Worn on the body")
	var worn_slots := _inventory.get_worn_slots()
	assert_eq(worn_slots.keys(), ["chest", "head", "weapon", "off_hand", "under_top", "under_bottom"], "six worn slots")
	for slot_name: String in worn_slots:
		assert_true(worn_slots[slot_name].is_empty(), "%s: nothing worn yet" % slot_name)
		assert_true(worn_slots[slot_name].large, "%s: a large slot" % slot_name)
	await _shot("pack")

	# Double-click the jerkin; Equip the helmet and the sword.
	await _double_click(_inventory.get_slots()[index])
	assert_eq(_worn_ids(), {"chest": jerkin.id}, "the double-click wears it")
	assert_false(_player.inventory.has(jerkin.id), "out of the pack")
	_inventory.select(_pack_index("open_helmet"))
	_inventory.get_action_button().pressed.emit()
	_inventory.select(_pack_index("iron_sword"))
	_inventory.get_action_button().pressed.emit()
	assert_eq(_worn_ids(), {"chest": jerkin.id, "head": "open_helmet", "weapon": "iron_sword"})
	assert_true(_player.inventory.is_empty(), "everything is worn")
	worn_slots = _inventory.get_worn_slots()
	assert_false(worn_slots.chest.is_empty(), "the chest slot shows the jerkin")
	_assert_icon_tints(worn_slots.chest.get_icon(), JERKIN_TINTS, "the worn slot's icon")
	_inventory.select_worn("chest")
	assert_eq(_inventory.get_tooltip().get_target(), worn_slots.chest, "a worn slot has its card")
	assert_string_contains(_inventory.get_tooltip().get_text(), "Forge-red jerkin")
	assert_eq(_inventory.get_action_button().text, "UNEQUIP")

	# The model wears them at once, in their colours.
	var model := _player.get_model()
	assert_eq(_model_pieces(), {"chest": "leather_jerkin", "head": "open_helmet", "weapon": "sword"})
	assert_eq(_tints_html(CharacterGear.get_tints(model, "chest")), JERKIN_TINTS, "the jerkin in its colours")
	assert_eq(CharacterGear.get_tints(model, "head"), Item.from_data(_world(), "open_helmet").gear_tints())
	var zones := CharacterGear.hidden_zones(model)
	for zone in ["torso", "shoulders", "ears"]:
		assert_has(zones, zone, "%s hidden under the gear" % zone)
	assert_true(CharacterGear.hides(model, "hair"), "the helmet hides the hair")
	assert_false(CharacterGear.hides(model, "face"), "but not the face")
	# None of it is built into the world's light, the sword included (#253).
	for mesh: MeshInstance3D in _player.find_children("*", "MeshInstance3D", true, false):
		assert_eq(mesh.gi_mode, GeometryInstance3D.GI_MODE_DYNAMIC, "%s moves" % _player.get_path_to(mesh))
	await _shot("worn")

	_inventory.close()
	await wait_process_frames(2)
	_frame_player()
	await _shot("village")

	# Standing in the village, the hand closes round the sword and carries
	# it pointing down, clear of the body (#56).
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	assert_not_null(skeleton.get_node_or_null(CharacterGear.HOLD_NODE), "the hand holds the sword")
	assert_eq(_player.current_animation, &"idle")
	var hits: Dictionary = await GearClipping.weapon_through(model, PackedStringArray(["hands"]))
	assert_eq(hits, {}, "the sword is clear of the body")
	assert_lt(GearClipping.last_weapon_axis.y, -0.5, "carried pointing down")
	assert_gt(GearClipping.last_weapon_axis.z, 0.3, "and forwards")

	# A full helm swaps with the helmet.
	_add("full_helm")
	assert_true(_player.equip("full_helm"))
	assert_eq(_worn_ids().head, "full_helm")
	assert_eq(_player.inventory.count_of("open_helmet"), 1, "the helmet is back in the pack")
	assert_eq(_model_pieces().head, "full_helm")
	assert_true(CharacterGear.hides(model, "face"), "the full helm hides the face")

	# Unequip with a full pack is refused, with a toast.
	var fillers := ["flint", "oak_branch", "river_reed", "river_clay", "dried_herbs", "copper_pipe", "brass_cog",
			"glowcap", "glowmoss", "owl_feather", "ember_shard", "spirit_amber", "bread", "ale", "horseshoe",
			"healing_salve", "spirit_charm", "glowcap_stew", "felt_cap", "smiths_hammer", "iron_breastplate",
			"leather_jerkin", "spider_silk", "iron_ingot"]
	for id in fillers:
		if _player.inventory.used_slots() < _player.inventory.max_slots:
			_add(id)
	assert_eq(_player.inventory.used_slots(), _player.inventory.max_slots, "the pack is full")
	assert_true(_inventory.open())
	_inventory.select_worn("chest")
	_inventory.get_action_button().pressed.emit()
	assert_eq(_worn_ids().chest, jerkin.id, "the jerkin stays on")
	assert_eq(_player.hud.last_toast(), {"eyebrow": "Pack full", "title": "Forge-red jerkin",
			"body": "Your pack is full: make room to take off the Forge-red jerkin."})
	assert_eq(_model_pieces().chest, "leather_jerkin", "and on the model")
	_inventory.close()


func test_a_new_look_keeps_the_gear_on() -> void:
	_add("iron_breastplate")
	_add("felt_cap")
	assert_true(_player.equip("iron_breastplate"))
	assert_true(_player.equip("felt_cap"))
	var old_model := _player.get_model()
	assert_true(_player.set_appearance(CharacterAppearance.preset("dwarf")))
	await wait_process_frames(1)
	assert_ne(_player.get_model(), old_model, "a new model")
	assert_eq(_model_pieces(), {"chest": "iron_breastplate", "head": "cap"}, "wearing the same gear")
	assert_true(CharacterAppearance.is_baked(_player.get_model()))


## #507: both hands full, through the pack's own window, and the light on its key.
func test_a_lantern_and_a_sword_are_equipped_in_the_pack_and_the_key_lights_it() -> void:
	_add("brass_lantern")
	_add("iron_sword")
	await _send_action(&"inventory")
	for id: String in ["brass_lantern", "iron_sword"]:
		_inventory.select(_pack_index(id))
		assert_eq(_inventory.get_action_button().text, "EQUIP")
		if id == "brass_lantern":
			assert_string_contains(_inventory.get_tooltip().get_text(), "T lights it and puts it out")
		_inventory.get_action_button().pressed.emit()
	assert_eq(_worn_ids(), {"weapon": "iron_sword", "off_hand": "brass_lantern"})
	assert_eq(_model_pieces(), {"weapon": "sword", "off_hand": "lantern"}, "and in both hands")
	assert_eq(_inventory.get_worn_slots().off_hand.accessibility_name, "Left hand: Brass lantern")
	await _shot("lantern_slots")
	await _send_action(&"lantern")
	assert_false(_player.lantern_lit, "not while the pack is open")
	_inventory.close()
	await _send_action(&"lantern")
	assert_true(_player.lantern_lit)
	await wait_seconds(0.5)
	assert_eq(CharacterGear.lantern_of(_player.get_model()).get_lit(), 1.0)
	_inventory.open()
	_inventory.select_worn("off_hand")
	_inventory.get_action_button().pressed.emit()
	assert_eq(_worn_ids(), {"weapon": "iron_sword"}, "taken off again")
	assert_eq(_player.inventory.count_of("brass_lantern"), 1)


func test_the_equipment_survives_a_save_and_a_load() -> void:
	var jerkin := Item.from_data(_world(), "leather_jerkin")
	jerkin.id = "crafted_forge_red_jerkin"
	jerkin.tint = Color.html(JERKIN_TINTS.primary)
	jerkin.tints = {"secondary": Color.html(JERKIN_TINTS.secondary), "trim": Color.html(JERKIN_TINTS.trim)}
	_player.inventory.add(jerkin, 1, false)
	_add("iron_sword")
	_add("bread")
	assert_true(_player.equip(jerkin.id))
	assert_true(_player.equip("iron_sword"))
	assert_eq(_saves.save_game(), OK)
	var saved: Dictionary = _saves.read_slot()
	assert_eq(saved.world.equipment.slots.chest.tints, JERKIN_TINTS, "the save holds the jerkin's colours")
	assert_eq(saved.world.equipment.slots.weapon.id, "iron_sword")

	_player.equipment.clear()
	_player.inventory.clear()
	assert_eq(_model_pieces(), {}, "nothing worn")
	assert_eq(_saves.load_game(), OK)
	assert_eq(_worn_ids(), {"chest": jerkin.id, "weapon": "iron_sword"}, "worn again after the load")
	assert_eq(_tints_html(_player.equipment.get_item("chest").gear_tints()), JERKIN_TINTS)
	assert_eq(_model_pieces(), {"chest": "leather_jerkin", "weapon": "sword"}, "and on the model")
	assert_eq(_tints_html(CharacterGear.get_tints(_player.get_model(), "chest")), JERKIN_TINTS)
	assert_eq(_player.inventory.count_of("bread"), 1, "the pack as it was")


func test_a_save_from_before_equipment_still_loads() -> void:
	_add("bread", 2)
	var data: Dictionary = _saves.collect()
	data.world.erase("equipment")
	assert_eq(_saves.write_slot(data), OK)
	_player.inventory.clear()
	assert_eq(_saves.load_game(), OK, "it loads")
	assert_eq(_player.inventory.count_of("bread"), 2, "with the pack")
	assert_true(_player.equipment.is_empty(), "and nothing worn")
	assert_eq(_model_pieces(), {})


func test_the_underwear_comes_off_and_goes_on_again_in_the_inventory() -> void:
	_player.equipment.load_dict({})
	assert_eq(_worn_ids(), Equipment.UNDERWEAR, "a new character starts with the plain set on")
	assert_eq(_model_pieces(), CharacterGear.UNDERWEAR, "and shows it")
	await _send_action(&"inventory")
	assert_true(_inventory.is_open())
	assert_eq(_inventory.get_worn_slots().under_top.accessibility_name, "Underwear, top: Linen chest band")
	await _shot("underwear_slots")
	for slot: String in Equipment.UNDERWEAR:
		_inventory.select_worn(slot)
		assert_string_contains(_inventory.get_tooltip().get_text(), Equipment.WORN_TEXT[slot])
		assert_eq(_inventory.get_action_button().text, "UNEQUIP")
		_inventory.get_action_button().pressed.emit()
		assert_eq(_player.inventory.count_of(Equipment.UNDERWEAR[slot]), 1, "%s: off, in the pack" % slot)
	assert_eq(_worn_ids(), {})
	assert_eq(_model_pieces(), {}, "the model without it")
	assert_eq(_saves.save_game(), OK)
	_player.equipment.load_dict({})
	assert_eq(_saves.load_game(), OK)
	assert_eq(_worn_ids(), {}, "what was off is off after a load")

	for slot: String in Equipment.UNDERWEAR:
		_inventory.select(_pack_index(Equipment.UNDERWEAR[slot]))
		assert_eq(_inventory.get_action_button().text, "EQUIP")
		_inventory.get_action_button().pressed.emit()
	assert_eq(_worn_ids(), Equipment.UNDERWEAR, "on again")
	assert_eq(_model_pieces(), CharacterGear.UNDERWEAR)
	assert_true(_player.inventory.is_empty())
	_inventory.close()
	assert_eq(_saves.save_game(), OK)
	_player.equipment.clear()
	assert_eq(_saves.load_game(), OK)
	assert_eq(_worn_ids(), Equipment.UNDERWEAR, "what was on is on after a load")


func test_a_save_from_before_there_was_underwear_opens_with_the_plain_set_on() -> void:
	_add("leather_jerkin")
	assert_true(_player.equip("leather_jerkin"))
	var data: Dictionary = _saves.collect()
	for slot: String in Equipment.UNDERWEAR:
		data.world.equipment.slots.erase(slot)
	assert_eq(_saves.write_slot(data), OK)
	_player.equipment.clear()
	assert_eq(_saves.load_game(), OK)
	assert_eq(_worn_ids(), {"chest": "leather_jerkin"}.merged(Equipment.UNDERWEAR))
	assert_eq(_model_pieces(), {"chest": "leather_jerkin"}.merged(CharacterGear.UNDERWEAR))


## A camera a few metres in front of the player, a little to the side.
func _frame_player() -> void:
	if _camera == null or not is_instance_valid(_camera):
		_camera = Camera3D.new()
		_camera.fov = 40.0
		_village.add_child(_camera)
	var facing := _player.get_facing().rotated(Vector3.UP, deg_to_rad(40.0))
	var target := _player.global_position + Vector3.UP * 1.0
	_camera.global_position = _player.global_position + facing * 2.8 + Vector3.UP * 1.3
	_camera.look_at(target)
	_camera.current = true


func _shot(file: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var gut_layers := get_tree().root.find_children("GutLayer", "CanvasLayer", true, false)
	for layer: CanvasLayer in gut_layers:
		layer.visible = false
	await wait_process_frames(6)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	var path := "user://screenshots/equipment_%s.png" % file
	get_viewport().get_texture().get_image().save_png(path)
	for layer: CanvasLayer in gut_layers:
		layer.visible = true
	gut.p("screenshot: %s" % ProjectSettings.globalize_path(path))
