extends GutTest
## GraphicsApplier (scripts/settings/graphics_applier.gd): each graphics
## setting reaches the environments, the cameras, the sun, the viewports, the
## renderer and the window, at once; a scene loaded after a change gets the
## current settings; and the defaults leave a scene as it was made.

const ENVIRONMENT := preload("res://scenes/env/world_environment.tscn")
const CREATOR := preload("res://scenes/ui/character_creator.tscn")
const CONTACT := "rendering/lights_and_shadows/contact_shadow/"

var _settings: Node
var _root: Window
var _env: WorldEnvironment
var _sun: DirectionalLight3D


func before_all() -> void:
	_settings = get_tree().root.get_node("GameSettings")
	_root = get_tree().root


func before_each() -> void:
	_env = ENVIRONMENT.instantiate()
	add_child_autofree(_env)
	_sun = _env.get_node("Sun")


func after_each() -> void:
	_settings.reset()


## What the settings can change of [param environment].
static func _techniques(environment: Environment) -> Array:
	return [environment.sdfgi_enabled, environment.ssao_enabled, environment.ssil_enabled, environment.ssr_enabled,
		environment.volumetric_fog_enabled, environment.glow_enabled]


func test_the_defaults_leave_the_scene_as_it_was_made() -> void:
	assert_eq(_techniques(_env.environment), [false, false, false, false, false, false])
	assert_true(_env.environment.fog_enabled, "the plain fog is the scene's own")
	assert_eq(_sun.directional_shadow_max_distance, 80.0)
	assert_almost_eq(_sun.directional_shadow_split_1, 0.1, 0.0001)
	assert_eq(_sun.directional_shadow_mode, DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS)
	assert_false(_sun.directional_shadow_blend_splits)
	assert_eq(_root.scaling_3d_mode, Viewport.SCALING_3D_MODE_BILINEAR)
	assert_eq(_root.scaling_3d_scale, 1.0)
	assert_eq(_root.mesh_lod_threshold, 1.0)
	assert_eq(_root.msaa_3d, Viewport.MSAA_4X)
	assert_eq(_root.screen_space_aa, Viewport.SCREEN_SPACE_AA_DISABLED)
	assert_false(ProjectSettings.get_setting(CONTACT + "enabled"))


func test_each_technique_goes_on_and_off_alone() -> void:
	var cases := [["gi", "sdfgi"], ["ssao", "low"], ["ssil", "low"], ["ssr", "low"], ["volumetric_fog", "low"],
		["glow", true]]
	for i in cases.size():
		_settings.set_value(cases[i][0], cases[i][1])
		var expected := [false, false, false, false, false, false]
		expected[i] = true
		assert_eq(_techniques(_env.environment), expected, "%s alone" % cases[i][0])
		_settings.set_value(cases[i][0], SettingsCatalog.find(cases[i][0]).default)
	assert_eq(_techniques(_env.environment), [false, false, false, false, false, false])


func test_a_techniques_level_reaches_the_renderer() -> void:
	var state: Dictionary = _settings.applier.renderer_state
	for level in ["low", "medium", "high", "ultra"]:
		_settings.set_values({"gi": "sdfgi", "gi_quality": level, "ssao": level, "ssil": level, "ssr": level,
			"volumetric_fog": level, "contact_shadows": level})
		assert_eq(state.ssao, GraphicsApplier.SSAO[level], level)
		assert_eq(state.ssil, GraphicsApplier.SSIL[level], level)
		assert_eq(state.ssr_half_size, GraphicsApplier.SSR[level][1], level)
		assert_eq(_env.environment.ssr_max_steps, GraphicsApplier.SSR[level][0], level)
		assert_eq(state.fog_volume, GraphicsApplier.FOG_VOLUME[level], level)
		assert_eq([state.sdfgi_rays, state.gi_half_resolution, state.voxel_gi_quality], GraphicsApplier.GI[level], level)
		assert_true(ProjectSettings.get_setting(CONTACT + "enabled"))
		assert_eq(ProjectSettings.get_setting(CONTACT + "shadow_length"), GraphicsApplier.CONTACT_LENGTH[level], level)
	_settings.set_value("contact_shadows", "off")
	assert_false(ProjectSettings.get_setting(CONTACT + "enabled"))


func test_the_light_under_the_skin_goes_off_with_the_low_preset() -> void:
	var state: Dictionary = _settings.applier.renderer_state
	for level: String in GraphicsApplier.SKIN_LIGHT:
		_settings.set_value("skin_light", level)
		assert_eq(state.get("skin_light", GraphicsApplier.SKIN_LIGHT.low), GraphicsApplier.SKIN_LIGHT[level], level)
	_settings.set_values(SettingsCatalog.PRESETS.low)
	assert_eq(state.skin_light, RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_DISABLED)


func test_the_low_preset_has_the_cheaper_skin() -> void:
	var state: Dictionary = _settings.applier.renderer_state
	for preset: String in SettingsCatalog.PRESETS:
		_settings.set_values(SettingsCatalog.PRESETS[preset])
		assert_eq(state.get("skin_detail", 1.0), 0.0 if preset == "low" else 1.0, preset)


func test_shadow_quality_sets_the_atlas_the_filter_and_the_suns_splits() -> void:
	var state: Dictionary = _settings.applier.renderer_state
	var lamp_atlas := _root.positional_shadow_atlas_size
	_settings.set_value("shadows", "ultra")
	assert_eq(state.sun_atlas, 8192)
	assert_eq(state.shadow_filter, RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
	assert_eq(_sun.directional_shadow_max_distance, 160.0, "twice as far")
	assert_almost_eq(_sun.directional_shadow_split_1, 0.05, 0.0001, "the first split still ends at 8 m")
	assert_true(_sun.directional_shadow_blend_splits)
	assert_eq(_root.positional_shadow_atlas_size, lamp_atlas * 2)
	_settings.set_value("shadows", "low")
	assert_eq(state.sun_atlas, 2048)
	assert_almost_eq(_sun.directional_shadow_max_distance, 48.0, 0.001)
	assert_eq(_sun.directional_shadow_mode, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS)
	_settings.set_value("shadows", "medium")
	assert_eq([state.sun_atlas, state.shadow_filter], [4096, RenderingServer.SHADOW_QUALITY_SOFT_LOW])
	assert_eq(_sun.directional_shadow_max_distance, 80.0, "back to the scene's own, whatever came before")
	assert_almost_eq(_sun.directional_shadow_split_1, 0.1, 0.0001)
	assert_eq(_sun.directional_shadow_mode, DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS)
	assert_eq(_root.positional_shadow_atlas_size, lamp_atlas)


func test_high_shadows_are_sharp_near_by_without_a_larger_atlas_than_mediums() -> void:
	# In a forest every split of the atlas is full of leaves, so its size is what shadows cost (#427).
	assert_eq(GraphicsApplier.SHADOWS.high.atlas, GraphicsApplier.SHADOWS.medium.atlas)
	_settings.set_value("shadows", "high")
	assert_eq(_sun.directional_shadow_max_distance, 120.0)
	assert_almost_eq(_sun.directional_shadow_split_1 * 120.0, 8.0, 0.001, "the player is in the first, however near the scene has it")
	assert_almost_eq(_sun.directional_shadow_split_2 * 120.0, 12.0, 0.001)
	assert_almost_eq(_sun.directional_shadow_split_3 * 120.0, 36.0, 0.001)
	# As far as on the continent (BuiltRegions.light()).
	var wide: DirectionalLight3D = DirectionalLight3D.new()
	wide.directional_shadow_max_distance = 400.0
	add_child_autofree(wide)
	assert_eq(wide.directional_shadow_max_distance, 600.0)
	assert_almost_eq(wide.directional_shadow_split_1 * 600.0, 20.0, 0.001, "half as far as on Medium, so twice as sharp")
	_settings.set_value("shadows", "medium")
	assert_almost_eq(wide.directional_shadow_split_1, 0.1, 0.0001)


func test_the_footprints_follow_the_presets() -> void:
	var tracks := GroundTracks.new()
	add_child_autofree(tracks)
	assert_eq(tracks.quality, "medium")
	for preset: String in SettingsCatalog.PRESETS:
		_settings.set_values(SettingsCatalog.PRESETS[preset])
		assert_eq(tracks.quality, preset)
	_settings.set_value("tracks", "off")
	assert_eq(tracks.quality, "off")
	var later := GroundTracks.new()
	add_child_autofree(later)
	assert_eq(later.quality, "off", "one that comes later too")


func test_glints_and_blowing_snow_follow_the_settings() -> void:
	var loose := LooseGround.new()
	add_child_autofree(loose)
	for preset: String in SettingsCatalog.PRESETS:
		_settings.set_values(SettingsCatalog.PRESETS[preset])
		assert_eq([loose.glints, loose.quality], [preset != "low", "off" if preset == "low" else preset])
	_settings.set_value("reduce_motion", true)
	assert_true(loose.still)
	_settings.set_values({"glints": false, "drift": "off"})
	var later := LooseGround.new()
	add_child_autofree(later)
	assert_eq([later.glints, later.quality, later.still], [false, "off", true], "one that comes later too")


func test_the_clouds_follow_the_presets() -> void:
	var cycle := SunCycle.new()
	add_child_autofree(cycle)
	var low_clouds := LowClouds.new()
	add_child_autofree(low_clouds)
	assert_eq([cycle.clouds, low_clouds.quality], ["medium", "medium"])
	for preset: String in SettingsCatalog.PRESETS:
		_settings.set_values(SettingsCatalog.PRESETS[preset])
		assert_eq([cycle.clouds, low_clouds.quality], [preset, preset])
		assert_true(SunCycle.CLOUDS.has(preset) and LowClouds.SMOG_STEPS.has(preset), preset)
	_settings.set_value("clouds", "low")
	var later := SunCycle.new()
	add_child_autofree(later)
	assert_eq(later.clouds, "low", "one that comes later too")


func test_the_rain_and_snow_follow_the_presets() -> void:
	var falling := FallingWeather.new()
	add_child_autofree(falling)
	assert_eq(falling.quality, "medium")
	for preset: String in SettingsCatalog.PRESETS:
		_settings.set_values(SettingsCatalog.PRESETS[preset])
		assert_eq(falling.quality, preset)
		assert_true(FallingWeather.QUALITY.has(preset), preset)
	_settings.set_value("weather", "low")
	var later := FallingWeather.new()
	add_child_autofree(later)
	assert_eq(later.quality, "low", "one that comes later too")


func test_render_scale_upscaler_and_model_detail_reach_the_viewport() -> void:
	_settings.set_values({"render_scale": 0.5, "lod": "low"})
	assert_eq(_root.scaling_3d_scale, 0.5)
	assert_eq(_root.scaling_3d_mode, Viewport.SCALING_3D_MODE_FSR, "FSR fills the window")
	assert_eq(_root.mesh_lod_threshold, 2.0)
	_settings.set_value("upscaler", "fsr2")
	assert_eq(_root.scaling_3d_mode, Viewport.SCALING_3D_MODE_FSR2)
	_settings.set_value("upscaler", "bilinear")
	assert_eq(_root.scaling_3d_mode, Viewport.SCALING_3D_MODE_BILINEAR)
	_settings.set_values({"upscaler": "fsr2", "render_scale": 1.0})
	assert_eq(_root.scaling_3d_mode, Viewport.SCALING_3D_MODE_BILINEAR, "nothing to upscale")


func test_anti_aliasing_reaches_the_viewport_and_the_hairs_shader_at_once() -> void:
	var levels := {"off": [Viewport.MSAA_DISABLED, 1], "2x": [Viewport.MSAA_2X, 2], "8x": [Viewport.MSAA_8X, 8],
		"4x": [Viewport.MSAA_4X, 4]}
	assert_eq(levels.size(), SettingsCatalog.find("msaa").choices.size())
	for level: String in levels:
		_settings.set_value("msaa", level)
		assert_eq(_root.msaa_3d, levels[level][0], level)
		assert_eq(_settings.applier.renderer_state.msaa_samples, levels[level][1], "%s: the hair knows" % level)
	var filters := {"fxaa": Viewport.SCREEN_SPACE_AA_FXAA, "smaa": Viewport.SCREEN_SPACE_AA_SMAA,
		"off": Viewport.SCREEN_SPACE_AA_DISABLED}
	for filter: String in filters:
		_settings.set_value("screen_aa", filter)
		assert_eq(_root.screen_space_aa, filters[filter], filter)
		assert_eq(_root.msaa_3d, Viewport.MSAA_4X, "MSAA stays")


func test_only_the_games_own_viewports_follow() -> void:
	var icon_viewport := SubViewport.new()
	add_child_autofree(icon_viewport)
	_settings.set_values({"render_scale": 0.5})
	assert_eq(icon_viewport.scaling_3d_scale, 1.0, "an icon's viewport keeps its own")
	var game_viewport := SubViewport.new()
	game_viewport.add_to_group(GraphicsApplier.VIEWPORT_GROUP)
	add_child_autofree(game_viewport)
	assert_eq(game_viewport.scaling_3d_scale, 0.5, "one that comes later has the setting")
	_settings.set_values({"render_scale": 0.75})
	assert_eq(game_viewport.scaling_3d_scale, 0.75, "and follows it")


func test_the_display_settings_reach_the_window() -> void:
	# The headless display server has a size, but no window modes.
	var size_before := _root.size
	_settings.set_value("max_fps", "144")
	assert_eq(Engine.max_fps, 144)
	_settings.set_value("max_fps", "unlimited")
	assert_eq(Engine.max_fps, 0)
	_settings.set_value("max_fps", "60")
	assert_eq(Engine.max_fps, 60)
	if DisplayServer.get_name() == "headless":
		_settings.set_value("resolution", "1600x900")
		assert_eq(_root.size, Vector2i(1600, 900))
		_settings.reset()
		_root.size = size_before


func test_a_scene_loaded_after_a_change_gets_the_current_settings() -> void:
	_settings.apply_preset("ultra")
	var later: WorldEnvironment = ENVIRONMENT.instantiate()
	add_child_autofree(later)
	assert_eq(_techniques(later.environment), [true, true, true, true, true, true])
	assert_eq(later.get_node("Sun").directional_shadow_max_distance, 160.0)
	var camera := Camera3D.new()
	camera.environment = Environment.new()
	add_child_autofree(camera)
	assert_eq(_techniques(camera.environment), [true, true, true, true, true, true], "a camera's own environment too")
	_settings.reset()
	assert_eq(_techniques(later.environment), [false, false, false, false, false, false])
	assert_eq(_techniques(camera.environment), [false, false, false, false, false, false])
	assert_eq(later.get_node("Sun").directional_shadow_max_distance, 80.0)


## The character creator's 3D preview is a viewport of its own, with a
## SunCycle that copies the environment.
func test_the_character_creator_follows_the_settings() -> void:
	_settings.set_values({"ssao": "high", "render_scale": 0.75, "msaa": "off"})
	var creator: Control = CREATOR.instantiate()
	add_child_autofree(creator)
	var stage := creator.get_node("Preview/Viewport/Stage")
	assert_true(stage.get_node("WorldEnvironment").environment.ssao_enabled)
	assert_eq(creator.get_node("Preview/Viewport").scaling_3d_scale, 0.75)
	assert_eq(creator.get_node("Preview/Viewport").msaa_3d, Viewport.MSAA_DISABLED)
	_settings.reset()
	assert_false(stage.get_node("WorldEnvironment").environment.ssao_enabled, "the copy is the one that changes")
	assert_eq(creator.get_node("Preview/Viewport").scaling_3d_scale, 1.0)
	assert_eq(creator.get_node("Preview/Viewport").msaa_3d, Viewport.MSAA_4X)


func test_voxel_gi_shows_only_when_chosen() -> void:
	var voxel_gi := VoxelGI.new()
	add_child_autofree(voxel_gi)
	assert_false(voxel_gi.visible)
	_settings.set_value("gi", "voxel_gi")
	assert_true(voxel_gi.visible)
	assert_false(_env.environment.sdfgi_enabled, "one kind at a time")
	_settings.set_value("gi", "sdfgi")
	assert_false(voxel_gi.visible)


func test_the_painterly_shaders_fill_the_shade_only_with_sdfgi() -> void:
	var state: Dictionary = _settings.applier.renderer_state
	_settings.set_value("gi", "sdfgi")
	assert_eq(state.gi_fill, 1.0)
	_settings.set_value("gi", "voxel_gi")
	assert_eq(state.gi_fill, 0.0, "VoxelGI leaves the ambient light")
	_settings.apply_preset("ultra")
	assert_eq(state.gi_fill, 1.0)
	_settings.reset()
	assert_eq(state.gi_fill, 0.0)


func test_what_is_only_for_sdfgi_shows_only_with_it() -> void:
	var probe := ReflectionProbe.new()
	probe.add_to_group(GraphicsApplier.SDFGI_ONLY_GROUP)
	add_child_autofree(probe)
	assert_false(probe.visible, "off by default")
	_settings.set_value("gi", "sdfgi")
	assert_true(probe.visible)
	var later: ReflectionProbe = autofree(probe.duplicate())
	later.visible = false
	add_child(later)
	assert_true(later.visible, "added later")
	_settings.set_value("gi", "voxel_gi")
	assert_false(probe.visible, "VoxelGI is not SDFGI")


func test_the_fill_lights_shine_only_with_sdfgi() -> void:
	var fills := _env.get_children().filter(func(node: Node) -> bool: return node.is_in_group(GraphicsApplier.FILL_LIGHT_GROUP))
	assert_eq(fills.size(), 3)
	for fill: DirectionalLight3D in fills:
		assert_false(fill.visible, "off by default: the look without SDFGI is as it was")
		assert_false(fill.shadow_enabled)
		assert_eq(fill.light_specular, 0.0, "what the painterly shaders know it by")
		assert_eq(fill.light_bake_mode, Light3D.BAKE_DISABLED, "it does not bounce")
	var reach: float = fills[0].directional_shadow_max_distance
	_settings.set_value("gi", "voxel_gi")
	assert_false(fills[0].visible, "VoxelGI leaves the ambient light")
	_settings.apply_preset("ultra")
	assert_true(fills.all(func(fill: Node) -> bool: return fill.visible))
	assert_eq(fills[0].directional_shadow_max_distance, reach, "it is no sun")
	assert_gt(_sun.light_specular, 0.0, "or the painterly shaders would take the sun for a fill light")
	var later := ENVIRONMENT.instantiate()
	add_child_autofree(later)
	assert_true(later.get_node("GiFill1").visible, "a scene loaded later")
	_settings.reset()
	assert_false(fills.any(func(fill: Node) -> bool: return fill.visible))
	assert_false(later.get_node("GiFill1").visible)


func test_characters_are_kept_out_of_the_built_light() -> void:
	var skinned := MeshInstance3D.new()
	skinned.skin = Skin.new()
	add_child_autofree(skinned)
	assert_eq(skinned.gi_mode, GeometryInstance3D.GI_MODE_DYNAMIC)
	var wall := MeshInstance3D.new()
	add_child_autofree(wall)
	assert_eq(wall.gi_mode, GeometryInstance3D.GI_MODE_STATIC)


## A held weapon is not skinned: it hangs below a bone (#253).
func test_what_hangs_on_a_bone_is_kept_out_of_the_built_light() -> void:
	var character := Node3D.new()
	var skeleton := Skeleton3D.new()
	character.add_child(skeleton)
	var attachment := BoneAttachment3D.new()
	var grip := Node3D.new()
	var weapon := MeshInstance3D.new()
	grip.add_child(weapon)
	attachment.add_child(grip)
	skeleton.add_child(attachment)
	add_child_autofree(character)
	assert_eq(weapon.gi_mode, GeometryInstance3D.GI_MODE_DYNAMIC, "there with the character")
	var helmet := MeshInstance3D.new()
	attachment.add_child(helmet)
	assert_eq(helmet.gi_mode, GeometryInstance3D.GI_MODE_DYNAMIC, "put on later")
	var unlit := MeshInstance3D.new()
	unlit.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	attachment.add_child(unlit)
	assert_eq(unlit.gi_mode, GeometryInstance3D.GI_MODE_DISABLED, "a mode its scene chose stays")
