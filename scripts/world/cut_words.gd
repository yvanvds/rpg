class_name CutWords
extends Label3D
## Words that are engraved, burned in or printed, and so are in the letters of a book and not in somebody's hand (that is [HandWords]), with strokes thick enough to be read from a few metres (#498): in the letters of the signpost trees ([SignTree]), which stay whole from farther away. It takes those when it comes into the world, so a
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


## Why [param words] can't be on something that has that [param room] for them, metres wide and high, or "": not one letter may come over its edge (#546).
static func problem_of(words: String, room: Vector2, high_ := 0.05) -> String:
	var lines := words.split("\n")
	var needs := Vector2(0.0, high_ * (1.0 + 1.5 * (lines.size() - 1)))
	for line in lines:
		needs.x = maxf(needs.x, SignTree.width_of(line, high_))
	needs += Vector2.ONE * 0.1 * high_
	if needs.x > room.x or needs.y > room.y:
		return "'%s' needs %.2f x %.2f m, and there is room for %.2f x %.2f" % [words.replace("\n", " / "), needs.x, needs.y, room.x, room.y]
	return ""


func _ready() -> void:
	font = SignTree._letters()
	outline_modulate = modulate
