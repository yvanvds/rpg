extends GutTest
## End-to-end: items in the village (scenes/world/village.tscn;
## docs/DESIGN.md, "Items").
##
## - The material pickups stand on the ground where the player can walk.
## - The player walks (camera yaw and the move actions, real physics) to
##   pickups at the forest edge and gathers them with the interact action;
##   the inventory action (I) opens the inventory screen, which shows them
##   stacked, with tinted icons and tooltips. Gathered pickups grow back the
##   next in-game day.
## - The pack and the gathered pickups are saved and loaded (to a test-only
##   folder).
## - An NPC's give_item (FakeAiProvider) for something she carries moves it
##   into the player's pack; for something she lacks, or more than she has,
##   or into a full pack, it is rejected with a reason. So is the gear she
##   wears (#41), and Brannoc's hammer (#69): worn gear is not in the NPC's
##   inventory.
##
## The GameClock is held at 08:00 (nobody at the forest edge; Marta at the
## tavern). Runs at twice the game speed, to keep the walks short.

const SCENE := preload("res://scenes/world/village.tscn")
const TEST_ROOT := "user://test_saves/items_village"
const TIME_SCALE := 2.0
const TIMEOUT := 30.0
const WAYPOINT_REACH := 0.8
## How close the walk brings the player to a pickup, in metres.
const PICKUP_REACH := 1.2

var _village: Village
var _player: Player
var _spawner: NpcSpawner
var _conversation: Conversation
var _fake: FakeAiProvider
var _clock: Node
var _saves: Node
var _saved := {}


func before_all() -> void:
	_clock = get_tree().root.get_node("GameClock")
	_saves = get_tree().root.get_node("SaveSystem")
	_saved = {"paused": _clock.paused, "hour": _clock.hour, "day": _clock.day, "root": _saves.root_dir}
	_saves.root_dir = TEST_ROOT
	_clock.paused = true
	_clock.day = 1
	_clock.set_time(8.0)
	_village = SCENE.instantiate()
	_player = _village.get_node("%Player")
	_player.capture_mouse = false
	add_child(_village)
	_spawner = _village.get_node("Npcs")
	_conversation = _village.conversation
	_fake = FakeAiProvider.new()
	add_child(_fake)
	_conversation.provider = _fake
	await UnwatchedWaits.navigation(self, _village, TIMEOUT)
	Engine.time_scale = TIME_SCALE


func after_all() -> void:
	Engine.time_scale = 1.0
	Input.action_release(&"move_forward")
	_conversation.close()
	_village.inventory_screen.close()
	_village.free()
	_fake.free()
	_saves.delete_slot()
	_saves.new_game()
	_saves.root_dir = _saved.root
	_clock.day = _saved.day
	_clock.set_time(_saved.hour)
	_clock.paused = _saved.paused


func before_each() -> void:
	_conversation.close()
	_village.inventory_screen.close()
	_fake.replies.clear()
	_player.inventory.clear()
	_player.inventory.max_slots = _player.inventory_slots
	_clock.day = 1
	_clock.set_time(8.0)
	_village.load_pickups({})


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _pickup(node_name: String) -> MaterialPickup:
	return _village.get_node("Mossbrook/Pickups/" + node_name) as MaterialPickup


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


## Walks the player along a navigation path until within [param reach] of
## [param target], steering with the camera and holding forward, then turns
## to face it. Returns whether it got there.
func _walk_to(target: Vector3, reach := PICKUP_REACH) -> bool:
	var map := _village.get_navigation_map()
	var path := NavigationServer3D.map_get_path(map, _player.global_position,
			NavigationServer3D.map_get_closest_point(map, target), true)
	if path.is_empty():
		return false
	var frames_left := int(20.0 * Engine.physics_ticks_per_second / TIME_SCALE)
	var index := 1
	Input.action_press(&"move_forward")
	while frames_left > 0 and _flat(target - _player.global_position).length() > reach:
		var aim := path[index] if index < path.size() else target
		var to_point := _flat(aim - _player.global_position)
		if to_point.length() < WAYPOINT_REACH and index < path.size():
			index += 1
			continue
		_player.look_toward(to_point.normalized())
		await wait_physics_frames(1)
		frames_left -= 1
	Input.action_release(&"move_forward")
	await wait_physics_frames(15)
	_player.look_toward(_flat(target - _player.global_position).normalized())
	await wait_physics_frames(2)
	return _flat(target - _player.global_position).length() <= reach + 0.5


## Puts the player 1.5 m in front of [param npc], facing it, and opens the
## conversation.
func _open_with(npc: Npc) -> void:
	var offset := Vector3(0.0, 0.0, 1.5)
	_player.global_position = npc.global_position + offset + Vector3.UP * 0.5
	_player.velocity = Vector3.ZERO
	_player.look_toward(-offset.normalized())
	await wait_physics_frames(3)
	assert_true(_conversation.open(npc, _player), "the conversation opens")


## Sends [param text] with the fake's reply proposing [param actions], and
## returns the turn.
func _say(text: String, speech: String, actions: Array) -> NpcTurnResult:
	_fake.replies.append({"text": JSON.stringify({"speech": speech, "mood": "neutral", "actions": actions}),
			"delay_sec": 0.2})
	watch_signals(_conversation)
	_conversation.send_message(text)
	await wait_for_signal(_conversation.turn_finished, TIMEOUT, "the NPC answers")
	return get_signal_parameters(_conversation, "turn_finished")[0]


func test_every_pickup_stands_on_the_ground_where_the_player_can_walk() -> void:
	var pickups := _village.get_pickups()
	assert_between(pickups.size(), 15, 25, "15 to 25 pickups")
	var terrain: Terrain = _village.get_node("Mossbrook/Terrain")
	var map := _village.get_navigation_map()
	var start := NavigationServer3D.map_get_closest_point(map, _village.player_spawn.global_position)
	var materials := {}
	for pickup in pickups:
		assert_not_null(pickup.item, "%s's material is known" % pickup.name)
		if pickup.item == null:
			continue
		materials[pickup.material_id] = true
		assert_eq(pickup.item.kind, Item.KIND_MATERIAL, "%s holds a material" % pickup.name)
		var at := pickup.global_position
		assert_almost_eq(at.y, terrain.get_height(at.x, at.z), 0.05, "%s is on the ground" % pickup.name)
		var nearest := NavigationServer3D.map_get_closest_point(map, at)
		assert_lt(_flat(nearest - at).length(), 1.0, "%s is by the navigation mesh" % pickup.name)
		var path := NavigationServer3D.map_get_path(map, start, nearest, true)
		assert_false(path.is_empty(), "%s: a path from the entrance" % pickup.name)
		if not path.is_empty():
			assert_lt(path[path.size() - 1].distance_to(nearest), 0.5, "%s can be reached from the entrance" % pickup.name)
		assert_true(pickup.enabled and pickup.visible, "%s is there to pick up" % pickup.name)
		assert_not_null(pickup.get_node_or_null("ItemModel"), "%s shows its model" % pickup.name)
	assert_gt(materials.size(), 6, "several materials to gather")


func test_walk_gather_and_see_them_in_the_inventory() -> void:
	# Start at the forest edge (the walk test covers getting there).
	var edge := _village.get_place_position("forest_edge")
	_player.global_position = edge + Vector3.UP * 0.5
	_player.velocity = Vector3.ZERO
	await wait_physics_frames(3)

	for node_name in ["OwlFeatherCampfire", "GlowcapStones3", "GlowcapStones1", "GlowcapStones2"]:
		var pickup := _pickup(node_name)
		assert_true(await _walk_to(pickup.global_position), "walked to %s" % node_name)
		assert_eq(_player.current_interactable, pickup, "%s is offered" % node_name)
		assert_eq(_player.get_prompt(), {"key": "E", "verb": "Gather", "name": pickup.item.display_name})
		var toasts := _player.hud.toasts.get_toasts().size()
		await _send_action(&"interact")
		assert_eq(_player.hud.last_toast(), {"eyebrow": Hud.ITEM_ACQUIRED, "title": pickup.item.display_name, "body": ""})
		assert_eq(_player.hud.toasts.get_toasts().size(), mini(toasts + 1, BvToasts.MAX_VISIBLE), "one toast")
		assert_false(pickup.visible, "%s is gone" % node_name)
		assert_false(pickup.enabled, "%s is no longer offered" % node_name)
		assert_eq(pickup.taken_day, 1)

	var pack := _player.inventory
	assert_eq(pack.count_of("glowcap"), 3)
	assert_eq(pack.count_of("owl_feather"), 1)
	assert_eq(pack.used_slots(), 2, "the glowcaps stack in one slot")

	var screen := _village.inventory_screen
	await _send_action(&"inventory")
	assert_true(screen.is_open(), "I opens the inventory")
	assert_false(_player.controls_enabled, "the player stands still while it is open")
	assert_eq(screen.get_bv_window().get_footer_note().text, "2 / 24")
	assert_eq(screen.get_slots().size(), 24, "every slot shows, empty ones too")
	var feather_icon := screen.get_slot_icon(0)
	assert_eq(feather_icon.texture.resource_path, "res://assets/mossbrook_items/icons/feather.png")
	var glowcap_icon := screen.get_slot_icon(1)
	assert_eq(glowcap_icon.texture.resource_path, "res://assets/mossbrook_items/icons/mushroom.png")
	assert_eq((glowcap_icon.material as ShaderMaterial).get_shader_parameter(&"tint"),
			Item.from_data(get_tree().root.get_node("WorldData"), "glowcap").tint, "the icon is tinted")
	assert_eq(screen.get_slots()[1].get_count_label().text, "3")
	assert_null(screen.get_slot_icon(2), "the third slot is empty")
	screen.select(1)
	var tooltip := screen.get_tooltip().get_text()
	assert_string_contains(tooltip, "Glowcap")
	assert_string_contains(tooltip, "Material · Uncommon")
	assert_string_contains(tooltip, "Tier 2 · luminous, alchemical")
	assert_string_contains(tooltip, "glows faintly")
	assert_string_contains(tooltip, "standing stones")
	await _send_action(&"inventory")
	assert_false(screen.is_open(), "I closes it again")
	assert_true(_player.controls_enabled)
	await _send_action(&"inventory")
	await _send_action(&"ui_cancel")
	assert_false(screen.is_open(), "Esc closes it too")


func test_a_full_pack_leaves_the_pickup_where_it_is() -> void:
	_player.inventory.max_slots = 1
	_player.inventory.add(Item.from_data(get_tree().root.get_node("WorldData"), "flint"))
	var pickup := _pickup("GlowmossClearing")
	pickup.interact(_player)
	assert_eq(_player.hud.last_toast(), {"eyebrow": MaterialPickup.PACK_FULL_EYEBROW, "title": "Glowmoss",
			"body": MaterialPickup.PACK_FULL_BODY})
	assert_true(pickup.visible and pickup.enabled, "it stays")
	assert_eq(_player.inventory.count_of("glowmoss"), 0)


func test_gathered_pickups_grow_back_the_next_day() -> void:
	var pickup := _pickup("OakBranchMill")
	pickup.interact(_player)
	assert_eq(_player.inventory.count_of("oak_branch"), 2, "an oak branch pickup gives two")
	assert_false(pickup.visible)
	_clock.set_time(23.5)
	_clock.advance(60.0)  # One in-game hour later: past midnight.
	assert_eq(_clock.day, 2)
	assert_true(pickup.visible and pickup.enabled, "it grew back at the start of the next day")
	assert_eq(pickup.taken_day, 0)


func test_the_pack_and_the_gathered_pickups_are_saved_and_loaded() -> void:
	_saves.delete_slot()
	_saves.new_game()
	_pickup("RiverReedNorth").interact(_player)
	_pickup("EmberShardStakes").interact(_player)
	var expected_pack := _player.inventory.to_dict()
	assert_eq(_saves.save_game(), OK)
	var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_saves.slot_path().path_join("world.json")))
	assert_eq(world.pickups.size(), 2, "two pickups gathered")
	assert_eq(world.pickups.get("Mossbrook/Pickups/RiverReedNorth"), 1.0, "on day 1")
	assert_eq(world.pickups.get("Mossbrook/Pickups/EmberShardStakes"), 1.0)
	assert_eq(world.inventory.stacks.size(), 2)
	assert_eq(world.npcs.marta.inventory.stacks.size(), 3, "the NPCs' inventories are saved too")

	_player.inventory.clear()
	_village.load_pickups({})
	assert_true(_pickup("RiverReedNorth").visible)
	assert_eq(_saves.load_game(), OK)
	assert_eq(_player.inventory.to_dict(), expected_pack, "the pack comes back exactly")
	assert_false(_pickup("RiverReedNorth").visible, "a gathered pickup stays gathered")
	assert_false(_pickup("EmberShardStakes").enabled)
	assert_true(_pickup("RiverReedSouth").visible, "the others are still there")
	_saves.delete_slot()
	_saves.new_game()


func test_an_npc_gives_the_player_an_item_she_has() -> void:
	var marta := _spawner.get_npc("marta")
	var bread_before := marta.inventory.count_of("bread")
	await _open_with(marta)
	var turn := await _say("Could you spare some bread?", "Here, take two loaves.",
			[{"type": "give_item", "item_id": "bread", "count": 2}])
	assert_eq(turn.accepted, [{"type": "give_item", "item_id": "bread", "count": 2.0}])
	assert_eq(turn.rejected, [])
	assert_eq(_player.inventory.count_of("bread"), 2, "the bread is in the player's pack")
	assert_eq(marta.inventory.count_of("bread"), bread_before - 2, "and no longer Marta's")
	assert_eq(_player.inventory.get_item("bread").display_name, "Bread")
	assert_string_contains(_conversation.get_transcript_text(), "Marta Hollyhock gives you 2 × Bread.")

	# Her next prompt knows what she has left.
	await _say("Thank you!", "You're welcome.", [])
	var prompt: String = _fake.received[-1].system_prompt
	assert_string_contains(prompt, "bread: Bread x%d" % (bread_before - 2))
	_conversation.close()
	marta.inventory.add(_player.inventory.get_item("bread"), 2)


func test_an_item_she_lacks_is_rejected_with_a_reason() -> void:
	var marta := _spawner.get_npc("marta")
	var bread_before := marta.inventory.count_of("bread")
	await _open_with(marta)
	var turn := await _say("Give me an ember shard and fifty loaves.", "Here you are!", [
		{"type": "give_item", "item_id": "ember_shard"},
		{"type": "give_item", "item_id": "bread", "count": 50},
	])
	assert_eq(turn.accepted, [])
	assert_eq(turn.rejected, [
		{"action": {"type": "give_item", "item_id": "ember_shard"},
				"reason": "Marta Hollyhock has no \"ember_shard\""},
		{"action": {"type": "give_item", "item_id": "bread", "count": 50.0},
				"reason": "Marta Hollyhock has only %d \"bread\", not 50" % bread_before},
	])
	assert_true(_player.inventory.is_empty(), "the player got nothing")
	assert_eq(marta.inventory.count_of("bread"), bread_before, "Marta kept her bread")
	assert_false(_conversation.get_transcript_text().contains("gives you"))
	_conversation.close()


func test_worn_gear_cannot_be_given() -> void:
	var marta := _spawner.get_npc("marta")
	assert_eq(marta.equipment.get_item("head").id, "red_headscarf", "Marta wears her headscarf")
	await _open_with(marta)
	var turn := await _say("May I have your headscarf?", "Take it, dearie.",
			[{"type": "give_item", "item_id": "red_headscarf"}])
	assert_eq(turn.accepted, [])
	assert_eq(turn.rejected, [{"action": {"type": "give_item", "item_id": "red_headscarf"},
			"reason": "Marta Hollyhock has no \"red_headscarf\""}])
	assert_eq(_player.inventory.count_of("red_headscarf"), 0, "the player got nothing")
	assert_eq(marta.equipment.get_item("head").id, "red_headscarf", "she still wears it")
	assert_eq(CharacterGear.worn(marta.get_node("Visual/Model")).get("head"), GearPiece.find("headscarf"))
	_conversation.close()
	# Nor can Brannoc give the hammer in his hand (#69).
	var brannoc := _spawner.get_npc("brannoc")
	assert_eq(brannoc.equipment.get_item("weapon").id, "smiths_hammer", "Brannoc holds his hammer")
	await _open_with(brannoc)
	turn = await _say("Lend me that hammer.", "Here, take it.", [{"type": "give_item", "item_id": "smiths_hammer"}])
	assert_eq(turn.accepted, [])
	assert_eq(turn.rejected, [{"action": {"type": "give_item", "item_id": "smiths_hammer"},
			"reason": "Brannoc Ironvein has no \"smiths_hammer\""}])
	assert_eq(_player.inventory.count_of("smiths_hammer"), 0, "the player got nothing")
	assert_eq(brannoc.equipment.get_item("weapon").id, "smiths_hammer", "he still holds it")
	assert_eq(CharacterGear.worn(brannoc.get_node("Visual/Model")).get("weapon"), GearPiece.find("hammer"))
	_conversation.close()


func test_a_gift_into_a_full_pack_is_rejected() -> void:
	var marta := _spawner.get_npc("marta")
	_player.inventory.max_slots = 1
	_player.inventory.add(Item.from_data(get_tree().root.get_node("WorldData"), "flint"))
	await _open_with(marta)
	var turn := await _say("Some ale?", "Here.", [{"type": "give_item", "item_id": "ale"}])
	assert_eq(turn.rejected, [{"action": {"type": "give_item", "item_id": "ale"},
			"reason": "the player's pack is full"}])
	assert_eq(_player.inventory.count_of("ale"), 0)
	_conversation.close()
