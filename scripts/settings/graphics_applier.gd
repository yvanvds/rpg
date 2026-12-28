class_name GraphicsApplier
extends Node
## The one place that applies the player's graphics settings (GameSettings;
## docs/design/settings.md): to the renderer and the window, and to every
## scene's environments, sun, VoxelGI and game viewports. What enters the
## tree later gets the current settings as it enters.
##
## A setting only turns a technique on or off and picks its quality. How the
## technique looks (the fog's density, the glow's threshold) is the
## environment's own, in scenes/env/world_environment.tscn.
##
## An environment gets the settings when its WorldEnvironment or Camera3D
## enters the tree, so set it before adding the node, or call
## [method apply_environment] yourself.
##
## The main viewport is a game viewport, and so is every SubViewport in the
## group [constant VIEWPORT_GROUP] (put it in the scene file). Others, which
## render an icon or a portrait, keep their own quality.

## The group of the SubViewports that show the game's 3D to the player.
const VIEWPORT_GROUP := &"game_viewport"
## The group of the DirectionalLight3Ds that fill the shade while SDFGI is on,
## and are hidden without it (scenes/env/world_environment.tscn).
const FILL_LIGHT_GROUP := &"gi_fill_light"
## The group of whatever else is there only while SDFGI is on: the sky for the water
## (tools/worldgen/built_water.gd).
const SDFGI_ONLY_GROUP := &"sdfgi_only"

const CONTACT_SHADOW := "rendering/lights_and_shadows/contact_shadow/"
const DIRECTIONAL_SHADOW := "rendering/lights_and_shadows/directional_shadow/"

## Shadow quality -> the sun's shadow atlas (px), the filter of the sun's and
## the lamps' shadows, how many times farther than the scene says the sun's
## shadows reach, whether its splits blend, how many splits, how far each of
## those reaches as a share of what the scene says, and the lamps' atlas as a
## multiple of the viewport's own. Medium is project.godot's.
##
## An atlas of 8192 px costs up to 8 ms in a forest, for four times the leaves
## to fill it with, so only Ultra has it. High has Medium's, and gets its sharp
## shadows near by from a first split of half as many metres (#427), but not of
## fewer than [constant NEAREST_SPLIT], so that the player is still in it.
const SHADOWS := {
	"low": {"atlas": 2048, "filter": RenderingServer.SHADOW_QUALITY_HARD, "reach": 0.6, "blend": false,
		"mode": DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, "splits": [1.0, 1.0, 1.0], "lamp_atlas": 0.5},
	"medium": {"atlas": 4096, "filter": RenderingServer.SHADOW_QUALITY_SOFT_LOW, "reach": 1.0, "blend": false,
		"mode": DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS, "splits": [1.0, 1.0, 1.0], "lamp_atlas": 1.0},
	"high": {"atlas": 4096, "filter": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, "reach": 1.5, "blend": true,
		"mode": DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS, "splits": [0.5, 0.75, 0.9], "lamp_atlas": 1.0},
	"ultra": {"atlas": 8192, "filter": RenderingServer.SHADOW_QUALITY_SOFT_HIGH, "reach": 2.0, "blend": true,
		"mode": DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS, "splits": [1.0, 1.0, 1.0], "lamp_atlas": 2.0},
}
const NEAREST_SPLIT := 8.0
const SPLITS: Array[StringName] = [&"directional_shadow_split_1", &"directional_shadow_split_2",
	&"directional_shadow_split_3"]
const SUN_PROPERTIES: Array[StringName] = [&"directional_shadow_split_1", &"directional_shadow_split_2",
	&"directional_shadow_split_3", &"directional_shadow_max_distance", &"directional_shadow_mode",
	&"directional_shadow_blend_splits"]
## Level -> SSAO and SSIL quality, and whether they work at half resolution.
const SSAO := {
	"low": [RenderingServer.ENV_SSAO_QUALITY_LOW, true],
	"medium": [RenderingServer.ENV_SSAO_QUALITY_MEDIUM, true],
	"high": [RenderingServer.ENV_SSAO_QUALITY_HIGH, false],
	"ultra": [RenderingServer.ENV_SSAO_QUALITY_ULTRA, false],
}
const SSIL := {
	"low": [RenderingServer.ENV_SSIL_QUALITY_LOW, true],
	"medium": [RenderingServer.ENV_SSIL_QUALITY_MEDIUM, true],
	"high": [RenderingServer.ENV_SSIL_QUALITY_HIGH, true],
	"ultra": [RenderingServer.ENV_SSIL_QUALITY_ULTRA, false],
}
## Level -> how many steps a reflection is traced, and whether at half
## resolution.
const SSR := {"low": [32, true], "medium": [64, true], "high": [128, false], "ultra": [256, false]}
## Level -> the project setting contact_shadow/shadow_length: short, medium,
## long, longest.
const CONTACT_LENGTH := {"low": 0, "medium": 1, "high": 2, "ultra": 3}
## Level -> the fog volume's width (and height) and depth, in cells.
const FOG_VOLUME := {"low": [48, 48], "medium": [64, 64], "high": [96, 96], "ultra": [128, 128]}
## Volumetric fog -> the places along a line of sight where the view under water looks for
## beams of light (UnderwaterView). Off has some too: there the water is thick enough to see
## them in, and they cost little.
const BEAM_STEPS := {"off": 8, "low": 8, "medium": 12, "high": 16, "ultra": 24}
## Level -> SDFGI's rays per probe, whether GI is drawn at half resolution,
## and VoxelGI's quality.
const GI := {
	"low": [RenderingServer.ENV_SDFGI_RAY_COUNT_8, true, RenderingServer.VOXEL_GI_QUALITY_LOW],
	"medium": [RenderingServer.ENV_SDFGI_RAY_COUNT_16, true, RenderingServer.VOXEL_GI_QUALITY_LOW],
	"high": [RenderingServer.ENV_SDFGI_RAY_COUNT_32, false, RenderingServer.VOXEL_GI_QUALITY_HIGH],
	"ultra": [RenderingServer.ENV_SDFGI_RAY_COUNT_64, false, RenderingServer.VOXEL_GI_QUALITY_HIGH],
}
## Light under the skin -> how finely the renderer spreads it (painterly_skin.gdshader).
const SKIN_LIGHT := {"off": RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_DISABLED,
	"low": RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_LOW, "medium": RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_MEDIUM,
	"high": RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_HIGH}
## Level -> the size in pixels a detail may have and still be dropped from a
## model far away (Viewport.mesh_lod_threshold).
const LOD_THRESHOLD := {"low": 2.0, "medium": 1.0, "high": 0.5, "ultra": 0.25}
const UPSCALERS := {"bilinear": Viewport.SCALING_3D_MODE_BILINEAR, "fsr1": Viewport.SCALING_3D_MODE_FSR,
	"fsr2": Viewport.SCALING_3D_MODE_FSR2}
const MSAA := {"off": Viewport.MSAA_DISABLED, "2x": Viewport.MSAA_2X, "4x": Viewport.MSAA_4X, "8x": Viewport.MSAA_8X}
## The samples each takes, which the hair's shader needs to know (the global
## shader uniform msaa_samples, painterly_hair_strands.gdshader).
const MSAA_SAMPLES := {"off": 1, "2x": 2, "4x": 4, "8x": 8}
const SCREEN_AA := {"off": Viewport.SCREEN_SPACE_AA_DISABLED, "fxaa": Viewport.SCREEN_SPACE_AA_FXAA,
	"smaa": Viewport.SCREEN_SPACE_AA_SMAA}
const WINDOW_MODES := {"windowed": Window.MODE_WINDOWED, "borderless": Window.MODE_FULLSCREEN,
	"fullscreen": Window.MODE_EXCLUSIVE_FULLSCREEN}
const VSYNC_MODES := {"off": DisplayServer.VSYNC_DISABLED, "on": DisplayServer.VSYNC_ENABLED,
	"adaptive": DisplayServer.VSYNC_ADAPTIVE}

## Which settings each part applies.
const ENVIRONMENT_IDS: Array[String] = ["gi", "ssao", "ssil", "ssr", "volumetric_fog", "glow"]
const SUN_IDS: Array[String] = ["shadows"]
const VIEWPORT_IDS: Array[String] = ["render_scale", "upscaler", "msaa", "screen_aa", "lod", "shadows"]
const RENDERER_IDS: Array[String] = ["gi", "gi_quality", "ssao", "ssil", "ssr", "contact_shadows",
	"volumetric_fog", "skin_light", "skin_detail", "msaa", "shadows"]
const LOOSE_IDS: Array[String] = ["glints", "drift", "reduce_motion"]

## Where a light or viewport keeps the values its scene gave it.
const AUTHORED := &"graphics_authored"

## The GameSettings whose values are applied.
var settings: Node
## What the renderer was last told, by name: it has no getters. Empty until a
## setting that needs it leaves its default.
var renderer_state := {}


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)


## Applies the settings [param ids], everywhere.
func apply(ids: Array[String]) -> void:
	if _any(ids, RENDERER_IDS):
		_apply_renderer(ids)
	var root := get_tree().root
	if _any(ids, ENVIRONMENT_IDS):
		for node in root.find_children("*", "WorldEnvironment", true, false):
			apply_environment(node.environment)
		for node in root.find_children("*", "Camera3D", true, false):
			apply_environment(node.environment)
	if _any(ids, SUN_IDS):
		for node in root.find_children("*", "DirectionalLight3D", true, false):
			if not node.is_in_group(FILL_LIGHT_GROUP):
				apply_sun(node)
	if "gi" in ids:
		for node in root.find_children("*", "VoxelGI", true, false):
			node.visible = settings.get_value("gi") == SettingsCatalog.VOXEL_GI
		for node in get_tree().get_nodes_in_group(FILL_LIGHT_GROUP) + get_tree().get_nodes_in_group(SDFGI_ONLY_GROUP):
			node.visible = settings.get_value("gi") == SettingsCatalog.SDFGI
	if "volumetric_fog" in ids:
		for node in get_tree().get_nodes_in_group(UnderwaterView.GROUP):
			_apply_underwater(node)
	if "lod" in ids:
		for node in get_tree().get_nodes_in_group(GrassField.GROUP):
			_apply_grass(node)
		for node in get_tree().get_nodes_in_group(TreeField.GROUP):
			_apply_trees(node)
		for node in get_tree().get_nodes_in_group(RockField.GROUP):
			_apply_rocks(node)
	if "tracks" in ids:
		for node in get_tree().get_nodes_in_group(GroundTracks.GROUP):
			_apply_tracks(node)
	if _any(ids, LOOSE_IDS):
		for node in get_tree().get_nodes_in_group(LooseGround.GROUP):
			_apply_loose(node)
	if "clouds" in ids:
		for node in get_tree().get_nodes_in_group(SunCycle.GROUP):
			node.clouds = settings.get_value("clouds")
		for node in get_tree().get_nodes_in_group(LowClouds.GROUP):
			node.quality = settings.get_value("clouds")
	if "weather" in ids:
		for node in get_tree().get_nodes_in_group(FallingWeather.GROUP):
			node.quality = settings.get_value("weather")
	if _any(ids, VIEWPORT_IDS):
		apply_viewport(root)
		for node in get_tree().get_nodes_in_group(VIEWPORT_GROUP):
			apply_viewport(node)
	_apply_display(ids)


## Turns the techniques on or off in [param environment] (null does
## nothing).
func apply_environment(environment: Environment) -> void:
	if environment == null:
		return
	environment.sdfgi_enabled = settings.get_value("gi") == SettingsCatalog.SDFGI
	environment.ssao_enabled = _is_on("ssao")
	environment.ssil_enabled = _is_on("ssil")
	environment.ssr_enabled = _is_on("ssr")
	if _is_on("ssr"):
		environment.ssr_max_steps = SSR[settings.get_value("ssr")][0]
	environment.volumetric_fog_enabled = _is_on("volumetric_fog")
	environment.glow_enabled = settings.get_value("glow")


## Sets how far the shadows of [param sun] reach, and their splits. The
## splits go by the metres that the scene gave them, not by the reach, so shadows
## near the camera stay as sharp when the far ones reach farther.
func apply_sun(sun: DirectionalLight3D) -> void:
	var quality: Dictionary = SHADOWS[settings.get_value("shadows")]
	var authored := _authored(sun, SUN_PROPERTIES)
	var reach: float = authored.directional_shadow_max_distance * quality.reach
	sun.directional_shadow_max_distance = reach
	for i in SPLITS.size():
		var ends: float = authored[SPLITS[i]] * authored.directional_shadow_max_distance
		ends = maxf(ends * quality.splits[i], minf(ends, NEAREST_SPLIT))
		sun.set(SPLITS[i], minf(ends / reach, 1.0))
	# A sun its scene gives fewer splits keeps them.
	sun.directional_shadow_mode = mini(authored.directional_shadow_mode, quality.mode)
	sun.directional_shadow_blend_splits = authored.directional_shadow_blend_splits or quality.blend


## Sets the resolution, anti-aliasing and detail [param viewport] draws 3D at.
func apply_viewport(viewport: Viewport) -> void:
	var scale: float = settings.get_value("render_scale")
	viewport.scaling_3d_mode = UPSCALERS[settings.get_value("upscaler")] if scale < 1.0 \
			else Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = scale
	viewport.msaa_3d = MSAA[settings.get_value("msaa")]
	viewport.screen_space_aa = SCREEN_AA[settings.get_value("screen_aa")]
	viewport.mesh_lod_threshold = LOD_THRESHOLD[settings.get_value("lod")]
	var authored := _authored(viewport, [&"positional_shadow_atlas_size"])
	viewport.positional_shadow_atlas_size = int(authored.positional_shadow_atlas_size
			* SHADOWS[settings.get_value("shadows")].lamp_atlas)


func _apply_underwater(view: UnderwaterView) -> void:
	view.beam_steps = BEAM_STEPS[settings.get_value("volumetric_fog")]


## How dense the grass is, and how far away it ends.
func _apply_grass(field: GrassField) -> void:
	field.quality = settings.get_value("lod")


## How far away the trees of the forests have all their detail, and how many there are far away.
func _apply_trees(field: TreeField) -> void:
	field.quality = settings.get_value("lod")


## How far away the rocks, and the mushrooms, the crystals and the ice, have all their detail, and are seen at all.
func _apply_rocks(field: RockField) -> void:
	field.quality = settings.get_value("lod")


## Whether feet leave prints, how fine those are and how far away they end.
func _apply_tracks(tracks: GroundTracks) -> void:
	tracks.quality = settings.get_value("tracks")


## Whether snow and sand glint, and how much of them the wind blows: none for who wants less motion.
func _apply_loose(loose: LooseGround) -> void:
	loose.glints = settings.get_value("glints")
	loose.quality = settings.get_value("drift")
	loose.still = settings.get_value("reduce_motion")


func _on_node_added(node: Node) -> void:
	if node is WorldEnvironment or node is Camera3D:
		apply_environment(node.environment)
	elif node is DirectionalLight3D:
		if node.is_in_group(FILL_LIGHT_GROUP):
			node.visible = settings.get_value("gi") == SettingsCatalog.SDFGI
		else:
			apply_sun(node)
	elif node.is_in_group(SDFGI_ONLY_GROUP):
		node.visible = settings.get_value("gi") == SettingsCatalog.SDFGI
	elif node is UnderwaterView:
		_apply_underwater(node)
	elif node is GrassField:
		_apply_grass(node)
	elif node is RockField:
		_apply_rocks(node)
	elif node is TreeField:
		_apply_trees(node)
	elif node is GroundTracks:
		_apply_tracks(node)
	elif node is LooseGround:
		_apply_loose(node)
	elif node is SunCycle:
		node.clouds = settings.get_value("clouds")
	elif node is LowClouds:
		node.quality = settings.get_value("clouds")
	elif node is FallingWeather:
		node.quality = settings.get_value("weather")
	elif node is VoxelGI:
		node.visible = settings.get_value("gi") == SettingsCatalog.VOXEL_GI
	elif node is MeshInstance3D:
		# Characters move: they take bounced light, but SDFGI must not build
		# them into the world, where they would leave a ghost behind.
		if node.gi_mode == GeometryInstance3D.GI_MODE_STATIC and _is_on_character(node):
			node.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	elif node is SubViewport and node.is_in_group(VIEWPORT_GROUP):
		apply_viewport(node)


## Whether [param mesh] moves with a skeleton: skinned, or held or worn on
## one of its bones (a weapon, a helmet), at any depth.
static func _is_on_character(mesh: MeshInstance3D) -> bool:
	if mesh.skin != null:
		return true
	var parent := mesh.get_parent()
	while parent != null:
		if parent is Skeleton3D:
			return true
		parent = parent.get_parent()
	return false


## Tells the renderer the quality of the techniques in [param ids]. A
## technique that is off keeps the quality it had.
func _apply_renderer(ids: Array[String]) -> void:
	if "ssao" in ids and _is_on("ssao"):
		var ssao: Array = SSAO[settings.get_value("ssao")]
		_tell("ssao", ssao, func() -> void:
			RenderingServer.environment_set_ssao_quality(ssao[0], ssao[1], _project("environment/ssao/adaptive_target"),
					_project("environment/ssao/blur_passes"), _project("environment/ssao/fadeout_from"),
					_project("environment/ssao/fadeout_to")))
	if "ssil" in ids and _is_on("ssil"):
		var ssil: Array = SSIL[settings.get_value("ssil")]
		_tell("ssil", ssil, func() -> void:
			RenderingServer.environment_set_ssil_quality(ssil[0], ssil[1], _project("environment/ssil/adaptive_target"),
					_project("environment/ssil/blur_passes"), _project("environment/ssil/fadeout_from"),
					_project("environment/ssil/fadeout_to")))
	if "ssr" in ids and _is_on("ssr"):
		var half: bool = SSR[settings.get_value("ssr")][1]
		_tell("ssr_half_size", half, RenderingServer.environment_set_ssr_half_size.bind(half))
	if "volumetric_fog" in ids and _is_on("volumetric_fog"):
		var volume: Array = FOG_VOLUME[settings.get_value("volumetric_fog")]
		_tell("fog_volume", volume, RenderingServer.environment_set_volumetric_fog_volume_size.bindv(volume))
	if _any(ids, ["gi", "gi_quality"]) and _is_on("gi"):
		var gi: Array = GI[settings.get_value("gi_quality")]
		_tell("sdfgi_rays", gi[0], RenderingServer.environment_set_sdfgi_ray_count.bind(gi[0]))
		_tell("gi_half_resolution", gi[1], RenderingServer.gi_set_use_half_resolution.bind(gi[1]))
		_tell("voxel_gi_quality", gi[2], RenderingServer.voxel_gi_set_quality.bind(gi[2]))
	if "gi" in ids:
		# SDFGI replaces the ambient light; the painterly shaders put some of
		# it back (painterly_light.gdshaderinc), and the fill lights do for
		# every other material. VoxelGI adds to it instead.
		var fill := 1.0 if settings.get_value("gi") == SettingsCatalog.SDFGI else 0.0
		_tell("gi_fill", fill, RenderingServer.global_shader_parameter_set.bind(&"gi_fill", fill))
	if "contact_shadows" in ids:
		# The renderer reads these two every frame; there is no other way in.
		ProjectSettings.set_setting(CONTACT_SHADOW + "enabled", _is_on("contact_shadows"))
		if _is_on("contact_shadows"):
			ProjectSettings.set_setting(CONTACT_SHADOW + "shadow_length",
					CONTACT_LENGTH[settings.get_value("contact_shadows")])
	if "skin_light" in ids:
		var skin: int = SKIN_LIGHT[settings.get_value("skin_light")]
		_tell("skin_light", skin, RenderingServer.sub_surface_scattering_set_quality.bind(skin))
	if "skin_detail" in ids:
		var detail := 1.0 if settings.get_value("skin_detail") else 0.0
		_tell("skin_detail", detail, RenderingServer.global_shader_parameter_set.bind(&"skin_detail", detail))
	if "msaa" in ids:
		var samples: int = MSAA_SAMPLES[settings.get_value("msaa")]
		_tell("msaa_samples", samples, RenderingServer.global_shader_parameter_set.bind(&"msaa_samples", samples))
	if "shadows" in ids:
		var quality: Dictionary = SHADOWS[settings.get_value("shadows")]
		_tell("sun_atlas", quality.atlas, RenderingServer.directional_shadow_atlas_set_size.bind(quality.atlas,
				ProjectSettings.get_setting(DIRECTIONAL_SHADOW + "16_bits")))
		_tell("shadow_filter", quality.filter, func() -> void:
			RenderingServer.directional_soft_shadow_filter_set_quality(quality.filter)
			RenderingServer.positional_soft_shadow_filter_set_quality(quality.filter))


func _apply_display(ids: Array[String]) -> void:
	var window := get_tree().root
	if "window_mode" in ids:
		window.mode = WINDOW_MODES[settings.get_value("window_mode")]
	if _any(ids, ["window_mode", "resolution"]) and settings.get_value("window_mode") == SettingsCatalog.WINDOWED:
		window.size = resolution_size(settings.get_value("resolution"))
		window.move_to_center()
	if "vsync" in ids:
		DisplayServer.window_set_vsync_mode(VSYNC_MODES[settings.get_value("vsync")])
	if "max_fps" in ids:
		var cap: String = settings.get_value("max_fps")
		Engine.max_fps = 0 if cap == SettingsCatalog.UNLIMITED else int(cap)


## "1280x720" as a size.
static func resolution_size(resolution: String) -> Vector2i:
	var parts := resolution.split("x")
	return Vector2i(int(parts[0]), int(parts[1]))


func _tell(what: String, value: Variant, call: Callable) -> void:
	if renderer_state.get(what) != value:
		renderer_state[what] = value
		call.call()


## The values [param node]'s scene gave it for [param properties], noted the
## first time.
func _authored(node: Node, properties: Array[StringName]) -> Dictionary:
	if not node.has_meta(AUTHORED):
		var values := {}
		for property in properties:
			values[property] = node.get(property)
		node.set_meta(AUTHORED, values)
	return node.get_meta(AUTHORED)


func _is_on(id: String) -> bool:
	return settings.get_value(id) != SettingsCatalog.OFF


static func _any(ids: Array[String], of: Array[String]) -> bool:
	return ids.any(func(id: String) -> bool: return id in of)


static func _project(setting: String) -> Variant:
	return ProjectSettings.get_setting_with_override("rendering/" + setting)
