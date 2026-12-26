class_name Village
extends Node3D
## The village map (scenes/world/village.tscn), the game's main scene.
##
## The map is made of areas: NavigationRegion3D children of this node, each
## holding everything the area is made of: its [Terrain], roads, buildings,
## props, dressing, its [Place] markers (one per place id in data/places/) and
## [NpcSpawn]s. There is one area now, Mossbrook; more can be added later as
## sibling regions (or scenes instanced as siblings), and the place and spawn
## lookups here search them all.
##
## The village also holds the Conversation UI (scenes/ui/conversation.tscn)
## that talking to an NPC opens, the InventoryScreen
## (scenes/ui/inventory_screen.tscn) the inventory action (I) opens, the
## CraftingPanel (scenes/ui/crafting_panel.tscn) the crafting bench opens,
## the RecipeBookScreen (scenes/ui/recipe_book_screen.tscn) the
## recipe_book action (B) opens, and the QuestLogScreen
## (scenes/ui/quest_log_screen.tscn) the quest_log action (J) opens, and the
## SettingsScreen (scenes/ui/settings_screen.tscn) the settings action (Esc)
## opens. The areas hold the material pickups ([MaterialPickup]).
##
## It holds the player's quests ([member quest_log]), checked against the
## world data, the NPCs' and the player's inventories and the map's place
## markers, and moves their visit objectives on when the player comes within
## QuestLog.VISIT_RADIUS of a place.
##
## It holds what has happened in the world ([member events]), and passes the
## news on every game hour. When news reaches an NPC, the NPC's own telling of
## it is made in the background ([method tell_news]), so that the player does
## not have to wait for it.
##
## It holds the law ([member law]): every game hour, what the NPCs reported goes to
## whoever keeps the law where they live, who decides in the background
## ([method hold_council]). When the player comes to answer a summons, it calls the
## council together there and opens the hearing ([method check_hearing]).
##
## It has the NPCs keep in mind what the player did to them and theirs
## (NpcGrievances), and what they did for them since: a quest done
## ([method _on_quest_completed]) and a gift ([method give_gift]).
##
## What the NPCs see and hear of the player is up to its [member witnesses]: they
## look round every Witnesses.LOOK_SEC, and taking something that belongs to an
## NPC ([OwnedGoods], in the areas) makes a theft.
##
## On ready, the player is put at the player spawn, and the navigation mesh
## is baked from the areas' static colliders on a worker thread:
## [signal navigation_ready] tells when NPCs can find paths.
##
## The village saves the game clock, the player (with their name), the
## player's look, the player's inventory, what the player wears, the
## player's recipe book, which pickups are gathered and goods taken, the quests
## the events and the law's cases
## with the SaveSystem autoload (the "clock", "player", "appearance", "inventory",
## "equipment", "recipes", "pickups", "goods", "quests", "events" and "law" sections of world.json;
## a new game starts from the character creator's "player" and
## "appearance"; the NpcSpawner saves the NPCs), and saves the game on the
## save_game action (F5) in a game session.

## Emitted once the navigation mesh is baked and the navigation map has
## picked it up.
signal navigation_ready

const SAVE_SECTIONS := ["clock", "player", "appearance", "inventory", "equipment", "recipes", "pickups", "goods",
	"quests", "events", "law"]
## How often, in seconds, the player's distance to the places quests send
## them to is checked.
const VISIT_CHECK_SEC := 0.25

## The player's quests. Made before the NPCs' hooks need it; set up in
## _ready.
var quest_log := QuestLog.new()
## What has happened in the world, and who knows of it. Set up in _ready.
var events := WorldEvents.new()
## What was reported of the player, and what was decided about it. Set up in
## _ready.
var law := LawBook.new()
## What the NPCs notice of the player.
var witnesses := Witnesses.new(self)
## The hearing under way, until its verdict, or null.
var hearing: Hearing

var _navigation_ready := false
var _pending_bakes := 0
var _visit_check_left := 0.0
var _look_left := 0.0
## The ids of the NPCs whose news is to be put in their words; see
## [method tell_news].
var _news_for: Array[String] = []
var _telling_news := false
var _in_council := false
## The id of the case the council was called together for; "" once the player has
## left the place.
var _called_for := ""

@onready var player: Player = %Player
@onready var player_spawn: Marker3D = %PlayerSpawn
@onready var conversation: Conversation = %Conversation
@onready var inventory_screen: InventoryScreen = %InventoryScreen
@onready var crafting_panel: CraftingPanel = %CraftingPanel
@onready var recipe_book_screen: RecipeBookScreen = %RecipeBookScreen
@onready var quest_log_screen: QuestLogScreen = %QuestLogScreen
@onready var settings_screen: SettingsScreen = %SettingsScreen
## The NpcSpawner (untyped: naming NpcSpawner here would make a preload
## cycle through scenes/npc/npc.tscn).
@onready var npc_spawner: Node3D = $Npcs
@onready var sun_cycle: SunCycle = $SunCycle


func _ready() -> void:
	spawn_player()
	inventory_screen.setup(player)
	recipe_book_screen.setup(player)
	crafting_panel.setup(player, recipe_book_screen)
	var clock := get_node_or_null("/root/GameClock")
	quest_log.setup(get_node("/root/WorldData"), player.inventory,
			func(id: String) -> Inventory:
				var npc: Npc = npc_spawner.get_npc(id)
				return npc.inventory if npc != null else null,
			func(id: String) -> bool: return get_place(id) != null,
			clock)
	quest_log_screen.setup(player, quest_log)
	settings_screen.setup(player)
	events.setup(get_node("/root/WorldData"), clock)
	events.learned.connect(func(_event: Dictionary, npc_id: String) -> void: tell_news(npc_id))
	for goods in OwnedGoods.all(self):
		goods.interacted.connect(func(_player: Node) -> void: witnesses.theft(goods))
	quest_log.player_equipment = player.equipment
	quest_log.item_handed_over.connect(func(npc_id: String, item: Item, count: int) -> void:
		events.find_stolen(npc_id, item)
		events.give_back(npc_id, item, count))
	player.hud.watch_quests(quest_log)  # Before the law, which says what a finished quest led to.
	law.setup(get_node("/root/WorldData"), events, quest_log)
	law.decided.connect(_on_decided)
	law.lifted.connect(_on_lifted)
	quest_log.penance_for = func(id: String) -> Dictionary:
		var npc: Npc = npc_spawner.get_npc(id)
		return law.penance_terms(id, nearest_place(npc.global_position)) if npc != null else {}
	quest_log.quest_completed.connect(_on_quest_completed)
	conversation.opened.connect(func(_npc: Npc) -> void: witnesses.look_round())
	if clock != null:
		clock.hour_changed.connect(_on_hour_changed)
	var save_system := _save_system()
	if save_system != null:
		if clock != null:
			save_system.register_section("clock", clock.save_state, clock.load_state)
		save_system.register_section("player", player.save_state, player.load_state)
		save_system.register_section("appearance", player.appearance_state, player.load_appearance)
		save_system.register_section("inventory", player.inventory.to_dict, player.inventory.load_dict)
		save_system.register_section("equipment", player.equipment.to_dict, player.equipment.load_dict)
		save_system.register_section("recipes", player.recipe_book.to_dict, player.recipe_book.load_dict)
		save_system.register_section("pickups", save_pickups, load_pickups)
		save_system.register_section("goods", save_goods, load_goods)
		save_system.register_section("quests", quest_log.to_dict, quest_log.load_dict)
		save_system.register_section("events", events.to_dict, events.load_dict)
		save_system.register_section("law", law.to_dict, law.load_dict)  # Its cases are about events.
	var areas := get_areas()
	_pending_bakes = areas.size()
	for area in areas:
		area.bake_finished.connect(_on_bake_finished, CONNECT_ONE_SHOT)
		area.bake_navigation_mesh(true)


func _exit_tree() -> void:
	var save_system := _save_system()
	if save_system != null:
		for section in SAVE_SECTIONS:
			save_system.unregister_section(section)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"save_game"):
		save_game()
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	_visit_check_left -= delta
	if _visit_check_left <= 0.0:
		_visit_check_left = VISIT_CHECK_SEC
		check_visits()
		check_hearing()
	_look_left -= delta
	if _look_left <= 0.0:
		_look_left = Witnesses.LOOK_SEC
		witnesses.look_round()


## Moves on the quests' visit objectives for the places the player is
## within QuestLog.VISIT_RADIUS of (horizontally); the HUD tells the player.
func check_visits() -> void:
	for place_id in quest_log.pending_visits():
		if _is_at(player, place_id):
			quest_log.visit(place_id)


## Whether [param body] is within QuestLog.VISIT_RADIUS of [param place_id]
## (horizontally).
func _is_at(body: Node3D, place_id: String) -> bool:
	var at := get_place_position(place_id)
	var offset := body.global_position - at
	offset.y = 0.0
	return at != Vector3.INF and offset.length() <= QuestLog.VISIT_RADIUS


## Opens the hearing the player is summoned to, when they are where it is held and
## so is everyone who judges them. Those who are elsewhere are sent for; the player
## waits for them there, or comes back. Not while the player is busy with something
## else.
func check_hearing() -> void:
	if hearing != null or conversation.is_open() or not player.controls_enabled:
		return
	for case in law.summonses():
		var seat: String = law.law_of(case.village).seat
		if not _is_at(player, seat):
			continue
		var judges: Array[Npc] = []
		for id in law.judges(case):
			var npc: Npc = npc_spawner.get_npc(id)
			if npc != null:
				judges.append(npc)
		if judges.is_empty():
			continue
		var away := judges.filter(func(npc: Npc) -> bool: return not _is_at(npc, seat))
		if away.is_empty():
			_called_for = ""
			hold_hearing(case, judges)
			return
		for npc: Npc in away:
			if npc.wanted_place() != seat:
				npc.set_goal({"type": Npc.GOAL_WALK_TO, "place": seat})
		if _called_for != case.id:
			_called_for = case.id
			player.show_message("Summoned by %s" % law.law_of(case.village).called, "They are on their way",
					"Wait here to be heard.")
		return
	_called_for = ""


## Opens the hearing of [param case] before [param judges], and waits for the
## verdict, which comes after the conversation when the player leaves early.
func hold_hearing(case: Dictionary, judges: Array[Npc]) -> void:
	hearing = conversation.open_hearing(case, judges, player)
	if hearing == null:
		return
	await hearing.concluded
	hearing = null
	for npc in judges:
		conversation.compact_memory(npc)


## Has the NPC [param npc_id] put the news it was told in its own words
## (NpcNews.prepare), in the background: one NPC at a time, and none while a
## conversation is open, so that a reply never waits behind it. What fails
## is made in the NPC's next conversation.
func tell_news(npc_id: String) -> void:
	if not npc_id in _news_for:
		_news_for.append(npc_id)
	if _telling_news:
		return
	_telling_news = true
	# News reaches several NPCs in one step: wait until it is done.
	await get_tree().process_frame
	while not _news_for.is_empty():
		if conversation.is_open():
			await conversation.closed
			continue
		var npc: Npc = npc_spawner.get_npc(_news_for.pop_front())
		if npc != null:
			await NpcNews.prepare(npc.sheet, events, npc.memory, conversation.get_provider())
	_telling_news = false


func _on_hour_changed(_hour: int) -> void:
	release_news()
	report_suspicions()
	law.file_reports()
	hold_council()
	events.advance()
	for npc: Npc in npc_spawner.get_npcs():
		NpcGrievances.note(npc.npc_id, npc.memory, events)


## Lets the events spread that were held back while the player stood over the
## one it happened to (WorldEvents.hold), once the player is out of earshot.
func release_news() -> void:
	for event in events.held():
		var npc: Npc = npc_spawner.get_npc(event.target)
		if npc == null or npc.distance_to_player() > WorldEvents.EARSHOT:
			events.release(event)


## Has the NPCs report the player for what they are sure enough of
## (NpcSuspicion.report), except one the player is still within earshot of.
func report_suspicions() -> void:
	for npc: Npc in npc_spawner.get_npcs():
		if npc.distance_to_player() > WorldEvents.EARSHOT:
			NpcSuspicion.report(npc.npc_id, events)


## Has whoever keeps the law decide the cases that wait (LawBook.decide), in the
## background: one at a time, and none while a conversation is open. What fails is
## tried again the next hour.
func hold_council() -> void:
	if _in_council:
		return
	_in_council = true
	for case in law.open_cases():
		if conversation.is_open():
			await conversation.closed
		await law.decide(case, conversation.get_provider())
	_in_council = false


## Tells the player of a decision that is no order for the journal.
func _on_decided(case: Dictionary) -> void:
	var notice := law.notice(case)
	if not notice.is_empty():
		player.show_message("Decided by %s" % law.law_of(case.village).called, notice.title, notice.body,
				&"" if case.penalty in [LawBook.DISMISS, LawBook.WATCH] else BvToasts.KIND_DANGER)


## Tells the player that a ban is lifted.
func _on_lifted(case: Dictionary) -> void:
	var notice := law.lifted_notice(case)
	if not notice.is_empty():
		player.show_message("Decided by %s" % law.law_of(case.village).called, notice.title, notice.body)


## A quest done for an NPC goes some way to make up for what it holds against the
## player. An order or a penance does not: that only settles things with the law.
func _on_quest_completed(quest: Quest) -> void:
	var npc: Npc = npc_spawner.get_npc(quest.giver)
	if npc != null and not quest.is_order() and not quest.is_penance():
		npc.memory.deed_done()


## The player gives [param npc] one of [param item], as it is in their pack. What was
## stolen from that NPC is then back with it, also for an order to bring it, and what was stolen from another is seen
## for what it is; a gift that matters (NpcMemory.note_gift) counts as a deed. Returns
## whether there was one to give.
func give_gift(npc: Npc, item: Item) -> bool:
	if not player.inventory.remove(item.id, 1, item.owner):
		return false
	npc.inventory.add(item.handed_to(npc.npc_id))
	events.find_stolen(npc.npc_id, item)
	law.give_back(npc.npc_id, item)
	if npc.memory.note_gift(item):
		npc.memory.deed_done()
	return true


## Saves the game (the save_game action) and tells the player how it went.
## Outside a game session (the village run on its own, or in a test) it
## only says saving is off. Returns whether it saved.
func save_game() -> bool:
	var save_system := _save_system()
	if save_system == null or not save_system.session_active:
		player.show_message("Saving is off", "No game session", "Start the game from the main menu.",
				BvToasts.KIND_WARNING)
		return false
	var err: Error = save_system.save_game()
	if err == OK:
		var clock := get_node_or_null("/root/GameClock")
		player.show_message("Game saved", "Day %d, %s" % [clock.day, clock.format_time()] if clock != null else "")
	else:
		player.show_message("Save failed", error_string(err), "Try again, or quit and check the disk.",
				BvToasts.KIND_DANGER)
	return err == OK


## Which pickups are gathered, for a save: [code]{pickup path: day gathered}[/code],
## the paths relative to the village.
func save_pickups() -> Dictionary:
	var data := {}
	for pickup in MaterialPickup.all(self):
		if pickup.taken_day > 0:
			data[str(get_path_to(pickup))] = pickup.taken_day
	return data


## Puts the pickups back as [method save_pickups] found them: those in
## [param data] gathered (until the day after), the others there to pick up.
func load_pickups(data: Dictionary) -> void:
	for pickup in MaterialPickup.all(self):
		var day: Variant = data.get(str(get_path_to(pickup)), 0)
		pickup.taken_day = int(day) if day is float or day is int else 0
		pickup.refresh()


## Which goods are taken, for a save: [code]{"taken": [goods path]}[/code], the
## paths relative to the village.
func save_goods() -> Dictionary:
	var paths := []
	for goods in OwnedGoods.all(self):
		if goods.taken:
			paths.append(str(get_path_to(goods)))
	return {"taken": paths}


## Puts the goods back as [method save_goods] found them.
func load_goods(data: Dictionary) -> void:
	var paths: Variant = data.get("taken", [])
	for goods in OwnedGoods.all(self):
		goods.taken = paths is Array and str(get_path_to(goods)) in paths


## How much daylight there is now, from 0 (night) to 1 (SunCycle.daylight).
func daylight() -> float:
	return sun_cycle.daylight(sun_cycle.clock.hour) if sun_cycle.clock != null else 1.0


## The material pickups on the map, in tree order.
func get_pickups() -> Array[MaterialPickup]:
	return MaterialPickup.all(self)


## The map's areas: the NavigationRegion3D children of this node.
func get_areas() -> Array[NavigationRegion3D]:
	var result: Array[NavigationRegion3D] = []
	for child in get_children():
		if child is NavigationRegion3D:
			result.append(child)
	return result


## Puts the player at the player spawn, facing the way it faces.
func spawn_player() -> void:
	player.global_position = player_spawn.global_position
	player.velocity = Vector3.ZERO
	player.look_toward(-player_spawn.global_basis.z)
	player.reset_physics_interpolation()


## The [Place] marker for [param place_id], or null when the map has none.
func get_place(place_id: String) -> Place:
	return Place.find(self, place_id)


## Where the place [param place_id] is: its marker's position. Vector3.INF,
## with an error, when the map has no such place.
func get_place_position(place_id: String) -> Vector3:
	var place := get_place(place_id)
	if place == null:
		push_error("Village: no place marker for \"%s\"" % place_id)
		return Vector3.INF
	return place.global_position


## The id of the place whose marker is nearest to [param at], or "" when the
## map has none.
func nearest_place(at: Vector3) -> String:
	var nearest := ""
	var distance := INF
	for place in Place.all(self):
		if place.global_position.distance_to(at) < distance:
			distance = place.global_position.distance_to(at)
			nearest = place.place_id
	return nearest


## The place ids of every marker on the map, in tree order.
func place_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for place in Place.all(self):
		ids.append(place.place_id)
	return ids


## The spawn point of the NPC [param npc_id], or null when the map has none.
func get_npc_spawn(npc_id: String) -> NpcSpawn:
	for spawn in NpcSpawn.all(self):
		if spawn.npc_id == npc_id:
			return spawn
	return null


## Whether the navigation mesh is baked and in use.
func is_navigation_ready() -> bool:
	return _navigation_ready


## The navigation map the areas are on.
func get_navigation_map() -> RID:
	return get_world_3d().navigation_map


func _on_bake_finished() -> void:
	_pending_bakes -= 1
	if _pending_bakes > 0:
		return
	# The map picks up the new meshes at its next sync.
	NavigationServer3D.map_changed.connect(_on_map_changed)


func _on_map_changed(map: RID) -> void:
	if map != get_navigation_map():
		return
	NavigationServer3D.map_changed.disconnect(_on_map_changed)
	_navigation_ready = true
	navigation_ready.emit()


func _save_system() -> Node:
	return get_node_or_null("/root/SaveSystem")
