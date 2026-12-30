extends RefCounted
## What only the magical trees of the Elderwood have (#455; docs/design/trees-and-foliage.md, "The trees that aren't of this earth"), for tools/generate_trees.gd, whose
## species files have it as:
##
## - [code]legs[/code]: the tree stands high on its roots, with nothing below it. Its [code]lift[/code] is how high its trunk begins, [code]depth[/code] how deep its feet stand in
##   the ground, and [code]under[/code] how far the bottom of the trunk hangs below its lift, and [code]rises[/code] how far above it the legs begin, in metres. [code]each[/code] is a list of the legs: which way one goes ([code]turn[/code], degrees), how far its
##   foot is from the middle ([code]reach[/code]), how [code]thick[/code] it is, how much higher than the lift its [code]knee[/code] pulls it, how far out that is ([code]out[/code]) and how far
##   out it comes down ([code]down[/code]), both against its reach, how far it bends to a side ([code]bend[/code]), and how many [code]toes[/code] it has. The legs are solid, the toes not.
## - [code]shimmer[/code]: a [code]material[/code] in the arch between a tree's two legs.
## - [code]drops[/code]: drops that hang from its twigs, each a point that turns to the camera: their [code]material[/code], how many ([code]count[/code]), and how large
##   ([code]size[/code], metres).
## - [code]coil[/code]: a trunk wound like a corkscrew (#456), with the generator's tree on its end, which begins [code]lift[/code] metres up. It is [code]thick[/code] at its foot (its radius), and goes
##   round [code]by[/code] metres from its middle, once every [code]each[/code] metres, [code]way[/code] 1 for one side and -1 for the other. It stands [code]depth[/code] deep in the ground, with [code]cords[/code]
##   that are wound round it, and as many [code]toes[/code].
## - [code]lamp[/code]: a lamp tree (#458): on the tip of the trunk a smooth knot of [code]material[/code], [code]size[/code] metres from its middle to its side, and so many [code]arms[/code] of
##   wood, [code]thick[/code] at their foot (the radius), that go [code]wide[/code] metres out and close again over it, [code]high[/code] metres above their foot, turned [code]twist[/code] degrees on their way.
##   [code]gapes[/code] is how far they stay open above, 0 to 1, and which share of them broke off is [code]broken[/code].

const MeshUtils := preload("res://addons/cosmo_tree_gen/core/mesh_utils.gd")

const LEGS_KEYS: Array[String] = ["lift", "depth", "under", "rises", "each"]
const LEG_KEYS: Array[String] = ["turn", "reach", "thick", "knee", "out", "down", "bend", "toes"]
const COIL_KEYS: Array[String] = ["lift", "depth", "thick", "by", "each", "way", "cords", "toes"]
const LAMP_KEYS: Array[String] = ["material", "size", "arms", "thick", "wide", "high", "twist", "gapes", "broken"]
const SHIMMER_KEYS: Array[String] = ["material"]
const DROP_KEYS: Array[String] = ["material", "count", "size"]
## The rows along a leg and the sides round it in each LOD.
const LEG_ROWS: Array[int] = [26, 14, 8]
const LEG_SIDES: Array[int] = [14, 9, 6]
## The rows on each turn of a coil in each LOD.
const COIL_ROWS: Array[int] = [16, 11, 7]
## The rows along an arm of a lamp tree in each LOD, the sides round it, and the rows and the sides of the knot.
const ARM_ROWS: Array[int] = [14, 9, 6]
const ARM_SIDES: Array[int] = [7, 5, 3]
const KNOT_ROWS: Array[int] = [14, 9, 6]
const KNOT_SIDES: Array[int] = [20, 12, 8]
## The arch of the shimmer: so many rows from its top to the ground.
const ARCH_ROWS := 14
const ACROSS := 6
## Which share of the drops each LOD has, and how much larger they are.
const DROPS: Array[Vector2] = [Vector2(1.0, 1.0), Vector2(0.7, 1.12), Vector2(0.45, 1.3)]
## A drop hangs from what is no thicker than this, in metres (its radius).
const TWIG := 0.014


## What is wrong with the [param legs] of a species, or "".
static func wrong_with(legs: Variant) -> String:
	if not legs is Dictionary or not LEGS_KEYS.all(func(key: String) -> bool: return legs.get(key) is Array if key == "each" else legs.get(key) is float):
		return "legs: they need numbers for lift, depth, under and rises, and a list of each"
	for leg: Variant in legs.each:
		if not leg is Dictionary or not LEG_KEYS.all(func(key: String) -> bool: return leg.get(key) is float) or leg.size() != LEG_KEYS.size():
			return "legs.each: a leg needs numbers for %s, and nothing else" % ", ".join(LEG_KEYS)
	return "" if legs.each.size() > 1 else "legs.each: it takes two to stand"


## Raises [param tree] as high as its [param legs], or its coil, are. [param change_surface] is _change_surface() of generate_trees.gd.
static func raise(tree: Node3D, legs: Dictionary, change_surface: Callable) -> void:
	var up := Vector3.UP * float(legs.lift)
	for lod in LEG_ROWS.size():
		for named: String in ["bark", "foliage"]:
			change_surface.call(tree, lod, named, func(arrays: Array) -> Array:
				arrays[Mesh.ARRAY_VERTEX] = Transform3D(Basis.IDENTITY, up) * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
				return arrays)
	for solid: CollisionShape3D in tree.find_children("*", "CollisionShape3D", true, false):
		var shape := solid.shape as ConcavePolygonShape3D
		shape.set_faces(Transform3D(Basis.IDENTITY, up) * shape.get_faces())


## Gives [param tree], which is raised, its [param legs], in its bark in every LOD and in its collider. [param bark] is that of LOD0, and [param tube] what
## generate_trees.gd says of its trunk in bark_tubes(). [param density] is how many repeats of the bark a metre has. Returns the middle of each leg.
static func add_legs(tree: Node3D, legs: Dictionary, chance_seed: int, density: float, bark: Array, tube: Dictionary, change_surface: Callable) -> Array[PackedVector3Array]:
	var foot := _ring(bark, tube, 0)
	for lod in LEG_ROWS.size():
		var some := _joined([_bottom(legs, foot, density)] + _pieces(legs, foot, chance_seed, density, LEG_ROWS[lod], LEG_SIDES[lod], lod < 2))
		change_surface.call(tree, lod, "bark", func(arrays: Array) -> Array: return _joined([arrays, some]))
	var solid := _joined([_bottom(legs, foot, density)] + _pieces(legs, foot, chance_seed, density, LEG_ROWS[1], LEG_SIDES[1], false))
	var more := PackedVector3Array()
	for i: int in solid[Mesh.ARRAY_INDEX]:
		more.append(solid[Mesh.ARRAY_VERTEX][i])
	for one: CollisionShape3D in tree.find_children("*", "CollisionShape3D", true, false):
		var faces := one.shape as ConcavePolygonShape3D
		faces.set_faces(faces.get_faces() + more)
	var lines: Array[PackedVector3Array] = []
	for leg: Dictionary in legs.each:
		lines.append(leg_line(legs, leg, foot, LEG_ROWS[0]))
	return lines


## Gives [param tree], which is raised, its [param coil], as [method add_legs] does its legs.
static func add_coil(tree: Node3D, coil: Dictionary, chance_seed: int, density: float, bark: Array, tube: Dictionary, change_surface: Callable) -> void:
	var foot := _ring(bark, tube, 0)
	for lod in COIL_ROWS.size():
		var some := _joined(_coiled(coil, foot, chance_seed, density, COIL_ROWS[lod], LEG_SIDES[lod], lod < 2))
		change_surface.call(tree, lod, "bark", func(arrays: Array) -> Array: return _joined([arrays, some]))
	var solid := _joined(_coiled(coil, foot, chance_seed, density, COIL_ROWS[1], LEG_SIDES[1], false))
	var more := PackedVector3Array()
	for i: int in solid[Mesh.ARRAY_INDEX]:
		more.append(solid[Mesh.ARRAY_VERTEX][i])
	for one: CollisionShape3D in tree.find_children("*", "CollisionShape3D", true, false):
		var faces := one.shape as ConcavePolygonShape3D
		faces.set_faces(faces.get_faces() + more)


## The middle of a [param coil], from below the ground up into the trunk whose lower end is [param foot], with so many [param rows] on a turn.
static func coil_line(coil: Dictionary, foot: Dictionary, rows: int) -> PackedVector3Array:
	var line := PackedVector3Array()
	var high: float = coil.lift + coil.depth + 0.3
	var turns: float = high / coil.each
	var count := ceili(turns * rows)
	for row in count + 1:
		var t := float(row) / count
		var y: float = t * high - coil.depth
		# It leans out of the ground, and comes back to the middle below its crown.
		var wide: float = coil.by * smoothstep(-0.4 * coil.each, 0.5 * coil.each, y) * smoothstep(coil.lift + 0.3, coil.lift - 0.75 * coil.each, y)
		# Every turn a little closer than the one below it.
		var turn: float = coil.way * TAU * turns * pow(t, 1.12)
		line.append((foot.middle as Vector3) * Vector3(1, 0, 1) * smoothstep(0.0, coil.lift, y) + Vector3(wide * cos(turn), y, wide * sin(turn)))
	return line


static func _coiled(coil: Dictionary, foot: Dictionary, chance_seed: int, density: float, rows: int, sides: int, has_toes: bool) -> Array:
	var chance := RandomNumberGenerator.new()
	chance.seed = chance_seed + 457
	var line := coil_line(coil, foot, rows)
	var wide := PackedFloat32Array()
	for place in line:
		wide.append(lerpf(coil.thick, foot.wide, clampf(place.y / coil.lift, 0.0, 1.0)) + 0.55 * coil.thick * smoothstep(0.9, -0.1, place.y))
	var pieces := [_swept(line, wide, sides, density, chance_seed)]
	if not has_toes:
		return pieces
	var first := 0
	while line[first].y < 0.05:
		first += 1
	for cord in int(coil.cords):
		var from: float = TAU * cord / coil.cords + chance.randf_range(-0.4, 0.4)
		var cord_line := PackedVector3Array()
		var cord_wide := PackedFloat32Array()
		var share := chance.randf_range(0.3, 0.42)
		for row in range(maxi(first - 2, 1), line.size() - 1):
			var ahead := (line[row + 1] - line[row - 1]).normalized()
			# Wound round it as the strands of a rope, and the other way than it goes itself.
			var out := ahead.cross(Vector3.UP.cross(ahead).normalized()).rotated(ahead, from - coil.way * 0.24 * TAU * row / rows)
			cord_line.append(line[row] + out * wide[row] * 0.86)
			cord_wide.append(wide[row] * share)
		pieces.append(_swept(cord_line, cord_wide, maxi(sides / 2, 4), density, chance_seed + 13 * cord + 5))
	# The toes go round too, as if the ground had been turned with it.
	for toe in int(coil.toes):
		var turn: float = TAU * (toe + chance.randf_range(-0.25, 0.25)) / coil.toes
		var long: float = coil.thick * chance.randf_range(3.6, 5.5)
		var toe_line := PackedVector3Array()
		var toe_wide := PackedFloat32Array()
		var toe_rows := maxi(rows / 2, 5)
		var middle := line[first] * Vector3(1, 0, 1)
		for row in toe_rows + 1:
			var t := float(row) / toe_rows
			var out := Vector3.RIGHT.rotated(Vector3.UP, turn - coil.way * 1.3 * t)
			toe_line.append(middle + out * lerpf(0.5 * coil.thick, long, t) + Vector3.UP * lerpf(0.75 * coil.thick, -0.16, sqrt(t)))
			toe_wide.append(coil.thick * lerpf(0.55, 0.13, sqrt(t)))
		pieces.append(_swept(toe_line, toe_wide, maxi(sides / 2 + 1, 4), density, chance_seed + toe * 7))
	return pieces


## The middle of a ring of the trunk, how far its bark is from there, and its places, the first again at the end.
static func _ring(bark: Array, tube: Dictionary, ring: int) -> Dictionary:
	var vertices: PackedVector3Array = bark[Mesh.ARRAY_VERTEX]
	var middle := Vector3.ZERO
	for i: int in tube.columns:
		middle += vertices[tube.first + ring * (tube.columns + 1) + i] / tube.columns
	var wide := 0.0
	for i: int in tube.columns:
		wide += vertices[tube.first + ring * (tube.columns + 1) + i].distance_to(middle) / tube.columns
	return {"middle": middle, "wide": wide, "round": vertices.slice(tube.first + ring * (tube.columns + 1), tube.first + (ring + 1) * (tube.columns + 1))}


## The middle of a [param leg], from the trunk, whose lower end is [param foot], to below the ground, in so many [param rows].
static func leg_line(legs: Dictionary, leg: Dictionary, foot: Dictionary, rows: int) -> PackedVector3Array:
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(leg.turn))
	var side := Vector3.UP.cross(way)
	var lift: float = legs.lift
	var from := (foot.middle as Vector3) * Vector3(1, 0, 1) + Vector3.UP * (lift + float(legs.rises)) + way * 0.25 * float(foot.wide)
	var knee: Vector3 = way * (leg.reach * leg.out) + Vector3.UP * (lift + leg.knee)
	var shin: Vector3 = way * (leg.reach * leg.down) + Vector3.UP * (0.5 * lift)
	var to := way * float(leg.reach) - Vector3.UP * float(legs.depth)
	var line := PackedVector3Array()
	for row in rows + 1:
		var t := float(row) / rows
		line.append(from.bezier_interpolate(knee, shin, to, t) + side * (leg.bend * sin(PI * t) + 0.1 * sin(t * 9.0 + leg.turn)))
	return line


static func _pieces(legs: Dictionary, foot: Dictionary, chance_seed: int, density: float, rows: int, sides: int, has_toes: bool) -> Array:
	var chance := RandomNumberGenerator.new()
	chance.seed = chance_seed + 455
	var pieces := []
	for leg: Dictionary in legs.each:
		var line := leg_line(legs, leg, foot, rows)
		var wide := PackedFloat32Array()
		for place in line:
			var t := float(wide.size()) / rows
			# It swells where it leaves the trunk, and again where it comes to the ground.
			wide.append(leg.thick * (lerpf(1.45, 0.88, smoothstep(0.0, 0.5, t)) + 0.5 * smoothstep(1.1, -0.1, place.y)))
		# It ends round, where it comes out on the other side of a trunk that is thinner.
		var back := (line[0] - line[1]).normalized()
		var closed := PackedVector3Array([line[0] + back * 0.5 * wide[0], line[0] + back * 0.36 * wide[0]]) + line
		pieces.append(_swept(closed, PackedFloat32Array([0.02, 0.7 * wide[0]]) + wide, sides, density, chance_seed + int(leg.turn)))
		if not has_toes:
			continue
		# Thinner ones grew along it, and round it.
		for cord in 2:
			var from := chance.randf_range(0.0, TAU)
			var round_it := chance.randf_range(1.6, 3.4) * (1.0 if cord == 0 else -1.0)
			var cord_line := PackedVector3Array()
			var cord_wide := PackedFloat32Array()
			for row in range(roundi(rows * 0.12), line.size()):
				var t := float(row) / rows
				var ahead := (line[mini(row + 1, line.size() - 1)] - line[row - 1]).normalized()
				var out := ahead.cross(Vector3.UP.cross(ahead).normalized()).rotated(ahead, from + round_it * t)
				cord_line.append(line[row] + out * wide[row] * lerpf(0.8, 0.98, t))
				cord_wide.append(leg.thick * chance.randf_range(0.27, 0.36))
			pieces.append(_swept(cord_line, cord_wide, maxi(sides / 2, 4), density, chance_seed + 11 * cord + int(leg.turn)))
		var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(leg.turn))
		var ankle := line[-1]
		for i in range(line.size() - 1, 0, -1):
			if line[i - 1].y > 0.5:
				ankle = line[i - 1].lerp(line[i], (line[i - 1].y - 0.5) / (line[i - 1].y - line[i].y))
				break
		for toe in int(leg.toes):
			# Round its outer side.
			var turn: float = lerpf(-1.5, 1.5, (toe + 0.5) / leg.toes) + chance.randf_range(-0.25, 0.25)
			var out := way.rotated(Vector3.UP, turn)
			var long: float = leg.thick * chance.randf_range(4.0, 7.5)
			var toe_line := PackedVector3Array()
			var toe_wide := PackedFloat32Array()
			var toe_rows := maxi(rows / 2, 4)
			for row in toe_rows + 1:
				var t := float(row) / toe_rows
				toe_line.append((ankle + Vector3.UP * 0.15).bezier_interpolate(Vector3(ankle.x, 0.08, ankle.z) + out * 0.3 * long, Vector3(ankle.x, 0.1, ankle.z) + out * 0.65 * long, Vector3(ankle.x, -0.25, ankle.z) + out * long, t)
						+ Vector3.UP.cross(out) * 0.09 * long * sin(t * 6.0 + toe * 2.0) * t)
				toe_wide.append(leg.thick * lerpf(0.6, 0.14, sqrt(t)))
			pieces.append(_swept(toe_line, toe_wide, maxi(sides / 2 + 1, 4), density, chance_seed + toe * 7))
	return pieces


## The bottom of the trunk, which one sees from below: from its lowest ring on it closes, round and uneven.
static func _bottom(legs: Dictionary, foot: Dictionary, density: float) -> Array:
	var places := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var around: PackedVector3Array = foot.round
	var rows := 7
	var repeats := maxi(1, roundi(TAU * foot.wide * density))
	for row in rows + 1:
		var turn := 0.5 * PI * row / rows
		for column in around.size():
			# Lower at one side than at the other, as roots grow.
			var lower: float = legs.under * sin(turn) * (1.0 + 0.3 * sin(TAU * column / (around.size() - 1.0) * 2.0 + 1.0) * cos(turn))
			places.append((foot.middle as Vector3).lerp(around[column], cos(turn)) + Vector3.DOWN * lower)
			uvs.append(Vector2(repeats * float(column) / (around.size() - 1), -turn * foot.wide * density))
			if row > 0 and column > 0:
				var a := places.size() - 1
				indices.append_array([a, a - around.size() - 1, a - 1, a, a - around.size(), a - around.size() - 1])
	return _surface(places, uvs, indices)


## A tube along [param line], so [param wide] at each of its places, uneven as wood that grew for long. One that is [param closed] ends where it began.
static func _swept(line: PackedVector3Array, wide: PackedFloat32Array, sides: int, density: float, noise_seed: int, closed := false) -> Array:
	var uneven := FastNoiseLite.new()
	uneven.frequency = 0.8
	uneven.seed = noise_seed
	var girth := 0.0
	for one in wide:
		girth += TAU * one / wide.size()
	var repeats := maxi(1, roundi(girth * density))
	var places := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var side := Vector3.ZERO
	var along := 0.0
	for row in line.size():
		var ahead := (line[mini(row + 1, line.size() - 1)] - line[maxi(row - 1, 0)]).normalized()
		if closed and row in [0, line.size() - 1]:
			ahead = (line[1] - line[-2]).normalized()
		if row == 0:
			side = ahead.cross(Vector3.FORWARD if absf(ahead.z) < 0.8 else Vector3.RIGHT).normalized()
		else:
			side = side.slide(ahead).normalized()
			along += line[row].distance_to(line[row - 1])
		var other := ahead.cross(side)
		for column in sides + 1:
			var turn := TAU * (column % sides) / sides
			var out := side * cos(turn) + other * sin(turn)
			# Cords that run along it, and lumps.
			var lumps := 0.34 * uneven.get_noise_3d(cos(turn) * 2.2, sin(turn) * 2.2, along * 0.45) + 0.16 * uneven.get_noise_3dv(line[row] + out * wide[row] * 3.0)
			places.append(line[row] + out * wide[row] * (1.0 + lumps))
			uvs.append(Vector2(repeats * float(column) / sides, along * density))
	if closed:
		# What the side turned on its way round is less than one sees.
		for column in sides + 1:
			places[places.size() - sides - 1 + column] = places[column]
	for row in line.size() - 1:
		for column in sides:
			var a := row * (sides + 1) + column
			indices.append_array([a, a + sides + 1, a + sides + 2, a, a + sides + 2, a + 1])
	return _surface(places, uvs, indices)


static func _surface(places: PackedVector3Array, uvs: PackedVector2Array, indices: PackedInt32Array) -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = places
	arrays[Mesh.ARRAY_NORMAL] = MeshUtils._smooth_normals(places, indices)
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


## The arrays of several surfaces as one.
static func _joined(pieces: Array) -> Array:
	var joined := []
	joined.resize(Mesh.ARRAY_MAX)
	var places := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for piece: Array in pieces:
		var first := places.size()
		places.append_array(piece[Mesh.ARRAY_VERTEX])
		normals.append_array(piece[Mesh.ARRAY_NORMAL])
		uvs.append_array(piece[Mesh.ARRAY_TEX_UV])
		for i: int in piece[Mesh.ARRAY_INDEX]:
			indices.append(first + i)
	joined[Mesh.ARRAY_VERTEX] = places
	joined[Mesh.ARRAY_NORMAL] = normals
	joined[Mesh.ARRAY_TEX_UV] = uvs
	joined[Mesh.ARRAY_INDEX] = indices
	return joined


## The arrays of what shimmers between the two [param legs]: a sheet in the arch, whose UV is how far one is from the wood, in metres, and how far along the arch.
static func shimmer(legs: Dictionary, bark: Array, tube: Dictionary) -> Array:
	var foot := _ring(bark, tube, 0)
	var lines: Array[PackedVector3Array] = []
	for leg: Dictionary in legs.each.slice(0, 2):
		lines.append(leg_line(legs, leg, foot, 60))
	var top: float = legs.lift - legs.under
	var places := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for row in ARCH_ROWS + 1:
		# Closer to each other at the top, where the arch is round.
		var y := lerpf(top, -0.4, pow(float(row) / ARCH_ROWS, 1.6))
		var ends := PackedVector3Array()
		for line in lines:
			var at := line[-1]
			for i in range(line.size() - 1, 0, -1):
				if line[i - 1].y > y:
					at = line[i - 1].lerp(line[i], (line[i - 1].y - y) / maxf(line[i - 1].y - line[i].y, 0.001))
					break
			ends.append(Vector3(at.x, y, at.z))
		for column in ACROSS + 1:
			var share := float(column) / ACROSS
			places.append(ends[0].lerp(ends[1], share))
			normals.append(Vector3.BACK)
			uvs.append(Vector2(maxf(minf(share, 1.0 - share) * ends[0].distance_to(ends[1]) - legs.each[0].thick, 0.0), y))
			if row > 0 and column > 0:
				var a := places.size() - 1
				indices.append_array([a, a - 1, a - ACROSS - 2, a, a - ACROSS - 2, a - ACROSS - 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = places
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


## The arrays of the drops on the twigs of [param tubes] in the [param bark] of LOD0, for each LOD: four corners in the middle of each, which the shader moves apart. UV says
## which corner it is, and UV2 how large the drop is and a chance of its own.
static func drops(how: Dictionary, bark: Array, tubes: Array[Dictionary], chance_seed: int) -> Array[Array]:
	var chance := RandomNumberGenerator.new()
	chance.seed = chance_seed + 456
	var vertices: PackedVector3Array = bark[Mesh.ARRAY_VERTEX]
	# The pieces of the twigs: from, to.
	var pieces: Array[PackedVector3Array] = []
	var longs := PackedFloat32Array()
	for tube: Dictionary in tubes.slice(1):
		for ring in tube.rings - 1:
			var here := _ring(bark, tube, ring)
			if here.wide > TWIG:
				continue
			var next: Vector3 = _ring(bark, tube, ring + 1).middle
			pieces.append(PackedVector3Array([here.middle, next]))
			longs.append(next.distance_to(here.middle))
	var all: Array[Array] = []
	for i in int(how.count) if not pieces.is_empty() else 0:
		var piece := pieces[chance.rand_weighted(longs)]
		var size: float = how.size * chance.randf_range(0.6, 1.35)
		all.append([piece[0].lerp(piece[1], chance.randf()) + Vector3.DOWN * chance.randf_range(0.04, 0.24), size, chance.randf()])
	var found: Array[Array] = []
	for lod in DROPS.size():
		var places := PackedVector3Array()
		var normals := PackedVector3Array()
		var uvs := PackedVector2Array()
		var others := PackedVector2Array()
		var indices := PackedInt32Array()
		for one in all.slice(0, ceili(all.size() * DROPS[lod].x)):
			var first := places.size()
			for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				places.append(one[0])
				normals.append(Vector3.UP)
				uvs.append(corner)
				others.append(Vector2(one[1] * DROPS[lod].y, one[2]))
			indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = places
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_TEX_UV2] = others
		arrays[Mesh.ARRAY_INDEX] = indices
		found.append(arrays)
	return found


## Gives [param tree] its [param lamp]: the arms in its bark, in every LOD. [param tube] is its trunk in the [param bark] of LOD0. Returns the arrays of the knot in each LOD.
static func add_lamp(tree: Node3D, lamp: Dictionary, chance_seed: int, density: float, bark: Array, tube: Dictionary, change_surface: Callable) -> Array[Array]:
	var tip := _ring(bark, tube, tube.rings - 2)
	var below := _ring(bark, tube, tube.rings - 3)
	var knots: Array[Array] = []
	var up: Vector3 = ((tip.middle as Vector3) - (below.middle as Vector3)).normalized().slerp(Vector3.UP, 0.6)
	for lod in ARM_ROWS.size():
		var arms := _joined(_arms(lamp, tip, up, chance_seed, density, ARM_ROWS[lod], ARM_SIDES[lod]))
		change_surface.call(tree, lod, "bark", func(arrays: Array) -> Array: return _joined([arrays, arms]))
		knots.append(_knot(lamp, tip, up, chance_seed, KNOT_ROWS[lod], KNOT_SIDES[lod]))
	return knots


## The arms of a [param lamp] on the [param tip] of its trunk, and the collar that they grow out of.
static func _arms(lamp: Dictionary, tip: Dictionary, up: Vector3, chance_seed: int, density: float, rows: int, sides: int) -> Array:
	var chance := RandomNumberGenerator.new()
	chance.seed = chance_seed + 458
	var size: float = lamp.size
	var foot: Vector3 = tip.middle
	var side := up.cross(Vector3.FORWARD).normalized()
	# The trunk swells below the knot, as wood does round what it holds.
	var pieces := [_swept(PackedVector3Array([foot - up * 1.3 * size, foot - up * 0.7 * size, foot - up * 0.2 * size, foot + up * 0.12 * size, foot + up * 0.3 * size]),
			PackedFloat32Array([0.9 * tip.wide, 1.25 * tip.wide, maxf(1.9 * tip.wide, 0.5 * size), maxf(1.8 * tip.wide, 0.5 * size), 0.02]), sides + 2, density, chance_seed)]
	for arm in int(lamp.arms):
		var turn: float = TAU * (arm + chance.randf_range(-0.14, 0.14)) / lamp.arms
		var wide: float = lamp.wide * chance.randf_range(0.9, 1.12)
		var high: float = lamp.high * chance.randf_range(0.9, 1.14)
		var ends := chance.randf_range(0.35, 0.6) if chance.randf() < lamp.broken else 1.0
		var line := PackedVector3Array()
		var thick := PackedFloat32Array()
		for row in rows + 1:
			var t: float = ends * row / rows
			# Out from below the knot, up past it, and in again over it.
			var out := wide * pow(sin(PI * minf(0.12 + 0.88 * t, 1.0)), 0.75) * lerpf(1.0, 0.92, t)
			out = maxf(out, wide * lerpf(0.1, 0.75, lamp.gapes) * smoothstep(0.5, 1.0, t))
			var round_it := side.rotated(up, turn + deg_to_rad(lamp.twist) * t)
			line.append(foot + round_it * out + up * (high * t - 0.35 * size * (1.0 - t)))
			thick.append(lamp.thick * lerpf(1.0, 0.24, pow(t, 0.8)) * (1.0 + 0.12 * sin(t * 13.0 + 2.0 * arm)))
		thick[-1] = 0.004 if ends == 1.0 else 0.6 * thick[-1]
		pieces.append(_swept(line, thick, sides, density, chance_seed + 17 * arm))
		# A small twig that did not close.
		for twig in 1 if ends == 1.0 else 0:
			var at := clampi(roundi(rows * chance.randf_range(0.35, 0.75)), 1, rows - 1)
			var way := (line[at + 1] - line[at - 1]).normalized().slerp((line[at] - foot).slide(up).normalized().rotated(up, chance.randf_range(-0.8, 0.8)), 0.42)
			var long := chance.randf_range(0.09, 0.2)
			var twig_line := PackedVector3Array()
			var twig_thick := PackedFloat32Array()
			for row in 4:
				twig_line.append(line[at] + way * long * row / 3.0 + up * 0.05 * pow(row / 3.0, 2.0))
				twig_thick.append(thick[at] * lerpf(0.6, 0.12, row / 3.0))
			pieces.append(_swept(twig_line, twig_thick, maxi(sides - 2, 3), density, chance_seed + 17 * arm + twig))
	return pieces


## The knot of a [param lamp]: round, a little higher than wide, with shallow furrows that wind up it. Its UV goes round it once and up it once.
static func _knot(lamp: Dictionary, tip: Dictionary, up: Vector3, chance_seed: int, rows: int, sides: int) -> Array:
	var uneven := FastNoiseLite.new()
	uneven.seed = chance_seed
	uneven.frequency = 0.9
	var size: float = lamp.size
	var middle: Vector3 = tip.middle + up * 1.12 * size
	var side := up.cross(Vector3.FORWARD).normalized()
	var other := up.cross(side)
	var places := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for row in rows + 1:
		var tall := PI * row / rows
		for column in sides + 1:
			var turn := TAU * (column % sides) / sides
			var out := (side * cos(turn) + other * sin(turn)) * sin(tall) - up * cos(tall)
			var furrow := 0.035 * sin(5.0 * turn + 3.0 * tall) * sin(tall)
			places.append(middle + out * size * (1.0 + furrow + 0.16 * uneven.get_noise_3dv(out * 1.3)) + up * (out.dot(up) * 0.16 * size))
			uvs.append(Vector2(float(column) / sides, 1.0 - float(row) / rows))
	for row in rows:
		for column in sides:
			var a := row * (sides + 1) + column
			indices.append_array([a, a + sides + 1, a + sides + 2, a, a + sides + 2, a + 1])
	return _surface(places, uvs, indices)
