extends GutTest
## Tests for grievances (NpcGrievances, NpcMemory) with a FakeAiProvider: what
## leaves one, how low it keeps the attitude, that neither words nor time lift it,
## and that deeds do, a step at a time. And that a village's good opinion
## (WorldEvents.reputation) comes back by help alone. The village's side is in
## test_penance_village.gd.
##
## Ada was robbed at the mill in Hamlet. Bo is her cousin, Cal only lives there, and
## Gus lives elsewhere.

const WorldDataScript := preload("res://scripts/world/world_data.gd")
const FIXTURE_DIR := "res://tests/fixtures/world/valid"


class Clock:
	extends RefCounted
	var day := 1
	var hour := 8.0


var _world: WorldDataScript
var _clock: Clock
var _events: WorldEvents
var _provider: FakeAiProvider


func before_each() -> void:
	_world = autofree(WorldDataScript.new())
	_world.load_dir(FIXTURE_DIR)
	_world.npcs.bo.relationships["ties"] = {"ada": "cousin"}
	_world.npcs["cal"] = {"id": "cal", "name": "Cal", "race": "human", "role": "carter", "personality": "Calm.",
			"relationships": {"npcs": {}, "factions": {}}, "schedule": {"morning": "inn"}}
	_world.villages["farvale"] = {"id": "farvale", "name": "Farvale", "description": "A village.", "places": []}
	_world.places["farvale_square"] = {"id": "farvale_square", "name": "the square of Farvale", "village": "farvale",
			"description": "A square."}
	_world.npcs["gus"] = _world.npcs.cal.merged({"id": "gus", "name": "Gus", "schedule": {"morning": "farvale_square"}}, true)
	_clock = Clock.new()
	_events = WorldEvents.new()
	_events.setup(_world, _clock)
	_provider = FakeAiProvider.new()
	add_child_autofree(_provider)


## Something the player did to [param target], seen by everyone.
func _seen(kind: String, target := "ada") -> Dictionary:
	return _events.record(kind, WorldEvents.PLAYER, target, "mill", {"ada": true, "bo": true, "cal": true, "gus": true})


func _memory(npc_id: String) -> NpcMemory:
	var memory := NpcMemory.new(npc_id)
	memory.clock = _clock
	NpcGrievances.note(npc_id, memory, _events)
	return memory


func _turn(npc_id: String, memory: NpcMemory, extra := {}) -> NpcTurnResult:
	var brain := NpcBrain.new(npc_id, _world, _provider, null, memory)
	brain.events = _events
	_provider.replies.append({"text": JSON.stringify({"speech": "Hm.", "mood": "neutral", "actions": []}.merged(
			extra, true))})
	return await brain.take_turn("I am sorry.")


func _item(tier: int, id := "thing", owner := "") -> Item:
	var item := Item.new()
	item.id = id
	item.display_name = id.capitalize()
	item.tier = tier
	item.owner = owner
	return item


func test_the_closer_the_victim_the_lower_the_ceiling() -> void:
	_seen("theft")
	var ceilings := ["ada", "bo", "cal", "gus"].map(func(id: String) -> int: return _memory(id).attitude_ceiling())
	assert_eq(ceilings, [-40, -20, 0, NpcMemory.ATTITUDE_MAX], "herself, kin, an acquaintance, a stranger")
	_seen("killing")
	assert_eq(_memory("bo").attitude_ceiling(), -80, "the worst of them counts")
	assert_eq(_memory("bo").grievances.size(), 2)


func test_only_serious_wrongs_the_npc_lays_at_the_player_s_door_leave_one() -> void:
	_seen("insult")
	_seen("kindness")
	_events.record("theft", "bo", "ada", "mill", {"cal": true})
	_events.record("theft", WorldEvents.PLAYER, "ada", "mill", {"cal": false})
	assert_eq(_memory("cal").grievances, [] as Array[Dictionary])
	# Not seen, but the stolen goods are on them.
	_events.add_taken(_events.events[-1], _item(1, "loaf", "ada"), 1)
	_events.find_stolen("cal", _item(1, "loaf", "ada"))
	assert_eq(_memory("cal").grievances.size(), 1)


func test_it_takes_the_attitude_down_and_words_stop_at_the_ceiling() -> void:
	var memory := _memory("bo")
	memory.attitude = 50
	_seen("theft")
	var turn := await _turn("bo", memory, {"attitude_delta": 10})
	assert_eq([memory.attitude, turn.attitude_delta], [-20, 0])
	assert_string_contains(_provider.received[-1].system_prompt, "How you feel about them: wary (-20, from -100 hostile "
			+ "to 100 devoted). You hold the theft from Ada against them. No words mend that, only deeds.")
	turn = await _turn("bo", memory, {"attitude_delta": -10})
	assert_eq(memory.attitude, -30)
	for i in 5:
		await _turn("bo", memory, {"attitude_delta": 8, "conduct": {"kind": "kindness"}})
	assert_eq(memory.attitude, -20, "below the ceiling words still count")


func test_a_threat_is_held_against_the_player_at_once() -> void:
	var memory := _memory("ada")
	memory.attitude = 30
	var turn := await _turn("ada", memory, {"attitude_delta": -5, "conduct": {"kind": "threat"}})
	assert_eq(memory.attitude, -25)
	assert_eq(turn.attitude_delta, -55, "all it did")
	assert_eq(memory.grievances[0].what, "the threat to you")


func test_deeds_raise_the_ceiling_step_by_step_until_it_is_made_up_for() -> void:
	_seen("theft")
	var memory := _memory("bo")
	memory.deed_done()
	assert_eq(memory.attitude_ceiling(), -10)
	assert_eq(memory.attitude, -20, "the rest is up to the NPC")
	assert_string_contains(NpcGrievances.text(memory), "only deeds, and they have begun to.")
	for i in 2:
		await _turn("bo", memory, {"attitude_delta": 10})
	assert_eq(memory.attitude, -10)
	for i in 6:
		assert_lt(memory.attitude_ceiling(), NpcMemory.FORGIVEN_FROM)
		memory.deed_done()
	assert_eq(memory.attitude_ceiling(), 50)
	memory.deed_done()
	assert_eq(memory.attitude_ceiling(), NpcMemory.ATTITUDE_MAX)
	assert_eq(NpcGrievances.text(memory), "")
	NpcGrievances.note("bo", memory, _events)
	assert_eq(memory.attitude_ceiling(), NpcMemory.ATTITUDE_MAX, "it does not come back")


func test_neither_time_nor_a_save_lifts_it() -> void:
	_seen("theft")
	var memory := _memory("bo")
	memory.deed_done()
	assert_true(memory.note_gift(_item(2)))
	_clock.day = 1000
	NpcGrievances.note("bo", memory, _events)
	assert_eq(_events.known_to("bo"), [] as Array[Dictionary], "the news itself has faded")
	var loaded := NpcMemory.new("bo")
	loaded.clock = _clock
	loaded.from_dict(JSON.parse_string(JSON.stringify(memory.to_dict())))
	assert_eq(loaded.to_dict(), memory.to_dict())
	assert_eq(loaded.attitude_ceiling(), -10)
	assert_false(loaded.note_gift(_item(2)), "the same gift does not count again")
	await _turn("bo", loaded, {"attitude_delta": 10})
	await _turn("bo", loaded, {"attitude_delta": 10})
	assert_eq(loaded.attitude, -10)
	assert_false(loaded.is_empty())
	loaded.from_dict({"attitude": 5})
	assert_eq([loaded.attitude, loaded.grievances.size()], [5, 0], "a save from before there were any")


func test_who_is_talked_out_of_the_suspicion_holds_nothing_against_them() -> void:
	var event := _events.record("theft", WorldEvents.PLAYER, "ada", "mill", {"ada": true, "bo": false})
	event.known.bo["who_at"] = _events.now()
	event.known.bo["who_source"] = "ada"
	var memory := _memory("bo")
	assert_eq(memory.grievances.size(), 1, "she told him who it was")
	for left: int in [1, 0]:
		await _turn("bo", memory, {"suspicion_delta": {"event": event.id, "delta": -20}})
		assert_eq(memory.grievances.size(), left)
	memory = _memory("ada")
	await _turn("ada", memory, {"suspicion_delta": {"event": event.id, "delta": -20}})
	assert_eq(memory.grievances.size(), 1, "Ada saw it")


func test_a_gift_counts_when_it_matters_once_a_day_and_once_of_a_kind() -> void:
	var memory := _memory("ada")
	assert_false(memory.note_gift(_item(1)), "common goods")
	assert_false(memory.note_gift(_item(3, "sword", "bo")), "somebody else's")
	assert_true(memory.note_gift(_item(2, "feather")))
	assert_false(memory.note_gift(_item(3, "amber")), "not twice a day")
	_clock.day += 1
	assert_false(memory.note_gift(_item(2, "feather")), "the same again")
	assert_true(memory.note_gift(_item(3, "amber")))


func test_a_bad_name_is_made_up_for_by_help_and_not_by_kind_words() -> void:
	_seen("theft")
	assert_eq(_events.reputation("hamlet"), "theft")
	for i in 5:
		_seen("kindness")
	assert_eq(_events.reputation("hamlet"), "theft")
	_seen(WorldEvents.HELP)
	assert_eq(_events.reputation("hamlet"), "theft", "once is not enough")
	_clock.day = 1000
	assert_eq(_events.reputation("hamlet"), "theft", "nor is time")
	_seen(WorldEvents.HELP)
	assert_ne(_events.reputation("hamlet"), "theft")
	assert_false(_events.has_bad_name("ada"))
