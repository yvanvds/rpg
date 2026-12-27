class_name StrewnMeshes
extends RefCounted
## The shapes of what lies on the ground (#337; docs/design/world-building.md, "What lies on the ground"): pebbles, shells,
## washed-up wood and weed, each made here, with few triangles. [StrewnField] draws them, in the
## colours and sizes that data/world/strewn.json gives.
##
## Each is 1 m long, along x, and stands on y = 0. ARRAY_CUSTOM0 of a vertex is: how light it is (0.5 as its colour is), how much
## light gets there, how much it is of wood (which has a grain along x, and bends), and how high up in its shape it is, 0 to 1.

## The shapes by name -> the first of their meshes in [method all], and how many there are of it.
const SHAPES := {"pebble": [0, 1], "fan_shell": [1, 1], "spiral_shell": [2, 1], "driftwood": [3, 2], "seaweed": [5, 1], "twig": [6, 1]}
const COUNT := 7
## Those that are large enough to throw a shadow that one sees: driftwood.
const SHADOWS: Array[int] = [3, 4]


static func all() -> Array[ArrayMesh]:
	return [_pebble(), _fan_shell(), _spiral_shell(), _driftwood(), _root_wood(), _seaweed(), _twig()]


## Worn round, and flat, as water leaves them.
static func _pebble() -> ArrayMesh:
	var made := _Maker.new()
	made.take(BrookStones.rock(1, 1))
	for i in made.places.size():
		var way := made.places[i].normalized()
		made.places[i] = way.lerp(made.places[i], 0.25) * Vector3(1.0, 0.55, 0.76)
	return made.mesh()


## Half of a cockle, that lies on its rim: ribs from the hinge to a wavy edge.
static func _fan_shell() -> ArrayMesh:
	const RIBS := 9
	const ROWS := 4
	var made := _Maker.new()
	for row in ROWS + 1:
		var out := pow(float(row) / ROWS, 0.8)
		for i in 2 * RIBS + 1:
			var side := float(i) / RIBS - 1.0
			var rib := 1.0 if i % 2 == 1 else 0.0
			var angle := side * 1.35
			# The fan is widest halfway, and round at its end.
			var far := out * (1.0 - 0.13 * side * side) * (1.0 + 0.035 * rib)
			var high := 0.36 * sin(PI * minf(0.16 + 0.84 * out, 1.0)) * cos(1.25 * side) + 0.02 * rib * out
			made.add(Vector3(sin(angle) * far * 0.72, maxf(high, 0.0), cos(angle) * far), 0.42 + 0.2 * rib - 0.16 * float(row % 2 == 1), 0.72 + 0.28 * rib)
	made.weave(ROWS, 2 * RIBS + 1, false)
	return made.mesh()


## A whelk: a cone in whorls, on its side.
static func _spiral_shell() -> ArrayMesh:
	const ROUND := 8
	const ROWS := 13
	const WHORLS := 4.0
	var made := _Maker.new()
	for row in ROWS + 1:
		var along := float(row) / ROWS
		for i in ROUND:
			var angle := TAU * i / ROUND
			var turn := fposmod((1.0 - pow(1.0 - along, 1.5)) * WHORLS + float(i) / ROUND, 1.0)
			var bulge := sin(PI * turn)
			var wide := 0.31 * pow(1.0 - along, 0.85) * (0.72 + 0.34 * bulge) * smoothstep(-0.12, 0.2, along)
			made.add(Vector3(along, wide * cos(angle), wide * sin(angle)), 0.36 + 0.24 * bulge, 0.6 + 0.4 * bulge)
	made.weave(ROWS, ROUND, true)
	return made.mesh()


## A branch that the sea wore smooth, with stubs.
static func _driftwood() -> ArrayMesh:
	var random := _random(1)
	var made := _Maker.new()
	var line := _wander(random, Vector3(-0.5, 0, 0), Vector3(0.5, 0.0, 0.05), 8, 0.035)
	made.branch(line, 0.043, 0.017, 7, random)
	made.branch(_wander(random, line[3], line[3] + Vector3(0.13, 0.06, 0.12), 3, 0.01), 0.022, 0.012, 5, random)
	made.branch(_wander(random, line[5], line[5] + Vector3(0.09, 0.03, -0.1), 2, 0.006), 0.017, 0.009, 5, random)
	return made.mesh()


## The foot of a small tree, with what is left of its roots.
static func _root_wood() -> ArrayMesh:
	var random := _random(5)
	var made := _Maker.new()
	var line := _wander(random, Vector3(-0.32, 0.03, 0), Vector3(0.5, 0.0, -0.04), 6, 0.03)
	made.branch(line, 0.05, 0.03, 8, random)
	for end: Vector3 in [Vector3(-0.42, 0.09, 0.09), Vector3(-0.5, 0.0, -0.09), Vector3(-0.45, -0.02, 0.12), Vector3(-0.5, 0.08, 0.02), Vector3(-0.36, 0.1, -0.08)]:
		made.branch(_wander(random, line[0].lerp(line[1], 0.2), end, 4, 0.02), 0.034, 0.012, 5, random)
	return made.mesh()


## A heap of dried weed: flat ribbons over and under each other.
static func _seaweed() -> ArrayMesh:
	const PARTS := 6
	var random := _random(7)
	var made := _Maker.new()
	for ribbon in 26:
		var heading := random.randf_range(-0.8, 0.8) + (PI if ribbon % 2 == 1 else 0.0)
		var at := Vector2(random.randfn() * 0.17, random.randfn() * 0.1)
		var curl := random.randf_range(-0.55, 0.55)
		var wide := random.randf_range(0.016, 0.042)
		var top := random.randf_range(0.015, 0.085)
		var tone := random.randf_range(0.3, 0.72)
		var first := made.places.size()
		for part in PARTS + 1:
			var along := float(part) / PARTS
			var side := Vector2.from_angle(heading + PI / 2.0) * wide * (1.0 - 0.55 * along) * (1.25 if part % 2 == 1 else 0.8)
			var high := top * sin(PI * clampf(along * 1.1, 0.0, 1.0)) * (1.0 + 0.4 * sin(5.0 * along + ribbon))
			made.add(Vector3(at.x + side.x, high + 0.012, at.y + side.y), tone, 0.5 + 0.5 * high / 0.085)
			made.add(Vector3(at.x - side.x, high - 0.004, at.y - side.y), tone - 0.12, 0.5 + 0.5 * high / 0.085)
			at += Vector2.from_angle(heading) * 0.075
			heading += curl + random.randf_range(-0.3, 0.3)
		made.weave(PARTS, 2, false, first)
	return made.mesh()


static func _twig() -> ArrayMesh:
	var random := _random(12)
	var made := _Maker.new()
	var line := _wander(random, Vector3(-0.5, 0, 0), Vector3(0.5, 0.02, 0.03), 6, 0.03)
	made.branch(line, 0.016, 0.005, 5, random)
	made.branch(_wander(random, line[2], line[2] + Vector3(0.24, 0.07, 0.17), 3, 0.015), 0.009, 0.004, 4, random)
	made.branch(_wander(random, line[4], line[4] + Vector3(0.15, 0.04, -0.13), 3, 0.012), 0.007, 0.003, 4, random)
	return made.mesh()


static func _random(which: int) -> RandomNumberGenerator:
	var random := RandomNumberGenerator.new()
	random.seed = 337 + which
	return random


## A crooked line in so many [param parts].
static func _wander(random: RandomNumberGenerator, from: Vector3, to: Vector3, parts: int, crooked: float) -> PackedVector3Array:
	var line := PackedVector3Array()
	for i in parts + 1:
		var aside := Vector3(0, random.randf_range(-0.4, 0.4), random.randf_range(-1, 1)) * crooked
		line.append(from.lerp(to, float(i) / parts) + (aside if i > 0 else Vector3.ZERO))
	return line


class _Maker:
	var places := PackedVector3Array()
	var triangles := PackedInt32Array()
	## How light each is, how much light gets there, and how much it is of wood.
	var looks := PackedVector3Array()

	func add(place: Vector3, tone: float, light := 1.0, wood := 0.0) -> void:
		places.append(place)
		looks.append(Vector3(tone, light, wood))

	## The vertices and triangles of another mesh.
	func take(other: ArrayMesh) -> void:
		var arrays := other.surface_get_arrays(0)
		triangles.append_array(arrays[Mesh.ARRAY_INDEX])
		for place: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
			add(place, 0.5)

	## Triangles between rows of so many [param wide], the last [param closed] with the first, from the vertex [param first] on.
	func weave(rows: int, wide: int, closed: bool, first := 0) -> void:
		for row in rows:
			for i in wide if closed else wide - 1:
				var here := first + row * wide + i
				var next := first + row * wide + (i + 1) % wide
				triangles.append_array([here, next, here + wide, next, next + wide, here + wide])

	## A round branch along [param line], broken off at its ends.
	func branch(line: PackedVector3Array, thick: float, thin: float, around: int, random: RandomNumberGenerator) -> void:
		var first := places.size()
		for i in line.size():
			var along := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
			var aside := along.cross(Vector3.UP).normalized()
			var over := aside.cross(along)
			var radius := lerpf(thick, thin, float(i) / (line.size() - 1)) * random.randf_range(0.86, 1.14)
			for k in around:
				var angle := TAU * k / around
				add(line[i] + (aside * cos(angle) + over * sin(angle)) * radius * (1.0 + 0.13 * sin(3.0 * angle + i)), random.randf_range(0.42, 0.58), 1.0, 1.0)
		weave(line.size() - 1, around, true, first)
		for end: int in [0, line.size() - 1]:
			var rim := first + end * around
			var middle := places.size()
			add(line[end] + (line[end] - line[1 if end == 0 else end - 1]).normalized() * thin * 0.4, 0.66, 1.0, 1.0)
			for k in around:
				var pair := [rim + (k + 1) % around, rim + k] if end == 0 else [rim + k, rim + (k + 1) % around]
				triangles.append_array([middle] + pair)

	## The mesh, 1 m long and on y = 0.
	func mesh() -> ArrayMesh:
		var box := AABB(places[0], Vector3.ZERO)
		for place in places:
			box = box.expand(place)
		var size := 1.0 / maxf(box.size.x, box.size.z)
		# Its length is along x.
		var turned := box.size.z > box.size.x
		var middle := box.get_center()
		var normals := PackedVector3Array()
		normals.resize(places.size())
		var about := PackedFloat32Array()
		for i in places.size():
			var place := (places[i] - Vector3(middle.x, box.position.y, middle.z)) * size
			places[i] = Vector3(place.z, place.y, -place.x) if turned else place
			about.append_array([looks[i].x, looks[i].y, looks[i].z, place.y / maxf(box.size.y * size, 0.001)])
		for i in range(0, triangles.size(), 3):
			var a := places[triangles[i]]
			var face := (places[triangles[i + 2]] - a).cross(places[triangles[i + 1]] - a)
			for k in 3:
				normals[triangles[i + k]] += face
		for i in normals.size():
			normals[i] = normals[i].normalized() if normals[i] != Vector3.ZERO else Vector3.UP
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = places
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_CUSTOM0] = about
		arrays[Mesh.ARRAY_INDEX] = triangles
		var made := ArrayMesh.new()
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		return made
