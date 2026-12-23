extends RefCounted
## What the scripts of the Terrain3D trial (#247) share.

## North-west corner of the 10 x 10 m plot import_world.gd levels, paints and
## cuts a hole in, near Mossbrook.
const HOLE := Vector3(-1000, 0, -400)


static func make_terrain(parent: Node, spacing: float) -> Terrain3D:
	var terrain := new_terrain(spacing)
	parent.add_child(terrain)
	return terrain


static func new_terrain(spacing: float) -> Terrain3D:
	var terrain := Terrain3D.new()
	terrain.vertex_spacing = spacing
	# Else it warns that its textures are not saved in a file.
	terrain.free_editor_textures = false
	terrain.material = Terrain3DMaterial.new()
	terrain.material.world_background = Terrain3DMaterial.NONE
	return terrain


## The ground textures, compressed for the GPU, from make_world.py's files.
static func make_assets(folder: String) -> Terrain3DAssets:
	var assets := Terrain3DAssets.new()
	for file in DirAccess.get_files_at(folder):
		var bytes := FileAccess.get_file_as_bytes(folder.path_join(file))
		var side := int(sqrt(bytes.size() / 8.0))
		var asset := Terrain3DTextureAsset.new()
		asset.name = file.get_basename().substr(2)
		asset.albedo_texture = _texture(bytes.slice(0, bytes.size() / 2), side, false)
		asset.normal_texture = _texture(bytes.slice(bytes.size() / 2), side, true)
		asset.uv_scale = 0.18
		asset.detiling_rotation = 0.15
		assets.set_texture_asset(int(file.get_slice("_", 0)), asset)
	return assets


static func _texture(bytes: PackedByteArray, side: int, normal: bool) -> ImageTexture:
	var image := Image.create_from_data(side, side, false, Image.FORMAT_RGBA8, bytes)
	image.generate_mipmaps(normal)
	image.compress(Image.COMPRESS_S3TC)
	return ImageTexture.create_from_image(image)


## A saved world of import_world.gd, with its textures.
## The data directory is set before the terrain enters the tree: afterwards,
## with regions of 256 vertices (the default), Terrain3D 1.1.0 divides by zero
## and takes the game down.
static func open_world(parent: Node, folder: String, spacing: float) -> Terrain3D:
	var terrain := new_terrain(spacing)
	terrain.assets = load(folder.path_join("assets.res"))
	terrain.data_directory = folder
	parent.add_child(terrain)
	# Enough rings of the mesh to see across the whole world.
	terrain.mesh_lods = 7 if spacing > 1.5 else 8
	terrain.material.projection_enabled = true
	terrain.ocean_mesh_lods = 10
	terrain.ocean_enabled = true
	# The example shader of Terrain3D, with a calmer and murkier sea.
	for setting: Array in [["sea_level", 0.0], ["height_scale", 0.4], ["visible_depth", 25.0], ["foam_height", 1.0]]:
		terrain.ocean_material.set_shader_parameter(setting[0], setting[1])
	return terrain


## Daylight, a sky and haze, roughly the village's.
static func light(parent: Node) -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 35, 0)
	sun.light_color = Color(1.0, 0.94, 0.84)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 300.0
	parent.add_child(sun)
	var sky_look := ProceduralSkyMaterial.new()
	sky_look.sky_top_color = Color(0.29, 0.47, 0.72)
	sky_look.sky_horizon_color = Color(0.74, 0.81, 0.86)
	sky_look.ground_horizon_color = sky_look.sky_horizon_color
	sky_look.ground_bottom_color = sky_look.sky_horizon_color
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = Sky.new()
	environment.sky.sky_material = sky_look
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.7, 0.78, 0.86)
	environment.fog_density = 0.00006
	environment.fog_sky_affect = 0.0
	var holder := WorldEnvironment.new()
	holder.environment = environment
	parent.add_child(holder)


## Megabytes this process holds in memory: now, and at its peak.
static func ram_mb() -> Vector2:
	var found := Vector2.ZERO
	var status := FileAccess.open("/proc/self/status", FileAccess.READ)
	# It has no length, so it can only be read line by line.
	for i in 40:
		var line := status.get_line()
		if line.begins_with("VmRSS:"):
			found.x = line.to_int() / 1024.0
		elif line.begins_with("VmHWM:"):
			found.y = line.to_int() / 1024.0
	return found


## Megabytes in use on the whole GPU, or -1 without nvidia-smi.
static func vram_mb() -> float:
	var output := []
	if OS.execute("nvidia-smi", ["--query-gpu=memory.used", "--format=csv,noheader,nounits"], output) != 0:
		return -1.0
	return float(output[0])


## A result for trial.py, which reads what the scripts print.
static func report(step: String, result: Dictionary) -> void:
	print("RESULT ", JSON.stringify({"step": step, "result": result}))
