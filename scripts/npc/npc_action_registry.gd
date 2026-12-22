class_name NpcActionRegistry
extends RefCounted
## The actions an NPC may propose, each with a validator and an apply function
## ("AI proposes, engine disposes", docs/design/runtime-ai.md).
##
## An action is a Dictionary from the model's reply: a "type" plus that type's
## params as sibling keys, e.g. [code]{"type": "walk_to", "target": "forge"}[/code].
## [method validate] checks it; only an action it accepts may be passed to
## [method apply]. Unknown types are rejected.
##
## [method create_default] registers the starting set: none, refuse,
## end_conversation, remember, lookup, walk_to, give_item, and the quest actions
## offer_quest, accept_quest, complete_objective and complete_quest. walk_to,
## give_item and the quest actions ask an NpcWorldHooks whether the world
## allows them; where the hooks cannot answer (the plain NpcWorldHooks),
## they are rejected as "not supported yet". end_conversation changes no game state: whoever runs the
## conversation (the Conversation UI) ends it when the action is accepted.
## remember adds a fact about the player to the NPC's NpcMemory;
## complete_quest adds one too, through remember's checks.
## lookup is checked against what the NPC knows (NpcKnowledge.find_topic)
## and changes no game state either: NpcBrain answers it with a second
## request.
##
## An action may register when it is available: the prompt lists only the
## actions available to the NPC now (accept_quest only while it has an
## offer waiting, and so on), which keeps the prompt short. It may also
## register a shorter description for when the long one is not needed:
## offer_quest has one for changing an offer that waits. An action that
## is not listed is still validated as usual if the model sends it.

## The action an NPC uses to end a conversation.
const END_CONVERSATION := "end_conversation"
## The action an NPC uses to keep a fact about the player.
const REMEMBER := "remember"
## The action an NPC uses to think back on a topic it knows in depth.
const LOOKUP := "lookup"

## The action an NPC uses to hand something to the player.
const GIVE_ITEM := "give_item"

## The quest actions.
const OFFER_QUEST := "offer_quest"
const ACCEPT_QUEST := "accept_quest"
const COMPLETE_OBJECTIVE := "complete_objective"
const COMPLETE_QUEST := "complete_quest"

## The hooks the world actions are checked against (create_default's).
var hooks: NpcWorldHooks

## type name -> {"description": String, "validate": Callable, "apply": Callable, "available": Callable}
var _types := {}


## Registers (or replaces) an action type.
## [param description] tells the model how to use it, e.g.
## [code]{"type": "refuse", "reason": "<why>"}: refuse what the player asked[/code].
## [param validate] is [code]func(action: Dictionary, npc: Dictionary) -> String[/code]
## returning "" to accept or the reason to reject.
## [param apply] is [code]func(action: Dictionary, npc: Dictionary) -> void[/code].
## [param available], when valid, is [code]func(npc: Dictionary) -> bool[/code]:
## whether to list the action in that NPC's prompt now.
## [param short_description], when given, takes the place of the description
## while [param short_when] ([code]func(npc: Dictionary) -> bool[/code]) is true.
func register(type_name: String, description: String, validate_fn: Callable, apply_fn: Callable,
		available_fn := Callable(), short_description := "", short_when := Callable()) -> void:
	_types[type_name] = {"description": description, "validate": validate_fn, "apply": apply_fn,
			"available": available_fn, "short_description": short_description, "short_when": short_when}


func has_type(type_name: String) -> bool:
	return _types.has(type_name)


func type_names() -> Array:
	return _types.keys()


## The registered actions as a bulleted list, for [param npc]'s system
## prompt: those available to it now (every one when [param npc] is empty),
## except the types in [param without].
func describe_for_prompt(npc := {}, without: Array[String] = []) -> String:
	var lines := PackedStringArray()
	for type_name in _types:
		if type_name in without:
			continue
		var available: Callable = _types[type_name].available
		if npc.is_empty() or not available.is_valid() or available.call(npc):
			var short_when: Callable = _types[type_name].short_when
			var short: bool = not npc.is_empty() and short_when.is_valid() and short_when.call(npc)
			lines.append("- " + str(_types[type_name].short_description if short else _types[type_name].description))
	return "\n".join(lines)


## Returns "" when [param action] may be applied for [param npc], otherwise
## the reason it is rejected.
func validate(action: Variant, npc: Dictionary) -> String:
	if not action is Dictionary:
		return "an action must be an object, got %s" % JSON.stringify(action)
	var type_name: Variant = action.get("type")
	if not type_name is String or type_name.strip_edges() == "":
		return "the action has no \"type\""
	if not _types.has(type_name):
		return "unknown action type \"%s\"" % type_name
	return str(_types[type_name].validate.call(action, npc))


## Applies an action that [method validate] accepted.
func apply(action: Dictionary, npc: Dictionary) -> void:
	_types[action.type].apply.call(action, npc)


## The ids a fetch objective may name, for the prompt: [param world]'s
## materials and ready-made goods. Gear (a base type with a slot) is left out to
## keep the prompt short: QuestLog still takes it, by id or name.
static func fetchable_ids(world: NpcKnowledge.WorldDataScript) -> PackedStringArray:
	var ids := PackedStringArray()
	if world != null:
		ids.append_array(world.materials.keys())
		for id: String in world.items:
			if not world.get_base_type(world.items[id].base_type).has("slot"):
				ids.append(id)
	return ids


## A registry with the starting actions, checked against [param hooks]
## (a plain NpcWorldHooks, which supports nothing yet, when null).
## remember facts go to [param memory]; without one, remember is rejected.
## lookup finds its topics in [param world], and offer_quest the ids to fetch;
## without one, lookup is rejected.
static func create_default(hooks: NpcWorldHooks = null, memory: NpcMemory = null,
		world: NpcKnowledge.WorldDataScript = null) -> NpcActionRegistry:
	if hooks == null:
		hooks = NpcWorldHooks.new()
	var noop := func(_action: Dictionary, _npc: Dictionary) -> void: pass
	var r := NpcActionRegistry.new()
	r.hooks = hooks

	# Not listed in an NPC's prompt, which says to send [] instead.
	r.register("none", "{\"type\": \"none\"}: do nothing besides talking",
			func(_action: Dictionary, _npc: Dictionary) -> String: return "",
			noop,
			func(_npc: Dictionary) -> bool: return false)

	r.register("refuse", "{\"type\": \"refuse\", \"reason\": \"<why>\"}: refuse what the player asked",
			func(action: Dictionary, _npc: Dictionary) -> String:
				return string_param_error(action, "reason"),
			noop)

	r.register(END_CONVERSATION, "{\"type\": \"%s\"}: end the conversation, when you will not " % END_CONVERSATION
			+ "talk further; \"speech\" is your last words",
			func(_action: Dictionary, _npc: Dictionary) -> String: return "",
			noop)

	r.register(REMEMBER, "{\"type\": \"%s\", \"fact\": \"<one fact about the player>\"}: " % REMEMBER
			+ "keep it for good, when it is worth it (their name, a promise, a deed, a wrong); at most %d characters" % NpcMemory.MAX_FACT_CHARS,
			func(action: Dictionary, _npc: Dictionary) -> String:
				return remember_error(action, memory),
			func(action: Dictionary, _npc: Dictionary) -> void:
				memory.add_fact(action.fact))

	r.register(LOOKUP, "{\"type\": \"%s\", \"topic\": \"<topic to look up>\"}: " % LOOKUP
			+ "recall a topic you know in depth, when the player asks how it is done (the details are not "
			+ "written here). \"speech\" is then one short line in your own way that names what was asked, said while "
			+ "you think; you answer right after",
			func(action: Dictionary, npc: Dictionary) -> String:
				var err := string_param_error(action, "topic")
				if err == "" and world == null:
					err = "lookup is " + NpcWorldHooks.NOT_SUPPORTED + " here"
				return err if err != "" else NpcKnowledge.topic_error(npc, world, action.topic),
			noop,
			func(npc: Dictionary) -> bool:
				return world != null and not NpcKnowledge.entries_at(npc, world, NpcKnowledge.DEEP).is_empty())

	r.register("walk_to", "{\"type\": \"walk_to\", \"target\": \"<place id>\"}: walk to a named place",
			func(action: Dictionary, npc: Dictionary) -> String:
				var err := string_param_error(action, "target")
				return err if err != "" else hooks.check_walk_to(npc, action.target),
			func(action: Dictionary, npc: Dictionary) -> void:
				hooks.apply_walk_to(npc, action.target))

	r.register(GIVE_ITEM,
			"{\"type\": \"%s\", \"item_id\": \"<item id>\", \"count\": <n, default 1>}: " % GIVE_ITEM
			+ "give the player some of what you own",
			func(action: Dictionary, npc: Dictionary) -> String:
				var err := string_param_error(action, "item_id")
				if err == "":
					err = count_param_error(action)
				return err if err != "" else hooks.check_give_item(npc, action.item_id, item_count(action)),
			func(action: Dictionary, npc: Dictionary) -> void:
				hooks.apply_give_item(npc, action.item_id, item_count(action)))

	var quest_available := func(type_name: String) -> Callable:
		return func(npc: Dictionary) -> bool: return hooks.quest_action_available(npc, type_name)
	# Compact JSON, and the fetchable ids in both descriptions: a quest for a
	# thing the NPC only knows by name is rejected when it guesses the id (#189).
	var fetchable := fetchable_ids(world)
	r.register(OFFER_QUEST,
			"{\"type\": \"%s\",\"title\":\"<a few words>\",\"description\":\"<a sentence or two>\"," % OFFER_QUEST
			+ "\"objectives\":[<1 to 3>],\"reward\":<reward>}: offer a task when it fits; they say yes or no. "
			+ "Objectives: {\"type\":\"fetch\",\"item_id\":\"<%s>\",\"count\":<1-10>} (they bring it), "
					% ("item or material" if fetchable.is_empty() else "one of " + "|".join(fetchable))
			+ "{\"type\":\"deliver\",\"item_id\":\"<item you own; you hand it over>\",\"npc_id\":\"<first name>\"}, "
			+ "{\"type\":\"visit\",\"place_id\":\"<id>\"}, "
			+ "{\"type\":\"talk\",\"npc_id\":\"<first name>\",\"topic\":\"<what about>\"}. "
			+ "Reward: {\"item_id\":\"<item you own>\",\"count\":<n>}, or a thing you make: {\"crafted\":"
			+ "{\"base_type\":\"<trinket, amulet, tool, food...>\",\"name\":\"...\",\"description\":\"...\","
			+ "\"tint\":\"#rrggbb\",\"stats\":{\"luck\":<n>}}}, stats at most %d in all" % QuestLog.REWARD_BUDGET,
			func(action: Dictionary, npc: Dictionary) -> String:
				return hooks.check_offer_quest(npc, action),
			func(action: Dictionary, npc: Dictionary) -> void:
				hooks.apply_offer_quest(npc, action),
			quest_available.call(OFFER_QUEST),
			"{\"type\": \"%s\",\"title\",\"description\",\"objectives\":[{\"type\":\"fetch|deliver|visit|talk\"," % OFFER_QUEST
			+ "\"item_id\",\"count\",\"npc_id\",\"place_id\",\"topic\" (what it needs)}],\"reward\":"
			+ "{\"item_id\",\"count\"}}: change the quest you offered, whole, when you both want it changed"
			+ ("" if fetchable.is_empty() else ". Fetch only: " + "|".join(fetchable)),
			func(npc: Dictionary) -> bool: return hooks.quest_action_available(npc, ACCEPT_QUEST))

	r.register(ACCEPT_QUEST,
			"{\"type\": \"%s\", \"quest_id\": \"<id>\"}: the player agreed in words to the quest you offered" % ACCEPT_QUEST,
			func(action: Dictionary, npc: Dictionary) -> String:
				var err := optional_string_param_error(action, "quest_id")
				return err if err != "" else hooks.check_accept_quest(npc, str(action.get("quest_id", ""))),
			func(action: Dictionary, npc: Dictionary) -> void:
				hooks.apply_accept_quest(npc, str(action.get("quest_id", ""))),
			quest_available.call(ACCEPT_QUEST))

	r.register(COMPLETE_OBJECTIVE,
			"{\"type\": \"%s\", \"quest_id\": \"<id>\"}: the player has talked with you about " % COMPLETE_OBJECTIVE
			+ "what another's quest sent them for",
			func(action: Dictionary, npc: Dictionary) -> String:
				var err := string_param_error(action, "quest_id")
				return err if err != "" else hooks.check_complete_objective(npc, action.quest_id),
			func(action: Dictionary, npc: Dictionary) -> void:
				hooks.apply_complete_objective(npc, action.quest_id),
			quest_available.call(COMPLETE_OBJECTIVE))

	r.register(COMPLETE_QUEST,
			"{\"type\": \"%s\", \"quest_id\": \"<id>\"}: the player did all your quest asked; " % COMPLETE_QUEST
			+ "the game gives them the reward",
			func(action: Dictionary, npc: Dictionary) -> String:
				var err := string_param_error(action, "quest_id")
				return err if err != "" else hooks.check_complete_quest(npc, action.quest_id),
			func(action: Dictionary, npc: Dictionary) -> void:
				var fact := hooks.turn_in_fact(npc, action.quest_id)
				hooks.apply_complete_quest(npc, action.quest_id)
				# The NPC keeps it in mind, through remember's checks.
				if fact != "" and remember_error({"fact": fact}, memory) == "":
					memory.add_fact(fact),
			quest_available.call(COMPLETE_QUEST))
	return r


## "" when action[key] is a non-blank string, otherwise why not.
static func string_param_error(action: Dictionary, key: String) -> String:
	if not action.has(key):
		return "missing \"%s\"" % key
	var value: Variant = action[key]
	if not value is String:
		return "\"%s\" must be a string, got %s" % [key, JSON.stringify(value)]
	if value.strip_edges() == "":
		return "\"%s\" is empty" % key
	return ""


## "" when the optional "count" is a whole number of at least 1.
static func count_param_error(action: Dictionary) -> String:
	if not action.has("count"):
		return ""
	var value: Variant = action["count"]
	var whole: bool = value is int or (value is float and is_finite(value) and value == floorf(value))
	if not whole or value < 1:
		return "\"count\" must be a whole number of at least 1, got %s" % JSON.stringify(value)
	return ""


## The action's "count" as an int, 1 when absent. Only for validated actions.
static func item_count(action: Dictionary) -> int:
	return int(action.get("count", 1))


## "" when the remember [param action]'s "fact" may go into [param memory],
## otherwise why not.
static func remember_error(action: Dictionary, memory: NpcMemory) -> String:
	if not action.has("fact"):
		return "missing \"fact\""
	var err := NpcMemory.fact_shape_error(action.fact)
	if err != "":
		return err
	return memory.check_fact(action.fact) if memory != null else "memory is " + NpcWorldHooks.NOT_SUPPORTED + " here"


## "" when the optional action[key] is absent or a non-blank string.
static func optional_string_param_error(action: Dictionary, key: String) -> String:
	return string_param_error(action, key) if action.has(key) else ""
