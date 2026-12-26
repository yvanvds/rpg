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
## The render layer of all of the water, and of nothing else: the lights that fill the shade
## under SDFGI leave it out (scenes/env/world_environment.tscn), and the sky below is only
## for it (#297).
const LAYER := WaterLevel.RENDER_LAYER
## Metres that the sky for the water reaches: past what one sees, so it has no edge.
const SKY_SIZE := 100000.0


## What water.json of the built [param world] says; empty when there is none, or one from
## before the water knew how wide and deep it is (#290): that has to be built again.
static func facts(world: String) -> Dictionary:
	var built := BuiltRegions.read_json(world.path_join("water/water.json"))
	return built if "depth" in built.get("vertex", []) else {}


## The water of the built [param world]: a mesh for each 512 x 512 m with some in it.
## Without any built it has no children. It has no collision; [param level], if given,
## gets to know where it is.
static func open(world: String, level: WaterLevel = null) -> Node3D:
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
		# The metres it still has to go to the sea, those that its river is wide, and its depth.
		arrays[Mesh.ARRAY_CUSTOM0] = file.get_buffer(count * 12).to_float32_array()
		arrays[Mesh.ARRAY_INDEX] = file.get_buffer(int(facts_of.triangles) * 12).to_int32_array()
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
				Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		mesh.surface_set_material(0, material)
		var part := MeshInstance3D.new()
		part.mesh = mesh
		part.position = Vector3(facts_of.at[0], 0, facts_of.at[1])
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		part.layers = LAYER
		water.add_child(part)
		if level != null:
			level.add_mesh(part.position, mesh.get_aabb(), arrays)
	return water


## Puts the sea round [param terrain], at [param level], out to the horizon. The terrain
## must be in the tree: only then has it read the heights that the water's look needs.
## Returns what tells where the water is, which also moves the sea's waves; [method open]
## adds the lakes and rivers to it. With a [param sun] the view under water is there too
## ([UnderwaterView]), lit by it.
static func add_sea(terrain: Terrain3D, level: float, sun: DirectionalLight3D = null) -> WaterLevel:
	terrain.ocean_mesh_lods = OCEAN_LODS
	terrain.ocean_vertex_spacing = OCEAN_SPACING
	terrain.ocean_render_layers = LAYER
	terrain.ocean_material = load(SEA_MATERIAL)
	terrain.ocean_material.set_shader_parameter("sea_level", level)
	terrain.ocean_enabled = true
	# The terrain keeps both by this, also before any water is there that uses the second.
	var materials: Array[ShaderMaterial] = [terrain.ocean_material, load(MATERIAL)]
	_show_ground(terrain, materials)
	terrain.data.maps_changed.connect(_show_ground.bind(terrain, materials))
	terrain.add_child(_sky())
	var water := WaterLevel.new()
	water.name = "WaterLevel"
	water.terrain = terrain
	water.sea_level = level
	water.sea_material = terrain.ocean_material
	# Where the rivers come to the sea they have its waves.
	water.river_material = materials[1]
	materials[1].set_shader_parameter("sea_level", level)
	for number: String in ["swell", "swell_at_shore", "swell_whole_at"]:
		materials[1].set_shader_parameter(number, terrain.ocean_material.get_shader_parameter(number))
	terrain.add_child(water)
	if sun != null:
		terrain.add_child(UnderwaterView.create(water, sun))
	return water


## The sky that the water mirrors, and that lights it, while SDFGI is on (#297). SDFGI puts
## something else in its place, up to some 100 m from the camera, with a hard edge: what it
## measured near the water, or, on what takes no global illumination, the light on whatever
## one sees behind the water. A reflection probe goes over both, and this one has nothing in
## it but the sky. It is drawn once: whatever changes the sky must have it drawn again.
static func _sky() -> ReflectionProbe:
	var sky := ReflectionProbe.new()
	sky.name = "SkyOnWater"
	sky.add_to_group(GraphicsApplier.SDFGI_ONLY_GROUP)
	sky.size = Vector3.ONE * SKY_SIZE
	sky.blend_distance = 0.0
	sky.cull_mask = 0
	sky.reflection_mask = LAYER
	return sky


## Gives the shaders of the water the heights of the ground (ground_depth.gdshaderinc, #292).
static func _show_ground(terrain: Terrain3D, materials: Array[ShaderMaterial]) -> void:
	for material in materials:
		material.set_shader_parameter("ground_heights", terrain.data.get_height_maps_rid())
		material.set_shader_parameter("ground_regions", terrain.data.get_region_map())
		material.set_shader_parameter("ground_region_size", terrain.region_size)
		material.set_shader_parameter("ground_spacing", terrain.vertex_spacing)
