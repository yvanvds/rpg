extends RefCounted
## The surfaces of the lakes and rivers of the continent (build_water.py, #268), and
## the sea round it, for the scenes that show the built world
## (built_regions.gd is the ground).

const BuiltRegions := preload("res://tools/worldgen/built_regions.gd")
const MATERIAL := "res://scenes/world/water_material.tres"
## The rings of the ocean's mesh, each twice as wide as the one before: to the horizon.
const OCEAN_LODS := 10
## The ocean of Terrain3D's example material, calm and murky enough that the end of
## the sea bed does not show. Its waves reach 0.35 m above its level at most, which
## build_water.py counts on.
## Its foam is the shader's shore foam: a noise, times how near the ground is behind the
## water, less foam_height. The water is as good as clear there, so the noise has to be
## strong enough to close into a line: with the example's (an intensity of 1.3 over a
## shore_blend of 1 m) only its peaks came through, as white specks on the sand (#278).
const OCEAN := {
	"height_scale": 0.4,
	"visible_depth": 25.0,
	"foam_height": 1.0,
	"foam_shore_intensity": 6.0,
	"foam_noise_scale": 0.6,
	"shore_blend": 0.3,
}


## What water.json of the built [param world] says; empty when there is none.
static func facts(world: String) -> Dictionary:
	return BuiltRegions.read_json(world.path_join("water/water.json"))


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
		arrays[Mesh.ARRAY_INDEX] = file.get_buffer(int(facts_of.triangles) * 12).to_int32_array()
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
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
	terrain.ocean_enabled = true
	terrain.ocean_material.set_shader_parameter("sea_level", level)
	for setting: String in OCEAN:
		terrain.ocean_material.set_shader_parameter(setting, OCEAN[setting])
