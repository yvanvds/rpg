class_name BvThinking
extends HBoxContainer
## The NPC-is-thinking indicator (design_system/components/Dialogue,
## .bv-thinking): three accent dots in a line of text's height that pulse
## one after the other while an AI reply is pending. It says what it means
## in words for assistive tech ([member label], "Marta is thinking"). With
## reduced motion the dots stand still.

## One pulse, and how far each dot lags the one before it (bv-pulse).
const PULSE_SEC := 1.2
const LAG_SEC := 0.15
## The pulse peaks at 40 % and is over by 80 %.
const PEAK := 0.4
const REST := 0.8
## The dots' opacity at rest, and how far they rise at the peak.
const REST_ALPHA := 0.25
const RISE := 3

## What the dots mean, in words: "Marta is thinking".
@export var label := "":
	set(value):
		label = value
		tooltip_text = value
		accessibility_name = value

var _dots: Array[Panel] = []
## Seconds the dots have been pulsing.
var _time := 0.0


func _init() -> void:
	theme_type_variation = UiTokens.TYPE_THINKING
	mouse_filter = Control.MOUSE_FILTER_PASS
	set_process(false)
	for i in 3:
		var holder := Control.new()
		holder.name = "Dot%d" % (i + 1)
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(holder)
		var dot := Panel.new()
		dot.name = "Dot"
		dot.theme_type_variation = UiTokens.TYPE_THINKING_DOT
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(dot)
		_dots.append(dot)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_THEME_CHANGED:
			var dot_size := get_theme_constant(&"dot_size")
			for dot in _dots:
				var holder := dot.get_parent() as Control
				holder.custom_minimum_size = Vector2(dot_size, get_theme_constant(&"line_height"))
				dot.size = Vector2(dot_size, dot_size)
			_pose()
		# READY too: Godot turns processing on there for a script with
		# _process.
		NOTIFICATION_VISIBILITY_CHANGED, NOTIFICATION_ENTER_TREE, NOTIFICATION_READY:
			_time = 0.0
			set_process(is_visible_in_tree() and not UiMotion.reduce_motion())
			_pose()


## Whether the dots are pulsing (not with reduced motion, nor while hidden).
func is_animating() -> bool:
	return is_processing()


func get_dots() -> Array[Panel]:
	return _dots


func _process(delta: float) -> void:
	_time += delta
	_pose()


## Places the dots for the time now; standing still and lit when they are
## not pulsing.
func _pose() -> void:
	var dot_size := get_theme_constant(&"dot_size")
	var rest_y := floorf((get_theme_constant(&"line_height") - dot_size) / 2.0)
	for i in _dots.size():
		var lift := 1.0
		if is_processing():
			lift = pulse(fposmod(_time - LAG_SEC * i, PULSE_SEC) / PULSE_SEC)
		_dots[i].modulate.a = lerpf(REST_ALPHA, 1.0, lift) if is_processing() else 1.0
		_dots[i].position = Vector2(0, rest_y - (RISE * lift if is_processing() else 0.0))


## How far into its pulse a dot is at [param phase] (0 to 1 through one
## pulse): 0 at rest, 1 at the peak, eased in and out.
static func pulse(phase: float) -> float:
	if phase <= PEAK:
		return ease_in_out(phase / PEAK)
	if phase <= REST:
		return 1.0 - ease_in_out((phase - PEAK) / (REST - PEAK))
	return 0.0


static func ease_in_out(x: float) -> float:
	return 0.5 - 0.5 * cos(PI * clampf(x, 0.0, 1.0))
