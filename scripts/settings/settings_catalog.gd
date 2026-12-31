class_name SettingsCatalog
extends RefCounted
## The player's settings (docs/design/settings.md): which there are, what
## they can be, their defaults, and the graphics presets. Data only: the
## GameSettings autoload holds and saves the values, GraphicsApplier applies
## the graphics ones, and SettingsScreen shows one control for each entry of
## [constant SETTINGS], in this order.
##
## To add a setting: add its entry here (and its value in every preset, when
## the presets should set it), and apply it in GraphicsApplier or
## GameSettings. Saving it and showing it follow from the entry.
##
## The defaults are the game as project.godot and its scenes make it, so a
## player who changes nothing sees what a run without settings shows
## (tests/test_settings_catalog.gd compares them).

## The kinds of setting: one of a few named choices (a String), on or off (a
## bool), or a number between two others (a float).
const CHOICE := &"choice"
const TOGGLE := &"toggle"
const RANGE := &"range"

## The settings window's tabs.
const GRAPHICS := "Graphics"
const SOUND := "Sound"
const CONTROLS := "Controls"
const INTERFACE := "Interface"

const OFF := "off"
const LOW := "low"
const MEDIUM := "medium"
const HIGH := "high"
const ULTRA := "ultra"
const LEVELS := [[LOW, "Low"], [MEDIUM, "Medium"], [HIGH, "High"], [ULTRA, "Ultra"]]
const OFF_AND_LEVELS := [[OFF, "Off"], [LOW, "Low"], [MEDIUM, "Medium"], [HIGH, "High"], [ULTRA, "Ultra"]]

## What "gi" can be besides [constant OFF].
const SDFGI := "sdfgi"
const VOXEL_GI := "voxel_gi"
## What "upscaler" can be.
const BILINEAR := "bilinear"
const FSR1 := "fsr1"
const FSR2 := "fsr2"
## What "screen_aa" can be besides [constant OFF].
const FXAA := "fxaa"
const SMAA := "smaa"
## What "window_mode" can be.
const WINDOWED := "windowed"
const BORDERLESS := "borderless"
const FULLSCREEN := "fullscreen"
## The "max_fps" that caps nothing.
const UNLIMITED := "unlimited"

## Every setting. Each has an id (its key in the file), the tab and section
## it is shown in, a label, a kind and a default; a CHOICE has its choices as
## [value, label] pairs, a RANGE its min, max and step, and "at_min" when its
## lowest value reads as a word and not as a percentage. A hint says in a line
## what it does.
const SETTINGS: Array[Dictionary] = [
	{"id": "gi", "tab": GRAPHICS, "section": "Lighting", "label": "Global illumination", "kind": CHOICE,
		"choices": [[OFF, "Off"], [SDFGI, "SDFGI"], [VOXEL_GI, "VoxelGI"]], "default": OFF,
		"hint": "Light that bounces off the ground and walls. The heaviest of these."},
	{"id": "gi_quality", "tab": GRAPHICS, "section": "Lighting", "label": "Global illumination quality",
		"kind": CHOICE, "choices": LEVELS, "default": MEDIUM},
	{"id": "ssao", "tab": GRAPHICS, "section": "Lighting", "label": "Ambient occlusion", "kind": CHOICE,
		"choices": OFF_AND_LEVELS, "default": OFF, "hint": "Soft shade in corners and under eaves (SSAO)."},
	{"id": "ssil", "tab": GRAPHICS, "section": "Lighting", "label": "Indirect light", "kind": CHOICE,
		"choices": OFF_AND_LEVELS, "default": OFF, "hint": "Colour that nearby surfaces cast on each other (SSIL)."},
	{"id": "ssr", "tab": GRAPHICS, "section": "Lighting", "label": "Reflections", "kind": CHOICE,
		"choices": OFF_AND_LEVELS, "default": OFF, "hint": "Smooth surfaces mirror what is on screen (SSR)."},
	{"id": "contact_shadows", "tab": GRAPHICS, "section": "Lighting", "label": "Contact shadows", "kind": CHOICE,
		"choices": OFF_AND_LEVELS, "default": OFF, "hint": "Fine sun shadows where things meet: grass, hair, trim."},
	{"id": "volumetric_fog", "tab": GRAPHICS, "section": "Lighting", "label": "Volumetric fog", "kind": CHOICE,
		"choices": OFF_AND_LEVELS, "default": OFF, "hint": "Haze that the sun lights and shadows cut through."},
	{"id": "glow", "tab": GRAPHICS, "section": "Lighting", "label": "Glow", "kind": TOGGLE, "default": false,
		"hint": "The brightest parts of the image bleed light."},
	{"id": "skin_light", "tab": GRAPHICS, "section": "Lighting", "label": "Light under the skin", "kind": CHOICE,
		"choices": [[OFF, "Off"], [LOW, "Low"], [MEDIUM, "Medium"], [HIGH, "High"]], "default": LOW,
		"hint": "Light spreads a little inside skin: softer noses and ears."},
	{"id": "shadows", "tab": GRAPHICS, "section": "Shadows", "label": "Shadow quality", "kind": CHOICE,
		"choices": LEVELS, "default": MEDIUM, "hint": "How sharp and smooth shadows are, and how far they reach."},
	{"id": "render_scale", "tab": GRAPHICS, "section": "Quality", "label": "Render scale", "kind": RANGE,
		"min": 0.5, "max": 1.0, "step": 0.05, "default": 1.0,
		"hint": "The world's resolution, as a part of the window's. Lower is faster."},
	{"id": "upscaler", "tab": GRAPHICS, "section": "Quality", "label": "Upscaling", "kind": CHOICE,
		"choices": [[BILINEAR, "Bilinear"], [FSR1, "FSR 1"], [FSR2, "FSR 2"]], "default": FSR1,
		"hint": "How a render scale below 100% fills the window."},
	{"id": "msaa", "tab": GRAPHICS, "section": "Quality", "label": "Anti-aliasing (MSAA)", "kind": CHOICE,
		"choices": [[OFF, "Off"], ["2x", "2×"], ["4x", "4×"], ["8x", "8×"]], "default": "4x",
		"hint": "Smooths the outlines of models, and lets hair end in fine strands."},
	{"id": "screen_aa", "tab": GRAPHICS, "section": "Quality", "label": "Edge smoothing", "kind": CHOICE,
		"choices": [[OFF, "Off"], [FXAA, "FXAA"], [SMAA, "SMAA"]], "default": OFF,
		"hint": "Smooths what MSAA can't: the edges of leaves, eyebrows and lashes."},
	{"id": "lod", "tab": GRAPHICS, "section": "Quality", "label": "Model detail", "kind": CHOICE,
		"choices": LEVELS, "default": MEDIUM, "hint": "How far away models and trees keep their full detail, and how much grass there is."},
	{"id": "tracks", "tab": GRAPHICS, "section": "Quality", "label": "Footprints", "kind": CHOICE,
		"choices": OFF_AND_LEVELS, "default": MEDIUM, "hint": "Prints in snow and sand, and what feet kick up."},
	{"id": "glints", "tab": GRAPHICS, "section": "Quality", "label": "Glints", "kind": TOGGLE, "default": true,
		"hint": "Snow and dry sand glint in the sun."},
	{"id": "drift", "tab": GRAPHICS, "section": "Quality", "label": "Blowing snow and sand", "kind": CHOICE,
		"choices": OFF_AND_LEVELS, "default": MEDIUM, "hint": "Veils that gusts drive over the ground and off ridges."},
	{"id": "clouds", "tab": GRAPHICS, "section": "Quality", "label": "Clouds", "kind": CHOICE,
		"choices": LEVELS, "default": MEDIUM, "hint": "How finely the clouds are drawn."},
	{"id": "weather", "tab": GRAPHICS, "section": "Quality", "label": "Rain and snow", "kind": CHOICE,
		"choices": LEVELS, "default": MEDIUM, "hint": "How many drops, flakes and glowing motes are drawn."},
	{"id": "skin_detail", "tab": GRAPHICS, "section": "Quality", "label": "Skin detail", "kind": TOGGLE, "default": true,
		"hint": "Pores from near, and light through ears and fingers."},
	{"id": "window_mode", "tab": GRAPHICS, "section": "Display", "label": "Window mode", "kind": CHOICE,
		"choices": [[WINDOWED, "Windowed"], [BORDERLESS, "Borderless"], [FULLSCREEN, "Fullscreen"]],
		"default": WINDOWED},
	{"id": "resolution", "tab": GRAPHICS, "section": "Display", "label": "Window size", "kind": CHOICE,
		"choices": [["1280x720", "1280 × 720"], ["1600x900", "1600 × 900"], ["1920x1080", "1920 × 1080"],
			["2560x1440", "2560 × 1440"], ["3840x2160", "3840 × 2160"]],
		"default": "1280x720", "hint": "In windowed mode."},
	{"id": "vsync", "tab": GRAPHICS, "section": "Display", "label": "V-Sync", "kind": CHOICE,
		"choices": [[OFF, "Off"], ["on", "On"], ["adaptive", "Adaptive"]], "default": "on"},
	{"id": "max_fps", "tab": GRAPHICS, "section": "Display", "label": "Frame rate cap", "kind": CHOICE,
		"choices": [["30", "30"], ["60", "60"], ["90", "90"], ["120", "120"], ["144", "144"], ["240", "240"],
			[UNLIMITED, "Unlimited"]],
		"default": "60"},
	{"id": "volume", "tab": SOUND, "section": "", "label": "Volume", "kind": RANGE,
		"min": 0.0, "max": 1.0, "step": 0.05, "default": 1.0, "at_min": "Off", "hint": "How loud the whole game is."},
	{"id": "look_to_dive", "tab": CONTROLS, "section": "Swimming", "label": "Look down to dive", "kind": TOGGLE,
		"default": true, "hint": "Swimming on while you look down dives. The dive key (C) always does."},
	{"id": "ui_scale", "tab": INTERFACE, "section": "", "label": "Interface scale", "kind": CHOICE,
		"choices": [["0.8", "80%"], ["0.9", "90%"], ["1.0", "100%"], ["1.1", "110%"], ["1.25", "125%"], ["1.5", "150%"]],
		"default": "1.0"},
	{"id": "reduce_motion", "tab": INTERFACE, "section": "", "label": "Reduce motion", "kind": TOGGLE,
		"default": false, "hint": "Windows and messages appear at once, and no snow or sand blows."},
	{"id": "talk_camera", "tab": INTERFACE, "section": "Conversation", "label": "Close view in a talk", "kind": TOGGLE,
		"default": true, "hint": "You step up to them, and the camera shows both your faces."},
]

## The presets, and what they are called.
const PRESET_LABELS := [[LOW, "Low"], [MEDIUM, "Medium"], [HIGH, "High"], [ULTRA, "Ultra"]]
## What each preset sets: every preset has the same settings, those of the
## Lighting, Shadows and Quality sections. Medium is the defaults, the game's
## own look; ultra has every technique on. Low trades MSAA for SMAA, which
## costs a third as much.
const PRESETS := {
	LOW: {
		"gi": OFF, "gi_quality": MEDIUM, "ssao": OFF, "ssil": OFF, "ssr": OFF, "contact_shadows": OFF,
		"volumetric_fog": OFF, "glow": false, "skin_light": OFF, "shadows": LOW, "render_scale": 0.75, "upscaler": FSR1,
		"msaa": OFF, "screen_aa": SMAA, "lod": LOW, "tracks": LOW, "glints": false, "drift": OFF, "clouds": LOW, "weather": LOW, "skin_detail": false,
	},
	MEDIUM: {
		"gi": OFF, "gi_quality": MEDIUM, "ssao": OFF, "ssil": OFF, "ssr": OFF, "contact_shadows": OFF,
		"volumetric_fog": OFF, "glow": false, "skin_light": LOW, "shadows": MEDIUM, "render_scale": 1.0, "upscaler": FSR1,
		"msaa": "4x", "screen_aa": OFF, "lod": MEDIUM, "tracks": MEDIUM, "glints": true, "drift": MEDIUM, "clouds": MEDIUM, "weather": MEDIUM, "skin_detail": true,
	},
	HIGH: {
		"gi": OFF, "gi_quality": MEDIUM, "ssao": MEDIUM, "ssil": MEDIUM, "ssr": OFF, "contact_shadows": MEDIUM,
		"volumetric_fog": OFF, "glow": true, "skin_light": MEDIUM, "shadows": HIGH, "render_scale": 1.0, "upscaler": FSR1,
		"msaa": "4x", "screen_aa": SMAA, "lod": HIGH, "tracks": HIGH, "glints": true, "drift": HIGH, "clouds": HIGH, "weather": HIGH, "skin_detail": true,
	},
	ULTRA: {
		"gi": SDFGI, "gi_quality": HIGH, "ssao": HIGH, "ssil": HIGH, "ssr": HIGH, "contact_shadows": HIGH,
		"volumetric_fog": HIGH, "glow": true, "skin_light": HIGH, "shadows": ULTRA, "render_scale": 1.0, "upscaler": FSR1,
		"msaa": "8x", "screen_aa": SMAA, "lod": ULTRA, "tracks": ULTRA, "glints": true, "drift": ULTRA, "clouds": ULTRA, "weather": ULTRA, "skin_detail": true,
	},
}


## The entry of setting [param id], or {} when there is none.
static func find(id: String) -> Dictionary:
	for setting in SETTINGS:
		if setting.id == id:
			return setting
	return {}


## Setting id -> its default, for every setting.
static func defaults() -> Dictionary:
	var result := {}
	for setting in SETTINGS:
		result[setting.id] = setting.default
	return result


## The values a CHOICE [param setting] can have.
static func choice_values(setting: Dictionary) -> Array:
	return setting.choices.map(func(choice: Array) -> String: return choice[0])


## [param value] as setting [param id] can hold it (a RANGE's number clamped
## and rounded to its step), or null when it can't: another type, no such
## choice, or no such setting.
static func clean(id: String, value: Variant) -> Variant:
	var setting := find(id)
	match setting.get("kind"):
		CHOICE:
			return value if value is String and value in choice_values(setting) else null
		TOGGLE:
			return value if value is bool else null
		RANGE:
			if not (value is float or value is int) or not is_finite(value):
				return null
			return clampf(snappedf(value, setting.step), setting.min, setting.max)
	return null


## The preset whose settings [param values] has, or "" when none matches.
static func preset_of(values: Dictionary) -> String:
	for preset: String in PRESETS:
		var settings: Dictionary = PRESETS[preset]
		if settings.keys().all(func(id: String) -> bool: return values.get(id) == settings[id]):
			return preset
	return ""
