extends GutTest
## Tests for the event log (WorldEvents): recording, how news and the
## identity of whoever did it spread over game time, what matters to whom,
## and saving. And for what an NPC's prompt says of it (NpcNews).
##
## The fixture world has Ada and Bo in Hamlet. Here four more join them: in
## Hamlet Cal (Ada's kin), Dot (Bo's friend) and Eli (tied to nobody); Fen in
## the neighbouring Upton; and Gus in Farvale, which neighbours only Upton.

const WorldDataScript := preload("res://scripts/world/world_data.gd")
const FIXTURE_DIR := "res://tests/fixtures/world/valid"
const LiveTest := preload("res://tests/test_world_events_live.gd")


class Clock:
	extends RefCounted
	var day := 1
	var hour := 8.0


var _world: WorldDataScript
var _clock: Clock
var _events: WorldEvents


func before_each() -> void:
	_world = autofree(WorldDataScript.new())
	_world.load_dir(FIXTURE_DIR)
	_add_village("upton", ["hamlet"])
	_add_village("farvale", ["upton"])
	_add_npc("cal", "mill", {"ada": "kin"})
	_add_npc("dot", "inn", {"bo": "friend"})
	_add_npc("eli", "inn")
	_add_npc("fen", "upton_green")
	_add_npc("gus", "farvale_green")
	_clock = Clock.new()
	_events = _log()


func _log() -> WorldEvents:
	var events := WorldEvents.new()
	events.setup(_world, _clock)
	return events


func _add_village(id: String, neighbours: Array) -> void:
	_world.villages[id] = {"id": id, "name": id.capitalize(), "neighbours": neighbours}
	_world.places[id + "_green"] = {"id": id + "_green", "name": "the green", "village": id}


func _add_npc(id: String, place: String, ties := {}) -> void:
	_world.npcs[id] = {"id": id, "name": id.capitalize(), "race": "human", "role": "farmer",
			"relationships": {"npcs": {}, "factions": {}, "ties": ties}, "schedule": {"morning": place}}


## Moves the clock on by [param hours], an hour at a time like the GameClock.
func _pass_hours(hours: int, events := _events) -> void:
	for i in hours:
		_clock.hour += 1.0
		if _clock.hour >= 24.0:
			_clock.hour -= 24.0
			_clock.day += 1
		events.advance()


func _known_by(event: Dictionary) -> Array:
	var ids: Array = event.known.keys()
	ids.sort()
	return ids


## A killing of Bo's that Ada saw and Dot only heard.
func _killing(witnesses := {"ada": true, "dot": false}) -> Dictionary:
	return _events.record("killing", WorldEvents.PLAYER, "bo", "mill", witnesses)


func test_an_event_has_its_facts_and_its_witnesses() -> void:
	var event := _events.record("theft", WorldEvents.PLAYER, "bo", "inn", {"ada": true, "eli": false}, 0.0,
			"A loaf was taken.")
	assert_eq(event, {"id": "event_1", "kind": "theft", "actor": "player", "target": "bo", "place": "inn",
			"at": 8.0, "weight": 40.0, "detail": "A loaf was taken.", "known": {
				"ada": {"how": "witness", "at": 8.0, "who_at": 8.0},
				"eli": {"how": "witness", "at": 8.0}}})
	assert_eq(_events.describe(event), "Bo was robbed at the inn. A loaf was taken.")
	assert_eq(_events.describe(event, "bo"), "You were robbed at the inn. A loaf was taken.")
	assert_eq(_events.title(event), "the theft from Bo")
	assert_eq(_events.record("insult", "ada", WorldEvents.PLAYER, "hamlet", {}, 25.0).weight, 25.0)
	assert_eq(_events.describe(_events.events[1]), "The player was insulted at Hamlet.")
	assert_eq(_events.get_event("event_1"), event)
	assert_eq(_events.get_event("event_9"), {})


func test_an_event_with_something_unknown_in_it_is_not_recorded() -> void:
	for bad: Array in [["dance", "player", "bo", "inn", {}], ["theft", "zed", "bo", "inn", {}],
			["theft", "player", "zed", "inn", {}], ["theft", "player", "bo", "moon", {}],
			["theft", "player", "bo", "inn", {"zed": true}]]:
		assert_eq(_events.record(bad[0], bad[1], bad[2], bad[3], bad[4]), {})
		assert_push_error("WorldEvents: not recorded: unknown")
	assert_eq(_events.events, [])


func test_news_reaches_kin_within_a_day_then_the_village_then_the_neighbours_as_a_rumour() -> void:
	var event := _events.record("killing", WorldEvents.PLAYER, WorldEvents.PLAYER, "mill", {"ada": true, "bo": true})
	_pass_hours(2)
	assert_eq(_known_by(event), ["ada", "bo"], "the witnesses")
	_pass_hours(2)
	assert_eq(_known_by(event), ["ada", "bo", "cal", "dot"], "their kin and friends")
	assert_eq(event.known.cal, {"how": "told", "at": 11.0, "source": "ada", "who_at": 11.0, "who_source": "ada"})
	assert_eq([event.known.dot.how, event.known.dot.source], ["told", "bo"])
	_pass_hours(20)
	assert_eq(_known_by(event), ["ada", "bo", "cal", "dot", "eli"], "within a day the village")
	assert_eq([event.known.eli.how, event.known.eli.at], ["told", 16.0])
	_pass_hours(60)
	assert_eq(event.known.fen.how, "rumour", "the next village hears a rumour")
	assert_eq([event.known.fen.at, event.known.fen.source], [80.0, "ada"])
	assert_false(event.known.has("gus"))
	_pass_hours(72)
	assert_eq([event.known.gus.how, event.known.gus.source], ["rumour", "fen"], "passed on from there")


func test_a_light_event_spreads_slower_and_less_far() -> void:
	var insult := _events.record("insult", WorldEvents.PLAYER, "ada", "mill", {"ada": true})
	_pass_hours(8)
	assert_eq(_known_by(insult), ["ada"])
	_pass_hours(16)
	assert_eq(_known_by(insult), ["ada", "cal"], "kin within a day all the same")
	_pass_hours(24 * 20)
	assert_eq(_known_by(insult), ["ada", "bo", "cal", "dot", "eli"], "it never leaves the village")


func test_a_faded_event_spreads_no_further() -> void:
	var event := _events.record("insult", WorldEvents.PLAYER, "ada", "mill", {"ada": true}, 6.0)
	_pass_hours(24 * 20)
	assert_lt(WorldEvents.fades_at(event), 8.0 + 24.0)
	assert_eq(_known_by(event), ["ada"], "forgotten before anybody else heard of it")


func test_who_did_it_spreads_only_from_those_who_know() -> void:
	var nobody_knows := _killing({"ada": false, "dot": false})
	_pass_hours(24 * 10)
	assert_eq(_known_by(nobody_knows), ["ada", "cal", "dot", "eli", "fen", "gus"], "all but the dead hear of it")
	for npc_id: String in nobody_knows.known:
		assert_false(WorldEvents.knows_who(nobody_knows, npc_id), "%s cannot know who" % npc_id)

	var dot_saw := _events.record("threat", WorldEvents.PLAYER, "eli", "inn", {"ada": false, "dot": true})
	var start := _events.now()
	_pass_hours(7)
	assert_true(dot_saw.known.has("cal"))
	assert_false(WorldEvents.knows_who(dot_saw, "cal"), "told by Ada, who does not know")
	_pass_hours(24)
	assert_true(WorldEvents.knows_who(dot_saw, "cal"), "Dot's news comes later")
	assert_eq([dot_saw.known.cal.source, dot_saw.known.cal.who_source], ["ada", "dot"], "each fact has its source")
	assert_eq([dot_saw.known.ada.how, dot_saw.known.ada.who_source], ["witness", "dot"],
			"a witness who did not see who it was is told too")
	assert_gt(dot_saw.known.cal.who_at, dot_saw.known.cal.at)
	assert_gt(dot_saw.known.cal.who_at, start)


func test_the_spread_does_not_depend_on_how_often_it_is_advanced() -> void:
	var hourly := _killing()
	var at_once := _log()
	at_once.load_dict(_events.to_dict())
	_pass_hours(24 * 9)
	at_once.advance()
	assert_eq(at_once.events[0], hourly)


func test_the_dead_and_whoever_did_it_are_not_told() -> void:
	var event := _events.record("killing", "eli", "bo", "mill", {"ada": true, "bo": true})
	var theft := _events.record("theft", WorldEvents.PLAYER, "eli", "inn", {"dot": true})
	_pass_hours(24 * 4)
	assert_false(event.known.has("eli"), "he needs no telling")
	assert_false(theft.known.has("bo"), "he is dead")
	assert_eq([event.known.dot.source, event.known.cal.source], ["ada", "ada"], "nor do the dead tell")


func test_held_news_spreads_only_from_its_release() -> void:
	var event := _killing({"ada": true})
	_events.hold(event)
	_pass_hours(48)
	assert_eq(_known_by(event), ["ada"])
	assert_eq(_events.held(), [event] as Array[Dictionary])
	_events.release(event)
	assert_eq(_events.held(), [] as Array[Dictionary])
	_pass_hours(2)
	assert_eq(_known_by(event), ["ada"], "the hours it was held do not count")
	_pass_hours(1)
	assert_eq(event.known.cal.at, 8.0 + 48.0 + 3.0)


func test_an_npc_may_tell_nobody_or_only_its_friends() -> void:
	var secret := _events.record("extortion", WorldEvents.PLAYER, "ada", "mill", {"ada": true})
	_events.set_tells(secret, "ada", WorldEvents.TELLS_NO_ONE)
	var seen := _events.record("extortion", WorldEvents.PLAYER, "ada", "mill", {"ada": true, "eli": true})
	_events.set_tells(seen, "ada", WorldEvents.TELLS_NO_ONE)
	var confided := _events.record("extortion", WorldEvents.PLAYER, "ada", "mill", {"ada": true})
	_events.set_tells(confided, "ada", WorldEvents.TELLS_FRIENDS)
	_pass_hours(24)
	assert_eq(_known_by(secret), ["ada"])
	assert_gt(_known_by(seen).size(), 2, "a bystander is not bound by it")
	assert_eq(confided.known.cal.source, "ada")
	for npc_id: String in ["bo", "dot", "eli"]:
		assert_ne(confided.known.get(npc_id, {}).get("source", ""), "ada", "%s has it from Cal, if at all" % npc_id)
	_events.set_tells(secret, "ada", WorldEvents.TELLS_EVERYONE)
	_pass_hours(24)
	assert_gt(_known_by(secret).size(), 2)


func test_learned_is_emitted_for_each_telling() -> void:
	watch_signals(_events)
	_killing({"ada": true})
	assert_signal_emit_count(_events, "learned", 0, "witnesses are not told")
	_pass_hours(4)
	assert_signal_emit_count(_events, "learned", 1)
	assert_eq(get_signal_parameters(_events, "learned")[1], "cal")


func test_events_rank_by_weight_recency_and_closeness() -> void:
	var all := {"ada": true, "bo": true, "eli": true, "fen": true}
	var order := func(npc_id: String) -> Array:
		return _events.known_to(npc_id).map(func(e: Dictionary) -> String: return e.kind)
	_events.record("threat", WorldEvents.PLAYER, "eli", "inn", all)
	_events.record("theft", WorldEvents.PLAYER, "bo", "inn", all)
	assert_eq(order.call("ada"), ["theft", "threat"], "the heavier first")
	assert_eq(order.call("eli"), ["threat", "theft"], "what happened to him first")
	assert_eq(order.call("cal"), [], "he does not know of them")
	assert_lt(_events.score(_events.events[0], "fen"), _events.score(_events.events[0], "ada"), "a stranger cares less")
	assert_gt(_events.score(_events.events[1], "dot"), _events.score(_events.events[1], "eli"), "a friend more")
	_clock.day += 5
	_events.record("threat", WorldEvents.PLAYER, "bo", "mill", all)
	assert_eq(_events.known_to("ada")[0].id, "event_3", "the new threat before the old theft")


func test_an_insult_fades_in_days_and_a_death_in_weeks() -> void:
	_events.record("insult", WorldEvents.PLAYER, "bo", "inn", {"ada": true, "bo": true})
	_killing({"ada": true})
	_clock.day += 2
	assert_eq(_events.known_to("ada").map(func(e: Dictionary) -> String: return e.kind), ["killing"])
	assert_eq(_events.known_to("bo").size(), 1, "he minds it longer himself")
	_clock.day += 2
	assert_eq(_events.known_to("bo"), [])
	_clock.day += 24
	_events.record("theft", WorldEvents.PLAYER, "eli", "inn", {"ada": true})
	_clock.day += 2
	assert_eq(_events.known_to("ada")[-1].kind, "killing", "four weeks on it is still there")
	_clock.day += 70
	assert_eq(_events.known_to("ada"), [])


func test_the_log_and_who_knows_what_survive_save_and_load() -> void:
	_killing()
	_pass_hours(30)
	_events.record("insult", WorldEvents.PLAYER, "eli", "inn", {"eli": true}, 12.5, "He was called a goat.")
	var extortion := _events.record("extortion", WorldEvents.PLAYER, "ada", "mill", {"ada": true})
	_events.repeat(extortion, 75.0)
	_events.set_tells(extortion, "ada", WorldEvents.TELLS_FRIENDS)
	_events.release(extortion)
	_events.hold(_events.record("threat", WorldEvents.PLAYER, "ada", "mill", {"ada": true}))
	var copy := _log()
	copy.load_dict(JSON.parse_string(JSON.stringify(_events.to_dict(), "\t", false, true)))
	assert_eq(copy.to_dict(), _events.to_dict())
	_pass_hours(24 * 5)
	copy.advance()
	assert_eq(copy.to_dict(), _events.to_dict(), "and the news goes on from there")
	assert_eq(copy.record("theft", WorldEvents.PLAYER, "eli", "inn").id, "event_5", "ids go on")


func test_a_hand_edited_save_loads_what_it_can() -> void:
	var good := {"id": "event_1", "kind": "theft", "actor": "player", "target": "bo", "place": "inn", "at": 5.0,
			"weight": 4000.0, "known": {"ada": {"how": "told", "source": "bo"}, "zed": {}, "eli": 3}}
	_events.load_dict({"next_number": 2.0, "events": [good, 3, {"id": "event_2", "kind": "dance"}]})
	assert_push_error_count(2)
	assert_eq(_events.events.size(), 1)
	assert_eq(_events.events[0].known, {"ada": {"how": "told", "at": 5.0, "source": "bo"}})
	assert_eq(_events.events[0].weight, WorldEvents.MAX_WEIGHT)
	_events.load_dict({})
	assert_eq(_events.events, [], "a save from before there were events")


# --- Evidence ----------------------------------------------------------------


## A theft from Bo at the inn, by someone who looked like [param looks].
func _theft(looks := "They are an elf.") -> Dictionary:
	var event := _events.record("theft", WorldEvents.PLAYER, "bo", "inn")
	_events.set_looks(event, looks)
	_events.add_taken(event, Item.from_dict({"id": "ring", "kind": "item", "name": "Ring", "tier": 1.0,
			"tint": "#ffffff", "base_type": "trinket"}), 1)
	return event


func _stolen_ring(owner := "bo") -> Item:
	return Item.from_dict({"id": "ring", "kind": "item", "name": "Ring", "tier": 1.0, "tint": "#ffffff",
			"base_type": "trinket", "owner": owner})


func test_what_they_looked_like_spreads_apart_from_who_it_was() -> void:
	var event := _theft()
	_events.add_witness(event, "bo", false)
	_events.add_looks(event, "ada")
	_pass_hours(30)
	assert_true(event.known.cal.has("looks_at"), "Ada tells Cal what she saw")
	assert_eq(event.known.cal.looks_source, "ada")
	assert_eq([event.known.bo.how, event.known.bo.looks_source], ["witness", "ada"], "and Bo, who knew of the theft")
	for npc_id: String in event.known:
		assert_false(WorldEvents.knows_who(event, npc_id), "%s cannot know who" % npc_id)
	_events.add_witness(event, "eli", true)
	_pass_hours(30)
	assert_true(WorldEvents.knows_who(event, "ada"), "who it was is told all the same")


func test_whoever_only_heard_it_has_nothing_to_tell_and_can_still_be_told() -> void:
	var event := _theft()
	_events.add_hearer(event, "ada")
	_pass_hours(24 * 4)
	assert_eq(_known_by(event), ["ada"])
	assert_false(WorldEvents.knows(event, "ada"))
	assert_eq(_events.known_to("ada"), [], "a noise is soon forgotten")
	_clock.day = 1
	event.at = _events.now()
	assert_eq(NpcNews.prompt_text("ada", _events, {}),
			"- day 1: You heard something going on at the inn. You saw nothing, and do not know what it was.")
	_events.add_witness(event, "cal", true)
	_pass_hours(24)
	assert_eq([event.known.ada.how, event.known.ada.source], ["told", "cal"])
	assert_true(WorldEvents.knows_who(event, "ada"))
	_events.add_hearer(event, "ada")
	assert_true(WorldEvents.knows(event, "ada"), "a noise takes nothing away")
	var other := _theft()
	_events.add_hearer(other, "eli")
	_events.add_witness(other, "eli", false)
	assert_eq(other.known.eli.how, "witness", "found out after all")


func test_a_sighting_counts_once_a_theft_there_is_known_and_is_kept_briefly() -> void:
	_events.note_sighting("ada", "inn", false, "They are an elf.")
	_clock.hour += 0.5
	_events.note_sighting("ada", "inn", true, "They are an elf.")
	_events.note_sighting("cal", "mill", true, "They are an elf.")
	_events.note_sighting("dot", "inn", false, "They are an elf.")
	assert_eq(_events.sightings.size(), 3, "seen again at once is one sighting")
	assert_eq([_events.sightings[0].from, _events.sightings[0].until, _events.sightings[0].clear], [8.0, 8.5, true])
	_clock.hour += 1.0
	var event := _theft()
	_clock.hour += 5.0
	_events.note_sighting("eli", "inn", true, "They are an elf.")
	for npc_id: String in ["ada", "cal", "dot", "eli"]:
		assert_eq(NpcNews.prompt_text(npc_id, _events, {}), "", "nobody knows of a theft yet")
		_events.add_witness(event, npc_id, false)
	assert_string_ends_with(NpcNews.prompt_text("ada", _events, {}), "You do not know who did it. "
			+ "Around then you saw the player you are talking to near there. You barely suspect the player. [event_1]")
	assert_string_ends_with(NpcNews.prompt_text("dot", _events, {}), "You do not know who did it. "
			+ "Around then you saw someone near there: They are an elf. [event_1]")
	# Cal saw them at another place, and Eli hours later.
	assert_string_ends_with(NpcNews.prompt_text("cal", _events, {}), "You do not know who did it. [event_1]")
	assert_string_ends_with(NpcNews.prompt_text("eli", _events, {}), "You do not know who did it. [event_1]")

	_pass_hours(72)
	assert_eq(_events.sightings.map(func(seen: Dictionary) -> String: return seen.npc), ["ada", "dot"],
			"only those that count are kept")


func test_stolen_goods_are_recognised_by_their_owner_and_by_those_who_know() -> void:
	var event := _theft()
	_events.add_hearer(event, "cal")
	for npc_id: String in ["ada", "cal"]:
		_events.find_stolen(npc_id, _stolen_ring())
		assert_false(WorldEvents.knows(event, npc_id), "%s knows of no theft" % npc_id)
	_events.add_witness(event, "eli", false)
	_events.find_stolen("eli", _stolen_ring())
	_events.find_stolen("bo", _stolen_ring())
	for npc_id: String in ["eli", "bo"]:
		assert_eq(event.known[npc_id].found, "Ring")
		assert_false(WorldEvents.knows_who(event, npc_id), "that is for them to make out")
	assert_string_ends_with(NpcNews.prompt_text("bo", _events, {}),
			"Taken: Ring x1. You do not know who did it. The player you are talking to has the stolen Ring. "
			+ "You are all but sure it was the player. [event_1]")
	_events.find_stolen("ada", _stolen_ring(""))
	_events.find_stolen("ada", _stolen_ring("ada"))
	assert_false(event.known.has("ada"), "the player's own ring, or another's, is no evidence")


func test_one_theft_goes_on_for_a_while() -> void:
	var event := _theft()
	assert_eq(_events.recent_theft(WorldEvents.PLAYER, "bo", "inn", "They are an elf."), event)
	assert_eq(_events.recent_theft(WorldEvents.PLAYER, "bo", "inn", "They are a dwarf."), {}, "in other clothes")
	assert_eq(_events.recent_theft(WorldEvents.PLAYER, "ada", "inn", "They are an elf."), {})
	assert_eq(_events.recent_theft(WorldEvents.PLAYER, "bo", "mill", "They are an elf."), {})
	_events.add_taken(event, _stolen_ring(), 2)
	assert_eq(_events.describe(event), "Bo was robbed at the inn. Taken: Ring x3.")
	_pass_hours(2)
	assert_eq(_events.recent_theft(WorldEvents.PLAYER, "bo", "inn", "They are an elf."), {})


func test_the_evidence_survives_save_and_load() -> void:
	var event := _theft()
	event["site"] = [1.5, 0.0, -2.25]
	event.weight = 100.0  # News then takes whole hours, which JSON keeps to the last bit.
	_events.add_looks(event, "ada")
	_events.add_hearer(event, "cal")
	_events.find_stolen("bo", _stolen_ring())
	_events.note_sighting("ada", "inn", false, "They are an elf.")
	_pass_hours(10)
	var copy := _log()
	copy.load_dict(JSON.parse_string(JSON.stringify(_events.to_dict(), "\t", false, true)))
	assert_eq(copy.to_dict(), _events.to_dict())
	for npc_id: String in ["ada", "bo", "cal"]:
		assert_eq(NpcNews.prompt_text(npc_id, copy, {}), NpcNews.prompt_text(npc_id, _events, {}))
	copy.load_dict({"events": [{"id": "event_1", "kind": "theft", "actor": "player", "target": "bo", "place": "inn",
			"site": [1, "x", 3], "taken": 3, "looks": 4}], "sightings": [3, {"npc": "zed", "place": "inn"}]})
	assert_false(copy.events[0].has("site") or copy.events[0].has("taken") or copy.events[0].has("looks"))
	assert_eq(copy.sightings, [] as Array[Dictionary])


func test_the_longest_telling_with_all_the_evidence_fits_in_the_prompt() -> void:
	var event := _theft("L".repeat(500))
	assert_eq(event.looks.length(), WorldEvents.LOOKS_MAX_CHARS)
	_world.npcs.ada.name = "N".repeat(24)
	_events.add_looks(event, "ada")
	_events.note_sighting("cal", "inn", true, "They are an elf.")
	_pass_hours(12)
	_events.find_stolen("cal", _stolen_ring())
	event.known.cal.found = "F".repeat(CraftingRules.NAME_MAX)
	var telling := "T".repeat(NpcMemory.MAX_TELLING_CHARS)
	var text := NpcNews.prompt_text("cal", _events, {"event:event_1": telling})
	gut.p("%d characters" % text.length())
	assert_string_contains(text, telling)
	assert_string_contains(text, " has the stolen F")
	assert_string_contains(text, "you saw the player you are talking to near there.")
	assert_string_ends_with(text, "You are all but sure it was the player. [event_1]")
	assert_false(text.contains("was seen: "), "what they looked like is what there is no room for")
	assert_lte(text.length(), NpcNews.MAX_CHARS)
	event.known.cal.erase("found")
	text = NpcNews.prompt_text("cal", _events, {"event:event_1": telling})
	assert_string_contains(text, "Whoever did it was seen: L")
	assert_lte(text.length(), NpcNews.MAX_CHARS)
	event.known.cal.merge({"found": "F".repeat(CraftingRules.NAME_MAX), "who_at": 9.0, "who_source": "ada",
			"reported": "event_2"})
	text = NpcNews.prompt_text("cal", _events, {"event:event_1": telling})
	gut.p("%d characters" % text.length())
	assert_string_contains(text, "did it, says N")
	assert_lte(text.length(), NpcNews.MAX_CHARS, "told who it was, too")


# --- In the prompt -----------------------------------------------------------


## From replies of Marta's recorded in #186, shortened; only the last is made up.
func test_the_live_test_tells_whether_a_reply_says_that_he_is_dead() -> void:
	var says_dead := RegEx.create_from_string(LiveTest.SAYS_DEAD)
	for reply: String in [
			"They're saying Brannoc's dead, at his own forge, and half the street swears they heard his hammer.",
			"Brannoc Ironvein's been done for, down at his forge.",
			"They say Brannoc Ironvein's been cut down in his own forge.",
			"Brannoc Ironvein is gone, they say, at his own forge.",
			"He met his end at his smithy."]:
		assert_not_null(says_dead.search(reply.to_lower()), reply)
	for reply: String in [
			"Something dreadful befell poor Brannoc at his smithy. I'd not speak ill of him now.",
			"The worst of it is poor Brannoc, something dreadful at his forge, they say.",
			"They say Brannoc went down in his forge, with blood all over the anvil.",
			"The forge was where it ended for some poor soul. Brannoc's been in here as always.",
			"The whole village has gone quiet, and Elowen's gone home. I've lost my appetite."]:
		assert_null(says_dead.search(reply.to_lower()), reply)


func test_a_telling_cannot_lose_that_someone_is_dead() -> void:
	_killing({"dot": false})
	_events.record("theft", "dot", "bo", "mill", {"dot": true})
	_pass_hours(24)
	var text := NpcNews.prompt_text("ada", _events, {"event:event_1": "Something dreadful befell Bo.",
			"event:event_2": "Bo lost a thing or two."})
	assert_string_contains(text, "Something dreadful befell Bo. Bo is dead. You do not know who did it.")
	assert_string_contains(text, "Bo lost a thing or two. Dot did it.", "nothing to add to a theft")
	var longest := NpcNews.prompt_text("ada", _events, {"event:event_1": "T".repeat(NpcMemory.MAX_TELLING_CHARS)})
	assert_string_contains(longest, "T Bo is dead. ", "the longest telling still fits")


func test_the_prompt_text_says_how_the_npc_knows_and_who_did_it_only_if_it_knows() -> void:
	var event := _killing()
	_pass_hours(80)
	var tellings := {"event:event_1": "Bo went down, they say."}
	assert_eq(NpcNews.prompt_text("ada", _events, {}),
			"- day 1, first-hand: Bo was killed at the mill. The player you are talking to did it.")
	assert_eq(NpcNews.prompt_text("cal", _events, tellings),
			"- day 1, told by Ada: Bo went down, they say. Bo is dead. The player you are talking to did it, says Ada. "
			+ "You suspect the player, but have no proof. [event_1]")
	assert_eq(NpcNews.prompt_text("fen", _events, tellings),
			"- day 1, a rumour from Ada: Bo went down, they say. Bo is dead. The player you are talking to did it, says Ada. "
			+ "You suspect the player, but have no proof. [event_1]")
	assert_eq(NpcNews.prompt_text("cal", _events, {}), "", "never the plain facts")
	assert_eq(NpcNews.prompt_text("gus", _events, {}), "", "he has not heard")
	event.known.ada.erase("who_at")
	assert_string_contains(NpcNews.prompt_text("ada", _events, {}), "You do not know who did it.")
	_events.record("insult", "ada", "bo", "mill", {"ada": true, "bo": true})
	assert_string_contains(NpcNews.prompt_text("ada", _events, {}), "Bo was insulted at the mill. You did it.")
	assert_string_contains(NpcNews.prompt_text("bo", _events, {}), "You were insulted at the mill. Ada did it.")


func test_light_news_is_passed_on_in_plain_words_without_a_request() -> void:
	_events.record("insult", WorldEvents.PLAYER, "ada", "mill", {"ada": true})
	_pass_hours(12)
	var provider := FakeAiProvider.new()
	add_child_autofree(provider)
	var memory := NpcMemory.new("cal")
	await NpcNews.prepare(_world.get_npc("cal"), _events, memory, provider)
	assert_eq(provider.received.size(), 0)
	assert_eq(NpcNews.prompt_text("cal", _events, {}),
			"- day 1, told by Ada: Ada was insulted at the mill. The player you are talking to did it.")


func test_the_prompt_text_respects_its_caps() -> void:
	for i in NpcNews.MAX_EVENTS + 3:
		_events.record("theft", WorldEvents.PLAYER, "bo", "inn", {"ada": true, "eli": false}, 40.0 + i,
				"X".repeat(40 if i < 5 else 200))
	var text := NpcNews.prompt_text("ada", _events, {})
	assert_lte(text.length(), NpcNews.MAX_CHARS)
	assert_lte(text.split("\n").size(), NpcNews.MAX_EVENTS)
	assert_true(text.begins_with(NpcNews.prompt_text("ada", _events, {}).split("\n")[0]))
	assert_string_contains(text.split("\n")[0], "X".repeat(200), "the heaviest first")
	for event in _events.events:
		event.detail = ""
	assert_eq(NpcNews.prompt_text("ada", _events, {}).split("\n").size(), NpcNews.MAX_EVENTS)


func test_news_has_its_own_section_and_takes_its_room_from_the_old_talks() -> void:
	var earlier := []
	for i in 30:
		earlier.append({"speaker": "player", "text": "LINE_%02d %s" % [i, "x".repeat(60)], "day": 1, "time": "08:00"})
	var memory := NpcMemory.new("ada")
	var prompt := func(news: String) -> String:
		return NpcPromptBuilder.build_system_prompt("ada", _world, "", memory, earlier, null, "", "", null, [], {}, news)
	var without: String = prompt.call("")
	assert_false(without.contains("What has been happening"))
	var with: String = prompt.call("N".repeat(NpcNews.MAX_CHARS))
	assert_string_contains(with, NpcPromptBuilder.NEWS_TITLE + ":\nNNN")
	assert_string_contains(with, "LINE_29", "the newest talks stay")
	assert_lt(with.count("LINE_"), without.count("LINE_"))
	assert_almost_eq(float(with.length()), float(without.length()), 100.0)


func test_a_turn_puts_the_news_in_the_npcs_words_once_and_keeps_them() -> void:
	_killing({"dot": false})
	_pass_hours(24)
	var provider := FakeAiProvider.new()
	add_child_autofree(provider)
	var memory := NpcMemory.new("ada")
	var brain := NpcBrain.new("ada", _world, provider, null, memory)
	brain.events = _events
	var reply := {"text": JSON.stringify({"speech": "Poor Bo.", "mood": "sad", "actions": []})}
	provider.replies.assign([{"error": "no connection"}, reply])
	var turn: NpcTurnResult = await brain.take_turn("Good morning.")
	assert_eq(turn.speech, "Poor Bo.", "a failed blur does not stop the turn")
	assert_false(provider.received[1].system_prompt.contains("What has been happening"))

	provider.received.clear()
	provider.replies.assign([{"text": JSON.stringify({"telling": "Bo is gone. Done in."})}, reply, reply])
	await brain.take_turn("What is wrong?")
	await brain.take_turn("I am sorry.")
	assert_eq(provider.received.map(func(job: AiJob) -> String: return job.tier),
			[AiProvider.TIER_FAST, AiProvider.TIER_SMART, AiProvider.TIER_SMART], "blurred once")
	assert_string_contains(provider.received[0].user_message, "The truth about the killing of Bo:\nBo was killed at the mill.")
	assert_false(provider.received[0].user_message.contains("player"), "who did it is not in it")
	for i in [1, 2]:
		assert_string_contains(provider.received[i].system_prompt,
				"- day 1, told by Dot: Bo is gone. Done in. Bo is dead. You do not know who did it. [event_1]")
		assert_false(provider.received[i].system_prompt.contains("was killed"), "not the plain facts")
	assert_eq(memory.tellings_by_id(), {"event:event_1": "Bo is gone. Done in."})
