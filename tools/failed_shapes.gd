extends "res://tools/rest_shapes.gd"
## What stands in the Nearly Garden (#466; docs/design/trees-and-foliage.md, "The Nearly Garden"), for tools/generate_wonders.gd: what a mage and a tinkerer grew there that nearly worked, the hedge that has
## been cutting itself into animals ever since, and what is left of the garden round it. The umbrella tree, the signpost and the kettle gourd that failed are those of the roads and the resting places.
##
## A lamp, a hedge, a label and the gate are nodes of their own in the game (scripts/world/day_lamp.gd, wild_hedge.gd and brass_label.gd), as the plants of the resting places are; the others are listed. All have
## their front towards z, but for a hedge and a wall, which are long along x.

const HEDGE := "failed_hedge_"
const LAMP := "failed_lamp"
## Id -> what is made, as KINDS has it.
const FAILED := {
	"failed_lamp": ["day_lamp", {}],
	"failed_water_tree": ["water_tree", {"trunk": 3.5, "belly": 0.92, "wide": 2.1, "arms": 6, "tap": "bubbles"}],
	"failed_hedge_a": ["hedge", {"form": "swan", "shears": [Vector3(2.35, 0.0, 0.1), 1.95, PI, 0.62]}],
	"failed_hedge_b": ["hedge", {"form": "hare"}],
	"failed_hedge_c": ["hedge", {"form": "hound", "shears": [Vector3(0.1, 0.0, -0.95), 2.05, -PI / 2.0, 0.6]}],
	"failed_crust": ["crust", {"wide": 1.15}],
	"failed_glasshouse": ["glasshouse", {}],
	"failed_gate": ["gate", {}],
	"failed_wall_a": ["wall", {"long": 3.5, "gone": 0.0}],
	"failed_wall_b": ["wall", {"long": 3.5, "gone": 0.55}],
	"failed_wall_c": ["wall", {"long": 3.5, "gone": 0.9}],
	"failed_bed_a": ["weedy_bed", {"long": 3.2, "wide": 1.3, "nettles": 13, "ferns": 1, "docks": 4, "fallen": 1}],
	"failed_bed_b": ["weedy_bed", {"long": 3.2, "wide": 1.3, "nettles": 2, "ferns": 5, "docks": 5, "fallen": 2}],
	"failed_bed_c": ["weedy_bed", {"long": 3.2, "wide": 1.3, "nettles": 6, "ferns": 0, "docks": 11, "fallen": 3}],
	"unnoticed_bed": ["tidy_bed", {"long": 3.2, "wide": 1.3}],
	"failed_path": ["path", {"long": 3.3}],
	"failed_label": ["label", {}],
	"failed_seats": ["seats", {}],
}
## What is old here is of other materials than what it is a shape of elsewhere.
const OLD := {"garden_stone": "old_wall", "dead_bark": "old_board"}
const PLANT_CELLS := {
	"fern_a": Rect2(0, 0, 448, 1408), "fern_b": Rect2(448, 0, 448, 1408), "nettle_a": Rect2(1344, 0, 352, 384), "nettle_b": Rect2(1696, 0, 352, 384),
	"dock_a": Rect2(1344, 384, 352, 640), "dock_b": Rect2(1696, 384, 352, 640), "stalk": Rect2(128, 1408, 64, 640),
}
const WHOLE := Rect2(0.0, 0.0, 1.0, 1.0)

## Of what a hedge is: tapered rolls, each [from, to, how thick there, and there]; and its straight foot, half its size and where its middle is.
const FORMS_OF := {
	"swan": {"foot": [Vector3(1.5, 0.3, 0.46), Vector3(-0.1, 0.28, 0.0)], "rolls": [
		[Vector3(-1.05, 0.72, 0), Vector3(0.7, 0.75, 0), 0.4, 0.36], [Vector3(-1.1, 0.8, 0), Vector3(-1.72, 1.2, 0), 0.24, 0.07],
		# The shell of a snail, in three turns.
		[Vector3(-0.42, 1.36, -0.12), Vector3(-0.42, 1.36, 0.12), 0.72, 0.72], [Vector3(-0.36, 1.5, 0.3), Vector3(-0.36, 1.5, -0.3), 0.44, 0.44], [Vector3(-0.32, 1.56, 0.5), Vector3(-0.32, 1.56, -0.5), 0.22, 0.22],
		# And the neck of a swan.
		[Vector3(0.68, 0.8, 0), Vector3(1.12, 1.2, 0), 0.3, 0.2], [Vector3(1.12, 1.2, 0), Vector3(1.0, 1.75, 0), 0.2, 0.16], [Vector3(1.0, 1.75, 0), Vector3(1.04, 2.3, 0), 0.16, 0.15],
		[Vector3(1.04, 2.3, 0), Vector3(1.3, 2.52, 0), 0.16, 0.19], [Vector3(1.38, 2.48, 0), Vector3(1.8, 2.3, 0), 0.12, 0.05]]},
	"hare": {"foot": [Vector3(1.4, 0.3, 0.5), Vector3(0.0, 0.28, 0.0)], "rolls": [
		[Vector3(-0.5, 0.95, 0.12), Vector3(-0.5, 0.95, -0.12), 0.55, 0.55], [Vector3(-0.35, 1.05, 0), Vector3(0.32, 1.55, 0), 0.5, 0.36], [Vector3(-1.2, 0.95, 0), Vector3(-1.25, 1.0, 0), 0.22, 0.2],
		[Vector3(0.35, 1.6, 0), Vector3(0.62, 2.02, 0), 0.3, 0.29], [Vector3(0.66, 2.0, 0), Vector3(1.0, 1.86, 0), 0.24, 0.14],
		[Vector3(0.45, 1.45, 0.2), Vector3(0.72, 0.6, 0.2), 0.17, 0.13], [Vector3(0.45, 1.45, -0.2), Vector3(0.72, 0.6, -0.2), 0.17, 0.13],
		# Long ears that lie back, and before them the horns of a stag.
		[Vector3(0.48, 2.2, 0.13), Vector3(-0.3, 2.72, 0.3), 0.12, 0.09], [Vector3(0.48, 2.2, -0.13), Vector3(-0.3, 2.72, -0.3), 0.12, 0.09],
		[Vector3(0.66, 2.25, 0.12), Vector3(0.78, 2.75, 0.5), 0.05, 0.045], [Vector3(0.78, 2.75, 0.5), Vector3(0.7, 3.3, 0.58), 0.045, 0.02], [Vector3(0.78, 2.75, 0.5), Vector3(1.15, 3.05, 0.62), 0.04, 0.02],
		[Vector3(0.66, 2.25, -0.12), Vector3(0.78, 2.75, -0.5), 0.05, 0.045], [Vector3(0.78, 2.75, -0.5), Vector3(0.7, 3.3, -0.58), 0.045, 0.02], [Vector3(0.78, 2.75, -0.5), Vector3(1.15, 3.05, -0.62), 0.04, 0.02]]},
	"hound": {"foot": [Vector3(2.05, 0.26, 0.46), Vector3(0.0, 0.24, 0.0)], "rolls": [
		[Vector3(-1.75, 1.3, 0), Vector3(1.75, 1.3, 0), 0.34, 0.34],
		[Vector3(1.5, 1.1, 0.2), Vector3(1.55, 0.45, 0.2), 0.15, 0.13], [Vector3(1.5, 1.1, -0.2), Vector3(1.55, 0.45, -0.2), 0.15, 0.13], [Vector3(-1.5, 1.1, 0.2), Vector3(-1.55, 0.45, 0.2), 0.15, 0.13], [Vector3(-1.5, 1.1, -0.2), Vector3(-1.55, 0.45, -0.2), 0.15, 0.13],
		# A head at the one end, and one at the other.
		[Vector3(1.75, 1.35, 0), Vector3(2.15, 1.85, 0), 0.28, 0.22], [Vector3(2.15, 1.92, 0), Vector3(2.2, 1.94, 0), 0.28, 0.27], [Vector3(2.3, 1.88, 0), Vector3(2.85, 1.72, 0), 0.17, 0.1],
		[Vector3(2.05, 2.05, 0.2), Vector3(1.9, 1.6, 0.38), 0.11, 0.12], [Vector3(2.05, 2.05, -0.2), Vector3(1.9, 1.6, -0.38), 0.11, 0.12],
		[Vector3(-1.75, 1.35, 0), Vector3(-2.15, 1.85, 0), 0.28, 0.22], [Vector3(-2.15, 1.92, 0), Vector3(-2.2, 1.94, 0), 0.28, 0.27], [Vector3(-2.3, 1.88, 0), Vector3(-2.85, 1.72, 0), 0.17, 0.1],
		[Vector3(-2.05, 2.05, 0.2), Vector3(-1.9, 1.6, 0.38), 0.11, 0.12], [Vector3(-2.05, 2.05, -0.2), Vector3(-1.9, 1.6, -0.38), 0.11, 0.12]]},
}
## Over how many metres two rolls go over into each other.
const MELTS := 0.14
const LEAFY := Color(0.26, 0.35, 0.13)
## How long the blades of the shears are.
const BLADE := 0.72


static func build(mesh: ArrayMesh, id: String, level: int) -> Variant:
	var made := new()
	made._begin(id, level)
	made.call("_" + FAILED[id][0], made._how)
	var solid := made._write(mesh)
	return made.call("_solid_" + FAILED[id][0]) if made.has_method("_solid_" + FAILED[id][0]) else solid


## What moves by itself, and what the game has to know, goes to the scene [param root].
static func tell(root: Node3D, id: String) -> void:
	var about := new()
	about._begin(id, 0)
	about.call("_" + FAILED[id][0], about._how)
	for what: StringName in about._tells:
		root.set_meta(what, about._tells[what])
	if not about._how.has("shears"):
		return
	var shears: Array = about._how.shears
	var arm := _node(root, root, "Arm", shears[0] + Vector3.UP * shears[1], id)
	arm.rotation.y = shears[2]
	_node(root, root, "Key", shears[0] + Vector3.UP * (shears[1] - 0.2), id)
	for blade: String in ["Upper", "Lower"]:
		_node(root, arm, blade, Vector3(shears[3], 0.0, 0.0), id)


static func _node(root: Node3D, under: Node3D, part: String, at: Vector3, id: String) -> Node3D:
	var node := Node3D.new()
	node.name = part
	node.position = at
	under.add_child(node)
	node.owner = root
	for level in 3:
		var made := new()
		made._begin(id, level)
		made.call("_" + part.to_lower())
		var mesh := ArrayMesh.new()
		made._write(mesh)
		var shows := MeshInstance3D.new()
		shows.name = "%s_LOD%d" % [part, level]
		shows.mesh = mesh
		shows.visible = level == 0
		node.add_child(shows)
		shows.owner = root
	return node


func _begin(id: String, level: int) -> void:
	_level = level
	_how = FAILED[id][1]
	_noise.seed = hash(id) % 10000
	_noise.frequency = 1.0
	_rng.seed = hash(id)
	_fine.seed = hash(id)
	_metal = Machines._Metal.new(level)
	_metal.chance.seed = hash(id)


func _part(material: String) -> Dictionary:
	return super(OLD.get(material, material))


func _write(mesh: ArrayMesh) -> PackedVector3Array:
	var solid := super(mesh)
	for surface in mesh.get_surface_count():
		# Nobody rubs the brass here any more.
		if mesh.surface_get_material(surface).resource_path.ends_with("/water_brass.tres"):
			mesh.surface_set_material(surface, load(MATERIAL % "old_brass"))
		elif mesh.surface_get_material(surface).resource_path.ends_with("/lamp_knot.tres"):
			mesh.surface_set_material(surface, load(MATERIAL % "day_knot"))
	return solid


# -- Leaves, boards and stones -------------------------------------------------------

## A leaf or a twig on a card, cut out of [param cell] of the texture of its [param material], from its [param foot] along [param way]; [param normal] is what it is lit by, or its own.
func _leaf_card(material: String, cell: Rect2, foot: Vector3, way: Vector3, up: Vector3, long: float, wide: float, wind := 0.0, bends := 0.0, normal := Vector3.ZERO, parts := 1) -> void:
	var part := _part(material)
	way = way.normalized()
	up = up.slide(way).normalized()
	var aside := way.cross(up)
	var lot := _rng.randf()
	var first: int = part.at.size()
	for step in parts + 1:
		var t := float(step) / parts
		for sided: float in [-0.5, 0.5]:
			var at := foot + way * long * t + aside * sided * wide - Vector3.UP * bends * long * t * t
			_corner(part, at, normal if normal != Vector3.ZERO else (up + Vector3.UP * 0.6 + way * 0.25 * t).normalized(), Vector2(cell.position.x + cell.size.x * (0.5 + sided), cell.end.y - cell.size.y * t), Vector2(wind * t, lot))
	for step in parts:
		var a := first + 2 * step
		part.faces.append_array([a, a + 1, a + 3, a, a + 3, a + 2])


static func _plant_cell(id: String) -> Rect2:
	var cell: Rect2 = PLANT_CELLS[id]
	return Rect2(cell.position / 2048.0, cell.size / 2048.0).grow(-0.002)


## One of the four twigs on the texture of a tree.
func _twig_cell() -> Rect2:
	return Rect2(0.5 * (_rng.randi() % 2), 0.5 * (_rng.randi() % 2), 0.5, 0.5).grow(-0.004)


## A board or a beam of old wood of that size, its grain along x.
func _board(stands: Transform3D, size: Vector3, solid := false) -> void:
	var part := _part("old_board")
	var lot := _rng.randf()
	for face: Array in [[Vector3.UP, Vector3.BACK], [Vector3.DOWN, Vector3.FORWARD], [Vector3.BACK, Vector3.DOWN], [Vector3.FORWARD, Vector3.UP], [Vector3.RIGHT, Vector3.UP], [Vector3.LEFT, Vector3.UP]]:
		var out: Vector3 = face[0]
		var aside: Vector3 = face[1]
		var along := Vector3.RIGHT if absf(out.x) < 0.5 else Vector3.BACK
		var first: int = part.at.size()
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var at := (out + along * corner.x + aside * corner.y) * size / 2.0
			_corner(part, stands * at, (stands.basis * out).normalized(), Vector2((at.dot(aside.abs()) * 1.3 + lot), -at.dot(along) / 0.9 + lot), Vector2(0.0, 0.9))
		_face(part, first, first + 1, first + 2, solid)
		_face(part, first, first + 2, first + 3, solid)


## As its parent has it, but hewn: flatter sides, and corners.
func _stone(at: Vector3, size: Vector3, turn: float) -> void:
	var sides: int = [12, 8, 4][_level]
	var rings: int = [7, 4, 3][_level]
	var turned := Basis(Vector3.UP, turn)
	var rows: Array[Array] = []
	var inside := PackedVector3Array()
	for ring in rings + 1:
		var fall := PI * ring / rings
		var row := []
		for side in sides + 1:
			var angle := TAU * (side % sides) / sides + PI / 4.0
			var way := Vector3(sin(fall) * cos(angle), cos(fall), sin(fall) * sin(angle))
			var out := 1.0 + 0.3 * _noise.get_noise_3dv(way * 1.4 + at * 3.0) + 0.1 * _noise.get_noise_3dv(way * 5.0 + at * 3.0)
			var square := pow(pow(absf(way.x), 6.0) + pow(absf(way.y), 6.0) + pow(absf(way.z), 6.0), 1.0 / 6.0)
			# Light on its corners, and dark where it lies on another.
			var corner := clampf((way.length() / square - 1.0) / 0.6, 0.0, 1.0)
			row.append([at + turned * (way / square * out * size), Vector2(0.68 + 0.32 * cos(fall), 0.2 + 0.6 * corner), 1.0])
		rows.append(row)
		inside.append(at)
	_skin("garden_stone", 0.0, rows, inside)


## Ivy over a line, that hangs and lies against what faces [param out].
func _ivy(path: PackedVector3Array, out: Vector3, count: int, size: float) -> void:
	for i in maxi(count / [1, 2, 4][_level], 1):
		var numbers := [_rng.randf(), _rng.randfn(), _rng.randfn(), _rng.randfn(), _rng.randf()]
		var at := _at(path, numbers[0]) + Vector3(numbers[1], numbers[2], numbers[3]) * 0.07
		var way := Vector3(numbers[1], 0.5 * numbers[2] - 0.35, numbers[3]).slide(out).normalized() + out * 0.35
		var large: float = size * lerpf(0.75, 1.25, numbers[4]) * [1.0, 1.3, 1.8][_level]
		_leaf_card("ivy_creeper", _twig_cell(), at, way, out + Vector3.UP * 0.3, large, large, 0.015, 0.0, (out + Vector3.UP * 0.5 + 0.3 * way).normalized())


## Stones laid on each other without mortar, along x: [param gone] of it fell down at its one end, and lies before it.
func _wall(how: Dictionary) -> void:
	var courses := 4
	for course in courses:
		var x: float = -how.long / 2.0 + 0.09 * (course % 2)
		while x < how.long / 2.0 - 0.08:
			var wide := _rng.randf_range(0.2, 0.5)
			var numbers := [_rng.randfn(), _rng.randfn(), _rng.randf()]
			var middle := minf(x + wide / 2.0, how.long / 2.0 - 0.12)
			x += wide
			if (_level == 2 and course == 0) or course > _courses_at(middle):
				continue
			_stone(Vector3(middle, 0.05 + 0.185 * course + 0.012 * numbers[1], 0.022 * numbers[0]), Vector3(wide * 0.49, 0.098, 0.2 + 0.05 * numbers[2] - 0.012 * course), 0.05 * numbers[1])
	for i in int(9 * how.gone) if _level < 2 else 0:
		var size := _rng.randf_range(0.12, 0.2)
		_stone(Vector3(_rng.randf_range(-0.2, how.long / 2.0), 0.02, (0.38 + 0.4 * _rng.randf()) * (1.0 if i % 3 else -1.0)), Vector3(size * 1.3, size * 0.6, size), _rng.randf() * TAU)
	# What crept over it.
	if how.gone < 0.8:
		var line := PackedVector3Array()
		var from := _rng.randf_range(-1.3, 0.2)
		for i in 5:
			line.append(Vector3(from + 0.32 * i, minf(0.2 + 0.25 * i, 0.72), 0.24))
		_ivy(line, Vector3.BACK, 26, 0.34)


## The number of the highest course at that place.
func _courses_at(x: float) -> float:
	var t: float = (x + _how.long / 2.0) / _how.long
	return 3.2 - 3.4 * smoothstep(1.0 - _how.gone, 1.15 - 0.45 * _how.gone, t) - 0.7 * float(_how.gone > 0.8)


func _solid_wall() -> PackedVector3Array:
	var faces := PackedVector3Array()
	var parts := 7
	for i in parts:
		var x: float = _how.long * ((i + 0.5) / parts - 0.5)
		var high := 0.18 + 0.185 * floorf(clampf(_courses_at(x), -0.5, 3.0))
		if high > 0.1:
			faces.append_array(_box_body(Vector3(x, high / 2.0 - 0.1, 0.0), Vector3(_how.long / parts, high + 0.2, 0.44)))
	return faces


## Flat stones that somebody laid in a row, half grown over.
func _path(how: Dictionary) -> void:
	# One stands on its edge beside it, as they all did once.
	_stone(Vector3(-0.42 * how.long, 0.04, 0.72), Vector3(0.2, 0.16, 0.06), 0.12)
	for i in 13:
		var x: float = how.long * ((i + 0.5) / 13.0 - 0.5)
		var numbers := [_rng.randf(), _rng.randfn(), _rng.randf()]
		if numbers[2] < 0.12:
			continue
		_stone(Vector3(x, -0.035, 0.3 * (1.0 if i % 2 else -1.0) + 0.06 * numbers[1]), Vector3(0.24 + 0.1 * numbers[0], 0.065, 0.24 + 0.06 * numbers[2]), 0.4 * numbers[1])


## One walks over it.
func _solid_path() -> PackedVector3Array:
	return PackedVector3Array()


# -- The lamp that shines by day -----------------------------------------------------

## The usual lamp tree of the roads, but for its knot; and on its trunk an old lantern, for the night.
func _day_lamp(_unused: Dictionary) -> void:
	var tree: Node3D = (load("res://assets/trees/lamptree.scn") as PackedScene).instantiate()
	var mesh := TreeField.meshes_of(tree)[_level]
	tree.free()
	for surface in mesh.get_surface_count():
		_borrowed.append([mesh, surface, Transform3D.IDENTITY])
	_tells = {&"knot": LampGlow.knot_of(mesh)}
	# A bracket round the trunk, and the lantern on it: whoever hung it there had given up.
	var up := 1.95
	var at := Vector3(0.02, up, 0.0)
	_metal.lathe(_along(at, Vector3.UP), [Vector2(-0.03, 0.1), Vector2(-0.03, 0.145), Vector2(0.03, 0.145), Vector2(0.03, 0.1)], Machines.ROUND[_level], IRON)
	var hook := at + Vector3(0.0, 0.1, 0.46)
	_thin_metal(PackedVector3Array([at + Vector3(0.0, 0.0, 0.12), at + Vector3(0.0, 0.1, 0.24), at + Vector3(0.0, 0.17, 0.38), hook, hook + Vector3(0.0, -0.05, -0.015)]), 0.014, IRON)
	var hangs := hook + Vector3.DOWN * 0.07
	var stands := _along(hangs, Vector3.DOWN)
	_metal.lathe(stands, [Vector2(-0.02, 0.0), Vector2(0.0, 0.03), Vector2(0.05, 0.1), Vector2(0.075, 0.125), Vector2(0.085, 0.105)], Machines.THIN[_level] + 2, BRASS)
	_metal.lathe(stands, [Vector2(0.32, 0.095), Vector2(0.33, 0.12), Vector2(0.36, 0.12), Vector2(0.37, 0.0)], Machines.THIN[_level] + 2, BRASS)
	for i in 4:
		var way := Vector3(cos(TAU * i / 4.0 + 0.5), 0.0, sin(TAU * i / 4.0 + 0.5)) * 0.095
		_thin_metal(PackedVector3Array([hangs + way + Vector3.DOWN * 0.07, hangs + way + Vector3.DOWN * 0.33]), 0.008, BRASS)
	# The end of its candle.
	_metal.lathe(_along(hangs + Vector3.DOWN * 0.33, Vector3.UP), [Vector2(0.0, 0.03), Vector2(0.06, 0.028), Vector2(0.065, 0.0)], Machines.THIN[_level], IRON)


func _solid_day_lamp() -> PackedVector3Array:
	return _round_body(Vector3.ZERO, [Vector2(0.24, -0.1), Vector2(0.15, 0.3), Vector2(0.12, 2.5), Vector2(0.08, 4.0), Vector2(0.24, 4.5), Vector2(0.0, 4.9)] as Array[Vector2], 9)


# -- The water tree that blows bubbles -----------------------------------------------

## As the usual tap is, up to the last screw; but the bucket is dry, and nothing drips.
func _tap_bubbles() -> void:
	_band(1.72, 0.14, BRASS)
	_band(0.92, 0.12, BRASS)
	_plate(0.0, 0.98, 1.66, 0.36)
	_tube([[0.0, 2.72, -0.1], [0.0, 2.72, 0.2], [0.0, 2.2, 0.17], [0.0, 1.62, 0.25], [0.0, 1.42, 0.25]], 0.052)
	_clamp(0.0, 2.3)
	var valve := _front(0.0, 1.27, 0.27)
	_valve(valve, 0.085)
	_tube([[0.0, 1.27, -0.05], [0.0, 1.27, 0.24]], 0.06)
	_wheel_on(valve, 0.2)
	_spout(valve, 0.36, 0.84)
	_tube([[0.18, 1.62, 0.05], [0.3, 1.78, 0.1], [0.3, 1.89, 0.11]], 0.022)
	# The gauge is as sure of itself as can be.
	_gauge(_front(0.3, 2.08, 0.16), Vector3(0.22, 0.06, 1.0), 0.15, 0.98)
	var below := Vector3(valve.x, 0.0, valve.z + 0.36)
	_slab(below + Vector3.UP * 0.02, Vector3(0.36, 0.09, 0.3))
	_bucket(below + Vector3.UP * 0.105, 1.0, 0.0)
	var part := _part("bubbles")
	for i in [46, 26, 14][_level]:
		var first: int = part.at.size()
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			_corner(part, Vector3(valve.x, 0.78, valve.z + 0.36), Vector3.BACK, corner, Vector2(0.0, fposmod(i * 0.618 + 0.1, 1.0)))
		part.faces.append_array([first, first + 1, first + 2, first, first + 2, first + 3])


## Nothing is spilt here, so nothing is green.
func _green() -> void:
	pass


# -- The hedge gone wild -------------------------------------------------------------

func _away_from(at: Vector3) -> float:
	var form: Dictionary = FORMS_OF[_how.form]
	var foot: Vector3 = ((at - form.foot[1]).abs() - (form.foot[0] as Vector3)) + Vector3.ONE * 0.1
	var found: float = foot.max(Vector3.ZERO).length() + minf(maxf(foot.x, maxf(foot.y, foot.z)), 0.0) - 0.1
	for roll: Array in form.rolls:
		var a: Vector3 = roll[0]
		var on: Vector3 = roll[1] - a
		var t := clampf((at - a).dot(on) / on.length_squared(), 0.0, 1.0)
		var away: float = (at - a - on * t).length() - lerpf(roll[2], roll[3], t)
		var melts := maxf(MELTS - absf(found - away), 0.0) / MELTS
		found = minf(found, away) - melts * melts * MELTS * 0.25
	return found


func _out_of(at: Vector3) -> Vector3:
	var here := 0.02
	return Vector3(_away_from(at + Vector3.RIGHT * here) - _away_from(at + Vector3.LEFT * here), _away_from(at + Vector3.UP * here) - _away_from(at + Vector3.DOWN * here),
			_away_from(at + Vector3.BACK * here) - _away_from(at + Vector3.FORWARD * here)).normalized()


func _hedge(how: Dictionary) -> void:
	var form: Dictionary = FORMS_OF[how.form]
	# Within the leaves it is dark: each roll once more, thinner.
	for roll: Array in form.rolls:
		if roll[2] > 0.07:
			_dark_roll(roll[0], roll[1], roll[2] - 0.05, maxf(roll[3] - 0.05, 0.02))
	_dark_foot(form.foot[0] - Vector3(0.05, 0.05, 0.05), form.foot[1])
	# How much skin each has, so that the leaves are as thick everywhere.
	var half: Vector3 = form.foot[0]
	var skins: Array[float] = [4.0 * half.x * half.z + 8.0 * half.y * (half.x + half.z)]
	for roll: Array in form.rolls:
		skins.append(PI * (roll[2] + roll[3]) * ((roll[1] as Vector3).distance_to(roll[0]) + roll[2] + roll[3]))
	var all: float = skins.reduce(func(sum: float, one: float) -> float: return sum + one)
	var size: float = [0.23, 0.32, 0.5][_level]
	var count := int(all * [270, 110, 36][_level])
	for i in count:
		var which := _fine.randf() * all
		var number := 0
		while which > skins[number]:
			which -= skins[number]
			number += 1
		var at: Vector3
		if number == 0:
			var side := Vector3(_fine.randf_range(-1, 1), _fine.randf_range(-1, 1), _fine.randf_range(-1, 1))
			var faces: Array[float] = [half.x * half.y, half.x * half.y, half.z * half.y, half.z * half.y, half.x * half.z]
			var face := _fine.randf() * (faces[0] * 2.0 + faces[2] * 2.0 + faces[4])
			if face < 2.0 * faces[0]:
				side.z = signf(side.z)
			elif face < 2.0 * (faces[0] + faces[2]):
				side.x = signf(side.x)
			else:
				side.y = 1.0
			at = form.foot[1] + side * half
		else:
			var roll: Array = form.rolls[number - 1]
			var along: Vector3 = roll[1] - roll[0]
			var out := Vector3(_fine.randfn(), _fine.randfn(), _fine.randfn()).normalized()
			var long: float = along.length() + roll[2] + roll[3]
			var t: float = (_fine.randf() * long - roll[2]) / along.length()
			if t > 0.0 and t < 1.0:
				out = out.slide(along.normalized()).normalized()
			t = clampf(t, 0.0, 1.0)
			at = roll[0] + along * t + out * lerpf(roll[2], roll[3], t)
		# On the skin of all together; not where one lies in the other.
		var away := _away_from(at)
		if away < -0.07:
			continue
		var normal := _out_of(at)
		at -= normal * away
		if at.y < 0.02:
			continue
		var wild := _fine.randf() < 0.035
		var across := Vector3(_fine.randfn(), 0.7 + _fine.randfn(), _fine.randfn()).slide(normal).normalized()
		var way := (across + normal * (_fine.randf_range(1.0, 2.2) if wild else _fine.randf_range(0.12, 0.42)) + Vector3.UP * float(wild)).normalized()
		var large := size * _fine.randf_range(0.8, 1.2) * (1.35 if wild else 1.0)
		var thin := _away_from(at - normal * 0.12) > -0.09
		if thin:
			large *= 0.72
		_leaf_card("hedge_leaf", _twig_cell(), at - way * large * 0.4 - normal * 0.02, way, normal + 0.35 * Vector3(_fine.randfn(), _fine.randfn(), _fine.randfn()), large, large, 0.008 if not wild else 0.03, 0.0, (normal + 0.25 * way).normalized())
	if how.has("shears"):
		_machine(how.shears)


func _dark(at: Vector3, normal: Vector3) -> int:
	return _coloured(_part("hedge_dark"), at, normal, Vector2(at.x + at.z, at.y), 0.0, 0.6, LEAFY)


func _dark_roll(from: Vector3, to: Vector3, thick: float, there: float) -> void:
	var sides: int = [12, 8, 5][_level]
	var way := (to - from).normalized()
	var ways: Array = _ways(PackedVector3Array([from, to]))[0]
	var part := _part("hedge_dark")
	var first: int = part.at.size()
	var rings: Array = []
	for i in 4:
		rings.append([from - way * thick * cos(PI / 6.0 * i), thick * sin(PI / 6.0 * i), -cos(PI / 6.0 * i)])
	for i in 4:
		rings.append([to + way * there * sin(PI / 6.0 * i), there * cos(PI / 6.0 * i), sin(PI / 6.0 * i)])
	for ring: Array in rings:
		for side in sides + 1:
			var turn := TAU * (side % sides) / sides
			var out: Vector3 = (ways[1] as Vector3) * cos(turn) + (ways[2] as Vector3) * sin(turn)
			_dark(ring[0] + out * ring[1], (out * sqrt(1.0 - ring[2] * ring[2]) + way * ring[2]).normalized())
	for ring in rings.size() - 1:
		for side in sides:
			var at := first + ring * (sides + 1) + side
			_face(part, at, at + 1, at + sides + 2, false)
			_face(part, at, at + sides + 2, at + sides + 1, false)


func _dark_foot(half: Vector3, middle: Vector3) -> void:
	var faces := _box_body(middle, half * 2.0)
	var part := _part("hedge_dark")
	for i in range(0, faces.size(), 3):
		var out := (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i]).normalized()
		var first := _dark(faces[i], out)
		_dark(faces[i + 1], out)
		_dark(faces[i + 2], out)
		_face(part, first, first + 1, first + 2, false)


## What is thick of it; one gets between none of its legs and its neck.
func _solid_hedge() -> PackedVector3Array:
	var form: Dictionary = FORMS_OF[_how.form]
	var foot: Array = form.foot
	var faces := _box_body(foot[1] - Vector3.UP * 0.05, (foot[0] as Vector3) * 2.0)
	for roll: Array in form.rolls:
		if maxf(roll[2], roll[3]) < 0.14:
			continue
		# Down to its foot, as a block.
		var a: Vector3 = roll[0]
		var b: Vector3 = roll[1]
		var top := maxf(a.y + roll[2], b.y + roll[3]) - 0.06
		var low := Vector2(minf(a.x - roll[2], b.x - roll[3]), minf(a.z - roll[2], b.z - roll[3])) + Vector2.ONE * 0.06
		var high := Vector2(maxf(a.x + roll[2], b.x + roll[3]), maxf(a.z + roll[2], b.z + roll[3])) - Vector2.ONE * 0.06
		faces.append_array(_box_body(Vector3((low.x + high.x) / 2.0, top / 2.0, (low.y + high.y) / 2.0), Vector3(high.x - low.x, top, high.y - low.y)))
	if _how.has("shears"):
		faces.append_array(_round_body(_how.shears[0], [Vector2(0.2, -0.1), Vector2(0.17, 0.4), Vector2(0.17, _how.shears[1] + 0.1), Vector2(0.0, _how.shears[1] + 0.15)] as Array[Vector2], 8))
	return faces


## What drives the shears: a drum of clockwork on a post, whose cogs one sees.
func _machine(shears: Array) -> void:
	var foot: Vector3 = shears[0]
	var high: float = shears[1]
	_metal.pipe(PackedVector3Array([foot + Vector3.DOWN * 0.06, foot + Vector3.UP * (high - 0.36)]), 0.036)
	for i in 3:
		var way := Vector3(cos(TAU * i / 3.0 + 0.4), 0.0, sin(TAU * i / 3.0 + 0.4))
		_thin_metal(PackedVector3Array([foot + way * 0.34 + Vector3.DOWN * 0.05, foot + Vector3.UP * 0.5 + way * 0.03]), 0.018, IRON)
	_metal.lathe(_along(foot + Vector3.UP * (high - 0.2), Vector3.UP), [Vector2(-0.17, 0.0), Vector2(-0.17, 0.12), Vector2(-0.14, 0.16), Vector2(0.09, 0.16), Vector2(0.12, 0.13), Vector2(0.14, 0.07), Vector2(0.2, 0.06), Vector2(0.2, 0.0)], Machines.ROUND[_level], BRASS)
	for y: float in [-0.12, 0.07]:
		_metal.lathe(_along(foot + Vector3.UP * (high - 0.2 + y), Vector3.UP), [Vector2(-0.016, 0.15), Vector2(-0.012, 0.172), Vector2(0.012, 0.172), Vector2(0.016, 0.15)], Machines.ROUND[_level], COPPER)
	if _level < 2:
		_metal.wheel(Transform3D(Basis.IDENTITY, foot + Vector3(-0.02, high - 0.2, 0.185)), 0.13, 12, 5, 0.03, 0)
		_metal.wheel(Transform3D(Basis.IDENTITY, foot + Vector3(0.12, high - 0.31, 0.19)), 0.07, 8, 0, 0.026, 0)


## The key that somebody turned once, and that has never run down: its middle is that of the drum, and it turns on the side away from its cogs.
func _key() -> void:
	var at := Vector3(0.0, 0.0, -0.16)
	_metal.lathe(_along(at, Vector3.FORWARD), [Vector2(0.0, 0.035), Vector2(0.03, 0.03), Vector2(0.04, 0.018), Vector2(0.15, 0.018), Vector2(0.15, 0.0)], Machines.THIN[_level] + 2, IRON)
	for sided: float in [-1.0, 1.0]:
		var ring := PackedVector3Array()
		for i in [11, 8, 6][_level] + 1:
			var turn: float = TAU * i / [11, 8, 6][_level]
			ring.append(at + Vector3(sided * (0.075 - 0.07 * cos(turn)), 0.055 * sin(turn), -0.17))
		_thin_metal(ring, 0.013, BRASS)


## The arm goes on along x, in two pieces, to where the blades cross.
func _arm_mesh() -> void:
	var long: float = _how.shears[3]
	_metal.lathe(_along(Vector3(0.0, -0.03, 0.0), Vector3.UP), [Vector2(-0.02, 0.0), Vector2(-0.02, 0.07), Vector2(0.05, 0.07), Vector2(0.07, 0.04), Vector2(0.09, 0.0)], Machines.THIN[_level] + 4, BRASS)
	for sided: float in [-1.0, 1.0]:
		_thin_metal(PackedVector3Array([Vector3(0.02, 0.01, 0.035 * sided), Vector3(long * 0.5, 0.07, 0.035 * sided), Vector3(long - 0.03, 0.0, 0.03 * sided)]), 0.014, BRASS)
	_metal.lathe(_along(Vector3(long * 0.5, 0.07, -0.05), Vector3.BACK), [Vector2(0.0, 0.0), Vector2(0.0, 0.03), Vector2(0.1, 0.03), Vector2(0.1, 0.0)], Machines.THIN[_level] + 2, IRON)
	_metal.lathe(_along(Vector3(long, 0.0, -0.05), Vector3.BACK), [Vector2(0.0, 0.0), Vector2(0.0, 0.04), Vector2(0.1, 0.04), Vector2(0.11, 0.0)], Machines.THIN[_level] + 4, BRASS)


func _arm(material := "", path := PackedVector3Array(), radii := PackedFloat32Array(), ribs := 0, deep := 0.0, sky := 1.0) -> void:
	if material.is_empty():
		_arm_mesh()
	else:
		super(material, path, radii, ribs, deep, sky)


func _upper() -> void:
	_blade(1.0)


func _lower() -> void:
	_blade(-1.0)


## One of the two blades, as it is when they are shut: from where it turns along x, its edge towards the other one; and a short handle that a rod pushes.
func _blade(up: float) -> void:
	var thick := 0.012
	var z := 0.011 * up
	var line: Array[Vector3] = []
	for i in 7:
		var t := i / 6.0
		# How far along, and the back and the edge of it.
		line.append(Vector3(BLADE * t, up * lerpf(0.085, 0.012, pow(t, 1.6)), up * -0.018 * (1.0 - t)))
	for i in 6:
		var a := line[i]
		var b := line[i + 1]
		for face: Array in [[[a.x, a.y, thick], [b.x, b.y, thick], [b.x, b.z, thick], [a.x, a.z, thick], Vector3.BACK], [[a.x, a.y, -thick], [b.x, b.y, -thick], [b.x, b.z, -thick], [a.x, a.z, -thick], Vector3.FORWARD],
				[[a.x, a.y, thick], [b.x, b.y, thick], [b.x, b.y, -thick], [a.x, a.y, -thick], Vector3.UP * up], [[a.x, a.z, thick], [b.x, b.z, thick], [b.x, b.z, -thick], [a.x, a.z, -thick], Vector3.DOWN * up]]:
			var corners := []
			var normals: Array[Vector3] = []
			for k in 4:
				corners.append(Vector3(face[k][0], face[k][1], z + face[k][2]))
				normals.append(face[4])
			_metal_face(corners, normals, IRON, [Vector2(0.05, a.x), Vector2(0.05, b.x), Vector2(0.2, b.x), Vector2(0.2, a.x)])
	_thin_metal(PackedVector3Array([Vector3(0.0, 0.0, z), Vector3(-0.1, -0.05 * up, z), Vector3(-0.2, -0.07 * up, z)]), 0.014, BRASS)
	_metal.lathe(_along(Vector3(0.0, 0.0, 0.028 * up), Vector3.BACK * up), [Vector2(-0.01, 0.035), Vector2(0.008, 0.032), Vector2(0.012, 0.0)], Machines.THIN[_level] + 2, BRASS)


# -- What it left on the ground ------------------------------------------------------

## The lime of all that boiled over, in low steps as round a hot spring.
func _crust(how: Dictionary) -> void:
	var sides: int = [40, 22, 12][_level]
	var rings: int = [18, 10, 5][_level]
	var rows: Array[Array] = []
	for ring in rings + 1:
		var r := float(ring) / rings
		var row := []
		for side in sides + 1:
			var turn := TAU * (side % sides) / sides
			var way := Vector3(cos(turn), 0.0, sin(turn))
			var out: float = how.wide * r * (1.0 + 0.3 * _noise.get_noise_2d(way.x * 1.4, way.z * 1.4) + 0.08 * sin(turn * 7.0))
			var steps := 3.2 * (1.0 - r) + 0.35 * _noise.get_noise_2d(way.x * out * 3.0, way.z * out * 3.0)
			var high := 0.055 * (floorf(steps) + smoothstep(0.55, 1.0, fposmod(steps, 1.0))) - 0.035
			row.append([way * out + Vector3.UP * (high if ring < rings else -0.08), 1.0, 0.3 + 0.4 * fposmod(steps, 1.0)])
		rows.append(row)
	_sheet("lime_crust", rows, false)


func _solid_crust() -> PackedVector3Array:
	return PackedVector3Array()


# -- Beds ----------------------------------------------------------------------------

## Four boards on their edge round a bed, [param fallen] of which gave way.
func _boards(half: Vector2, fallen: int) -> void:
	for i in 4:
		var long := i % 2 == 0
		var sided := 1.0 if i < 2 else -1.0
		var stands := Transform3D(Basis(Vector3.UP, 0.0 if long else PI / 2.0), Vector3(0.0, 0.09, sided * half.y) if long else Vector3(sided * half.x, 0.09, 0.0))
		if i < fallen:
			stands = stands * Transform3D(Basis(Vector3.UP, 0.07 * (i + 1)) * Basis(Vector3.RIGHT, 0.7 * (sided if long else -sided)), Vector3(0.05, -0.03, 0.0))
		_board(stands, Vector3((half.x if long else half.y) * 2.0 + 0.05, 0.3, 0.05))
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			_board(Transform3D(Basis(Vector3.BACK, PI / 2.0), Vector3(x * (half.x - 0.04), 0.06, z * (half.y - 0.04))), Vector3(0.52, 0.08, 0.08))


## What was sown here is long gone, and what was not has the bed. The grass comes by itself (WonderField).
func _weedy_bed(how: Dictionary) -> void:
	var half := Vector2(how.long, how.wide) / 2.0
	_boards(half, how.fallen)
	var place := func() -> Vector3: return Vector3(_rng.randf_range(-0.9, 0.9) * half.x, -0.02, _rng.randf_range(-0.8, 0.8) * half.y)
	for i in int(how.nettles):
		_nettle(place.call(), _rng.randf_range(0.7, 1.15))
	for i in int(how.ferns):
		var at: Vector3 = place.call()
		for k in [11, 7, 5][_level]:
			var turn: float = TAU * k / [11, 7, 5][_level] + _rng.randf_range(-0.2, 0.2)
			var out := Vector3(cos(turn), 0.0, sin(turn))
			_leaf_card("garden_weed", _plant_cell("fern_a" if k % 2 else "fern_b"), at + out * 0.03, out * 0.75 + Vector3.UP, Vector3.UP - out, _rng.randf_range(0.6, 0.9), 0.3, 0.07, 0.5, Vector3.ZERO, [4, 2, 1][_level])
	for i in int(how.docks):
		var at: Vector3 = place.call()
		var start := _rng.randf() * TAU
		for k in [8, 5, 4][_level]:
			var turn: float = start + k * 2.39996
			var out := Vector3(cos(turn), 0.0, sin(turn))
			_leaf_card("garden_weed", _plant_cell("dock_a" if k % 2 else "dock_b"), at, out + Vector3.UP * _rng.randf_range(0.7, 1.7), Vector3.UP - out, _rng.randf_range(0.34, 0.52), 0.2, 0.03, 0.45, Vector3.ZERO, [3, 2, 1][_level])


func _nettle(at: Vector3, high: float) -> void:
	var leans := Vector3(_rng.randfn(), 0.0, _rng.randfn()) * 0.08
	var top := at + Vector3.UP * high + leans * high
	for turned: float in [0.0, PI / 2.0]:
		_leaf_card("garden_weed", _plant_cell("stalk"), at, top - at, Vector3(cos(turned), 0.0, sin(turned)), high, 0.02, 0.05)
	var pairs: int = [8, 5, 3][_level]
	for pair in pairs:
		var t := lerpf(0.25, 1.0, (pair + 0.5) / pairs)
		for sided in 2:
			var turn := pair * PI / 2.0 + PI * sided + 0.4
			var out := Vector3(cos(turn), 0.0, sin(turn))
			_leaf_card("garden_weed", _plant_cell("nettle_a" if sided else "nettle_b"), at.lerp(top, t), out + Vector3.UP * 0.25, Vector3.UP - out * 0.3, lerpf(0.24, 0.11, t) * [1.0, 1.4, 1.9][_level], lerpf(0.2, 0.1, t) * [1.0, 1.4, 1.9][_level], 0.05 * t, 0.35)


## The boards alone, on which one can step.
func _solid_weedy_bed() -> PackedVector3Array:
	var faces := PackedVector3Array()
	for sided: float in [-1.0, 1.0]:
		faces.append_array(_box_body(Vector3(0.0, 0.03, sided * _how.wide / 2.0), Vector3(_how.long, 0.3, 0.08)))
		faces.append_array(_box_body(Vector3(sided * _how.long / 2.0, 0.03, 0.0), Vector3(0.08, 0.3, _how.wide)))
	return faces


## The one in which nothing went wrong: straight boards, dark earth, everything in rows, ripe and as large as can be; and at its end lies in a neat heap what it weeded today.
func _tidy_bed(how: Dictionary) -> void:
	var half := Vector2(how.long, how.wide) / 2.0
	_boards(half, 0)
	var columns: int = [26, 12, 5][_level]
	var lines: int = [18, 9, 4][_level]
	var rows: Array[Array] = []
	for line in lines + 1:
		var v := lerpf(-1.0, 1.0, float(line) / lines)
		var row := []
		for column in columns + 1:
			var u := lerpf(-1.0, 1.0, float(column) / columns)
			var ridge := 0.02 * cos(v * PI * 3.0) * (1.0 - smoothstep(0.8, 0.95, absf(v)))
			row.append([Vector3(u * half.x, 0.17 + ridge + 0.02 * _noise.get_noise_2d(u * 5.0, v * 3.0), v * half.y), 0.95 - 4.0 * maxf(-ridge, 0.0), 0.3])
		rows.append(row)
	_sheet("garden_soil", rows, false)
	for row in 3:
		for i in 8:
			var at := Vector3(lerpf(-half.x + 0.24, half.x - 0.24, i / 7.0), 0.175, lerpf(-half.y, half.y, (row + 0.5) / 3.0) * 0.92)
			if row == 1:
				_chard(at, 0.52)
			else:
				_lettuce(at, 0.36)
	# Every leaf laid the same way.
	for i in [34, 20, 10][_level]:
		var t: float = float(i) / [34, 20, 10][_level]
		var at := Vector3(half.x + 0.34 + 0.16 * _rng.randf_range(-1.0, 1.0) * (1.0 - t), 0.02 + 0.2 * t, -0.22)
		_leaf_card("garden_weed", _plant_cell(["dock_a", "nettle_a", "dock_b"][i % 3]), at, Vector3(0.06 * _rng.randfn(), 0.02, 1.0), Vector3.UP, 0.46, 0.15, 0.0, 0.04)


func _solid_tidy_bed() -> PackedVector3Array:
	return _box_body(Vector3(0.0, 0.05, 0.0), Vector3(_how.long, 0.33, _how.wide))


# -- What people built ---------------------------------------------------------------

## A glasshouse of brass on a low wall. One half stands, with some of its panes; the other came down, and nobody cleared it.
func _glasshouse(_unused: Dictionary) -> void:
	var half := HOUSE
	for course in 2:
		for side: Array in _house_walls():
			var from: Vector3 = side[0]
			var to: Vector3 = side[1]
			var count := roundi(from.distance_to(to) / 0.4)
			for i in count:
				_stone(from.lerp(to, (i + 0.5) / count) + Vector3.UP * (0.08 + 0.2 * course), Vector3(0.195 - 0.03 * _rng.randf(), 0.1, 0.17), atan2(from.z - to.z, to.x - from.x) + 0.05 * _rng.randfn())
	var along: Array[float] = [-half.x, -half.x / 2.0, 0.0]
	for i in along.size():
		var x := along[i]
		var leans := 0.07 * i * i
		_metal.pipe(PackedVector3Array([Vector3(x, 0.3, half.y), Vector3(x + 0.4 * leans, EAVES, half.y), Vector3(x + leans, RIDGE, 0.0), Vector3(x + 0.4 * leans, EAVES, -half.y), Vector3(x, 0.3, -half.y)]), 0.036)
	# The beams along it, and where the ridge broke.
	_metal.pipe(PackedVector3Array([Vector3(-half.x, RIDGE, 0.0), Vector3(0.28, RIDGE - 0.02, 0.0)]), 0.034)
	_metal.pipe(_fallen_ridge(), 0.034)
	for sided: float in [-1.0, 1.0]:
		_thin_metal(PackedVector3Array([Vector3(-half.x, EAVES, half.y * sided), Vector3(0.1, EAVES, half.y * sided)]), 0.024, BRASS)
		for i in 5:
			# Thin bars between the arches.
			var x := lerpf(-half.x, 0.0, (i + 0.5) / 5.0) + 0.05
			if _level < 2 and i != 3:
				_thin_metal(PackedVector3Array([Vector3(x, 0.32, half.y * sided), Vector3(x, EAVES, half.y * sided), Vector3(x + 0.06, RIDGE, 0.0)]), 0.011, IRON)
	# One arch hangs over, bent, and one lies where it fell, half outside.
	_metal.pipe(PackedVector3Array([Vector3(1.55, 0.3, half.y), Vector3(1.75, 1.35, half.y - 0.05), Vector3(2.35, 1.75, half.y - 0.7)]), 0.034)
	_metal.pipe(PackedVector3Array([Vector3(1.55, 0.3, -half.y), Vector3(1.7, 1.55, -half.y + 0.05), Vector3(2.25, 1.62, -half.y + 0.5), Vector3(2.72, 1.02, -half.y + 0.75)]), 0.034)
	_metal.pipe(PackedVector3Array([Vector3(half.x + 0.05, 0.42, 1.5), Vector3(half.x + 0.75, 0.09, 1.1), Vector3(half.x + 1.25, 0.05, 0.0), Vector3(half.x + 0.8, 0.07, -1.25)]), 0.034)
	_metal.pipe(PackedVector3Array([Vector3(half.x, 0.3, -half.y), Vector3(half.x + 0.05, 0.95, -half.y + 0.03)]), 0.034)
	_panes(half)
	# What they used it for: a bench with pots, and one end of it on the ground.
	_board(Transform3D(Basis(Vector3.BACK, 0.03), Vector3(-1.75, 0.8, -half.y + 0.5)), Vector3(2.1, 0.05, 0.5))
	for x: float in [-2.6, -0.95]:
		for z: float in [0.3, 0.68]:
			_board(Transform3D(Basis(Vector3.BACK, PI / 2.0), Vector3(x, 0.4, -half.y + z)), Vector3(0.82, 0.06, 0.06))
	for pot: Array in [[-2.5, 0.83, 0.5, 0.13], [-2.15, 0.83, 0.42, 0.1], [-1.35, 0.8, 0.52, 0.14], [-0.98, 0.79, 0.4, 0.09], [-2.7, 0.0, 1.25, 0.2], [-2.35, 0.0, 1.62, 0.15]]:
		_pot(Vector3(pot[0], pot[1], -half.y + pot[2]), pot[3])
	# Ivy has the corner that stands best.
	_ivy(PackedVector3Array([Vector3(-half.x, 0.1, half.y + 0.05), Vector3(-half.x, EAVES, half.y + 0.05), Vector3(-half.x, RIDGE - 0.35, 0.65)]), Vector3(-0.5, 0.2, 0.85).normalized(), 95, 0.4)
	_ivy(PackedVector3Array([Vector3(-half.x, 0.35, half.y + 0.12), Vector3(-half.x + 1.0, 0.4, half.y + 0.12)]), Vector3(0.0, 0.4, 0.9).normalized(), 34, 0.36)
	_ivy(PackedVector3Array([Vector3(half.x + 0.12, 0.3, -half.y), Vector3(half.x + 0.12, 0.35, 0.3)]), Vector3(0.9, 0.4, 0.0).normalized(), 44, 0.38)


const HOUSE := Vector2(3.1, 1.9)
const EAVES := 1.85
const RIDGE := 2.95
## From where to where one goes in, along x.
const DOOR := Vector2(-1.35, 0.05)


static func _house_walls() -> Array:
	var at := HOUSE
	return [[Vector3(-at.x, 0, at.y), Vector3(DOOR.x, 0, at.y)], [Vector3(DOOR.y, 0, at.y), Vector3(at.x, 0, at.y)], [Vector3(-at.x, 0, -at.y), Vector3(at.x, 0, -at.y)], [Vector3(-at.x, 0, -at.y), Vector3(-at.x, 0, at.y)], [Vector3(at.x, 0, -at.y), Vector3(at.x, 0, at.y)]]


static func _fallen_ridge() -> PackedVector3Array:
	return PackedVector3Array([Vector3(0.3, RIDGE - 0.12, 0.02), Vector3(1.5, 1.7, 0.2), Vector3(HOUSE.x + 0.1, 0.45, 0.45)])


func _pot(at: Vector3, wide: float) -> void:
	_turned("garden_clay", at, [[0.62 * wide, -0.02], [0.66 * wide, 0.02], [0.9 * wide, 1.35 * wide], [1.02 * wide, 1.36 * wide], [1.04 * wide, 1.7 * wide], [0.92 * wide, 1.7 * wide], [0.88 * wide, 1.3 * wide]], [16, 9, 6][_level], false)
	var rows: Array[Array] = []
	for i in 9:
		rows.append([[at + Vector3.UP * 1.45 * wide, 0.6, 0.3], [at + Vector3(cos(TAU * i / 8.0) * 0.95 * wide, 1.4 * wide, sin(TAU * i / 8.0) * 0.95 * wide), 0.5, 0.3]])
	_sheet("garden_soil", rows, false)


## Of the half that stands some panes are whole, some broken off, and most are gone; and pieces lie about.
func _panes(half: Vector2) -> void:
	if _level == 2:
		return
	var number := 0
	for sided: float in [1.0, -1.0]:
		for i in 5:
			var from := lerpf(-half.x, 0.0, i / 5.0) + 0.03
			var to := lerpf(-half.x, 0.0, (i + 1.0) / 5.0) - 0.03
			for high: Array in [[Vector3(0.0, 0.36, half.y), Vector3(0.0, 1.1, half.y)], [Vector3(0.0, 1.1, half.y), Vector3(0.0, EAVES, half.y)], [Vector3(0.0, EAVES, half.y), Vector3(0.03, lerpf(EAVES, RIDGE, 0.5), half.y * 0.5)], [Vector3(0.03, lerpf(EAVES, RIDGE, 0.5), half.y * 0.5), Vector3(0.05, RIDGE, 0.0)]]:
				number += 1
				var lot := fposmod(number * 0.618, 1.0)
				# None in the door.
				if lot > 0.62 or sided > 0.0 and to > DOOR.x and (high[0] as Vector3).y < EAVES - 0.1:
					continue
				var a: Vector3 = high[0] * Vector3(1.0, 1.0, sided)
				var b: Vector3 = high[1] * Vector3(1.0, 1.0, sided)
				_pane([Vector3(from, 0, 0) + a, Vector3(to, 0, 0) + a, Vector3(to, 0, 0) + a.lerp(b, 0.35 if lot < 0.2 else 1.0), Vector3(from, 0, 0) + a.lerp(b, 0.85 if lot < 0.2 else 1.0)])
	for i in 16:
		var at := Vector3(_rng.randf_range(-0.6, half.x + 0.9), 0.05, _rng.randf_range(-1.6, 1.6))
		var turn := _rng.randf() * TAU
		var size := _rng.randf_range(0.08, 0.2)
		var corners := []
		for k: float in [0.0, 1.7, 3.1, 4.6]:
			corners.append(at + Vector3(cos(turn + k), 0.12 * sin(k), sin(turn + k)) * size)
		_pane(corners)


func _pane(corners: Array) -> void:
	var part := _part("garden_glass")
	var out: Vector3 = ((corners[1] as Vector3) - corners[0]).cross((corners[3] as Vector3) - corners[0]).normalized()
	for way: float in [1.0, -1.0]:
		var first: int = part.at.size()
		for i in 4:
			_corner(part, corners[i] + out * way * 0.002, out * way, Vector2(float(i == 1 or i == 2), float(i > 1)), Vector2.ZERO)
		_face(part, first, first + 1, first + 2, false)
		_face(part, first, first + 2, first + 3, false)


func _solid_glasshouse() -> PackedVector3Array:
	var faces := PackedVector3Array()
	for side: Array in _house_walls():
		var long: Vector3 = side[1] - side[0]
		faces.append_array(_box_body((side[0] + side[1]) / 2.0 + Vector3.UP * 0.15, Vector3(absf(long.x) + 0.3, 0.5, absf(long.z) + 0.3)))
	for x: float in [-HOUSE.x, -HOUSE.x / 2.0, 0.0, 1.6]:
		for sided: float in [-1.0, 1.0]:
			faces.append_array(_box_body(Vector3(x, 1.0, HOUSE.y * sided), Vector3(0.09, 1.6, 0.09)))
	# The standing half has bars all round it, but for its door.
	faces.append_array(_box_body(Vector3(-HOUSE.x / 2.0, 1.1, -HOUSE.y), Vector3(HOUSE.x, 1.5, 0.05)))
	faces.append_array(_box_body(Vector3((DOOR.x - HOUSE.x) / 2.0, 1.1, HOUSE.y), Vector3(HOUSE.x + DOOR.x, 1.5, 0.05)))
	# The bench, down to the ground.
	faces.append_array(_box_body(Vector3(-1.75, 0.4, -HOUSE.y + 0.5), Vector3(2.1, 0.84, 0.5)))
	var ridge := _fallen_ridge()
	for i in 2:
		var stands := _along((ridge[i] + ridge[i + 1]) / 2.0, ridge[i + 1] - ridge[i])
		for place: Vector3 in _box_body(Vector3.ZERO, Vector3(ridge[i].distance_to(ridge[i + 1]), 0.08, 0.08)):
			faces.append(stands * place)
	return faces


const PILLAR := 1.18
const HINGE := 0.88


## Two pillars, each with a plate on which their names stand, and between them a gate of which the one half hangs askew and neither has been shut for years.
func _gate(_unused: Dictionary) -> void:
	for sided: float in [-1.0, 1.0]:
		var at := Vector3(PILLAR * sided, 0.0, 0.0)
		for course in 5:
			var wide := 0.31 - 0.008 * course
			_stone(at + Vector3(0.01 * _rng.randfn(), 0.1 + 0.3 * course, 0.01 * _rng.randfn()), Vector3(wide, 0.152, wide), 0.06 * _rng.randfn())
		_stone(at + Vector3.UP * 1.52, Vector3(0.38, 0.075, 0.38), 0.03 * sided)
		if sided < 0.0:
			_stone(at + Vector3.UP * 1.76, Vector3.ONE * 0.2, 0.3)
		else:
			# The ball of this one fell off.
			_stone(at + Vector3(0.75, 0.1, 0.5), Vector3.ONE * 0.2, 1.3)
	_wing(Transform3D(Basis(Vector3.UP, 1.75) * Basis(Vector3.BACK, -0.1), Vector3(-HINGE, 0.1, -0.05)), 1.0)
	_wing(Transform3D(Basis(Vector3.UP, -1.25), Vector3(HINGE, 0.13, -0.05)), -1.0)
	var boards: Array[Transform3D] = []
	for sided: float in [-1.0, 1.0]:
		var plate := Vector3(PILLAR * sided, 1.03, 0.335)
		_metal.box(Transform3D(Basis.IDENTITY, plate), Vector3(0.56, 0.3, 0.02), BRASS)
		for x: float in [-0.25, 0.25]:
			_knob(plate + Vector3(x, 0.12, 0.01), Vector3.BACK, 0.014, IRON)
			_knob(plate + Vector3(x, -0.12, 0.01), Vector3.BACK, 0.014, IRON)
		boards.append(Transform3D(Basis.IDENTITY, plate + Vector3.BACK * 0.013))
	_tells = {&"boards": boards, &"board_size": Vector2(0.5, 0.25)}
	_ivy(PackedVector3Array([Vector3(PILLAR + 0.2, 0.1, 0.3), Vector3(PILLAR + 0.28, 0.9, 0.3), Vector3(PILLAR + 0.1, 1.5, 0.3)]), Vector3.BACK, 24, 0.3)


## Half a gate, from its hinges along x, or against it.
func _wing(stands: Transform3D, way: float) -> void:
	var wide := 0.84 * way
	var frame := PackedVector3Array([Vector3(0.0, 0.0, 0.0), Vector3(0.0, 1.05, 0.0), Vector3(wide * 0.5, 1.28, 0.0), Vector3(wide, 1.34, 0.0), Vector3(wide, 0.0, 0.0), Vector3(0.0, 0.0, 0.0)])
	for i in frame.size() - 1:
		_thin_metal(PackedVector3Array([stands * frame[i], stands * frame[i + 1]]), 0.02, BRASS)
	_thin_metal(PackedVector3Array([stands * Vector3(0.0, 0.48, 0.0), stands * Vector3(wide, 0.48, 0.0)]), 0.015, BRASS)
	for i in 5:
		var x := wide * (i + 1.0) / 6.0
		_thin_metal(PackedVector3Array([stands * Vector3(x, 0.0, 0.0), stands * Vector3(x, lerpf(1.05, 1.34, pow((i + 1.0) / 6.0, 0.7)), 0.0)]), 0.011, IRON)
	if _level < 2:
		_metal.wheel(stands * Transform3D(Basis.IDENTITY, Vector3(wide * 0.5, 0.76, 0.0)), 0.17, 14, 6, 0.03, 0)


func _solid_gate() -> PackedVector3Array:
	var faces := PackedVector3Array()
	for sided: float in [-1.0, 1.0]:
		faces.append_array(_box_body(Vector3(PILLAR * sided, 0.76, 0.0), Vector3(0.58, 1.72, 0.58)))
	for one: Array in [[Transform3D(Basis(Vector3.UP, 1.75), Vector3(-HINGE, 0.1, -0.05)), 0.42], [Transform3D(Basis(Vector3.UP, -1.25), Vector3(HINGE, 0.1, -0.05)), -0.42]]:
		for place in _box_body(Vector3(one[1], 0.6, 0.0), Vector3(0.84, 1.3, 0.06)):
			faces.append(one[0] * place)
	return faces


## A plate of brass on a stake, that leans to who stands before it.
func _label(_unused: Dictionary) -> void:
	_board(Transform3D(Basis(Vector3.BACK, PI / 2.0 + 0.03), Vector3(0.0, 0.3, -0.03)), Vector3(0.86, 0.05, 0.04))
	var stands := Transform3D(Basis(Vector3.BACK, 0.03) * Basis(Vector3.RIGHT, -0.38), Vector3(0.0, 0.76, 0.02))
	_metal.box(stands, Vector3(0.62, 0.36, 0.016), BRASS)
	for x: float in [-0.28, 0.28]:
		for y: float in [-0.15, 0.15]:
			_knob(stands * Vector3(x, y, 0.008), stands.basis.z, 0.012, IRON)
	var boards: Array[Transform3D] = [stands * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.011))]
	_tells = {&"boards": boards, &"board_size": Vector2(0.56, 0.31)}


func _solid_label() -> PackedVector3Array:
	return _box_body(Vector3(0.0, 0.4, 0.0), Vector3(0.3, 1.0, 0.16))


## A table with two cups, and at either side a chair with its back to it.
func _seats(_unused: Dictionary) -> void:
	for i in 3:
		_board(Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0.24 * (i - 1), 0.72, 0.0)), Vector3(0.72, 0.04, 0.22))
	for x: float in [-0.28, 0.28]:
		for z: float in [-0.28, 0.28]:
			_board(Transform3D(Basis(Vector3.BACK, PI / 2.0), Vector3(x, 0.34, z)), Vector3(0.74, 0.05, 0.05))
	for sided: float in [-1.0, 1.0]:
		var turned := Basis(Vector3.UP, 0.0 if sided > 0.0 else PI)
		var chair := Transform3D(turned * Basis(Vector3.UP, 0.12), Vector3(0.98 * sided, 0.0, 0.08 * sided))
		_board(chair * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.45, 0.0)), Vector3(0.44, 0.04, 0.44))
		for x: float in [-0.19, 0.19]:
			for z: float in [-0.19, 0.19]:
				var high := 0.96 if x < 0.0 else 0.46
				_board(chair * Transform3D(Basis(Vector3.BACK, PI / 2.0 + (0.05 if x < 0.0 else 0.0)), Vector3(x, high / 2.0 - 0.03, z)), Vector3(high, 0.045, 0.045))
		for y: float in [0.66, 0.84]:
			_board(chair * Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(-0.19 - 0.05 * (y - 0.45), y, 0.0)), Vector3(0.42, 0.1, 0.025))
		_metal.lathe(_along(Vector3(0.2 * sided, 0.74, 0.12 * sided), Vector3.UP), [Vector2(0.0, 0.0), Vector2(0.0, 0.036), Vector2(0.1, 0.045), Vector2(0.1, 0.039), Vector2(0.02, 0.032), Vector2(0.02, 0.0)], Machines.THIN[_level] + 3, BRASS)


func _solid_seats() -> PackedVector3Array:
	var faces := _box_body(Vector3(0.0, 0.32, 0.0), Vector3(0.74, 0.84, 0.72))
	for sided: float in [-1.0, 1.0]:
		faces.append_array(_box_body(Vector3(0.98 * sided, 0.18, 0.08 * sided), Vector3(0.44, 0.58, 0.44)))
		faces.append_array(_box_body(Vector3(0.77 * sided, 0.42, 0.06 * sided), Vector3(0.1, 1.02, 0.44)))
	return faces
