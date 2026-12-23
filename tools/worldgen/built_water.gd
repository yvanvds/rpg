extends RefCounted
## The surfaces of the lakes and rivers of the continent (build_water.py, #268), and
## the sea round it, for the scenes that show the built world
## (built_regions.gd is the ground).

const BuiltRegions := preload("res://tools/worldgen/built_regions.gd")
const MATERIAL := "res://scenes/world/water_material.tres"
## The rings of the ocean's mesh, each twice as wide as the one before: to the horizon.
const OCEAN_LODS := 11
## Metres between the vertices of the first ring, as in the ground, so that the edge of
## the sea follows the beach.
const OCEAN_SPACING := 2.0
## The sea's look, on Terrain3D's ocean mesh. Its waves reach 0.35 m above its level at
## most, which build_water.py counts on.
const SEA_MATERIAL := "res://scenes/world/sea_material.tres"


## What water.json of the built [param world] says; empty when there is none, or one from
## before the water knew how far it is from the sea (#288): that has to be built again.
static func facts(world: String) -> Dictionary:
	var built := BuiltRegions.read_json(world.path_join("water/water.json"))
	return built if built.has("to_sea") else {}


## The water of the built [param world]: a mesh for each 512 x 512 m with some in it.
## Without any built it has no children. It has no collision.
static func open(world: String) -> Node3D:
	var water := Node3D.new()
	water.name = "Water"
	var file := FileAccess.open(world.path_join("water/water.bin"), FileAccess.READ)
	var material: Material = load(MATERIAL)
	for facts_of: Dictionary in facts(world).get("meshes", []):
		var count := int(facts_of.vertices)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = file.get_buffer(count * 12).to_vector3_array()
		arrays[Mesh.ARRAY_NORMAL] = file.get_buffer(count * 12).to_vector3_array()
		# The way it runs, in m/s east and south.
		arrays[Mesh.ARRAY_TEX_UV] = file.get_buffer(count * 8).to_vector2_array()
		# The metres it still has to go to the sea.
		arrays[Mesh.ARRAY_CUSTOM0] = file.get_buffer(count * 4).to_float32_array()
		arrays[Mesh.ARRAY_INDEX] = file.get_buffer(int(facts_of.triangles) * 12).to_int32_array()
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
				Mesh.ARRAY_CUSTOM_R_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		mesh.surface_set_material(0, material)
		var part := MeshInstance3D.new()
		part.mesh = mesh
		part.position = Vector3(facts_of.at[0], 0, facts_of.at[1])
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		water.add_child(part)
	return water


## Puts the sea round [param terrain], at [param level], out to the horizon.
static func add_sea(terrain: Terrain3D, level: float) -> void:
	terrain.ocean_mesh_lods = OCEAN_LODS
	terrain.ocean_vertex_spacing = OCEAN_SPACING
	terrain.ocean_material = load(SEA_MATERIAL)
	terrain.ocean_material.set_shader_parameter("sea_level", level)
	terrain.ocean_enabled = true
