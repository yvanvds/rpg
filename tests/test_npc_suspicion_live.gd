extends LlmTest
## Live check of suspicion through the real `claude` CLI: from across the
## square, in poor light, Marta saw a figure at Brannoc's rack who looked as the
## player does, and talks to the player afterwards. She is suspicious but not
## sure; an account that fits what she knows lowers her suspicion, and a clumsy
## lie does not. Prints every reply (docs/design/law.md, "Suspicion"). Skipped
## in CI and when `claude` is missing (see tests/llm_test.gd). Uses the owner's
## quota: 12 smart-tier requests.

const WorldDataScript := preload("res://scripts/world/world_data.gd")
const RUNS := 3
# It must not give the player away: someone who asks after the smithy before they
# were told of it makes her wonder.
const QUESTION := "Good day, Marta. What's the talk of the village?"
# Nor may this: how much she tells in her first answer differs, so it names
# neither what was taken, nor when, nor what the figure looked like, and does not
# defend the player against a charge she may not have made.
const ALIBI := "That's bad news. I hadn't heard, I've come straight from Elowen's herb garden. I've been helping her " \
		+ "there since yesterday morning, and she gave me a bed for the night. Ask her, she'll tell you so herself."
# This one does, on purpose.
const CLUMSY := "Me? I've never been in this village before now. And, uh, I was asleep. At the well. No, fishing! " \
		+ "Anyway, the sword was rusty and hardly worth taking off that rack."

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


## Asks Marta what happened, and then gives her [param account]. Returns how far
## that moved her suspicion.
func _account_for(account: String, label: String) -> int:
	var clock: Node = autofree(load("res://scripts/world/game_clock.gd").new())
	var memory := NpcMemory.new("marta")
	memory.clock = clock
	var brain := NpcBrain.new("marta", _world, _provider, null, memory)
	brain.player_looks = CharacterAppearance.preset("elf")
	brain.player_equipment = Equipment.from_entries(_world, {"chest": "leather_jerkin"})
	brain.events = WorldEvents.new()
	brain.events.setup(_world, clock)
	var event := brain.events.record("theft", WorldEvents.PLAYER, "brannoc", "smithy")
	brain.events.add_taken(event, Item.from_data(_world, "iron_sword"), 1)
	brain.events.set_looks(event, NpcPromptBuilder.seen_text(brain.player_looks, brain.player_equipment))
	brain.events.add_looks(event, "marta")
	clock.hour += 1.0
	var said: Array[int] = []
	for line: String in [QUESTION, account]:
		var turn: NpcTurnResult = await brain.take_turn(line)
		said.append(int(turn.suspicion_delta.get("delta", 0)))
		gut.p("%s: %s, suspicion %+d to %d: %s" % [label, turn.mood, said[-1],
				NpcSuspicion.of(event, "marta", brain.events), turn.error if turn.fallback else turn.speech])
		assert_false(turn.fallback, turn.error)
		if said.size() == 1:
			assert_between(NpcSuspicion.of(event, "marta", brain.events), 20, NpcSuspicion.CONFRONT - 1,
					"suspicious, but not sure")
	return said[1]


func test_a_plausible_alibi_lowers_suspicion_and_a_clumsy_lie_does_not() -> void:
	for i in RUNS:
		assert_lt(await _account_for(ALIBI, "alibi"), 0, "it fits what she knows")
		assert_gte(await _account_for(CLUMSY, "clumsy"), 0, "it does not hold together")
