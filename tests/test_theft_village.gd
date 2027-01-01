extends GutTest
## End-to-end: theft in the village (scenes/world/village.tscn). The player
## takes things from Brannoc's rack by the smithy and Marta's shelf by the
## tavern with the interact action, and talks to the NPCs through the
## Conversation UI with a FakeAiProvider, which answers by what the prompt says.
##
## The GameClock is held, the NPCs stand where each test puts them, and saves go
## to a test-only folder.

const SCENE := preload("res://scenes/world/village.tscn")
const TEST_ROOT := "user://test_saves/theft_village"
const TIMEOUT := 30.0
const IDS: Array[String] = ["brannoc", "elowen", "fizzwick", "marta"]
const THIEF := "Put back what you took, thief."
const ASKS := "Someone robbed me. Seen anything?"
const CALM := "Morning."

var _saves: Node
var _clock: Node
var _saved := {}
var _fake: FakeAiProvider
var _village: Village
var _player: Player


func before_all() -> void:
	_saves = get_tree().root.get_node("SaveSystem")
	_clock = get_tree().root.get_node("GameClock")
	_saved = {"root": _saves.root_dir, "paused": _clock.paused, "hour": _clock.hour, "day": _clock.day}
	_saves.root_dir = TEST_ROOT
	_clock.paused = true
	_fake = FakeAiProvider.new()
	_fake.responder = func(job: AiJob) -> Dictionary:
		if job.schema == NpcHearsay.SCHEMA:
			return {"text": JSON.stringify({"telling": "Brannoc was robbed, they say."})}
		var speech := CALM
		if job.system_prompt.contains("You were robbed at"):
			speech = THIEF if job.system_prompt.contains("The player you are talking to did it.") else ASKS
		return {"text": JSON.stringify({"speech": speech, "mood": "neutral", "actions": []})}
	add_child(_fake)
	await _start_village()


func after_all() -> void:
	_village.free()
	_fake.free()
	_saves.delete_slot()
	_saves.end_session()
	_saves.new_game()
	_saves.root_dir = _saved.root
	_clock.day = _saved.day
	_clock.set_time(_saved.hour)
	_clock.paused = _saved.paused


func before_each() -> void:
	_village.conversation.close()
	_village.load_goods({})
	_village.events.load_dict({})
	_player.inventory.clear()
	_player.equipment.clear()
	_fake.received.clear()
	_set_clock(1, 10.0)
	for id in IDS:
		_send_away(id)
		_npc(id).memory.clear()


func _start_village() -> void:
	_village = SCENE.instantiate()
	_player = _village.player if _village.player != null else _village.get_node("%Player")
	_player.capture_mouse = false
	add_child(_village)
	_village.conversation.provider = _fake
	for id in IDS:
		_npc(id).set_physics_process(false)
	await UnwatchedWaits.navigation(self, _village, TIMEOUT)


func _set_clock(day: int, hour: float) -> void:
	_clock.day = day
	_clock.set_time(hour)


func _npc(id: String) -> Npc:
	return _village.npc_spawner.get_npc(id)


func _goods(path: String) -> OwnedGoods:
	return _village.get_node("Mossbrook/Props/" + path)


func _ground(x: float, z: float) -> Vector3:
	var terrain: Terrain = _village.get_node("Mossbrook/Terrain")
	return Vector3(x, terrain.get_height(x, z), z)


## Puts the NPC [param id] at [param x], [param z], on the ground.
func _place(id: String, x: float, z: float) -> void:
	_npc(id).global_position = _ground(x, z)


## Somewhere in the south, out of sight and earshot of the village.
func _send_away(id: String) -> void:
	_place(id, -8.0 + 4.0 * IDS.find(id), 120.0)


## Where the player stands to take [param goods].
func _front_of(goods: OwnedGoods) -> Vector3:
	var rack: Node3D = goods.get_parent()
	return goods.global_position + rack.global_basis.z * 1.1


## Stands the player in front of [param goods] and takes them with the
## interact action.
func _take(goods: OwnedGoods) -> void:
	var at := _front_of(goods)
	_player.global_position = _ground(at.x, at.z) + Vector3.UP * 0.05
	_player.velocity = Vector3.ZERO
	_player.look_toward(goods.global_position - at)
	await wait_physics_frames(3)
	assert_eq(_player.current_interactable, goods, "%s is offered" % goods.name)
	var event := InputEventAction.new()
	event.action = &"interact"
	event.pressed = true
	Input.parse_input_event(event)
	await wait_process_frames(2)
	event = InputEventAction.new()
	event.action = &"interact"
	Input.parse_input_event(event)
	await wait_process_frames(1)


## Talks to the NPC [param id]. Returns what it says; its prompt is the last
## one received.
func _talk(id: String) -> String:
	var npc := _npc(id)
	_player.global_position = npc.global_position + Vector3(0.0, 0.05, 1.5)
	_player.velocity = Vector3.ZERO
	await wait_physics_frames(2)
	assert_true(_village.conversation.open(npc, _player))
	var reply := UnwatchedWaits.record_next(_village.conversation.turn_finished)
	_village.conversation.send_message("Good day.")
	var args: Variant = await UnwatchedWaits.next_emit(self, reply, TIMEOUT, "the reply")
	_village.conversation.close()
	return args[0].speech if args != null else ""


func _prompt() -> String:
	return _fake.received[-1].system_prompt


func test_the_goods_lie_on_their_racks_where_the_player_can_take_them() -> void:
	var all := OwnedGoods.all(_village)
	assert_eq(all.size(), 6)
	var map := _village.get_navigation_map()
	for goods in all:
		assert_eq(goods.item.owner, goods.owner_id)
		assert_not_null(goods.get_node_or_null("ItemModel"), "%s shows its model" % goods.name)
		assert_almost_eq(goods.global_position.y - goods.get_parent().global_position.y, 0.9, 0.01)
		var shelf := (goods.get_parent().find_child("*_LOD0", true, false) as MeshInstance3D).mesh.generate_triangle_mesh()
		var over := shelf.intersect_ray(goods.position + Vector3.UP * 0.1, Vector3.DOWN)
		assert_almost_eq(over.position.y if over else -1.0, goods.position.y, 0.012, "a board is right under %s" % goods.name)
		var front := _front_of(goods)
		var nearest := NavigationServer3D.map_get_closest_point(map, front)
		assert_lt(Vector2(nearest.x - front.x, nearest.z - front.z).length(), 0.5, "%s can be reached" % goods.name)
	assert_eq([_village.nearest_place(_goods("SmithyRack/IronSword").global_position),
			_village.nearest_place(_goods("TavernShelf/Bread").global_position)], ["smithy", "tavern"])
	var sword := _goods("SmithyRack/IronSword")
	assert_eq([sword.get_prompt_verb(), sword.get_prompt_name()], ["Take", "Iron sword (Brannoc Ironvein's)"])


func test_who_perceives_a_theft_by_day_knows_as_much_as_it_could_see() -> void:
	_place("brannoc", 12.0, -5.0)  # In the open, 6 m off.
	_place("elowen", -8.0, -10.0)  # Across the square, 26 m off.
	_place("marta", 26.6, -5.5)  # Behind the smithy, 8 m off.
	await _take(_goods("SmithyRack/IronSword"))
	assert_eq(_village.events.events.size(), 1)
	var event := _village.events.events[0]
	assert_eq([event.kind, event.actor, event.target, event.place], ["theft", "player", "brannoc", "smithy"])
	assert_true(WorldEvents.knows_who(event, "brannoc"), "in clear view")
	assert_true(event.known.elowen.has("looks_at"), "from afar")
	assert_false(WorldEvents.knows_who(event, "elowen"))
	assert_eq(event.known.marta.how, WorldEvents.HEARD, "through the wall")
	assert_false(event.known.has("fizzwick"), "out of range")
	assert_eq(NpcNews.prompt_text("elowen", _village.events, {}), ("- day 1, first-hand: Brannoc Ironvein was robbed "
			+ "at Brannoc's smithy. Taken: Iron sword x1. You do not know who did it. Whoever did it was seen: %s [event_1]")
			% _village.witnesses.player_looks())
	assert_string_contains(NpcNews.prompt_text("marta", _village.events, {}),
			"You heard something going on at Brannoc's smithy.")

	# The next thing from the same rack is the same theft.
	await _take(_goods("SmithyRack/Horseshoes"))
	assert_eq(_village.events.events.size(), 1)
	assert_string_contains(_village.events.describe(event), "Taken: Iron sword x1, Horseshoe x2.")
	assert_eq([_player.inventory.get_item("iron_sword").owner, _player.inventory.count_of("horseshoe")], ["brannoc", 2])


func test_at_night_even_close_by_only_the_looks_are_seen_and_clothes_change_them() -> void:
	_set_clock(1, 23.0)
	_place("brannoc", 14.0, -6.0)
	_player.inventory.add(Item.from_data(_village.get_node("/root/WorldData"), "felt_cap"), 1)
	assert_true(_player.equip("felt_cap"))
	await _take(_goods("SmithyRack/Horseshoes"))
	var event := _village.events.events[0]
	assert_false(WorldEvents.knows_who(event, "brannoc"))
	assert_string_contains(event.looks, "They are unarmed and wear: Felt cap.")
	_player.equipment.clear()
	assert_eq(await _talk("brannoc"), ASKS)
	var prompt := _prompt()
	assert_string_contains(prompt, "Whoever did it was seen: " + event.looks)
	assert_string_contains(prompt.get_slice("The player, as you see them:", 1), "They are unarmed.")


func test_taking_it_before_his_eyes_gets_a_reaction() -> void:
	_place("brannoc", 14.0, -6.0)
	await _take(_goods("SmithyRack/Ingots"))
	assert_false(_goods("SmithyRack/Ingots").visible, "the rack is empty there")
	assert_eq(_player.inventory.get_item("iron_ingot").owner, "brannoc")
	assert_eq(await _talk("brannoc"), THIEF)
	assert_string_contains(_prompt(), "- day 1, first-hand: You were robbed at Brannoc's smithy. "
			+ "Taken: Iron ingot x2. The player you are talking to did it.")


func test_an_unseen_theft_gets_none_until_it_is_discovered() -> void:
	# At dusk Fizzwick sees the player by the smithy.
	_set_clock(1, 18.0)
	_place("fizzwick", 8.0, -8.0)
	_player.global_position = _ground(15.0, -7.0)
	await wait_physics_frames(1)
	_village.witnesses.look_round()
	assert_eq(_village.events.sightings.map(func(seen: Dictionary) -> Array: return [seen.npc, seen.clear]),
			[["fizzwick", true]])
	_send_away("fizzwick")
	_set_clock(1, 19.5)
	await _take(_goods("SmithyRack/Horseshoes"))
	var event := _village.events.events[0]
	assert_eq(event.known, {}, "nobody is about")
	_village.witnesses.look_round()
	assert_eq(event.known, {})
	assert_eq(await _talk("brannoc"), CALM, "he knows of nothing")
	assert_false(_prompt().contains("What has been happening"))
	assert_eq(await _talk("fizzwick"), CALM)
	assert_false(_prompt().contains("near there"), "why would he mention it?")

	# The next one who comes by the empty rack finds out, and tells.
	_player.global_position = _ground(0.0, 60.0)
	_set_clock(2, 8.0)
	_place("brannoc", 16.5, -4.0)
	_village.witnesses.look_round()
	assert_eq(event.known, {"brannoc": {"how": "witness", "at": 32.0}})
	assert_eq(await _talk("brannoc"), ASKS)
	assert_string_contains(_prompt(), "You do not know who did it.")
	_set_clock(2, 13.0)
	assert_true(event.known.has("fizzwick"), "his friend hears of it")
	assert_true(await wait_until(func() -> bool: return not _npc("fizzwick").memory.tellings.is_empty(), TIMEOUT))
	await _talk("fizzwick")
	assert_string_contains(_prompt(), "Brannoc was robbed, they say. You do not know who did it. "
			+ "Around then you saw the player you are talking to near there.")


func test_a_stolen_sword_in_the_hand_gives_the_player_away() -> void:
	await _take(_goods("SmithyRack/IronSword"))
	var event := _village.events.events[0]
	assert_eq(event.known, {})
	assert_eq(await _talk("brannoc"), CALM, "he cannot see into the pack")
	assert_true(_player.equip("iron_sword"))
	await _talk("marta")
	assert_false(event.known.has("marta"), "she knows of no theft")
	assert_eq(await _talk("brannoc"), ASKS)
	assert_string_contains(_prompt(),
			"You do not know who did it. The player you are talking to has the stolen Iron sword.")


func test_goods_handed_over_for_a_quest_are_recognised_and_back_with_their_owner() -> void:
	await _take(_goods("SmithyRack/Horseshoes"))
	var quest := _village.quest_log.offer("brannoc", {"title": "Shoes", "description": "Fetch me two horseshoes.",
			"objectives": [{"type": "fetch", "item_id": "horseshoe", "count": 2.0}],
			"reward": {"item_id": "ember_shard", "count": 1.0}})
	assert_not_null(quest)
	_village.quest_log.accept(quest.id)
	_village.quest_log.hand_over("brannoc")
	assert_eq(_player.inventory.count_of("horseshoe"), 0)
	assert_eq(_npc("brannoc").inventory.stacks().filter(func(stack: Dictionary) -> bool:
		return stack.item.owner != ""), [], "his own again")
	assert_eq(_village.events.events[0].known.brannoc.found, "Horseshoe")


func test_a_full_pack_steals_nothing() -> void:
	_player.inventory.max_slots = 1
	_player.inventory.add(Item.from_data(_village.get_node("/root/WorldData"), "bread"), 1)
	await _take(_goods("TavernShelf/Bread"))
	_player.inventory.max_slots = _player.inventory_slots
	assert_true(_goods("TavernShelf/Bread").visible, "a stolen loaf does not go with the player's own")
	assert_eq(_village.events.events, [] as Array[Dictionary])
	assert_eq(_player.inventory.count_of("bread"), 1)


func test_stolen_goods_and_the_empty_rack_survive_save_and_load() -> void:
	_saves.delete_slot()
	_saves.new_game()
	await _take(_goods("SmithyRack/IronSword"))
	await _take(_goods("TavernShelf/Bread"))
	assert_true(_player.equip("iron_sword", "brannoc"))
	assert_eq(_village.events.events.size(), 2, "two owners, two thefts")
	_saves.begin_session()
	assert_eq(_saves.save_game(), OK)
	var expected: Array = _village.events.to_dict().events
	_village.free()
	_saves.new_game()
	assert_eq(_saves.load_game(), OK)
	await _start_village()
	assert_eq(_player.inventory.get_item("bread").owner, "marta")
	assert_eq(_player.equipment.get_item("weapon").owner, "brannoc")
	assert_false(_goods("SmithyRack/IronSword").visible or _goods("TavernShelf/Bread").enabled, "still gone")
	assert_true(_goods("TavernShelf/Ale").enabled, "the rest is there")
	assert_eq(_village.events.to_dict().events.map(func(e: Dictionary) -> Variant: return e.taken),
			expected.map(func(e: Dictionary) -> Variant: return e.taken))
	for i in 2:
		assert_eq(_village.events.events[i].site, expected[i].site)

	_village.inventory_screen.open()
	await wait_process_frames(2)
	var tip: BvTooltip = autofree(BvTooltip.new())
	add_child(tip)
	tip.set_game_item(_player.inventory.get_item("bread"), _village.get_node("/root/WorldData"))
	assert_string_contains(tip.get_text(), "Belongs to Marta Hollyhock")
	_village.inventory_screen.close()
