class_name CutWords
extends Label3D
## Words that are cut or painted so thick that one reads them from a few metres (#498): in the letters of the signpost trees ([SignTree]), which stay whole from farther away. It takes those when it comes into the world, so a
## scene with such words in it doesn't carry the font.

## Metres that a capital is high.
@export var high := 0.05:
	set(value):
		high = value
		pixel_size = high / (SignTree.DRAWN * SignTree.CAPITAL)


func _init() -> void:
	font_size = SignTree.DRAWN
	line_spacing = -SignTree.DRAWN * 0.3
	outline_size = 2
	pixel_size = high / (SignTree.DRAWN * SignTree.CAPITAL)


func _ready() -> void:
	font = SignTree._letters()
	outline_modulate = modulate
