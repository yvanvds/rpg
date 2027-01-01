class_name HandWords
extends MeshInstance3D
## Words that somebody wrote by hand (#546; docs/design/plots.md, "What is written"): in chalk on slate, in paint on wood or in ink on paper. Each letter stands a little differently, and no line is quite level. Who
## wrote it shows in the hand: see [constant HANDS]. What is engraved, burned in or printed is in the letters of a book instead ([CutWords]).
##
##     var words := HandWords.new()
##     words.text = "OPEN\nplease mind\nthe Seventh"
##     words.hand = "quick"
##
## The middle of the words is where this stands, and one sees them from where its +Z looks. How they lie, [method lay], doesn't need a screen and may be asked from any thread: so what makes a board knows how large the
## words on it are ([method size_of]), and can refuse those that run over its edge. The mesh is made when it comes into the world, and so in the main thread, as all that is written (#526).

## Who writes: in which letters, how much thicker than in the font they are, and how "wild": how much the letters and the lines go their own way.
const HANDS := {
	# Somebody who was taught to, and takes the time.
	"neat": {"font": "res://assets/fonts/ArchitectsDaughter-Regular.ttf", "bolder": 0.75, "wild": 0.45},
	# Somebody who has something else to do.
	"quick": {"font": "res://assets/fonts/Mansalva-Regular.ttf", "bolder": 0.3, "wild": 0.9},
	"child": {"font": "res://assets/fonts/GloriaHallelujah-Regular.ttf", "bolder": 0.45, "wild": 1.7},
	# With a flat brush, for a board.
	"brush": {"font": "res://assets/fonts/ChelseaMarket-Regular.ttf", "bolder": 0.0, "wild": 0.7},
}
## With what: as the shader has it.
const STUFFS: Array[String] = ["chalk", "paint", "ink"]
const SHADER := preload("res://scenes/world/hand_words.gdshader")
## The size at which the letters are drawn, and what stays free round each, in pixels: for its dust, and for when it is made smaller.
const DRAWN := 112
const FREE := 14
const SHEET_WIDE := 1024
## All that is ever written.
const LETTERS := " ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789.,:;!?'\"()&+-–—=~’‘“”…"
## From the foot of one line to that of the next, in capitals.
const LINE := 1.62
## What they stay away from the edge of a board, in capitals.
const MARGIN := 0.3

## One hand, drawn: {"image", "glyphs": letter -> {"on": Rect2 in pixels, with what is free round it, "at": Vector2 from where the pen is to the corner of that, down is +, "ink": Rect2 of the letter itself, seen from the pen,
## "on_by": how far the pen goes}, "capital": how high an H is, in pixels}.
static var _sheets := {}
static var _materials := {}
static var _only_one := Mutex.new()

@export_multiline var text := ""
## A key of [constant HANDS].
@export var hand := "quick"
## One of [constant STUFFS].
@export var stuff := "chalk"
## Metres that a capital is high.
@export var high := 0.05
@export var color := Color(0.88, 0.88, 0.84)
## What is a list begins each line at the same place, more or less.
@export var is_list := false
## Another number, another time that the same was written.
@export var time := 0


func _ready() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mesh = _written()
	material_override = _material(hand, stuff)


## How large [param words] are, in metres, as they will be written.
static func size_of(words: String, by: String, high_ := 0.05, list := false, time_ := 0) -> Vector2:
	return (lay(words, by, list, time_).bounds as Rect2).size * high_


## How wide [param words] are in one line, about, before anybody wrote them: for who divides them over lines.
static func width_of(words: String, by: String, high_ := 0.05) -> float:
	var sheet := _sheet(by)
	var wide := 0.0
	for letter in words:
		wide += float((sheet.glyphs[_known(letter)] as Dictionary).on_by)
	return wide / float(sheet.capital) * high_


## Why [param words] can't be written so on something that has that [param room] for them, metres wide and high, or "": they may not come nearer to its edge than [constant MARGIN] (#546).
static func problem_of(words: String, by: String, room: Vector2, high_ := 0.05, list := false, time_ := 0) -> String:
	if not HANDS.has(by):
		return "there is no hand '%s': %s" % [by, ", ".join(HANDS.keys())]
	if not unknown(words).is_empty():
		return "no hand can write the '%s' of '%s'" % [unknown(words), words.replace("\n", " / ")]
	var needs := size_of(words, by, high_, list, time_) + Vector2.ONE * 2.0 * MARGIN * high_
	if needs.x > room.x or needs.y > room.y:
		return "'%s' needs %.2f x %.2f m, and there is room for %.2f x %.2f" % [words.replace("\n", " / "), needs.x, needs.y, room.x, room.y]
	return ""


## Which letters of [param words] no hand can write.
static func unknown(words: String) -> String:
	var not_known := ""
	for letter in words.replace("\n", ""):
		if not LETTERS.contains(letter):
			not_known += letter
	return not_known


## Where each letter comes, in capitals, with the middle of all at zero and y up: {"letters": [[letter, where its pen is, Transform2D of how it lies]…], "bounds": Rect2 round the ink}. It is the same each time for the same [param time_].
static func lay(words: String, by: String, list := false, time_ := 0) -> Dictionary:
	var sheet := _sheet(by)
	var wild: float = HANDS[by].wild
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([words, by, time_])
	var lines := words.split("\n")
	var widths := PackedFloat32Array()
	for line in lines:
		widths.append(width_of(line, by, 1.0))
	var letters: Array[Array] = []
	var bounds := Rect2()
	# Who writes a second line follows the first, and so keeps its slope, more or less.
	var slope := rng.randf_range(-0.014, 0.016) * wild
	var starts := 0.0
	for i in lines.size():
		slope += rng.randf_range(-0.011, 0.012) * wild
		starts += rng.randf_range(-0.16, 0.16) * wild
		var large := 1.0 + rng.randf_range(-0.05, 0.05) * wild
		var pen := Vector2(starts - (0.0 if list else widths[i] * large / 2.0), -LINE * i + rng.randf_range(-0.07, 0.07) * wild)
		# Along a line the hand goes up and down with the arm, and it gets tired.
		var phase := rng.randf() * TAU
		var bends := rng.randf_range(0.5, 0.9)
		for letter in lines[i]:
			var glyph: Dictionary = sheet.glyphs[_known(letter)]
			var on_by := float(glyph.on_by) / float(sheet.capital)
			var size := large * (1.0 + rng.randf_range(-0.055, 0.055) * wild)
			var lies := Transform2D(slope + rng.randf_range(-0.045, 0.045) * wild, Vector2(size * (1.0 + rng.randf_range(-0.04, 0.04) * wild), size), rng.randf_range(-0.05, 0.05) * wild, Vector2.ZERO)
			lies.origin = pen + Vector2(0.0, 0.035 * sin(phase + pen.x * bends) + rng.randf_range(-0.028, 0.028)) * wild
			if letter != " ":
				letters.append([letter, lies])
				var ink: Rect2 = glyph.ink
				var there := lies * Rect2(Vector2(ink.position.x, -ink.end.y) / float(sheet.capital), ink.size / float(sheet.capital))
				bounds = there if letters.size() == 1 else bounds.merge(there)
			pen += Vector2(1.0, slope) * on_by * size * (1.0 + rng.randf_range(-0.05, 0.07) * wild)
	var middle := bounds.get_center()
	for one in letters:
		var lies: Transform2D = one[1]
		lies.origin -= middle
		one[1] = lies
	bounds.position -= middle
	return {"letters": letters, "bounds": bounds}


static func _known(letter: String) -> String:
	return letter if LETTERS.contains(letter) else "?"


## The letters of a hand, which are drawn once, by whoever needs them first.
static func _sheet(by: String) -> Dictionary:
	_only_one.lock()
	if not _sheets.has(by):
		_sheets[by] = _drawn(by)
	var sheet: Dictionary = _sheets[by]
	_only_one.unlock()
	return sheet


static func _drawn(by: String) -> Dictionary:
	var file: FontFile = (load(HANDS[by].font) as FontFile).duplicate()
	file.multichannel_signed_distance_field = false
	file.generate_mipmaps = false
	file.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	file.hinting = TextServer.HINTING_NONE
	file.clear_cache()
	file.set_embolden(0, HANDS[by].bolder)
	var size := Vector2i(DRAWN, 0)
	var glyphs := {}
	var places := {}
	var pen := Vector2i.ZERO
	var row := 0
	for letter in LETTERS:
		var index := file.get_glyph_index(DRAWN, letter.unicode_at(0), 0)
		file.render_glyph(0, size, index)
		var on := Rect2i(file.get_glyph_uv_rect(0, size, index))
		var at := file.get_glyph_offset(0, size, index)
		glyphs[letter] = {"on": Rect2(), "at": at - Vector2.ONE * FREE, "ink": Rect2(at, on.size), "on_by": file.get_glyph_advance(0, DRAWN, index).x}
		if on.size.x < 1 or on.size.y < 1:
			continue
		var wide := on.size + Vector2i.ONE * FREE * 2
		if pen.x + wide.x > SHEET_WIDE:
			pen = Vector2i(0, pen.y + row)
			row = 0
		row = maxi(row, wide.y)
		glyphs[letter].on = Rect2(pen, wide)
		places[letter] = [file.get_glyph_texture_idx(0, size, index), on]
		pen.x += wide.x
	var image := Image.create_empty(SHEET_WIDE, nearest_po2(pen.y + row), false, Image.FORMAT_LA8)
	image.fill(Color(1, 1, 1, 0))
	var drawn := {}
	for letter: String in places:
		var number: int = places[letter][0]
		if not drawn.has(number):
			var one := file.get_texture_image(0, size, number)
			one.convert(Image.FORMAT_LA8)
			drawn[number] = one
		image.blit_rect(drawn[number], places[letter][1], Vector2i((glyphs[letter].on as Rect2).position) + Vector2i.ONE * FREE)
	image.generate_mipmaps()
	return {"image": image, "glyphs": glyphs, "capital": (glyphs["H"].ink as Rect2).size.y}


static func _material(by: String, with: String) -> ShaderMaterial:
	var key := by + "/" + with
	if not _materials.has(key):
		var material := ShaderMaterial.new()
		material.shader = SHADER
		material.set_shader_parameter(&"sheet", ImageTexture.create_from_image(_sheet(by).image))
		material.set_shader_parameter(&"stuff", STUFFS.find(with))
		_materials[key] = material
	return _materials[key]


func _written() -> ArrayMesh:
	var laid := lay(text, hand, is_list, time)
	if (laid.letters as Array).is_empty():
		return null
	var sheet := _sheet(hand)
	var all := Vector2((sheet.image as Image).get_size())
	# Each [Transform2D from the square to the board, in capitals; the part of the sheet that is on it].
	var squares: Array[Array] = []
	if stuff == "chalk":
		# Where the slate was wiped before, under all of it: this has no part of the sheet.
		var bounds: Rect2 = (laid.bounds as Rect2).grow(MARGIN)
		squares.append([Transform2D(Vector2(bounds.size.x, 0.0), Vector2(0.0, -bounds.size.y), Vector2(bounds.position.x, bounds.end.y)), Rect2()])
	for one: Array in laid.letters:
		var glyph: Dictionary = sheet.glyphs[one[0]]
		var on: Rect2 = glyph.on
		var to_capitals := Transform2D(Vector2(on.size.x, 0.0), Vector2(0.0, -on.size.y), Vector2(glyph.at.x, -glyph.at.y)).scaled(Vector2.ONE / float(sheet.capital))
		squares.append([(one[1] as Transform2D) * to_capitals, Rect2(on.position / all, on.size / all)])
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var on_sheet := PackedVector2Array()
	var on_board := PackedVector2Array()
	var within := PackedFloat32Array()
	var indices := PackedInt32Array()
	# Where on the board they are, so that no two boards have the same grain.
	var from := Vector2(fposmod(hash(text) * 0.137, 50.0), fposmod(time * 0.71, 50.0))
	for square in squares:
		var part: Rect2 = square[1]
		var first := vertices.size()
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			var at := (square[0] as Transform2D) * corner * high
			vertices.append(Vector3(at.x, at.y, 0.0))
			normals.append(Vector3.BACK)
			colors.append(color)
			on_sheet.append(part.position + part.size * corner if part.has_area() else corner)
			on_board.append(at + from)
			within.append_array([part.position.x, part.position.y, part.end.x, part.end.y])
		indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = on_sheet
	arrays[Mesh.ARRAY_TEX_UV2] = on_board
	arrays[Mesh.ARRAY_CUSTOM0] = within
	arrays[Mesh.ARRAY_INDEX] = indices
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return made
