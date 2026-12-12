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
## and the RecipeBookScreen (scenes/ui/recipe_book_screen.tscn) the
## recipe_book action (B) opens. The areas hold the material pickups
## ([MaterialPickup]).
##
## On ready, the player is put at the player spawn, and the navigation mesh
## is baked from the areas' static colliders on a worker thread:
## [signal navigation_ready] tells when NPCs can find paths.
##
## The village saves the game clock, the player, the player's inventory, the
## player's recipe book and which pickups are gathered with the SaveSystem
## autoload (the "clock", "player", "inventory", "recipes" and "pickups"
## sections of world.json; the
## NpcSpawner saves the NPCs), and saves the game on the save_game action
## (F5) in a game session.

## Emitted once the navigation mesh is baked and the navigation map has
## picked it up.
signal navigation_ready

const SAVE_SECTIONS := ["clock", "player", "inventory", "recipes", "pickups"]

var _navigation_ready := false
var _pending_bakes := 0

@onready var player: Player = %Player
@onready var player_spawn: Marker3D = %PlayerSpawn
@onready var conversation: Conversation = %Conversation
@onready var inventory_screen: InventoryScreen = %InventoryScreen
@onready var crafting_panel: CraftingPanel = %CraftingPanel
@onready var recipe_book_screen: RecipeBookScreen = %RecipeBookScreen


func _ready() -> void:
	spawn_player()
	inventory_screen.setup(player)
	recipe_book_screen.setup(player)
	crafting_panel.setup(player, recipe_book_screen)
	var save_system := _save_system()
	var clock := get_node_or_null("/root/GameClock")
	if save_system != null:
		if clock != null:
			save_system.register_section("clock", clock.save_state, clock.load_state)
		save_system.register_section("player", player.save_state, player.load_state)
		save_system.register_section("inventory", player.inventory.to_dict, player.inventory.load_dict)
		save_system.register_section("recipes", player.recipe_book.to_dict, player.recipe_book.load_dict)
		save_system.register_section("pickups", save_pickups, load_pickups)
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


## Saves the game (the save_game action) and tells the player how it went.
## Outside a game session (the village run on its own, or in a test) it
## only says saving is off. Returns whether it saved.
func save_game() -> bool:
	var save_system := _save_system()
	if save_system == null or not save_system.session_active:
		player.show_message("Saving is off: start the game from the main menu.")
		return false
	var err: Error = save_system.save_game()
	player.show_message("Game saved." if err == OK else "Could not save the game (%s)." % error_string(err))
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
