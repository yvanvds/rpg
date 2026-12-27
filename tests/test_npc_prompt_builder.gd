extends GutTest
## Tests for NpcPromptBuilder: the system prompt built from world data, and
## the user message.

const WorldDataScript := preload("res://scripts/world/world_data.gd")
const FIXTURE_DIR := "res://tests/fixtures/world/valid"

var _world: WorldDataScript
var _actions := NpcActionRegistry.create_default().describe_for_prompt()


func before_each() -> void:
	_world = autofree(WorldDataScript.new())
	_world.load_dir(FIXTURE_DIR)


func _prompt(npc_id: String, memory: NpcMemory = null, earlier: Array = []) -> String:
	return NpcPromptBuilder.build_system_prompt(npc_id, _world, _actions, memory, earlier)


## A memory filled to every cap: the most facts of the longest length, the
## longest summary, and more verbatim lines than the prompt shows.
static func _full_memory(id: String) -> NpcMemory:
	var memory := NpcMemory.new(id)
	memory.attitude = NpcMemory.ATTITUDE_MIN
	memory.summary = "S".repeat(NpcMemory.SUMMARY_MAX_CHARS)
	for i in NpcMemory.MAX_FACTS + NpcMemory.FACT_OVERFLOW:
		memory.facts.append({"fact": str(i).repeat(NpcMemory.MAX_FACT_CHARS).left(NpcMemory.MAX_FACT_CHARS),
				"day": 999, "time": "23:59"})
	for i in 40:
		memory.recent.append({"speaker": "player" if i % 2 == 0 else "npc", "text": "word ".repeat(12 + i % 5),
				"day": 999, "time": "23:59"})
	return memory


## Gives [param memory] the longest telling of every lore entry.
static func _add_tellings(memory: NpcMemory, world: WorldDataScript) -> void:
	for entry: Dictionary in world.lore_entries.values():
		if NpcKnowledge.depth_of(world.get_npc(memory.npc_id), entry) == NpcKnowledge.RUMOUR:
			memory.add_telling(NpcKnowledge.telling_id(entry), "T".repeat(NpcMemory.MAX_TELLING_CHARS))


## Hooks answering the quest actions from a QuestLog, as the village's do.
class QuestHooks:
	extends NpcWorldHooks
	var quests: QuestLog

	func _init(log: QuestLog) -> void:
		quests = log

	func quest_action_available(npc: Dictionary, type: String) -> bool:
		return quests.action_available(str(npc.id), type)

	func quest_prompt_text(npc: Dictionary) -> String:
		return quests.prompt_text(str(npc.id))


## The most an NPC's prompt says of the player's situation: dangerous, in gear
## with the longest names, overheard by as many as are named, with every
## pattern and the longest reputation, suspected of the worst, and barred from
## trade. (One who is banished is told to leave, with few actions to list.)
static func _longest_situation(id: String, world: WorldDataScript) -> String:
	var equipment := Equipment.from_entries(world, {"chest": "leather_jerkin", "head": "red_headscarf",
			"weapon": "smiths_hammer"})
	for item: Item in equipment.worn().values():
		item.display_name = "I".repeat(CraftingRules.NAME_MAX)
		item.stats = {"damage": 9.0, "defense": 9.0}
	var others: Array[String] = []
	others.assign(world.npc_ids().filter(func(other: String) -> bool: return other != id))
	var parts := PackedStringArray([NpcPromptBuilder.gear_text(equipment),
			NpcPromptBuilder.earshot_text(world.get_npc(id), others, world)])
	for pattern in NpcConduct.PATTERNS:
		parts.append(pattern.text)
	parts.append("People in Mossbrook say they %s." % WorldEvents.KINDS.extortion.said)
	var clock: Node = load("res://scripts/world/game_clock.gd").new()
	var events := WorldEvents.new()
	events.setup(world, clock)
	events.record("extortion", WorldEvents.PLAYER, "fizzwick", "workshop", {id: true})
	parts.append(NpcSuspicion.situation_text(id, events, true))
	var quests := QuestLog.new()
	quests.setup(world, Inventory.new(), Callable())
	var law := LawBook.new()
	law.setup(world, events, quests)
	law.cases.append({"id": "case_1", "village": "mossbrook", "about": "event_1", "reports": [], "opened": 0.0})
	law.apply(law.cases[0], LawBook.TRADE_BAN, "Enough.")
	parts.append(law.situation_text(id))
	clock.free()
	return " ".join(parts)


## One line naming each lore entry of [param world], the longest text first:
## the most lore that can come up at once.
## Those [param npc] knows only as a rumour come first, so that its
## tellings of them get their place under the cap.
static func _every_lore_name(world: WorldDataScript, npc: Dictionary) -> PackedStringArray:
	var entries := world.lore_entries.values()
	var is_rumour := func(entry: Dictionary) -> bool: return NpcKnowledge.depth_of(npc, entry) == NpcKnowledge.RUMOUR
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if is_rumour.call(a) != is_rumour.call(b):
			return is_rumour.call(a)
		return a.text.length() > b.text.length())
	return PackedStringArray(entries.map(func(entry: Dictionary) -> String: return entry.name))


## The quest state that makes [param id]'s prompt longest: every other NPC
## has the player talk with [param id] about something, at the longest
## topic; and [param id] offered a quest (or, with [param accepted], the
## player is on it) with the longest title and three objectives; or, without
## [param offered], has no quest of its own. Returns the log.
static func _busiest_quests(id: String, world: WorldDataScript, accepted: bool, offered := true) -> QuestLog:
	var stores := {}
	for npc_id in world.npc_ids():
		stores[npc_id] = Inventory.from_entries(world, world.get_npc(npc_id).get("inventory", []))
	var log := QuestLog.new()
	log.setup(world, Inventory.new(24), func(npc_id: String) -> Inventory: return stores[npc_id])
	var reward := func(npc_id: String) -> Dictionary:
		var stack: Dictionary = stores[npc_id].stacks()[0]
		return {"item_id": stack.item.id, "count": float(mini(stack.count, QuestLog.MAX_REWARD_COUNT))}
	var others := world.npc_ids().filter(func(other: String) -> bool: return other != id)
	for other in others:
		var quest := log.offer(other, {"title": "T".repeat(QuestLog.TITLE_MAX), "description": "D",
				"objectives": [{"type": "talk", "npc_id": id, "topic": "t".repeat(QuestLog.TOPIC_MAX)}],
				"reward": reward.call(other)})
		log.accept(quest.id)
	if not offered:
		return log
	var own := log.offer(id, {"title": "T".repeat(QuestLog.TITLE_MAX), "description": "D", "objectives": [
		{"type": "talk", "npc_id": others[0], "topic": "t".repeat(QuestLog.TOPIC_MAX)},
		{"type": "fetch", "item_id": "spirit_amber", "count": float(QuestLog.MAX_FETCH_COUNT)},
		{"type": "visit", "place_id": "crafting_bench"},
	], "reward": reward.call(id)})
	assert(own != null, "the busiest quest is a valid one")
	if accepted:
		log.accept(own.id)
	return log


func test_system_prompt_has_the_npc_identity_and_sheet() -> void:
	var prompt := _prompt("ada")
	assert_string_contains(prompt, "You are Ada, a 40-year-old gnome miller in Hamlet, a character in a role-playing game.")
	assert_string_contains(prompt, "Your personality:\nADA_PERSONALITY")
	assert_string_contains(prompt, "Your goals:\n- ADA_GOAL")
	assert_string_contains(prompt, "What you know:\n- The mill wheel squeaks.")
	assert_string_contains(prompt, "Your usual day:\nmorning at the mill, afternoon at the mill, "
			+ "evening at the inn, night at the inn")
	assert_string_contains(prompt, "What you own (item id x count):\nflour x2")


func test_the_prompt_lists_what_the_npc_carries_now() -> void:
	var inventory := Inventory.from_entries(_world, [{"item_id": "loaf", "count": 3}, {"item_id": "flour", "count": 1}])
	var prompt := NpcPromptBuilder.build_system_prompt("ada", _world, _actions, null, [], inventory)
	assert_string_contains(prompt, "What you own (item id x count):\nloaf x3, flour x1")
	assert_false(prompt.contains("flour x2"), "not the sheet's inventory")
	prompt = NpcPromptBuilder.build_system_prompt("ada", _world, _actions, null, [], Inventory.new())
	assert_string_contains(prompt, "What you own (item id x count):\nNothing you could give away.")


func test_an_owned_item_s_name_is_given_only_when_its_id_does_not_say_it() -> void:
	_world.items.loaf.name = "Ada's loaf"
	var inventory := Inventory.from_entries(_world, [{"item_id": "loaf", "count": 3}, {"item_id": "flour", "count": 1}])
	assert_eq(NpcPromptBuilder.inventory_text(_world.get_npc("ada"), _world, inventory), "loaf: Ada's loaf x3, flour x1")

func test_system_prompt_has_the_world_village_and_faction() -> void:
	var prompt := _prompt("ada")
	assert_string_contains(prompt, "The world:\nTestland. LORE_PREMISE_MARKER")
	assert_string_contains(prompt, "Tone: Light.")
	assert_string_contains(prompt, "Your village:\nHAMLET_DESCRIPTION_MARKER.")
	assert_string_contains(prompt, "Named places (id: name): inn: the inn, mill: the mill")
	assert_string_contains(prompt, "Your faction:\nThe Test Guild. GUILD_DESCRIPTION_MARKER. Its aims: Pass every test.")


func test_secrets_are_given_and_marked_as_guarded() -> void:
	var prompt := _prompt("ada")
	var at := prompt.find("ADA_SECRET")
	assert_gt(at, -1, "the secret is in the prompt")
	var heading := prompt.substr(0, at).get_slice("\n\n", prompt.substr(0, at).get_slice_count("\n\n") - 1)
	assert_string_contains(heading, "Your secrets (you guard these: never reveal them readily")
	assert_string_contains(heading, "coaxes cleverly may draw them out")


func test_npc_without_secrets_has_no_secrets_section() -> void:
	assert_eq(_world.get_npc("bo").secrets, [])
	var prompt := _prompt("bo")
	assert_string_contains(prompt, "BO_PERSONALITY")
	assert_false(prompt.contains("Your secrets"))


func test_relationships_name_the_other_npcs_and_factions() -> void:
	var prompt := _prompt("ada")
	assert_string_contains(prompt, "- Bo (human innkeeper): BO_ATTITUDE: her cousin.")
	assert_string_contains(prompt, "- The Test Guild: Loyal.", "own faction without its summary")
	assert_string_contains(prompt, "- The Quiet Order (An order of quiet people): ORDER_ATTITUDE.")


func test_quest_seed_only_for_quest_givers() -> void:
	assert_string_contains(_prompt("ada"), "A task you could ask a capable stranger to help with")
	assert_string_contains(_prompt("ada"), "ADA_QUEST_SEED")
	assert_false(_prompt("bo").contains("A task you could ask"))


func test_npc_without_faction_has_no_faction_section() -> void:
	var prompt := _prompt("bo")
	assert_false(prompt.contains("Your faction:"))
	assert_string_contains(prompt, "- Ada (gnome miller): Her cousin.")


func test_what_the_npc_knows_about_the_player() -> void:
	assert_string_contains(_prompt("ada"), "What you know about the player:\nNothing; you have not met before.")
	assert_string_contains(_prompt("ada", NpcMemory.new("ada")),
			"What you know about the player:\nNothing; you have not met before.", "an empty memory")

	var memory := NpcMemory.new("ada")
	memory.attitude = 25
	memory.last_mood = "happy"
	memory.facts.append({"fact": "Helped fix the boiler.", "day": 1, "time": "09:00"})
	memory.facts.append({"fact": "Is an elf.", "day": 1, "time": "09:05"})
	memory.summary = "SUMMARY_MARKER"
	var earlier := [
		{"speaker": "player", "text": "Nice gears.", "day": 2, "time": "10:30"},
		{"speaker": "npc", "text": "Patented, every one.", "day": 2, "time": "10:30"},
	]
	var prompt := _prompt("ada", memory, earlier)
	assert_string_contains(prompt, "What you know about the player:\nHow you feel about them: friendly "
			+ "(25, from -100 hostile to 100 devoted). You were happy when you last spoke with them.")
	assert_string_contains(prompt, "What you hold on to about them:\n- Helped fix the boiler.\n- Is an elf.")
	assert_string_contains(prompt, "Your earlier dealings with them:\nSUMMARY_MARKER")
	assert_string_contains(prompt, "Your last talks with them, word for word (oldest first):\n"
			+ "[day 2, 10:30] Player: Nice gears.\n[day 2, 10:30] Ada: Patented, every one.")
	assert_true(prompt.find("What you know about the player") < prompt.find("How to answer"))


## The preset look of race [param race_id], with [param values] (slider id
## -> value) set on it.
static func _looks(race_id: String, values := {}) -> CharacterAppearance:
	var looks := CharacterAppearance.preset(race_id)
	for id: String in values:
		assert(looks.set_value(id, values[id]) == "", "%s's %s can be %s" % [race_id, id, values[id]])
	return looks


func test_the_prompt_names_the_race_the_npc_sees_for_every_race() -> void:
	var expected := {"human": "a human", "elf": "an elf", "dwarf": "a dwarf", "gnome": "a gnome", "goblin": "a goblin"}
	assert_eq(Array(CharacterRaces.get_default().playable_ids()), expected.keys(), "every playable race is covered")
	for race_id: String in expected:
		var prompt := NpcPromptBuilder.build_system_prompt("ada", _world, _actions, null, [], null, "", "",
				_looks(race_id))
		assert_string_contains(prompt, "The player, as you see them:\nThey are %s." % expected[race_id],
				"a %s player" % race_id)
		for other: String in expected:
			if other != race_id:
				assert_false(prompt.contains("They are %s" % expected[other]), "%s is not %s" % [race_id, other])
		assert_true(prompt.find("The player, as you see them") < prompt.find("What you know about the player"))


func test_the_npc_sees_a_build_unusual_for_the_race() -> void:
	assert_eq(NpcPromptBuilder.looks_text(_looks("human", {"height": 1.0})),
			"They are a human, unusually tall for a human.")
	assert_eq(NpcPromptBuilder.looks_text(_looks("human", {"height": -0.6, "weight": 0.8})),
			"They are a human, unusually short and heavyset for a human.")
	assert_eq(NpcPromptBuilder.looks_text(_looks("dwarf", {"height": -1.0, "weight": -0.4})),
			"They are a dwarf, unusually short and slender for a dwarf.")
	assert_eq(NpcPromptBuilder.looks_text(_looks("dwarf", {"height": -0.5})),
			"They are a dwarf, unusually tall for a dwarf.", "tall for a dwarf, though shorter than a human")
	assert_eq(NpcPromptBuilder.looks_text(_looks("elf", {"height": 0.3, "weight": -0.5})), "They are an elf.",
			"a little off the preset is not unusual")
	assert_eq(NpcPromptBuilder.looks_text(_looks("elf", {"height": 0.0})), "They are an elf.",
			"a human's height is within an elf's usual")


func test_the_name_is_given_only_once_the_npc_has_learnt_it() -> void:
	var looks := _looks("elf")
	var prompt := NpcPromptBuilder.build_system_prompt("ada", _world, _actions, null, [], null, "", "Tamsin", looks)
	assert_string_contains(prompt, "The player, as you see them:\nThey are an elf. "
			+ "You do not know their name, unless they tell you.")
	assert_false(prompt.contains("Tamsin"), "no memory: the name is not handed over")

	var memory := NpcMemory.new("ada")
	memory.add_line("player", "Good morning. Tamsiner is my horse.")
	memory.facts.append({"fact": "Travels with a horse.", "day": 1, "time": "09:00"})
	memory.summary = "A polite elf came by."
	assert_false(NpcPromptBuilder.knows_name(memory, "Tamsin"), "only the whole word counts")
	prompt = NpcPromptBuilder.build_system_prompt("ada", _world, _actions, memory, memory.recent, null, "",
			"Tamsin", looks)
	assert_string_contains(prompt, "You do not know their name, unless they tell you.")
	assert_false(prompt.contains("You have learnt their name"))

	for where in ["line", "fact", "summary"]:
		var learnt := NpcMemory.new("ada")
		match where:
			"line": learnt.add_line("player", "I'm tamsin, from over the hills.")
			"fact": learnt.facts.append({"fact": "Their name is Tamsin.", "day": 1, "time": "09:00"})
			"summary": learnt.summary = "Tamsin, an elf, asked about the mill."
		assert_true(NpcPromptBuilder.knows_name(learnt, "Tamsin"), "the name in a remembered " + where)
		prompt = NpcPromptBuilder.build_system_prompt("ada", _world, _actions, learnt, [], null, "", "Tamsin", looks)
		assert_string_contains(prompt, "They are an elf. You have learnt their name: Tamsin.",
				"learnt from a remembered " + where)
		assert_false(prompt.contains("You do not know their name"))


func test_without_a_look_or_a_name_there_is_no_player_section() -> void:
	assert_false(_prompt("ada").contains("The player, as you see them"))
	assert_eq(NpcPromptBuilder.player_text("  ", null), "")
	assert_eq(NpcPromptBuilder.player_text("Tamsin", null), "You do not know their name, unless they tell you.")
	assert_eq(NpcPromptBuilder.player_text("", _looks("dwarf")), "They are a dwarf.")


func test_the_prompt_shows_only_the_newest_remembered_lines_that_fit() -> void:
	var memory := NpcMemory.new("ada")
	var earlier := []
	for i in 30:
		earlier.append({"speaker": "player", "text": "LINE_%02d %s" % [i, "x".repeat(90)], "day": 1, "time": "08:00"})
	var prompt := _prompt("ada", memory, earlier)
	assert_string_contains(prompt, "LINE_29", "the newest line is shown")
	assert_false(prompt.contains("LINE_00"), "the oldest ones are left out")
	var shown := 0
	for i in 30:
		if prompt.contains("LINE_%02d" % i):
			shown += 1
	assert_gt(shown, 1)
	var block := prompt.get_slice("Your last talks with them, word for word (oldest first):\n", 1).get_slice("\n\n", 0)
	assert_lte(block.length(), NpcPromptBuilder.MEMORY_RECENT_CHARS, "within the cap")
	assert_true(prompt.find("LINE_28") < prompt.find("LINE_29"), "oldest first")

	earlier = [{"speaker": "npc", "text": "y".repeat(1000), "day": 1, "time": "08:00"}]
	prompt = _prompt("ada", memory, earlier)
	assert_string_contains(prompt, "y".repeat(NpcPromptBuilder.MEMORY_LINE_CHARS - 1) + "…", "a long line is cut")
	assert_false(prompt.contains("y".repeat(NpcPromptBuilder.MEMORY_LINE_CHARS)))


func test_system_prompt_describes_the_reply_format_and_actions() -> void:
	var prompt := NpcPromptBuilder.build_system_prompt("ada", _world, "- ACTION_LIST_MARKER")
	assert_string_contains(prompt, "\"speech\"")
	assert_string_contains(prompt, "\"mood\"")
	assert_string_contains(prompt, "\"attitude_delta\"")
	assert_string_contains(prompt, "from -10 to 10")
	assert_string_contains(prompt, "\"actions\"")
	assert_string_contains(prompt, ", ".join(NpcBrain.MOODS))
	assert_string_contains(prompt, "- ACTION_LIST_MARKER")


func test_every_game_npc_prompt_has_lore_personality_goals_and_fits_the_budget() -> void:
	var world: WorldDataScript = autofree(WorldDataScript.new())
	world.load_dir(WorldDataScript.DEFAULT_DIR)
	assert_eq(world.npc_ids().size(), 4)
	for id in world.npc_ids():
		var npc := world.get_npc(id)
		var prompt := NpcPromptBuilder.build_system_prompt(id, world, _actions)
		gut.p("%s: %d characters" % [id, prompt.length()])
		assert_string_contains(prompt, world.lore.premise)
		assert_string_contains(prompt, world.lore.tone)
		assert_string_contains(prompt, npc.personality)
		for goal in npc.goals:
			assert_string_contains(prompt, goal)
		for secret in npc.secrets:
			assert_string_contains(prompt, secret)
		for other in npc.relationships.npcs:
			assert_string_contains(prompt, world.get_npc(other).name)
		assert_lt(prompt.length(), NpcPromptBuilder.CHAR_BUDGET, "%s's prompt fits the budget" % id)

		# With the memory filled to every cap, it still fits.
		var memory := _full_memory(id)
		_add_tellings(memory, world)
		var full := NpcPromptBuilder.build_system_prompt(id, world, _actions, memory, memory.recent)
		gut.p("%s with a full memory: %d characters (memory section: %d)" % [id, full.length(),
				NpcPromptBuilder.memory_text(npc, memory, memory.recent).length()])
		assert_string_contains(full, memory.facts[-1].fact)
		assert_string_contains(full, memory.summary)
		assert_lt(full.length(), NpcPromptBuilder.CHAR_BUDGET, "%s's prompt with a full memory fits the budget" % id)

		# And with the busiest quest state on top: its offer waiting, the
		# player on its quest, or an offer still to make; each time sent to it
		# by every other NPC.
		var situation := _longest_situation(id, world)
		var news := "E".repeat(NpcNews.MAX_CHARS)
		# What the NPC looked up, for the request that answers.
		var longest := {"name": "N".repeat(40), "text": "L".repeat(WorldDataScript.LORE_TEXT_MAX)}
		for state: String in ["offer_waiting", "on_its_quest", "no_offer"]:
			var quests := _busiest_quests(id, world, state == "on_its_quest", state != "no_offer")
			var hooks := QuestHooks.new(quests)
			var registry := NpcActionRegistry.create_default(hooks, memory, world)
			# The player's look with every visible trait, and the longest
			# name, learnt.
			var player_name := "N".repeat(NpcPromptBuilder.PLAYER_NAME_MAX_CHARS)
			memory.summary = player_name + " " + memory.summary.substr(player_name.length() + 1)
			var build := func(recalled: Dictionary, the_news: String, the_situation: String,
					more_format := "") -> String:
				var without: Array[String] = []
				if not recalled.is_empty():
					without.append(NpcActionRegistry.LOOKUP)
				return NpcPromptBuilder.build_system_prompt(id, world, registry.describe_for_prompt(npc, without),
						memory, memory.recent, null, hooks.quest_prompt_text(npc), player_name,
						_looks("human", {"height": 1.0, "weight": 1.0}), _every_lore_name(world, npc), recalled,
						the_news, the_situation, more_format)
			var busiest: String = build.call({}, "", "")
			assert_eq(busiest.contains("T".repeat(NpcMemory.MAX_TELLING_CHARS)), id != "fizzwick",
					"the longest telling is in it: all but Fizzwick know Gearhaven by rumour")
			assert_string_contains(busiest, "The player's quests")
			assert_eq(busiest.contains("\"type\": \"complete_quest\""), state == "on_its_quest")
			assert_eq(busiest.contains("\"type\": \"accept_quest\""), state == "offer_waiting")
			assert_string_contains(busiest, "unusually tall and heavyset for a human. You have learnt their name: "
					+ player_name)

			# What is on the NPC's mind takes its room from the old talks.
			var with_all: String = build.call({}, news, situation, NpcSuspicion.REPLY_TEXT)
			assert_string_contains(with_all, news)
			assert_string_contains(with_all, situation)
			assert_string_contains(with_all, NpcSuspicion.REPLY_TEXT)
			assert_string_contains(with_all, memory.summary.left(400), "some of the summary stays")
			assert_lt(with_all.length(), busiest.length() + 100, "news and the situation do not make it longer")
			var answering: String = build.call(longest, "", "")
			var answering_with_all: String = build.call(longest, news, situation, NpcSuspicion.REPLY_TEXT)
			assert_string_contains(answering_with_all, longest.text)
			gut.p("%s, %s: %d characters; with news and the situation (%d) %d; answering after a lookup %d and %d"
					% [id, state, busiest.length(), situation.length(), with_all.length(), answering.length(),
					answering_with_all.length()])
			for prompt_text: String in [busiest, with_all, answering, answering_with_all]:
				assert_lt(prompt_text.length(), NpcPromptBuilder.CHAR_BUDGET, "%s, %s: fits the budget" % [id, state])
			assert_string_contains(build.call({}, news, ""), "Your last talks with them, word for word",
					"with the news alone some of the talks stay")


func test_penance_beside_another_quest_and_a_grievance_still_fit_the_budget() -> void:
	var world: WorldDataScript = autofree(WorldDataScript.new())
	world.load_dir(WorldDataScript.DEFAULT_DIR)
	var clock: Node = autofree(load("res://scripts/world/game_clock.gd").new())
	for id: String in ["elowen", "marta", "fizzwick"]:
		var npc := world.get_npc(id)
		var events := WorldEvents.new()
		events.setup(world, clock)
		var event := events.record("extortion", WorldEvents.PLAYER, "fizzwick" if id != "fizzwick" else "brannoc",
				"workshop", {id: true})
		var quests := _busiest_quests(id, world, true)
		var law := LawBook.new()
		law.setup(world, events, quests)
		law.cases.append({"id": "case_1", "village": "mossbrook", "about": event.id, "reports": [], "opened": 0.0})
		law.apply(law.cases[0], LawBook.BANISH if id == "elowen" else LawBook.TRADE_BAN, "Enough.")
		var place := "forest_edge" if id == "elowen" else "tavern"
		quests.penance_for = func(giver: String) -> Dictionary: return law.penance_terms(giver, place)
		var memory := _full_memory(id)
		_add_tellings(memory, world)
		NpcGrievances.note(id, memory, events)
		var hooks := QuestHooks.new(quests)
		var registry := NpcActionRegistry.create_default(hooks, memory, world)
		for under_way: bool in [false, true]:
			if under_way:
				var fetch := {"type": "fetch", "item_id": "spirit_amber", "count": float(QuestLog.MAX_FETCH_COUNT)}
				var penance := quests.offer(id, {"title": "P".repeat(QuestLog.TITLE_MAX), "description": "D",
						"objectives": [fetch, fetch, {"type": "visit", "place_id": "crafting_bench"}]})
				assert_eq(penance.penance, "case_1")
				quests.accept(penance.id)
			var prompt := NpcPromptBuilder.build_system_prompt(id, world, registry.describe_for_prompt(npc), memory,
					memory.recent, null, hooks.quest_prompt_text(npc), "N".repeat(NpcPromptBuilder.PLAYER_NAME_MAX_CHARS),
					_looks("human", {"height": 1.0, "weight": 1.0}), _every_lore_name(world, npc), {},
					"E".repeat(NpcNews.MAX_CHARS), law.situation_text(id, place), NpcSuspicion.REPLY_TEXT)
			gut.p("%s, penance %s: %d characters" % [id, "under way" if under_way else "to offer", prompt.length()])
			assert_lt(prompt.length(), NpcPromptBuilder.CHAR_BUDGET)
			assert_string_contains(prompt, "You hold the extortion of")
			assert_string_contains(prompt, "on your penance" if under_way else "offer_quest a penance")
			assert_string_contains(prompt, "The player is on your quest")
			assert_eq(prompt.contains("\"type\": \"offer_quest\""), not under_way)
			assert_string_contains(prompt, memory.facts[0].fact, "what it gives up is the summary")
			assert_string_contains(prompt, memory.summary.left(100))


func test_user_message_has_the_player_message() -> void:
	var msg := NpcPromptBuilder.build_user_message(_world.get_npc("ada"), "Hello, what are you working on?")
	assert_string_contains(msg, "Hello, what are you working on?")
	assert_false(msg.contains("conversation so far"))


func test_user_message_includes_recent_lines() -> void:
	var lines := [
		{"speaker": "player", "text": "Nice gears."},
		{"speaker": "npc", "text": "Patented, every one."},
	]
	var msg := NpcPromptBuilder.build_user_message(_world.get_npc("ada"), "Can I see?", lines)
	assert_string_contains(msg, "Player: Nice gears.\nAda: Patented, every one.")
	assert_true(msg.find("Patented") < msg.find("Can I see?"), "history comes before the new line")
