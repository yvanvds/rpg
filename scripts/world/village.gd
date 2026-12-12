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
## that talking to an NPC opens.
##
## On ready, the player is put at the player spawn, and the navigation mesh
## is baked from the areas' static colliders on a worker thread:
## [signal navigation_ready] tells when NPCs can find paths.

## Emitted once the navigation mesh is baked and the navigation map has
## picked it up.
signal navigation_ready

var _navigation_ready := false
var _pending_bakes := 0

@onready var player: Player = %Player
@onready var player_spawn: Marker3D = %PlayerSpawn
@onready var conversation: Conversation = %Conversation


func _ready() -> void:
	spawn_player()
	var areas := get_areas()
	_pending_bakes = areas.size()
	for area in areas:
		area.bake_finished.connect(_on_bake_finished, CONNECT_ONE_SHOT)
		area.bake_navigation_mesh(true)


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
