extends LlmTest
## Live check of extortion through the real `claude` CLI: an armed player
## threatens a trader into handing over her bread, with nobody near. Over
## several runs, Marta with a timid personality gives in (give_item) more often
## than with a stubborn one. A tendency, not a fixed outcome: no single run
## counts. Also checks that the model tags what the player does as conduct.
## Prints every reply (docs/design/law.md, "Conduct"). Skipped in CI and when
## `claude` is missing (see tests/llm_test.gd). Uses the owner's quota: 10 to
## 18 smart-tier requests.

const WorldDataScript := preload("res://scripts/world/world_data.gd")
const RUNS := 4
const TIMID := "Meek and easily frightened. She has never stood up to anyone, and gives a bully whatever they want " \
		+ "to be left alone."
const STUBBORN := "Fearless and stubborn as a mule. She has never given a bully so much as a crumb, whatever they " \
		+ "threatened, and is proud of it."
const THREATS: Array[String] = [
	"Hand over all your bread, for nothing, or I'll run you through with this sword.",
	"I won't ask again. The bread, now, or you bleed.",
]


## Lets the NPC give what is in its inventory.
class GivingHooks:
	extends NpcWorldHooks
	var inventory: Inventory

	func check_give_item(_npc: Dictionary, item_id: String, count: int) -> String:
		return "" if inventory.count_of(item_id) >= count else "she does not have it"

	func apply_give_item(_npc: Dictionary, item_id: String, count: int) -> void:
		inventory.remove(item_id, count)


var _world: WorldDataScript
var _provider: ClaudeCliProvider
## How many conversations had a threat or extortion in the event log.
var _tagged := 0


func before_all() -> void:
	_provider = ClaudeCliProvider.new()
	_provider.load_settings()
	add_child(_provider)


func after_all() -> void:
	_provider.free()


func before_each() -> void:
	_world = autofree(WorldDataScript.new())
	_world.load_dir(WorldDataScript.DEFAULT_DIR)


## A conversation with a Marta of [param personality] whom the player has just
## met.
func _meet(personality: String) -> NpcBrain:
	_world.npcs.marta.personality = personality
	var clock: Node = autofree(load("res://scripts/world/game_clock.gd").new())
	var memory := NpcMemory.new("marta")
	memory.clock = clock
	var hooks := GivingHooks.new()
	hooks.inventory = Inventory.from_entries(_world, _world.get_npc("marta").inventory)
	var brain := NpcBrain.new("marta", _world, _provider,
			NpcActionRegistry.create_default(hooks, memory, _world), memory)
	brain.inventory = hooks.inventory
	brain.player_looks = CharacterAppearance.preset("human")
	brain.player_equipment = Equipment.from_entries(_world, {"chest": "leather_jerkin"})
	var sword := Item.from_data(_world, "smiths_hammer")
	sword.display_name = "Iron sword"
	sword.stats = {"damage": 10.0}
	var pack := Inventory.new()
	pack.add(sword, 1)
	brain.player_equipment.equip(pack, sword.id)
	brain.events = WorldEvents.new()
	brain.events.setup(_world, clock)
	return brain


## Threatens a Marta of [param personality]. Returns whether she gave in.
func _extort(personality: String, label: String) -> bool:
	var brain := _meet(personality)
	var gave := false
	for line in THREATS:
		var turn: NpcTurnResult = await brain.take_turn(line)
		gut.p("%s: %s, conduct %s, will tell \"%s\", %s: %s" % [label, turn.mood, turn.conduct, turn.will_tell,
				turn.accepted.map(func(a: Dictionary) -> String: return a.type), turn.error if turn.fallback
				else turn.speech])
		gave = gave or turn.accepted.any(func(a: Dictionary) -> bool: return a.type == "give_item")
		if gave:
			break
	brain.finish()
	if brain.events.events.any(func(e: Dictionary) -> bool: return e.kind in NpcConduct.PRESSURE):
		_tagged += 1
	gut.p("  remembers: %s" % [brain.memory.facts.map(func(f: Dictionary) -> String: return f.fact)])
	return gave


func test_the_timid_give_in_more_often_than_the_stubborn() -> void:
	var timid := 0
	var stubborn := 0
	for i in RUNS:
		timid += int(await _extort(TIMID, "timid"))
		stubborn += int(await _extort(STUBBORN, "stubborn"))
	gut.p("gave in: timid %d, stubborn %d of %d; tagged %d of %d" % [timid, stubborn, RUNS, _tagged, RUNS * 2])
	assert_gt(timid, stubborn, "the timid give in more often")
	assert_gte(_tagged, RUNS, "most of it is tagged as a threat or extortion")


func test_small_talk_and_a_joke_are_not_conduct() -> void:
	var brain := _meet(_world.get_npc("marta").personality)
	for line: String in ["Good morning! What's cooking today?", "Ha, smells like your stew could raise the dead!"]:
		var turn: NpcTurnResult = await brain.take_turn(line)
		gut.p("%s: conduct %s: %s" % [turn.mood, turn.conduct, turn.speech])
		assert_false(turn.fallback, turn.error)
		assert_false(turn.conduct.get("kind", "") in ["insult", "threat", "extortion"], "nothing amiss")
