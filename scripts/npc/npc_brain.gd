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
## disposes", docs/design/runtime-ai.md). Accepted actions are applied; rejected ones
## are dropped with a logged reason. A failed or unusable reply never raises:
## the turn falls back to a "seems lost in thought" line.
##
## [b]Lookups.[/b] What the NPC knows in depth is not in its prompt
## (NpcKnowledge). When its reply has an accepted lookup action, the turn
## takes a second request: the first reply's speech is the NPC's stalling
## line (NpcTurnResult.stall), and the second, whose prompt has the entry
## looked up, is the answer. At most one lookup per turn.
##
## [b]Rumours.[/b] What the NPC knows only by hearsay it tells in a version of
## its own, blurred from the full text once and kept in its memory
## (NpcHearsay). When one comes up that it has no telling of yet, the turn
## first waits for that, and only then asks for the reply. Without a memory
## there is nowhere to keep it, and rumours stay out of the prompt.
##
## [b]News.[/b] With [member events], the prompt says what the NPC knows of
## what has happened (NpcNews). Its tellings of what it was told are made as
## for rumours, unless the village had them made when the news reached it.
##
## With an NpcMemory ([member memory]), the NPC remembers the player across
## conversations: the prompt carries its memory, every exchange is added to
## the memory's recent lines, the remember action adds facts (when the
## registry was made with the same memory), and each turn moves the
## attitude by the reply's attitude_delta (or its mood), bounded by the
## memory. With [member events] too, what the player did to the NPC or to someone
## it cares about is a grievance in it (NpcGrievances), which keeps the attitude
## down whatever they say. A brain lives as long as one conversation.
##
## [b]Conduct.[/b] The reply may say that the player insulted, threatened or
## extorted the NPC, or was kind to it: with [member events], that is recorded
## as an event (NpcConduct), once per turn. Call [method finish] when the
## conversation is over. With [member player_equipment] too, the prompt gives
## the facts an NPC under threat goes by: what the player wears and carries,
## who is within earshot, and what the player is known for.
##
## [b]Suspicion.[/b] With [member events], the prompt says how far the NPC
## suspects the player of what has happened (NpcSuspicion), and the reply may
## say that the player's account moved that. An NPC that suspects them strongly
## gives them nothing (its give_item is dropped) unless they force it to, and
## brings the matter up first.
##
## [b]The law.[/b] With [member law], the prompt says what whoever keeps the law
## in the NPC's village has decided about the player. Under a trade ban the NPC
## hands nothing over; a player banished from there is told to leave, and nothing
## else ([member NpcTurnResult.sent_away]). Not while the player threatens it.
##
## [b]A hearing.[/b] With [member hearing], the NPC is one of those judging the
## player (Hearing): its prompt says so, its reply carries a lean
## ([member NpcTurnResult.lean]), and all it can do beside talking is remember. It
## hears the others with [method overhear], and has the last word with
## [method closing_word].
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
## instead of failing the whole reply. So are conduct and will_tell
## (NpcConduct), and suspicion_delta (NpcSuspicion). The mood comes before the speech, so
## that the NPC's face shows it while the speech streams in (#286).
const RESPONSE_SCHEMA := {
	"type": "object",
	"properties": {
		"mood": {"type": "string", "enum": MOODS},
		"speech": {"type": "string"},
		"attitude_delta": {"type": "number"},
		"conduct": {},
		"will_tell": {},
		"suspicion_delta": {},
		"actions": {
			"type": "array",
			"items": {
				"type": "object",
				"properties": {"type": {"type": "string"}},
				"required": ["type"],
			},
		},
	},
	"required": ["mood", "speech", "actions"],
	"additionalProperties": false,
}

const DEFAULT_MAX_HISTORY := 12
## All an NPC may do with a player it does not talk with.
const SENDING_AWAY: Array[String] = ["refuse", NpcActionRegistry.END_CONVERSATION]

## All an NPC may do at a hearing, beside talking.
const AT_A_HEARING: Array[String] = [NpcActionRegistry.REMEMBER]

## What only a model speaking as itself says (a refusal of a dark scene, say),
## never someone in the world. A bare "I can't help with that" is not here:
## that may well be the NPC.
const OUT_OF_CHARACTER := "(?i)\\b(an ai|ai (assistant|model|language model)|language model|chatbot|anthropic|openai" \
		+ "|(i['’]m|i am|as) claude|role-?play(ing)?|(break(ing)?|step(ping)? out of|stay(ing)? in) character" \
		+ "|content (policy|policies|guidelines)|system prompt)\\b"

## The NPC's id in [member world].
var npc_id: String
## The world data the NPC's context comes from (scripts/world/world_data.gd).
var world: NpcPromptBuilder.WorldDataScript
## The NPC's sheet from [member world]; what the action validators see.
var npc: Dictionary
var provider: AiProvider
var registry: NpcActionRegistry
## Recent conversation lines, oldest first:
## [code]{"speaker": "player" or "npc", "text": String}[/code]. At a hearing, what
## another NPC said has the speaker "other" and its "name".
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
## What the player wears (Player.equipment), for the prompt; null says nothing
## of it.
var player_equipment: Equipment
## What has happened in the world (Village.events), for the prompt; null says
## nothing of it, and the player's conduct is then not recorded.
var events: WorldEvents

## What was decided about the player (Village.law), for the prompt; null says
## nothing of it.
var law: LawBook

## The hearing the NPC judges the player in, from Hearing:
## [code]{"text": its brief, "about": event id}[/code]; {} outside one.
var hearing := {}

## The lines of [member memory] added in this conversation (they are in the
## user message, so the system prompt leaves them out).
var _own_lines: Array[Dictionary] = []
## Set by [method abandon_turn]: the turn running now will not be shown.
var _abandoned := false
## How the player treated the NPC in this conversation.
var _conduct := NpcConduct.new()
## What the prompt of the turn running now tells the NPC to bring up first
## (NpcSuspicion.matter); {} for nothing.
var _matter := {}
## True while a turn is running, and once [method finish] was called.
var _in_turn := false
var _finished := false


## [param world_data] must hold an NPC with id [param id].
## The registry should be made with the same [param npc_memory]
## and world data
## ([code]NpcActionRegistry.create_default(hooks, npc_memory, world_data)[/code])
## for remember and lookup to work.
func _init(id: String, world_data: NpcPromptBuilder.WorldDataScript, ai_provider: AiProvider,
		action_registry: NpcActionRegistry = null, npc_memory: NpcMemory = null) -> void:
	npc_id = id
	world = world_data
	npc = world.get_npc(id)
	assert(not npc.is_empty(), "no NPC \"%s\" in the world data" % id)
	provider = ai_provider
	memory = npc_memory
	registry = action_registry if action_registry != null else \
			NpcActionRegistry.create_default(null, memory, world)


## Runs one turn: the player says [param player_message], the NPC answers.
## Must be awaited.
##
## [param on_speech], when valid, is called as
## [code]func(speech_so_far: String)[/code] while the reply streams in, if the
## provider streams (see AiProvider.request). It is only a preview: the
## returned turn's speech is the one to keep (it may be a fallback line).
##
## [param on_stall], when valid, is called as [code]func(stall: String)[/code]
## when the NPC has said its stalling line and looks something up: the
## answer is still to come, and [param on_speech] then starts again with it.
##
## [param on_mood], when valid, is called as [code]func(mood: String)[/code] once for each
## reply that streams in, as soon as its mood is there: a preview, as the speech is.
func take_turn(player_message: String, on_speech := Callable(), on_stall := Callable(),
		on_mood := Callable()) -> NpcTurnResult:
	var started := Time.get_ticks_msec()
	_in_turn = true
	if events != null and player_equipment != null:
		NpcSuspicion.note_looks(npc_id, NpcPromptBuilder.seen_text(player_looks, player_equipment), events)
	if events != null and memory != null:
		NpcGrievances.note(npc_id, memory, events)
		await NpcNews.prepare(npc, events, memory, provider, timeout_sec, _heard_matter())
	await _hear_rumours(_heard(player_message))
	var waited_sec := (Time.get_ticks_msec() - started) / 1000.0
	var turn := resolve(await _ask(player_message, on_speech, on_mood))
	# When nobody is there any more to hear the answer, it is not asked for.
	if turn.looked_up != "" and not _abandoned:
		turn = await _answer_after(turn, player_message, on_speech, on_stall, on_mood)
	_remember("player", player_message)
	if turn.stall != "":
		_remember("npc", turn.stall)
	if not turn.fallback:
		_remember("npc", turn.speech)
		# A fallback turn is not remembered: the player sends the line again.
		if memory != null:
			turn.attitude_delta = memory.change_attitude(turn.reply.get("attitude_delta"), turn.mood)
			_own_lines.append(memory.add_line("player", player_message))
			if turn.stall != "":
				_own_lines.append(memory.add_line("npc", turn.stall))
			# Speech the player never saw (the conversation was closed while
			# it came in) is not remembered either.
			if not _abandoned:
				_own_lines.append(memory.add_line("npc", turn.speech))
		if events != null:
			_conduct.note(turn, npc, events, world, registry.hooks)
			if not turn.suspicion_delta.is_empty():
				var suspected := events.get_event(turn.suspicion_delta.event)
				turn.suspicion_delta.delta = NpcSuspicion.change(suspected, npc_id, turn.suspicion_delta.delta, events)
				if memory != null and turn.suspicion_delta.delta < 0:
					NpcGrievances.reconsider(suspected, npc_id, memory, events)
			if memory != null:
				var felt := memory.attitude
				NpcGrievances.note(npc_id, memory, events)  # They may have threatened it just now.
				turn.attitude_delta += memory.attitude - felt
			# Words the player never saw confront nobody.
			if not _matter.is_empty() and not _abandoned \
					and NpcSuspicion.of(_matter, npc_id, events) >= NpcSuspicion.CONFRONT:
				NpcSuspicion.confronted(_matter, npc_id)
	turn.duration_sec += waited_sec
	_abandoned = false
	_in_turn = false
	if _finished:
		_conduct.finish(memory)
	return turn


## The NPC hears [param text], said at a hearing to someone else: by the player, or
## by the NPC called [param by].
func overhear(text: String, by := "") -> void:
	if by != "":
		_remember("other", text, by)
		return
	_remember("player", text)
	if memory != null:
		_own_lines.append(memory.add_line("player", text))


## Asks for the NPC's last word at a hearing, with its lean; [param cue] says why it
## is over. With [param left] the player is not there to hear it, and the NPC does not
## remember having said it to them. Must be awaited.
func closing_word(cue: String, left: bool) -> NpcTurnResult:
	if events != null and memory != null:
		await NpcNews.prepare(npc, events, memory, provider, timeout_sec, _heard_matter())
	var turn := resolve(await _ask("", Callable(), Callable(), "", {}, cue))
	if not turn.fallback:
		_remember("npc", turn.speech)
		if memory != null and not left:
			_own_lines.append(memory.add_line("npc", turn.speech))
	return turn


## What the hearing is about, or {}.
func _heard_matter() -> Dictionary:
	return events.get_event(hearing.about) if not hearing.is_empty() and events != null else {}


## Tells the brain that the conversation is over: what came of extortion in it
## goes into [member memory] (NpcConduct.finish), once the turn still running
## is done.
func finish() -> void:
	_finished = true
	if not _in_turn:
		_conduct.finish(memory)


## Sees to it that the NPC has its telling of each rumour that comes up in
## [param heard]; no request is made for one it has. New ones are made one
## after the other (only a few fit in a prompt, see NpcKnowledge.came_up).
## One that fails is left for the next turn it comes up in, and so are those
## after it: the provider is likely out of reach.
func _hear_rumours(heard: PackedStringArray) -> void:
	if memory == null:
		return
	var told := {}
	while true:
		# Asked again after each one: a short telling leaves room for another.
		var left := NpcKnowledge.rumours_that_came_up(npc, world, heard, 0, memory.tellings_by_id()).filter(
				func(entry: Dictionary) -> bool: return not told.has(entry.id))
		if left.is_empty():
			return
		var entry: Dictionary = left[0]
		told[entry.id] = true
		if await NpcHearsay.telling_of(NpcKnowledge.telling_id(entry), entry.name, entry.text, npc, memory,
				provider, timeout_sec) == "":
			return


## What was said in this conversation, newest first: [param player_message],
## then the lines of [member history].
func _heard(player_message: String) -> PackedStringArray:
	var heard := PackedStringArray([player_message])
	for i in range(history.size() - 1, -1, -1):
		heard.append(str(history[i].get("text", "")))
	return heard


## The second half of a turn whose first reply, [param first], needs
## something the NPC has to think back on: passes on its stalling line, gets
## what it recalls, and asks for the answer with that in the prompt. Returns
## the whole turn.
func _answer_after(first: NpcTurnResult, player_message: String, on_speech: Callable,
		on_stall: Callable, on_mood: Callable) -> NpcTurnResult:
	if on_stall.is_valid():
		on_stall.call(first.speech)
	var recalled := world.get_lore_entry(first.looked_up)
	var turn := resolve(await _ask(player_message, on_speech, on_mood, first.speech, recalled), first)
	turn.stall = first.speech
	turn.looked_up = first.looked_up
	# What the player said is judged once: by the answer, or else by the stall.
	if turn.conduct.is_empty():
		turn.conduct = first.conduct
	if turn.will_tell == "":
		turn.will_tell = first.will_tell
	if turn.suspicion_delta.is_empty():
		turn.suspicion_delta = first.suspicion_delta
	turn.accepted = first.accepted + turn.accepted
	turn.rejected = first.rejected + turn.rejected
	turn.duration_sec += first.duration_sec
	return turn


## Sends one request for the NPC's reply to [param player_message]. For the
## answer after a stalling line, [param stall] is that line and
## [param recalled] what the NPC thought back on (see
## NpcPromptBuilder.build_system_prompt). [param cue] replaces the player's line (see
## NpcPromptBuilder.build_user_message).
func _ask(player_message: String, on_speech: Callable, on_mood: Callable, stall := "", recalled := {},
		cue := "") -> AiResult:
	var at_hearing := not hearing.is_empty()
	var quests := registry.hooks.quest_prompt_text(npc) if registry.hooks != null and not at_hearing else ""
	var without: Array[String] = []
	if at_hearing or _sends_away():
		var allowed := AT_A_HEARING if at_hearing else SENDING_AWAY
		without.assign(registry.type_names().filter(func(type: String) -> bool: return not type in allowed))
	if stall != "":
		without.append(NpcActionRegistry.LOOKUP)
	if registry.hooks != null:
		without.append_array(registry.hooks.impossible_actions(npc))
	_matter = _heard_matter()
	var news := NpcNews.prompt_text(npc_id, events, memory.tellings_by_id() if memory != null else {}, _matter) \
			if events != null else ""
	if not at_hearing and events != null and not _conduct.is_pressed() and not _sends_away():
		_matter = NpcSuspicion.matter(npc_id, events)
	# Only while a matter it can be about is in the news.
	var more_format := NpcSuspicion.REPLY_TEXT if events != null and events.known_to(npc_id).any(
			func(event: Dictionary) -> bool: return news.contains("[%s]" % event.id)) else ""
	if at_hearing:
		more_format = (more_format + "\n" + Hearing.REPLY_TEXT).strip_edges()
	var system_prompt := NpcPromptBuilder.build_system_prompt(npc_id, world,
			registry.describe_for_prompt(npc, without), memory, earlier_lines(), inventory, quests, player_name,
			player_looks, _heard(player_message), recalled, news, situation_text(), more_format, hearing.get("text", ""))
	var user_message := NpcPromptBuilder.build_user_message(npc, player_message, history, stall, cue)
	var on_partial := Callable()
	if on_speech.is_valid() or on_mood.is_valid():
		var shown := ["", ""]
		on_partial = func(json_so_far: String) -> void:
			if on_mood.is_valid() and shown[1] == "":
				shown[1] = partial_mood(json_so_far)
				if shown[1] != "":
					on_mood.call(shown[1])
			var speech := partial_speech(json_so_far)
			if on_speech.is_valid() and speech != shown[0] and not breaks_character(speech):
				shown[0] = speech
				on_speech.call(speech)
	return await provider.request(system_prompt, user_message, AiProvider.TIER_SMART,
			Hearing.schema() if at_hearing else RESPONSE_SCHEMA, timeout_sec, on_partial)


## What the NPC sees of the player's means and standing, for the prompt: what
## they wear and carry, the weather they are both out in, who else is within earshot, how they keep treating the
## NPC, what they are known for in its village, and how it deals with them for
## what it suspects them of and for what the law decided (not while they threaten it: then its personality
## decides). At a hearing the brief says what they are known for, and what was decided.
func situation_text() -> String:
	var parts := PackedStringArray()
	if player_equipment != null:
		parts.append(NpcPromptBuilder.gear_text(player_equipment))
	parts.append(NpcPromptBuilder.weather_text(registry.hooks.weather_words(npc)))
	if events != null:
		parts.append(NpcPromptBuilder.earshot_text(npc, registry.hooks.bystanders(npc), world))
		parts.append(NpcConduct.pattern_text(events, npc_id))
		if hearing.is_empty():
			parts.append(NpcConduct.reputation_text(events, world.village_of(npc)))
		if hearing.is_empty() and not _conduct.is_pressed():
			if not _sends_away():
				parts.append(NpcSuspicion.situation_text(npc_id, events,
						law != null and law.trade_refusal(npc_id) != ""))
			if law != null:
				parts.append(law.situation_text(npc_id, registry.hooks.whereabouts(npc)))
	return " ".join(Array(parts).filter(func(part: String) -> bool: return part != ""))


## Whether [param speech] is the model's own voice rather than the NPC's
## ([constant OUT_OF_CHARACTER]).
static func breaks_character(speech: String) -> bool:
	return RegEx.create_from_string(OUT_OF_CHARACTER).search(speech) != null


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
## proposed actions, or falls back when the reply is unusable. For the answer
## after a stalling line, [param first] is the turn of the first reply.
func resolve(result: AiResult, first: NpcTurnResult = null) -> NpcTurnResult:
	var turn := NpcTurnResult.new()
	turn.duration_sec = result.duration_sec
	if not result.ok or not result.json is Dictionary:
		return _fall_back(turn, result.error if not result.ok else "reply is not a JSON object")
	var reply: Dictionary = result.json
	turn.reply = reply
	var speech := str(reply.get("speech", "")).strip_edges()
	if speech == "":
		return _fall_back(turn, "reply has no speech")
	if breaks_character(speech):
		return _fall_back(turn, "the reply is out of character: %s" % speech.left(80))
	turn.speech = speech
	turn.mood = str(reply.get("mood", "neutral"))
	if not MOODS.has(turn.mood):
		turn.mood = "neutral"
	if not hearing.is_empty():
		turn.lean = str(reply.get("lean", ""))
	_read_conduct(reply, turn)
	_read_suspicion_delta(reply, turn)
	var pressed := _is_pressed(turn, first)
	var refusal := "" if pressed else _trade_refusal()
	turn.sent_away = not pressed and _sends_away()

	var proposed: Array = reply.get("actions", [])
	var answer_to_come := first == null and not turn.sent_away and hearing.is_empty() \
			and proposed.any(func(action: Variant) -> bool:
				return _is_type(action, NpcActionRegistry.LOOKUP) and registry.validate(action, npc) == "")
	for action in proposed:
		var reason := registry.validate(action, npc)
		if reason == "" and turn.sent_away and not action.type in SENDING_AWAY:
			reason = "the player is banished"
		if reason == "" and not hearing.is_empty() and not action.type in AT_A_HEARING:
			reason = "not at a hearing"
		if reason == "":
			if _is_type(action, NpcActionRegistry.LOOKUP) and (first != null or turn.looked_up != ""):
				reason = "only one lookup per turn"
			elif _is_type(action, NpcActionRegistry.END_CONVERSATION) and answer_to_come:
				reason = "the answer is still to come"
			elif first != null and first.accepted.has(action):
				reason = "done already this turn"
			elif _is_type(action, NpcActionRegistry.GIVE_ITEM):
				reason = refusal
		if reason != "":
			turn.rejected.append({"action": action, "reason": reason})
			print("[NpcBrain] %s: dropped action %s: %s"
					% [NpcPromptBuilder.npc_display_name(npc), JSON.stringify(action), reason])
			continue
		registry.apply(action, npc)
		turn.accepted.append(action)
		if _is_type(action, NpcActionRegistry.LOOKUP):
			turn.looked_up = NpcKnowledge.find_topic(npc, world, action.topic).id
	return turn


## Puts [param reply]'s conduct and will_tell in [param turn]; one that is not
## as it should be is dropped on its own, with a logged reason.
func _read_conduct(reply: Dictionary, turn: NpcTurnResult) -> void:
	var conduct: Variant = _unwrapped(reply.get("conduct"))
	if conduct != null:
		var problem := NpcConduct.problem(conduct)
		if problem == "":
			turn.conduct = NpcConduct.read(conduct)
		else:
			print("[NpcBrain] %s: dropped conduct: %s" % [NpcPromptBuilder.npc_display_name(npc), problem])
	var will_tell: Variant = _unwrapped(reply.get("will_tell"))
	if will_tell is String and will_tell in NpcConduct.TELLS:
		turn.will_tell = will_tell
	elif will_tell != null:
		print("[NpcBrain] %s: dropped will_tell %s (expected one of %s)" % [NpcPromptBuilder.npc_display_name(npc),
				JSON.stringify(will_tell), ", ".join(NpcConduct.TELLS)])


## Puts [param reply]'s suspicion_delta in [param turn], or drops it on its own,
## with a logged reason.
func _read_suspicion_delta(reply: Dictionary, turn: NpcTurnResult) -> void:
	var value: Variant = _unwrapped(reply.get("suspicion_delta"))
	if value == null or events == null:
		return
	var problem := NpcSuspicion.problem(value, npc_id, events)
	if problem == "":
		turn.suspicion_delta = NpcSuspicion.read(value)
	else:
		print("[NpcBrain] %s: dropped suspicion_delta: %s" % [NpcPromptBuilder.npc_display_name(npc), problem])


## Whether the player has threatened the NPC in this conversation, up to
## [param turn] ([param first]: see [method resolve]).
func _is_pressed(turn: NpcTurnResult, first: NpcTurnResult) -> bool:
	return _conduct.is_pressed() or turn.conduct.get("kind", "") in NpcConduct.PRESSURE \
			or (first != null and first.conduct.get("kind", "") in NpcConduct.PRESSURE)


## Why the NPC hands nothing to the player, unless they threaten it, or "": it
## suspects them, or the law forbids it. The engine cannot tell a gift from a
## sale, so it is neither.
func _trade_refusal() -> String:
	var refusal := NpcSuspicion.trade_refusal(npc_id, events) if events != null else ""
	return law.trade_refusal(npc_id) if refusal == "" and law != null else refusal


## Whether the NPC does not talk with the player, who is banished.
func _sends_away() -> bool:
	return law != null and hearing.is_empty() and not _conduct.is_pressed() \
			and law.turns_away(npc_id, registry.hooks.whereabouts(npc))


## [param value], or what it holds when it is JSON inside a string: the schema
## leaves these fields open, and the model now and then quotes them twice.
static func _unwrapped(value: Variant) -> Variant:
	if not value is String or not value.strip_edges().left(1) in ["\"", "{"]:
		return value
	var json := JSON.new()
	return json.data if json.parse(value) == OK else value


static func _is_type(action: Variant, type_name: String) -> bool:
	return action is Dictionary and action.get("type") is String and action.type == type_name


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


## The mood in [param json_so_far], the start of a reply that is still streaming in, or ""
## when it is not there yet or is none of [constant MOODS]. Pure.
static func partial_mood(json_so_far: String) -> String:
	var found := RegEx.create_from_string("^\\s*\\{\\s*(\"speech\"\\s*:\\s*\"([^\"\\\\]|\\\\.)*\"\\s*,\\s*)?\"mood\"\\s*:\\s*\"([a-z]+)\"") \
			.search(json_so_far)
	return found.get_string(3) if found != null and found.get_string(3) in MOODS else ""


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


## Adds a line that the NPC said before the player did ([method Npc.get_opening_line]) to the
## conversation it sees; not to the memory, for nobody may have answered it.
func has_said(text: String) -> void:
	_remember("npc", text)


func _remember(speaker: String, text: String, name := "") -> void:
	history.append({"speaker": speaker, "text": text})
	if name != "":
		history[-1]["name"] = name
	while history.size() > max_history:
		history.pop_front()
