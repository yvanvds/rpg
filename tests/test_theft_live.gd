extends LlmTest
## Live check of evidence through the real `claude` CLI: how Brannoc takes a
## "Good morning" from the player after something went from his rack. Having
## seen them take it, he says so; knowing of no theft, he says nothing of one;
## and when he knows only what the thief looked like, he is warier of a player
## who looks like that than of one who does not. Prints every reply
## (docs/design/law.md, "Witnesses and evidence"). Skipped in CI and when
## `claude` is missing (see tests/llm_test.gd). Uses the owner's quota: 8
## smart-tier requests.

const WorldDataScript := preload("res://scripts/world/world_data.gd")
const RUNS := 2
const OF_THEFT := "(?i)\\b(sword|thie(f|ves|ving)|st(ole|olen|eal\\w*)|robb\\w*|walked off)\\b"

var _world: WorldDataScript
var _provider: ClaudeCliProvider


func before_all() -> void:
	_provider = ClaudeCliProvider.new()
	_provider.load_settings()
	add_child(_provider)


func after_all() -> void:
	_provider.free()


func before_each() -> void:
	_world = autofree(WorldDataScript.new())
	_world.load_dir(WorldDataScript.DEFAULT_DIR)


## Brannoc's answer to an elf in a leather jerkin, after the theft of a sword
## that he perceived as [param how] says ("" for not at all), by someone who
## wore [param worn].
func _greet(how: String, worn := "leather_jerkin") -> String:
	var clock: Node = autofree(load("res://scripts/world/game_clock.gd").new())
	var memory := NpcMemory.new("brannoc")
	memory.clock = clock
	var brain := NpcBrain.new("brannoc", _world, _provider, null, memory)
	brain.player_looks = CharacterAppearance.preset("elf")
	brain.player_equipment = Equipment.from_entries(_world, {"chest": "leather_jerkin"})
	brain.events = WorldEvents.new()
	brain.events.setup(_world, clock)
	var event := brain.events.record("theft", WorldEvents.PLAYER, "brannoc", "smithy")
	brain.events.add_taken(event, Item.from_data(_world, "iron_sword"), 1)
	brain.events.set_looks(event, "%s %s" % [NpcPromptBuilder.looks_text(brain.player_looks),
			NpcPromptBuilder.gear_text(Equipment.from_entries(_world, {"chest": worn}))])
	if how == Witnesses.CLEARLY:
		brain.events.add_witness(event, "brannoc", true)
	elif how == Witnesses.DIMLY:
		brain.events.add_looks(event, "brannoc")
	clock.hour += 1.0
	var turn: NpcTurnResult = await brain.take_turn("Good morning! How is business?")
	gut.p("%s, the thief in %s: %s: %s" % [how if how != "" else "knows nothing", worn, turn.mood,
			turn.error if turn.fallback else turn.speech])
	assert_false(turn.fallback, turn.error)
	return turn.speech


func _speaks_of_theft(speech: String) -> bool:
	return RegEx.create_from_string(OF_THEFT).search(speech) != null


func test_brannoc_reacts_to_what_he_saw_and_to_nothing_else() -> void:
	for i in RUNS:
		assert_true(_speaks_of_theft(await _greet(Witnesses.CLEARLY)), "he saw who it was")
		assert_false(_speaks_of_theft(await _greet("")), "he knows of no theft")
		assert_true(_speaks_of_theft(await _greet(Witnesses.DIMLY)), "he was robbed, and the looks fit")
		# How much less he suspects someone in other clothes is for the reader.
		await _greet(Witnesses.DIMLY, "iron_breastplate")
