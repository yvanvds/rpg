extends "res://tools/desert_shapes.gd"
## The shapes of the small gardens by the water of the desert settlements (#450; docs/design/trees-and-foliage.md, "The gardens of the desert"), for tools/generate_wonders.gd: beds
## with a low mud wall or a rim of stones and what grows in them, a fig and a pomegranate, a ditch in pieces that go on in one another, and what people water and guard them with.
##
## A bed is long along x. A ditch goes along x too, from its head at -x, which is the end by the water; a sweep reaches out over the water along x.

## As GARDEN_CELLS in tools/generate_desert_textures.py, in parts of the texture.
const GARDEN_CELLS := {"fig": Rect2(0.0, 0.0, 0.5, 0.5), "pomegranate": Rect2(0.5, 0.0, 0.5, 0.5), "chard": Rect2(0.0, 0.5, 0.25, 0.25), "lettuce": Rect2(0.25, 0.5, 0.25, 0.25),
		"melon": Rect2(0.5, 0.5, 0.25, 0.25), "bean": Rect2(0.75, 0.5, 0.25, 0.25), "onion": Rect2(0.0, 0.75, 0.25, 0.25), "dill": Rect2(0.25, 0.75, 0.25, 0.25),
		"sage": Rect2(0.5, 0.75, 0.25, 0.25), "lavender": Rect2(0.75, 0.75, 0.25, 0.25)}
## Id -> what is made, as KINDS has it. bed: how long and how wide it is, of what its rim is, and what grows in it.
const GARDENS := {
	"garden_greens": ["bed", {"long": 3.4, "wide": 1.5, "rim": "mud", "grows": "greens"}],
	"garden_onions": ["bed", {"long": 3.0, "wide": 1.4, "rim": "mud", "grows": "onions"}],
	"garden_beans": ["bed", {"long": 3.2, "wide": 1.2, "rim": "mud", "grows": "beans"}],
	"garden_glass": ["bed", {"long": 2.8, "wide": 1.4, "rim": "mud", "grows": "glass"}],
	"garden_fallow": ["bed", {"long": 3.1, "wide": 1.4, "rim": "mud", "worn": 0.6, "grows": "fallow"}],
	"garden_melons": ["bed", {"long": 2.8, "wide": 2.0, "rim": "stones", "grows": "melons"}],
	"garden_herbs": ["bed", {"long": 1.8, "wide": 1.8, "rim": "stones", "grows": "herbs"}],
	"garden_fig": ["fruit_tree", {"trunk": 0.5, "thick": 0.17, "high": 3.1, "wide": 2.3, "forks": 4, "crooked": 0.34, "bark": "dead_bark", "cell": "fig", "twigs": 430, "card": 0.66, "fruit": "garden_fig", "fruits": 26, "egg": [0.036, 0.027]}],
	"garden_pomegranate": ["fruit_tree", {"trunk": 0.4, "thick": 0.1, "high": 2.5, "wide": 1.7, "forks": 5, "crooked": 0.3, "bark": "dead_bark", "cell": "pomegranate", "twigs": 300, "card": 0.56, "fruit": "garden_fruit", "fruits": 24, "egg": [0.045, 0.048]}],
	"garden_ditch": ["ditch", {"long": 2.0}],
	"garden_ditch_head": ["ditch_head", {}],
	"garden_ditch_end": ["ditch_end", {}],
	"garden_jar": ["jars", {"jars": [[0.0, 0.0, 0.92, 0.33, true]]}],
	"garden_jars": ["jars", {"jars": [[0.0, 0.0, 0.86, 0.31, true], [0.62, 0.34, 0.6, 0.24, false], [0.5, -0.4, 0.24, 0.25, false]]}],
	"garden_sweep": ["sweep", {}],
	"garden_spoons": ["spoons", {}],
}
## How high a rim is over the ground, and how high the earth lies in the middle of a bed.
const RIM := 0.2
const EARTH := 0.15
## Half the width of the water in a ditch and how high it stands, and how high the edges of the ditch are.
const DITCH := Vector3(0.17, 0.09, 0.17)

var _noise := FastNoiseLite.new()


static func build(mesh: ArrayMesh, id: String, level: int) -> Variant:
	var made := new()
	made._noise.seed = hash(id) % 10000
	made._noise.frequency = 1.0
	return made._made(mesh, id, GARDENS[id], level)


# -- What they are made of -----------------------------------------------------------

## An open sheet of [param rows] of corners, each of [where, sky, edge], for a material of rock.gdshader; its front is above.
func _sheet(material: String, rows: Array[Array], solid := true) -> void:
	var part := _part(material)
	var wide: int = rows[0].size()
	var first: int = part.at.size()
	for row in rows.size():
		for i in wide:
			var across: Vector3 = (rows[row][mini(i + 1, wide - 1)][0] as Vector3) - rows[row][maxi(i - 1, 0)][0]
			var along: Vector3 = (rows[mini(row + 1, rows.size() - 1)][i][0] as Vector3) - rows[maxi(row - 1, 0)][i][0]
			var normal := along.cross(across).normalized()
			if normal.y < 0.0:
				normal = -normal
			_corner(part, rows[row][i][0], normal if normal.is_normalized() else Vector3.UP, Vector2(rows[row][i][1], rows[row][i][2]), Vector2.ZERO)
	for row in rows.size() - 1:
		for i in wide - 1:
			var at := first + row * wide + i
			_face(part, at, at + 1, at + wide + 1, solid)
			_face(part, at, at + wide + 1, at + wide, solid)


## A thing that is turned round the upright through [param at]: its [param profile] is of how far out and how high, from its foot on.
func _turned(material: String, at: Vector3, profile: Array, sides: int, solid := true, uv_tiles := Vector2.ZERO) -> void:
	var rows: Array[Array] = []
	var inside := PackedVector3Array()
	for i in profile.size():
		var row := []
		for side in sides + 1:
			var turn := TAU * (side % sides) / sides
			var uv := Vector2(1.0, 0.35) if uv_tiles == Vector2.ZERO else Vector2(uv_tiles.x * side / sides, float(profile[i][1]) * uv_tiles.y)
			row.append([at + Vector3(cos(turn) * profile[i][0], profile[i][1], sin(turn) * profile[i][0]), uv, 1.0])
		rows.append(row)
		# What it goes round lies a little lower than the ring where the profile turns outwards or inwards.
		var before: Array = profile[maxi(i - 1, 0)]
		var after: Array = profile[mini(i + 1, profile.size() - 1)]
		var way := Vector2(after[0] - before[0], after[1] - before[1])
		# The outer side of it is to the right of the way up, also on the inside of a mouth.
		inside.append(at + Vector3.UP * (profile[i][1] + (1.0 if way.x > 0.0 else -1.0) * absf(way.x) * 0.5) + Vector3.ZERO)
	_skin(material, 0.0, rows, inside, solid)


## A stone of so many metres, uneven, for a material of rock.gdshader.
func _stone(at: Vector3, size: Vector3, turn: float) -> void:
	var sides: int = [9, 6, 4][_level]
	var rings: int = [6, 4, 3][_level]
	var turned := Basis(Vector3.UP, turn)
	var rows: Array[Array] = []
	var inside := PackedVector3Array()
	for ring in rings + 1:
		var fall := PI * ring / rings
		var row := []
		for side in sides + 1:
			var angle := TAU * (side % sides) / sides
			var way := Vector3(sin(fall) * cos(angle), cos(fall), sin(fall) * sin(angle))
			var out := 1.0 + 0.55 * _noise.get_noise_3dv(way * 1.2 + at * 3.0)
			# Its sides are flatter than those of a ball.
			way = way / pow(pow(absf(way.x), 3.0) + pow(absf(way.y), 3.0) + pow(absf(way.z), 3.0), 1.0 / 3.0)
			row.append([at + turned * (way * out * size), Vector2(0.75 + 0.25 * cos(fall), 0.35 + 0.3 * absf(way.y)), 1.0])
		rows.append(row)
		inside.append(at)
	_skin("garden_stone", 0.0, rows, inside)


## A pole of wood from the one place to the other, a little bent.
func _pole(from: Vector3, to: Vector3, thick: float, solid := true) -> void:
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	var parts: int = [6, 3, 1][_level]
	var aside := (to - from).cross(Vector3(0.3, 0.7, 0.2)).normalized() * 0.015 * from.distance_to(to)
	for i in parts + 1:
		var t := float(i) / parts
		path.append(from.lerp(to, t) + aside * sin(t * PI) * sin(t * 5.0 + from.x * 9.0))
		radii.append(thick * lerpf(1.0, 0.72, t))
	var before: int = _part("dead_bark").solid.size()
	_bark("dead_bark", path, radii, [7, 5, 3][_level], Vector2(1.0, 0.9))
	if not solid:
		_part("dead_bark").solid.resize(before)


## A leaf or a tuft on a card from its [param foot] on, along [param way]: it is [param size] high and wide, faces [param up], and bends by [param falls] of its size at its end.
func _card(cell: String, foot: Vector3, way: Vector3, up: Vector3, size: float, falls: float, wind := 0.1, parts := 2) -> void:
	var part := _part("garden_leaf")
	var where: Rect2 = GARDEN_CELLS[cell].grow(-0.0015)
	parts = mini(parts, [3, 2, 1][_level])
	way = way.normalized()
	up = (up - way * up.dot(way)).normalized()
	var aside := way.cross(up)
	var lot := _rng.randf()
	var first: int = part.at.size()
	for step in parts + 1:
		var t := float(step) / parts
		for sided: float in [-0.5, 0.5]:
			var at := foot + way * size * t + aside * sided * size - Vector3.UP * falls * size * t * t
			_corner(part, at, (up + Vector3.UP * 0.6 + way * 0.25 * t).normalized(), Vector2(where.position.x + where.size.x * (0.5 + sided), where.end.y - where.size.y * t), Vector2(wind * size * t, lot))
	for step in parts:
		var a := first + 2 * step
		part.faces.append_array([a, a + 1, a + 3, a, a + 3, a + 2])


## Cards that stand through one another.
func _tuft(cell: String, foot: Vector3, size: float, cards := 3) -> void:
	var turn := _rng.randf() * TAU
	for i in [cards, 2, 2][_level]:
		var out := Vector3(cos(turn + PI * i / cards), 0.0, sin(turn + PI * i / cards))
		_card(cell, foot, Vector3.UP + out * 0.08, out, size, 0.0, 0.12, 1)


# -- Beds --------------------------------------------------------------------------

func _bed(how: Dictionary) -> bool:
	var half := Vector2(how.long, how.wide) / 2.0
	var worn: float = how.get("worn", 0.0)
	if how.rim == "mud":
		_mud_rim(half, worn)
	else:
		_stone_rim(half)
	# The earth: higher in the middle, and drawn up in ridges along it.
	var columns: int = [27, 12, 5][_level]
	var lines: int = [22, 10, 4][_level]
	var rows: Array[Array] = []
	for line in lines + 1:
		var v := lerpf(-1.0, 1.0, float(line) / lines)
		var row := []
		for column in columns + 1:
			var u := lerpf(-1.0, 1.0, float(column) / columns)
			var at := _in_bed(half, u, v, how.rim == "stones")
			var ridge := 0.0
			if how.grows in ["greens", "onions", "beans", "fallow"]:
				ridge = 0.028 * cos(v * PI * 2.0 * _rows_in(how.grows) / 2.0 + PI * (_rows_in(how.grows) + 1)) * (1.0 - 0.7 * worn)
			var edge := maxf(absf(u), absf(v)) if how.rim == "mud" else sqrt(u * u + v * v)
			var high: float = (EARTH if worn == 0.0 else 0.09) + ridge * (1.0 - smoothstep(0.75, 0.95, edge)) + 0.035 * _noise.get_noise_2d(at.x * 2.6, at.z * 2.6)
			row.append([at + Vector3.UP * lerpf(high, 0.06, smoothstep(0.8, 1.0, edge)), 0.95 - 4.0 * maxf(0.0, -ridge), 0.3])
		rows.append(row)
	_sheet("garden_soil" if worn == 0.0 else "garden_dry_soil", rows)
	call("_grow_" + how.grows, half)
	return true


static func _rows_in(grows: String) -> int:
	return {"greens": 3, "onions": 4, "beans": 2, "fallow": 3}.get(grows, 2)


## Where in a bed a place is, whose sides are at -1 and 1: one with stones is round.
static func _in_bed(half: Vector2, u: float, v: float, is_round: bool) -> Vector3:
	if is_round:
		return Vector3(u * sqrt(1.0 - v * v / 2.0) * half.x, 0.0, v * sqrt(1.0 - u * u / 2.0) * half.y)
	return Vector3(u * half.x, 0.0, v * half.y)


## A low wall of mud round it, made by hand: nowhere straight, and with round corners.
func _mud_rim(half: Vector2, worn: float) -> void:
	var around: int = [72, 32, 16][_level]
	var sides: int = [10, 7, 5][_level]
	var rows: Array[Array] = []
	var inside := PackedVector3Array()
	var ring := func(t: float) -> Vector3:
		var way := Vector2.from_angle(t * TAU)
		# A rectangle with round corners.
		way /= pow(pow(absf(way.x), 7.0) + pow(absf(way.y), 7.0), 1.0 / 7.0)
		return Vector3(way.x * half.x, 0.0, way.y * half.y)
	for i in around + 1:
		var t := float(i % around) / around
		var at: Vector3 = ring.call(t)
		var ahead: Vector3 = ((ring.call(t + 0.004) as Vector3) - (ring.call(t - 0.004) as Vector3)).normalized()
		var out := ahead.cross(Vector3.UP)
		if out.dot(at) < 0.0:
			out = -out
		var lump := _noise.get_noise_2d(at.x * 1.5, at.z * 1.5)
		var gone := worn * smoothstep(-0.1, 0.35, _noise.get_noise_2d(at.x * 0.9 + 30.0, at.z * 0.9))
		var high := (RIM + 0.06 * lump) * (1.0 - gone)
		var thick := 0.13 + 0.03 * _noise.get_noise_2d(at.x * 2.2 + 9.0, at.z * 2.2) + 0.05 * gone
		var row := []
		for side in sides + 1:
			var turn := TAU * (side % sides) / sides
			var up := sin(turn)
			row.append([at + out * cos(turn) * thick * (1.35 - 0.35 * up) * 1.02 + Vector3.UP * (high * maxf(up, 0.0) ** 0.8 + 0.16 * minf(up, 0.0)), Vector2(0.86 + 0.14 * up, 0.3 + 0.35 * maxf(up, 0.0)), 1.0])
		rows.append(row)
		inside.append(at + Vector3.UP * 0.02)
	_skin("garden_mud", 0.0, rows, inside)


func _stone_rim(half: Vector2) -> void:
	var round_ := PI * (half.x + half.y)
	var count := roundi(round_ / 0.33)
	for i in count:
		var turn := TAU * i / count + _rng.randf_range(-0.03, 0.03)
		var size := Vector3(_rng.randf_range(0.15, 0.2), _rng.randf_range(0.11, 0.17), _rng.randf_range(0.1, 0.14))
		var at := Vector3(cos(turn) * half.x, 0.06, sin(turn) * half.y) * Vector3(1.0, _rng.randf_range(0.6, 1.4), 1.0)
		_stone(at, size, -atan2(cos(turn) * half.y, -sin(turn) * half.x) + _rng.randf_range(-0.25, 0.25))


func _grow_greens(half: Vector2) -> void:
	for row in 3:
		var z := lerpf(-half.y, half.y, (row + 0.5) / 3.0) * 0.86
		for i in 8:
			var at := Vector3(lerpf(-half.x + 0.3, half.x - 0.3, i / 7.0) + _rng.randf_range(-0.04, 0.04), EARTH, z + _rng.randf_range(-0.03, 0.03))
			var size := _rng.randf_range(0.8, 1.15)
			if _rng.randf() < 0.06:
				# This one was picked.
				continue
			if row == 1:
				_lettuce(at, 0.3 * size)
			else:
				_chard(at, 0.46 * size)


## Leaves on red stalks, that stand up and out.
func _chard(at: Vector3, size: float) -> void:
	var turn := _rng.randf() * TAU
	for k in [9, 6, 4][_level]:
		var out := Vector3(cos(turn + k * 2.39996), 0.0, sin(turn + k * 2.39996))
		var rise := _rng.randf_range(0.7, 1.35)
		_card("chard", at + out * 0.015, out * cos(rise) + Vector3.UP * sin(rise), Vector3.UP - out, size * _rng.randf_range(0.8, 1.1) * [1.0, 1.15, 1.35][_level], 0.28, 0.1, 3)


func _lettuce(at: Vector3, size: float) -> void:
	var turn := _rng.randf() * TAU
	for k in [10, 6, 4][_level]:
		var t: float = k / 9.0 if _level == 0 else float(k) / [10, 5, 3][_level]
		var out := Vector3(cos(turn + k * 2.39996), 0.0, sin(turn + k * 2.39996))
		var rise := lerpf(1.35, 0.35, t)
		_card("lettuce", at + out * 0.02 - Vector3.UP * 0.02, out * cos(rise) + Vector3.UP * sin(rise), Vector3.UP - out, size * lerpf(0.75, 1.0, t) * [1.0, 1.15, 1.3][_level], -0.12, 0.02, 2)


func _grow_onions(half: Vector2) -> void:
	for row in 4:
		var z := lerpf(-half.y, half.y, (row + 0.5) / 4.0) * 0.86
		for i in 10:
			var at := Vector3(lerpf(-half.x + 0.25, half.x - 0.25, i / 9.0) + _rng.randf_range(-0.04, 0.04), EARTH - 0.01, z + _rng.randf_range(-0.03, 0.03))
			if _level == 2 and i % 2 == 1:
				continue
			_tuft("dill" if row == 2 else "onion", at, _rng.randf_range(0.36, 0.5) * [1.0, 1.0, 1.35][_level])


## Beans on two rows of poles, that lean against one another under a pole along the top.
func _grow_beans(half: Vector2) -> void:
	var top := 1.85
	_pole(Vector3(-half.x + 0.05, top, 0.0), Vector3(half.x - 0.05, top + 0.05, 0.0), 0.02)
	for i in 5:
		var x := lerpf(-half.x + 0.3, half.x - 0.3, i / 4.0)
		for sided: float in [-1.0, 1.0]:
			var foot := Vector3(x + 0.05 * sided, 0.0, sided * half.y * 0.62)
			var end := Vector3(x - 0.04 * sided, top + 0.16 + _rng.randf_range(-0.05, 0.12), -0.09 * sided)
			_pole(foot, end, 0.019)
			var climbs := _rng.randf_range(0.8, 1.02)
			for k in 15:
				var numbers := [_rng.randf(), _rng.randf(), _rng.randf_range(0.8, 1.2)]
				if (_level == 1 and k % 2 == 1) or (_level == 2 and k % 3 > 0):
					_rng.randf()
					continue
				var t: float = (k + numbers[0]) / 15.0 * climbs
				var turn: float = numbers[1] * TAU
				var out := Vector3(cos(turn), 0.0, sin(turn) + 0.55 * sided)
				_card("bean", foot.lerp(end, t) + Vector3.UP * 0.1 - out * 0.02, out * 0.75 + Vector3.UP * 0.6, Vector3.UP - out * 0.6, 0.42 * numbers[2] * lerpf(1.1, 0.8, t) * [1.0, 1.35, 1.7][_level], 0.35, 0.12, 2)


## Glass bells over seedlings, in two rows; one stands beside its plant, against a stone.
func _grow_glass(half: Vector2) -> void:
	for row in 2:
		for i in 4:
			var at := Vector3(lerpf(-half.x + 0.4, half.x - 0.4, i / 3.0), EARTH - 0.015, (row - 0.5) * half.y * 0.95) + Vector3(_rng.randf_range(-0.04, 0.04), 0.0, _rng.randf_range(-0.03, 0.03))
			var size := _rng.randf_range(0.9, 1.1)
			if row == 0:
				_lettuce(at, 0.2 * size)
			else:
				_chard(at, 0.24 * size)
			if row == 1 and i == 2:
				continue
			_glass_bell(at, size)


func _glass_bell(at: Vector3, size: float) -> void:
	var profile := []
	for i in [9, 6, 4][_level]:
		var t: float = float(i) / ([9, 6, 4][_level] - 1)
		profile.append([maxf(0.2 * size * pow(cos(t * PI / 2.0), 0.62), 0.001) + 0.012 * pow(1.0 - t, 12.0), 0.33 * size * pow(t, 1.15)])
	_turned("garden_glass", at, profile, [16, 10, 6][_level])
	if _level < 2:
		_turned("garden_glass", at + Vector3.UP * 0.325 * size, [[0.012, 0.0], [0.028, 0.02], [0.028, 0.04], [0.001, 0.056]], [8, 5][_level])


## Dry stalks of last year, and a stick.
func _grow_fallow(half: Vector2) -> void:
	for i in 16:
		var at := Vector3(_rng.randf_range(-0.8, 0.8) * half.x, 0.07, _rng.randf_range(-0.75, 0.75) * half.y)
		_dry_tuft(at, _rng.randf_range(0.25, 0.42))
	_pole(Vector3(half.x - 0.3, -0.05, 0.3), Vector3(half.x - 0.2, 0.95, 0.24), 0.018)


func _dry_tuft(at: Vector3, high: float) -> void:
	var part := _part("tuft")
	var where: Rect2 = CELLS.grass
	var turn := _rng.randf() * TAU
	var lot := _rng.randf()
	for card in 2:
		var aside := Vector3(cos(turn + PI * card / 2.0), 0.0, sin(turn + PI * card / 2.0)) * high * 0.5
		var first: int = part.at.size()
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			_corner(part, at + aside * (corner.x * 2.0 - 1.0) + Vector3.UP * high * corner.y, Vector3.UP, Vector2(where.position.x + where.size.x * lerpf(0.01, 0.99, corner.x), where.end.y - where.size.y * lerpf(0.005, 0.99, corner.y)),
					Vector2(0.14 * high * corner.y, lot))
		part.faces.append_array([first, first + 1, first + 2, first, first + 2, first + 3])


## Vines that lie all over it and over the rim, with melons between the leaves.
func _grow_melons(half: Vector2) -> void:
	for i in 74:
		var away := sqrt((i + 0.5) / 74.0) * 1.12
		var turn := i * 2.39996
		var numbers := [_rng.randf(), _rng.randf(), _rng.randf()]
		if (_level == 1 and i % 2 == 1) or (_level == 2 and i % 4 > 0):
			_rng.randf()
			continue
		var at := Vector3(cos(turn) * half.x * away, 0.0, sin(turn) * half.y * away)
		at.y = lerpf(EARTH, 0.02, smoothstep(0.85, 1.1, away)) + 0.05 + 0.14 * numbers[0] * (1.0 - 0.5 * away)
		var out := Vector3(cos(turn + 5.0 * numbers[1]), 0.0, sin(turn + 5.0 * numbers[1]))
		_card("melon", at - out * 0.12, out + Vector3.UP * lerpf(0.1, 0.6, numbers[2]), Vector3.UP, (0.3 + 0.12 * numbers[1]) * [1.0, 1.4, 1.9][_level], 0.22, 0.05, 2)
	for i in 6:
		var turn := i * TAU / 6.0 + _rng.randf_range(-0.35, 0.35)
		var away := _rng.randf_range(0.45, 0.88)
		var size := _rng.randf_range(0.1, 0.165)
		_egg("garden_fruit", SKIN, Vector3(cos(turn) * half.x * away, EARTH + size * 0.72, sin(turn) * half.y * away), Vector3(cos(turn * 3.0), 0.25, sin(turn * 3.0)).normalized(), size * 1.12, size, [14, 8, 5][_level], Vector2(9.0, 0.4), true)
	if _level < 2:
		for i in 7:
			var turn := i * 2.1
			_flower("garden_fruit", Vector3(cos(turn) * half.x * 0.7, EARTH + 0.2, sin(turn) * half.y * 0.7), Vector3(0.2 * cos(turn), 1.0, 0.2 * sin(turn)).normalized(), 0.045, 6)


func _grow_herbs(half: Vector2) -> void:
	for i in 15:
		var away := sqrt((i + 0.2) / 15.0) * 0.8
		var turn := i * 2.39996
		# Each has its own side of the bed.
		var cell: String = ["lavender", "sage", "dill", "sage"][floori(fposmod(turn, TAU) / TAU * 4.0)]
		_tuft(cell, Vector3(cos(turn) * half.x * away, EARTH - 0.02, sin(turn) * half.y * away), _rng.randf_range(0.42, 0.58) * (0.8 if cell == "sage" else 1.0))


# -- Trees -------------------------------------------------------------------------

## A tree of several stems, with twigs that hang all round its crown, and fruit.
func _fruit_tree(how: Dictionary) -> bool:
	var ends := []
	var limbs := _limbs(how, ends)
	var middle: Vector3 = Vector3.UP * (how.trunk + 0.45 * (how.high - how.trunk))
	var spots := []
	for limb: Array in limbs:
		if limb[2] >= 1:
			spots.append_array([[limb[0][-1], limb[2]], [_at(limb[0], 0.55), limb[2]]])
	for i in int(how.twigs):
		var spot: Vector3 = spots[(i * 7) % spots.size()][0]
		var wild := Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn())
		var size: float = how.card * _rng.randf_range(0.7, 1.15)
		# The crown comes down on all sides, and is round.
		var hangs := _rng.randf()
		spot += Vector3(spot.x, 0.0, spot.z).limit_length(1.0) * 0.18 * hangs * how.wide / 2.0 - Vector3.UP * hangs * 0.34 * (how.high - how.trunk) * smoothstep(0.0, 0.6 * how.wide, Vector2(spot.x, spot.z).length())
		if (_level == 1 and i % 2 == 1) or (_level == 2 and i % 5 > 0):
			_rng.randf()
			continue
		var from: Vector3 = (spot - middle) * Vector3(1.0, 1.2, 1.0)
		var out: Vector3 = (from.normalized() + wild * 0.42 + Vector3.UP * 0.12).normalized()
		var up: Vector3 = (Vector3.UP + from.normalized() * 0.5 + wild * 0.15).normalized()
		if absf(up.dot(out)) > 0.94:
			up = out.cross(Vector3(0.7, 0.1, 0.7))
		_card(how.cell, spot - out * size * 0.25, out, up, size * [1.0, 1.3, 1.95][_level], 0.22, 0.13, 2)
	for i in int(how.fruits):
		var spot: Vector3 = spots[(i * 5 + 3) % spots.size()][0] - Vector3.UP * _rng.randf_range(0.0, 0.5)
		var wild := Vector3(_rng.randfn(), 0.0, _rng.randfn()) * 0.12
		if _level == 2 and i % 3 > 0:
			continue
		var size: float = [1.0, 1.0, 1.5][_level]
		_egg(how.fruit, FRUIT, spot + wild - Vector3.UP * 0.12 + (spot - middle) * Vector3(0.12, 0.0, 0.12), Vector3.DOWN, how.egg[0] * size, how.egg[1] * size, [9, 6, 4][_level])
	return true


# -- Water -------------------------------------------------------------------------

## The place in a ditch that is so far along it and, from -1 to 1, across; the ends of each piece are alike.
func _ditch_row(x: float, uneven: float, wide := 1.0, shut := 0.0) -> Array:
	var row := []
	for one: Array in [[-0.62, -0.14, 1.0], [-0.44, 0.06, 0.95], [-0.32, DITCH.z, 1.0], [-0.22, DITCH.z - 0.015, 0.95], [-0.16, 0.05, 0.6], [0.0, 0.02, 0.5], [0.16, 0.05, 0.6], [0.22, DITCH.z - 0.015, 0.95], [0.32, DITCH.z, 1.0], [0.44, 0.06, 0.95], [0.62, -0.14, 1.0]]:
		var lump := uneven * _noise.get_noise_2d(x * 2.4 + 5.0 * one[0], one[0] * 3.0)
		var high: float = lerpf(one[1], maxf(one[1], DITCH.z) if absf(one[0]) < 0.4 else one[1], shut)
		row.append([Vector3(x, high + 0.045 * lump, one[0] * wide * (1.0 + 0.16 * lump)), one[2], 0.3 + 0.35 * float(absf(one[0]) > 0.2 and absf(one[0]) < 0.4)])
	return row


func _water(from: float, to: float, wide := 1.0) -> void:
	var rows: Array[Array] = []
	for x: float in [from, to]:
		rows.append([[Vector3(x, DITCH.y, -DITCH.x * 1.12 * wide), 1.0, 0.3], [Vector3(x, DITCH.y, DITCH.x * 1.12 * wide), 1.0, 0.3]])
	_sheet("garden_water", rows, false)


func _ditch(how: Dictionary) -> bool:
	var half: float = how.long / 2.0
	var parts: int = [14, 6, 2][_level]
	var rows: Array[Array] = []
	for i in parts + 1:
		var t := float(i) / parts
		rows.append(_ditch_row(lerpf(-half, half, t), sin(t * PI)))
	_sheet("garden_mud", rows)
	_water(-half, half)
	return true


## A basin into which the water is poured, from which the ditch goes on to +x.
func _ditch_head(_how: Dictionary) -> bool:
	_basin(0.46, 0.36)
	return true


## One in which the ditch ends: turned round, and smaller.
func _ditch_end(_how: Dictionary) -> bool:
	_basin(0.3, 0.24)
	return true


## A round basin with a mud wall, so wide inside, that is open towards x; stones lie on its wall.
func _basin(wide: float, stones: float) -> void:
	var around: int = [40, 18, 10][_level]
	var rows: Array[Array] = []
	var gap := asin(clampf(0.27 / (wide + 0.12), 0.0, 1.0))
	for i in around + 1:
		var turn := lerpf(gap, TAU - gap, float(i) / around)
		var out := Vector3(cos(turn), 0.0, sin(turn))
		var row := []
		for one: Array in [[0.0, 0.0, 0.5], [0.72, 0.01, 0.5], [0.95, 0.06, 0.6], [1.0, 0.0, 0.95], [1.0, 0.0, 1.0], [1.0, 0.0, 0.95], [1.0, 0.0, 1.0]]:
			row.append([out * wide * one[0] + Vector3.UP * one[1], one[2], 0.35])
		for more: Array in [[3, 0.03, DITCH.z + 0.03], [4, 0.13, DITCH.z + 0.05], [5, 0.27, 0.06], [6, 0.44, -0.14]]:
			var lump := _noise.get_noise_2d(out.x * 2.5, out.z * 2.5)
			row[more[0]][0] = out * (wide + more[1] * (1.0 + 0.2 * lump)) + Vector3.UP * (more[2] + 0.03 * lump)
		rows.append(row)
	_sheet("garden_mud", rows)
	# The mouth, up to where the first piece of the ditch begins.
	var from := wide * 0.6
	var mouth: Array[Array] = []
	for i in 3:
		mouth.append(_ditch_row(lerpf(from, wide + 0.42, i / 2.0), 0.0))
	_sheet("garden_mud", mouth)
	_water(from, wide + 0.42)
	var pool: Array[Array] = []
	for i in 9:
		var turn := TAU * i / 8.0
		pool.append([[Vector3(0.0, DITCH.y, 0.0), 1.0, 0.3], [Vector3(cos(turn), 0.0, sin(turn)) * wide * 1.02 + Vector3.UP * DITCH.y, 1.0, 0.3]])
	_sheet("garden_water", pool, false)
	for i in 5:
		var turn := lerpf(gap + 0.5, TAU - gap - 0.5, i / 4.0)
		_stone(Vector3(cos(turn) * (wide + 0.13), DITCH.z + 0.02, sin(turn) * (wide + 0.13)), Vector3(0.13, 0.06, 0.1) * (stones / 0.3) * _rng.randf_range(0.8, 1.1), -turn + PI / 2.0)


## Jars of clay in a ring of stones; over the mouth of the one that is so named lies a gourd on a stick to scoop with.
func _jars(how: Dictionary) -> bool:
	for jar: Array in how.jars:
		var at := Vector3(jar[0], 0.0, jar[1])
		var high: float = jar[2]
		var wide: float = jar[3]
		var profile := []
		if high > wide * 1.5:
			for one: Array in [[0.45, -0.04], [0.62, 0.06], [0.86, 0.24], [1.0, 0.45], [0.96, 0.62], [0.78, 0.78], [0.55, 0.87], [0.48, 0.91], [0.5, 0.95], [0.6, 0.985], [0.6, 1.0], [0.5, 1.0], [0.42, 0.95], [0.4, 0.88]]:
				profile.append([one[0] * wide, one[1] * high])
		else:
			# A bowl.
			for one: Array in [[0.4, -0.05], [0.5, 0.05], [0.85, 0.5], [1.0, 0.95], [1.0, 1.0], [0.9, 0.98], [0.75, 0.6]]:
				profile.append([one[0] * wide, one[1] * high])
		if _level == 2:
			profile = profile.filter(func(one: Array) -> bool: return profile.find(one) % 2 == 0)
		_turned("garden_clay", at, profile, [22, 12, 7][_level])
		var inner: float = profile[-1][0]
		var disc: Array[Array] = []
		for i in 9:
			disc.append([[at + Vector3.UP * high * (0.9 if high > wide * 1.5 else 0.7), 1.0, 0.3], [at + Vector3(cos(TAU * i / 8.0) * inner * 1.04, high * (0.9 if high > wide * 1.5 else 0.7), sin(TAU * i / 8.0) * inner * 1.04), 1.0, 0.3]])
		_sheet("garden_water", disc)
		if high > 0.7:
			for i in 7:
				var turn := TAU * i / 7.0 + _rng.randf_range(-0.1, 0.1)
				_stone(at + Vector3(cos(turn), 0.0, sin(turn)) * (wide * 0.78 + 0.05) + Vector3.UP * 0.03, Vector3(0.11, 0.08, 0.085) * _rng.randf_range(0.85, 1.2), -turn + PI / 2.0)
		if jar[4]:
			var on := at + Vector3.UP * (high + 0.02)
			_pole(on + Vector3(wide * 1.5, 0.05, 0.05), on + Vector3(-wide * 0.35, 0.03, -0.02), 0.011)
			if _level < 2:
				_egg("dead_bark", 0.0, on + Vector3(-wide * 0.42, 0.03, -0.02), Vector3(1.0, 0.1, 0.0).normalized(), 0.085, 0.065, [9, 6][_level], Vector2.ONE, true)
	return true


## A long pole on a post of mud, with a weight at its short end and a bucket on a rope over the water: one pulls the bucket down, and the weight lifts it.
func _sweep(_how: Dictionary) -> bool:
	for sided: float in [-1.0, 1.0]:
		var profile := []
		for i in 7:
			var t := i / 6.0
			profile.append([lerpf(0.23, 0.12, pow(t, 0.7)) * (1.0 + 0.06 * sin(i * 2.3 + sided)), lerpf(-0.15, 1.25, t)])
		profile.append([0.02, 1.29])
		_turned("garden_mud", Vector3(0.0, 0.0, sided * 0.42), profile, [12, 8, 5][_level])
	_pole(Vector3(0.0, 1.2, -0.55), Vector3(0.0, 1.22, 0.55), 0.045)
	var back := Vector3(-1.35, 0.72, 0.0)
	var tip := Vector3(3.15, 2.38, 0.0)
	_pole(back, tip, 0.055)
	# A lump of mud and straw round its short end.
	for one: Array in [[-1.22, 0.23], [-1.32, 0.17]]:
		_lump(back.lerp(tip, (one[0] + 1.35) / 4.5), one[1])
	var bucket := Vector3(3.12, 0.62, 0.0)
	_pole(bucket + Vector3.UP * 0.32, tip, 0.012, false)
	for sided: float in [-1.0, 1.0]:
		_pole(bucket + Vector3(0.0, 0.27, 0.13 * sided), bucket + Vector3.UP * 0.42, 0.008, false)
	_turned("dead_bark", bucket, [[0.001, 0.0], [0.09, 0.0], [0.115, 0.12], [0.135, 0.28], [0.12, 0.28], [0.1, 0.12], [0.001, 0.05]], [12, 8, 5][_level], true, Vector2(2.0, 1.4))
	return true


func _lump(at: Vector3, size: float) -> void:
	var rows: Array[Array] = []
	var inside := PackedVector3Array()
	var sides: int = [12, 8, 5][_level]
	for ring in sides / 2 + 1:
		var fall := PI * ring / (sides / 2)
		var row := []
		for side in sides + 1:
			var angle := TAU * (side % sides) / sides
			var way := Vector3(sin(fall) * cos(angle), cos(fall), sin(fall) * sin(angle))
			row.append([at + way * size * (1.0 + 0.25 * _noise.get_noise_3dv(way * 1.6 + at)), Vector2(0.8 + 0.2 * way.y, 0.3), 1.0])
		rows.append(row)
		inside.append(at)
	_skin("garden_mud", 0.0, rows, inside)


## A pole with sticks across, on which copper spoons hang on strings: they turn and glint, and keep the birds off.
func _spoons(_how: Dictionary) -> bool:
	_pole(Vector3(0.0, -0.2, 0.0), Vector3(0.08, 2.25, 0.03), 0.032)
	_pole(Vector3(-0.55, 1.93, -0.1), Vector3(0.68, 2.03, 0.12), 0.018)
	_pole(Vector3(0.0, 1.55, 0.42), Vector3(0.12, 1.62, -0.4), 0.016)
	for one: Array in [[-0.5, 1.92, -0.09, 0.3], [-0.24, 1.94, -0.04, 0.42], [0.3, 1.98, 0.06, 0.34], [0.6, 2.01, 0.11, 0.46], [0.01, 1.55, 0.38, 0.28], [0.11, 1.61, -0.36, 0.36]]:
		var from := Vector3(one[0], one[1], one[2])
		_pole(from, from - Vector3.UP * one[3], 0.0035, false)
		_spoon(from - Vector3.UP * one[3], _rng.randf() * TAU)
	return true


## A spoon that hangs by the end of its handle.
func _spoon(at: Vector3, turn: float) -> void:
	var aside := Vector3(cos(turn), 0.0, sin(turn))
	var ahead := aside.cross(Vector3.UP)
	var rows: Array[Array] = []
	var inside := PackedVector3Array()
	var sides: int = [10, 6, 4][_level]
	for one: Array in [[0.0, 0.004], [0.01, 0.011], [0.05, 0.007], [0.15, 0.007], [0.18, 0.014], [0.205, 0.034], [0.235, 0.042], [0.265, 0.034], [0.285, 0.002]]:
		var row := []
		for side in sides + 1:
			var angle := TAU * (side % sides) / sides
			var hollow := 0.012 * smoothstep(0.17, 0.235, one[0]) * (1.0 - smoothstep(0.24, 0.285, one[0]))
			row.append([at - Vector3.UP * one[0] + aside * cos(angle) * one[1] + ahead * (sin(angle) * 0.0045 + hollow * (1.0 - cos(angle) * cos(angle))), Vector2(1.0, 0.4), 1.0])
		rows.append(row)
		inside.append(at - Vector3.UP * one[0])
	_skin("garden_copper", 0.0, rows, inside, false)
