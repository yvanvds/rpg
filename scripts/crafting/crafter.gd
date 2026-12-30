class_name Crafter
extends RefCounted
## AI-judged crafting (docs/design/crafting.md): the player picks
## materials from their pack and describes what they try to make; the
## runtime AI judges whether it works and what comes out, and the engine
## holds the result to the game's rules (CraftingRules) before it changes
## the pack.
##
## [codeblock]
## var crafter := Crafter.new(WorldData, AI.provider)
## var outcome: CraftOutcome = await crafter.craft(player.inventory, player.recipe_book,
##         {"brass_cog": 1, "glowmoss": 1}, "goggles to see in the dark")
## [/codeblock]
##
## A successful craft removes the consumed materials, adds the item and
## records a recipe in the recipe book. A failed one (the AI says it does
## not work, the reply is unusable, the provider fails) keeps every
## material. A known recipe is made again with [method craft_known], with no
## AI call.
##
## The judgement is its own prompt, separate from the NPCs', on the tier in
## the "rpg/crafting/tier" project setting ("smart" by default), and its
## system prompt stays under [constant CHAR_BUDGET].

const WorldDataScript := preload("res://scripts/world/world_data.gd")

const SETTING_TIER := "rpg/crafting/tier"
## The most characters the system prompt and the user message may have
## together, with every material chosen (about 3,000 tokens). A test holds
## the authored data to it. It was 9,000 until #76 (docs/design/crafting.md).
const CHAR_BUDGET := 12000
## The longest intent the player can type.
const INTENT_MAX := 300

## The reply format. Values the engine checks itself (the base type, stat
## keys, the tint, counts) are plain strings and numbers here, so one bad
## value is cleaned on its own instead of failing the whole reply.
## "item" is required, and null on a failure: while it could be left out, the
## smart tier left it out of nearly half its successes too (#190).
const RESPONSE_SCHEMA := {
	"type": "object",
	"properties": {
		"success": {"type": "boolean"},
		"flavour_text": {"type": "string"},
		"item": {
			"type": ["object", "null"],
			"properties": {
				"base_type": {"type": "string"},
				"name": {"type": "string"},
				"description": {"type": "string"},
				"tint": {"type": "string"},
				"tints": {
					"type": "object",
					"properties": {
						"primary": {"type": "string"},
						"secondary": {"type": "string"},
						"trim": {"type": "string"},
					},
				},
				"tier": {"type": "number"},
				"stats": {"type": "object", "additionalProperties": {"type": "number"}},
				"consumed": {
					"type": "array",
					"items": {
						"type": "object",
						"properties": {"material_id": {"type": "string"}, "count": {"type": "number"}},
						"required": ["material_id", "count"],
					},
				},
			},
			"required": ["base_type", "name", "description", "tint", "stats", "consumed"],
		},
	},
	"required": ["success", "flavour_text", "item"],
	"additionalProperties": false,
}

## Shown when the AI could not be asked or its reply could not be read.
const ERROR_LINE := "The bench sputters, coughs a puff of steam and stops. Your materials are untouched; try again."

## The world data materials and base types come from.
var world: WorldDataScript
var provider: AiProvider
## "fast" or "smart" (AiProvider.TIER_FAST / TIER_SMART).
var tier := AiProvider.TIER_SMART
## Per-request timeout; 0 or less uses the provider's default.
var timeout_sec := 0.0
## How many AI requests this crafter has made (a known recipe makes none).
var requests_made := 0


func _init(world_data: WorldDataScript, ai_provider: AiProvider) -> void:
	world = world_data
	provider = ai_provider
	tier = str(ProjectSettings.get_setting(SETTING_TIER, AiProvider.TIER_SMART))
	if not AiProvider.TIERS.has(tier):
		push_warning("unknown tier \"%s\" in %s; using smart" % [tier, SETTING_TIER])
		tier = AiProvider.TIER_SMART


## Asks the AI to judge making [param intent] from [param chosen]
## ([code]{material id: count}[/code], materials in [param inventory]), and
## applies the judgement: on success the consumed materials leave the
## inventory, the item goes in, and [param book] records the recipe. Must be
## awaited. Never raises; see CraftOutcome.
func craft(inventory: Inventory, book: RecipeBook, chosen: Dictionary, intent: String) -> CraftOutcome:
	chosen = CraftingRules.clean_counts(chosen)
	intent = intent.strip_edges().left(INTENT_MAX)
	var problem := check_choice(inventory, chosen)
	if problem == "" and intent == "":
		problem = "Describe what you are trying to make."
	if problem != "":
		return _error(problem, problem)

	requests_made += 1
	var result: AiResult = await provider.request(build_system_prompt(), build_user_message(chosen, intent),
			tier, RESPONSE_SCHEMA, timeout_sec)
	if not result.ok or not result.json is Dictionary:
		var outcome := _error(ERROR_LINE, result.error if not result.ok else "reply is not a JSON object")
		outcome.duration_sec = result.duration_sec
		return outcome
	var outcome := CraftingRules.resolve_reply(result.json, chosen, world)
	outcome.duration_sec = result.duration_sec
	for note in outcome.notes:
		print("[Crafter] %s" % note)
	if outcome.success:
		outcome.item.id = book.unique_item_id(outcome.item)
		if not _apply(inventory, outcome):
			return outcome
		book.add(chosen, outcome.consumed, outcome.item, intent)
	return outcome


## Makes [param recipe] (from a RecipeBook) again: takes its consumed
## materials out of [param inventory] and puts its item in. No AI call.
func craft_known(inventory: Inventory, recipe: Dictionary) -> CraftOutcome:
	var outcome := CraftOutcome.new()
	outcome.from_recipe = true
	outcome.item = RecipeBook.make_item(recipe)
	outcome.consumed = recipe.get("consumed", {}).duplicate()
	outcome.budget = CraftingRules.power_budget(outcome.consumed, world)
	if outcome.item == null:
		return _error(ERROR_LINE, "the recipe's item cannot be read", outcome)
	var problem := check_choice(inventory, outcome.consumed)
	if problem != "":
		return _error(problem, problem, outcome)
	outcome.flavour_text = "You set to work the way you did before, and the bench turns out another %s." \
			% outcome.item.display_name
	if _apply(inventory, outcome):
		outcome.success = true
	return outcome


## Why [param chosen] cannot be crafted from [param inventory] (nothing
## chosen, not a material, not enough of it), or "".
func check_choice(inventory: Inventory, chosen: Dictionary) -> String:
	if CraftingRules.clean_counts(chosen).is_empty():
		return "Pick some materials first."
	for id in chosen:
		if int(chosen[id]) < 1:
			continue
		if world.get_material(str(id)).is_empty():
			return "%s is not a crafting material." % world.item_name(str(id))
		if not inventory.has(str(id), int(chosen[id])):
			return "You do not have %d × %s." % [int(chosen[id]), world.item_name(str(id))]
	return ""


## The system prompt: the world, the base item types and their stats, and
## how to judge and answer.
func build_system_prompt() -> String:
	var parts := PackedStringArray([
		"You are the crafting judge of a role-playing game. The player stands at a crafting bench with some "
				+ "materials and describes what they are trying to make. Judge, fairly and with imagination, "
				+ "whether it can work with those materials, and if it does, what comes out.",
	])
	var lore := world.lore
	if not lore.is_empty():
		parts.append("## The world\n%s. %s\n%s\n%s" % [lore.name, lore.premise, lore.balance,
				lore.magic_and_technology])
	var types := PackedStringArray()
	for id in world.base_types:
		var t: Dictionary = world.base_types[id]
		if not CraftingRules.can_be_crafted(t):
			continue
		types.append("- %s: %s %s Usage: %s. Stats: %s.%s" % [id, t.name, t.description,
				world.usages.get(t.usage, t.usage), ", ".join(t.stats), " Gear." if t.has("slot") else ""])
	parts.append("## Base item types (every crafted item is one of these)\n" + "\n".join(types))
	var stat_lines := PackedStringArray()
	for key in world.stats:
		stat_lines.append("%s (%s)" % [key, world.stats[key]])
	parts.append("## Stats\n" + "; ".join(stat_lines) + ".")
	parts.append("""## How to judge
- Success needs an intent the chosen materials could plausibly make, by their properties and the world's ways. Reward clever, grounded ideas; refuse what the materials could never do (nothing burns hot without something fiery, nothing glows without something luminous, no clockwork without mechanical parts). A vague or impossible intent fails.
- The item must be one of the base types above, the closest fit, with only that type's stats.
- The power budget comes with each request. The stat values together must not exceed it, and the item's tier must not exceed the highest tier of the materials it uses. Spend most of the budget only when the materials suit the item very well; a rough or makeshift item gets far less.
- "consumed" lists the materials used up (material id and count), a subset of those chosen; usually all of them.
- name: a short, evocative name (at most %d characters). description: one or two sentences in the world's voice (at most %d characters). tint: the item's main colour as "#rrggbb", from its materials.
- Gear (a type marked "Gear.") is worn and shows on the player, so also give "tints": "primary" (the main colour), "secondary" (linings, straps, the grip) and "trim" (rims, buckles, rivets), each "#rrggbb". Follow any colours the player asks for; otherwise take them from the materials.
- flavour_text: one to three sentences, in the second person, on what happens at the bench, whether it works or not.""" % [CraftingRules.NAME_MAX, CraftingRules.DESCRIPTION_MAX])
	parts.append("""## How to answer
Reply with one JSON object and nothing else:
{"success": true or false, "flavour_text": "...", "item": {"base_type": "<base type id>", "name": "...", "description": "...", "tint": "#rrggbb", "tints": {"primary": "#rrggbb", "secondary": "#rrggbb", "trim": "#rrggbb"}, "tier": <whole number>, "stats": {"<stat>": <number>}, "consumed": [{"material_id": "<id>", "count": <whole number>}]}}
"item" is null when success is false. Leave "tints" out when the item is not gear.""")
	return "\n\n".join(parts)


## The user message: the chosen materials, the power budget and the
## player's intent.
func build_user_message(chosen: Dictionary, intent: String) -> String:
	var lines := PackedStringArray(["Materials chosen (id: name, tier, properties, count; description):"])
	for id in chosen:
		var m := world.get_material(str(id))
		if m.is_empty():
			continue
		lines.append("- %s: %s, tier %d, %s, × %d; %s" % [id, m.name, int(m.tier), ", ".join(m.properties),
				int(chosen[id]), m.description])
	var budget := CraftingRules.power_budget(chosen, world)
	var top := CraftingRules.highest_tier(chosen, world)
	lines.append("")
	lines.append("Power budget: %d (the most the stat values may add up to), highest tier %d." % [budget, top])
	lines.append("If you consume only some of the materials, the budget is that of the consumed ones: each "
			+ "unit is worth %s by tier, capped at %s by the highest tier."
			% [_tier_table(CraftingRules.TIER_POINTS), _tier_table(CraftingRules.TIER_CAPS)])
	lines.append("")
	lines.append("What the player is trying to make: \"%s\"" % intent)
	return "\n".join(lines)


## Applies a successful outcome to [param inventory]: the consumed
## materials out, the item in. When the item does not fit, everything is
## put back and the outcome becomes a failure.
func _apply(inventory: Inventory, outcome: CraftOutcome) -> bool:
	var taken: Array[Dictionary] = []
	for id in outcome.consumed:
		var stacks := inventory.take(id, outcome.consumed[id])
		if stacks.is_empty():
			_put_back(inventory, taken)
			_error(ERROR_LINE, "%s is no longer in the pack" % id, outcome)
			return false
		taken.append_array(stacks)
	if not inventory.add(outcome.item, 1):
		_put_back(inventory, taken)
		_error("Your pack is full: make room before you craft.", "the pack is full", outcome)
		return false
	return true


## Puts [param taken] back, quietly: nothing new was acquired.
func _put_back(inventory: Inventory, taken: Array[Dictionary]) -> void:
	for stack in taken:
		inventory.add(stack.item, stack.count, false)


func _error(line: String, reason: String, outcome: CraftOutcome = null) -> CraftOutcome:
	if outcome == null:
		outcome = CraftOutcome.new()
	outcome.success = false
	outcome.flavour_text = line
	outcome.error = reason
	print("[Crafter] no craft: %s" % reason)
	return outcome


static func _tier_table(table: Dictionary) -> String:
	var parts := PackedStringArray()
	for t in table:
		parts.append("tier %d: %d" % [t, table[t]])
	return ", ".join(parts)
