extends GutTest
## SettingsCatalog (scripts/settings/settings_catalog.gd): the settings are
## well formed, their defaults are what project.godot says, and the presets
## set what they should.


func test_every_setting_is_well_formed() -> void:
	var ids := []
	for setting in SettingsCatalog.SETTINGS:
		assert_false(setting.id in ids, "%s is there once" % setting.id)
		ids.append(setting.id)
		assert_ne(setting.label, "", "%s has a label" % setting.id)
		assert_true(setting.kind in [SettingsCatalog.CHOICE, SettingsCatalog.TOGGLE, SettingsCatalog.RANGE])
		assert_eq(SettingsCatalog.clean(setting.id, setting.default), setting.default, "%s can have its default" % setting.id)


func test_clean_takes_only_what_a_setting_can_be() -> void:
	assert_eq(SettingsCatalog.clean("ssao", "high"), "high")
	for wrong: Variant in ["enormous", 3.0, true, null, [], {}]:
		assert_null(SettingsCatalog.clean("ssao", wrong), "ssao can't be %s" % [wrong])
	assert_eq(SettingsCatalog.clean("glow", true), true)
	assert_null(SettingsCatalog.clean("glow", "true"))
	assert_null(SettingsCatalog.clean("glow", 1.0))
	assert_almost_eq(SettingsCatalog.clean("render_scale", 0.77) as float, 0.75, 0.0001, "to its step")
	assert_eq(SettingsCatalog.clean("render_scale", 9), 1.0, "clamped")
	assert_eq(SettingsCatalog.clean("render_scale", -1.0), 0.5, "clamped")
	for wrong: Variant in ["1.0", true, NAN, INF, null]:
		assert_null(SettingsCatalog.clean("render_scale", wrong), "render_scale can't be %s" % [wrong])
	assert_null(SettingsCatalog.clean("no_such_setting", "high"))


func test_the_defaults_are_the_projects() -> void:
	var defaults := SettingsCatalog.defaults()
	var buses: AudioBusLayout = load(ProjectSettings.get_setting("audio/buses/default_bus_layout"))
	assert_eq(buses.get("bus/0/volume_db"), 0.0, "Master is as loud as it can be without a change")
	assert_eq(defaults.volume, 1.0)
	assert_eq(defaults.max_fps, str(ProjectSettings.get_setting("application/run/max_fps")))
	assert_eq(ProjectSettings.get_setting("display/window/vsync/vsync_mode"),
			GraphicsApplier.VSYNC_MODES[defaults.vsync])
	assert_eq(GraphicsApplier.resolution_size(defaults.resolution), Vector2i(
			ProjectSettings.get_setting("display/window/size/window_width_override"),
			ProjectSettings.get_setting("display/window/size/window_height_override")))
	assert_eq(ProjectSettings.get_setting("display/window/size/mode"), Window.MODE_WINDOWED)
	assert_eq(float(defaults.ui_scale), ProjectSettings.get_setting("rpg/ui/scale"))
	assert_eq(defaults.reduce_motion, ProjectSettings.get_setting("rpg/ui/reduce_motion"))
	assert_eq(ProjectSettings.get_setting("rendering/scaling_3d/scale"), defaults.render_scale)
	assert_eq(ProjectSettings.get_setting("rendering/mesh_lod/lod_change/threshold_pixels"),
			GraphicsApplier.LOD_THRESHOLD[defaults.lod])
	var quality := "rendering/anti_aliasing/quality/"
	assert_eq(defaults.msaa, "4x")
	assert_eq(ProjectSettings.get_setting(quality + "msaa_3d"), GraphicsApplier.MSAA[defaults.msaa])
	assert_eq(ProjectSettings.get_setting("shader_globals/msaa_samples").value, GraphicsApplier.MSAA_SAMPLES[defaults.msaa])
	assert_eq(ProjectSettings.get_setting("shader_globals/skin_detail").value == 1.0, defaults.skin_detail)
	assert_eq(ProjectSettings.get_setting("shader_globals/gi_fill").value, 0.0, "global illumination is off")
	assert_eq(ProjectSettings.get_setting(quality + "screen_space_aa"), GraphicsApplier.SCREEN_AA[defaults.screen_aa])
	assert_false(ProjectSettings.get_setting(quality + "use_taa"), "it smears moving faces and leaves")
	var shadows: Dictionary = GraphicsApplier.SHADOWS[defaults.shadows]
	assert_eq(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size"), shadows.atlas)
	for kind in ["directional", "positional"]:
		assert_eq(ProjectSettings.get_setting(
				"rendering/lights_and_shadows/%s_shadow/soft_shadow_filter_quality" % kind), shadows.filter)
	assert_eq([shadows.reach, shadows.lamp_atlas, shadows.blend], [1.0, 1.0, false], "the scene's own")
	for technique in ["gi", "ssao", "ssil", "ssr", "contact_shadows", "volumetric_fog"]:
		assert_eq(defaults[technique], SettingsCatalog.OFF, "%s is off" % technique)
	assert_eq(ProjectSettings.get_setting("rendering/environment/subsurface_scattering/subsurface_scattering_quality"),
			GraphicsApplier.SKIN_LIGHT[defaults.skin_light])
	assert_false(defaults.glow)


func test_ssao_comes_with_multi_bounce() -> void:
	assert_eq(ProjectSettings.get_setting("rendering/renderer/rendering_method"), "forward_plus")
	assert_true(ProjectSettings.get_setting("rendering/lights_and_shadows/multi_bounce_occlusion/enabled"))


func test_the_presets_set_the_same_settings_to_values_they_can_have() -> void:
	var expected := []
	for setting in SettingsCatalog.SETTINGS:
		if setting.section in ["Lighting", "Shadows", "Quality"]:
			expected.append(setting.id)
	assert_eq(SettingsCatalog.PRESETS.keys(), ["low", "medium", "high", "ultra"])
	for preset: String in SettingsCatalog.PRESETS:
		var values: Dictionary = SettingsCatalog.PRESETS[preset]
		assert_eq_deep(values.keys(), expected)
		for id: String in values:
			assert_eq(SettingsCatalog.clean(id, values[id]), values[id], "%s: %s" % [preset, id])


func test_medium_is_the_defaults_and_ultra_has_every_technique() -> void:
	assert_eq(SettingsCatalog.preset_of(SettingsCatalog.defaults()), "medium")
	var ultra: Dictionary = SettingsCatalog.PRESETS.ultra
	assert_eq(ultra.gi, SettingsCatalog.SDFGI)
	assert_true(ultra.glow)
	for technique in ["ssao", "ssil", "ssr", "contact_shadows", "volumetric_fog", "skin_light"]:
		assert_ne(ultra[technique], SettingsCatalog.OFF, technique)
	var values := SettingsCatalog.defaults()
	values.merge(ultra, true)
	assert_eq(SettingsCatalog.preset_of(values), "ultra")
	values.window_mode = "borderless"
	assert_eq(SettingsCatalog.preset_of(values), "ultra", "the display settings are no preset's")
	values.glow = false
	assert_eq(SettingsCatalog.preset_of(values), "", "changed by hand")
