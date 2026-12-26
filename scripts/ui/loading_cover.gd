class_name LoadingCover
extends CanvasLayer
## What one sees while the world loads (scenes/ui/loading_cover.tscn; docs/design/world-building.md, "The game on the continent"): the
## menu's title on the menu's ground, over everything, with a line that says what is being done.
## It is there from the start, and [method lift] fades it away once the world stands still.

const LIFT_SEC := 0.8

@onready var _root: Control = %Root
@onready var _doing: Label = %Doing


func _ready() -> void:
	(%Backdrop as ColorRect).color = UiTokens.SURFACE_0
	(%Column as VBoxContainer).add_theme_constant_override(&"separation", UiTokens.SPACE_5)


## Says what is being done, and returns once that is on the screen: what comes next may keep the
## game busy for a while.
func say(what: String) -> void:
	_doing.text = what
	# The first of these signals comes before the picture with the words in it is drawn.
	for frame in 2:
		await get_tree().process_frame


## Fades away, and hides.
func lift() -> void:
	var fading := UiMotion.animate(_root, ^"modulate:a", 0.0, LIFT_SEC)
	if fading != null:
		await fading.finished
	hide()


## Leaves only the ground, behind the interface: when no world comes.
func stand_behind() -> void:
	(%Column as Control).hide()
	layer = 0
