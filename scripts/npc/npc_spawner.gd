class_name NpcSpawner
extends Node3D
## Puts the NPCs of the world data (data/npcs/, WorldData) into the village:
## one Npc (scenes/npc/npc.tscn) at each NPC's NpcSpawn. A child of the
## Village (scenes/world/village.tscn), outside its areas, so the NPCs'
## bodies are not baked into the navigation mesh.
##
## Each NPC carries the inventory its sheet lists (Npc.inventory), and
## wears the gear its sheet's "body" gives (Npc.equipment; NpcBody builds
## its model from them).
##
## It also gives the NPC actions their world: [member world_hooks] answers
## walk_to against the village's places and moves the NPC's body, give_item
## against the NPC's inventory, moving the items to the player's, and the
## quest actions through the village's QuestLog.
##
## It saves the NPCs with the SaveSystem autoload: their positions, goals and
## inventories as the "npcs" section of world.json, and each NPC's memory
## (Npc.memory) as npc_memory/<id>.json.

## The NPC body scene.
@export var npc_scene: PackedScene = preload("res://scenes/npc/npc.tscn")

## The hooks NPC actions are checked and applied through, for an
## NpcActionRegistry: [code]NpcActionRegistry.create_default(spawner.world_hooks)[/code].
var world_hooks: VillageWorldHooks

## The world.json section and the save directory the NPCs are saved in.
const SAVE_SECTION := "npcs"
const MEMORY_DIRECTORY := "npc_memory"

## id -> Npc.
var _npcs := {}


func _ready() -> void:
	world_hooks = VillageWorldHooks.new(self)
	spawn_all()
	var save_system := get_node_or_null("/root/SaveSystem")
	if save_system != null:
		save_system.register_section(SAVE_SECTION, save_npcs, load_npcs)
		save_system.register_directory(MEMORY_DIRECTORY, save_memories, load_memories)


func _exit_tree() -> void:
	var save_system := get_node_or_null("/root/SaveSystem")
	if save_system != null:
		save_system.unregister_section(SAVE_SECTION)
		save_system.unregister_directory(MEMORY_DIRECTORY)


## Every NPC's position and goals: [code]{id: Npc.save_state()}[/code].
func save_npcs() -> Dictionary:
	var data := {}
	for id in _npcs:
		data[id] = _npcs[id].save_state()
	return data


## Puts the NPCs back from [method save_npcs]' data. NPCs not in it stay
## where they are; ids not in the village are ignored.
func load_npcs(data: Dictionary) -> void:
	for id in data:
		if _npcs.has(id) and data[id] is Dictionary:
			_npcs[id].load_state(data[id])


## Every NPC's memory: [code]{id: NpcMemory.to_dict()}[/code].
func save_memories() -> Dictionary:
	var data := {}
	for id in _npcs:
		data[id] = _npcs[id].memory.to_dict()
	return data


## Gives the NPCs their memories from [method save_memories]' data; an NPC
## not in it starts with an empty memory.
func load_memories(data: Dictionary) -> void:
	for id in _npcs:
		if data.get(id) is Dictionary:
			_npcs[id].memory.from_dict(data[id])
		else:
			_npcs[id].memory.clear()


## The village this spawner belongs to: its parent.
func get_village() -> Village:
	return get_parent() as Village


## Spawns every NPC in the world data that is not spawned yet. An NPC
## without an NpcSpawn on the map is skipped, with an error.
func spawn_all() -> void:
	var village := get_village()
	var world := get_node("/root/WorldData")
	for id in world.npc_ids():
		if _npcs.has(id):
			continue
		var spawn := village.get_npc_spawn(id)
		if spawn == null:
			push_error("NpcSpawner: no NpcSpawn for NPC \"%s\"" % id)
			continue
		var npc: Npc = npc_scene.instantiate()
		npc.setup(id, world.get_npc(id), village, village.get_node("%Player"), get_node_or_null("/root/GameClock"))
		npc.inventory = Inventory.from_entries(world, world.get_npc(id).get("inventory", []))
		npc.equipment = NpcBody.equipment(world.get_npc(id), world)
		add_child(npc)
		npc.global_position = spawn.global_position
		npc.face(-spawn.global_basis.z)
		npc.reset_physics_interpolation()
		_npcs[id] = npc


## The Npc with [param id], or null.
func get_npc(id: String) -> Npc:
	return _npcs.get(id)


## Every spawned Npc, in world-data order.
func get_npcs() -> Array[Npc]:
	var result: Array[Npc] = []
	result.assign(_npcs.values())
	return result


## The NPCs within [param radius] metres of [param at], walls or no walls,
## nearest first.
func npcs_within(at: Vector3, radius: float) -> Array[Npc]:
	var near := get_npcs().filter(func(npc: Npc) -> bool: return npc.global_position.distance_to(at) <= radius)
	near.sort_custom(func(a: Npc, b: Npc) -> bool:
		return a.global_position.distance_squared_to(at) < b.global_position.distance_squared_to(at))
	return near


## The NPCs within [param radius] metres of the player, nearest first.
func npcs_near_player(radius: float) -> Array[Npc]:
	var near := get_npcs().filter(func(npc: Npc) -> bool: return npc.distance_to_player() <= radius)
	near.sort_custom(func(a: Npc, b: Npc) -> bool: return a.distance_to_player() < b.distance_to_player())
	var result: Array[Npc] = []
	result.assign(near)
	return result
