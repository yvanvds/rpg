class_name NpcBrain
extends RefCounted
## One NPC's side of a conversation: the NPC turn protocol.
##
## [codeblock]
## var brain := NpcBrain.new("fizzwick", WorldData, provider)
## var turn: NpcTurnResult = await brain.take_turn("Hello, what are you working on?")
## [/codeblock]
##
## A turn builds the prompts (NpcPromptBuilder) from the NPC's world data, asks the provider on the smart
## tier for a reply matching [constant RESPONSE_SCHEMA], then validates every
## proposed action with the NpcActionRegistry ("AI proposes, engine
## disposes", docs/DESIGN.md). Accepted actions are applied; rejected ones
## are dropped with a logged reason. A failed or unusable reply never raises:
## the turn falls back to a "seems lost in thought" line.
##
## With an NpcMemory ([member memory]), the NPC remembers the player across
## conversations: the prompt carries its memory, every exchange is added to
## the memory's recent lines, the remember action adds facts (when the
## registry was made with the same memory), and each turn moves the
## attitude by the reply's attitude_delta (or its mood), bounded by the
## memory. A brain lives as long as one conversation.
##
## The prompt lists only the actions available to the NPC now
## (NpcActionRegistry.describe_for_prompt), and what it knows of the
## player's quests (NpcWorldHooks.quest_prompt_text). With
## [member player_name] and [member player_looks], it says who the player
## appears to be (NpcPromptBuilder.player_text): their race, and their name
## only once the NPC has learnt it.

const MOODS: Array[String] = ["neutral", "happy", "annoyed", "angry", "sad", "afraid", "curious"]

## The reply format. Action params are not in the schema: each action's shape
## is checked by its validator, so one bad action is dropped on its own
## instead of failing the whole reply.
const RESPONSE_SCHEMA := {
	"type": "object",
	"properties": {
		"speech": {"type": "string"},
		"mood": {"type": "string", "enum": MOODS},
		"attitude_delta": {"type": "number"},
		"actions": {
			"type": "array",
			"items": {
				"type": "object",
				"properties": {"type": {"type": "string"}},
				"required": ["type"],
			},
		},
	},
	"required": ["speech", "mood", "actions"],
	"additionalProperties": false,
}

const DEFAULT_MAX_HISTORY := 12

## The NPC's id in [member world].
var npc_id: String
## The world data the NPC's context comes from (scripts/world/world_data.gd).
var world: NpcPromptBuilder.WorldDataScript
## The NPC's sheet from [member world]; what the action validators see.
var npc: Dictionary
var provider: AiProvider
var registry: NpcActionRegistry
## Recent conversation lines, oldest first:
## [code]{"speaker": "player" or "npc", "text": String}[/code].
var history: Array[Dictionary] = []
## How many lines [member history] keeps.
var max_history := DEFAULT_MAX_HISTORY
## Per-request timeout; 0 or less uses the provider's default.
var timeout_sec := 0.0
## What the NPC remembers of the player, or null for no memory.
var memory: NpcMemory
## What the NPC carries now (Npc.inventory), for the prompt; null lists its
## sheet's "inventory".
var inventory: Inventory
## The player's name (Player.character_name), for the prompt; it is shown
## only once [member memory] holds it. "" for none.
var player_name := ""
## How the player looks (Player.appearance), for the prompt; null says
## nothing of it.
var player_looks: CharacterAppearance

## The lines of [member memory] added in this conversation (they are in the
## user message, so the system prompt leaves them out).
var _own_lines: Array[Dictionary] = []
## Set by [method abandon_turn]: the turn running now will not be shown.
var _abandoned := false


## [param world_data] must hold an NPC with id [param id].
## The registry should be made with the same [param npc_memory]
## ([code]NpcActionRegistry.create_default(hooks, npc_memory)[/code]) for
## remember to work.
func _init(id: String, world_data: NpcPromptBuilder.WorldDataScript, ai_provider: AiProvider,
		action_registry: NpcActionRegistry = null, npc_memory: NpcMemory = null) -> void:
	npc_id = id
	world = world_data
	npc = world.get_npc(id)
	assert(not npc.is_empty(), "no NPC \"%s\" in the world data" % id)
	provider = ai_provider
	memory = npc_memory
	registry = action_registry if action_registry != null else NpcActionRegistry.create_default(null, memory)


## Runs one turn: the player says [param player_message], the NPC answers.
## Must be awaited.
##
## [param on_speech], when valid, is called as
## [code]func(speech_so_far: String)[/code] while the reply streams in, if the
## provider streams (see AiProvider.request). It is only a preview: the
## returned turn's speech is the one to keep (it may be a fallback line).
func take_turn(player_message: String, on_speech := Callable()) -> NpcTurnResult:
	var quests := registry.hooks.quest_prompt_text(npc) if registry.hooks != null else ""
	var heard := PackedStringArray([player_message])
	for i in range(history.size() - 1, -1, -1):
		heard.append(str(history[i].get("text", "")))
	var system_prompt := NpcPromptBuilder.build_system_prompt(npc_id, world, registry.describe_for_prompt(npc),
			memory, earlier_lines(), inventory, quests, player_name, player_looks, heard)
	var user_message := NpcPromptBuilder.build_user_message(npc, player_message, history)
	var on_partial := Callable()
	if on_speech.is_valid():
		var shown := [""]
		on_partial = func(json_so_far: String) -> void:
			var speech := partial_speech(json_so_far)
			if speech != shown[0]:
				shown[0] = speech
				on_speech.call(speech)
	var result: AiResult = await provider.request(system_prompt, user_message,
			AiProvider.TIER_SMART, RESPONSE_SCHEMA, timeout_sec, on_partial)
	var turn := resolve(result)
	_remember("player", player_message)
	if not turn.fallback:
		_remember("npc", turn.speech)
		# A fallback turn is not remembered: the player sends the line again.
		if memory != null:
			_own_lines.append(memory.add_line("player", player_message))
			# Speech the player never saw (the conversation was closed while
			# it came in) is not remembered either.
			if not _abandoned:
				_own_lines.append(memory.add_line("npc", turn.speech))
	_abandoned = false
	return turn


## Tells the brain that the turn running now will not be shown (the
## conversation was closed while the NPC was thinking). The turn still
## finishes: its accepted actions apply, and what the NPC made of the
## player's line (remember, attitude) is kept, since the NPC heard it. But
## the NPC's speech is not added to its memory: the player never heard it.
func abandon_turn() -> void:
	_abandoned = true


## The lines of [member memory]'s recent layer from before this
## conversation, oldest first; [] without a memory.
func earlier_lines() -> Array:
	if memory == null:
		return []
	return memory.recent.filter(func(line: Dictionary) -> bool:
		return not _own_lines.any(func(own: Dictionary) -> bool: return is_same(own, line)))


## Turns the provider's result into a turn: validates and applies the
## proposed actions, or falls back when the reply is unusable.
func resolve(result: AiResult) -> NpcTurnResult:
	var turn := NpcTurnResult.new()
	turn.duration_sec = result.duration_sec
	if not result.ok or not result.json is Dictionary:
		return _fall_back(turn, result.error if not result.ok else "reply is not a JSON object")
	var reply: Dictionary = result.json
	turn.reply = reply
	var speech := str(reply.get("speech", "")).strip_edges()
	if speech == "":
		return _fall_back(turn, "reply has no speech")
	turn.speech = speech
	turn.mood = str(reply.get("mood", "neutral"))
	if not MOODS.has(turn.mood):
		turn.mood = "neutral"

	for action in reply.get("actions", []):
		var reason := registry.validate(action, npc)
		if reason != "":
			turn.rejected.append({"action": action, "reason": reason})
			print("[NpcBrain] %s: dropped action %s: %s"
					% [NpcPromptBuilder.npc_display_name(npc), JSON.stringify(action), reason])
			continue
		registry.apply(action, npc)
		turn.accepted.append(action)
	if memory != null:
		turn.attitude_delta = memory.change_attitude(reply.get("attitude_delta"), turn.mood)
	return turn


## The "speech" string so far in [param json_so_far], the start of a reply
## that is still streaming in: everything decoded after
## [code]"speech": "[/code] up to its closing quote or the end of the text
## (an escape sequence cut off at the end is left out). "" when the speech
## has not started yet. Leading spaces are dropped. Pure.
static func partial_speech(json_so_far: String) -> String:
	var re := RegEx.create_from_string("\"speech\"\\s*:\\s*\"")
	var found := re.search(json_so_far)
	if found == null:
		return ""
	var out := ""
	var i := found.get_end()
	var n := json_so_far.length()
	while i < n:
		var c := json_so_far[i]
		if c == "\"":
			break
		if c != "\\":
			out += c
			i += 1
			continue
		if i + 1 >= n:
			break  # The escape is cut off.
		var e := json_so_far[i + 1]
		match e:
			"n":
				out += "\n"
			"t":
				out += "\t"
			"r":
				pass
			"b", "f":
				pass
			"u":
				if i + 6 > n:
					break
				out += char(json_so_far.substr(i + 2, 4).hex_to_int())
				i += 6
				continue
			_:
				out += e  # \" \\ \/
		i += 2
	return out.strip_edges(true, false)


## The line shown when the NPC's reply could not be used.
static func fallback_line(npc_context: Dictionary) -> String:
	return "%s seems lost in thought." % NpcPromptBuilder.npc_display_name(npc_context)


func _fall_back(turn: NpcTurnResult, why: String) -> NpcTurnResult:
	turn.fallback = true
	turn.error = why
	turn.speech = fallback_line(npc)
	turn.mood = "neutral"
	push_warning("NPC %s: unusable AI reply (%s)" % [NpcPromptBuilder.npc_display_name(npc), why])
	return turn


## Adds a line to the conversation the NPC sees, for something the player
## did rather than said ("(You accept the quest.)"); it is not added to
## the memory.
func note(text: String) -> void:
	_remember("player", text)


func _remember(speaker: String, text: String) -> void:
	history.append({"speaker": speaker, "text": text})
	while history.size() > max_history:
		history.pop_front()
