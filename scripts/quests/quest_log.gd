class_name QuestLog
extends RefCounted
## The player's quests (docs/DESIGN.md, "Quests"), and the engine's half of
## AI-proposed quests: the checks that turn an NPC's offer_quest proposal
## into a Quest, and the game events that move it on ("AI proposes, engine
## disposes").
##
## [codeblock]
## var log := QuestLog.new()
## log.setup(WorldData, player.inventory, func(id): return spawner.get_npc(id).inventory)
## var why := log.check_offer("marta", proposal)   # "" when it may be offered
## var quest := log.offer("marta", proposal)       # state "offered"
## log.accept(quest.id)                            # "active"
## log.hand_over("marta")                          # fetched things change hands
## log.complete("marta", quest.id)                 # the reward goes to the pack
## [/codeblock]
##
## A proposal is the offer_quest action's params: a title, a description,
## 1 to [constant MAX_OBJECTIVES] objectives (see Quest) and a reward. Every
## target must exist: item and material ids (or their names), NPC ids (or
## names), place ids (or names). A fetch asks for 1 to
## [constant MAX_FETCH_COUNT]. A deliver hands over something the giver
## owns, to another NPC. A talk names another NPC. The reward is items the
## giver owns, or an item made for the quest of a base type, with stats
## within [constant REWARD_BUDGET] (CraftingRules.item_within_budget).
## An NPC has at most one quest under way: while the player is on one of
## its quests it cannot offer another, and a new offer replaces one not yet
## accepted.
##
## Progress comes from game events: the player's pack changing (a fetch's
## progress), talking to an NPC ([method hand_over]: what is to be brought
## to them changes hands), coming near a place ([method visit]), and the
## complete_objective and complete_quest actions.
##
## Whoever keeps the law can put an order on the player ([method impose]): a
## quest nobody offered, that is completed as soon as its objectives are done. It
## does not count as one of its giver's quests.
##
## While the law has an NPC offer penance ([member penance_for]), what it offers is
## one (Quest.penance): the reward is left out, and it can be under way beside another
## quest of the same NPC's.
##
## [method to_dict] and [method load_dict] save and load it (SaveSystem, the
## "quests" section of world.json).

## Emitted whenever a quest is added, changes or goes.
signal changed
signal quest_offered(quest: Quest)
signal quest_accepted(quest: Quest)
signal quest_completed(quest: Quest)
## Emitted when the objective at [param index] of [param quest] is done.
signal objective_done(quest: Quest, index: int)
## Emitted when the player hands [param count] of [param item] over to
## [param npc_id] for a quest, as it was in the pack: it may be stolen
## (Item.owner).
signal item_handed_over(npc_id: String, item: Item, count: int)

const MAX_OBJECTIVES := 3
## The most of one thing a fetch or deliver may ask for.
const MAX_FETCH_COUNT := 10
## The most of one item a reward may give.
const MAX_REWARD_COUNT := 10
## The power budget of a crafted reward: a tier-1 craft's cap
## (CraftingRules.TIER_CAPS).
const REWARD_BUDGET := 20
## The highest tier of a crafted reward.
const REWARD_MAX_TIER := 1
const TITLE_MAX := 60
const DESCRIPTION_MAX := 240
const TOPIC_MAX := 80
## How near a place, in metres, counts as having visited it.
const VISIT_RADIUS := 6.0
## The most lines about other NPCs' quests one NPC's prompt shows.
const MAX_PROMPT_OTHERS := 3

## The world data ids are checked against (the WorldData autoload, or any
## loaded scripts/world/world_data.gd).
var world: Object
## The player's pack.
var player_inventory: Inventory
## What the player wears, or null: something an order wants back that they still
## wear is not paid for with something else.
var player_equipment: Equipment
## [code]func(npc_id: String) -> Inventory[/code]: what an NPC carries, or
## null when it is not there.
var npc_inventory := Callable()
## [code]func(place_id: String) -> bool[/code]: whether a place exists. When
## not valid, any place in [member world] does.
var has_place := Callable()
## [code]func(npc_id: String) -> Dictionary[/code]: the penance that NPC can offer
## now (LawBook.penance_terms), {} for none. When not valid, none ever.
var penance_for := Callable()
## Where the day comes from (the GameClock); null: day 0.
var clock: Object

var _quests: Array[Quest] = []
var _next_number := 1


## Sets what the quests are checked against; see the members.
func setup(world_data: Object, pack: Inventory, inventories: Callable, places := Callable(),
		game_clock: Object = null) -> void:
	world = world_data
	if player_inventory != null and player_inventory.changed.is_connected(refresh_progress):
		player_inventory.changed.disconnect(refresh_progress)
	player_inventory = pack
	player_inventory.changed.connect(refresh_progress)
	npc_inventory = inventories
	has_place = places
	clock = game_clock


## Every quest, oldest first (declined offers are gone). Read only.
func quests() -> Array[Quest]:
	return _quests


func get_quest(quest_id: String) -> Quest:
	for quest in _quests:
		if quest.id == quest_id:
			return quest
	return null


## The quests in [param state] (Quest.STATES), oldest first.
func quests_in(state: String) -> Array[Quest]:
	var result: Array[Quest] = []
	for quest in _quests:
		if quest.state == state:
			result.append(quest)
	return result


## The quest [param npc_id] offered that the player has not answered yet, or
## null.
func pending_offer(npc_id: String) -> Quest:
	for quest in _quests:
		if quest.giver == npc_id and quest.state == Quest.OFFERED:
			return quest
	return null


## The quest of [param npc_id]'s the player is on, or null; not an order, nor a
## penance.
func active_quest_from(npc_id: String) -> Quest:
	for quest in _quests:
		if quest.giver == npc_id and quest.state == Quest.ACTIVE and not quest.is_order() and not quest.is_penance():
			return quest
	return null


## The penance the player is doing for [param npc_id], or null.
func active_penance_from(npc_id: String) -> Quest:
	for quest in _quests:
		if quest.giver == npc_id and quest.state == Quest.ACTIVE and quest.is_penance():
			return quest
	return null


func _penance_terms(npc_id: String) -> Dictionary:
	return penance_for.call(npc_id) if penance_for.is_valid() else {}


# --- Offering ---------------------------------------------------------------


## "" when [param npc_id] may offer [param proposal] (the offer_quest
## action's params), otherwise why not.
func check_offer(npc_id: String, proposal: Variant) -> String:
	return _parse_offer(npc_id, proposal)[1]


## Turns a proposal [method check_offer] accepted into an offered quest, and
## returns it (null for a proposal it would not accept). An
## offer [param npc_id] made before that the player has not answered is
## dropped.
func offer(npc_id: String, proposal: Variant) -> Quest:
	var parsed := _parse_offer(npc_id, proposal)
	if parsed[1] != "":
		return null
	var old := pending_offer(npc_id)
	if old != null:
		_quests.erase(old)
	var quest: Quest = parsed[0]
	quest.id = "%s_%d" % [npc_id, _next_number]
	_next_number += 1
	if quest.reward.get("source") == Quest.REWARD_CRAFTED:
		# Its own id, so it never stacks with a crafted item of the same name.
		quest.reward.item.id = "quest_" + quest.id
	quest.offered_day = _day()
	_quests.append(quest)
	quest_offered.emit(quest)
	changed.emit()
	return quest


# --- Accepting --------------------------------------------------------------


## "" when the offered quest [param quest_id] can be accepted now: the giver
## still owns what it hands over and the reward, and the player's pack has
## room for what it hands over.
func check_accept(quest_id: String) -> String:
	var quest := get_quest(quest_id)
	if quest == null:
		return "there is no quest \"%s\"" % quest_id
	if quest.state != Quest.OFFERED:
		return "quest \"%s\" is not on offer (it is %s)" % [quest_id, quest.state]
	var giver_name := _npc_name(quest.giver)
	var stores := _inventory_of(quest.giver)
	var needs := _giver_needs(quest)
	for item_id in needs:
		var have := stores.count_of(item_id) if stores != null else 0
		if have < needs[item_id]:
			return "%s no longer has %d \"%s\"" % [giver_name, needs[item_id], item_id]
	for objective in quest.objectives:
		if objective.type == Quest.DELIVER and not player_inventory.can_add_all(
				stores.peek(objective.item_id, int(objective.count))):
			return "the player's pack is full"
	return ""


## "" when [param npc_id] may propose accept_quest: it has an offer the
## player has not answered, [param quest_id] is that offer's id (or ""), and
## [method check_accept] allows it.
func check_accept_from(npc_id: String, quest_id: String) -> String:
	var quest := pending_offer(npc_id)
	if quest == null:
		return "you have offered the player no quest"
	if quest_id != "" and quest_id != quest.id:
		return "your offer is quest \"%s\", not \"%s\"" % [quest.id, quest_id]
	return check_accept(quest.id)


## Accepts the offered quest [param quest_id], if [method check_accept]
## allows it: the giver's reward items are taken from its stores and held by
## the quest, and what is to be delivered goes into the player's pack. Returns
## what the player was handed, [code][{"item": Item, "count": int}][/code]
## (empty when it was not accepted, or nothing was handed over).
func accept(quest_id: String) -> Array[Dictionary]:
	var given: Array[Dictionary] = []
	if check_accept(quest_id) != "":
		return given
	var quest := get_quest(quest_id)
	var stores := _inventory_of(quest.giver)
	if quest.reward.get("source") == Quest.REWARD_INVENTORY and not quest.reward.held:
		stores.remove(str(quest.reward.item.id), quest.reward_count())
		quest.reward.held = true
	for objective in quest.objectives:
		if objective.type == Quest.DELIVER:
			for stack in stores.take(objective.item_id, int(objective.count)):
				player_inventory.add(stack.item, stack.count)
				given.append(stack)
	quest.state = Quest.ACTIVE
	refresh_progress()
	quest_accepted.emit(quest)
	changed.emit()
	return given


## Declines the offered quest [param quest_id]: it is forgotten. Returns
## whether there was such an offer.
func decline(quest_id: String) -> bool:
	var quest := get_quest(quest_id)
	if quest == null or quest.state != Quest.OFFERED:
		return false
	_quests.erase(quest)
	changed.emit()
	return true


## Drops every penance for the case [param case_id] that is not done: there is
## nothing left to do it for.
func drop_penances(case_id: String) -> void:
	var left := _quests.filter(func(q: Quest) -> bool: return q.penance != case_id or not q.is_open())
	if left.size() < _quests.size():
		_quests.assign(left)
		changed.emit()


## Puts an order on the player by [param authority] ("the village council"), of
## which [param npc_id] is the first: it is under way at once. The engine makes
## the [param objectives], so they are not checked. Returns the quest.
func impose(npc_id: String, authority: String, title: String, description: String,
		objectives: Array[Dictionary]) -> Quest:
	var quest := Quest.new()
	quest.id = "%s_%d" % [npc_id, _next_number]
	_next_number += 1
	quest.giver = npc_id
	quest.ordered_by = authority
	quest.title = _cut(title, TITLE_MAX)
	quest.description = _cut(description, DESCRIPTION_MAX)
	for objective in objectives:
		objective["done"] = false
		quest.objectives.append(objective)
	quest.state = Quest.ACTIVE
	quest.offered_day = _day()
	_quests.append(quest)
	refresh_progress()
	quest_accepted.emit(quest)
	changed.emit()
	return quest


## Completes the order [param quest_id] as it stands: whoever gave it says it is
## done. Nothing happens when it is not under way.
func fulfil(quest_id: String) -> void:
	var quest := get_quest(quest_id)
	if quest == null or not quest.is_order() or quest.state != Quest.ACTIVE:
		return
	for objective in quest.objectives:
		objective.done = true
	_finish_orders()
	changed.emit()


## Completes the orders whose objectives are all done.
func _finish_orders() -> void:
	for quest in quests_in(Quest.ACTIVE):
		if quest.is_order() and quest.all_done():
			quest.state = Quest.COMPLETED
			quest.completed_day = _day()
			quest_completed.emit(quest)


# --- Progress ---------------------------------------------------------------


## Updates the fetch objectives' progress from the player's pack (connected
## to its changed signal).
func refresh_progress() -> void:
	var any := false
	for quest in quests_in(Quest.ACTIVE):
		for objective in quest.objectives:
			if objective.type == Quest.FETCH and not objective.done:
				var progress := mini(player_inventory.count_of(objective.item_id), int(objective.count))
				if progress != int(objective.get("progress", 0)):
					objective.progress = progress
					any = true
	if any:
		changed.emit()


## The player is talking to [param npc_id]: what the active quests have the
## player bring to that NPC (fetch and deliver objectives) is handed over,
## when the pack holds all of it, and those objectives are done. Returns
## what changed hands, [code][{"quest": Quest, "item": Item, "count": int}][/code].
func hand_over(npc_id: String) -> Array[Dictionary]:
	var handed: Array[Dictionary] = []
	for quest in quests_in(Quest.ACTIVE):
		for i in quest.objectives.size():
			var objective := quest.objectives[i]
			if objective.done or not objective.type in [Quest.FETCH, Quest.DELIVER] or objective.npc_id != npc_id:
				continue
			var count := int(objective.count)
			var stacks: Array[Dictionary] = []
			if quest.is_order():
				stacks = player_inventory.take(objective.item_id, count, npc_id)  # What was stolen, first.
			if stacks.is_empty():
				stacks = player_inventory.take(objective.item_id, count)
			if stacks.is_empty() and objective.has("or") and not _wears(objective.item_id):
				count = int(objective["or"].count)
				stacks = player_inventory.take(objective["or"].item_id, count)
			if stacks.is_empty():
				continue
			var stores := _inventory_of(npc_id)
			for stack in stacks:
				item_handed_over.emit(npc_id, stack.item, stack.count)
				if stores != null:
					stores.add(stack.item.handed_to(npc_id), stack.count)
			objective.done = true
			if objective.type == Quest.FETCH:
				objective.progress = int(objective.count)
			handed.append({"quest": quest, "item": stacks[0].item, "count": count})
			objective_done.emit(quest, i)
	if not handed.is_empty():
		_finish_orders()
		changed.emit()
	return handed


## The player gave [param npc_id] one [param item_id] that the order
## [param quest_id] has them bring: it asks for one less, and for that much less of
## what will do instead. Returns whether it asked for one.
func count_towards(quest_id: String, npc_id: String, item_id: String) -> bool:
	var quest := get_quest(quest_id)
	if quest == null or not quest.is_order() or quest.state != Quest.ACTIVE:
		return false
	for i in quest.objectives.size():
		var objective := quest.objectives[i]
		if objective.done or objective.type != Quest.FETCH or objective.npc_id != npc_id or objective.item_id != item_id:
			continue
		var count := int(objective.count)
		if count > 1:
			objective.count = count - 1
			if objective.has("or"):
				objective["or"].count = ceili(int(objective["or"].count) * (count - 1) / float(count))
			refresh_progress()
		else:
			objective.done = true
			objective.progress = count
			objective_done.emit(quest, i)
			_finish_orders()
		changed.emit()
		return true
	return false


func _wears(item_id: String) -> bool:
	return player_equipment != null and player_equipment.worn().values().any(
			func(item: Item) -> bool: return item.id == item_id)


## The places the active quests still have the player go to.
func pending_visits() -> PackedStringArray:
	var ids := PackedStringArray()
	for quest in quests_in(Quest.ACTIVE):
		for objective in quest.objectives:
			if objective.type == Quest.VISIT and not objective.done and not ids.has(objective.place_id):
				ids.append(objective.place_id)
	return ids


## The player came near [param place_id]: the visit objectives for it are
## done. Returns the quests that moved on.
func visit(place_id: String) -> Array[Quest]:
	var moved: Array[Quest] = []
	for quest in quests_in(Quest.ACTIVE):
		for i in quest.objectives.size():
			var objective := quest.objectives[i]
			if objective.type == Quest.VISIT and not objective.done and objective.place_id == place_id:
				objective.done = true
				if not moved.has(quest):
					moved.append(quest)
				objective_done.emit(quest, i)
	if not moved.is_empty():
		_finish_orders()
		changed.emit()
	return moved


## "" when [param npc_id] may propose complete_objective for
## [param quest_id]: the quest is under way and has a talk with that NPC
## left to do.
func check_complete_objective(npc_id: String, quest_id: String) -> String:
	var quest := get_quest(quest_id)
	if quest == null:
		return "there is no quest \"%s\"" % quest_id
	if quest.state != Quest.ACTIVE:
		return "quest \"%s\" is not under way (it is %s)" % [quest_id, quest.state]
	if _talk_objective(quest, npc_id) < 0:
		return "quest \"%s\" has no talk with %s left to do" % [quest_id, _npc_name(npc_id)]
	return ""


## Marks the talk with [param npc_id] in [param quest_id] done, if
## [method check_complete_objective] allows it.
func complete_objective(npc_id: String, quest_id: String) -> void:
	if check_complete_objective(npc_id, quest_id) != "":
		return
	var quest := get_quest(quest_id)
	var i := _talk_objective(quest, npc_id)
	quest.objectives[i].done = true
	objective_done.emit(quest, i)
	changed.emit()


# --- Turning in -------------------------------------------------------------


## "" when [param npc_id] may propose complete_quest for [param quest_id]:
## it is that NPC's quest, under way, every objective is done, and the pack
## has room for the reward.
func check_complete(npc_id: String, quest_id: String) -> String:
	var quest := get_quest(quest_id)
	if quest == null:
		return "there is no quest \"%s\"" % quest_id
	if quest.is_order():
		return "\"%s\" is an order of %s, not a quest" % [quest_id, quest.ordered_by]
	if quest.giver != npc_id:
		return "quest \"%s\" is %s's, not %s's" % [quest_id, _npc_name(quest.giver), _npc_name(npc_id)]
	if quest.state != Quest.ACTIVE:
		return "quest \"%s\" is not under way (it is %s)" % [quest_id, quest.state]
	var undone := PackedStringArray()
	for objective in quest.objectives:
		if not objective.done:
			undone.append(Quest.objective_text(objective, world, true).to_lower())
	if not undone.is_empty():
		return "not every objective is done: %s" % "; ".join(undone)
	if quest.reward_item() != null and not player_inventory.can_add(quest.reward_item(), quest.reward_count()):
		return "the player's pack is full"
	return ""


## Turns in [param quest_id], if [method check_complete] allows it: the
## reward goes into the player's pack, once, and the quest is completed.
## Returns the quest, or null when it was not turned in.
func complete(npc_id: String, quest_id: String) -> Quest:
	if check_complete(npc_id, quest_id) != "":
		return null
	var quest := get_quest(quest_id)
	if quest.reward_item() != null:
		player_inventory.add(quest.reward_item(), quest.reward_count())
		quest.reward.held = false
	quest.state = Quest.COMPLETED
	quest.completed_day = _day()
	quest_completed.emit(quest)
	changed.emit()
	return quest


## The fact the giver keeps about the player when [param quest] is turned
## in (NpcMemory; at most NpcMemory.MAX_FACT_CHARS characters).
static func turn_in_fact(quest: Quest) -> String:
	var fact := "Did the penance I set them, \"%s\"" if quest.is_penance() \
			else "Did the task I set them, \"%s\", and got their reward"
	return (fact % quest.title).left(NpcMemory.MAX_FACT_CHARS)


## Fails the quest [param quest_id] (offered or active): a reward the quest
## holds goes back to the giver. Nothing fails a quest in play yet.
func fail(quest_id: String) -> bool:
	var quest := get_quest(quest_id)
	if quest == null or not quest.is_open():
		return false
	if quest.reward.get("source") == Quest.REWARD_INVENTORY and quest.reward.held:
		var stores := _inventory_of(quest.giver)
		if stores != null:
			stores.add(quest.reward_item(), quest.reward_count())
		quest.reward.held = false
	quest.state = Quest.FAILED
	changed.emit()
	return true


# --- The NPC's prompt -------------------------------------------------------


## What [param npc_id] knows of the player's quests, for its system prompt:
## its own offer or quest under way (with each objective's progress), and
## the talks and things other NPCs' quests send the player to it for. ""
## when there is nothing.
func prompt_text(npc_id: String) -> String:
	var lines := PackedStringArray()
	var offered := pending_offer(npc_id)
	if offered != null:
		lines.append("- You offered %s, not accepted yet: %s. %s" % [_label(offered),
				_objectives_line(offered), _reward_line(offered)])
	for active: Quest in [active_penance_from(npc_id), active_quest_from(npc_id)]:
		if active != null:
			lines.append("- The player is on your %s %s: %s. %s %s" % ["penance" if active.is_penance() else "quest",
					_label(active), _objectives_line(active, true), _reward_line(active),
					"Every objective is done: turn it in." if active.all_done() else "Not done yet."])
	var others := 0
	for quest in quests_in(Quest.ACTIVE):
		if quest.giver == npc_id and not quest.is_order():
			continue
		for objective in quest.objectives:
			if objective.done or str(objective.get("npc_id", "")) != npc_id or others >= MAX_PROMPT_OTHERS:
				continue
			var what := ("talk with you about %s" % objective.topic
					if objective.type == Quest.TALK else "bring you %s" % _things(objective))
			lines.append("- %s has the player %s." % ["The order of %s" % quest.ordered_by if quest.is_order()
					else "%s's quest %s" % [_npc_name(quest.giver), _label(quest)], what])
			others += 1
	return "\n".join(lines)


## Whether the quest action [param type] (NpcActionRegistry's
## offer_quest, accept_quest, complete_objective, complete_quest) is worth
## listing in [param npc_id]'s prompt now: offer_quest while the player is
## not on one of its quests (or on its penance, when it can offer one);
## accept_quest while it has an offer waiting;
## complete_quest while the player is on its quest; complete_objective
## while a quest has the player talk with it.
func action_available(npc_id: String, type: String) -> bool:
	match type:
		NpcActionRegistry.OFFER_QUEST:
			return (active_quest_from(npc_id) if _penance_terms(npc_id).is_empty()
					else active_penance_from(npc_id)) == null
		NpcActionRegistry.ACCEPT_QUEST:
			return pending_offer(npc_id) != null
		NpcActionRegistry.COMPLETE_QUEST:
			return active_quest_from(npc_id) != null or active_penance_from(npc_id) != null
		NpcActionRegistry.COMPLETE_OBJECTIVE:
			return quests_in(Quest.ACTIVE).any(func(q: Quest) -> bool: return _talk_objective(q, npc_id) >= 0)
	return false


# --- Saving -----------------------------------------------------------------


## The quests for a save: [code]{"next_number": int, "quests": [Quest.to_dict()]}[/code].
func to_dict() -> Dictionary:
	return {"next_number": _next_number, "quests": _quests.map(func(q: Quest) -> Dictionary: return q.to_dict())}


## Replaces the quests with what [method to_dict] saved. Quests that cannot
## be read are skipped, with an error.
func load_dict(data: Dictionary) -> void:
	_quests.clear()
	_next_number = maxi(int(data.get("next_number", 1)), 1)
	var saved: Variant = data.get("quests", [])
	if saved is Array:
		for entry in saved:
			var quest := Quest.from_dict(entry)
			if quest != null:
				_quests.append(quest)
	changed.emit()


func clear() -> void:
	_quests.clear()
	_next_number = 1
	changed.emit()


# --- Parsing a proposal -----------------------------------------------------


## [code][Quest or null, reason][/code] for [param proposal] from
## [param giver_id]; the quest has no id yet.
func _parse_offer(giver_id: String, proposal: Variant) -> Array:
	if world == null or world.get_npc(giver_id).is_empty():
		return [null, "unknown NPC \"%s\"" % giver_id]
	if not proposal is Dictionary:
		return [null, "the proposal must be an object"]
	var terms := _penance_terms(giver_id)
	var active := active_quest_from(giver_id) if terms.is_empty() else active_penance_from(giver_id)
	if active != null:
		return [null, "the player is still on your quest %s" % _label(active)]
	var quest := Quest.new()
	quest.giver = giver_id
	for key in ["title", "description"]:
		var err := NpcActionRegistry.string_param_error(proposal, key)
		if err != "":
			return [null, err]
	quest.title = _cut(proposal.title.strip_edges(), TITLE_MAX)
	quest.description = _cut(proposal.description.strip_edges(), DESCRIPTION_MAX)

	var objectives: Variant = proposal.get("objectives")
	if not objectives is Array or objectives.is_empty():
		return [null, "\"objectives\" must be a list of 1 to %d objectives" % MAX_OBJECTIVES]
	if objectives.size() > MAX_OBJECTIVES:
		return [null, "%d objectives; the most is %d" % [objectives.size(), MAX_OBJECTIVES]]
	for i in objectives.size():
		var parsed := _parse_objective(giver_id, objectives[i])
		if parsed[1] != "":
			return [null, "objective %d: %s" % [i + 1, parsed[1]]]
		if parsed[0].get("npc_id") in terms.get("shunned_by", []):
			return [null, "objective %d: %s does not speak with the player, who is banished" % [i + 1,
					_npc_name(parsed[0].npc_id)]]
		quest.objectives.append(parsed[0])

	if terms.is_empty():
		var reward := _parse_reward(giver_id, proposal.get("reward"))
		if reward[1] != "":
			return [null, "reward: %s" % reward[1]]
		quest.reward = reward[0]
	else:
		quest.penance = terms.case
		_add_equivalent(quest, terms["or"])

	var stores := _inventory_of(giver_id)
	var needs := _giver_needs(quest)
	for item_id in needs:
		var have := stores.count_of(item_id) if stores != null else 0
		if have < needs[item_id]:
			return [null, "you own %d \"%s\", not %d" % [have, item_id, needs[item_id]]]
	return [quest, ""]


## Has each fetch of [param quest], a penance, take its share of
## [param equivalent] ([code]{"item_id", "count"}[/code]) instead: not everything an
## NPC asks for can be had by someone nobody trades with.
static func _add_equivalent(quest: Quest, equivalent: Dictionary) -> void:
	var fetches := quest.objectives.filter(func(o: Dictionary) -> bool: return o.type == Quest.FETCH)
	for objective: Dictionary in fetches:
		if objective.item_id != equivalent.item_id:
			objective["or"] = {"item_id": equivalent.item_id, "count": ceili(equivalent.count / float(fetches.size()))}


## [code][objective, reason][/code].
func _parse_objective(giver_id: String, proposal: Variant) -> Array:
	if not proposal is Dictionary:
		return [{}, "must be an object, got %s" % JSON.stringify(proposal)]
	var type := str(proposal.get("type", ""))
	var objective := {"type": type, "done": false}
	match type:
		Quest.FETCH, Quest.DELIVER:
			var item_id := _resolve_item(proposal.get("item_id"))
			if item_id == "":
				return [{}, "unknown item \"%s\"" % str(proposal.get("item_id", ""))]
			var err := NpcActionRegistry.count_param_error(proposal)
			if err != "":
				return [{}, err]
			var count := NpcActionRegistry.item_count(proposal)
			if count > MAX_FETCH_COUNT:
				return [{}, "\"count\" %d is too many; the most is %d" % [count, MAX_FETCH_COUNT]]
			objective.item_id = item_id
			objective.count = count
			if type == Quest.FETCH:
				objective.progress = 0
				objective.npc_id = giver_id
				if proposal.has("npc_id"):
					objective.npc_id = _resolve_npc(proposal.npc_id)
					if objective.npc_id == "":
						return [{}, "unknown NPC \"%s\"" % str(proposal.npc_id)]
			else:
				var npc_id := _resolve_npc(proposal.get("npc_id"))
				if npc_id == "":
					return [{}, "unknown NPC \"%s\"" % str(proposal.get("npc_id", ""))]
				if npc_id == giver_id:
					return [{}, "a deliver takes something to another NPC, not to you"]
				var stores := _inventory_of(giver_id)
				if stores == null or stores.get_item(item_id) == null:
					return [{}, "you do not own \"%s\" to hand over" % item_id]
				objective.npc_id = npc_id
		Quest.VISIT:
			var place_id := _resolve_place(proposal.get("place_id"))
			if place_id == "":
				return [{}, "unknown place \"%s\"" % str(proposal.get("place_id", ""))]
			objective.place_id = place_id
		Quest.TALK:
			var npc_id := _resolve_npc(proposal.get("npc_id"))
			if npc_id == "":
				return [{}, "unknown NPC \"%s\"" % str(proposal.get("npc_id", ""))]
			if npc_id == giver_id:
				return [{}, "a talk is with another NPC, not with you"]
			var err := NpcActionRegistry.string_param_error(proposal, "topic")
			if err != "":
				return [{}, err]
			objective.npc_id = npc_id
			objective.topic = _cut(proposal.topic.strip_edges(), TOPIC_MAX)
		_:
			return [{}, "unknown objective type \"%s\" (it must be one of %s)" % [type, ", ".join(Quest.OBJECTIVE_TYPES)]]
	return [objective, ""]


## [code][reward, reason][/code]: see Quest's class description.
func _parse_reward(giver_id: String, proposal: Variant) -> Array:
	if not proposal is Dictionary:
		return [{}, "missing, or not an object"]
	if proposal.has("crafted"):
		var outcome := CraftingRules.item_within_budget(proposal.crafted, REWARD_BUDGET, REWARD_MAX_TIER, world)
		if not outcome.success:
			return [{}, outcome.notes[-1]]
		for note in outcome.notes:
			print("[QuestLog] crafted reward: %s" % note)
		return [{"item": outcome.item.to_dict(), "count": 1, "source": Quest.REWARD_CRAFTED, "held": true}, ""]
	var item_id := _resolve_item(proposal.get("item_id"))
	if item_id == "":
		return [{}, "unknown item \"%s\"" % str(proposal.get("item_id", ""))]
	var err := NpcActionRegistry.count_param_error(proposal)
	if err != "":
		return [{}, err]
	var count := NpcActionRegistry.item_count(proposal)
	if count > MAX_REWARD_COUNT:
		return [{}, "\"count\" %d is too many; the most is %d" % [count, MAX_REWARD_COUNT]]
	var stores := _inventory_of(giver_id)
	var item: Item = stores.get_item(item_id) if stores != null else null
	if item == null:
		return [{}, "you do not own \"%s\"" % item_id]
	return [{"item": item.to_dict(), "count": count, "source": Quest.REWARD_INVENTORY, "held": false}, ""]


## What the giver must still own for [param quest]: [code]{item id: count}[/code],
## the things it hands over and a reward from its stores it does not hold yet.
func _giver_needs(quest: Quest) -> Dictionary:
	var needs := {}
	for objective in quest.objectives:
		if objective.type == Quest.DELIVER:
			needs[objective.item_id] = int(needs.get(objective.item_id, 0)) + int(objective.count)
	if quest.reward.get("source") == Quest.REWARD_INVENTORY and not quest.reward.get("held", false):
		var id := str(quest.reward.item.id)
		needs[id] = int(needs.get(id, 0)) + quest.reward_count()
	return needs


## The material or item id [param ref] names: an id, or a name ("Glowcap",
## "glowcaps", "leaf_carved_staff"), whatever its case, spaces and punctuation;
## "" when there is none. The whole id or name must match: a part is not enough,
## as "glowcap soup" is neither a glowcap nor a glowcap stew.
func _resolve_item(ref: Variant) -> String:
	if not ref is String:
		return ""
	var text: String = ref.strip_edges().to_lower()
	if world.has_item(text):
		return text
	text = _letters(text)
	if text == "":
		return ""
	for table: Dictionary in [world.materials, world.items]:
		for id: String in table:
			for known: String in [_letters(id), _letters(str(table[id].get("name", "")))]:
				if known != "" and (text == known or text == known + "s"):
					return id
	return ""


## [param text] in lower case with only its letters and digits.
static func _letters(text: String) -> String:
	var kept := ""
	for c in text.to_lower():
		if c.to_upper() != c or c.is_valid_int():
			kept += c
	return kept


## The NPC id [param ref] names: an id, a full name or a first name; "" when
## there is none.
func _resolve_npc(ref: Variant) -> String:
	if not ref is String or ref.strip_edges() == "":
		return ""
	var text: String = ref.strip_edges().to_lower()
	if not world.get_npc(text).is_empty():
		return text
	for id in world.npc_ids():
		var npc_name := str(world.get_npc(id).get("name", "")).to_lower()
		if npc_name == text or npc_name.get_slice(" ", 0) == text:
			return id
	return ""


## The place id [param ref] names: an id or a name ("the forest edge"); ""
## when there is no such place.
func _resolve_place(ref: Variant) -> String:
	if not ref is String or ref.strip_edges() == "":
		return ""
	var text: String = ref.strip_edges().to_lower()
	if _place_exists(text):
		return text
	for id in world.places:
		var place_name := str(world.places[id].get("name", "")).to_lower()
		if (place_name == text or place_name.trim_prefix("the ") == text.trim_prefix("the ")) and _place_exists(id):
			return id
	return ""


func _place_exists(place_id: String) -> bool:
	if has_place.is_valid():
		return has_place.call(place_id)
	return not world.get_place(place_id).is_empty()


func _inventory_of(npc_id: String) -> Inventory:
	return npc_inventory.call(npc_id) as Inventory if npc_inventory.is_valid() else null


func _talk_objective(quest: Quest, npc_id: String) -> int:
	for i in quest.objectives.size():
		var objective := quest.objectives[i]
		if objective.type == Quest.TALK and not objective.done and objective.npc_id == npc_id:
			return i
	return -1


func _npc_name(npc_id: String) -> String:
	return NpcPromptBuilder.npc_display_name(world.get_npc(npc_id)) if world != null else npc_id


func _day() -> int:
	return int(clock.day) if clock != null else 0


# --- Prompt lines -----------------------------------------------------------


static func _label(quest: Quest) -> String:
	return "\"%s\" (%s)" % [quest.title, quest.id]


func _objectives_line(quest: Quest, with_progress := false) -> String:
	var parts := PackedStringArray()
	for objective in quest.objectives:
		var text := Quest.objective_text(objective, world, true).to_lower()
		if with_progress:
			if objective.done:
				text += " [done]"
			elif objective.type == Quest.FETCH:
				text += " [has %d]" % int(objective.get("progress", 0))
			else:
				text += " [not yet]"
		parts.append(text)
	return "; ".join(parts)


func _reward_line(quest: Quest) -> String:
	if quest.is_penance():
		return "No reward: it lifts the ban."
	var item := quest.reward_item()
	if item == null:
		return "Reward: nothing."
	return "Reward: %s." % ("%d %s" % [quest.reward_count(), item.id] if quest.reward.source == Quest.REWARD_INVENTORY
			else "a %s made for it" % item.display_name)


func _things(objective: Dictionary) -> String:
	return "%d %s" % [int(objective.count), objective.item_id]


static func _cut(text: String, limit: int) -> String:
	return text if text.length() <= limit else text.left(limit - 1).strip_edges() + "…"
