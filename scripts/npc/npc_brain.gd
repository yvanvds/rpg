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

const MOODS: Array[String] = ["neutral", "happy", "annoyed", "angry", "sad", "afraid", "curious"]

## The reply format. Action params are not in the schema: each action's shape
## is checked by its validator, so one bad action is dropped on its own
## instead of failing the whole reply.
const RESPONSE_SCHEMA := {
	"type": "object",
	"properties": {
		"speech": {"type": "string"},
		"mood": {"type": "string", "enum": MOODS},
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


## [param world_data] must hold an NPC with id [param id].
func _init(id: String, world_data: NpcPromptBuilder.WorldDataScript, ai_provider: AiProvider,
		action_registry: NpcActionRegistry = null) -> void:
	npc_id = id
	world = world_data
	npc = world.get_npc(id)
	assert(not npc.is_empty(), "no NPC \"%s\" in the world data" % id)
	provider = ai_provider
	registry = action_registry if action_registry != null else NpcActionRegistry.create_default()


## Runs one turn: the player says [param player_message], the NPC answers.
## Must be awaited.
func take_turn(player_message: String) -> NpcTurnResult:
	var system_prompt := NpcPromptBuilder.build_system_prompt(npc_id, world, registry.describe_for_prompt())
	var user_message := NpcPromptBuilder.build_user_message(npc, player_message, history)
	var result: AiResult = await provider.request(system_prompt, user_message,
			AiProvider.TIER_SMART, RESPONSE_SCHEMA, timeout_sec)
	var turn := resolve(result)
	_remember("player", player_message)
	if not turn.fallback:
		_remember("npc", turn.speech)
	return turn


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
	return turn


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


func _remember(speaker: String, text: String) -> void:
	history.append({"speaker": speaker, "text": text})
	while history.size() > max_history:
		history.pop_front()
