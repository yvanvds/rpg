extends RefCounted
## The old machine that a cogwood grew round (#456; docs/design/trees-and-foliage.md, "The trees that aren't of this earth"), for tools/generate_trees.gd, whose species files have it
## as "machine": the [code]material[/code], the [code]parts[/code], and the [code]lips[/code] in which the bark closed round them.
##
## Where something is, it says by [code]turn[/code], which way from the trunk's middle, in degrees, [code]up[/code], how high, and [code]out[/code], how far from that middle, in metres. A part is
## turned by [code]yaw[/code], [code]tilt[/code] and [code]roll[/code], in degrees; without them its own x points away from the trunk, its y up, and its z to the side. What a part is, is its [code]what[/code]:
##
## - [code]wheel[/code]: a cogwheel in its x and y, that is [code]size[/code] metres to the tips of its [code]teeth[/code] and [code]thick[/code], with [code]spokes[/code], none of which may be [code]gone[/code];
## - [code]shaft[/code]: along its x, [code]long[/code] and [code]size[/code] thick (its radius), with collars;
## - [code]pipe[/code]: along its [code]way[/code], a list of [turn, up, out], [code]size[/code] thick, with a flange at each end and where it bends;
## - [code]boiler[/code]: lying along its x, [code]long[/code] and [code]size[/code] thick, with bands, rivets, a fire door and a gauge;
## - [code]frame[/code]: of beams, [code]wide[/code] (x), [code]high[/code] (y) and [code]deep[/code] (z), [code]thick[/code], on four feet that are [code]feet[/code] long.
##
## A lip is a ring on the bark round the place where metal goes in, [code]wide[/code] and [code]high[/code] and [code]thick[/code] metres, and from its foot verdigris [code]runs[/code] down so many metres of the bark.

const MeshUtils := preload("res://addons/cosmo_tree_gen/core/mesh_utils.gd")

const AT: Array[String] = ["turn", "up", "out"]
const PARTS := {
	"wheel": ["turn", "up", "out", "size", "teeth", "spokes", "thick"],
	"shaft": ["turn", "up", "out", "size", "long"],
	"pipe": ["way", "size"],
	"boiler": ["turn", "up", "out", "size", "long"],
	"frame": ["turn", "up", "out", "wide", "high", "deep", "thick", "feet"],
}
const LIP: Array[String] = ["turn", "up", "wide", "high", "thick", "runs"]
const MORE: Array[String] = ["what", "yaw", "tilt", "roll", "gone"]
## The bands of the texture, as tools/generate_machine_textures.py has them: brass, copper and iron.
const BANDS := 3
enum Band { BRASS, COPPER, IRON }
## How many metres a repeat of the texture covers.
const TILE := 1.2
## The sides of what is round in each LOD.
const ROUND: Array[int] = [20, 12, 7]
const THIN: Array[int] = [10, 6, 4]
## What is lower than this is solid, in metres.
const SOLID_UP_TO := 3.4
const LIP_ROWS: Array[int] = [28, 18, 10]
const LIP_SIDES: Array[int] = [8, 6, 4]


## What is wrong with the [param machine] of a species, or "".
static func wrong_with(machine: Variant) -> String:
	if not machine is Dictionary or not machine.get("parts") is Array or not machine.get("lips") is Array or not machine.get("material") is String:
		return "machine: it needs a material, and lists of its parts and lips"
	for part: Variant in machine.parts:
		if not part is Dictionary or not PARTS.has(part.get("what")):
			return "machine.parts: each is one of %s" % ", ".join(PARTS.keys())
		for key: String in PARTS[part.what]:
			if not (part.get(key) is Array if key == "way" else part.get(key) is float):
				return "machine.parts: a %s needs a \"%s\"" % [part.what, key]
		for key: String in part:
			if key not in PARTS[part.what] and key not in MORE:
				return "machine.parts: a %s has no \"%s\"" % [part.what, key]
	for lip: Variant in machine.lips:
		if not lip is Dictionary or lip.size() != LIP.size() or not LIP.all(func(key: String) -> bool: return lip.get(key) is float):
			return "machine.lips: a lip needs numbers for %s, and nothing else" % ", ".join(LIP)
	return "" if ResourceLoader.exists(machine.material) and load(machine.material) is ShaderMaterial else "machine.material: %s is not a shader material" % machine.material


## Where the trunk [param tube] of the [param bark] is at a height: its middle.
static func middle_at(bark: Array, tube: Dictionary, up: float) -> Vector3:
	var last := _ring_middle(bark, tube, 0)
	for ring in range(1, tube.rings):
		var next := _ring_middle(bark, tube, ring)
		if next.y >= up:
			return last.lerp(next, clampf((up - last.y) / maxf(next.y - last.y, 0.001), 0.0, 1.0)) * Vector3(1, 0, 1) + Vector3.UP * up
		last = next
	return last * Vector3(1, 0, 1) + Vector3.UP * up


static func _ring_middle(bark: Array, tube: Dictionary, ring: int) -> Vector3:
	var middle := Vector3.ZERO
	for i: int in tube.columns:
		middle += bark[Mesh.ARRAY_VERTEX][tube.first + ring * (tube.columns + 1) + i] / tube.columns
	return middle


## The place on that trunk at a height, seen from its middle in the direction [param turn], in degrees; its middle where it isn't as high.
static func on_bark(bark: Array, tube: Dictionary, turn: float, up: float) -> Vector3:
	var from := middle_at(bark, tube, up)
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(turn))
	var vertices: PackedVector3Array = bark[Mesh.ARRAY_VERTEX]
	var across: int = tube.columns + 1
	var farthest := from
	for ring in int(tube.rings) - 1:
		for side in int(tube.columns):
			var a: int = tube.first + ring * across + side
			for corners: Array in [[a, a + across + 1, a + across], [a, a + 1, a + across + 1]]:
				var hit: Variant = Geometry3D.ray_intersects_triangle(from, way, vertices[corners[0]], vertices[corners[1]], vertices[corners[2]])
				if hit != null and from.distance_to(hit) > from.distance_to(farthest):
					farthest = hit
	return farthest


## The arrays of the metal of a [param machine] in a LOD, in the trunk [param tube] of the [param bark].
static func metal(machine: Dictionary, bark: Array, tube: Dictionary, lod: int) -> Array:
	var made := _Metal.new(lod)
	for part: Dictionary in machine.parts:
		made.chance.seed = hash(JSON.stringify(part))
		if part.what == "pipe":
			var way := PackedVector3Array()
			for at: Array in part.way:
				way.append(_place(bark, tube, at[0], at[1], at[2]))
			made.pipe(way, part.size)
			continue
		var stands := Transform3D(Basis(Vector3.UP, deg_to_rad(part.turn - 90.0 + part.get("yaw", 0.0))) * Basis(Vector3.RIGHT, deg_to_rad(part.get("tilt", 0.0)))
				* Basis(Vector3.BACK, deg_to_rad(part.get("roll", 0.0))), _place(bark, tube, part.turn, part.up, part.out))
		match part.what:
			"wheel":
				made.wheel(stands, part.size, int(part.teeth), int(part.spokes), part.thick, int(part.get("gone", 0.0)))
			"shaft":
				made.shaft(stands, part.long, part.size)
			"boiler":
				made.boiler(stands, part.long, part.size)
			"frame":
				made.frame(stands, Vector3(part.wide, part.high, part.deep), part.thick, part.feet)
	return made.arrays()


static func _place(bark: Array, tube: Dictionary, turn: float, up: float, out: float) -> Vector3:
	return middle_at(bark, tube, up) + Vector3.BACK.rotated(Vector3.UP, deg_to_rad(turn)) * out


## The lines of the [param lips] of a machine on the bark, each closed, with [param rows] pieces.
static func lip_line(lip: Dictionary, bark: Array, tube: Dictionary, rows: int) -> PackedVector3Array:
	var line := PackedVector3Array()
	var wide := maxf(on_bark(bark, tube, lip.turn, lip.up).distance_to(middle_at(bark, tube, lip.up)), 0.2)
	for row in rows + 1:
		var round_it := TAU * (row % rows) / rows
		# Fuller below, where it hangs, and never quite even.
		var up: float = lip.up + 0.5 * lip.high * sin(round_it) * (1.0 + 0.06 * sin(3.0 * round_it + lip.turn))
		var turn: float = lip.turn + rad_to_deg(0.5 * lip.wide * cos(round_it) * (1.0 + 0.1 * sin(2.0 * round_it + lip.up)) / wide)
		line.append(on_bark(bark, tube, turn, up))
	return line


## How much verdigris ran down to a [param place] of the bark from the [param lips], 0 to 1.
static func stained(place: Vector3, lips: Array, bark_middles: Array[Vector3]) -> float:
	var most := 0.0
	for i in lips.size():
		var lip: Dictionary = lips[i]
		var off := (place - bark_middles[i]) * Vector3(1, 0, 1)
		var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(lip.turn))
		if off.dot(way) < 0.0:
			continue
		var aside := absf(off.dot(Vector3.UP.cross(way)))
		var below: float = lip.up + 0.5 * lip.high - place.y
		most = maxf(most, (1.0 - smoothstep(0.35, 0.5, aside / (lip.wide + 0.5))) * smoothstep(-0.25, 0.1, below) * (1.0 - smoothstep(0.3, 1.0, (below - lip.high) / lip.runs)))
	return most


## Metal being put together, in one LOD.
class _Metal:
	var lod: int
	var chance := RandomNumberGenerator.new()
	var places := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	func _init(in_lod: int) -> void:
		lod = in_lod

	func arrays() -> Array:
		var found := []
		found.resize(Mesh.ARRAY_MAX)
		found[Mesh.ARRAY_VERTEX] = places
		found[Mesh.ARRAY_NORMAL] = normals
		found[Mesh.ARRAY_TEX_UV] = uvs
		found[Mesh.ARRAY_INDEX] = indices
		return found

	## Four corners in a row round it, which look [param out]; [param smooth] has the normals of the first two and the last two apart.
	func face(corners: Array[Vector3], out: Vector3, band: Band, smooth: Array[Vector3] = []) -> void:
		var across := (corners[1] - corners[0]).length()
		var along := (corners[3] - corners[0]).length()
		var flat := (corners[2] - corners[0]).cross(corners[3] - corners[1]).normalized()
		if flat == Vector3.ZERO:
			return
		if flat.dot(out) < 0.0:
			flat = -flat
		var first := places.size()
		# Somewhere in its band, wherever: no two pieces are worn alike.
		var room := 1.0 / BANDS - 0.02
		var wide := minf(across / TILE, room)
		var from := Vector2((float(band) / BANDS) + 0.01 + chance.randf() * (room - wide), chance.randf())
		for i in 4:
			places.append(corners[i])
			normals.append(flat if smooth.is_empty() else smooth[i])
			uvs.append(from + Vector2(wide if i in [1, 2] else 0.0, along / TILE if i > 1 else 0.0))
		# What looks at the camera goes round with the clock.
		var turns := (corners[1] - corners[0]).cross(corners[2] - corners[0]).dot(flat) > 0.0
		indices.append_array([first, first + 2, first + 1, first, first + 3, first + 2] if turns else [first, first + 1, first + 2, first, first + 2, first + 3])

	## A box in the middle of [param at].
	func box(at: Transform3D, size: Vector3, band: Band) -> void:
		for axis in 3:
			for way: float in [-1.0, 1.0]:
				var out := Vector3.ZERO
				out[axis] = way
				var u := Vector3.ZERO
				u[(axis + 1) % 3] = 0.5 * size[(axis + 1) % 3]
				var v := Vector3.ZERO
				v[(axis + 2) % 3] = 0.5 * size[(axis + 2) % 3]
				# The longer side goes along the texture.
				if u.length() > v.length():
					var other := u
					u = v
					v = other
				var middle := out * 0.5 * size[axis]
				face([at * (middle - u - v), at * (middle + u - v), at * (middle + u + v), at * (middle - u + v)], at.basis * out, band)

	## What is round about the x of [param at]: [param profile] is x and how far from there, from one end to the other.
	func lathe(at: Transform3D, profile: Array[Vector2], sides: int, band: Band) -> void:
		for i in profile.size() - 1:
			var a := profile[i]
			var b := profile[i + 1]
			var slope := Vector2(a.y - b.y, b.x - a.x).normalized()
			if a.is_equal_approx(b):
				continue
			for side in sides:
				var turns: Array[Vector3] = []
				for turn: float in [TAU * side / sides, TAU * (side + 1) / sides]:
					turns.append(Vector3(0, cos(turn), sin(turn)))
				var smooth: Array[Vector3] = []
				for turn: Vector3 in [turns[0], turns[1], turns[1], turns[0]]:
					smooth.append((at.basis * (Vector3.RIGHT * slope.x + turn * slope.y)).normalized())
				face([at * (Vector3.RIGHT * a.x + turns[0] * a.y), at * (Vector3.RIGHT * a.x + turns[1] * a.y), at * (Vector3.RIGHT * b.x + turns[1] * b.y), at * (Vector3.RIGHT * b.x + turns[0] * b.y)],
						at.basis * (Vector3.RIGHT * slope.x + (turns[0] + turns[1]) * 0.5 * slope.y), band, smooth)

	func wheel(at: Transform3D, size: float, teeth: int, spokes: int, thick: float, gone: int) -> void:
		var root := size * (1.0 - 2.2 / teeth)
		var inner := size * 0.74
		# Round the rim: a turn, how far out, and which tooth it is of.
		var around := PackedVector2Array()
		var missing := {}
		for i in gone:
			missing[chance.randi_range(0, teeth - 1)] = true
		if lod < 2:
			for tooth in teeth:
				var step := TAU / teeth
				var out := root if missing.has(tooth) else size
				around.append_array([Vector2(tooth * step, root), Vector2((tooth + 0.18) * step, out), Vector2((tooth + 0.5) * step, out), Vector2((tooth + 0.68) * step, root)])
		else:
			for side in 14:
				around.append(Vector2(TAU * side / 14.0, 0.5 * (root + size)))
		var half := 0.5 * thick
		for i in around.size():
			var one := around[i]
			var next := around[(i + 1) % around.size()]
			var ways: Array[Vector3] = [Vector3(cos(one.x), sin(one.x), 0), Vector3(cos(next.x), sin(next.x), 0)]
			var middle := ways[0] + ways[1]
			for side: float in [-half, half]:
				var z := Vector3.BACK * side
				face([at * (ways[0] * inner + z), at * (ways[0] * one.y + z), at * (ways[1] * next.y + z), at * (ways[1] * inner + z)], at.basis * z, Band.BRASS)
			# To the right of who goes round it against the clock.
			var over := (ways[1] * next.y - ways[0] * one.y).cross(Vector3.BACK)
			face([at * (ways[0] * one.y - Vector3.BACK * half), at * (ways[0] * one.y + Vector3.BACK * half), at * (ways[1] * next.y + Vector3.BACK * half), at * (ways[1] * next.y - Vector3.BACK * half)],
					at.basis * over, Band.BRASS)
			face([at * (ways[0] * inner - Vector3.BACK * half), at * (ways[0] * inner + Vector3.BACK * half), at * (ways[1] * inner + Vector3.BACK * half), at * (ways[1] * inner - Vector3.BACK * half)],
					at.basis * -middle, Band.BRASS)
		if lod < 2:
			# An edge on the rim, inside the teeth.
			for side: float in [-1.0, 1.0]:
				var flange := at * Transform3D(Basis(Vector3.UP, -0.5 * PI), Vector3.BACK * side * half)
				var ring: Array[Vector2] = [Vector2(0.0, 0.93 * root), Vector2(side * 0.3 * thick, 0.9 * root), Vector2(side * 0.3 * thick, 0.78 * root), Vector2(0.0, 0.75 * root)]
				lathe(flange, ring if side > 0.0 else _turned(ring), teeth if lod == 0 else 14, Band.BRASS)
		for spoke in spokes:
			var turn := TAU * (spoke + 0.3) / spokes
			box(at * Transform3D(Basis(Vector3.BACK, turn), Vector3.ZERO) * Transform3D(Basis(), Vector3(0.45 * size, 0, 0)), Vector3(0.62 * size, 0.15 * size, 0.55 * thick), Band.BRASS)
		var hub := at * Transform3D(Basis(Vector3.UP, -0.5 * PI), Vector3.ZERO)
		lathe(hub, [Vector2(-0.95 * thick, 0.0), Vector2(-0.95 * thick, 0.14 * size), Vector2(-0.6 * thick, 0.2 * size), Vector2(0.6 * thick, 0.2 * size), Vector2(0.95 * thick, 0.14 * size), Vector2(0.95 * thick, 0.0)], ROUND[lod] / 2 + 2, Band.BRASS)
		lathe(hub, [Vector2(-1.7 * thick, 0.0), Vector2(-1.7 * thick, 0.07 * size), Vector2(1.7 * thick, 0.07 * size), Vector2(1.7 * thick, 0.0)], THIN[lod], Band.IRON)

	static func _turned(profile: Array[Vector2]) -> Array[Vector2]:
		var back := profile.duplicate()
		back.reverse()
		return back

	func shaft(at: Transform3D, long: float, size: float) -> void:
		var half := 0.5 * long
		lathe(at, [Vector2(-half, 0.0), Vector2(-half, size), Vector2(half, size), Vector2(half, 0.0)], THIN[lod], Band.IRON)
		for along: float in [-half + 1.5 * size, half - 1.5 * size]:
			flange(at * Transform3D(Basis(), Vector3.RIGHT * along), size, Band.BRASS)

	## A collar round what is [param size] thick, along the x of [param at].
	func flange(at: Transform3D, size: float, band: Band) -> void:
		var wide := 0.6 * size + 0.03
		lathe(at, [Vector2(-wide, size), Vector2(-wide, 1.45 * size), Vector2(0.0, 1.6 * size), Vector2(wide, 1.45 * size), Vector2(wide, size)], THIN[lod], band)

	func pipe(way: PackedVector3Array, size: float) -> void:
		# Round its corners.
		var line := PackedVector3Array([way[0]])
		for i in range(1, way.size() - 1):
			var before := way[i] + (way[i - 1] - way[i]).limit_length(3.0 * size)
			var after := way[i] + (way[i + 1] - way[i]).limit_length(3.0 * size)
			for step in 4 if lod == 0 else 2:
				var t := step / (3.0 if lod == 0 else 1.0)
				line.append(before.lerp(way[i], t).lerp(way[i].lerp(after, t), t))
		line.append(way[-1])
		var side := Vector3.ZERO
		var rings: Array = []
		for i in line.size():
			var ahead := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
			side = side.slide(ahead).normalized() if i > 0 else ahead.cross(Vector3.UP if absf(ahead.y) < 0.8 else Vector3.RIGHT).normalized()
			var ring: Array[Vector3] = []
			for column in THIN[lod]:
				var turn := TAU * column / THIN[lod]
				ring.append(side * cos(turn) + ahead.cross(side) * sin(turn))
			rings.append(ring)
		for i in line.size() - 1:
			for column in THIN[lod]:
				var next := (column + 1) % THIN[lod]
				var a: Vector3 = rings[i][column]
				var b: Vector3 = rings[i][next]
				var c: Vector3 = rings[i + 1][next]
				var d: Vector3 = rings[i + 1][column]
				face([line[i] + a * size, line[i] + b * size, line[i + 1] + c * size, line[i + 1] + d * size], a + b, Band.COPPER, [a, b, c, d])
		for i in way.size():
			var ahead := (way[mini(i + 1, way.size() - 1)] - way[maxi(i - 1, 0)]).normalized()
			if i == 0 or i == way.size() - 1:
				var x := Basis(ahead, Vector3.UP.cross(ahead).normalized() if absf(ahead.y) < 0.9 else Vector3.RIGHT.cross(ahead).normalized(), Vector3.ZERO)
				x.z = x.x.cross(x.y)
				flange(Transform3D(x, way[i]), size, Band.BRASS)
				# Its open end is dark.
				var end: Array[Vector2] = [Vector2(0.62 * size + 0.03, 1.35 * size), Vector2(0.62 * size + 0.03, 0.0)]
				if i == 0:
					end = [Vector2(-0.62 * size - 0.03, 0.0), Vector2(-0.62 * size - 0.03, 1.35 * size)]
				lathe(Transform3D(x, way[i]), end, THIN[lod], Band.IRON)

	func boiler(at: Transform3D, long: float, size: float) -> void:
		var half := 0.5 * long
		var dome := 0.35 * size
		lathe(at, [Vector2(-half - dome, 0.0), Vector2(-half - 0.85 * dome, 0.45 * size), Vector2(-half - 0.45 * dome, 0.82 * size), Vector2(-half, size),
				Vector2(-half / 3.0, size), Vector2(half / 3.0, size), Vector2(half, size), Vector2(half + 0.45 * dome, 0.82 * size), Vector2(half + 0.85 * dome, 0.45 * size), Vector2(half + dome, 0.0)], ROUND[lod], Band.BRASS)
		for along: float in [-half, -half / 3.0, half / 3.0, half]:
			var band := at * Transform3D(Basis(), Vector3.RIGHT * along)
			lathe(band, [Vector2(-0.07, size), Vector2(-0.06, 1.045 * size), Vector2(0.06, 1.045 * size), Vector2(0.07, size)], ROUND[lod], Band.BRASS)
			for rivet in 16 if lod == 0 else 0:
				var turn := TAU * rivet / 16.0
				box(band * Transform3D(Basis(Vector3.RIGHT, turn), Vector3.ZERO) * Transform3D(Basis(), Vector3(0, 1.05 * size, 0)), Vector3(0.05, 0.035, 0.05), Band.BRASS)
		# The door of its fire, and a gauge over it.
		var door := at * Transform3D(Basis(), Vector3(half + 0.6 * dome, -0.12 * size, 0))
		lathe(door, [Vector2(0.0, 0.62 * size), Vector2(0.34 * dome, 0.6 * size), Vector2(0.42 * dome, 0.5 * size), Vector2(0.42 * dome, 0.0)], ROUND[lod], Band.BRASS)
		if lod < 2:
			box(door * Transform3D(Basis(Vector3.RIGHT, 0.5), Vector3(0.5 * dome, 0, 0)), Vector3(0.06, 0.12 * size, 1.15 * size), Band.IRON)
			var gauge := at * Transform3D(Basis(Vector3.BACK, 0.5 * PI), Vector3(half / 1.5, size, 0))
			lathe(gauge, [Vector2(0.0, 0.05), Vector2(0.16, 0.05)], THIN[lod], Band.BRASS)

	func frame(at: Transform3D, size: Vector3, thick: float, feet: float) -> void:
		var flat := 0.7 * thick
		for z: float in [-0.5, 0.5]:
			for y: float in [-0.5, 0.5]:
				box(at * Transform3D(Basis(), Vector3(0, y * size.y, z * size.z)), Vector3(size.x + thick, thick, flat), Band.BRASS)
			for x: float in [-0.5, 0.5]:
				# The posts go on below it, as the feet on which it stood.
				box(at * Transform3D(Basis(), Vector3(x * size.x, -0.5 * feet, z * size.z)), Vector3(thick, size.y - thick + feet, 0.9 * flat), Band.BRASS)
				box(at * Transform3D(Basis(), Vector3(x * size.x, -0.5 * size.y - feet, z * size.z)), Vector3(2.4 * thick, 0.35 * thick, 2.2 * thick), Band.IRON)
			if lod < 2:
				# A strut over each corner.
				for x: float in [-1.0, 1.0]:
					box(at * Transform3D(Basis(Vector3.BACK, x * 0.25 * PI), Vector3(x * (0.5 * size.x - 0.2 * size.y), -0.3 * size.y, z * size.z)), Vector3(0.55 * size.y, 0.5 * thick, 0.4 * thick), Band.BRASS)
		for x: float in [-0.5, 0.5]:
			for y: float in [-0.5, 0.5]:
				box(at * Transform3D(Basis(), Vector3(x * size.x, y * size.y, 0)), Vector3(0.8 * thick, 0.8 * thick, size.z), Band.IRON)
