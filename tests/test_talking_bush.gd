extends GutTest
## What the burning bush does by itself (TalkingBush, #462; docs/design/npcs.md, "The burning bush"): what it calls out and when, how its flames
## answer, and what it can't do. With no model and no world: tests/test_talking_bush_continent.gd meets it in the game.

const SCENE := preload("res://scenes/npc/talking_bush.tscn")
const STEP := 0.05

var _world: Node
var _bush: TalkingBush
var _player: Node3D
var _said: Array[String] = []


func before_each() -> void:
	_world = get_tree().root.get_node("WorldData")
	_player = Node3D.new()
	add_child_autofree(_player)
	# It speaks to nobody who is flying, whose physics are off.
	_player.set_physics_process(true)
	_player.position = Vector3(0, 0, 40)
	_bush = SCENE.instantiate()
	_bush.setup(TalkingBush.ID, _world.get_npc(TalkingBush.ID), null, _player, null)
	_bush.fire = FireLight.new()
	add_child_autofree(_bush.fire)
	add_child_autofree(_bush)
	_bush.set_process(false)
	_bush.set_physics_process(false)
	_said = []


## So many seconds go by with the player [param away] metres off.
func _at(away: float, seconds := 0.1) -> void:
	_player.position = Vector3(0, 0, away)
	for i in maxi(roundi(seconds / STEP), 1):
		var before := _bush._said_ago
		_bush._physics_process(STEP)
		if _bush._said_ago < before and _bush._said != "":
			_said.append(_bush._said)
		_bush._process(STEP)


func _is_from(line: String, list: String) -> bool:
	return line in _bush.sheet.calls[list]


## A talk in which so much was said, that the player leaves.
func _talk(words := true, in_mid_speech := false) -> void:
	_bush.start_talk(_player)
	if words:
		_bush.memory.add_line("player", "Good evening.")
		_bush.memory.add_line("npc", "It was.")
	_bush.left_by_player(in_mid_speech)
	_bush.end_talk()


func test_it_speaks_first_and_only_once_while_one_is_there() -> void:
	_at(TalkingBush.NEAR + 1.0, 1.0)
	assert_eq(_said, [] as Array[String], "not from afar")
	_at(5.0, 1.0)
	assert_eq(_said, ["What are you looking at? Never seen a talking bush before?"] as Array[String])
	_at(TalkingBush.NEAR + 3.0, 60.0)
	_at(5.0, 60.0)
	assert_eq(_said.size(), 1, "nor again for a few steps aside")


func test_it_says_something_else_every_time() -> void:
	_at(5.0)
	for i in 10:
		_at(TalkingBush.AWAY + 1.0)
		_at(5.0)
	assert_eq(_said.size(), 11)
	for i in range(1, 11):
		assert_true(_is_from(_said[i], "near"), _said[i])
		assert_ne(_said[i], _said[i - 1])
	var first_five := {}
	for i in range(1, 6):
		first_five[_said[i]] = true
	assert_eq(first_five.size(), 5, "all of them before one comes again")


func test_it_greets_by_what_it_remembers() -> void:
	_bush.memory.add_line("player", "Good evening.")
	for expected: Array in [[0, "known"], [25, "fond"], [-25, "wary"]]:
		_bush.memory.attitude = expected[0]
		_at(TalkingBush.AWAY + 1.0)
		_at(5.0)
		assert_true(_is_from(_said[-1], expected[1]), "%s: %s" % [expected[1], _said[-1]])


func test_it_calls_after_who_walks_off_and_then_sulks() -> void:
	_at(3.0, 8.0)
	_talk()
	_at(3.5, 20.0)
	assert_eq(_said.size(), 1, "standing there is not walking off")
	_at(6.0, 8.0)
	assert_true(_is_from(_said[1], "leaving"), _said[1])
	_at(TalkingBush.GONE + 1.0, 8.0)
	assert_true(_is_from(_said[2], "gone"), _said[2])
	assert_eq(_said.size(), 3)
	assert_true(_bush.is_sulking())
	assert_lt(_bush.fire.burns, 0.6, "its flames sink")
	var lines := _bush.memory.recent.map(func(line: Dictionary) -> String: return line.text)
	assert_eq(lines, ["Good evening.", "It was.", TalkingBush.WALKED_OFF, _said[1], _said[2]], "and it remembers")
	_at(5.0, 8.0)
	assert_true(_is_from(_said[3], "back"), _said[3])
	assert_false(_bush.is_sulking())
	assert_gt(_bush.fire.burns, 0.8, "they rise again")


func test_it_comes_round_by_itself() -> void:
	_at(3.0, 8.0)
	_talk()
	_at(20.0, 10.0)
	_at(50.0, TalkingBush.SULKS_FOR + 5.0)
	assert_false(_bush.is_sulking())
	assert_almost_eq(_bush.fire.burns, 1.0, 0.05)
	_at(5.0)
	assert_true(_is_from(_said[-1], "back"), "but has not forgotten")


func test_it_knows_when_it_was_cut_short() -> void:
	_at(3.0, 8.0)
	_talk(false, true)
	_at(6.0)
	assert_true(_is_from(_said[-1], "cut"), _said[-1])
	assert_eq(_bush.memory.recent[0].text, TalkingBush.WALKED_OFF_CUT)


func test_who_thinks_better_of_it_is_welcomed_back() -> void:
	_at(3.0, 8.0)
	_talk()
	_at(6.0, 8.0)
	_at(3.0, 0.5)
	assert_true(_is_from(_said[-1], "back"), _said[-1])
	_at(20.0, 5.0)
	assert_eq(_said.size(), 3, "it has had its say")


func test_a_talk_without_a_word_is_no_memory() -> void:
	_at(3.0, 8.0)
	_talk(false)
	_at(6.0, 8.0)
	_at(20.0, 5.0)
	assert_eq(_said.size(), 3, "it minds all the same")
	assert_true(_bush.memory.is_empty())


func test_a_talk_opens_with_what_it_has_just_said() -> void:
	assert_eq(_bush.get_opening_line(), "")
	_at(5.0, 2.0)
	assert_eq(_bush.get_opening_line(), _said[0])
	_at(5.0, TalkingBush.JUST_SAID)
	assert_eq(_bush.get_opening_line(), "", "but not with what it said long ago")


func test_its_flames_go_with_its_mood() -> void:
	_at(3.0, 8.0)
	_bush.start_talk(_player)
	var burnt := {}
	for mood: String in ["sad", "neutral", "angry"]:
		_bush.show_mood(mood)
		_at(3.0, 4.0)
		var least := INF
		var most := 0.0
		var sum := 0.0
		for i in 60:
			_at(3.0, STEP)
			least = minf(least, _bush.fire.burns)
			most = maxf(most, _bush.fire.burns)
			sum += _bush.fire.burns / 60.0
		burnt[mood] = sum
		assert_gt(most - least, 0.01, "they flicker while it listens")
	assert_lt(burnt.sad, 0.7)
	assert_between(burnt.neutral, 0.9, 1.2)
	assert_gt(burnt.angry, 1.5)
	for mood: String in NpcBrain.MOODS:
		assert_has(TalkingBush.BURNS_IN, mood)


func test_it_stands_where_it_stands() -> void:
	_at(3.0, 8.0)
	_talk()
	_at(20.0, 20.0)
	assert_eq(_bush.global_position, Vector3.ZERO)
	assert_eq(_bush.rotation, Vector3.ZERO)
	assert_null(_bush.agent)
	assert_eq(_bush.collision_layer, 0, "the bush that is drawn is what is solid")


func test_one_talks_to_it_from_the_edge_of_its_fire() -> void:
	_at(3.4)
	assert_almost_eq(_bush.interactable.global_position, Vector3(0, 0, TalkingBush.EDGE), Vector3.ONE * 0.01)
	assert_almost_eq(_bush.get_facing(), Vector3.BACK, Vector3.ONE * 0.01, "whoever is there has it before them")
	assert_gt(_bush.get_talk_distance(), TalkingBush.EDGE + 0.5)


func test_it_can_not_go_anywhere_or_give_anything() -> void:
	var npc := _bush.sheet
	var registry := NpcActionRegistry.create_default(_bush.get_world_hooks(), _bush.memory, _world)
	assert_string_contains(registry.validate({"type": "walk_to", "target": "well"}, npc), "rooted")
	for action: Dictionary in [{"type": "give_item", "item_id": "glowcap", "count": 1},
			{"type": "accept_quest", "quest_id": "quest_1"}, {"type": "complete_quest", "quest_id": "quest_1"}]:
		assert_string_contains(registry.validate(action, npc), "no hands", action.type)
	assert_eq(registry.validate({"type": "refuse", "reason": "It is beneath me."}, npc), "", "but it can refuse")
	assert_eq(registry.validate({"type": "end_conversation"}, npc), "")


func test_its_prompt_offers_none_of_that() -> void:
	var provider := FakeAiProvider.new()
	add_child_autofree(provider)
	provider.default_reply = {"text": JSON.stringify({"speech": "Hm.", "mood": "neutral", "actions": []})}
	var brain := NpcBrain.new(TalkingBush.ID, _world, provider,
			NpcActionRegistry.create_default(_bush.get_world_hooks(), _bush.memory, _world), _bush.memory)
	brain.has_said("Never seen a talking bush before?")
	await brain.take_turn("Come along, I need you to carry something.")
	var job: AiJob = provider.received[-1]
	var system := job.system_prompt
	for type in RootedWorldHooks.IMPOSSIBLE:
		assert_false(system.contains(type), "%s is not in it" % type)
	assert_true(system.contains("end_conversation"))
	assert_true(system.contains("Wendel Tarbuck"), "it knows its secret")
	assert_false(system.contains("Fizzwick"), "and nobody of Mossbrook")
	assert_true(job.user_message.contains("Never seen a talking bush before?"), "and what it opened with")
	assert_lt(system.length() + job.user_message.length(), 14000)
	brain.finish()


func test_a_save_keeps_whether_it_was_left_standing() -> void:
	_at(3.0, 8.0)
	_talk()
	_at(20.0, 5.0)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(_bush.save_state()))
	assert_eq(saved, {"met": true, "left_alone": true})
	_bush.load_state({})
	assert_false(_bush.met)
	_bush.load_state(saved)
	assert_true(_bush.left_alone)
