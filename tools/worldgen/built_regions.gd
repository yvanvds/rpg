extends RefCounted
## The built regions of the continent (build_regions.py), for what shows them or looks
## at them: check_regions.gd, render_regions.gd and scenes/debug/world_walk.tscn. Their
## water is in built_water.gd.

const WORLD := "res://world_build"
## Of the haze, for a view of kilometres; the village's is thicker.
const FOG := 0.00006
const SHADOWS := 400.0
## Of the volumetric fog, when the player has it on. What lies beyond its length gets the
## fog of that whole length, so the two together say how much of the far land it hides:
## 1 - e^(-density * length), here 11%. With the village's (0.008 over 96 m) that was
## 54%, and the land went grey-blue (#279).
const VOLUMETRIC_FOG := 0.0003
const VOLUMETRIC_FOG_LENGTH := SHADOWS


## What terrain.json of the built [param world] says; empty when there is none.
static func facts(world: String) -> Dictionary:
	return read_json(world.path_join("terrain/terrain.json"))


static func read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var found: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return found if found is Dictionary else {}


## What is wrong with the [method facts] of built regions, or "": they were painted with other
## grounds than the game has now, so their numbers stand for something else.
static func problem_of(found: Dictionary) -> String:
	return "" if found.get("grounds") == GroundMix.grounds() else "they are painted with other grounds than the game has now"


## A Terrain3D with those regions and the grounds on them. The caller adds it to the
## tree: only then does it read them, and it must have its folder by then, or
## Terrain3D 1.1.0 crashes. It also needs a camera or a clipmap target.
static func open(world: String) -> Terrain3D:
	var terrain := Terrain3D.new()
	var found := facts(world)
	terrain.vertex_spacing = found.spacing
	# Else it warns that its textures are not saved in a file.
	terrain.free_editor_textures = false
	GroundMix.lay_on(terrain, found.sea_level)
	terrain.data_directory = world.path_join("terrain")
	return terrain


## The game's light and sky, for a view of kilometres: with less haze, down to below
## the horizon, and shadows that reach farther. The caller adds it to the tree.
static func light() -> Node:
	var made: Node = load("res://scenes/env/world_environment.tscn").instantiate()
	# Not the one that every scene shares.
	var look: Environment = made.environment.duplicate(true)
	look.fog_density = FOG
	look.volumetric_fog_density = VOLUMETRIC_FOG
	look.volumetric_fog_length = VOLUMETRIC_FOG_LENGTH
	var sky: ShaderMaterial = look.sky.sky_material
	sky.set_shader_parameter(&"ground_bottom_color", sky.get_shader_parameter(&"ground_horizon_color"))
	made.environment = look
	made.get_node(^"Sun").directional_shadow_max_distance = SHADOWS
	return made
