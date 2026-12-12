class_name NpcActionRegistry
extends RefCounted
## The actions an NPC may propose, each with a validator and an apply function
## ("AI proposes, engine disposes", docs/DESIGN.md).
##
## An action is a Dictionary from the model's reply: a "type" plus that type's
## params as sibling keys, e.g. [code]{"type": "walk_to", "target": "forge"}[/code].
## [method validate] checks it; only an action it accepts may be passed to
## [method apply]. Unknown types are rejected.
##
## [method create_default] registers the starting set: none, refuse,
## end_conversation, remember, walk_to, give_item and offer_quest. The last
## three ask an NpcWorldHooks whether the world allows them; where the hooks
## cannot answer (the plain NpcWorldHooks, and offer_quest everywhere for
## now), they are rejected as "not supported yet". end_conversation changes no game state: whoever runs the
## conversation (the Conversation UI) ends it when the action is accepted.
## remember adds a fact about the player to the NPC's NpcMemory.

## The action an NPC uses to end a conversation.
const END_CONVERSATION := "end_conversation"
## The action an NPC uses to keep a fact about the player.
const REMEMBER := "remember"

## type name -> {"description": String, "validate": Callable, "apply": Callable}
var _types := {}


## Registers (or replaces) an action type.
## [param description] tells the model how to use it, e.g.
## [code]{"type": "refuse", "reason": "<why>"}: refuse what the player asked[/code].
## [param validate] is [code]func(action: Dictionary, npc: Dictionary) -> String[/code]
## returning "" to accept or the reason to reject.
## [param apply] is [code]func(action: Dictionary, npc: Dictionary) -> void[/code].
func register(type_name: String, description: String, validate_fn: Callable,
		apply_fn: Callable) -> void:
	_types[type_name] = {"description": description, "validate": validate_fn, "apply": apply_fn}


func has_type(type_name: String) -> bool:
	return _types.has(type_name)


func type_names() -> Array:
	return _types.keys()


## The registered actions as a bulleted list, for the NPC's system prompt.
func describe_for_prompt() -> String:
	var lines := PackedStringArray()
	for type_name in _types:
		lines.append("- " + str(_types[type_name].description))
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


## A registry with the starting actions, checked against [param hooks]
## (a plain NpcWorldHooks, which supports nothing yet, when null).
## remember facts go to [param memory]; without one, remember is rejected.
static func create_default(hooks: NpcWorldHooks = null, memory: NpcMemory = null) -> NpcActionRegistry:
	if hooks == null:
		hooks = NpcWorldHooks.new()
	var noop := func(_action: Dictionary, _npc: Dictionary) -> void: pass
	var r := NpcActionRegistry.new()

	r.register("none", "{\"type\": \"none\"}: do nothing besides talking",
			func(_action: Dictionary, _npc: Dictionary) -> String: return "",
			noop)

	r.register("refuse", "{\"type\": \"refuse\", \"reason\": \"<why>\"}: refuse what the player asked",
			func(action: Dictionary, _npc: Dictionary) -> String:
				return string_param_error(action, "reason"),
			noop)

	r.register(END_CONVERSATION, "{\"type\": \"%s\"}: end the conversation, when you will not " % END_CONVERSATION
			+ "talk further (say your last words in \"speech\")",
			func(_action: Dictionary, _npc: Dictionary) -> String: return "",
			noop)

	r.register(REMEMBER, "{\"type\": \"%s\", \"fact\": \"<one fact about the player>\"}: " % REMEMBER
			+ "keep something about the player in mind for good (their name, a promise, a deed, a kindness or "
			+ "a wrong), when it is worth remembering; at most %d characters" % NpcMemory.MAX_FACT_CHARS,
			func(action: Dictionary, _npc: Dictionary) -> String:
				if not action.has("fact"):
					return "missing \"fact\""
				var err := NpcMemory.fact_shape_error(action.fact)
				if err != "":
					return err
				return memory.check_fact(action.fact) if memory != null else "memory is " + NpcWorldHooks.NOT_SUPPORTED + " here",
			func(action: Dictionary, _npc: Dictionary) -> void:
				memory.add_fact(action.fact))

	r.register("walk_to", "{\"type\": \"walk_to\", \"target\": \"<place id>\"}: walk to a named place",
			func(action: Dictionary, npc: Dictionary) -> String:
				var err := string_param_error(action, "target")
				return err if err != "" else hooks.check_walk_to(npc, action.target),
			func(action: Dictionary, npc: Dictionary) -> void:
				hooks.apply_walk_to(npc, action.target))

	r.register("give_item",
			"{\"type\": \"give_item\", \"item_id\": \"<item id>\", \"count\": <whole number, default 1>}: "
			+ "give the player some of what you own (by its item id)",
			func(action: Dictionary, npc: Dictionary) -> String:
				var err := string_param_error(action, "item_id")
				if err == "":
					err = count_param_error(action)
				return err if err != "" else hooks.check_give_item(npc, action.item_id, item_count(action)),
			func(action: Dictionary, npc: Dictionary) -> void:
				hooks.apply_give_item(npc, action.item_id, item_count(action)))

	r.register("offer_quest",
			"{\"type\": \"offer_quest\", \"quest_id\": \"<quest id>\"} or "
			+ "{\"type\": \"offer_quest\", \"description\": \"<the task, in a sentence>\"}: offer the player a quest",
			func(action: Dictionary, npc: Dictionary) -> String:
				var err := quest_param_error(action)
				return err if err != "" else hooks.check_offer_quest(npc,
						str(action.get("quest_id", "")), str(action.get("description", ""))),
			func(action: Dictionary, npc: Dictionary) -> void:
				hooks.apply_offer_quest(npc, str(action.get("quest_id", "")),
						str(action.get("description", ""))))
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


## "" when the action names a quest id or describes the quest (or both).
static func quest_param_error(action: Dictionary) -> String:
	if not action.has("quest_id") and not action.has("description"):
		return "needs \"quest_id\" or \"description\""
	for key in ["quest_id", "description"]:
		if action.has(key):
			var err := string_param_error(action, key)
			if err != "":
				return err
	return ""
