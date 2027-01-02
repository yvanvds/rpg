extends "res://tools/plots/plot_things.gd"
## What stands in the Complete Museum of the Beehive (#498; docs/design/plots.md, "The museum"): hives that somebody once thought were better, each with its number and its label, and what a museum needs beside them. Where
## each stands is in data/plots/beehive_museum.json; what is on their labels in data/towns/honeywell.json, with the rest of Euphemia Thrupp's opinions.
##
## They are things as all others (THINGS in plot_things.gd names them too), so any other plot can have one. What moves or flies at one is in [member moves], for PlotBuilder to put there.

const TOWN := "res://data/towns/honeywell.json"
const SUN_HIVE := "res://scripts/world/sun_hive.gd"
const HIVE_GUEST := "res://scripts/world/hive_guest.gd"
## The green of the patent office, as on her door.
const PATENT := Color(0.2, 0.3, 0.19)
const CREAM := Color(0.8, 0.74, 0.58)
const BURNT := Color(0.045, 0.04, 0.036)
const BRICK := Color(0.4, 0.17, 0.1)
const LEATHER := Color(0.23, 0.13, 0.07)
const RED := Color(0.5, 0.09, 0.06)
const GOLD := Color(0.72, 0.5, 0.16)
const CUT := Color(0.06, 0.04, 0.025)
const OLD_COPPER := Color(0.6, 0.31, 0.03)
const PALE := Color(0.9, 0.86, 0.72)
const BUTTER := Color(0.88, 0.83, 0.66)
## Of a label: how high a capital is, how wide a line may be, and from one line to the next. She writes as on a form.
const HERS := "neat"
const LETTERS := 0.05
const LINE_WIDE := 1.08
const LINE := LETTERS * HandWords.LINE

static var _labels := {}


## Any of these can be said to be of another "size", 1 as it is here.
func make(id: String, how: Dictionary) -> void:
	var size: float = how.get("size", 1.0) if id.begins_with("museum_") else 1.0
	if size == 1.0:
		super(id, how)
	else:
		_at_place(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), Vector3.ZERO), func() -> void: super.make(id, how))


# -- Helps ------------------------------------------------------------------------------------

## Whatever [param makes] puts down stands at [param there]: so a hive can be made upright and then fall over.
func _at_place(there: Transform3D, makes: Callable) -> void:
	var before := {}
	for name: String in skin.surfaces:
		before[name] = skin.surfaces[name].vertices.size()
		# Or the next piece would find a corner of this one where that no longer is.
		skin.surfaces[name]._known.clear()
	var counts := [solids.size(), words.size(), lamps.size(), moves.size(), _flats.size()]
	makes.call()
	for name: String in skin.surfaces:
		var on: HouseSkin.Surface = skin.surfaces[name]
		on._known.clear()
		for i in range(before.get(name, 0), on.vertices.size()):
			on.vertices[i] = there * on.vertices[i]
			on.normals[i] = (there.basis * on.normals[i]).normalized()
			var along := (there.basis * Vector3(on.tangents[i * 4], on.tangents[i * 4 + 1], on.tangents[i * 4 + 2])).normalized()
			for k in 3:
				on.tangents[i * 4 + k] = along[k]
	var larger := there.basis.get_scale().x
	for i in range(counts[0], solids.size()):
		solids[i].at = (there * (solids[i].at as Transform3D)).orthonormalized()
		solids[i].size *= larger
	for i in range(counts[1], words.size()):
		words[i].at = (there * (words[i].at as Transform3D)).orthonormalized()
		words[i].high *= larger
	for i in range(counts[2], lamps.size()):
		lamps[i] = there * lamps[i]
	for i in range(counts[3], moves.size()):
		moves[i].at = there * (moves[i].at as Transform3D)
	for i in range(counts[4], _flats.size()):
		_flats[i].at = (there * (_flats[i].at as Transform3D)).orthonormalized()
		_flats[i].size *= larger


## A piece that moves by itself, to be made with the same hands.
func _another() -> Variant:
	var other: Variant = get_script().new(rng.randi(), skin.hand.age)
	other.tidy = tidy
	other.kept = kept
	return other


## The skin over [param rings], each [middle, half its width, half its depth] with the last two as ways: a boot, a sleeve. Closed at both ends.
func _loft(name: String, rings: Array, sides := 12) -> void:
	var on := skin.surface(name)
	var own := skin.piece()
	var rows: Array[PackedInt32Array] = []
	var gone := 0.0
	for i in rings.size():
		var middle: Vector3 = rings[i][0]
		var way: Vector3 = ((rings[mini(i + 1, rings.size() - 1)][0] as Vector3) - (rings[maxi(i - 1, 0)][0] as Vector3)).normalized()
		if i > 0:
			gone += middle.distance_to(rings[i - 1][0])
		var row := PackedInt32Array()
		for k in sides + 1:
			var turn := TAU * k / sides
			var out: Vector3 = rings[i][1] * cos(turn) + rings[i][2] * sin(turn)
			var along: Vector3 = rings[i][2] * cos(turn) - rings[i][1] * sin(turn)
			var normal := along.cross(way).normalized()
			row.append(on.add(middle + out, normal if normal.dot(out) > 0.0 else -normal, along.normalized(), Vector2(turn * out.length(), gone), 0.0, own))
		rows.append(row)
	for i in rows.size() - 1:
		for k in sides:
			skin._two(on, [rows[i][k], rows[i][k + 1], rows[i + 1][k + 1], rows[i + 1][k]], on.normals[rows[i][k]] + on.normals[rows[i + 1][k + 1]])
	for end: int in [0, rings.size() - 1]:
		var way: Vector3 = ((rings[end][0] as Vector3) - (rings[1 if end == 0 else end - 1][0] as Vector3)).normalized()
		for k in range(1, sides - 1):
			skin._three(on, rows[end][0], rows[end][k], rows[end][k + 1], way)


## A part of something turned (as lathe() makes it), from [param from] to [param to] round it, a finger's breadth outside it; 0 is the front.
func _shell(name: String, foot: Vector3, profile: Array[Vector2], from: float, to: float, over := 0.012, sides := 6) -> void:
	var on := skin.surface(name)
	var own := skin.piece()
	var rows: Array[PackedInt32Array] = []
	for i in profile.size():
		var rises := profile[mini(i + 1, profile.size() - 1)] - profile[maxi(i - 1, 0)]
		var row := PackedInt32Array()
		for k in sides + 1:
			var turn := lerpf(from, to, float(k) / sides)
			var out := Vector3(sin(turn), 0, cos(turn))
			var normal := (out * rises.y - UP * rises.x).normalized()
			row.append(on.add(foot + out * profile[i].x + UP * profile[i].y + normal * over, normal, UP, Vector2(turn * profile[i].x, profile[i].y), 0.0, own))
		rows.append(row)
	for i in rows.size() - 1:
		for k in sides:
			skin._two(on, [rows[i][k], rows[i][k + 1], rows[i + 1][k + 1], rows[i + 1][k]], on.normals[rows[i][k]])


## How far out what [param profile] says is at a height.
static func _radius_at(profile: Array[Vector2], y: float) -> float:
	for i in profile.size() - 1:
		if y <= profile[i + 1].y and profile[i + 1].y > profile[i].y:
			return lerpf(profile[i].x, profile[i + 1].x, clampf((y - profile[i].y) / (profile[i + 1].y - profile[i].y), 0.0, 1.0))
	return profile[-1].x


## A square core between two places, for the bricks round it to be in the mortar.
func _core(foot: Transform3D, top: Transform3D, half: float) -> void:
	for side in 4:
		var way := Basis(UP, side * PI / 2.0)
		var four := PackedVector3Array()
		for corner: Array in [[foot, -1.0], [foot, 1.0], [top, 1.0], [top, -1.0]]:
			four.append((corner[0] as Transform3D) * (way * Vector3(corner[1] * half, 0, half)))
		skin.face("outside/mortar", four, foot.basis * way * Vector3.BACK, UP, Vector3.ZERO, HouseSkin.SEEN)


## The five sides that one sees of something small and flat on a wall that looks along +Z.
func _slab(name: String, middle: Vector3, turned: Basis, size: Vector3) -> void:
	var half := size / 2.0
	for axis: Vector3 in [Vector3.BACK, Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN]:
		var one := Vector3.UP if absf(axis.y) < 0.5 else Vector3.RIGHT
		var other := axis.cross(one)
		var four := PackedVector3Array()
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			four.append(middle + turned * ((axis + one * corner.x + other * corner.y) * half))
		skin.face(name, four, turned * axis, turned * one, Vector3.ZERO, HouseSkin.SEEN)


## A round hole in something, that looks along [param out].
func _hole(at: Vector3, radius: float, out := Vector3.BACK) -> void:
	tint(BURNT * 0.35, func() -> void: _disc(MATTE, at + out * 0.006, radius, out), 0.0)


## The sides of a box of boards, "size" large, its foot at [param foot]; [param soot] is what a fire left of its colour.
func _boxed(foot: Vector3, size: Vector3, rows := 2, name := PAINT, turned := Basis.IDENTITY, soot := 0.0) -> void:
	for side in 4:
		var way := turned.rotated(UP, side * PI / 2.0)
		var wide := size.x if side % 2 == 0 else size.z
		var away := (size.z if side % 2 == 0 else size.x) / 2.0
		for row in rows:
			box(name, foot + way * Vector3(0, 0, away) + UP * size.y * (row + 0.5) / rows, Vector3(wide + 0.024 * float(side % 2 == 0), size.y / rows - 0.004, 0.026), way, 0, soot)


## A stair for whoever is no larger than a finger, from [param from] up to [param to], with a rail on the side [param rail].
func _little_stair(from: Vector3, to: Vector3, wide: float, steps: int, rail: Vector3) -> void:
	var aside := (to - from).slide(UP).normalized().cross(UP)
	for side: float in [-1.0, 1.0]:
		board(BOARDS, from + aside * side * wide / 2.0, to + aside * side * wide / 2.0, 0.045, 0.014)
	for i in steps:
		var at := from.lerp(to, (i + 0.5) / steps)
		box(BOARDS, at + UP * 0.022, Vector3(from.slide(UP).distance_to(to.slide(UP)) / steps * 1.15, 0.012, wide), Basis(UP, atan2(-(to - from).z, (to - from).x) + off(0.05)))
	var posts := maxi(2, steps / 3)
	var before := Vector3.ZERO
	for i in posts + 1:
		var foot := from.lerp(to, float(i) / posts) + rail * wide / 2.0
		stick(foot - UP * 0.01, foot + UP * 0.12 + off3(0.006), 0.007, 0.006, TIMBER, 5)
		if i > 0:
			stick(before, foot + UP * 0.115, 0.007, 0.007, TIMBER, 5)
		before = foot + UP * 0.115


## Honey that ran down from [param from] to [param to], and dried.
func _honey(from: Vector3, to: Vector3, thick: float) -> void:
	tint(HONEY, func() -> void:
		var path := PackedVector3Array()
		for i in 5:
			path.append(from.lerp(to, i / 4.0) + off3(0.008))
		pole(SHINY, path, [thick * 0.8, thick, thick * 0.7, thick * 0.6, thick * 1.1], 6))


func _pool(at: Vector3, radius: float, color := HONEY) -> void:
	tint(color, func() -> void: heap(SHINY, at - UP * 0.03, [Vector2(radius, 0.0), Vector2(radius * 0.93, 0.035), Vector2(radius * 0.5, 0.047), Vector2(0.0, 0.05)] as Array[Vector2], 0.45, 16))


## On four legs with feet in the ground: how high its top is, and how large that.
func _legs(half: Vector2, high: float, thick := 0.055, name := TIMBER) -> void:
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			beam(Vector3(x * half.x * 1.12 + off(0.02), -0.4, z * half.y * 1.12 + off(0.02)), Vector3(x * half.x, high, z * half.y), thick, thick, Vector3.BACK, name)


# -- Labels -----------------------------------------------------------------------------------

## What Honeywell's file says of the hive with that number.
static func about_hive(number: int) -> Dictionary:
	if _labels.is_empty():
		var town: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TOWN))
		for one: Dictionary in town.big_thing.hives:
			_labels[int(one.number)] = one
	return _labels.get(number, {})


## [param text] in lines, none wider than about [param wide] metres with capitals of [param high] by that [param hand].
static func in_lines(text: String, wide: float, high: float, hand := HERS) -> PackedStringArray:
	var lines := PackedStringArray([""])
	for word in text.split(" "):
		var longer := (lines[-1] + " " + word).strip_edges()
		if HandWords.width_of(longer, hand, high) > wide and not lines[-1].is_empty():
			lines.append(word)
		else:
			lines[-1] = longer
	return lines


## A board on two stakes, in the green of the patent office, that leans back so that one reads it standing: "hive" is the number of which it tells, on a plate of brass.
func _museum_label(how: Dictionary) -> void:
	var number := int(how.get("hive", 1))
	var lines := in_lines(about_hive(number).get("label", ""), LINE_WIDE, LETTERS)
	var size := Vector2(LINE_WIDE + 0.12 + off(0.03), 0.17 + LINE * lines.size() + 0.03)
	var turned := Basis(Vector3.BACK, off(0.05)) * Basis(Vector3.RIGHT, -0.5 + off(0.06))
	var middle := UP * (0.6 + size.y * 0.44 + off(0.04))
	for x: float in [-0.36, 0.37]:
		stick(Vector3(x + off(0.05), -0.45, -0.03), middle + turned * Vector3(x, size.y * 0.3, -0.05), 0.04, 0.034, TIMBER, 7)
	var rows := maxi(2, roundi(size.y / 0.17))
	for i in rows:
		tint(PATENT.darkened(rng.randf() * 0.2), func() -> void: skin.box(MATTE, middle + turned * Vector3(off(0.012), size.y * ((i + 0.5) / rows - 0.5), -0.012), turned, Vector3(size.x + off(0.03), size.y / rows - 0.004, 0.026), HouseSkin.SEEN, 0.0, 0))
	var front := func(y: float, out: float) -> Transform3D: return Transform3D(turned, middle + turned * Vector3(0, y, out))
	var top := size.y / 2.0 - 0.085
	var wide := 0.2 + 0.035 * float(number > 9)
	box(BRASS, front.call(top, 0.006).origin, Vector3(wide, 0.105, 0.01), turned)
	cut("No. %d" % number, front.call(top, 0.0145), Vector2(wide, 0.105), 0.052, CUT)
	say("\n".join(lines), front.call(-0.055, 0.0085), Vector2(size.x, size.y - 0.14), LETTERS, HERS, "paint", PALE)
	solid(middle * 0.5 - UP * 0.1, Vector3(size.x * 0.75, middle.y + 0.2, 0.1))
	solid(middle, Vector3(size.x + 0.05, size.y, 0.06), turned)


# -- Those that work ---------------------------------------------------------------------------

## 1: a trunk that lies on stones, hollow from end to end, with the combs in its open end.
func _museum_log(_how: Dictionary) -> void:
	var y := 0.52
	var path := PackedVector3Array([Vector3(-0.86, y - 0.03, 0.03), Vector3(-0.4, y, -0.02), Vector3(0.1, y + 0.02, 0.0), Vector3(0.74, y - 0.01, 0.05)])
	pole(BARK, path, [0.36, 0.31, 0.3, 0.33], 15, true, TIMBER)
	var way := (path[3] - path[2]).normalized()
	ring(TIMBER, path[3] - way * 0.005, 0.27, 0.045, way, 1.0, 6)
	_hole(path[3], 0.25, way)
	# The combs hang in it, and every year they built one more, further out.
	var aside := way.cross(UP).normalized()
	tint(WAX, func() -> void:
		for i in 5:
			var x := (i - 2) * 0.085 + off(0.012)
			var deep := sqrt(maxf(0.25 * 0.25 - x * x, 0.0))
			heap(MATTE, path[3] + way * 0.012 + aside * x + UP * deep * 0.95, [Vector2(0.03, 0.0), Vector2(0.032, -deep * 0.9), Vector2(0.02, -deep * rng.randf_range(1.2, 1.55)), Vector2(0.0, -deep * 1.6)] as Array[Vector2], 0.2, 8), 0.2)
	# A bough that broke off, moss, and brackets.
	pole(BARK, PackedVector3Array([Vector3(-0.35, y + 0.2, -0.05), Vector3(-0.42, y + 0.42, -0.1), Vector3(-0.5, y + 0.55, -0.1)]), [0.11, 0.085, 0.07], 8, true, TIMBER)
	lump("outside/turf", Vector3(0.1, y + 0.29, 0.0), Vector3(0.75, 0.09, 0.34), 0.04, 0.03, Basis(Vector3.BACK, 0.04))
	tint(Color(0.62, 0.44, 0.26), func() -> void:
		for one: Array in [[-0.62, 0.02, 0.09], [-0.5, -0.09, 0.07], [-0.7, -0.1, 0.06]]:
			lathe(MATTE, Vector3(one[0], y + one[1], 0.33), [Vector2(one[2] * 0.4, -0.03), Vector2(one[2], 0.0), Vector2(one[2] * 0.6, 0.018), Vector2(0.0, 0.02)], 9))
	for x: float in [-0.55, 0.42]:
		lump(STONE, Vector3(x, 0.0, off(0.04)), Vector3(0.34, 0.5, 0.62), 0.09, 0.03, Basis(UP, off(0.2)))
	# A hole at the side, for who doesn't know that the end is open.
	_hole(Vector3(0.02, y - 0.04, 0.297), 0.028)
	solid(Vector3(-0.05, 0.38, 0), Vector3(1.72, 1.0, 0.64))
	_bees(Transform3D(Basis(UP, atan2(way.x, way.z)), path[3] + way * 0.06), 34)


## 2: a skep that was very well made, under a hat of straw of its own.
func _museum_skep(_how: Dictionary) -> void:
	var y := 0.62
	for at: Vector2 in [Vector2(-0.52, -0.4), Vector2(0.49, -0.44), Vector2(0.53, 0.4), Vector2(-0.48, 0.43)]:
		stick(Vector3(at.x, -0.5, at.y), Vector3(at.x * 0.93 + off(0.03), 1.62 + off(0.04), at.y * 0.93), 0.05, 0.042)
		solid_round(Vector3(at.x, 0, at.y), 0.1, 1.6)
	for z: float in [-0.4, 0.4]:
		stick(Vector3(-0.56, y - 0.06, z * 0.97), Vector3(0.57, y - 0.05, z * 1.02), 0.035, 0.03)
	for i in 4:
		board(BOARDS, Vector3(-0.38 + 0.25 * i, y - 0.01, -0.45), Vector3(-0.38 + 0.25 * i + off(0.02), y - 0.01, 0.5), 0.23, 0.03, Vector3.RIGHT)
	var rolls := 13
	for i in rolls:
		var t := float(i) / (rolls - 1)
		var wide := 0.33 * sqrt(maxf(1.0 - pow(t * 0.97, 3.0), 0.0)) + 0.012
		var middle := UP * (y + 0.04 + 0.52 * t)
		if i < 2:
			var path := PackedVector3Array()
			for k in 17:
				var turn := lerpf(PI / 2.0 + 0.2, PI / 2.0 + TAU - 0.2, k / 16.0)
				path.append(middle + Vector3(cos(turn), 0, sin(turn)) * wide)
			pole(ROPE, path, [0.029, 0.029], 6)
		else:
			ring(ROPE, middle, wide, 0.029, UP, 1.0, 6)
	heap(ROPE, UP * y, [Vector2(0.31, 0.02), Vector2(0.315, 0.2), Vector2(0.25, 0.4), Vector2(0.1, 0.53), Vector2(0.0, 0.55)] as Array[Vector2], 0.02, 14)
	_hole(Vector3(0, y + 0.05, 0.31), 0.05)
	# Poles across under the straw, and the straw.
	for z: float in [-0.4, 0.4]:
		stick(Vector3(-0.6, 1.58, z), Vector3(0.6, 1.6, z), 0.032, 0.028)
	heap("outside/thatch", UP * 1.5, [Vector2(0.9, 0.0), Vector2(0.93, 0.07), Vector2(0.7, 0.3), Vector2(0.38, 0.6), Vector2(0.14, 0.84), Vector2(0.07, 0.95), Vector2(0.0, 0.97)] as Array[Vector2], 0.1, 18, Vector3.ONE, 0.09)
	heap("outside/thatch", UP * 1.49, [Vector2(0.9, 0.0), Vector2(0.45, 0.16), Vector2(0.0, 0.24)] as Array[Vector2], 0.1, 18)
	ring(ROPE, Vector3(0.05, 2.18, 0.0), 0.3, 0.014)
	tuft(STRAW, Vector3(0.07, 2.42, 0.02), UP, 0.22, 12, 0.05)
	solid(UP * (y + 0.1), Vector3(0.85, 1.2, 0.85))
	_bees(Transform3D(Basis.IDENTITY, Vector3(0, y + 0.06, 0.38)), 38)


## 3: a piece of a wall of a house, that she bought because of the bees in it. Nothing else of the house was for sale.
func _museum_wall(_how: Dictionary) -> void:
	var half := 1.15
	var rows := 8
	var layer := 0.235
	for row in range(-1, rows):
		var y := row * layer
		# It is broken off at both ends, and higher on one side.
		var from := -half + 0.07 * maxf(row, 0.0) + off(0.1)
		var to := half - 0.02 * pow(maxf(row, 0.0), 1.75) + off(0.08)
		var x := from
		while x < to - 0.08:
			var wide := minf(rng.randf_range(0.2, 0.46), to - x)
			if to - x - wide < 0.12:
				wide = to - x
			# Room for the hole that they go in by.
			if not (row == 4 and x + wide > -0.17 and x < 0.05):
				lump(STONE, Vector3(x + wide / 2.0, y + layer / 2.0 - 0.08 * float(row < 0), off(0.02)), Vector3(wide - 0.012, layer * (1.0 + 0.7 * float(row < 0)) - 0.006, 0.42 + off(0.03)), 0.05, 0.014, Basis.from_euler(off3(0.022)))
			x += wide
	lump(STONE, Vector3(-0.29, 4.5 * layer, -0.02), Vector3(0.26, layer - 0.01, 0.4), 0.05, 0.014)
	lump(STONE, Vector3(0.2, 4.5 * layer, -0.02), Vector3(0.32, layer - 0.01, 0.4), 0.05, 0.014)
	dark(Vector3(-0.06, 4.5 * layer, -0.06), Vector3(0.34, layer + 0.02, 0.3))
	tint(WAX, func() -> void:
		for i in 3:
			heap(MATTE, Vector3(-0.13 + 0.07 * i, 4.96 * layer, 0.06), [Vector2(0.02, 0.0), Vector2(0.022, -0.05), Vector2(0.012, -0.1 - 0.03 * (i % 2)), Vector2(0.0, -0.14)] as Array[Vector2], 0.2, 7), 0.2)
	_honey(Vector3(-0.05, 4.02 * layer, 0.215), Vector3(-0.07, 2.4 * layer, 0.225), 0.014)
	# What was left of the plaster of the room on the other side, a hook, and a picture that still hangs there.
	tint(Color(0.72, 0.62, 0.5), func() -> void:
		for one: Array in [[-0.45, 0.62, 0.7, 0.7], [0.2, 0.5, 0.75, 0.55], [-0.2, 1.05, 0.9, 0.4]]:
			lump(MATTE, Vector3(one[0], one[1], -0.21), Vector3(one[2], one[3], 0.05), 0.03, 0.012, Basis(Vector3.BACK, off(0.12))))
	box(TIMBER, Vector3(-0.32, 0.92, -0.255), Vector3(0.36, 0.44, 0.03), Basis(Vector3.BACK, 0.14))
	tint(Color(0.36, 0.42, 0.4), func() -> void: box(MATTE, Vector3(-0.32, 0.92, -0.272), Vector3(0.28, 0.36, 0.01), Basis(Vector3.BACK, 0.14)))
	for i in 5:
		lump(STONE, Vector3(half * (0.75 + 0.14 * i) * (1.0 if i % 2 else -1.0), 0.02, 0.24 * (i - 2)), Vector3(0.24, 0.17, 0.2), 0.06, 0.02, Basis.from_euler(off3(0.5)))
	solid(UP * 0.7, Vector3(half * 2.0, 1.9, 0.44))
	_bees(Transform3D(Basis.IDENTITY, Vector3(-0.06, 4.5 * layer, 0.24)), 36)


## 4: pipes of clay, in a heap as they do it where it is hot. One has a bend, for it was for a drain.
func _museum_pipes(_how: Dictionary) -> void:
	for x: float in [-0.68, 0.7]:
		lump(STONE, Vector3(x, 0.06, 0.0), Vector3(0.24, 0.42, 1.0), 0.07, 0.02, Basis(UP, off(0.08)))
	for z: float in [-0.36, 0.34]:
		beam(Vector3(-0.86, 0.26, z), Vector3(0.88, 0.27, z), 0.1, 0.09, UP)
	var clay := func(foot: Vector3, wide: float, long: float) -> void:
		var up := Vector3(off(0.03), off(0.02), 1.0).normalized()
		tint(CLAY.lerp(Color(0.72, 0.5, 0.33), rng.randf() * 0.8), func() -> void:
			lathe(MATTE, foot - up * long / 2.0, [Vector2(0.0, 0.03), Vector2(wide * 0.8, 0.03), Vector2(wide * 0.86, 0.0), Vector2(wide, 0.02), Vector2(wide * 0.97, 0.3), Vector2(wide * 0.98, long - 0.14), Vector2(wide * 1.14, long - 0.12), Vector2(wide * 1.16, long - 0.02), Vector2(wide * 1.06, long),
					Vector2(wide * 0.88, long - 0.02), Vector2(wide * 0.86, long - 0.06)], 16, up))
		# Each is shut with a lid of clay, that has a hole for one bee.
		tint(DAUB, func() -> void: _disc(MATTE, foot + up * (long / 2.0 - 0.055), wide * 0.9, up))
		_hole(foot + up * (long / 2.0 - 0.055) - UP * wide * 0.45, 0.022, up)
	clay.call(Vector3(-0.6, 0.5, 0.02), 0.19, 1.08)
	clay.call(Vector3(-0.15, 0.51, -0.03), 0.2, 1.16)
	clay.call(Vector3(0.33, 0.49, 0.03), 0.18, 1.02)
	clay.call(Vector3(-0.38, 0.85, 0.0), 0.18, 1.12)
	clay.call(Vector3(0.09, 0.85, 0.02), 0.185, 1.06)
	# The one with a bend: up out of the heap, and round to the front.
	tint(CLAY, func() -> void:
		var path := PackedVector3Array()
		for i in 9:
			var turn := PI * 0.5 * clampf((i - 2) / 4.0, 0.0, 1.0)
			path.append(Vector3(0.74, 0.0, -0.05) + Vector3(0, 0.3 + minf(i, 2) * 0.22 + 0.3 * sin(turn), 0.3 * (1.0 - cos(turn)) + 0.16 * maxf(i - 6.0, 0.0)))
		pole(MATTE, path, [0.17, 0.16, 0.16, 0.16, 0.16, 0.16, 0.16, 0.16, 0.17], 14, false)
		ring(MATTE, path[2], 0.165, 0.03)
		ring(MATTE, path[8], 0.165, 0.032, Vector3.BACK)
		_hole(path[8] - Vector3(0, 0, 0.05), 0.16))
	# The potter had already put the grating in.
	for x: float in [-0.09, -0.03, 0.03, 0.09]:
		pole(IRON, PackedVector3Array([Vector3(0.74 + x, 0.89, 0.555), Vector3(0.74 + x, 1.19, 0.555)]), [0.008, 0.008], 5)
	solid(Vector3(0.0, 0.45, 0), Vector3(1.85, 1.3, 1.1))
	_bees(Transform3D(Basis.IDENTITY, Vector3(-0.38, 0.8, 0.62)), 26)


## 5: a boot of somebody large. With "lies" it is the other one of the pair, and something has had it between its jaws.
func _museum_boot(how: Dictionary) -> void:
	if how.get("lies", false):
		_at_place(Transform3D(Basis(Vector3.BACK, 1.42), Vector3(0.1, 0.23, 0)), func() -> void: _boot(true))
		return
	_boot(false)
	var y := 1.29
	# Somebody has seen to it that it doesn't rain in.
	for x: float in [-0.15, 0.17]:
		for z: float in [-0.27, 0.05]:
			stick(Vector3(x, y - 0.25, z), Vector3(x * 1.1, y + 0.13, z), 0.016, 0.014, TIMBER, 5)
	gable_roof(BOARDS, 0.62, 0.27, y + 0.1, y + 0.3, 0.09, 1, Transform3D(Basis(UP, PI / 2.0), Vector3(0.01, 0, -0.11)))
	_hole(Vector3(0, 0.79, 0.12), 0.036)
	box(BOARDS, Vector3(0, 0.735, 0.17), Vector3(0.24, 0.018, 0.13), Basis(Vector3.RIGHT, 0.1))
	stick(Vector3(-0.08, 0.735, 0.2), Vector3(-0.05, 0.6, 0.09), 0.009, 0.008, TIMBER, 5)
	stick(Vector3(0.08, 0.735, 0.2), Vector3(0.05, 0.6, 0.09), 0.009, 0.008, TIMBER, 5)
	solid(Vector3(0, 0.6, -0.1), Vector3(0.52, 1.5, 0.56))
	solid(Vector3(0, 0.15, 0.32), Vector3(0.46, 0.5, 0.6))
	_bees(Transform3D(Basis.IDENTITY, Vector3(0, 0.79, 0.16)), 30)


## Out of doors [param on] is [constant MATTE], or the leather mirrors the sky.
func _boot(is_chewed: bool, on := SHINY) -> void:
	var s := 1.32
	var mouth := 0.09 if is_chewed else 0.2
	var rings := [[Vector3(0, 0.97, -0.13), Vector3(0.19, 0, 0), Vector3(0, 0.02, mouth)], [Vector3(0.01, 0.94, -0.13), Vector3(0.2, 0, 0), Vector3(0, 0.02, mouth + 0.01)], [Vector3(-0.01, 0.72, -0.14), Vector3(0.168, 0, 0), Vector3(0, 0, 0.18)],
			[Vector3(0.01, 0.52, -0.125), Vector3(0.15, 0, 0), Vector3(0, 0.01, 0.165)], [Vector3(0, 0.36, -0.12), Vector3(0.145, 0, 0), Vector3(0, 0.05, 0.17)], [Vector3(0, 0.235, -0.065), Vector3(0.152, 0, 0), Vector3(0, 0.12, 0.185)],
			[Vector3(0, 0.175, 0.07), Vector3(0.16, 0, 0), Vector3(0, 0.15, 0.07)], [Vector3(0, 0.15, 0.22), Vector3(0.178, 0, 0), Vector3(0, 0.125, 0.02)], [Vector3(0, 0.14, 0.36), Vector3(0.176, 0, 0), Vector3(0, 0.115, 0)],
			[Vector3(0, 0.13, 0.46), Vector3(0.14, 0, 0), Vector3(0, 0.09, 0)], [Vector3(0, 0.12, 0.515), Vector3(0.07, 0, 0), Vector3(0, 0.045, 0)]]
	for one: Array in rings:
		for k in 3:
			one[k] *= s
	tint(LEATHER, func() -> void: _loft(on, rings, 16))
	tint(LEATHER * 0.55, func() -> void:
		# The sole and the heel; the seam round the top.
		for one: Array in [[Vector3(0, 0.03, 0.3), Vector3(0.35, 0.05, 0.46)], [Vector3(0, 0.03, 0.02), Vector3(0.3, 0.05, 0.3)], [Vector3(0, 0.055, -0.16), Vector3(0.3, 0.13, 0.24)]]:
			lump(MATTE, one[0] * s, one[1] * s, 0.045, 0.006)
		if not is_chewed:
			ring(MATTE, Vector3(0, 0.955, -0.13) * s, 0.2 * s, 0.018))
	if not is_chewed:
		_hole(Vector3(0, 0.972, -0.13) * s, 0.185 * s, UP)
	else:
		tint(BURNT, func() -> void:
			for i in 7:
				_disc(MATTE, Vector3(0.05 * (i % 3) - 0.06 + off(0.02), 0.45 + 0.07 * i, 0.055 + 0.012 * float(i > 3)) * s, 0.02, Vector3(0, 0, 1)))
	# Laces, one end of which hangs.
	for i in 5:
		var y := (0.42 + 0.085 * i) * s
		var z := (0.045 + 0.008 * float(i > 2) + 0.016 * float(i == 0)) * s
		var way := 1.0 if i % 2 else -1.0
		rope(Vector3(-0.055 * way, y, z), Vector3(0.055 * way, y + 0.075 * s, z + 0.004), 0.011, 0.0)
		rope(Vector3(0.055 * way, y, z), Vector3(-0.055 * way, y + 0.075 * s, z + 0.004), 0.011, 0.0)
	pole(ROPE, PackedVector3Array([Vector3(0.05, 0.42, 0.06) * s, Vector3(0.09, 0.32, 0.11) * s, Vector3(0.12, 0.22, 0.17) * s, Vector3(0.21, 0.02, 0.22) * s]), [0.01, 0.01], 5)
	# A patch.
	tint(LEATHER * 1.5, func() -> void: lump(MATTE, Vector3(0.12, 0.2, 0.22) * s, Vector3(0.12, 0.012, 0.13), 0.005, 0.002, Basis(Vector3.BACK, -0.72)))
	if is_chewed:
		solid(Vector3(0, 0.5, 0) * s, Vector3(0.36, 1.0, 0.5) * s)


# -- Those that somebody applied for --------------------------------------------------------------

## 6: three floors, with a stair from each to the next, and a door and a window on each.
func _museum_stairs(_how: Dictionary) -> void:
	_legs(Vector2(0.34, 0.3), 0.32)
	board(BOARDS, Vector3(-0.72, 0.33, 0.12), Vector3(0.55, 0.33, 0.12), 0.95, 0.035, Vector3.BACK)
	var y := 0.35
	var floors := [[Vector3(-0.03, 0, 0), Vector3(0.74, 0.42, 0.62), 0.03], [Vector3(0.05, 0, -0.03), Vector3(0.64, 0.4, 0.56), -0.05], [Vector3(-0.02, 0, -0.02), Vector3(0.54, 0.36, 0.5), 0.09]]
	var fronts := []
	for i in 3:
		var at: Vector3 = floors[i][0]
		var size: Vector3 = floors[i][1]
		var turned := Basis(UP, floors[i][2]) * Basis(Vector3.BACK, 0.02 * (i - 1))
		_boxed(at + UP * y, size, 2, PAINT, turned)
		var front := at + UP * y + turned * Vector3(0, 0, size.z / 2.0 + 0.015)
		# A door with a frame and a step, and a window with a sill and a box of flowers.
		var door := front + turned * Vector3(0.12 * (1 - i), 0.12, 0)
		tint([RED, Color(0.16, 0.3, 0.42), GOLD][i], func() -> void: box(MATTE, door + turned * Vector3(0, 0, 0.004), Vector3(0.1, 0.19, 0.012), turned), 0.0)
		_hole(door + turned * Vector3(0, -0.075, 0.008), 0.017)
		for x: float in [-1.0, 1.0]:
			box(TIMBER, door + turned * Vector3(x * 0.06, 0.0, 0.006), Vector3(0.02, 0.2, 0.02), turned)
		box(TIMBER, door + turned * Vector3(0, 0.105, 0.012), Vector3(0.16, 0.022, 0.035), turned)
		for x: float in [-0.21, 0.21] if i == 0 else [0.17 * (1.0 if i == 2 else -1.0)]:
			var pane := front + turned * Vector3(x, 0.22, 0)
			_hole(pane, 0.045)
			for bar: Vector3 in [Vector3(0.1, 0.014, 0.016), Vector3(0.014, 0.1, 0.016)]:
				box(TIMBER, pane + turned * Vector3(0, 0, 0.012), bar, turned)
			ring(TIMBER, pane + turned * Vector3(0, 0, 0.01), 0.05, 0.009, turned.z)
			box(TIMBER, pane + turned * Vector3(0, -0.062, 0.03), Vector3(0.12, 0.03, 0.05), turned)
			tint(RED, func() -> void:
				for k in 4:
					lump(MATTE, pane + turned * Vector3(-0.04 + 0.027 * k, -0.036 + off(0.006), 0.032), Vector3(0.026, 0.026, 0.026), 0.01, 0.003), 0.5)
		fronts.append(door)
		# What sticks out over the floor below is a gallery.
		if i > 0:
			var out := size.z / 2.0 + 0.11
			board(BOARDS, at + UP * (y - 0.002) + turned * Vector3(-size.x / 2.0 - 0.12, 0, out - 0.03), at + UP * (y - 0.002) + turned * Vector3(size.x / 2.0 + 0.06, 0, out - 0.03), 0.2, 0.016, Vector3.BACK)
			for k in 7:
				var foot := at + UP * y + turned * Vector3(lerpf(-size.x / 2.0 + 0.05, size.x / 2.0 + 0.03, k / 6.0), 0, out + 0.05)
				stick(foot - UP * 0.01, foot + UP * 0.1, 0.006, 0.006, TIMBER, 5)
			board(TIMBER, at + UP * (y + 0.1) + turned * Vector3(-size.x / 2.0 + 0.03, 0, out + 0.05), at + UP * (y + 0.1) + turned * Vector3(size.x / 2.0 + 0.05, 0, out + 0.05), 0.014, 0.016)
		y += size.y + 0.02
	gable_roof("outside/slate", 0.76, 0.33, y - 0.03, y + 0.24, 0.07, 2, Transform3D(Basis(UP, 0.09), Vector3(-0.02, 0, -0.02)))
	for x: float in [-0.265, 0.265]:
		var gable := PackedVector3Array([Vector3(x, y - 0.03, -0.27), Vector3(x, y - 0.03, 0.27), Vector3(x, y + 0.22, 0)])
		for turned: float in [-1.0, 1.0]:
			skin.face(BOARDS, gable, Vector3(turned, 0, 0), Vector3.BACK, Vector3.ZERO, HouseSkin.SEEN)
	# From the ground to the first floor, and so on up. It is as steep as it had to be.
	_little_stair(Vector3(-0.98, 0.0, 0.62), Vector3(-0.42, 0.34, 0.54), 0.15, 9, Vector3.BACK)
	_little_stair(Vector3(0.36, 0.36, 0.47), Vector3(-0.36, 0.78, 0.4), 0.12, 13, Vector3.BACK)
	_little_stair(Vector3(-0.36, 0.78, 0.36), Vector3(0.24, 1.2, 0.345), 0.11, 12, Vector3.BACK)
	# A landing at the top, on a prop.
	stick(Vector3(-0.42, 0.33, 0.4), Vector3(-0.4, 0.78, 0.42), 0.012, 0.012, TIMBER, 5)
	stick(Vector3(-0.47, -0.2, 0.55), Vector3(-0.45, 0.33, 0.54), 0.03, 0.026, TIMBER, 6)
	solid(Vector3(0, 0.75, 0.02), Vector3(0.82, 2.0, 0.76))
	solid(Vector3(-0.45, 0.2, 0.3), Vector3(0.6, 0.6, 0.6))


## 7: heated. What is left of the shed that it stood in stands round it.
func _museum_chimney(_how: Dictionary) -> void:
	var foot := 0.3
	for x: float in [-0.2, 0.22]:
		lump(STONE, Vector3(x, 0.05, 0.0), Vector3(0.26, 0.56, 0.56), 0.07, 0.025)
	tint(BURNT, func() -> void:
		for i in 3:
			box(MATTE, Vector3(0, foot + 0.02, 0.27 * (i - 1) + 0.03), Vector3(0.86, 0.035, 0.26), Basis.IDENTITY, 0)
		# Boxes that were yellow. The upper one is half gone.
		for side in 4:
			var way := Basis(UP, side * PI / 2.0 + 0.04)
			for row in 5:
				if row == 4 and side in [0, 1] or row == 3 and side == 0:
					continue
				var wide := 0.66 * (1.0 if row < 3 else rng.randf_range(0.7, 0.95))
				box(MATTE, way * Vector3(off(0.02), 0, 0.33) + UP * (foot + 0.12 + 0.155 * row), Vector3(wide, 0.15, 0.025), way * Basis(Vector3.BACK, off(0.02)), 0)
		# The roof: three boards are left, and their ends are gone.
		for i in 3:
			board(MATTE, Vector3(-0.1 - 0.07 * i, foot + 0.86 - 0.03 * i, -0.36 + 0.24 * i), Vector3(0.42 - 0.12 * i, foot + 0.93 - 0.1 * i, -0.33 + 0.24 * i), 0.2, 0.022, Vector3.BACK), 0.6)
	tint(Color(0.55, 0.42, 0.12), func() -> void:
		for i in 2:
			box(MATTE, Vector3(-0.12 + 0.02 * i, foot + 0.13 + 0.155 * i, 0.349), Vector3(0.36 - 0.15 * i, 0.12, 0.008), Basis(Vector3.BACK, off(0.05))), 0.2)
	_hole(Vector3(0.06, foot + 0.09, 0.345), 0.05)
	_honey(Vector3(0.06, foot + 0.06, 0.37), Vector3(0.05, foot + 0.0, 0.43), 0.03)
	for x: float in [-0.08, 0.05, 0.13]:
		_honey(Vector3(x, foot + 0.02, 0.43), Vector3(x + off(0.03), -0.01, 0.46), 0.017)
	_pool(Vector3(0.05, 0.0, 0.66), 0.42)
	# The stove, in the back of the hive, and the chimney, for which he had asked a mason.
	var at := Vector3(0.02, 0, -0.52)
	var stands := func(y: float) -> Transform3D: return Transform3D(Basis(UP, 0.03 + 0.03 * sin(y * 1.7)), at + Vector3(0.05 * y + 0.015 * sin(y * 2.6), y, 0.012 * sin(y * 3.1)))
	var half := func(row: int) -> float: return 0.285 if row < 10 else 0.225 + (0.028 if row == 26 else 0.055 if row > 26 else 0.0)
	for i in 7:
		_core(stands.call(-0.2 + 0.4 * i), stands.call(0.22 + 0.4 * i), 0.27 if i < 2 else 0.21)
	for row in 29:
		var here: Transform3D = stands.call(-0.2 + 0.1 * row)
		var out: float = half.call(row)
		for side in 4:
			var way := here.basis * Basis(UP, side * PI / 2.0)
			var x := -out
			var first := out * (1.1 if row % 2 else 0.62)
			while x < out - 0.02:
				var long := minf(first if x == -out else 0.235, out - x)
				var worn := 0.006 * rng.randf()
				tint(BRICK.lerp(BURNT, rng.randf() * (0.75 if row > 22 or row < 9 else 0.25)).lightened(rng.randf() * 0.1), func() -> void:
					_slab(MATTE, here.origin + way * Vector3(x + long / 2.0, 0.05, out - 0.03 - worn), way * Basis(UP, off(0.02)), Vector3(long - 0.012, 0.087, 0.06)))
				x += long
	at = stands.call(2.7).origin - UP * 2.7
	lump("outside/mortar", at + UP * 2.68, Vector3(0.5, 0.09, 0.5), 0.03, 0.01)
	tint(CLAY, func() -> void: lathe(MATTE, at + UP * 2.7, [Vector2(0.13, 0.0), Vector2(0.12, 0.05), Vector2(0.095, 0.3), Vector2(0.12, 0.34), Vector2(0.09, 0.35), Vector2(0.08, 0.1)], 12))
	_hole(at + UP * 2.9, 0.085, UP)
	# The shed: posts that are thinner than they were, a beam, and boards.
	tint(BURNT, func() -> void:
		for one: Array in [[Vector3(-1.12, 0, -0.92), 1.75], [Vector3(1.1, 0, -0.98), 1.2], [Vector3(-1.05, 0, 0.72), 0.62], [Vector3(1.16, 0, 0.62), 0.34]]:
			var post: Vector3 = one[0]
			pole(MATTE, PackedVector3Array([post - UP * 0.5, post, post + UP * one[1] * 0.6 + off3(0.03), post + UP * one[1] + off3(0.05)]), [0.075, 0.075, 0.06, 0.02], 7)
			solid_round(post, 0.16, one[1])
		pole(MATTE, PackedVector3Array([Vector3(-1.2, 1.5, -0.93), Vector3(-0.3, 1.18, -0.97), Vector3(0.62, 0.55, -0.93), Vector3(1.28, 0.02, -0.86)]), [0.06, 0.07, 0.055, 0.045], 7)
		for i in 5:
			var x := -0.95 + 0.21 * i
			board(MATTE, Vector3(x, -0.2, -0.95), Vector3(x + off(0.03), rng.randf_range(0.3, 0.95) - 0.1 * i, -0.95 + off(0.03)), 0.17, 0.02, Vector3.RIGHT)
		for i in 7:
			var there := Vector3(off(1.0), 0.02, 0.35 + off(0.8))
			var turn := rng.randf() * TAU
			pole(MATTE, PackedVector3Array([there, there + Vector3(cos(turn), 0.03, sin(turn)) * 0.4]), [0.03, 0.02], 5), 0.8)
	solid(Vector3(0, 0.6, -0.1), Vector3(0.84, 1.4, 1.2))
	solid(Vector3(0.02, 1.4, -0.52), Vector3(0.6, 3.0, 0.5))
	solid(Vector3(-0.45, 0.4, -0.95), Vector3(1.5, 1.0, 0.12))
	solid(Vector3(0.9, 0.25, -0.93), Vector3(0.7, 0.7, 0.14))


## 8: for the other side of the world. It stands on its ridge, and would fall over without the sticks.
func _museum_export(_how: Dictionary) -> void:
	var y := 1.62
	_at_place(Transform3D(Basis(Vector3.BACK, PI + 0.05) * Basis(UP, PI), Vector3(0, y, 0)), func() -> void:
		var foot := 0.4
		_legs(Vector2(0.26, 0.24), foot, 0.05)
		for x: float in [-1.0, 1.0]:
			beam(Vector3(x * 0.27, 0.2, -0.26), Vector3(x * 0.27, 0.21, 0.26), 0.04, 0.035)
		board(BOARDS, Vector3(-0.36, foot, 0.05), Vector3(0.36, foot, 0.05), 0.74, 0.03, Vector3.BACK)
		for i in 2:
			_boxed(Vector3(0, foot + 0.02 + 0.3 * i, 0), Vector3(0.6 + 0.03 * (i % 2), 0.295, 0.56), 2, PAINT, Basis(UP, off(0.03)))
			for side: float in [-1.0, 1.0]:
				box(BOARDS, Vector3(side * 0.34, foot + 0.2 + 0.3 * i, 0), Vector3(0.03, 0.035, 0.24))
		_hole(Vector3(0, foot + 0.08, 0.297), 0.035)
		box(BOARDS, Vector3(0, foot + 0.035, 0.38), Vector3(0.36, 0.022, 0.16), Basis(Vector3.RIGHT, 0.14))
		var top := foot + 0.62
		for z: float in [-0.29, 0.29]:
			var gable := PackedVector3Array([Vector3(-0.31, top - 0.02, z), Vector3(0.31, top - 0.02, z), Vector3(0, top + 0.27, z)])
			for turned: float in [-1.0, 1.0]:
				skin.face(BOARDS, gable, Vector3(0, 0, turned), Vector3.RIGHT, Vector3.ZERO, HouseSkin.SEEN)
		gable_roof("outside/slate", 0.76, 0.31, top - 0.02, top + 0.3, 0.13, 2, Transform3D(Basis(UP, PI / 2.0), Vector3.ZERO)))
	# As he stencilled it on the front, so that nobody would put it down wrong.
	cut("THIS WAY UP", Transform3D(Basis(Vector3.BACK, 0.05), Vector3(0.0, y - 0.86, 0.316)), Vector2(0.6, 0.28), 0.062, RED)
	tint(RED, func() -> void:
		for x: float in [-0.14, 0.15]:
			board(MATTE, Vector3(x, y - 0.78, 0.31), Vector3(x - 0.005, y - 0.63, 0.31), 0.028, 0.012, Vector3.RIGHT)
			for side: float in [-1.0, 1.0]:
				board(MATTE, Vector3(x + side * 0.05, y - 0.68, 0.31), Vector3(x - 0.005, y - 0.62, 0.31), 0.028, 0.012, Vector3.RIGHT))
	# What holds it up.
	for one: Array in [[Vector3(0.86, -0.3, 0.2), Vector3(0.33, 0.98, 0.12)], [Vector3(-0.82, -0.3, 0.3), Vector3(-0.33, 0.9, 0.16)], [Vector3(-0.3, -0.3, -0.95), Vector3(-0.1, 1.0, -0.3)], [Vector3(0.42, -0.3, -0.86), Vector3(0.15, 0.8, -0.3)]]:
		stick(one[0], one[1], 0.04, 0.032)
	lump(STONE, Vector3(-0.06, -0.02, 0.27), Vector3(0.4, 0.3, 0.26), 0.07, 0.025)
	lump(STONE, Vector3(0.05, -0.02, -0.26), Vector3(0.36, 0.28, 0.24), 0.07, 0.025)
	solid(UP * 0.8, Vector3(0.72, 1.9, 0.72))
	solid(UP * 0.1, Vector3(1.5, 0.5, 1.3))


## 9: the Mayor of a town that has none. His admirer had never seen him either.
func _museum_mayor(_how: Dictionary) -> void:
	var skin_tone := Color(0.72, 0.47, 0.33)
	var coat := Color(0.13, 0.16, 0.27)
	var stands := 0.3
	_staves(UP * -0.1, 0.4, 1.02, UP, 0.0, TIMBER, true, 0.98)
	tint(BURNT, func() -> void:
		for x: float in [-0.15, 0.16]:
			lump(SHINY, Vector3(x, stands + 0.05, 0.08), Vector3(0.17, 0.13, 0.34), 0.05, 0.004, Basis(UP, x * 1.6)))
	tint(Color(0.45, 0.42, 0.36), func() -> void:
		for x: float in [-0.14, 0.15]:
			pole(MATTE, PackedVector3Array([Vector3(x, stands + 0.06, 0.0), Vector3(x, stands + 0.3, 0.02), Vector3(x * 0.9, stands + 0.6, 0.0)]), [0.085, 0.105, 0.15], 10))
	var body: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.27, 0.0), Vector2(0.37, 0.09), Vector2(0.435, 0.24), Vector2(0.43, 0.38), Vector2(0.36, 0.55), Vector2(0.27, 0.68), Vector2(0.17, 0.77), Vector2(0.1, 0.8), Vector2(0.0, 0.8)]
	var hip := UP * (stands + 0.46)
	tint(coat, func() -> void:
		lathe(MATTE, hip, body, 20)
		# The tails of his coat.
		for side: float in [-1.0, 1.0]:
			_loft(MATTE, [[hip + Vector3(side * 0.16, 0.1, -0.33), Vector3(0.15, 0, 0), Vector3(0, 0, 0.05)], [hip + Vector3(side * 0.16, -0.12, -0.33), Vector3(0.14, 0, side * 0.02), Vector3(0, 0, 0.035)], [hip + Vector3(side * 0.17, -0.34, -0.3), Vector3(0.09, 0, 0), Vector3(0, 0, 0.02)]], 8)
		# One hand on his hip; with the other he greets the people, whoever they are.
		pole(MATTE, PackedVector3Array([hip + Vector3(-0.24, 0.65, 0.0), hip + Vector3(-0.42, 0.55, -0.02), hip + Vector3(-0.6, 0.33, -0.02), hip + Vector3(-0.52, 0.2, 0.14), hip + Vector3(-0.42, 0.16, 0.24)]), [0.1, 0.11, 0.09, 0.075, 0.068], 10)
		pole(MATTE, PackedVector3Array([hip + Vector3(0.24, 0.65, 0.0), hip + Vector3(0.42, 0.62, 0.04), hip + Vector3(0.6, 0.62, 0.12), hip + Vector3(0.66, 0.8, 0.19), hip + Vector3(0.68, 0.96, 0.22)]), [0.1, 0.11, 0.09, 0.075, 0.068], 10))
	tint(Color(0.6, 0.16, 0.1), func() -> void: _shell(MATTE, hip, body.slice(2, 8), -0.52, 0.52))
	tint(CREAM, func() -> void:
		_shell(MATTE, hip, body.slice(6, 9), -0.42, 0.42, 0.022)
		ring(MATTE, hip + Vector3(-0.44, 0.17, 0.22), 0.066, 0.022, Vector3(0.6, -0.2, 0.6))
		ring(MATTE, hip + Vector3(0.68, 0.94, 0.22), 0.066, 0.022, Vector3(0.05, 1, 0.1)))
	tint(skin_tone, func() -> void:
		for hand: Array in [[hip + Vector3(-0.35, 0.15, 0.3), Vector3(0.7, -0.1, 0.5)], [hip + Vector3(0.69, 1.04, 0.24), Vector3(0.05, 1.0, 0.05)]]:
			var way: Vector3 = (hand[1] as Vector3).normalized()
			var aside := way.cross(Vector3.BACK).normalized()
			lump(MATTE, hand[0], Vector3(0.12, 0.13, 0.06), 0.025, 0.003, Basis(aside, way, aside.cross(way)))
			for i in 4:
				var root: Vector3 = hand[0] + way * 0.045 + aside * (-0.045 + 0.03 * i)
				pole(MATTE, PackedVector3Array([root, root + way * 0.075 + aside * 0.012 * (i - 1.5), root + way * 0.125 + aside * 0.02 * (i - 1.5) + Vector3(0, 0, 0.015)]), [0.018, 0.017, 0.012], 6)
			pole(MATTE, PackedVector3Array([hand[0] - aside * 0.04, hand[0] - aside * 0.09 + way * 0.04]), [0.021, 0.015], 6)
		# A head as round as his body, with cheeks, a nose and ears.
		var neck := hip + UP * 0.76
		lathe(MATTE, neck, [Vector2(0.1, 0.0), Vector2(0.115, 0.05), Vector2(0.185, 0.11), Vector2(0.212, 0.2), Vector2(0.19, 0.3), Vector2(0.165, 0.38), Vector2(0.0, 0.42)] as Array[Vector2], 18)
		for x: float in [-1.0, 1.0]:
			lump(MATTE, neck + Vector3(x * 0.21, 0.21, -0.01), Vector3(0.035, 0.1, 0.07), 0.016, 0.003), 0.0)
	var neck := hip + UP * 0.76
	tint(Color(0.72, 0.3, 0.22), func() -> void:
		heap(MATTE, neck + Vector3(0, 0.155, 0.205), [Vector2(0.03, 0.0), Vector2(0.05, 0.03), Vector2(0.045, 0.065), Vector2(0.022, 0.1), Vector2(0.0, 0.12)] as Array[Vector2], 0.05, 10, Vector3(1, 1, 1.3))
		for x: float in [-1.0, 1.0]:
			lump(MATTE, neck + Vector3(x * 0.115, 0.17, 0.155), Vector3(0.09, 0.075, 0.05), 0.024, 0.003, Basis(UP, x * 0.6)), 0.0)
	tint(Color(0.9, 0.88, 0.82), func() -> void:
		for x: float in [-1.0, 1.0]:
			lathe(SHINY, neck + Vector3(x * 0.075, 0.262, 0.166), [Vector2(0.033, 0.0), Vector2(0.026, 0.016), Vector2(0.0, 0.024)] as Array[Vector2], 9, Vector3(x * 0.3, 0.0, 1).normalized()), 0.0)
	tint(BURNT, func() -> void:
		for x: float in [-1.0, 1.0]:
			lathe(SHINY, neck + Vector3(x * 0.079 + 0.004, 0.264, 0.186), [Vector2(0.014, 0.0), Vector2(0.0, 0.007)] as Array[Vector2], 7, Vector3(x * 0.3, 0.0, 1).normalized()), 0.0)
	tint(Color(0.86, 0.84, 0.78), func() -> void:
		for x: float in [-1.0, 1.0]:
			# A moustache that one can hang something on, and brows to match.
			pole(MATTE, PackedVector3Array([neck + Vector3(0, 0.135, 0.235), neck + Vector3(x * 0.09, 0.12, 0.23), neck + Vector3(x * 0.19, 0.11, 0.18), neck + Vector3(x * 0.27, 0.145, 0.13), neck + Vector3(x * 0.285, 0.2, 0.12), neck + Vector3(x * 0.25, 0.215, 0.13)]), [0.026, 0.04, 0.033, 0.021, 0.013, 0.006], 8)
			pole(MATTE, PackedVector3Array([neck + Vector3(x * 0.03, 0.303, 0.19), neck + Vector3(x * 0.09, 0.325 + 0.012 * x, 0.18), neck + Vector3(x * 0.14, 0.295, 0.15)]), [0.017, 0.02, 0.008], 7)
			lump(MATTE, neck + Vector3(x * 0.19, 0.29, -0.02), Vector3(0.05, 0.14, 0.17), 0.02, 0.012))
	# The chain of his office, and the buttons that hold him together.
	tint(GOLD, func() -> void:
		var last := Vector3.ZERO
		for i in 21:
			var t := i / 20.0 * 2.0 - 1.0
			var y := 0.72 - 0.36 * (1.0 - pow(absf(t), 1.7))
			var turn := t * 1.35
			var out := Vector3(sin(turn), 0, cos(turn))
			var at := hip + out * (_radius_at(body, y) + 0.03) + UP * y
			if i > 0:
				ring(SHINY, (at + last) / 2.0, 0.024, 0.008, (at - last).cross(out if i % 2 else UP).normalized(), 1.0, 4)
			last = at
		lathe(SHINY, hip + Vector3(0, 0.3, _radius_at(body, 0.3) + 0.02), [Vector2(0.075, 0.0), Vector2(0.08, 0.012), Vector2(0.06, 0.02), Vector2(0.0, 0.026)] as Array[Vector2], 14, Vector3(0, 0.05, 1).normalized())
		for y: float in [0.13, 0.44, 0.53]:
			lathe(SHINY, hip + Vector3(0, y, _radius_at(body, y) + 0.008), [Vector2(0.022, 0.0), Vector2(0.018, 0.012), Vector2(0.0, 0.017)] as Array[Vector2], 9, Vector3.BACK), 0.1)
	# His hat, in which the best colony in the town lives.
	var hat := Transform3D(Basis(Vector3.BACK, 0.07) * Basis(Vector3.RIGHT, 0.05), neck + Vector3(-0.01, 0.35, 0.0))
	_at_place(hat, func() -> void:
		tint(Color(0.06, 0.055, 0.06), func() -> void: lathe(SHINY, Vector3.ZERO, [Vector2(0.0, 0.0), Vector2(0.2, -0.01), Vector2(0.32, 0.012), Vector2(0.325, 0.026), Vector2(0.22, 0.022), Vector2(0.196, 0.04), Vector2(0.19, 0.2), Vector2(0.215, 0.44), Vector2(0.225, 0.46), Vector2(0.21, 0.475), Vector2(0.0, 0.485)] as Array[Vector2], 22), 0.0)
		tint(RED, func() -> void: _hoop(UP * 0.075, 0.199, 0.07, UP, MATTE))
		_hole(Vector3(0, 0.2, 0.187), 0.04)
		tint(WAX, func() -> void: ring(MATTE, Vector3(0, 0.2, 0.192), 0.045, 0.012, Vector3.BACK))
		_honey(Vector3(0.02, 0.16, 0.2), Vector3(0.03, 0.03, 0.225), 0.012)
		_bees(Transform3D(Basis.IDENTITY, Vector3(0, 0.2, 0.22)), 60, {"reach": 7.0}))
	box(BRASS, Vector3(0, 0.12, 0.515), Vector3(0.49, 0.13, 0.014))
	cut("THE MAYOR", Transform3D(Basis.IDENTITY, Vector3(0, 0.12, 0.5235)), Vector2(0.49, 0.13), 0.05, CUT)
	solid_round(UP * -0.1, 1.02, 0.42)
	solid_round(UP * 0.3, 0.86, 1.95)


## 10: a door for each bee. He did as many as "doors"; the others are marked.
func _museum_doors(how: Dictionary) -> void:
	var done := int(how.get("doors", 64))
	var size := Vector3(1.5, 1.42, 0.36)
	var foot := 0.36
	_legs(Vector2(0.68, 0.15), foot + 0.02, 0.07)
	board(BOARDS, Vector3(-0.8, foot, 0.02), Vector3(0.8, foot, 0.02), 0.44, 0.035, Vector3.BACK)
	for row in 6:
		for side: float in [-1.0, 1.0]:
			board(BOARDS, Vector3(-size.x / 2.0, foot + size.y * (row + 0.5) / 6.0, side * size.z / 2.0), Vector3(size.x / 2.0, foot + size.y * (row + 0.5) / 6.0, side * size.z / 2.0), size.y / 6.0 - 0.004, 0.024)
			box(BOARDS, Vector3(side * size.x / 2.0, foot + size.y * (row + 0.5) / 6.0, 0), Vector3(0.024, size.y / 6.0 - 0.004, size.z))
	gable_roof(BOARDS, size.x + 0.2, 0.2, foot + size.y - 0.01, foot + size.y + 0.17, 0.12, 2)
	for x: float in [-0.74, 0.74]:
		for turned: float in [-1.0, 1.0]:
			skin.face(BOARDS, PackedVector3Array([Vector3(x, foot + size.y - 0.02, -0.19), Vector3(x, foot + size.y - 0.02, 0.19), Vector3(x, foot + size.y + 0.15, 0)]), Vector3(turned, 0, 0), Vector3.BACK, Vector3.ZERO, HouseSkin.SEEN)
	var colors: Array[Color] = [RED, Color(0.16, 0.32, 0.48), Color(0.75, 0.55, 0.14), PATENT, Color(0.42, 0.22, 0.44), CREAM, Color(0.2, 0.46, 0.44), Color(0.7, 0.33, 0.12), Color(0.55, 0.55, 0.5)]
	var made := 0
	var z := size.z / 2.0 + 0.012
	var last := -1
	for row in 9:
		var y := foot + size.y - 0.14 - 0.148 * row
		var x := -size.x / 2.0 + 0.09 + rng.randf() * 0.03
		while x < size.x / 2.0 - 0.06:
			var wide := rng.randf_range(0.066, 0.092)
			var high := rng.randf_range(0.092, 0.118)
			var at := Vector3(x + wide / 2.0, y + off(0.007), z)
			var turned := Basis(Vector3.BACK, off(0.05))
			if made < done:
				var color := rng.randi() % colors.size()
				if color == last:
					color = (color + 1) % colors.size()
				last = color
				tint(Color(0.3, 0.22, 0.14), func() -> void: _slab(MATTE, at, turned, Vector3(wide + 0.018, high + 0.014, 0.012)))
				tint(colors[color], func() -> void: _slab(MATTE, at + Vector3(0, -0.002, 0.007), turned, Vector3(wide - 0.006, high - 0.006, 0.01)))
				tint(GOLD, func() -> void: _disc(SHINY, at + turned * Vector3(wide * 0.3, -0.005, 0.0135), 0.006, Vector3.BACK))
				_step(at + turned * Vector3(0, -high / 2.0 - 0.005, 0.014), wide)
				made += 1
			elif rng.randf() < 0.9:
				# In chalk, where the next go.
				tint(CHALK, func() -> void:
					for line: Array in [[Vector3(-wide / 2.0, -high / 2.0, 0), Vector3(-wide / 2.0, high / 2.0, 0)], [Vector3(-wide / 2.0, high / 2.0, 0), Vector3(wide / 2.0, high / 2.0, 0)], [Vector3(wide / 2.0, high / 2.0, 0), Vector3(wide / 2.0, -high / 2.0, 0)]]:
						pole(MATTE, PackedVector3Array([at + turned * line[0], at + turned * line[1]]), [0.0025, 0.0025], 4, false))
			x += wide + rng.randf_range(0.024, 0.045)
	# His ladder and his pot.
	for x: float in [0.5, 0.62]:
		stick(Vector3(x + 0.03, 0.0, 0.52), Vector3(x, 0.93, 0.215), 0.012, 0.01, TIMBER, 5, 0.3)
	for i in 8:
		var at := Vector3(0.575, 0.0, 0.52).lerp(Vector3(0.55, 0.93, 0.215), (i + 0.7) / 8.4)
		stick(at - Vector3(0.075, 0, 0), at + Vector3(0.075, 0, 0), 0.007, 0.007, TIMBER, 5, 0.3)
	tint(IRON_GREY, func() -> void: lathe(SHINY, Vector3(0.3, 0.0, 0.46), [Vector2(0.0, 0.0), Vector2(0.06, 0.0), Vector2(0.065, 0.12), Vector2(0.056, 0.12), Vector2(0.0, 0.1)] as Array[Vector2], 11))
	tint(colors[1], func() -> void: _disc(SHINY, Vector3(0.3, 0.108, 0.46), 0.054, UP), 0.0)
	solid(UP * (foot + size.y) / 2.0, Vector3(size.x + 0.05, foot + size.y + 0.2, size.z + 0.1))


const IRON_GREY := Color(0.3, 0.3, 0.3)


func _step(at: Vector3, wide: float) -> void:
	tint(Color(0.45, 0.35, 0.23), func() -> void: _slab(MATTE, at, Basis.IDENTITY, Vector3(wide + 0.01, 0.012, 0.03)))


## 11: with wings. It came down on its nose, and that is how it stands.
func _museum_flying(_how: Dictionary) -> void:
	_at_place(Transform3D(Basis(UP, 0.12) * Basis(Vector3.BACK, 0.13) * Basis(Vector3.RIGHT, 0.98), Vector3(0, 0.62, 0.05)), func() -> void:
		# Its nose is towards +Z, which now goes down.
		_at_place(Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0, 0, -0.6)), func() -> void:
			_boxed(Vector3.ZERO, Vector3(0.52, 1.1, 0.46), 4))
		for i in 2:
			ring(IRON, Vector3(0, 0, -0.3 + 0.55 * i), 0.36, 0.016, Vector3.BACK, 1.0, 5)
		tint(OLD_COPPER, func() -> void: lathe(SHINY, Vector3(0, 0, 0.48), [Vector2(0.33, 0.0), Vector2(0.3, 0.12), Vector2(0.17, 0.3), Vector2(0.0, 0.36)] as Array[Vector2], 14, Vector3.BACK))
		box(BOARDS, Vector3(0, 0, -0.61), Vector3(0.54, 0.48, 0.03))
		_hole(Vector3(0, -0.02, -0.63), 0.05, Vector3.FORWARD)
		# A tail, of a kite.
		for y: float in [-0.12, 0.12]:
			beam(Vector3(0, y, -0.4), Vector3(0, y * 0.4, -1.55), 0.045, 0.04)
		_wing(Vector3(0, 0.02, -1.3), Vector3(0, 0.62, -0.18), 0.42, 4, false, Vector3.RIGHT)
		for side: float in [-1.0, 1.0]:
			_wing(Vector3(0, 0.02, -1.38), Vector3(side * 0.62, 0.05, -0.14), 0.36, 4, false, Vector3.UP)
		# One wing is as he drew it.
		_wing(Vector3(0.24, 0.1, 0.12), Vector3(1.6, 0.42, -0.28), 0.92, 7, false, Vector3.UP)
		_wing(Vector3(-0.24, 0.1, 0.12), Vector3(-1.38, 0.2, -0.5), 0.92, 7, true, Vector3.UP)
		# Wires to the ends of the wings, and pedals, for want of bees that wished to help.
		for one: Array in [[Vector3(0.2, -0.22, 0.1), Vector3(1.4, 0.36, -0.1)], [Vector3(-0.2, -0.22, 0.1), Vector3(-0.75, 0.16, -0.06)]]:
			rope(one[0], one[1], 0.006, 0.0)
		_wheel_at(Vector3(0.31, -0.1, 0.18), 0.14, 0.03, Basis(UP, PI / 2.0), 6, BRASS))
	# The earth that it threw up, and a splinter or two.
	heap(SOIL, Vector3(0, -0.08, 0.36), [Vector2(0.62, 0.0), Vector2(0.5, 0.12), Vector2(0.36, 0.22), Vector2(0.24, 0.17), Vector2(0.0, 0.14)] as Array[Vector2], 0.4, 16, Vector3(1, 1, 0.85))
	for i in 6:
		var at := Vector3(off(1.1), 0.015, 0.4 + off(0.7))
		var turn := rng.randf() * TAU
		stick(at, at + Vector3(cos(turn), 0.05, sin(turn)) * rng.randf_range(0.2, 0.5), 0.011, 0.006, TIMBER, 5)
	solid(Vector3(0, 0.7, 0.0), Vector3(0.75, 1.7, 1.1))
	solid(Vector3(0.95, 0.85, 0.0), Vector3(1.2, 0.8, 0.5))
	solid(Vector3(-0.8, 0.6, 0.0), Vector3(0.9, 0.9, 0.5))


## A wing of canvas on ribs, from its root to its tip, so [param deep] at the root; [param across] is what lies over it. [param is_broken]: it hangs from halfway, and is torn.
func _wing(root: Vector3, reach: Vector3, deep: float, ribs: int, is_broken: bool, across: Vector3) -> void:
	var ahead := Vector3.BACK
	var up := reach.cross(ahead).normalized()
	if up.dot(across) < 0.0:
		up = -up
	var where := func(t: float) -> Vector3:
		var at := root + reach * t + up * 0.16 * sin(t * PI * 0.8) * reach.length() * 0.4
		return at + (Vector3(-0.1, -0.75, -0.25) * (t - 0.5) * reach.length() if is_broken and t > 0.5 else Vector3.ZERO)
	var wide := func(t: float) -> float: return deep * (1.0 - 0.62 * t * t)
	var spar := PackedVector3Array()
	for i in 7:
		spar.append(where.call(i / 6.0))
	pole(TIMBER, spar, [0.028, 0.012], 6)
	for i in ribs:
		var t := (i + 0.15) / (ribs - 0.8)
		var a: Vector3 = where.call(minf(t, 1.0))
		var long: float = wide.call(minf(t, 1.0))
		pole(TIMBER, PackedVector3Array([a + ahead * 0.02, a - ahead * long * 0.5 + up * 0.05 * long, a - ahead * long * 1.02]), [0.013, 0.009, 0.006], 5)
	var color := Color(0.78, 0.7, 0.53)
	for piece in ribs - 1 if is_broken else 1:
		# Torn: each piece between two ribs for itself, and one is gone.
		if is_broken and piece == ribs - 3:
			continue
		var from := 0.0 if not is_broken else (piece + 0.15) / (ribs - 0.8)
		var to := 1.0 if not is_broken else (piece + 1.15) / (ribs - 0.8)
		cloth(func(u: float, v: float) -> Vector4:
			var t := minf(lerpf(from, to, u), 1.0)
			var long: float = wide.call(t)
			var scallop := 1.0 - 0.1 * absf(sin(t * PI * (ribs - 0.8))) - (0.3 * u * v if is_broken and piece == ribs - 4 else 0.0)
			var at: Vector3 = where.call(t) + ahead * 0.015 - ahead * long * v * scallop + up * (0.05 * long * sin(v * PI) + 0.017)
			return Vector4(at.x, at.y, at.z, 0.012 * v), 14 if not is_broken else 4, 5, color.darkened(0.05 * piece))


## 12: it turns with the sun. Its wheels go round, its face looks at the light, and its bees come home to where the door was.
func _museum_clockwork(_how: Dictionary) -> void:
	# A drum of stone with a rail on it.
	for i in 9:
		var turn := TAU * i / 9.0 + off(0.04)
		lump(STONE, Vector3(cos(turn) * 0.44, 0.05, sin(turn) * 0.44), Vector3(0.38 + off(0.03), 0.62, 0.34), 0.06, 0.014, Basis(UP, -turn + PI / 2.0))
	lathe(BRASS, UP * 0.36, [Vector2(0.0, 0.0), Vector2(0.5, 0.0), Vector2(0.52, 0.02), Vector2(0.5, 0.05), Vector2(0.0, 0.05)] as Array[Vector2], 24)
	for i in 24:
		var turn := TAU * i / 24.0
		skin.box(BRASS, Vector3(cos(turn) * 0.525, 0.385, sin(turn) * 0.525), Basis(UP, -turn), Vector3(0.045, 0.04, 0.05), HouseSkin.SEEN)
	var body: Variant = _another()
	body._sun_hive_body()
	var parts := [{"name": "Body", "at": Transform3D(Basis.IDENTITY, UP * 0.42), "stuff": body}]
	for one: Array in SUN_HIVE_WHEELS:
		var wheel: Variant = _another()
		wheel._cog(one[2], one[3], one[4])
		parts.append({"name": one[0], "at": Transform3D(Basis(UP, one[5]), one[1]), "stuff": wheel, "of": "Body"})
	# They leave by the front, and wait at the back.
	parts.append({"name": "Bees", "at": Transform3D(Basis.IDENTITY, Vector3(0, 0.43, 0.47)), "script": BEES, "set": {"count": 44, "home": Vector3(0, 0.15, -1.05)}, "of": "Body"})
	moves.append({"script": SUN_HIVE, "at": Transform3D.IDENTITY, "set": {}, "parts": parts})
	solid_round(UP * -0.1, 1.15, 0.6)
	solid_round(UP * 0.4, 0.95, 1.2)


## Of the clockwork hive its wheels: the name, where, how large, how thick, how many teeth, and which way they look (round Y).
const SUN_HIVE_WHEELS := [["Wheel0", Vector3(0.4, 0.42, 0.06), 0.2, 0.035, 14, PI / 2.0], ["Wheel1", Vector3(0.41, 0.66, -0.13), 0.115, 0.035, 8, PI / 2.0], ["Wheel2", Vector3(-0.4, 0.5, 0.0), 0.24, 0.035, 17, -PI / 2.0], ["Key", Vector3(0.0, 0.5, -0.5), 0.0, 0.0, 0, PI]]


func _sun_hive_body() -> void:
	_staves(UP * 0.0, 0.92, 0.82, UP, 0.12, PAINT, true, 0.95)
	# A roof of copper with a ball on it.
	tint(Color(0.36, 0.5, 0.42), func() -> void: lathe(SHINY, UP * 0.88, [Vector2(0.44, 0.0), Vector2(0.47, 0.02), Vector2(0.4, 0.1), Vector2(0.2, 0.2), Vector2(0.06, 0.3), Vector2(0.03, 0.4), Vector2(0.0, 0.41)] as Array[Vector2], 20))
	lathe(BRASS, UP * 1.26, [Vector2(0.0, 0.0), Vector2(0.045, 0.02), Vector2(0.06, 0.06), Vector2(0.045, 0.1), Vector2(0.0, 0.12)] as Array[Vector2], 10)
	# The face of a sun, with rays of brass; its mouth is the door.
	var at := Vector3(0, 0.5, 0.405)
	for i in 15:
		var turn := TAU * i / 15.0 + off(0.03)
		var way := Vector3(cos(turn), sin(turn), 0.0)
		var long := 0.36 if i % 2 else 0.29
		var side := way.cross(Vector3.BACK) * 0.05
		for turned: float in [-1.0, 1.0]:
			skin.face(BRASS, PackedVector3Array([at + way * 0.17 - side + Vector3(0, 0, 0.0), at + way * 0.17 + side, at + way * long + Vector3(0, 0, 0.045)]), Vector3(0, 0, turned), Vector3.RIGHT, Vector3.ZERO, HouseSkin.SEEN)
	lathe(BRASS, at - Vector3(0, 0, 0.03), [Vector2(0.2, 0.0), Vector2(0.205, 0.02), Vector2(0.17, 0.05), Vector2(0.09, 0.07), Vector2(0.0, 0.075)] as Array[Vector2], 20, Vector3.BACK)
	for x: float in [-1.0, 1.0]:
		_hole(at + Vector3(x * 0.07, 0.05, 0.035), 0.02)
		pole(BRASS, PackedVector3Array([at + Vector3(x * 0.035, 0.085, 0.045), at + Vector3(x * 0.08, 0.1, 0.035), at + Vector3(x * 0.115, 0.08, 0.022)]), [0.007, 0.009, 0.004], 5)
	_hole(at + Vector3(0, -0.075, 0.032), 0.042)
	tint(HONEY, func() -> void: ring(SHINY, at + Vector3(0, -0.075, 0.035), 0.046, 0.009, Vector3.BACK))
	# What the wheels sit on, and the pipe for the key.
	for one: Array in SUN_HIVE_WHEELS:
		if one[3] > 0.0:
			var side := signf((one[1] as Vector3).x)
			pole(IRON, PackedVector3Array([(one[1] as Vector3) - Vector3(side * 0.12, 0, 0), (one[1] as Vector3) + Vector3(side * 0.05, 0, 0)]), [0.02, 0.02], 7)
	pole(BRASS, PackedVector3Array([Vector3(0, 0.5, -0.34), Vector3(0, 0.5, -0.46)]), [0.045, 0.035], 9)


## A wheel with teeth, that looks along Z; without any it is the key that one winds it up with.
func _cog(radius: float, thick: float, teeth: int) -> void:
	if teeth == 0:
		pole(BRASS, PackedVector3Array([Vector3(0, 0, -0.06), Vector3(0, 0, 0.12)]), [0.018, 0.018], 7)
		for x: float in [-1.0, 1.0]:
			ring(BRASS, Vector3(x * 0.085, 0, 0.14), 0.072, 0.017, Vector3.BACK, 1.0, 6)
		return
	ring(BRASS, Vector3.ZERO, radius * 0.82, radius * 0.1, Vector3.BACK, 1.0, 6)
	for i in teeth:
		var turn := TAU * i / teeth
		skin.box(BRASS, Vector3(cos(turn), sin(turn), 0) * radius * 0.94, Basis(Vector3.BACK, turn), Vector3(radius * 0.16, TAU * radius / teeth * 0.45, thick), HouseSkin.SEEN)
	for i in 4:
		var way := Vector3(cos(PI * i / 2.0 + 0.3), sin(PI * i / 2.0 + 0.3), 0)
		pole(BRASS, PackedVector3Array([Vector3.ZERO, way * radius * 0.8]), [radius * 0.09, radius * 0.06], 5)
	lathe(BRASS, Vector3(0, 0, -thick), [Vector2(radius * 0.2, 0.0), Vector2(radius * 0.22, thick), Vector2(radius * 0.16, thick * 2.0), Vector2(0.0, thick * 2.1)] as Array[Vector2], 9, Vector3.BACK)


## 13: nobody has seen it yet but the bees. The crate that it came in stands beside it.
func _museum_invisible(_how: Dictionary) -> void:
	for i in 5:
		var turn := TAU * i / 5.0 + 0.3
		lump(STONE, Vector3(cos(turn) * 0.24, 0.12, sin(turn) * 0.22), Vector3(0.36, 0.72, 0.33), 0.07, 0.02, Basis(UP, -turn))
	lump(STONE, UP * 0.53, Vector3(0.98, 0.13, 0.88), 0.045, 0.01, Basis(UP, 0.08))
	# A cushion, so that it doesn't get scratched.
	tint(Color(0.42, 0.08, 0.12), func() -> void:
		heap(MATTE, UP * 0.575, [Vector2(0.4, 0.0), Vector2(0.43, 0.045), Vector2(0.4, 0.085), Vector2(0.26, 0.07), Vector2(0.0, 0.05)] as Array[Vector2], 0.12, 14, Vector3(1.0, 1.0, 0.88)))
	tint(GOLD, func() -> void:
		for one: Vector2 in [Vector2(-0.29, 0.26), Vector2(0.3, 0.25), Vector2(0.28, -0.27), Vector2(-0.3, -0.25)]:
			pole(MATTE, PackedVector3Array([Vector3(one.x, 0.62, one.y), Vector3(one.x * 1.35, 0.6, one.y * 1.35), Vector3(one.x * 1.42, 0.5, one.y * 1.42)]), [0.018, 0.02, 0.028], 6))
	_at_place(Transform3D(Basis(UP, -0.42), Vector3(1.12, 0, 0.12)), func() -> void:
		var size := Vector3(0.78, 0.7, 0.7)
		for side: float in [-1.0, 1.0]:
			for row in 3:
				box(BOARDS, Vector3(0, size.y * (row + 0.5) / 3.0, side * size.z / 2.0), Vector3(size.x, size.y / 3.0 - 0.012, 0.02), Basis.IDENTITY, 0)
				box(BOARDS, Vector3(side * size.x / 2.0, size.y * (row + 0.5) / 3.0, 0), Vector3(0.02, size.y / 3.0 - 0.012, size.z))
			for x: float in [-1.0, 1.0]:
				box(TIMBER, Vector3(x * (size.x / 2.0 - 0.04), size.y / 2.0, side * (size.z / 2.0 + 0.018)), Vector3(0.06, size.y, 0.02))
		heap(STRAW, UP * 0.4, [Vector2(0.44, 0.0), Vector2(0.3, 0.1), Vector2(0.2, 0.05), Vector2(0.0, 0.0)] as Array[Vector2], 0.3, 12, Vector3(0.8, 1, 0.75))
		tuft(STRAW, Vector3(0.1, 0.48, 0.1), Vector3(0.2, 1, 0.3), 0.32, 14, 0.18)
		# Its lid leans against it.
		for i in 3:
			board(BOARDS, Vector3(-0.27 + 0.25 * i, -0.02, 0.62), Vector3(-0.26 + 0.25 * i, 0.72, 0.4), 0.235, 0.02, Vector3.RIGHT, true)
		say("FRAGILE", Transform3D(Basis(Vector3.RIGHT, -0.289), Vector3(-0.01, 0.47, 0.489)), Vector2(0.72, 0.24), 0.085, "brush", "paint", RED)
		say("1 INVISIBLE\nHIVE", Transform3D(Basis(Vector3.RIGHT, -0.289), Vector3(-0.01, 0.27, 0.549)), Vector2(0.72, 0.24), 0.06, "brush", "paint", CUT)
		solid(Vector3(0, 0.3, 0.06), Vector3(0.82, 0.85, 0.95)))
	solid(UP * 0.25, Vector3(0.95, 0.9, 0.86))
	_bees(Transform3D(Basis.IDENTITY, Vector3(0, 0.92, 0.2)), 44)


## 14: for bees three times as large. It has been mended, from the outside.
func _museum_giant(_how: Dictionary) -> void:
	var wide := 1.72
	var foot := 0.5
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			lump(STONE, Vector3(x * 0.68, 0.05, z * 0.62), Vector3(0.42, 0.8, 0.42), 0.09, 0.03, Basis(UP, off(0.3)))
	for i in 5:
		board(BOARDS, Vector3(-1.0, foot - 0.02, -0.76 + 0.42 * i), Vector3(1.0, foot - 0.02, -0.76 + 0.42 * i + off(0.02)), 0.41, 0.07, Vector3.BACK)
	var y := foot + 0.02
	for i in 3:
		var high: float = [0.66, 0.62, 0.5][i]
		var turned := Basis(UP, [0.0, 0.04, -0.05][i])
		_boxed(UP * y, Vector3(wide, high, 1.5), 2, PAINT, turned)
		for side: float in [-1.0, 1.0]:
			box(TIMBER, turned * Vector3(side * (wide / 2.0 + 0.05), 0, 0) + UP * (y + high * 0.6), Vector3(0.09, 0.1, 0.62), turned)
		y += high + 0.004
	for i in 5:
		board(BOARDS, Vector3(-1.0, y + 0.05 + off(0.01), -0.78 + 0.4 * i), Vector3(1.02, y + 0.03 + off(0.01), -0.78 + 0.4 * i + off(0.03)), 0.39, 0.05, Vector3.BACK)
	# So that the lid stays on.
	for one: Array in [[Vector3(-0.5, y + 0.22, 0.1), Vector3(0.5, 0.36, 0.44)], [Vector3(0.42, y + 0.2, -0.2), Vector3(0.56, 0.32, 0.4)], [Vector3(0.12, y + 0.17, 0.42), Vector3(0.36, 0.26, 0.3)]]:
		lump(STONE, one[0], one[1], 0.1, 0.04, Basis(UP, off(0.8)))
	for x: float in [-0.62, 0.58]:
		for z: float in [-0.99, 0.97]:
			rope(Vector3(x, foot - 0.1, z * 0.96), Vector3(x + 0.03, y + 0.09, z), 0.024, 0.0)
		rope(Vector3(x + 0.03, y + 0.09, -0.99), Vector3(x + 0.03, y + 0.09, 0.97), 0.024, 0.0)
		rope(Vector3(x, foot - 0.1, -0.95), Vector3(x, foot - 0.1, 0.93), 0.024, 0.0)
	# The door. It has been gnawed at, from inside.
	var front := 0.772
	var at := Vector3(-0.05, foot + 0.42, front)
	_hole(at, 0.25)
	for i in 17:
		var turn := TAU * i / 17.0 + off(0.12)
		var way := Vector3(cos(turn), sin(turn), 0)
		tint(Color(0.68, 0.53, 0.34), func() -> void: skin.box(MATTE, at + way * 0.255 + Vector3(0, 0, 0.012), Basis(Vector3.BACK, turn + off(0.3)), Vector3(rng.randf_range(0.05, 0.13), 0.07, 0.03), HouseSkin.SEEN), 0.3)
	box(BOARDS, Vector3(-0.05, foot + 0.03, front + 0.3), Vector3(1.05, 0.06, 0.62), Basis(Vector3.RIGHT, 0.1))
	for x: float in [-0.4, 0.3]:
		stick(Vector3(x, foot - 0.02, front + 0.5), Vector3(x, 0.1, front - 0.1), 0.04, 0.035, TIMBER, 6)
	# What split has been nailed shut, with new wood, more than was needed.
	for one: Array in [[Vector3(0.5, foot + 1.12, 0.79), 0.86, 0.36], [Vector3(0.46, foot + 0.98, 0.815), 0.8, -0.3], [Vector3(-0.42, foot + 1.2, 0.79), 0.7, 1.2], [Vector3(-0.3, foot + 1.48, 0.79), 0.9, 0.05]]:
		var way := Vector3(cos(one[2]), sin(one[2]), 0) * float(one[1]) / 2.0
		tint(Color(0.66, 0.5, 0.31), func() -> void: board(MATTE, one[0] - way, one[0] + way, 0.15, 0.028, Vector3(-way.y, way.x, 0)), 0.2)
		for end: float in [-0.85, 0.85]:
			lathe(IRON, one[0] + way * end + Vector3(0, 0, 0.012), [Vector2(0.017, 0.0), Vector2(0.0, 0.012)] as Array[Vector2], 6, Vector3.BACK)
	# It doesn't always go out by the door.
	tint(Color(0.68, 0.53, 0.34), func() -> void:
		for i in 4:
			var x := 0.3 + 0.075 * i
			board(MATTE, Vector3(x, foot + 0.78 - 0.05 * absf(i - 1.5), 0.79), Vector3(x + 0.05, foot + 0.2 + 0.06 * absf(i - 1.5), 0.79), 0.024, 0.02, Vector3.RIGHT))
	# Where the label stood first.
	beam(Vector3(0.86, -0.3, 1.35), Vector3(0.9, 0.22, 1.37), 0.065, 0.055)
	tuft(STRAW, Vector3(0.9, 0.2, 1.37), UP, 0.09, 6, 0.03)
	var feelers := []
	for side in 2:
		var one: Variant = _another()
		one._feeler(1.0 if side == 0 else -1.0)
		feelers.append({"name": "Feeler%d" % side, "at": Transform3D.IDENTITY, "stuff": one})
	moves.append({"script": HIVE_GUEST, "at": Transform3D(Basis.IDENTITY, at), "set": {}, "parts": feelers})
	solid(UP * (y / 2.0), Vector3(1.95, y + 0.6, 1.75))
	solid(Vector3(-0.05, 0.3, 1.1), Vector3(1.05, 0.7, 0.62))


## Of whatever lives there: out along +Z, to one side.
func _feeler(side: float) -> void:
	tint(Color(0.07, 0.045, 0.035), func() -> void:
		var path := PackedVector3Array([Vector3(side * 0.09, -0.05, -0.2), Vector3(side * 0.12, 0.03, 0.12), Vector3(side * 0.18, 0.16, 0.36), Vector3(side * 0.2, 0.12, 0.6), Vector3(side * 0.24, -0.02, 0.78)])
		pole(SHINY, path, [0.034, 0.03, 0.034, 0.022, 0.026], 8)
		for i in range(1, 4):
			lump(SHINY, path[i], Vector3.ONE * 0.072, 0.03, 0.004)
		for i in 9:
			var at := path[3].lerp(path[4], i / 8.0) if i > 3 else path[2].lerp(path[3], i / 4.0)
			stick(at, at + Vector3(side * 0.05, off(0.05) + 0.03, off(0.02)), 0.004, 0.0015, SHINY, 4), 0.15)


## 15: nothing gets in, said the inventor, who had thought of all sides but one.
func _museum_fortress(_how: Dictionary) -> void:
	var grey := Color(0.4, 0.39, 0.36)
	# A ditch with a rim of stones.
	for i in 17:
		var turn := TAU * i / 17.0 + off(0.06)
		if absf(angle_difference(turn, PI / 2.0)) < 0.2:
			continue
		var away := 1.08 + 0.05 * sin(turn * 3.0)
		lump(STONE, Vector3(cos(turn) * away, 0.02, sin(turn) * away), Vector3(rng.randf_range(0.28, 0.4), 0.26 + off(0.04), 0.2), 0.06, 0.02, Basis(UP, -turn + PI / 2.0 + off(0.1)))
	var on := skin.surface(WATER)
	var first := on.vertices.size()
	_corner(on, UP * 0.05, UP, Vector2.ZERO, Vector2(0, 0.5), Color.WHITE)
	for i in 18:
		var turn := TAU * i / 18.0
		_corner(on, Vector3(cos(turn) * 1.02, 0.05, sin(turn) * 1.02), UP, Vector2(cos(turn), sin(turn)), Vector2(0, 0.5), Color.WHITE)
	for i in 18:
		on.indices.append_array([first, first + 1 + i, first + 1 + (i + 1) % 18])
	heap(STONE, UP * -0.1, [Vector2(0.8, 0.0), Vector2(0.72, 0.2), Vector2(0.66, 0.3), Vector2(0.0, 0.32)] as Array[Vector2], 0.12, 16)
	tint(grey, func() -> void:
		# Walls of boards, that he painted as if they were stone.
		var y := 0.2
		for side in 4:
			var way := Basis(UP, side * PI / 2.0 + 0.03)
			for row in 4:
				box(MATTE, way * Vector3(0, 0, 0.4) + UP * (y + 0.085 + 0.17 * row), Vector3(0.8, 0.166, 0.04), way, 0)
			for i in 4:
				if not (side == 2 and i == 1):
					box(MATTE, way * Vector3(-0.27 + 0.18 * i, 0, 0.4) + UP * (y + 0.74 + off(0.008)), Vector3(0.1, 0.13, 0.05), way)
		var towers := [[Vector3(-0.42, 0, 0.42), 1.16], [Vector3(0.42, 0, 0.42), 1.1], [Vector3(-0.42, 0, -0.42), 1.22], [Vector3(0.42, 0, -0.42), 0.72]]
		for i in 4:
			var foot: Vector3 = towers[i][0] + UP * 0.15
			var high: float = towers[i][1]
			if i == 3:
				# One the bear sat on.
				lathe(MATTE, foot, [Vector2(0.17, 0.0), Vector2(0.155, 0.2), Vector2(0.15, high * 0.7), Vector2(0.12, high * 0.72), Vector2(0.0, high * 0.6)] as Array[Vector2], 12, Vector3(0.1, 1, -0.06).normalized())
				for k in 7:
					box(MATTE, foot + Vector3(cos(k * 0.9) * 0.14, high * 0.72 + off(0.04), sin(k * 0.9) * 0.14), Vector3(0.09, rng.randf_range(0.1, 0.28), 0.03), Basis(UP, -k * 0.9 + PI / 2.0) * Basis(Vector3.RIGHT, off(0.4)))
				continue
			lathe(MATTE, foot, [Vector2(0.17, 0.0), Vector2(0.155, 0.2), Vector2(0.15, high - 0.14), Vector2(0.19, high - 0.06), Vector2(0.19, high), Vector2(0.15, high), Vector2(0.0, high - 0.03)] as Array[Vector2], 14)
			for k in 6:
				var turn := TAU * k / 6.0 + 0.2 * i
				box(MATTE, foot + Vector3(cos(turn) * 0.17, high + 0.04, sin(turn) * 0.17), Vector3(0.08, 0.1, 0.035), Basis(UP, -turn + PI / 2.0)), 0.22)
	# The stones that he drew on it.
	tint(grey * 0.55, func() -> void:
		for i in 22:
			var at := Vector3(off(0.26), 0.3 + rng.randf() * 0.52, 0.4225)
			if Rect2(-0.16, 0.0, 0.32, 0.5).has_point(Vector2(at.x, at.y - 0.12)):
				continue
			for line: Vector3 in [Vector3(0.05, 0, 0), Vector3(0, 0.026, 0)]:
				pole(MATTE, PackedVector3Array([at - line, at + line]), [0.003, 0.003], 4, false))
	# The gate, with a grating and a bridge that is let down on two chains.
	_hole(Vector3(0, 0.36, 0.425), 0.105)
	_hole(Vector3(0, 0.27, 0.425), 0.105)
	for x: float in [-0.07, 0.0, 0.07]:
		pole(IRON, PackedVector3Array([Vector3(x, 0.36, 0.445), Vector3(x, 0.52, 0.445)]), [0.008, 0.008], 5)
	pole(IRON, PackedVector3Array([Vector3(-0.1, 0.42, 0.445), Vector3(0.1, 0.42, 0.445)]), [0.008, 0.008], 5)
	for i in 3:
		board(BOARDS, Vector3(-0.1 + 0.1 * i, 0.2, 0.42), Vector3(-0.1 + 0.1 * i, 0.15, 1.2), 0.095, 0.022, Vector3.RIGHT)
	for x: float in [-0.14, 0.14]:
		rope(Vector3(x, 0.55, 0.43), Vector3(x, 0.17, 1.02), 0.008, 0.03)
	# The roof of the keep: it was whole.
	for side: float in [-1.0, 1.0]:
		for i in 4:
			if side > 0.0 and i in [1, 2]:
				continue
			box(BOARDS, Vector3(-0.29 + 0.195 * i, 1.06, side * 0.17), Vector3(0.19, 0.022, 0.46), Basis(Vector3.RIGHT, side * 0.72))
	for i in 2:
		box(BOARDS, Vector3(-0.1 + 0.19 * i, 0.94, 0.12 + 0.05 * i), Vector3(0.18, 0.022, 0.34), Basis(Vector3.RIGHT, 1.3 + 0.2 * i) * Basis(UP, off(0.3)))
	dark(Vector3(0, 0.72, 0.0), Vector3(0.7, 0.4, 0.7))
	for x: float in [-0.36, 0.36]:
		for turned: float in [-1.0, 1.0]:
			skin.face(BOARDS, PackedVector3Array([Vector3(x, 0.88, -0.34), Vector3(x, 0.88, 0.34), Vector3(x, 1.19, 0)]), Vector3(turned, 0, 0), Vector3.BACK, Vector3.ZERO, HouseSkin.SEEN)
	pole(TIMBER, PackedVector3Array([Vector3(-0.38, 1.21, 0), Vector3(0.38, 1.2, 0.01)]), [0.03, 0.028], 6)
	# Four claws, from the top down.
	tint(Color(0.74, 0.6, 0.4), func() -> void:
		for i in 4:
			var x := 0.13 + 0.045 * i
			board(MATTE, Vector3(x + 0.03, 0.86 - 0.02 * absf(i - 1.5), 0.424), Vector3(x - 0.02, 0.5 + 0.05 * absf(i - 1.3), 0.424), 0.019, 0.012, Vector3.RIGHT))
	# A flag, that he didn't have the heart to take down.
	stick(Vector3(-0.42, 1.25, -0.42), Vector3(-0.41, 1.95, -0.42), 0.012, 0.01, TIMBER, 5)
	cloth(func(u: float, v: float) -> Vector4: return Vector4(-0.41 + 0.36 * u, 1.92 - 0.2 * v * (1.0 - 0.35 * u) - 0.06 * u + 0.012 * sin(u * 7.0), -0.42 + 0.03 * sin(u * 6.0), 0.05 * u), 7, 3, RED)
	solid_round(UP * -0.1, 2.3, 0.3)
	solid(UP * 0.7, Vector3(1.12, 1.4, 1.12))


## 16: honey without bees. Flowers go in at the top; what comes out is in the jar.
func _museum_machine(_how: Dictionary) -> void:
	_legs(Vector2(0.5, 0.3), 0.55, 0.075)
	board(BOARDS, Vector3(-0.85, 0.55, -0.14), Vector3(0.86, 0.55, -0.14), 0.36, 0.045, Vector3.BACK)
	board(BOARDS, Vector3(-0.86, 0.55, 0.22), Vector3(0.84, 0.55, 0.22), 0.35, 0.045, Vector3.BACK)
	# The kettle, with bands and rivets.
	var copper := func(makes: Callable) -> void: tint(OLD_COPPER, makes)
	copper.call(func() -> void:
		lathe(SHINY, Vector3(-0.32, 0.56, 0.0), [Vector2(0.0, 0.0), Vector2(0.26, 0.0), Vector2(0.33, 0.08), Vector2(0.345, 0.3), Vector2(0.32, 0.52), Vector2(0.2, 0.66), Vector2(0.1, 0.7), Vector2(0.09, 0.8), Vector2(0.0, 0.8)] as Array[Vector2], 20))
	for y: float in [0.64, 1.02]:
		_hoop(Vector3(-0.32, y, 0), 0.345, 0.045, UP, BRASS)
	for i in 14:
		var turn := TAU * i / 14.0
		lathe(BRASS, Vector3(-0.32 + cos(turn) * 0.347, 0.83, sin(turn) * 0.347), [Vector2(0.014, 0.0), Vector2(0.0, 0.012)] as Array[Vector2], 5, Vector3(cos(turn), 0, sin(turn)))
	# The funnel for the flowers, and the crank that chops them.
	copper.call(func() -> void: lathe(SHINY, Vector3(-0.32, 1.32, 0), [Vector2(0.07, 0.0), Vector2(0.08, 0.12), Vector2(0.3, 0.4), Vector2(0.32, 0.41), Vector2(0.29, 0.4), Vector2(0.06, 0.14)] as Array[Vector2], 18))
	heap(HAY, Vector3(-0.32, 1.58, 0), [Vector2(0.23, 0.0), Vector2(0.2, 0.1), Vector2(0.09, 0.17), Vector2(0.0, 0.18)] as Array[Vector2], 0.25, 12)
	for i in 16:
		var at := Vector3(-0.32 + off(0.12), 1.68, off(0.12))
		var top := at + Vector3(off(0.12), rng.randf_range(0.06, 0.18), off(0.12))
		stick(at - UP * 0.08, top + UP * 0.012, 0.005, 0.004, TIMBER, 4)
		tint([Color(0.6, 0.5, 0.2), Color(0.5, 0.3, 0.42), Color(0.66, 0.6, 0.48)][i % 3], func() -> void: lump(MATTE, top, Vector3(0.05, 0.035, 0.05), 0.015, 0.006), 0.3)
	_at_place(Transform3D(Basis(UP, -PI / 2.0), Vector3(-0.7, 1.12, 0.02)), func() -> void: _cog(0.24, 0.04, 18))
	pole(IRON, PackedVector3Array([Vector3(-0.78, 1.12, 0.02), Vector3(-0.5, 1.12, 0.02)]), [0.022, 0.022], 7)
	pole(IRON, PackedVector3Array([Vector3(-0.77, 1.12, 0.02), Vector3(-0.79, 1.34, 0.12)]), [0.015, 0.015], 6)
	pole(TIMBER, PackedVector3Array([Vector3(-0.77, 1.34, 0.12), Vector3(-0.93, 1.34, 0.12)]), [0.022, 0.026], 7)
	# The pipe goes round as often as it can before it comes to the tap.
	copper.call(func() -> void:
		var path := PackedVector3Array([Vector3(-0.25, 1.1, 0.12), Vector3(-0.05, 1.3, 0.12), Vector3(0.14, 1.42, 0.08)])
		for i in 34:
			var turn := i * TAU / 10.0
			path.append(Vector3(0.38 + cos(turn + PI) * 0.19, 1.42 - 0.0165 * i, sin(turn + PI) * -0.19))
		path.append_array(PackedVector3Array([Vector3(0.36, 0.82, 0.2), Vector3(0.38, 0.8, 0.34)]))
		pole(SHINY, path, [0.032, 0.032], 7))
	for x: float in [-0.13, 0.13]:
		beam(Vector3(0.38 + x, 0.56, 0), Vector3(0.38 + x, 1.5, 0), 0.03, 0.03)
	beam(Vector3(0.2, 1.5, 0), Vector3(0.56, 1.5, 0), 0.03, 0.03, UP)
	pole(BRASS, PackedVector3Array([Vector3(0.38, 0.81, 0.31), Vector3(0.38, 0.8, 0.44), Vector3(0.38, 0.74, 0.46)]), [0.034, 0.03, 0.026], 8)
	box(BRASS, Vector3(0.38, 0.87, 0.36), Vector3(0.13, 0.022, 0.024), Basis(UP, 0.4))
	pole(BRASS, PackedVector3Array([Vector3(0.38, 0.82, 0.36), Vector3(0.38, 0.88, 0.36)]), [0.011, 0.011], 6)
	# What comes out.
	var brown := Color(0.24, 0.16, 0.0)
	_at_place(Transform3D(Basis.IDENTITY, Vector3(0.38, 0.0, 0.62)), func() -> void:
		_stump({"high": 0.36, "wide": 0.36})
		tint(Color(0.45, 0.5, 0.42), func() -> void: lathe(SHINY, UP * 0.36, [Vector2(0.0, 0.0), Vector2(0.085, 0.0), Vector2(0.09, 0.03), Vector2(0.09, 0.13), Vector2(0.075, 0.15), Vector2(0.082, 0.17), Vector2(0.07, 0.17), Vector2(0.07, 0.14)] as Array[Vector2], 13))
		tint(brown, func() -> void: _disc(SHINY, UP * 0.515, 0.074, UP), 0.0))
	tint(brown, func() -> void:
		pole(SHINY, PackedVector3Array([Vector3(0.38, 0.75, 0.46), Vector3(0.38, 0.66, 0.5), Vector3(0.38, 0.52, 0.56)]), [0.011, 0.006, 0.009], 5)
		_honey(Vector3(0.44, 0.53, 0.68), Vector3(0.47, 0.37, 0.72), 0.013)
		heap(SHINY, Vector3(0.4, 0.3, 0.66), [Vector2(0.17, 0.05), Vector2(0.12, 0.075), Vector2(0.0, 0.08)] as Array[Vector2], 0.4, 11), 0.0)
	_pool(Vector3(0.5, 0.0, 0.76), 0.22, brown)
	# What came out before, with the years on it.
	for i in 5:
		var at := Vector3(0.68 + 0.13 * (i % 2) + off(0.012), 0.575, -0.22 + 0.13 * i)
		tint(brown.lerp(Color(0.24, 0.2, 0.05), i / 5.0), func() -> void: lathe(SHINY, at, [Vector2(0.05, 0.0), Vector2(0.054, 0.1), Vector2(0.04, 0.12), Vector2(0.04, 0.13)] as Array[Vector2], 9))
		tint(CREAM, func() -> void:
			lathe(MATTE, at + UP * 0.12, [Vector2(0.05, 0.0), Vector2(0.046, 0.02), Vector2(0.0, 0.025)] as Array[Vector2], 9)
			box(MATTE, at + Vector3(0, 0.055, 0.053), Vector3(0.06, 0.04, 0.004)))
	# A gauge, that has always said the same.
	lathe(BRASS, Vector3(-0.3, 0.93, 0.335), [Vector2(0.075, 0.0), Vector2(0.08, 0.03), Vector2(0.066, 0.035)] as Array[Vector2], 14, Vector3.BACK)
	tint(CREAM, func() -> void: _disc(MATTE, Vector3(-0.3, 0.93, 0.366), 0.068, Vector3.BACK))
	tint(RED, func() -> void: board(MATTE, Vector3(-0.285, 0.92, 0.369), Vector3(-0.345, 0.955, 0.369), 0.009, 0.004, UP))
	solid(Vector3(0, 0.6, 0), Vector3(1.75, 1.4, 0.76))
	solid(Vector3(-0.32, 1.4, 0), Vector3(0.6, 0.7, 0.6))
	solid_round(Vector3(0.38, -0.1, 0.62), 0.4, 0.65)


# -- What a museum needs ---------------------------------------------------------------------------

## Over the way in: the name, on a board between two posts, and on top of that a skep that nobody lives in, for who can't read.
func _museum_sign(how: Dictionary) -> void:
	var half: float = how.get("wide", 2.7) / 2.0
	var high := 2.72
	var leans := off(0.05)
	for x: float in [-1.0, 1.0]:
		beam(Vector3(x * half, -0.7, 0), Vector3(x * half + leans, high + 0.62, 0), 0.15, 0.14)
		beam(Vector3(x * half + leans * 0.7, high - 0.42, 0), Vector3(x * (half - 0.4) + leans, high + 0.02, 0), 0.08, 0.075)
		solid(Vector3(x * half, high / 2.0, 0), Vector3(0.18, high + 1.0, 0.18))
		lathe(TIMBER, Vector3(x * half + leans, high + 0.6, 0), [Vector2(0.09, 0.0), Vector2(0.1, 0.03), Vector2(0.05, 0.07), Vector2(0.07, 0.14), Vector2(0.0, 0.2)] as Array[Vector2], 9)
	beam(Vector3(-half - 0.2, high + 0.02, 0), Vector3(half + 0.22, high + 0.05, 0), 0.13, 0.13, UP)
	for i in 3:
		# Flat, so that no word goes into them; and they lap, so that one doesn't see through.
		skin.box(PAINT, Vector3(leans + off(0.02), high + 0.2 + 0.19 * i, 0.059 + 0.004 * (i % 2)), Basis(Vector3.BACK, 0.007 + off(0.004)), Vector3(half * 2.0 - 0.1 + off(0.03), 0.2, 0.03), HouseSkin.SEEN, 0.0, 0)
	for side: float in [1.0, -1.0]:
		var at := Transform3D(Basis(UP, 0.0 if side > 0.0 else PI) * Basis(Vector3.BACK, 0.008 * side), Vector3(leans, high + 0.39, 0.0815 if side > 0.0 else 0.04))
		var room := Vector2(half * 2.0 - 0.15, 0.28)
		say("THE COMPLETE MUSEUM" if side > 0.0 else "THANK YOU.", at.translated_local(UP * 0.12), room, 0.135, "brush", "paint", BUTTER)
		say("OF THE BEEHIVE" if side > 0.0 else "THE EGGS HAVE BEEN COUNTED.", at.translated_local(UP * -0.12), room, 0.135 if side > 0.0 else 0.1, "brush", "paint", BUTTER)
	beam(Vector3(-0.42 + leans, high + 0.68, 0), Vector3(0.44 + leans, high + 0.69, 0), 0.12, 0.1, UP)
	for i in 10:
		var t := i / 9.0
		ring(ROPE, Vector3(leans + 0.03 * t, high + 0.77 + 0.62 * t, 0), 0.4 * sqrt(maxf(1.0 - pow(t * 0.97, 3.0), 0.0)) + 0.012, 0.043, Vector3(0.05 * t, 1, 0).normalized(), 1.0, 6)
	heap(ROPE, Vector3(leans, high + 0.73, 0), [Vector2(0.385, 0.0), Vector2(0.38, 0.25), Vector2(0.3, 0.46), Vector2(0.12, 0.62), Vector2(0.0, 0.65)] as Array[Vector2], 0.02, 14)
	_hole(Vector3(leans, high + 0.84, 0.43), 0.07)


## What visitors thought of it, on a board with a small roof, and what she thought of that. "opinions": [what one wrote, her answer, in red, and the hand that the first is in (HandWords)]…
func _museum_opinions(how: Dictionary) -> void:
	var half := 0.72
	for x: float in [-1.0, 1.0]:
		beam(Vector3(x * half, -0.5, 0), Vector3(x * half + off(0.02), 1.86, 0), 0.085, 0.08)
	for i in 5:
		board(BOARDS, Vector3(-half, 0.8 + 0.2 * i, 0.03), Vector3(half, 0.8 + 0.2 * i + off(0.008), 0.03), 0.196, 0.022, UP, true)
	gable_roof(BOARDS, half * 2.0 + 0.3, 0.16, 1.82, 1.96, 0.12, 1)
	board(TIMBER, Vector3(-0.4, 1.7, 0.05), Vector3(0.4, 1.71, 0.05), 0.1, 0.018, UP, true)
	say("OPINIONS", Transform3D(Basis.IDENTITY, Vector3(0, 1.705, 0.0615)), Vector2(0.8, 0.1), 0.055, "brush", "paint", CUT)
	var opinions: Array = how.get("opinions", [["I have seen better.", "Where?"]])
	var places := [Vector2(-0.38, 1.4), Vector2(0.33, 1.44), Vector2(-0.3, 0.98), Vector2(0.38, 0.99)]
	for i in mini(opinions.size(), places.size()):
		var turned := Basis(Vector3.BACK, off(0.09))
		var at := Vector3(places[i].x, places[i].y, 0.049)
		tint(PAPER.lightened(0.1 + 0.1 * (i % 2)), func() -> void: box(MATTE, at, Vector3(0.6 + off(0.03), 0.38, 0.005), turned))
		lathe(BRASS, at + turned * Vector3(0.0, 0.17, 0.002), [Vector2(0.012, 0.0), Vector2(0.0, 0.009)] as Array[Vector2], 6, Vector3.BACK)
		var visitor: String = opinions[i][2] if (opinions[i] as Array).size() > 2 else "quick"
		say("\n".join(in_lines(opinions[i][0], 0.5, 0.034, visitor)), Transform3D(turned, at + turned * Vector3(0, 0.055, 0.0045)), Vector2(0.58, 0.23), 0.034, visitor, "ink", CUT)
		say("\n".join(in_lines(opinions[i][1], 0.5, 0.034)), Transform3D(turned, at + turned * Vector3(0, -0.11, 0.0045)), Vector2(0.58, 0.16), 0.034, HERS, "ink", RED)
	solid(UP * 0.8, Vector3(half * 2.0 + 0.1, 2.1, 0.12))


## A board on a post, for who doesn't keep to something: "text".
func _museum_notice(how: Dictionary) -> void:
	var lines := (how.get("text", "PLEASE KEEP\nTO THE PATH") as String).split("\n")
	var wide := 0.0
	for line in lines:
		wide = maxf(wide, HandWords.width_of(line, "brush", 0.075))
	var size := Vector2(wide * 1.05 + 0.13, 0.075 * HandWords.LINE * lines.size() + 0.1)
	var turned := Basis(Vector3.BACK, off(0.07))
	beam(UP * -0.5, UP * (0.95 + size.y), 0.08, 0.07)
	for i in 2:
		skin.box(PAINT, UP * (0.9 + size.y / 2.0) + turned * Vector3(0, size.y * (i - 0.5) / 2.0, 0.052), turned, Vector3(size.x, size.y / 2.0 - 0.004, 0.025), HouseSkin.SEEN, 0.0, 0)
	say("\n".join(lines), Transform3D(turned, Vector3(0, 0.9 + size.y / 2.0, 0.0675)), size, 0.075, "brush", "paint", BUTTER)
	solid(UP * 0.6, Vector3(0.14, 1.7, 0.14))


## A place that is kept for one that isn't there yet: four pegs and a string.
func _museum_place(_how: Dictionary) -> void:
	var pegs := [Vector2(-0.55, -0.46), Vector2(0.5, -0.52), Vector2(0.6, 0.44), Vector2(-0.48, 0.5)]
	var tops := PackedVector3Array()
	for peg: Vector2 in pegs:
		tops.append(Vector3(peg.x + off(0.03), 0.3 + off(0.04), peg.y + off(0.03)))
		stick(Vector3(peg.x, -0.2, peg.y), tops[-1] + UP * 0.05, 0.02, 0.016, TIMBER, 6)
	for i in 4:
		rope(tops[i], tops[(i + 1) % 4], 0.006, 0.03)
	solid(UP * 0.05, Vector3(1.0, 0.35, 0.9))
