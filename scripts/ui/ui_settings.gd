extends Node
## Autoload "UiSettings": the player's UI settings (docs/DESIGN.md, "UI").
##
## The UI is laid out at 1920×1080 and the window's content scale stretches
## it uniformly to the window (project settings display/window/stretch, mode
## canvas_items, aspect expand), so it never reflows. rpg/ui/scale (0.8 to
## 1.5) multiplies that scale. rpg/ui/reduce_motion makes UI motion instant
## (UiMotion). Both are project settings, which GameSettings sets from what
## the player chose in the settings window; the scale is applied again
## whenever settings change.

const SCALE_SETTING := "rpg/ui/scale"
const REDUCE_MOTION_SETTING := "rpg/ui/reduce_motion"
const MIN_SCALE := 0.8
const MAX_SCALE := 1.5


func _ready() -> void:
	ProjectSettings.settings_changed.connect(apply)
	apply()


## The UI scale setting, clamped to its range.
static func ui_scale() -> float:
	return clampf(float(ProjectSettings.get_setting(SCALE_SETTING, 1.0)), MIN_SCALE, MAX_SCALE)


## Applies the UI scale to the main window.
func apply() -> void:
	get_tree().root.content_scale_factor = ui_scale()
