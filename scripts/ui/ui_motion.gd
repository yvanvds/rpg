class_name UiMotion
extends RefCounted
## The standard UI timings (design_system/README.md, "Motion"): short and
## weighty, never bouncy. With rpg/ui/reduce_motion on, every motion is
## instant.

## Presses and hovers (80–120 ms).
const PRESS_SEC := 0.1
const HOVER_SEC := 0.1
## Toggles, bars and toasts (180–320 ms).
const TOGGLE_SEC := 0.24
const TOAST_SEC := 0.24
## A window opens with a fade and a short rise.
const WINDOW_OPEN_SEC := 0.16
const WINDOW_RISE := UiTokens.SPACE_2

const REDUCE_MOTION_SETTING := "rpg/ui/reduce_motion"


## Whether the player asked for reduced motion.
static func reduce_motion() -> bool:
	return bool(ProjectSettings.get_setting(REDUCE_MOTION_SETTING, false))


## [param sec], or 0 when motion is reduced.
static func duration(sec: float) -> float:
	return 0.0 if reduce_motion() else sec


## Animates [param property] of [param node] to [param value] over
## [param sec] (eased out, no overshoot). With reduced motion the value is
## set at once and null is returned.
static func animate(node: Node, property: NodePath, value: Variant, sec: float) -> Tween:
	if reduce_motion() or not node.is_inside_tree():
		node.set_indexed(property, value)
		return null
	var tween := node.create_tween()
	tween.tween_property(node, property, value, sec).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	return tween


## Opens [param window]: shows it, then fades it in while it rises
## [constant WINDOW_RISE] pixels into place. With reduced motion it simply
## appears, and null is returned.
##
## The rise moves the window's top and bottom offsets together and never
## sets its position: setting [member Control.position] recomputes the
## offsets from the size the window has at that moment, which would freeze
## a size from before the layout settled (for instance a minimum height
## inflated by a wrapping label that has no width yet) into an anchored
## window for good (#108).
static func open_window(window: Control) -> Tween:
	window.show()
	if reduce_motion() or not window.is_inside_tree():
		window.modulate.a = 1.0
		return null
	var rest_top := window.offset_top
	var rest_bottom := window.offset_bottom
	window.modulate.a = 0.0
	window.offset_top = rest_top + WINDOW_RISE
	window.offset_bottom = rest_bottom + WINDOW_RISE
	var tween := window.create_tween().set_parallel()
	tween.tween_property(window, "modulate:a", 1.0, WINDOW_OPEN_SEC).set_ease(Tween.EASE_OUT)
	tween.tween_property(window, "offset_top", rest_top, WINDOW_OPEN_SEC).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(window, "offset_bottom", rest_bottom, WINDOW_OPEN_SEC).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	return tween
