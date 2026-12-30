class_name BrassLabel
extends RestPlant
## A plate of brass with something cut into it, in the Nearly Garden (#466; docs/design/trees-and-foliage.md, "The Nearly Garden"): on a stake by a bed, or the two on the pillars of the gate. The place says in "says"
## what stands on each plate, a line for each "\n"; the letters are as large as fit.

const KINDS: Array[String] = ["failed_label", "failed_gate"]
## What the scenes say of themselves: where the plates are, and how large the room on them is.
const BOARDS := &"boards"
const SIZE := &"board_size"
const CUT := Color(0.06, 0.04, 0.025)
## Metres that the letters are high at the most, and up to which one sees them.
const MOST := 0.075
const SEEN := 26.0
## From the foot of a line to that of the next, against the height of the letters as they are drawn.
const LINE := 0.92

var says := PackedStringArray()


func _begin(how: Dictionary) -> void:
	say(PackedStringArray(how.get("says", [])))


## Cuts those texts into its plates, one in each.
func say(texts: PackedStringArray) -> void:
	says = texts
	for old in find_children("Says?", "Label3D", false, false):
		old.free()
	var boards: Array = _shape.get_meta(BOARDS)
	var room: Vector2 = _shape.get_meta(SIZE)
	for i in mini(texts.size(), boards.size()):
		var lines := texts[i].split("\n")
		var wide := 0.0
		for line in lines:
			wide = maxf(wide, SignTree.width_of(line, 1.0))
		# Of a letter as it is drawn a capital is only a part, and the lines need room between them.
		var high := minf(minf(room.x / wide, room.y * SignTree.CAPITAL / (LINE * lines.size())), MOST)
		var label := Label3D.new()
		label.name = "Says%d" % i
		label.text = texts[i]
		label.font = SignTree._letters()
		label.font_size = SignTree.DRAWN
		label.line_spacing = -SignTree.DRAWN * 0.3
		label.outline_size = 3
		label.outline_modulate = CUT
		label.modulate = CUT
		label.pixel_size = high / (SignTree.DRAWN * SignTree.CAPITAL)
		label.shaded = true
		label.double_sided = false
		label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		label.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		label.visibility_range_end = SEEN
		label.visibility_range_end_margin = 5.0
		label.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		label.transform = (boards[i] as Transform3D) * Transform3D(Basis.IDENTITY, Vector3.BACK * 0.004)
		add_child(label)
