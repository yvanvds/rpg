extends Control
## A spinning brass gear-ish arc. It turns every frame, so a frozen main loop
## is visible at a glance (and measurable: see [member frames]).

## Radians per second.
@export var speed := TAU
@export var color := Color(0.85, 0.65, 0.25)

## Current angle in radians.
var angle := 0.0
## Frames this spinner has advanced.
var frames := 0


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	angle = fmod(angle + speed * delta, TAU)
	frames += 1
	queue_redraw()


func _draw() -> void:
	var center := size / 2.0
	var radius := minf(size.x, size.y) / 2.0 - 3.0
	draw_arc(center, radius, angle, angle + TAU * 0.7, 24, color, 4.0, true)
	draw_circle(center + Vector2.from_angle(angle) * radius, 4.0, color)
