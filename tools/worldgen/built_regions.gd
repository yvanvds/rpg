extends RefCounted
## The built regions of the continent (build_regions.py), for the tools that look
## at them: check_regions.gd and render_regions.gd.

const TEXTURES := "res://assets/ground/ground_textures.tres"
const MATERIAL := "res://assets/ground/ground_material.tres"
const WORLD := "res://world_build"


## What terrain.json of the built [param world] says; empty when there is none.
static func facts(world: String) -> Dictionary:
	return read_json(world.path_join("terrain/terrain.json"))


static func read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var found: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return found if found is Dictionary else {}


## A Terrain3D with those regions and their textures. The caller adds it to the
## tree: only then does it read them, and it must have its folder by then, or
## Terrain3D 1.1.0 crashes. It also needs a camera or a clipmap target.
static func open(world: String) -> Terrain3D:
	var terrain := Terrain3D.new()
	terrain.vertex_spacing = facts(world).spacing
	# Else it warns that its textures are not saved in a file.
	terrain.free_editor_textures = false
	terrain.material = load(MATERIAL)
	terrain.assets = load(TEXTURES)
	terrain.data_directory = world.path_join("terrain")
	return terrain
