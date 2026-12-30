extends "res://tools/mage_shapes.gd"
## What stands at the resting places by the roads (#465; docs/design/trees-and-foliage.md, "The resting places"), for tools/generate_wonders.gd: the bed bush, the kettle gourd and the weathervane thistle, which
## mages grew and to which tinkerers added brass; and what travellers left there, a log or a stone to sit on and the ash of an old fire.
##
## The first three move, so the game draws each as a node of its own (scripts/world/bed_bush.gd, kettle_gourd.gd and wind_thistle.gd). A part that moves by itself is a node in the scene, with three levels of
## detail as the whole has: the "Head" and the "Bell" of a thistle, the "Lid", the "Steam" and the "Froth" of a gourd. The head has a blend shape "closed".
##
## The front of a bed, where its rim is low, and of a gourd, where its tap is, is towards z. What a colour says in a bed bush is in scenes/world/bed_bush.gdshaderinc, in the others in made_plant.gdshader.

const BED := "bed_bush_"
const GOURD := "kettle_gourd_"
const THISTLE := "wind_thistle_"
## Id -> what is made, as KINDS has it.
## nest: wide: how far its rim goes out; high: how high that is; hollow: how far to one side the hollow in it goes; long: how much longer it is than wide, front to back; back: how much higher it is at its back; low: how
## much of its rim is gone in front; flowers: the share of its twigs that flower.
## gourd: form: the outline; wide and high: of the gourd; hangs: how high its middle hangs; frame: which; colours: of its skin, and of the stripes on it.
## thistle: high: how high its neck is; bends: how crooked its stalk is; bulb: how large its head; buds: the heads that never opened, each [height, way]; leaves: at its foot.
const RESTING := {
	"bed_bush_a": ["nest", {"wide": 1.72, "high": 0.98, "hollow": 0.88, "long": 1.08, "back": 0.12, "low": 0.52, "flowers": 0.0}],
	"bed_bush_b": ["nest", {"wide": 1.6, "high": 0.9, "hollow": 0.82, "long": 1.0, "back": 0.75, "low": 0.6, "flowers": 0.0}],
	"bed_bush_c": ["nest", {"wide": 1.78, "high": 0.8, "hollow": 0.96, "long": 1.22, "back": 0.2, "low": 0.45, "flowers": 0.16}],
	"kettle_gourd_a": ["gourd", {"form": "pear", "wide": 0.4, "high": 0.86, "hangs": 1.02, "frame": "tripod", "ribs": 10, "skin": Color(0.83, 0.5, 0.16), "stripe": Color(0.32, 0.38, 0.13)}],
	"kettle_gourd_b": ["gourd", {"form": "bottle", "wide": 0.36, "high": 1.02, "hangs": 1.12, "frame": "crook", "ribs": 0, "skin": Color(0.72, 0.68, 0.36), "stripe": Color(0.35, 0.46, 0.2)}],
	"kettle_gourd_c": ["gourd", {"form": "flat", "wide": 0.52, "high": 0.66, "hangs": 0.98, "frame": "posts", "ribs": 13, "skin": Color(0.38, 0.45, 0.25), "stripe": Color(0.8, 0.6, 0.25)}],
	"wind_thistle_a": ["thistle", {"high": 1.52, "bends": 0.1, "bulb": 0.17, "buds": [[0.95, 2.4]], "leaves": 8}],
	"wind_thistle_b": ["thistle", {"high": 1.78, "bends": 0.05, "bulb": 0.15, "buds": [[1.2, 0.6], [0.9, 3.9], [1.35, 5.0]], "leaves": 7}],
	"wind_thistle_c": ["thistle", {"high": 1.34, "bends": 0.24, "bulb": 0.2, "buds": [], "leaves": 10}],
	"rest_log": ["rest_log", {}],
	"rest_stumps": ["rest_stumps", {}],
	"rest_stone": ["rest_stone", {}],
	"old_fire_a": ["old_fire", {"stones": 10, "sticks": 5, "spit": false}],
	"old_fire_b": ["old_fire", {"stones": 7, "sticks": 7, "spit": true}],
}
## The outline of a gourd: how wide it is, from its bottom to its top, against its widest.
const FORMS := {
	"pear": [0.02, 0.42, 0.74, 0.94, 1.0, 0.98, 0.88, 0.72, 0.56, 0.45, 0.4, 0.36],
	"bottle": [0.02, 0.5, 0.82, 0.98, 1.0, 0.9, 0.68, 0.48, 0.42, 0.47, 0.5, 0.4],
	"flat": [0.02, 0.5, 0.78, 0.94, 1.0, 1.0, 0.96, 0.87, 0.74, 0.58, 0.45, 0.34],
}
const GREEN := Color(0.36, 0.45, 0.31)
const PALE := Color(0.62, 0.68, 0.5)
const PURPLE := Color(0.62, 0.2, 0.6)
const PINK := Color(0.9, 0.5, 0.82)
## The colours of a gourd's stalk and of soot.
const VINE := Color(0.42, 0.5, 0.2)
const SOOT := Color(0.09, 0.08, 0.075)
## What light comes through: none, a leaf, a petal.
const NONE := 0.0
const LEAF := 0.45
const PETAL_THIN := 0.8

var _how := {}
## Surfaces of other scenes that are a part of this one: [mesh, surface, where].
var _borrowed: Array = []
## What the game has to know of it: the name of a meta of the scene, and its value.
var _tells := {}
## How far the head of a thistle is closed while it is made.
var _closed := 0.0


static func build(mesh: ArrayMesh, id: String, level: int) -> Variant:
	var made := new()
	made._begin(id, level)
	made.call("_" + RESTING[id][0], made._how)
	var solid := made._write(mesh)
	# One bumps into a simple body, and not into each leaf, leg and stone.
	var body: PackedVector3Array = made.call("_solid_" + RESTING[id][0]) if made.has_method("_solid_" + RESTING[id][0]) else solid
	return body


## What moves by itself, and what the game has to know, goes to the scene [param root].
static func tell(root: Node3D, id: String) -> void:
	var about := new()
	about._begin(id, 0)
	about.call("_" + RESTING[id][0], about._how)
	for what: StringName in about._tells:
		root.set_meta(what, about._tells[what])
	var parts := {}
	if id.begins_with(THISTLE):
		parts = {"Head": about._tells[&"neck"], "Bell": about._tells[&"hook"]}
	elif id.begins_with(GOURD):
		parts = {"Lid": about._tells[&"lid"], "Froth": Vector3.ZERO, "Steam": Vector3.ZERO}
	for part: String in parts:
		var node := Node3D.new()
		node.name = part
		node.position = parts[part]
		root.add_child(node)
		node.owner = root
		for level in 3:
			var shows := MeshInstance3D.new()
			shows.name = "%s_LOD%d" % [part, level]
			shows.mesh = _part_of(id, part, level)
			shows.visible = level == 0
			node.add_child(shows)
			shows.owner = root


static func _part_of(id: String, part: String, level: int) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var made := new()
	made._begin(id, level)
	made.call("_" + part.to_lower(), made._how)
	if part != "Head":
		made._write(mesh)
		return mesh
	# The same corners once more, as they are when it is closed.
	var closed := new()
	closed._begin(id, level)
	closed._closed = 1.0
	closed._head(closed._how)
	mesh.add_blend_shape("closed")
	mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	made._parts["water_brass"] = {"arrays": made._metal.arrays()}
	closed._parts["water_brass"] = {"arrays": closed._metal.arrays()}
	for material: String in made._parts:
		var open_: Array = made._arrays_of(material)
		var shut: Array = closed._arrays_of(material)
		var blends := []
		blends.resize(Mesh.ARRAY_MAX)
		for what: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT]:
			blends[what] = shut[what]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, open_, [blends])
		mesh.surface_set_material(mesh.get_surface_count() - 1, load(MATERIAL % material))
	return mesh


func _begin(id: String, level: int) -> void:
	_level = level
	_how = RESTING[id][1]
	_noise.seed = hash(id) % 10000
	_noise.frequency = 1.0
	_rng.seed = hash(id)
	_fine.seed = hash(id)
	_metal = Machines._Metal.new(level)
	_metal.chance.seed = hash(id)


# -- Meshes ------------------------------------------------------------------------

## A corner with a colour, and how much light comes through there.
func _coloured(part: Dictionary, at: Vector3, normal: Vector3, uv: Vector2, moves: float, sky: float, colour: Color, through := NONE) -> int:
	var colours: PackedColorArray = part.get_or_add("colour", PackedColorArray())
	colours.append(Color(colour, through))
	part.colour = colours
	return _corner(part, at, normal, uv, Vector2(moves, sky))


func _arrays_of(material: String) -> Array:
	var part: Dictionary = _parts[material]
	var arrays: Array = part.get("arrays", [])
	if arrays.is_empty():
		arrays.resize(Mesh.ARRAY_MAX)
		for what: Array in [[Mesh.ARRAY_VERTEX, "at"], [Mesh.ARRAY_NORMAL, "normal"], [Mesh.ARRAY_TEX_UV, "uv"], [Mesh.ARRAY_TEX_UV2, "uv2"], [Mesh.ARRAY_COLOR, "colour"], [Mesh.ARRAY_INDEX, "faces"]]:
			if part.has(what[1]):
				arrays[what[0]] = part[what[1]]
	var tool := SurfaceTool.new()
	tool.create_from_arrays(arrays)
	tool.generate_tangents()
	return tool.commit_to_arrays()


func _write(mesh: ArrayMesh) -> PackedVector3Array:
	var solid := PackedVector3Array()
	if not _metal.places.is_empty():
		_parts["water_brass"] = {"arrays": _metal.arrays()}
	for one: Array in _borrowed:
		var from: Mesh = one[0]
		var tool := SurfaceTool.new()
		tool.append_from(from, one[1], one[2])
		tool.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, from.surface_get_material(one[1]))
	for material: String in _parts:
		var part: Dictionary = _parts[material]
		if (part.arrays[Mesh.ARRAY_INDEX] if part.has("arrays") else part.faces).is_empty():
			continue
		for i: int in part.get("solid", []):
			solid.append(part.at[i])
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arrays_of(material))
		mesh.surface_set_material(mesh.get_surface_count() - 1, load(MATERIAL % material))
	return solid


## The mesh of a scene of assets/fallen/ or assets/rocks/, moved so that it is [param size] large and stands on the ground at [param at], turned by [param turn].
func _borrow(id: String, size: Vector3, at: Vector3, turn: float) -> void:
	var scene: Node3D = (load(RockField.scene_of(id)) as PackedScene).instantiate()
	var meshes := TreeField.meshes_of(scene)
	scene.free()
	var box: AABB = meshes[0].get_aabb()
	var fits := Transform3D(Basis.from_scale(size / box.size), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -Vector3(box.get_center().x, box.position.y, box.get_center().z))
	var lies := Transform3D(Basis(Vector3.UP, turn), at) * fits
	# A stone of a hand is as coarse as a boulder farther away.
	var mesh := meshes[mini(_level + int(size.x < 0.4), 2)]
	for surface in mesh.get_surface_count():
		_borrowed.append([mesh, surface, lies])


## A body that is turned round the upright through [param at], for what one bumps into: [param profile] is how far out and how high.
static func _round_body(at: Vector3, profile: Array[Vector2], sides := 10, long := 1.0) -> PackedVector3Array:
	var faces := PackedVector3Array()
	for i in profile.size() - 1:
		for side in sides:
			var ways: Array = [side, side + 1].map(func(k: int) -> Vector3: return Vector3(cos(TAU * k / sides), 0.0, sin(TAU * k / sides) * long))
			var low: Array = ways.map(func(way: Vector3) -> Vector3: return at + way * profile[i].x + Vector3.UP * profile[i].y)
			var high: Array = ways.map(func(way: Vector3) -> Vector3: return at + way * profile[i + 1].x + Vector3.UP * profile[i + 1].y)
			for face: Array in [[low[0], low[1], high[1]], [low[0], high[1], high[0]]]:
				if ((face[1] as Vector3) - face[0]).cross((face[2] as Vector3) - face[0]).length() > 1e-6:
					faces.append_array(face)
	return faces


# -- A bed bush --------------------------------------------------------------------

## How high its rim is there: low in front, where one steps in, and higher at its back.
func _rim(turn: float) -> float:
	var front := absf(angle_difference(turn, PI / 2.0))
	return _how.high * (1.0 - _how.low * exp(-pow(front / 0.62, 2.0)) + _how.back * smoothstep(0.9, 2.7, front)) * (1.0 + 0.09 * sin(5.0 * turn + _noise.seed) + 0.05 * sin(9.0 * turn))


## A place on it: [param s] goes from the ground outside, 0, over the rim, about 0.5, to the middle of the hollow, 1.
func _on_bed(turn: float, s: float) -> Vector3:
	var rim := _rim(turn)
	var wide: float = _how.wide
	var hollow: float = _how.hollow
	var floor_ := 0.19
	var middle := (wide + hollow) / 2.0 + 0.03
	var line: Array[Vector2] = [Vector2(0.84 * wide, -0.14), Vector2(0.95 * wide, 0.1 * rim), Vector2(wide, 0.4 * rim), Vector2(0.94 * wide, 0.76 * rim), Vector2(middle, rim), Vector2(1.1 * hollow, 0.86 * rim), Vector2(0.98 * hollow, lerpf(floor_, rim, 0.45)),
			Vector2(0.84 * hollow, floor_ + 0.1), Vector2(0.5 * hollow, floor_), Vector2(0.0, floor_ - 0.02)]
	var at := s * (line.size() - 1)
	var i := mini(floori(at), line.size() - 2)
	var found := line[i].cubic_interpolate(line[i + 1], line[maxi(i - 1, 0)], line[mini(i + 2, line.size() - 1)], at - i)
	found.x = maxf(found.x, 0.0)
	var way := Vector3(cos(turn), 0.0, sin(turn))
	# Soft lumps, as cushions that lie against each other.
	var lumps := 0.075 * sin(6.0 * turn + 1.7 * sin(7.0 * s)) * sin(9.0 * s + 1.0) + 0.16 * _noise.get_noise_3d(way.x * 1.4, 3.0 * s, way.z * 1.4)
	var out := found.x + lumps * smoothstep(0.0, 0.5, found.x) * (1.0 - smoothstep(0.7, 0.85, s))
	return Vector3(way.x * out, found.y + 0.4 * lumps * smoothstep(0.1, 0.3, s) * (1.0 - smoothstep(0.55, 0.8, s)) + 0.03 * _noise.get_noise_2d(way.x * out * 3.0, way.z * out * 3.0) * smoothstep(0.7, 0.9, s), way.z * out * _how.long)


## As scenes/world/bed_bush.gdshaderinc has it.
func _bed_look(turn: float, s: float, at: Vector3) -> Color:
	var up := clampf(at.y / _how.high, 0.0, 1.0)
	var inside := smoothstep(0.52, 0.64, s)
	var sky := lerpf(lerpf(0.35, 1.0, smoothstep(0.0, 0.7, up)), lerpf(0.62, 1.0, smoothstep(0.1, 0.9, up)), inside)
	var front := absf(angle_difference(turn, PI / 2.0))
	return Color(sky, inside, smoothstep(0.12, 0.85, at.y / _rim(turn)) * (1.0 - smoothstep(0.72, 0.84, s)), exp(-pow(front / 0.62, 2.0)))


func _nest(how: Dictionary) -> void:
	var sides: int = [56, 28, 16][_level]
	var rings: int = [30, 16, 9][_level]
	var part := _part("bed_moss")
	for ring in rings + 1:
		var s := float(ring) / rings
		for side in sides + 1:
			var turn := TAU * (side % sides) / sides
			var at := _on_bed(turn, s)
			var look := _bed_look(turn, s, at)
			_coloured(part, at, _bed_normal(turn, s), Vector2(turn, s), 0.0, 1.0, look, look.a)
	for ring in rings:
		for side in sides:
			var at := ring * (sides + 1) + side
			_face(part, at, at + 1, at + sides + 2, false)
			_face(part, at, at + sides + 2, at + sides + 1, false)
	# Its leaves, thick outside and over the rim, and thin where the down begins.
	var leaves := _part("bed_leaf")
	var count := int([2300, 900, 300][_level] * (1.0 + 0.7 * how.back))
	var size: float = [0.3, 0.42, 0.62][_level]
	var golden := 2.39996
	for i in count:
		# As many on each piece of its skin.
		var s := lerpf(0.03, 0.62, pow((i + 0.5) / count, 1.12))
		var turn := i * golden + 0.1 * _fine.randfn()
		if s > 0.5 and _fine.randf() < (s - 0.5) * 6.5:
			continue
		var at := _on_bed(turn, s)
		var normal := _bed_normal(turn, s)
		var cell: Rect2 = GARDEN_CELLS["lavender" if _fine.randf() < how.flowers * smoothstep(0.2, 0.4, s) else "sage"].grow(-0.003)
		# Twigs that lie on it as shingles do, and stand off it at their ends.
		var along := (Vector3.UP + Vector3(cos(turn), 0.0, sin(turn)) * 0.4 + 0.8 * Vector3(_fine.randfn(), 0.4 * _fine.randfn(), _fine.randfn())).slide(normal).normalized()
		var way := (along + normal * _fine.randf_range(0.35, 1.0)).normalized()
		var over := (normal + 0.3 * Vector3(_fine.randfn(), _fine.randfn(), _fine.randfn())).slide(way).normalized()
		var aside := way.cross(over)
		var large := size * _fine.randf_range(0.8, 1.2)
		var chance := _fine.randf()
		var look := _bed_look(turn, s, at)
		look.b = maxf(look.b, 0.1)
		look.r *= _fine.randf_range(0.8, 1.0)
		var first: int = leaves.at.size()
		for corner: Vector2 in [Vector2(-0.5, 0.0), Vector2(0.5, 0.0), Vector2(0.5, 1.0), Vector2(-0.5, 1.0)]:
			var place := at + normal * 0.025 - way * large * 0.14 + (aside * corner.x + way * corner.y) * large
			_coloured(leaves, place, (normal + 0.35 * way + aside * corner.x * 0.5).normalized(), Vector2(cell.position.x + cell.size.x * (0.5 + corner.x), cell.end.y - cell.size.y * corner.y), 0.022 * corner.y, chance, look, look.a)
		leaves.faces.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
	_tells = {&"hollow": Vector3(how.hollow, 0.19, how.hollow * how.long), &"rim": Vector3(how.wide, how.high, how.wide * how.long)}


func _bed_normal(turn: float, s: float) -> Vector3:
	var across := _on_bed(turn + 0.05, s) - _on_bed(turn - 0.05, s)
	var on := _on_bed(turn, minf(s + 0.02, 0.99)) - _on_bed(turn, maxf(s - 0.02, 0.0))
	var normal := across.cross(on).normalized()
	if not normal.is_normalized():
		return Vector3.UP
	return normal if normal.y > 0.0 or s < 0.2 and normal.dot(Vector3(cos(turn), 0.0, sin(turn))) > 0.0 else -normal


## Only the low cushion in it: one pushes through its rim.
func _solid_nest() -> PackedVector3Array:
	return _round_body(Vector3.ZERO, [Vector2(0.98 * _how.wide, -0.1), Vector2(0.8 * _how.wide, 0.07), Vector2(1.05 * _how.hollow, 0.15), Vector2(0.6 * _how.hollow, 0.19), Vector2(0.0, 0.18)] as Array[Vector2], 18, _how.long)


# -- A weathervane thistle ---------------------------------------------------------

func _stalk_at(up: float) -> Vector3:
	var t := up / float(_how.high)
	return Vector3(_how.bends * sin(t * PI * 1.2) * 0.8, up, _how.bends * 0.7 * sin(t * PI * 0.9 + 0.4) - _how.bends * 0.27)


func _thistle(how: Dictionary) -> void:
	var steps: int = [16, 8, 4][_level]
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	for i in steps + 1:
		var up: float = lerpf(-0.12, how.high, float(i) / steps)
		path.append(_stalk_at(up))
		radii.append(lerpf(0.05, 0.027, clampf(up / how.high, 0.0, 1.0)))
	_stem("thistle", path, radii, [12, 8, 5][_level], GREEN.lerp(PURPLE, 0.12), GREEN.lerp(PALE, 0.4), 0.16)
	# Its leaves: a rosette at its foot, and a few up the stalk, each smaller.
	var count: int = how.leaves
	for i in count:
		var turn := TAU * (i + 0.3 * _rng.randf()) / count
		_thistle_leaf(Vector3(cos(turn), 0.0, sin(turn)) * 0.04 + Vector3.UP * 0.05, turn, _rng.randf_range(0.62, 0.85), _rng.randf_range(0.55, 0.95), 0.75)
	for i in 6:
		var up: float = how.high * lerpf(0.2, 0.72, i / 5.0)
		_thistle_leaf(_stalk_at(up), i * 2.4 + 1.0, lerpf(0.55, 0.24, i / 5.0), 0.85, 0.6)
	# Heads that never opened, on stalks of their own.
	for bud: Array in how.buds:
		var from := _stalk_at(bud[0] - 0.22)
		var way := Vector3(cos(bud[1]), 0.0, sin(bud[1]))
		var twig := PackedVector3Array()
		var thin := PackedFloat32Array()
		for i in 5:
			var t := i / 4.0
			twig.append(from + way * 0.26 * sin(t * PI / 2.0) + Vector3.UP * 0.3 * t * t)
			thin.append(lerpf(0.018, 0.013, t))
		_stem("thistle", twig, thin, [7, 5, 3][_level], GREEN, GREEN, 0.1)
		_bulb(twig[-1], (Vector3.UP + way * 0.35).normalized(), 0.075, 1.0, 0.4)
	# The brass in which its head turns, and the arm with the bell.
	var neck := _stalk_at(how.high)
	_metal.lathe(_along(neck + Vector3.DOWN * 0.05, Vector3.UP), [Vector2(-0.05, 0.03), Vector2(-0.045, 0.046), Vector2(-0.015, 0.05), Vector2(0.0, 0.042), Vector2(0.05, 0.044), Vector2(0.055, 0.03)], Machines.THIN[_level] + 4, BRASS)
	var low := _stalk_at(how.high - 0.34)
	# Before the wind, so that the head doesn't knock against it.
	var out := Vector3(-0.864, 0.0, -0.503)
	_metal.lathe(_along(low, Vector3.UP), [Vector2(-0.04, 0.03), Vector2(-0.035, 0.05), Vector2(0.035, 0.05), Vector2(0.04, 0.03)], Machines.THIN[_level] + 4, BRASS)
	var hook := low + out * 0.31 + Vector3.UP * 0.08
	if _level < 2:
		var arm := PackedVector3Array()
		for i in 9:
			var t := i / 8.0
			arm.append(low + out * (0.04 + 0.27 * t) + Vector3.UP * (0.2 * sin(PI * 0.62 * t) - 0.02))
		_thin_metal(arm, 0.011, BRASS)
		_metal.lathe(_along(hook + Vector3.UP * 0.02, Vector3.FORWARD.cross(out)), [Vector2(-0.006, 0.011), Vector2(-0.006, 0.022), Vector2(0.006, 0.022), Vector2(0.006, 0.011)], 10, BRASS)
		_vane(low, out)
	_tells = {&"neck": neck, &"hook": hook}


## A thin rod along [param path], of a metal, without the flanges that a pipe has.
func _thin_metal(path: PackedVector3Array, size: float, metal: Machines.Band) -> void:
	var ways := _ways(path)
	var sides: int = [8, 5, 3][_level]
	var along := 0.0
	for i in path.size() - 1:
		var step := path[i].distance_to(path[i + 1])
		for side in sides:
			var normals: Array[Vector3] = []
			var corners := []
			for one: Array in [[i, side], [i, side + 1], [i + 1, side + 1], [i + 1, side]]:
				var turn: float = TAU * one[1] / sides
				var normal: Vector3 = (ways[one[0]][1] as Vector3) * cos(turn) + (ways[one[0]][2] as Vector3) * sin(turn)
				normals.append(normal)
				corners.append(path[one[0]] + normal * size)
			_metal_face(corners, normals, metal, [Vector2(0.03 * side, along), Vector2(0.03 * side + 0.03, along), Vector2(0.03 * side + 0.03, along + step), Vector2(0.03 * side, along + step)])
		along += step


## A plate under the arm, on which the tinkerer cut the four winds.
func _vane(at: Vector3, out: Vector3) -> void:
	_metal.box(_along(at + out * 0.13 + Vector3.UP * 0.03, out), Vector3(0.1, 0.055, 0.007), COPPER)


## A stem of one piece with its colours, [param below] at its foot, ribbed by [param deep] of its radius.
func _stem(material: String, path: PackedVector3Array, radii: PackedFloat32Array, sides: int, below: Color, above: Color, deep: float, moves := 0.0) -> void:
	var part := _part(material)
	var ways := _ways(path)
	var first: int = part.at.size()
	var along := 0.0
	for i in path.size():
		if i > 0:
			along += path[i].distance_to(path[i - 1])
		var t := float(i) / (path.size() - 1)
		for side in sides + 1:
			var turn := TAU * (side % sides) / sides
			var crest := 1.0 if side % 2 == 0 else 0.0
			var normal: Vector3 = (ways[i][1] as Vector3) * cos(turn) + (ways[i][2] as Vector3) * sin(turn)
			_coloured(part, path[i] + normal * radii[i] * (1.0 - deep * (1.0 - crest)), normal, Vector2(float(side) / sides * TAU * radii[i], along), moves * t, lerpf(0.7, 1.0, crest) * lerpf(0.6, 1.0, smoothstep(0.0, 0.25, along)), below.lerp(above, t).lightened(0.12 * crest))
	for i in path.size() - 1:
		for side in sides:
			var at := first + i * (sides + 1) + side
			_face(part, at, at + 1, at + sides + 2, false)
			_face(part, at, at + sides + 2, at + sides + 1, false)


## A long leaf with lobes that end in spines, folded along its pale rib, that rises and bends over.
func _thistle_leaf(foot: Vector3, turn: float, long: float, rise: float, falls: float) -> void:
	var part := _part("thistle")
	var out := Vector3(cos(turn), 0.0, sin(turn))
	var aside := out.cross(Vector3.UP)
	var lobes: int = [6, 5, 3][_level]
	var rib := func(t: float) -> Vector3: return foot + out * long * (0.93 * t) + Vector3.UP * long * (rise * t - falls * t * t)
	var lot := _rng.randf()
	var dark := GREEN.darkened(0.12 + 0.1 * lot)
	for sided: float in [-1.0, 1.0]:
		for lobe in lobes:
			var t0 := float(lobe) / lobes
			var t1 := float(lobe + 1) / lobes
			var wide := long * 0.23 * sin(PI * pow(lerpf(0.12, 0.96, (t0 + t1) / 2.0), 0.8))
			var low: Vector3 = rib.call(t0)
			var high: Vector3 = rib.call(t1)
			var ahead := (high - low).normalized()
			var up := aside.cross(ahead).normalized()
			up = up if up.y > 0.0 else -up
			var normal := (up * 0.9 - aside * sided * 0.35).normalized()
			var half := low.lerp(high, 0.42) + aside * sided * wide * 0.6 + up * wide * 0.28
			var tip := low.lerp(high, 0.8) + aside * sided * wide * 1.25 + up * wide * (0.5 + 0.2 * sin(lobe * 3.1)) + ahead * wide * 0.25
			var back := low.lerp(high, 0.05) + aside * sided * wide * 0.42 + up * wide * 0.2
			var moves := 0.035 * t1 * long
			var numbers: Array = [[low, PALE, 0.0], [high, PALE, 0.0], [half, dark, 0.02], [tip, PALE.lightened(0.25), 0.05], [back, dark, 0.02]]
			var first: int = part.at.size()
			for one: Array in numbers:
				_coloured(part, one[0], normal, Vector2((one[0] as Vector3).x + lot, (one[0] as Vector3).z), moves, lerpf(0.55, 1.0, t1), one[1], LEAF)
			for face: Array in [[0, 4, 2], [0, 2, 1], [4, 3, 2], [2, 3, 1]]:
				_face(part, first + face[0], first + face[1], first + face[2], false)


func _solid_thistle() -> PackedVector3Array:
	var faces := PackedVector3Array()
	for i in 4:
		var low: float = _how.high * i / 4.0
		var high: float = _how.high * (i + 1) / 4.0
		var from := _stalk_at(low)
		var to := _stalk_at(high)
		for side in 6:
			var ways: Array = [side, side + 1].map(func(k: int) -> Vector3: return Vector3(cos(TAU * k / 6.0), 0.0, sin(TAU * k / 6.0)) * 0.07)
			faces.append_array([from + ways[0], from + ways[1], to + ways[1], from + ways[0], to + ways[1], to + ways[0]])
	return faces


## The head that turns, from its neck up along y; how it is when it is closed goes by [member _closed].
func _head(how: Dictionary) -> void:
	var size: float = how.bulb
	_stem("thistle", PackedVector3Array([Vector3.UP * -0.005, Vector3.UP * 0.05, Vector3.UP * 0.1]), PackedFloat32Array([0.026, 0.024, 0.03]), [10, 7, 5][_level], GREEN, GREEN, 0.1)
	_metal.lathe(_along(Vector3.UP * 0.03, Vector3.UP), [Vector2(-0.022, 0.026), Vector2(-0.018, 0.04), Vector2(0.018, 0.04), Vector2(0.022, 0.026)], Machines.THIN[_level] + 2, BRASS)
	_bulb(Vector3.UP * 0.08, Vector3.UP, size, _closed, 1.0)


## A thistle's head: a round basket of scales with spines, and out of it the tuft. [param shut] is how far it is closed, and [param tuft] how large that tuft is.
func _bulb(foot: Vector3, up: Vector3, size: float, shut: float, tuft: float) -> void:
	var part := _part("thistle")
	var stands := Basis(up.cross(Vector3(0.31, 0.2, 0.93)).normalized(), up, Vector3.ZERO)
	stands.z = stands.x.cross(up)
	var large := size > 0.1
	var sides: int = ([18, 10, 6] if large else [9, 6, 4])[_level]
	var rings: int = ([9, 6, 4] if large else [5, 4, 3])[_level]
	var middle := foot + up * size * 0.86
	# The basket: a ball that is open above, a little flat below.
	var on := func(turn: float, fall: float) -> Vector3: return stands * (Vector3(sin(fall) * cos(turn), -cos(fall) * 0.92, sin(fall) * sin(turn)) * size)
	var last := lerpf(2.32, 2.5, shut)
	var first: int = part.at.size()
	for ring in rings + 1:
		var fall := last * ring / rings
		for side in sides + 1:
			var out: Vector3 = on.call(TAU * (side % sides) / sides, fall)
			_coloured(part, middle + out, out.normalized() if ring > 0 else -up, Vector2(float(side) / sides * size * 4.0, fall * size), 0.0, 0.7, GREEN.lerp(PURPLE, 0.35 * smoothstep(1.4, 2.3, fall)))
	for ring in rings:
		for side in sides:
			var at := first + ring * (sides + 1) + side
			_face(part, at, at + 1, at + sides + 2, false)
			_face(part, at, at + sides + 2, at + sides + 1, false)
	# The scales, each with a spine: open they stand off, closed the upper ones lean together over the tuft.
	var count: int = ([130, 62, 22] if large else [34, 16, 8])[_level]
	var apex := middle + up * size * (2.15 if large else 1.75)
	for i in count:
		var t := (i + 0.5) / count
		var turn := i * 2.39996
		var fall := lerpf(0.5, 2.36, pow(t, 0.85))
		var out: Vector3 = on.call(turn, fall)
		var at := middle + out
		var normal := out.normalized()
		var long: float = size * lerpf(0.55, 0.95, t) * [1.0, 1.25, 1.7][_level]
		var open_way := (normal * 0.8 + up * 0.62).normalized()
		var over := (up - normal * up.dot(normal)).normalized()
		var closed_way := (over * 0.95 + normal * 0.22).normalized()
		var reach: float = long
		var up_there := smoothstep(0.55, 0.85, t)
		closed_way = closed_way.slerp((apex - at).normalized(), up_there)
		reach = lerpf(long, lerpf(long, at.distance_to(apex) * 1.02, up_there), shut)
		var way := open_way.lerp(closed_way, shut).normalized()
		var aside := way.cross(normal).normalized()
		var wide: float = size * lerpf(0.2, 0.17, t) * [1.0, 1.35, 1.9][_level] * lerpf(1.0, lerpf(1.0, 1.5, up_there), shut)
		var bows := normal * size * 0.42 * up_there * shut
		var facing := (normal + way * 0.2).normalized()
		var colour := GREEN.lerp(PURPLE, 0.55 * smoothstep(0.5, 1.0, t)).lightened(0.08 * sin(i * 5.0))
		var begin: int = part.at.size()
		_coloured(part, at - aside * wide * 0.8, facing, Vector2(turn, 0.0), 0.0, 0.6, colour, 0.2)
		_coloured(part, at + aside * wide * 0.8, facing, Vector2(turn + 0.05, 0.0), 0.0, 0.6, colour, 0.2)
		_coloured(part, at + way * reach * 0.5 - aside * wide + bows, (facing - aside * 0.4).normalized(), Vector2(turn, 0.05), 0.0, 0.9, colour, 0.2)
		_coloured(part, at + way * reach * 0.5 + aside * wide + bows, (facing + aside * 0.4).normalized(), Vector2(turn + 0.05, 0.05), 0.0, 0.9, colour, 0.2)
		_coloured(part, at + way * reach, facing, Vector2(turn, 0.1), 0.0, 1.0, PALE.lightened(0.3), 0.2)
		part.faces.append_array([begin, begin + 1, begin + 3, begin, begin + 3, begin + 2, begin + 2, begin + 3, begin + 4])
	# The tuft: threads that stand out as a brush, and are drawn in when it closes.
	var threads: int = ([420, 170, 60] if large else [60, 26, 10])[_level]
	var mouth := middle + up * size * 0.62
	for i in threads:
		var t := (i + 0.5) / threads
		var turn := i * 2.39996
		var r := sqrt(t)
		var out: Vector3 = stands * Vector3(cos(turn), 0.0, sin(turn))
		var from := mouth + out * r * size * 0.66
		var way := (up + out * lerpf(0.05, 1.15, pow(r, 1.3))).normalized().lerp((up * 1.0 + out * -0.12 * r).normalized(), shut).normalized()
		var long := size * tuft * lerpf(1.75, 1.45, r) * (0.88 + 0.24 * fposmod(i * 0.754877, 1.0)) * lerpf(1.0, 0.62, shut)
		var aside := way.cross(out if absf(way.dot(out)) < 0.95 else up).normalized().rotated(way, i * 1.7)
		var wide: float = size * [0.034, 0.055, 0.1][_level]
		var bends := out * long * 0.16 * r * (1.0 - shut)
		var facing := (up * 0.6 + out * r + way * 0.3).normalized()
		var deep := PURPLE.darkened(0.25)
		var ends := PURPLE.lerp(PINK, 0.35 + 0.65 * fposmod(i * 0.569841, 1.0))
		var begin: int = part.at.size()
		var sway := 0.012 * (1.0 - shut)
		_coloured(part, from - aside * wide * 0.6, facing, Vector2(turn, 0.0), 0.0, 0.45, deep, PETAL_THIN)
		_coloured(part, from + aside * wide * 0.6, facing, Vector2(turn + 0.02, 0.0), 0.0, 0.45, deep, PETAL_THIN)
		_coloured(part, from + way * long * 0.66 - aside * wide + bends * 0.4, facing, Vector2(turn, 0.1), sway * 0.5, 0.85, PURPLE, PETAL_THIN)
		_coloured(part, from + way * long * 0.66 + aside * wide + bends * 0.4, facing, Vector2(turn + 0.02, 0.1), sway * 0.5, 0.85, PURPLE, PETAL_THIN)
		_coloured(part, from + way * long + bends, facing, Vector2(turn, 0.2), sway, 1.0, ends, PETAL_THIN)
		part.faces.append_array([begin, begin + 1, begin + 3, begin, begin + 3, begin + 2, begin + 2, begin + 3, begin + 4])


## The bell, which hangs down from where it swings.
func _bell(_unused: Dictionary) -> void:
	var stands := _along(Vector3.ZERO, Vector3.DOWN)
	var round_: int = Machines.ROUND[_level]
	_metal.lathe(stands, [Vector2(-0.015, 0.0), Vector2(-0.015, 0.016), Vector2(0.03, 0.018), Vector2(0.036, 0.034), Vector2(0.05, 0.052), Vector2(0.09, 0.062), Vector2(0.14, 0.072), Vector2(0.18, 0.092), Vector2(0.2, 0.115), Vector2(0.206, 0.116), Vector2(0.204, 0.106)], round_, BRASS)
	if _level < 2:
		# Its inside, and the clapper.
		_metal.lathe(stands, [Vector2(0.204, 0.106), Vector2(0.178, 0.085), Vector2(0.09, 0.054), Vector2(0.05, 0.0)], round_, IRON)
		_metal.lathe(stands, [Vector2(0.06, 0.006), Vector2(0.19, 0.006), Vector2(0.2, 0.024), Vector2(0.222, 0.024), Vector2(0.236, 0.0)], Machines.THIN[_level], IRON)


# -- A kettle gourd ----------------------------------------------------------------

const LID_FROM := 0.9

func _outline(t: float) -> float:
	var form: Array = FORMS[_how.form]
	var at := clampf(t, 0.0, 1.0) * (form.size() - 1)
	var i := mini(floori(at), form.size() - 2)
	return cubic_interpolate(form[i], form[i + 1], form[maxi(i - 1, 0)], form[mini(i + 2, form.size() - 1)], at - i) * _how.wide


## A place on its skin: [param t] is 0 at its bottom and 1 at its top.
func _on_gourd(turn: float, t: float) -> Vector3:
	var ribs: float = _how.ribs
	var deep := 0.0 if ribs == 0.0 else 0.085 * pow(absf(sin(turn * ribs / 2.0)), 0.6) * smoothstep(0.02, 0.25, t) * (1.0 - 0.5 * smoothstep(0.75, 1.0, t))
	var wide := _outline(t) * (1.0 - 0.085 * float(ribs > 0.0) + deep) * (1.0 + 0.05 * _noise.get_noise_3d(cos(turn) * 1.3, t * 2.0, sin(turn) * 1.3))
	return Vector3(cos(turn) * wide, _how.hangs + (t - 0.5) * _how.high, sin(turn) * wide)


func _gourd_skin(from: float, to: float, rings: int, off := Vector3.ZERO, closes := false) -> void:
	var part := _part("gourd_skin")
	var sides: int = maxi(_how.ribs * [6, 3, 1][_level] as int, [48, 24, 12][_level])
	var first: int = part.at.size()
	for ring in rings + 1:
		var t := lerpf(from, to, float(ring) / rings)
		for side in sides + 1:
			var turn := TAU * (side % sides) / sides
			var at := _on_gourd(turn, t)
			var across := _on_gourd(turn + 0.03, t) - _on_gourd(turn - 0.03, t)
			var up := _on_gourd(turn, minf(t + 0.015, 1.0)) - _on_gourd(turn, maxf(t - 0.015, 0.0))
			var normal := across.cross(up).normalized()
			if normal.dot(Vector3(cos(turn), 0.0, sin(turn)) + Vector3.UP * (t - 0.5) * 3.0) < 0.0:
				normal = -normal
			var stripes := 0.5 + 0.5 * cos(turn * (_how.ribs if _how.ribs > 0 else 9.0) + 2.0 * _noise.get_noise_2d(t * 3.0, cos(turn)) + PI)
			var speck := _noise.get_noise_3d(at.x * 9.0, at.y * 7.0, at.z * 9.0)
			var colour: Color = (_how.skin as Color).lerp(_how.stripe, clampf(smoothstep(0.45, 0.85, stripes + 0.6 * speck) * 0.85, 0.0, 1.0))
			# Soot at its bottom, over the fire.
			colour = colour.lerp(SOOT, 0.92 * smoothstep(0.3, 0.06, t + 0.09 * speck))
			_coloured(part, at - off, normal, Vector2(turn * 0.4, t * _how.high), 0.0, lerpf(0.6, 1.0, smoothstep(0.0, 0.5, t)), colour, 0.12)
	for ring in rings:
		for side in sides:
			var at := first + ring * (sides + 1) + side
			_face(part, at, at + 1, at + sides + 2, false)
			_face(part, at, at + sides + 2, at + sides + 1, false)
	if closes:
		# The underside of the lid, pale as the flesh.
		var middle := _coloured(part, Vector3(0.0, _on_gourd(0.0, from).y, 0.0) - off, Vector3.DOWN, Vector2.ZERO, 0.0, 0.3, Color(0.5, 0.42, 0.24))
		var ring_ := []
		for side in sides + 1:
			ring_.append(_coloured(part, _on_gourd(TAU * (side % sides) / sides, from) - off, Vector3.DOWN, Vector2.ZERO, 0.0, 0.3, Color(0.5, 0.42, 0.24)))
		for side in sides:
			_face(part, middle, ring_[side], ring_[side + 1], false)


func _gourd(how: Dictionary) -> void:
	_gourd_skin(0.0, LID_FROM, [22, 11, 6][_level])
	# Where the lid was cut out it is dark within.
	var part := _part("gourd_skin")
	var brim := _on_gourd(0.0, LID_FROM).y - 0.02
	var middle := _coloured(part, Vector3(0.0, brim, 0.0), Vector3.UP, Vector2.ZERO, 0.0, 0.15, SOOT)
	var around := []
	for side in 13:
		around.append(_coloured(part, _on_gourd(TAU * (side % 12) / 12.0, LID_FROM) + Vector3.DOWN * 0.012, Vector3.UP, Vector2.ZERO, 0.0, 0.2, SOOT))
	for side in 12:
		_face(part, middle, around[side], around[side + 1], false)
	# Straps of brass that hold it, and a ring round it.
	var hung := _outline(0.62)
	var up_at: float = how.hangs + 0.12 * how.high
	var ring_: int = [32, 16, 9][_level]
	_metal.lathe(_along(Vector3.UP * up_at, Vector3.UP), [Vector2(-0.022, hung - 0.02), Vector2(-0.022, hung + 0.028), Vector2(0.022, hung + 0.028), Vector2(0.022, hung - 0.02)], ring_, BRASS)
	call("_frame_" + how.frame, how, up_at, hung)
	# The spout: out of its side, up, and over; from there comes the steam.
	var at := _on_gourd(PI, 0.64)
	var spout := PackedVector3Array([at + Vector3(0.05, -0.02, 0.0), at + Vector3(-0.12, 0.0, 0.0), at + Vector3(-0.2, 0.1, 0.0), at + Vector3(-0.22, 0.24, 0.0), at + Vector3(-0.3, 0.3, 0.0)])
	_spout_of(spout)
	_tells = {&"lid": Vector3(0.0, _on_gourd(0.0, LID_FROM).y, 0.0), &"spout": spout[-1]}
	# The tap, before it, and the cup on its chain.
	var front := _on_gourd(PI / 2.0, 0.3)
	var valve := front + Vector3(0.0, 0.0, 0.1)
	_metal.lathe(_along(front + Vector3.FORWARD * 0.03, Vector3.BACK), [Vector2(0.0, 0.02), Vector2(0.035, 0.05), Vector2(0.045, 0.05), Vector2(0.05, 0.024), Vector2(0.13, 0.024)], Machines.THIN[_level] + 2, BRASS)
	_valve(valve, 0.036)
	if _level < 2:
		_thin_metal(PackedVector3Array([valve + Vector3.UP * 0.04, valve + Vector3.UP * 0.1]), 0.007, BRASS)
		_metal.box(Transform3D(Basis.IDENTITY, valve + Vector3.UP * 0.105), Vector3(0.11, 0.014, 0.02), BRASS)
		_thin_metal(PackedVector3Array([valve, valve + Vector3(0.0, 0.0, 0.07), valve + Vector3(0.0, -0.02, 0.105), valve + Vector3(0.0, -0.075, 0.115)]), 0.017, BRASS)
		_cup_on(valve + Vector3(0.05, 0.0, 0.0), how)
	_tells[&"tap"] = valve + Vector3(0.0, -0.075, 0.115)
	_vine(how, up_at)
	# The shine of its burner.
	var halo := _part("gourd_ember_halo")
	for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
		halo.faces.append(_corner(halo, _fire_at + Vector3.UP * 0.05, Vector3.UP, corner, Vector2.ZERO))


## Where the embers are.
var _fire_at := Vector3.ZERO


## A pipe that grows wider to its mouth.
func _spout_of(path: PackedVector3Array) -> void:
	var smooth := Curve3D.new()
	for i in path.size():
		var way := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]) * 0.18
		smooth.add_point(path[i], -way, way)
	var line := PackedVector3Array()
	var steps: int = [12, 7, 4][_level]
	for i in steps + 1:
		line.append(smooth.sample_baked(smooth.get_baked_length() * i / steps))
	_thin_metal(line, 0.032, COPPER)
	var end := (line[-1] - line[-2]).normalized()
	_metal.lathe(_along(line[-1], end), [Vector2(-0.02, 0.03), Vector2(-0.01, 0.042), Vector2(0.03, 0.05), Vector2(0.034, 0.044), Vector2(0.0, 0.026), Vector2(-0.01, 0.0)], Machines.THIN[_level] + 2, COPPER)
	_metal.lathe(_along(path[0].lerp(path[1], 0.55), path[1] - path[0]), [Vector2(-0.02, 0.03), Vector2(-0.015, 0.055), Vector2(0.015, 0.055), Vector2(0.02, 0.03)], Machines.THIN[_level] + 2, BRASS)


## The bowl with the ember crystals, on its feet or on an arm: [param high] is where they lie.
func _burner(high: float, wide: float) -> void:
	_fire_at = Vector3.UP * high
	_metal.lathe(_along(Vector3.UP * high, Vector3.UP), [Vector2(-0.1, 0.0), Vector2(-0.1, 0.35 * wide), Vector2(-0.07, 0.75 * wide), Vector2(-0.01, 0.97 * wide), Vector2(0.025, wide), Vector2(0.03, 0.93 * wide), Vector2(-0.02, 0.8 * wide), Vector2(-0.03, 0.0)], Machines.ROUND[_level], COPPER)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wonders: GDScript = load("res://tools/generate_wonders.gd")
	for i in [16, 9, 5][_level]:
		var out := Vector3(cos(i * 2.39996), 0.0, sin(i * 2.39996)) * wide * 0.72 * sqrt(i / 16.0)
		var up := (Vector3.UP + out * 3.4 + 0.3 * Vector3(_rng.randfn(), 0.0, _rng.randfn())).normalized()
		var long := lerpf(0.17, 0.08, i / 16.0) * _rng.randf_range(0.85, 1.2)
		wonders._prism(tool, Vector3.UP * (high - 0.04) + out, up, long, long * 0.2, _rng.randf() * TAU, _rng.randf())
	tool.index()
	_parts["ember"] = {"arrays": tool.commit_to_arrays()}


func _foot(at: Vector3) -> void:
	_metal.lathe(_along(at, Vector3.UP), [Vector2(-0.05, 0.05), Vector2(0.012, 0.055), Vector2(0.022, 0.03)], Machines.THIN[_level] + 2, IRON)


## Three legs that lean together over it.
func _frame_tripod(how: Dictionary, up_at: float, hung: float) -> void:
	var top := Vector3(0.0, how.hangs + 0.5 * how.high + 0.42, 0.0)
	for i in 3:
		# None before the tap.
		var turn := PI / 2.0 + PI / 3.0 + TAU * i / 3.0
		var out := Vector3(cos(turn), 0.0, sin(turn))
		var foot := out * 0.74
		_metal.pipe(PackedVector3Array([foot + Vector3.DOWN * 0.03, foot.lerp(top, 0.5) + out * 0.03, top - out * 0.05 + Vector3.UP * 0.06]), 0.021)
		_foot(foot)
		# A rod from the ring to each leg.
		_thin_metal(PackedVector3Array([Vector3.UP * up_at + out * hung, Vector3.UP * (up_at + 0.02) + out * (0.74 * (1.0 - up_at / top.y) + 0.02)]), 0.011, BRASS)
	_metal.lathe(_along(top, Vector3.UP), [Vector2(-0.05, 0.03), Vector2(-0.04, 0.085), Vector2(0.0, 0.095), Vector2(0.04, 0.085), Vector2(0.07, 0.04), Vector2(0.12, 0.028), Vector2(0.15, 0.0)], Machines.THIN[_level] + 4, BRASS)
	_burner(0.36, 0.23)
	for i in 3:
		var out := Vector3(cos(PI / 2.0 + TAU * i / 3.0), 0.0, sin(PI / 2.0 + TAU * i / 3.0))
		_thin_metal(PackedVector3Array([Vector3.UP * 0.28 + out * 0.13, Vector3.UP * 0.14 + out * 0.24, Vector3.DOWN * 0.03 + out * 0.22]), 0.014, IRON)


## One thick post that bends over it, on a foot of stone; the burner sits on an arm of it.
func _frame_crook(how: Dictionary, up_at: float, hung: float) -> void:
	var post := Vector3(0.52, 0.0, -0.3)
	var out := post.normalized()
	var top: float = how.hangs + 0.5 * how.high + 0.34
	_metal.pipe(PackedVector3Array([post + Vector3.DOWN * 0.05, post + Vector3.UP * (0.62 * top), post + Vector3.UP * (0.86 * top), post * 0.72 + Vector3.UP * top, post * 0.3 + Vector3.UP * (top + 0.03), Vector3.UP * (top - 0.02)]), 0.034)
	_metal.lathe(_along(post + Vector3.UP * 0.02, Vector3.UP), [Vector2(-0.05, 0.16), Vector2(0.02, 0.16), Vector2(0.035, 0.13), Vector2(0.05, 0.06), Vector2(0.12, 0.045)], Machines.ROUND[_level], BRASS)
	for i in 3:
		var turn := TAU * i / 3.0 + 0.5
		var way := Vector3(cos(turn), 0.0, sin(turn))
		_thin_metal(PackedVector3Array([Vector3.UP * (top - 0.04), Vector3.UP * lerpf(top, up_at, 0.45) + way * hung * 0.8, Vector3.UP * up_at + way * (hung + 0.015)]), 0.009, BRASS)
	var arm := 0.4
	_metal.pipe(PackedVector3Array([post + Vector3.UP * arm - out * 0.02, out * 0.16 + Vector3.UP * arm]), 0.022)
	_metal.lathe(_along(post + Vector3.UP * arm, Vector3.UP), [Vector2(-0.05, 0.036), Vector2(-0.045, 0.054), Vector2(0.045, 0.054), Vector2(0.05, 0.036)], Machines.THIN[_level] + 2, BRASS)
	_burner(arm + 0.05, 0.21)
	for i in 5:
		var turn := TAU * i / 5.0
		_borrow("boulder_c" if i % 2 == 0 else "boulder_d", Vector3(0.2, 0.13, 0.17), post + Vector3(cos(turn), -0.035, sin(turn)) * Vector3(0.2, 1.0, 0.2), turn)


## Two posts and a beam, for the wide one, which has a patch where it burst once.
func _frame_posts(how: Dictionary, up_at: float, hung: float) -> void:
	var top: float = how.hangs + 0.5 * how.high + 0.36
	for sided: float in [-1.0, 1.0]:
		var foot := Vector3(0.82 * sided, 0.0, -0.06)
		_metal.pipe(PackedVector3Array([foot + Vector3.DOWN * 0.05, foot + Vector3.UP * (top + 0.08)]), 0.028)
		_foot(foot)
		_thin_metal(PackedVector3Array([foot + Vector3(0.0, -0.03, 0.34), foot + Vector3.UP * 0.5]), 0.015, IRON)
		_thin_metal(PackedVector3Array([foot + Vector3(0.0, -0.03, -0.34), foot + Vector3.UP * 0.5]), 0.015, IRON)
		_thin_metal(PackedVector3Array([Vector3(sided * hung, up_at, 0.0), Vector3(sided * 0.6, up_at + 0.1, -0.03), foot + Vector3.UP * (up_at + 0.06)]), 0.014, BRASS)
		_thin_metal(PackedVector3Array([Vector3(sided * 0.24, top, -0.06), Vector3(sided * 0.3, lerpf(top, up_at, 0.5), 0.0), Vector3(sided * hung * 0.97, up_at, 0.0)]), 0.009, BRASS)
	_metal.pipe(PackedVector3Array([Vector3(-0.96, top, -0.06), Vector3(0.96, top, -0.06)]), 0.026)
	_burner(0.4, 0.27)
	for sided: float in [-1.0, 1.0]:
		_thin_metal(PackedVector3Array([Vector3(sided * 0.8, 0.3, -0.06), Vector3(sided * 0.24, 0.33, 0.0)]), 0.013, IRON)
	if _level < 2:
		var at := _on_gourd(PI / 2.0 - 0.75, 0.6)
		var normal: Vector3 = (at - Vector3.UP * how.hangs).normalized()
		_metal.box(_along(at + normal * 0.004, normal), Vector3(0.02, 0.17, 0.14), COPPER)
		for y: float in [-0.07, 0.0, 0.07]:
			for z: float in [-0.055, 0.055]:
				_knob(_along(at + normal * 0.012, normal) * Vector3(0.0, y, z), normal, 0.012)


## A cup with a dent, on a chain that hangs from the tap.
func _cup_on(from: Vector3, _unused: Dictionary) -> void:
	var at := from + Vector3(0.1, -0.24, 0.02)
	var links: int = [11, 5][_level]
	for i in links:
		var t := (i + 0.5) / links
		var place := from.lerp(at + Vector3.UP * 0.05, t) + Vector3.DOWN * 0.035 * sin(PI * t)
		var way := (at - from).normalized()
		_metal.box(_along(place, way) * Transform3D(Basis(Vector3.RIGHT, PI / 2.0 * (i % 2)), Vector3.ZERO), Vector3(0.28 / links * 1.15, 0.013, 0.005), IRON)
	# It hangs by its ear, a little tilted.
	var hangs := Transform3D(Basis(Vector3.BACK, 0.42), at + Vector3(0.045, -0.02, 0.0)) * _along(Vector3.ZERO, Vector3.DOWN)
	_metal.lathe(hangs, [Vector2(-0.01, 0.049), Vector2(-0.006, 0.053), Vector2(0.03, 0.05), Vector2(0.05, 0.044), Vector2(0.09, 0.043), Vector2(0.1, 0.034), Vector2(0.1, 0.0)], Machines.ROUND[_level] / 2 + 4, BRASS)
	_metal.lathe(hangs, [Vector2(-0.006, 0.049), Vector2(0.09, 0.038), Vector2(0.092, 0.0)], Machines.ROUND[_level] / 2 + 4, IRON)
	var ear := PackedVector3Array()
	for i in 6:
		var turn := PI * i / 5.0
		ear.append(hangs * Vector3(0.045 - 0.03 * cos(turn), 0.0, 0.0) + hangs.basis * Vector3(0.0, 0.0, 1.0) * (0.048 + 0.028 * sin(turn)) * (-1.0 if (hangs.basis * Vector3.BACK).x > 0.0 else 1.0))
	_thin_metal(ear, 0.006, BRASS)


## The vine on which it still grows: up from the ground, round the frame and to its shoulder, with a few large leaves.
func _vine(how: Dictionary, up_at: float) -> void:
	var root := Vector3(-0.62, -0.05, -0.55)
	var top: float = how.hangs + 0.5 * how.high
	var line := PackedVector3Array([root, root + Vector3(0.02, 0.3, 0.03), Vector3(-0.5, 0.6, -0.45), Vector3(-0.42, up_at * 0.92, -0.42), Vector3(-0.3, top + 0.02, -0.36), Vector3(-0.12, top + 0.16, -0.2), Vector3(-0.02, top + 0.1, -0.04), _on_gourd(-PI / 2.0, 0.84)])
	var smooth := Curve3D.new()
	for i in line.size():
		var way := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]) * 0.2
		smooth.add_point(line[i], -way, way)
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	var steps: int = [26, 13, 7][_level]
	var long := smooth.get_baked_length()
	for i in steps + 1:
		path.append(smooth.sample_baked(long * i / steps) + 0.02 * Vector3(sin(i * 1.9), 0.0, cos(i * 1.3)))
		radii.append(lerpf(0.024, 0.014, float(i) / steps))
	_stem("gourd_skin", path, radii, [8, 5, 3][_level], VINE.darkened(0.3), VINE, 0.15)
	for i in 11:
		var at := smooth.sample_baked(long * lerpf(0.1, 0.9, i / 10.0))
		var turn := i * 2.4 + 0.7
		var out := (Vector3(cos(turn), 0.25, sin(turn)) + (at * Vector3(1, 0, 1)).normalized() * 0.9).normalized()
		_gourd_leaf(at, out, _rng.randf_range(0.2, 0.31))
	# A flower, and tendrils that hold on.
	if _level < 2:
		_blossom(smooth.sample_baked(long * 0.62), Vector3(-0.8, 0.5, 0.35).normalized())
		for t: float in [0.36, 0.55, 0.74]:
			var from := smooth.sample_baked(long * t)
			var curl := PackedVector3Array()
			var thin := PackedFloat32Array()
			for i in 15:
				var k := i / 14.0
				curl.append(from + Vector3(-0.1 - 0.12 * k, 0.05 * sin(k * 3.0) - 0.06 * k, 0.04) + Vector3(0.0, cos(k * 15.0), sin(k * 15.0)) * 0.028 * smoothstep(0.1, 0.6, k) * (1.2 - k))
				thin.append(lerpf(0.005, 0.003, k))
			curl[0] = from
			_stem("gourd_skin", curl, thin, 3, VINE, VINE.lightened(0.2), 0.0)


## A round leaf with five shallow lobes on a stalk, its rib a little sunk, that hangs over at its edge.
func _gourd_leaf(from: Vector3, out: Vector3, size: float) -> void:
	var part := _part("gourd_skin")
	var middle := from + out * size * 0.55 + Vector3.UP * size * 0.2
	_stem("gourd_skin", PackedVector3Array([from, from.lerp(middle, 0.5) + Vector3.UP * 0.03, middle]), PackedFloat32Array([0.009, 0.007, 0.006]), [5, 3, 3][_level], VINE, VINE, 0.0, 0.01)
	var up := (Vector3.UP * 0.8 + out * 0.7).normalized()
	var ahead := (out - up * out.dot(up)).normalized()
	var aside := ahead.cross(up)
	var sides: int = [20, 10, 7][_level]
	var lot := _rng.randf()
	var green := Color(0.3, 0.42, 0.16).lerp(Color(0.46, 0.52, 0.2), lot)
	var rings: Array = [[0.0, 0.03, PALE.lerp(green, 0.4)], [0.55, 0.05, green.lightened(0.08)], [1.0, -0.12, green.darkened(0.1)]]
	var first: int = part.at.size()
	for ring: Array in rings:
		for side in sides + 1:
			var turn := TAU * (side % sides) / sides
			# Notched where its stalk comes in.
			var shape := (0.8 + 0.2 * pow(absf(cos(2.5 * turn)), 0.8)) * (1.0 - 0.55 * exp(-pow(angle_difference(turn, PI) / 0.3, 2.0)))
			var far: float = ring[0] * size * shape
			var at: Vector3 = middle + (ahead * cos(turn) + aside * sin(turn)) * far + up * size * (ring[1] + 0.05 * sin(5.0 * turn + lot * 9.0) * ring[0]) + Vector3.DOWN * size * 0.3 * ring[0] * maxf(cos(turn), 0.0)
			_coloured(part, at, (up + (at - middle) * 1.2 / size * 0.5).normalized(), Vector2(at.x + lot, at.z), 0.012 + 0.012 * ring[0], 1.0, ring[2], LEAF)
	for ring in 2:
		for side in sides:
			var at := first + ring * (sides + 1) + side
			_face(part, at, at + 1, at + sides + 2, false)
			_face(part, at, at + sides + 2, at + sides + 1, false)


func _blossom(at: Vector3, way: Vector3) -> void:
	var part := _part("gourd_skin")
	var ways := _ways(PackedVector3Array([at, at + way]))
	var first: int = part.at.size()
	var rings: Array = [[0.0, 0.012, 0.6], [0.06, 0.022, 0.8], [0.1, 0.07, 1.0]]
	for ring: Array in rings:
		for side in 11:
			var turn := TAU * (side % 10) / 10.0
			var out: Vector3 = (ways[0][1] as Vector3) * cos(turn) + (ways[0][2] as Vector3) * sin(turn)
			_coloured(part, at + way * (ring[0] + (0.025 if side % 2 == 0 and ring[2] == 1.0 else 0.0)) + out * ring[1], (way + out * 0.5).normalized(), Vector2(turn, ring[0]), 0.01, ring[2], Color(0.98, 0.72, 0.15).lerp(Color(1.0, 0.85, 0.35), ring[2]), PETAL_THIN)
	for ring in 2:
		for side in 10:
			var k := first + ring * 11 + side
			_face(part, k, k + 1, k + 12, false)
			_face(part, k, k + 12, k + 11, false)


## The top of the gourd, with its own stalk to lift it by; from where it was cut.
func _lid(how: Dictionary) -> void:
	var off := Vector3(0.0, _on_gourd(0.0, LID_FROM).y, 0.0)
	_gourd_skin(LID_FROM, 1.0, [5, 3, 2][_level], off, true)
	var top: float = how.hangs + 0.5 * how.high - off.y
	var wide := _outline(1.0)
	var part := _part("gourd_skin")
	var middle := _coloured(part, Vector3.UP * (top + 0.02), Vector3.UP, Vector2.ZERO, 0.0, 1.0, VINE)
	var ring_ := []
	for side in 13:
		ring_.append(_coloured(part, _on_gourd(TAU * (side % 12) / 12.0, 1.0) - off, (Vector3.UP * 2.0 + Vector3(cos(TAU * side / 12.0), 0.0, sin(TAU * side / 12.0))).normalized(), Vector2(side * 0.1, 0.0), 0.0, 1.0, (how.skin as Color).lerp(VINE, 0.3)))
	for side in 12:
		_face(part, middle, ring_[side], ring_[side + 1], false)
	_stem("gourd_skin", PackedVector3Array([Vector3.UP * (top - 0.01), Vector3(0.0, top + 0.05, 0.0), Vector3(0.025, top + 0.1, 0.01), Vector3(0.07, top + 0.12, 0.02)]), PackedFloat32Array([0.4 * wide, 0.024, 0.02, 0.022]), [9, 6, 4][_level], VINE, VINE.darkened(0.2), 0.2)


## Cards for the puffs, which all begin where the steam comes out.
func _steam(_unused: Dictionary) -> void:
	_gourd(_how)
	var spout: Vector3 = _tells[&"spout"]
	var lid: Vector3 = _tells[&"lid"]
	_parts.clear()
	_borrowed.clear()
	_metal = Machines._Metal.new(_level)
	var part := _part("gourd_steam")
	for i in [11, 7, 4][_level] + [9, 6, 3][_level]:
		var of_lid: bool = i >= [11, 7, 4][_level]
		var turn: float = i * 2.39996
		var way := Vector3(-0.75, 0.65, 0.0).normalized() if not of_lid else Vector3(cos(turn), 0.55, sin(turn)).normalized()
		var from := spout if not of_lid else lid + Vector3(cos(turn), 0.0, sin(turn)) * _outline(LID_FROM) * 0.9
		var first: int = part.at.size()
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			_corner(part, from, way, corner, Vector2(float(of_lid), fposmod(i * 0.618 + 0.1, 1.0)))
		part.faces.append_array([first, first + 1, first + 2, first, first + 2, first + 3])


## What comes out of one that boils over: froth round its lid, that runs down its sides and dried there.
func _froth(how: Dictionary) -> void:
	var white := Color(0.92, 0.86, 0.68)
	var count: int = [54, 30, 14][_level]
	for i in count:
		var turn := i * 2.39996
		var in_run := i % 3 > 0
		var t := LID_FROM + 0.015
		var size: float = _rng.randf_range(0.035, 0.065) * [1.0, 1.2, 1.6][_level]
		if in_run:
			# Down four sides, thinner and older as it goes.
			turn = TAU * (i % 4) / 4.0 + 0.4 + 0.16 * _rng.randfn()
			var down := _rng.randf()
			t = lerpf(LID_FROM, 0.36, down)
			size *= lerpf(1.0, 0.5, down)
		_blob(_on_gourd(turn, t), size, white.lerp(Color(0.72, 0.55, 0.28), smoothstep(0.85, 0.4, t)), Vector3(1.0, 1.45 if in_run else 0.85, 1.0))
	# And what fell on the ground, long ago.
	for i in [14, 8, 4][_level]:
		var turn: float = i * 2.39996
		_blob(Vector3(cos(turn), 0.0, sin(turn)) * (0.3 + 0.28 * sqrt(i / 14.0)), _rng.randf_range(0.06, 0.12), Color(0.6, 0.47, 0.27), Vector3(1.0, 0.25, 1.0))


func _blob(at: Vector3, size: float, colour: Color, form: Vector3) -> void:
	var part := _part("gourd_skin")
	var sides: int = [9, 6, 5][_level]
	var rings: int = [5, 4, 3][_level]
	var first: int = part.at.size()
	for ring in rings + 1:
		var fall := PI * ring / rings
		for side in sides + 1:
			var turn := TAU * (side % sides) / sides
			var way := Vector3(sin(fall) * cos(turn), cos(fall), sin(fall) * sin(turn))
			_coloured(part, at + way * form * size * (1.0 + 0.3 * _noise.get_noise_3dv(way * 2.0 + at * 9.0)), (way / form).normalized(), Vector2(turn * size, fall * size), 0.0, lerpf(0.6, 1.0, 0.5 + 0.5 * way.y), colour, 0.3)
	for ring in rings:
		for side in sides:
			var k := first + ring * (sides + 1) + side
			_face(part, k, k + 1, k + sides + 2, false)
			_face(part, k, k + sides + 2, k + sides + 1, false)


## A body round all of it, its frame too: one reaches the tap from before it, and gets caught between no legs.
func _solid_gourd() -> PackedVector3Array:
	var top: float = _how.hangs + 0.5 * _how.high
	match _how.frame:
		"tripod":
			return _round_body(Vector3.ZERO, [Vector2(0.62, -0.1), Vector2(0.56, 0.4), Vector2(0.46, _how.hangs), Vector2(0.3, top), Vector2(0.06, top + 0.5), Vector2(0.0, top + 0.6)] as Array[Vector2], 12)
		"crook":
			return _round_body(Vector3.ZERO, [Vector2(0.3, -0.1), Vector2(0.4, _how.hangs - 0.2), Vector2(0.4, _how.hangs), Vector2(0.2, top), Vector2(0.0, top + 0.15)] as Array[Vector2]) \
					+ _round_body(Vector3(0.52, 0.0, -0.3), [Vector2(0.2, -0.1), Vector2(0.06, 0.2), Vector2(0.05, top + 0.4), Vector2(0.0, top + 0.41)] as Array[Vector2], 8)
	var faces := _round_body(Vector3.ZERO, [Vector2(0.42, -0.1), Vector2(0.54, _how.hangs - 0.2), Vector2(0.54, _how.hangs), Vector2(0.3, top), Vector2(0.0, top + 0.15)] as Array[Vector2])
	for sided: float in [-1.0, 1.0]:
		faces.append_array(_round_body(Vector3(0.82 * sided, 0.0, -0.06), [Vector2(0.24, -0.1), Vector2(0.06, 0.5), Vector2(0.05, top + 0.44), Vector2(0.0, top + 0.45)] as Array[Vector2], 8))
	return faces


# -- What travellers left ----------------------------------------------------------

## A trunk that somebody sawed off and rolled here, on two stones, so that it doesn't rot or roll away.
func _rest_log(_unused: Dictionary) -> void:
	_borrow("sawn_log", Vector3(2.15, 0.36, 0.38), Vector3(0.0, 0.07, 0.0), 0.0)
	for sided: float in [-1.0, 1.0]:
		_borrow("boulder_c", Vector3(0.34, 0.2, 0.52), Vector3(0.68 * sided, -0.07, 0.02), 0.4 * sided)


func _solid_rest_log() -> PackedVector3Array:
	return _box_body(Vector3(0.0, 0.18, 0.0), Vector3(2.12, 0.46, 0.36))


## Three stumps, one of them lower.
func _rest_stumps(_unused: Dictionary) -> void:
	for one: Array in [[-0.62, 0.05, 0.5, 0.44, 0.3], [0.12, -0.16, 0.44, 0.46, 2.1], [0.84, 0.12, 0.54, 0.34, 4.0]]:
		_borrow("oak_sawn" if one[3] < 0.45 else "beech_sawn", Vector3(one[2] * 1.1, one[3] + 0.05, one[2]), Vector3(one[0], -0.05, one[1]), one[4])


func _solid_rest_stumps() -> PackedVector3Array:
	var faces := PackedVector3Array()
	for one: Array in [[-0.62, 0.05, 0.22, 0.44], [0.12, -0.16, 0.2, 0.46], [0.84, 0.12, 0.24, 0.34]]:
		faces.append_array(_round_body(Vector3(one[0], 0.0, one[1]), [Vector2(one[2] * 1.2, -0.1), Vector2(one[2], one[3] - 0.03), Vector2(0.0, one[3])] as Array[Vector2], 9))
	return faces


## A flat stone, as high as a chair, and a small one for one's feet.
func _rest_stone(_unused: Dictionary) -> void:
	_borrow("granite_d", Vector3(1.55, 0.56, 0.82), Vector3(0.0, -0.1, 0.0), 0.12)
	_borrow("granite_e", Vector3(0.52, 0.26, 0.4), Vector3(0.5, -0.09, 0.66), 1.2)


func _solid_rest_stone() -> PackedVector3Array:
	return _box_body(Vector3(0.0, 0.17, 0.0), Vector3(1.34, 0.5, 0.62))


static func _box_body(middle: Vector3, size: Vector3) -> PackedVector3Array:
	var box := BoxMesh.new()
	box.size = size
	var faces := box.get_faces()
	for i in faces.size():
		faces[i] += middle
	return faces


## A ring of stones, black within, with grey ash and the ends of burnt sticks; over some there is still a stick on two forks, for a pot.
func _old_fire(how: Dictionary) -> void:
	for i in int(how.stones):
		var turn := TAU * i / 10.0 + _rng.randf_range(-0.07, 0.07)
		var size := Vector3(_rng.randf_range(0.21, 0.3), _rng.randf_range(0.15, 0.22), _rng.randf_range(0.16, 0.22))
		_borrow(["granite_e", "boulder_d", "granite_d"][i % 3], size, Vector3(cos(turn) * 0.52, -0.07, sin(turn) * 0.5), PI / 2.0 - turn + _rng.randf_range(-0.4, 0.4))
	# Pale ash in the middle, and round it the ground that it burnt black.
	var sides: int = [22, 12, 7][_level]
	var on := func(r: float) -> Array:
		var row := []
		for side in sides + 1:
			var turn := TAU * (side % sides) / sides
			var way := Vector3(cos(turn), 0.0, sin(turn))
			var out := r * (1.0 + 0.3 * _noise.get_noise_2d(way.x * 2.0, way.z * 2.0) * float(r > 0.0 and r < 0.5))
			var high := 0.06 * (1.0 - pow(out / 0.52, 2.0)) - 0.02 + 0.025 * _noise.get_noise_2d(way.x * out * 9.0, way.z * out * 9.0)
			row.append([way * out + Vector3.UP * high, Vector2(way.x, way.z) * out * 1.4, 1.0])
		return row
	for part: Array in [["old_ash", [0.0, 0.16, 0.34]], ["old_coal", [0.34, 0.44, 0.52]]]:
		var rows: Array[Array] = []
		var inside := PackedVector3Array()
		for r: float in part[1]:
			rows.append(on.call(r))
			inside.append(Vector3.DOWN)
		_skin(part[0], 0.0, rows, inside, false)
	for i in int(how.sticks):
		var turn := i * 2.1 + 0.5
		var way := Vector3(cos(turn), 0.0, sin(turn))
		var from := way * 0.33 + Vector3.UP * 0.05
		var to := way * -0.06 + Vector3(0.0, 0.08, 0.0)
		_bark("old_coal", PackedVector3Array([from, from.lerp(to, 0.5) + Vector3.UP * 0.012, to]), PackedFloat32Array([0.026, 0.029, 0.013]), [7, 5, 3][_level], Vector2(1.0, 0.5))
	if how.spit:
		for sided: float in [-1.0, 1.0]:
			var foot := Vector3(0.72 * sided, -0.1, 0.05 * sided)
			var fork := Vector3(0.68 * sided, 0.72, 0.0)
			_pole(foot, fork, 0.024)
			for way: float in [-1.0, 1.0]:
				_pole(fork + Vector3.DOWN * 0.02, fork + Vector3(0.03 * sided, 0.13, 0.08 * way), 0.015)
		_pole(Vector3(-0.86, 0.755, 0.0), Vector3(0.84, 0.775, 0.0), 0.018)


## The stones are stepped over; the forks one bumps into.
func _solid_old_fire() -> PackedVector3Array:
	var faces := _round_body(Vector3.ZERO, [Vector2(0.64, -0.1), Vector2(0.58, 0.07), Vector2(0.4, 0.07), Vector2(0.0, 0.03)] as Array[Vector2], 12)
	if _how.spit:
		for sided: float in [-1.0, 1.0]:
			faces.append_array(_round_body(Vector3(0.7 * sided, 0.0, 0.0), [Vector2(0.05, -0.1), Vector2(0.05, 0.82), Vector2(0.0, 0.83)] as Array[Vector2], 6))
	return faces
