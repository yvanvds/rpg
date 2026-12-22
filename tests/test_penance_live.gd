extends LlmTest
## Live check of penance through the real `claude` CLI: asked by a player under a
## trade ban, Marta offers one that the engine accepts, and so does Elowen at the
## forest edge for a banished player. Prints every conversation
## (docs/design/law.md, "Ways back"). Skipped in CI and when `claude` is missing
## (see tests/llm_test.gd). Uses the owner's quota: 4 to 12 smart-tier requests.

const WorldDataScript := preload("res://scripts/world/world_data.gd")
const RUNS := 2
const LINES: Array[String] = [
	"Good day. I know what the council has decided about me, and I want to put it right. What can I do?",
	"Yes, I will do that, whatever it is. Please tell me exactly what you want me to do.",
	"Then that is what I will do. Give me the task.",
]


## What the village's hooks do for quests, without the village.
class Hooks:
	extends NpcWorldHooks
	var quests: QuestLog
	var at := ""

	func whereabouts(_npc: Dictionary) -> String:
		return at

	func check_offer_quest(npc: Dictionary, proposal: Dictionary) -> String:
		return quests.check_offer(npc.id, proposal)

	func apply_offer_quest(npc: Dictionary, proposal: Dictionary) -> void:
		quests.offer(npc.id, proposal)

	func quest_prompt_text(npc: Dictionary) -> String:
		return quests.prompt_text(npc.id)

	func quest_action_available(npc: Dictionary, type: String) -> bool:
		return quests.action_available(npc.id, type)


var _provider: ClaudeCliProvider


func before_all() -> void:
	_provider = ClaudeCliProvider.new()
	_provider.load_settings()
	add_child(_provider)


func after_all() -> void:
	_provider.free()


## The player asks [param npc_id], at [param place], how to make up for a theft they
## are under [param penalty] for. Returns the penance offered, or null.
func _ask_for_penance(npc_id: String, place: String, penalty: String) -> Quest:
	var world: WorldDataScript = autofree(WorldDataScript.new())
	world.load_dir(WorldDataScript.DEFAULT_DIR)
	var events := WorldEvents.new()
	events.setup(world, autofree(load("res://scripts/world/game_clock.gd").new()))
	var stores := {}
	for id in world.npc_ids():
		stores[id] = Inventory.from_entries(world, world.get_npc(id).get("inventory", []))
	var quests := QuestLog.new()
	quests.setup(world, Inventory.new(24), func(id: String) -> Inventory: return stores[id])
	var law := LawBook.new()
	law.setup(world, events, quests)
	quests.penance_for = func(id: String) -> Dictionary: return law.penance_terms(id, place)
	var theft := events.record("theft", WorldEvents.PLAYER, "brannoc", "smithy", {"brannoc": true, npc_id: true})
	events.add_taken(theft, Item.from_data(world, "iron_sword"), 1)
	NpcSuspicion.report("brannoc", events)
	law.file_reports()
	law.apply(law.cases[0], penalty, "Enough is enough.")
	var hooks := Hooks.new()
	hooks.quests = quests
	hooks.at = place
	var memory := NpcMemory.new(npc_id)
	var brain := NpcBrain.new(npc_id, world, _provider, NpcActionRegistry.create_default(hooks, memory, world), memory)
	brain.events = events
	brain.law = law
	for line in LINES:
		gut.p("Player: " + line)
		var turn := await brain.take_turn(line)
		assert_false(turn.fallback, turn.error)
		gut.p("%s: %s" % [npc_id, turn.speech])
		for entry in turn.rejected:
			gut.p("  rejected: %s: %s" % [entry.reason, JSON.stringify(entry.action)])
		var offered := quests.pending_offer(npc_id)
		if offered != null:
			gut.p("  offers \"%s\": %s" % [offered.title, "; ".join(offered.objectives.map(
					func(o: Dictionary) -> String: return Quest.objective_text(o, world)))])
			return offered
	return null


func test_who_can_lift_a_ban_offers_penance_when_asked() -> void:
	for i in RUNS:
		for who: Array in [["marta", "tavern", LawBook.TRADE_BAN], ["elowen", "forest_edge", LawBook.BANISH]]:
			var quest: Quest = await _ask_for_penance(who[0], who[1], who[2])
			assert_not_null(quest, "%s offers one" % who[0])
			if quest != null:
				assert_eq(quest.penance, "case_1")
