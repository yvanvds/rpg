class_name NpcSpawner
extends Node3D
## Puts the NPCs of the world data (data/npcs/, WorldData) into the village:
## one Npc (scenes/npc/npc.tscn) at each NPC's NpcSpawn. A child of the
## Village (scenes/world/village.tscn), outside its areas, so the NPCs'
## bodies are not baked into the navigation mesh.
##
## It also gives the NPC actions their world: [member world_hooks] answers
## walk_to against the village's places and moves the NPC's body.

## The NPC body scene.
@export var npc_scene: PackedScene = preload("res://scenes/npc/npc.tscn")

## The hooks NPC actions are checked and applied through, for an
## NpcActionRegistry: [code]NpcActionRegistry.create_default(spawner.world_hooks)[/code].
var world_hooks: VillageWorldHooks

## id -> Npc.
var _npcs := {}


func _ready() -> void:
	world_hooks = VillageWorldHooks.new(self)
	spawn_all()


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
		add_child(npc)
		npc.global_position = spawn.global_position
		npc.face(-spawn.global_basis.z)
		_npcs[id] = npc


## The Npc with [param id], or null.
func get_npc(id: String) -> Npc:
	return _npcs.get(id)


## Every spawned Npc, in world-data order.
func get_npcs() -> Array[Npc]:
	var result: Array[Npc] = []
	result.assign(_npcs.values())
	return result


## The NPCs within [param radius] metres of the player, nearest first.
func npcs_near_player(radius: float) -> Array[Npc]:
	var near := get_npcs().filter(func(npc: Npc) -> bool: return npc.distance_to_player() <= radius)
	near.sort_custom(func(a: Npc, b: Npc) -> bool: return a.distance_to_player() < b.distance_to_player())
	var result: Array[Npc] = []
	result.assign(near)
	return result
