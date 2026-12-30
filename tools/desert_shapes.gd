extends RefCounted
## The shapes of what grows and stands in the Ochre Waste (#415; docs/design/trees-and-foliage.md, "Cacti and other plants of the desert"), for tools/generate_wonders.gd: cacti with
## the ribs that they have, palms, thorn trees and glassthorns of trunks and branches that are grown anew for each, and bushes and flowers that were scanned whole. Every level of detail
## is made of the same trunk and arms, with fewer sides and fewer leaves. The mounds and the bones are of the shapes that tools/generate_rock_shapes.py makes.

const Rocks := preload("res://tools/generate_rocks.gd")
const Fallen := preload("res://tools/generate_fallen.gd")
const MATERIAL := "res://assets/wonders/%s.tres"
## The parts, as cactus.gdshader has them.
const SKIN := 0.0
const SPINE := 1.0
const PETAL := 2.0
const FRUIT := 3.0
## As CELLS in tools/generate_desert_textures.py: x, y, width and height, in parts of the texture.
const CELLS := {"frond": Rect2(0.0, 0.0, 0.25, 0.75), "frond_dry": Rect2(0.25, 0.0, 0.25, 0.75), "grass": Rect2(0.0, 0.75, 0.25, 0.25), "sunthread": Rect2(0.25, 0.75, 0.25, 0.25),
		"thorn_a": Rect2(0.5, 0.0, 0.5, 0.5), "thorn_b": Rect2(0.5, 0.5, 0.5, 0.5)}
## The whole flower of a gazania in its texture.
const GAZANIA := Rect2(0.01, 0.655, 0.32, 0.33)
## A green place in it.
const STALK := Vector2(0.46, 0.27)
## Id -> what is made, by the function of that name, and what it needs to know.
## column: how high it is, how thick, its ribs, and its arms: how high up each begins, which way, how far out and how far up it goes, and how thick it is.
## tree: how high the trunk is and how thick, how high the crown and how far out it goes, how it forks, how crooked it is, and what is on it.
const KINDS := {
	"column_a": ["column", {"high": 6.4, "thick": 0.31, "ribs": 15, "arms": [[2.3, 0.3, 0.85, 2.5, 0.2], [2.9, 3.3, 0.8, 1.7, 0.19], [3.6, 1.9, 0.62, 1.1, 0.16]]}],
	"column_b": ["column", {"high": 8.3, "thick": 0.38, "ribs": 17, "arms": [[2.6, 0.0, 1.05, 3.6, 0.24], [3.1, 2.5, 0.95, 2.5, 0.22], [2.9, 4.4, 1.0, 3.1, 0.23], [4.3, 1.3, 0.7, 1.5, 0.18], [4.9, 5.5, 0.66, 1.2, 0.17]]}],
	"column_c": ["column", {"high": 3.4, "thick": 0.24, "ribs": 13, "arms": []}],
	"organ_a": ["organ", {"pipes": 15, "high": 4.4, "wide": 0.95, "thick": 0.155, "ribs": 8}],
	"organ_b": ["organ", {"pipes": 8, "high": 2.5, "wide": 0.55, "thick": 0.13, "ribs": 7}],
	"barrel_a": ["barrel", {"balls": [[0.0, 0.0, 0.46, 1.15, 22]]}],
	"barrel_b": ["barrel", {"balls": [[0.0, 0.0, 0.3, 0.9, 18], [0.5, 0.12, 0.23, 0.95, 15], [0.1, -0.46, 0.17, 0.85, 13]]}],
	"paddle_a": ["paddle", {"stems": 5, "tiers": 3, "pad": 0.34}],
	"paddle_b": ["paddle", {"stems": 4, "tiers": 2, "pad": 0.25}],
	"coil_a": ["coil", {"coils": [[0.0, 0.0, 0.52, 2.5, 5.5, 0.2, 0.0]]}],
	"coil_b": ["crozier", {"stems": [[0.0, 0.0, 1.75, 0.43, 0.15, 0.4], [0.42, 0.3, 1.1, 0.3, 0.11, 2.2], [-0.35, 0.28, 0.7, 0.2, 0.085, 4.3]]}],
	"cushion_a": ["cushion", {"globes": 34, "wide": 0.55, "high": 0.24}],
	"cushion_b": ["cushion", {"globes": 17, "wide": 0.32, "high": 0.17}],
	"date_palm_a": ["palm", {"trunks": [[0.0, 0.0, 8.6, 0.9, 0.3, 0.24]], "fronds": 44, "long": 3.7, "dry": 13, "dates": 6}],
	"date_palm_b": ["palm", {"trunks": [[0.0, 0.0, 6.1, 2.3, 2.6, 0.22]], "fronds": 38, "long": 3.4, "dry": 9, "dates": 4}],
	"date_palm_c": ["palm", {"trunks": [[0.0, 0.0, 1.5, 0.35, 0.8, 0.2], [0.75, 0.3, 0.55, 0.2, 3.5, 0.17], [-0.45, 0.65, 0.25, 0.1, 2.0, 0.15]], "fronds": 20, "long": 2.5, "dry": 4, "dates": 0}],
	"thorn_tree_a": ["tree", {"trunk": 1.9, "thick": 0.24, "high": 5.4, "wide": 3.9, "forks": 4, "crooked": 0.3, "bark": "thorn_bark", "leaves": 210, "card": 1.5}],
	"thorn_tree_b": ["tree", {"trunk": 1.2, "thick": 0.17, "high": 3.7, "wide": 2.7, "forks": 3, "crooked": 0.42, "bark": "thorn_bark", "leaves": 120, "card": 1.3}],
	"thorn_bush_a": ["tree", {"trunk": 0.2, "thick": 0.055, "high": 1.35, "wide": 1.0, "forks": 5, "crooked": 0.5, "bark": "thorn_bark", "leaves": 42, "card": 0.95, "soft": true}],
	"glassthorn_a": ["tree", {"trunk": 1.6, "thick": 0.23, "high": 4.7, "wide": 2.6, "forks": 4, "crooked": 0.6, "bark": "glassthorn_bark", "thorns": 420, "thorn": 0.55}],
	"glassthorn_b": ["tree", {"trunk": 1.0, "thick": 0.17, "high": 3.2, "wide": 2.2, "forks": 3, "crooked": 0.7, "bark": "glassthorn_bark", "thorns": 280, "thorn": 0.48}],
	"glassthorn_c": ["tree", {"trunk": 0.3, "thick": 0.09, "high": 1.5, "wide": 0.9, "forks": 4, "crooked": 0.7, "bark": "glassthorn_bark", "thorns": 150, "thorn": 0.36}],
	"dead_tree_a": ["tree", {"trunk": 1.7, "thick": 0.21, "high": 4.5, "wide": 2.7, "forks": 3, "crooked": 0.65, "bark": "dead_bark"}],
	"dead_trunk_a": ["dead_trunk", {}],
	"scrub_a": ["scan", {"scan": "wild_rooibos_bush", "material": "scrub", "nodes": ["_b", "_e", "_e"], "grown": 1.5, "wind": 0.05}],
	"scrub_b": ["scan", {"scan": "wild_rooibos_bush", "material": "scrub", "nodes": ["_c", "_e", "_e"], "grown": 1.35, "wind": 0.05}],
	"gazania_a": ["patch", {"scan": "flower_gazania", "material": "gazania", "nodes": ["_a_LOD0", "_b_LOD0", "_c_LOD0"], "plants": 9, "wide": 0.55, "grown": 1.35}],
	"dry_grass_a": ["tufts", {"cell": "grass", "tufts": 5, "wide": 0.55, "high": 0.62}],
	"sunthread_a": ["tufts", {"cell": "sunthread", "tufts": 6, "wide": 0.42, "high": 0.42}],
	"mound_a": ["shape", {"shape": "mound_a", "material": "mound", "triangles": [7000, 2200, 600]}],
	"mound_b": ["shape", {"shape": "mound_b", "material": "mound", "triangles": [3200, 1000, 260]}],
	"mound_c": ["shape", {"shape": "mound_c", "material": "mound", "triangles": [10000, 3200, 850]}],
	"bone_skull": ["shape", {"shape": "bone_skull", "material": "bone", "triangles": [9000, 2600, 650]}],
	"bone_ribs": ["shape", {"shape": "bone_ribs", "material": "bone_large", "triangles": [15000, 5200, 1700]}],
}

## Material -> its corners and faces, and which of them are solid.
var _parts := {}
var _level := 0
## For what all levels of detail have, and for what one has more of.
var _rng := RandomNumberGenerator.new()
var _fine := RandomNumberGenerator.new()


## The surfaces of the kind [param id] in [param mesh], in that level of detail; and the corners of the faces that are solid. Null when it can't be made.
static func build(mesh: ArrayMesh, id: String, level: int) -> Variant:
	return new()._made(mesh, id, KINDS[id], level)


func _made(mesh: ArrayMesh, id: String, how: Array, level: int) -> Variant:
	_level = level
	_rng.seed = hash(id)
	_fine.seed = hash(id)
	if how[0] == "shape":
		var arrays := Rocks._shape(how[1].shape)
		if arrays.is_empty():
			return null
		_parts[how[1].material] = {"arrays": Fallen._simplified(arrays, how[1].triangles[level])}
	elif not call("_" + how[0], how[1]):
		return null
	return _write(mesh)


func _write(mesh: ArrayMesh) -> PackedVector3Array:
	var solid := PackedVector3Array()
	for material: String in _parts:
		var part: Dictionary = _parts[material]
		var arrays: Array = part.get("arrays", [])
		if arrays.is_empty():
			arrays.resize(Mesh.ARRAY_MAX)
			for what: Array in [[Mesh.ARRAY_VERTEX, "at"], [Mesh.ARRAY_NORMAL, "normal"], [Mesh.ARRAY_TEX_UV, "uv"], [Mesh.ARRAY_TEX_UV2, "uv2"], [Mesh.ARRAY_INDEX, "faces"]]:
				arrays[what[0]] = part[what[1]]
			for i: int in part.solid:
				solid.append(part.at[i])
		else:
			arrays[Mesh.ARRAY_COLOR] = null
			for i: int in arrays[Mesh.ARRAY_INDEX]:
				solid.append(arrays[Mesh.ARRAY_VERTEX][i])
		if (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
			continue
		var tool := SurfaceTool.new()
		tool.create_from_arrays(arrays)
		tool.index()
		if ResourceLoader.exists(MATERIAL % material) and (load(MATERIAL % material) as ShaderMaterial).shader.resource_path.get_file() in ["fallen.gdshader", "painterly_prop.gdshader"]:
			tool.generate_tangents()
		tool.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, load(MATERIAL % material))
	return solid


# -- What all are made of ----------------------------------------------------------

func _part(material: String) -> Dictionary:
	return _parts.get_or_add(material, {"at": PackedVector3Array(), "normal": PackedVector3Array(), "uv": PackedVector2Array(), "uv2": PackedVector2Array(), "faces": PackedInt32Array(), "solid": PackedInt32Array()})


func _corner(part: Dictionary, at: Vector3, normal: Vector3, uv: Vector2, uv2: Vector2) -> int:
	part.at.append(at)
	part.normal.append(normal)
	part.uv.append(uv)
	part.uv2.append(uv2)
	return part.at.size() - 1


## A face whose front is the side that its normals are on.
func _face(part: Dictionary, a: int, b: int, c: int, solid: bool) -> void:
	var facing: Vector3 = ((part.at[c] as Vector3) - part.at[a]).cross((part.at[b] as Vector3) - part.at[a])
	if facing.length_squared() < 1e-14:
		return
	if facing.dot((part.normal[a] as Vector3) + part.normal[b] + part.normal[c]) < 0.0:
		var other := b
		b = c
		c = other
	part.faces.append_array([a, b, c])
	if solid:
		part.solid.append_array([a, b, c])


## Faces between rows of corners, each of [where, uv, sky]; [param inside] is of each row the place that it goes round.
func _skin(material: String, kind: float, rows: Array[Array], inside: PackedVector3Array, solid := true) -> void:
	var part := _part(material)
	var first := []
	for row in rows.size():
		var count: int = rows[row].size() - 1
		for i in count + 1:
			var here := i % count
			var round_: Vector3 = (rows[row][(here + 1) % count][0] as Vector3) - rows[row][(here + count - 1) % count][0]
			var down: Vector3 = (rows[mini(row + 1, rows.size() - 1)][here][0] as Vector3) - rows[maxi(row - 1, 0)][here][0]
			var normal := round_.cross(down).normalized()
			var out: Vector3 = rows[row][here][0] - inside[row]
			if not normal.is_normalized():
				normal = out.normalized() if out.length() > 1e-6 else Vector3.UP
			elif normal.dot(out) < 0.0:
				normal = -normal
			var number := _corner(part, rows[row][i][0], normal, rows[row][i][1], Vector2(kind, rows[row][i][2]))
			if i == 0:
				first.append(number)
	for row in rows.size() - 1:
		for i in rows[row].size() - 1:
			_face(part, first[row] + i, first[row] + i + 1, first[row + 1] + i + 1, solid)
			_face(part, first[row] + i, first[row + 1] + i + 1, first[row + 1] + i, solid)


## Of each place of a [param path] which way is ahead, and one that is square to it and turns with it as little as can be.
static func _ways(path: PackedVector3Array) -> Array:
	var found := []
	var one := Vector3.ZERO
	for i in path.size():
		var ahead := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		one = (one - ahead * one.dot(ahead)).normalized() if one != Vector3.ZERO else ahead.cross(Vector3(0.13, 0.31, 1.0)).normalized()
		found.append([ahead, one, ahead.cross(one)])
	return found


## The arm of a cactus along [param path], with so many ribs and a round end; the ribs are [param deep] of its radius high.
func _arm(material: String, path: PackedVector3Array, radii: PackedFloat32Array, ribs: int, deep: float, sky := 1.0) -> void:
	var each: int = [4, 2, 1][_level]
	var sides := ribs * each if _level < 2 else clampi(ribs / 2, 5, 8)
	var places := PackedVector3Array()
	var wide := PackedFloat32Array()
	for i in path.size():
		if _level < 2 or i % 2 == 0 or i == path.size() - 1:
			places.append(path[i])
			wide.append(radii[i])
	# Its end is half a ball, a little long.
	var top := places[-1]
	var over := (places[-1] - places[-2]).normalized()
	var round_: int = [5, 3, 2][_level]
	for i in range(1, round_ + 1):
		var turn := PI / 2.0 * i / round_
		places.append(top + over * radii[-1] * 1.15 * sin(turn))
		wide.append(radii[-1] * cos(turn))
	var ways := _ways(places)
	var rows: Array[Array] = []
	var along := 0.0
	for i in places.size():
		if i > 0:
			along += places[i].distance_to(places[i - 1])
		var row := []
		for side in sides + 1:
			var turn := TAU * (side % sides) / sides
			var across := float(side) * ribs / sides
			var crest := 0.5 + 0.5 * cos(TAU * across) if _level < 2 else 0.5
			# Round crests, and sharp valleys between them.
			var out := wide[i] * (1.0 - deep * (1.0 - sqrt(crest)))
			row.append([places[i] + ((ways[i][1] as Vector3) * cos(turn) + (ways[i][2] as Vector3) * sin(turn)) * out, Vector2(across, along), sky])
		rows.append(row)
	_skin(material, SKIN, rows, places)
	if _level == 0:
		_spines(material, places, wide, ways, ribs)


## Spines from the cushions that cactus.gdshader draws.
func _spines(material: String, places: PackedVector3Array, wide: PackedFloat32Array, ways: Array, ribs: int) -> void:
	var step: float = (load(MATERIAL % material) as ShaderMaterial).get_shader_parameter("step_along")
	var part := _part(material)
	var along := 0.0
	for i in places.size() - 1:
		var long := places[i].distance_to(places[i + 1])
		for rib in ribs:
			var from := ceili((along / step) + 0.5 * (rib % 2) - 0.5)
			while (from + 0.5 - 0.5 * (rib % 2)) * step < along + long:
				var t := ((from + 0.5 - 0.5 * (rib % 2)) * step - along) / long
				from += 1
				if t < 0.0:
					continue
				var turn := TAU * rib / ribs
				var out: Vector3 = (ways[i][1] as Vector3) * cos(turn) + (ways[i][2] as Vector3) * sin(turn)
				var aside: Vector3 = (ways[i][0] as Vector3).cross(out)
				var at := places[i].lerp(places[i + 1], t) + out * lerpf(wide[i], wide[i + 1], t) * 0.98
				for k in 2:
					_spine(part, at, (out + aside * _fine.randf_range(-0.9, 0.9) + (ways[i][0] as Vector3) * _fine.randf_range(-0.9, 0.9)).normalized(), _fine.randf_range(0.03, 0.06))
		along += long


func _spine(part: Dictionary, at: Vector3, way: Vector3, long: float) -> void:
	var aside := way.cross(Vector3(0.3, 0.9, 0.2)).normalized() * 0.0022
	var a := _corner(part, at - aside, way, Vector2.ZERO, Vector2(SPINE, 1.0))
	_corner(part, at + aside, way, Vector2.ZERO, Vector2(SPINE, 1.0))
	_corner(part, at + way * long, way, Vector2.ONE, Vector2(SPINE, 1.0))
	part.faces.append_array([a, a + 1, a + 2])


## A flower of narrow petals that opens towards [param up].
func _flower(material: String, at: Vector3, up: Vector3, wide: float, petals := 11) -> void:
	var part := _part(material)
	var one := up.cross(Vector3(0.31, 0.2, 0.93)).normalized()
	var other := up.cross(one)
	petals = [petals, maxi(petals / 2, 5), 4][_level]
	var start := _fine.randf() * TAU
	for k in petals:
		var turn := start + TAU * k / petals
		var out := one * cos(turn) + other * sin(turn)
		var aside := up.cross(out) * wide * minf(3.4 / petals, 0.75) * 0.5
		var half := at + (out * 0.55 + up * 0.36) * wide
		var a := _corner(part, at, up, Vector2(0.05, 0.0), Vector2(PETAL, 1.0))
		_corner(part, half - aside, (up - out * 0.4).normalized(), Vector2(0.65, 0.0), Vector2(PETAL, 1.0))
		_corner(part, half + aside, (up - out * 0.4).normalized(), Vector2(0.65, 0.0), Vector2(PETAL, 1.0))
		_corner(part, at + (out + up * 0.42) * wide, up, Vector2(1.0, 0.0), Vector2(PETAL, 1.0))
		part.faces.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])


## An egg of so many metres, as a fruit or a globe.
func _egg(material: String, kind: float, at: Vector3, up: Vector3, high: float, wide: float, sides: int, uv := Vector2.ONE, solid := false) -> void:
	var one := up.cross(Vector3(0.31, 0.2, 0.93)).normalized()
	var other := up.cross(one)
	var rows: Array[Array] = []
	var inside := PackedVector3Array()
	var rings := maxi(sides / 2, 2)
	for ring in rings + 1:
		var turn := PI * ring / rings
		var row := []
		for side in sides + 1:
			var angle := TAU * (side % sides) / sides
			row.append([at + up * cos(turn) * high + (one * cos(angle) + other * sin(angle)) * sin(turn) * wide, Vector2(uv.x * side / sides, uv.y * (1.0 - float(ring) / rings)), 0.45 + 0.55 * (0.5 + 0.5 * (up * cos(turn)).y)])
		rows.append(row)
		inside.append(at)
	_skin(material, kind, rows, inside, solid)


# -- Cacti -------------------------------------------------------------------------

func _column(how: Dictionary) -> bool:
	var trunk := PackedVector3Array()
	var radii := PackedFloat32Array()
	var bends := _rng.randf() * TAU
	for i in 13:
		var t := i / 12.0
		var at: Vector3 = Vector3(cos(bends), 0.0, sin(bends)) * 0.14 * sin(t * 2.6) + Vector3.UP * (-0.35 + t * (how.high + 0.35 - how.thick))
		trunk.append(at)
		# Slender at its foot, thickest in the middle, and a waist for each dry year.
		radii.append(how.thick * (0.74 + 0.34 * sin(PI * clampf(t * 0.86 + 0.12, 0.0, 1.0)) - 0.1 * pow(t, 4.0)) * (1.0 + 0.025 * sin(t * 31.0 + bends)))
	_arm("column", trunk, radii, how.ribs, 0.17)
	var tops := [[trunk[-1] + (trunk[-1] - trunk[-2]).normalized() * radii[-1] * 1.1, radii[-1], (trunk[-1] - trunk[-2]).normalized()]]
	for arm: Array in how.arms:
		var out := Vector3(cos(arm[1]), 0.0, sin(arm[1]))
		var foot := _at(trunk, (arm[0] + 0.35) / (how.high + 0.35 - how.thick))
		var path := PackedVector3Array([foot + out * how.thick * 0.35 - Vector3.UP * 0.05])
		var wide := PackedFloat32Array([arm[4] * 0.62])
		var bow: float = arm[2] - how.thick * 0.5
		# Out, round an elbow, and up.
		for i in 6:
			var turn := PI / 2.0 * i / 5.0
			path.append(foot + out * (how.thick * 0.5 + bow * sin(turn)) + Vector3.UP * bow * 0.85 * (1.0 - cos(turn)))
			wide.append(arm[4] * lerpf(0.78, 1.0, i / 5.0))
		var lean := out.rotated(Vector3.UP, _rng.randf_range(-1.0, 1.0)) * _rng.randf_range(0.0, 0.12)
		for i in range(1, 7):
			path.append(path[6] + (Vector3.UP + lean * sin(i / 6.0 * PI)) * (arm[3] * i / 6.0))
			wide.append(arm[4] * (1.0 + 0.06 * sin(i * 2.1) - 0.1 * pow(i / 6.0, 4.0)))
		_arm("column", path, wide, maxi(roundi(how.ribs * 0.7), 9), 0.17)
		tops.append([path[-1] + Vector3.UP * wide[-1] * 1.1, wide[-1], Vector3.UP])
	# A crown of flowers on its ends.
	for top: Array in tops:
		for k in [7, 5, 3][_level]:
			var out := Vector3(cos(TAU * k / 7.0 + 0.4), 0.0, sin(TAU * k / 7.0 + 0.4))
			_flower("column", top[0] + out * top[1] * 0.55 - (top[2] as Vector3) * top[1] * 0.24, (out * 0.8 + Vector3.UP).normalized(), 0.11, 10)
	return true


static func _at(path: PackedVector3Array, t: float) -> Vector3:
	var at := clampf(t, 0.0, 1.0) * (path.size() - 1)
	var i := mini(floori(at), path.size() - 2)
	return path[i].lerp(path[i + 1], at - i)


func _organ(how: Dictionary) -> bool:
	for i in int(how.pipes):
		# The highest in the middle.
		var away := sqrt(float(i) / how.pipes)
		var turn := i * 2.39996
		var out := Vector3(cos(turn), 0.0, sin(turn))
		var high: float = how.high * (1.0 - 0.62 * away * away) * _rng.randf_range(0.8, 1.05)
		var foot: Vector3 = out * how.wide * away * 0.72
		var path := PackedVector3Array()
		var radii := PackedFloat32Array()
		var bow := _rng.randf_range(0.1, 0.26) * away
		for step in 9:
			var t := step / 8.0
			path.append(foot + out * how.wide * bow * sin(t * PI * 0.6) + Vector3.UP * (-0.25 + (high + 0.25) * t))
			radii.append(how.thick * (0.72 + 0.32 * smoothstep(0.0, 0.3, t)) * (1.0 + 0.05 * sin(t * 17.0 + i)))
		_arm("organ", path, radii, how.ribs, 0.24, 1.0 - 0.25 * (1.0 - away))
	return true


func _barrel(how: Dictionary) -> bool:
	for ball: Array in how.balls:
		var foot := Vector3(ball[0], 0.0, ball[1])
		var high: float = ball[2] * 2.0 * ball[3]
		var path := PackedVector3Array()
		var radii := PackedFloat32Array()
		var lean := Vector3(_rng.randfn(), 0.0, _rng.randfn()) * 0.05
		for i in 9:
			var t := i / 8.0 * 0.86
			path.append(foot + (Vector3.UP + lean * t) * (high * t - 0.1))
			radii.append(ball[2] * pow(sin(PI * (0.2 + 0.64 * t)), 0.7))
		_arm("barrel", path, radii, ball[4], 0.2)
		var top := path[-1] + Vector3.UP * radii[-1] * 0.85
		for k in [9, 6, 4][_level]:
			var turn: float = TAU * k / [9, 6, 4][_level] + 0.3 * _fine.randf()
			var out := Vector3(cos(turn), 0.0, sin(turn))
			_flower("barrel", top + out * radii[-1] * 0.5 - Vector3.UP * radii[-1] * 0.06, (out * 0.6 + Vector3.UP).normalized(), ball[2] * 0.2, 9)
	return true


func _paddle(how: Dictionary) -> bool:
	for stem in int(how.stems):
		var turn: float = TAU * stem / how.stems + _rng.randf_range(-0.3, 0.3)
		var out := Vector3(cos(turn), 0.0, sin(turn))
		_pad(out * how.pad * 0.75 - Vector3.UP * 0.08, (Vector3.UP + out * 0.35).normalized(), out.rotated(Vector3.UP, _rng.randf_range(-0.9, 0.9)), how.pad * 1.12, how.tiers)
	return true


## A pad from its [param foot] on, flat across [param flat], with others on its edge.
func _pad(foot: Vector3, up: Vector3, flat: Vector3, half: float, tiers: int) -> void:
	flat = (flat - up * flat.dot(up)).normalized()
	var aside := up.cross(flat)
	var sides: int = [14, 8, 5][_level]
	var rings: int = [7, 4, 3][_level]
	var rows: Array[Array] = []
	var inside := PackedVector3Array()
	var thick := half * 0.17
	var bowl := _rng.randf_range(-0.12, 0.12)
	for ring in rings + 1:
		var turn := PI * ring / rings
		var along := half * (1.0 - cos(turn))
		# An egg that is broad above.
		var wide := half * 0.8 * sin(turn) * (0.86 + 0.22 * (1.0 - cos(turn)) / 2.0) + (half * 0.12 if ring == 0 else 0.0)
		var row := []
		for side in sides + 1:
			var angle := TAU * (side % sides) / sides
			var at := foot + up * along + aside * cos(angle) * wide + flat * (sin(angle) * thick * pow(sin(clampf(turn, 0.25, PI)), 0.5) + bowl * wide * cos(angle) * cos(angle))
			row.append([at, Vector2(cos(angle) * wide / 0.085, along), 0.6 + 0.4 * along / (2.0 * half)])
		rows.append(row)
		inside.append(foot + up * along)
	_skin("paddle", SKIN, rows, inside)
	var ahead := func(angle: float) -> Array:
		var way := up * cos(angle) + aside * sin(angle)
		return [foot + up * half * 1.02 + up * cos(angle) * half * 0.94 + aside * sin(angle) * half * 0.74, way]
	var children := _rng.randi_range(1, 3) if tiers > 1 else 0
	for child in children:
		var on: Array = ahead.call(_rng.randf_range(-0.9, 0.9) + (child - (children - 1) / 2.0) * 0.9)
		var grown := ((on[1] as Vector3) + Vector3.UP * 0.35 + flat * _rng.randf_range(-0.35, 0.35)).normalized()
		grown.y = maxf(grown.y, 0.25)
		grown = grown.normalized()
		_pad((on[0] as Vector3) - grown * half * 0.07, grown, flat.rotated(up, _rng.randf_range(-0.8, 0.8)), half * _rng.randf_range(0.78, 0.95), tiers - 1)
	# Fruit along the upper edge of the last ones, and a flower here and there.
	if tiers <= 2:
		for k in 6:
			var on: Array = ahead.call(-1.05 + 0.42 * k + _rng.randf_range(-0.1, 0.1))
			var kept := _rng.randf()
			if kept > (0.75 if tiers == 1 else 0.4) or (_level == 2 and k % 2 == 1):
				continue
			var at := (on[0] as Vector3) + (on[1] as Vector3) * half * 0.13
			_egg("paddle", FRUIT, at, on[1], half * 0.17, half * 0.095, [6, 4, 3][_level])
			if kept < 0.16:
				_flower("paddle", at + (on[1] as Vector3) * half * 0.12, on[1], half * 0.24, 9)


## A cactus that winds up round nothing: how far out it begins, how high it is, its turns and how thick it is.
func _coil(how: Dictionary) -> bool:
	for one: Array in how.coils:
		var path := PackedVector3Array()
		var radii := PackedFloat32Array()
		var steps := roundi(one[4] * 13.0)
		for i in steps + 1:
			var t := float(i) / steps
			var turn: float = TAU * one[4] * t + one[6]
			var out: float = one[2] * (1.0 - 0.86 * smoothstep(0.15, 1.0, t))
			path.append(Vector3(one[0] + cos(turn) * out, -0.1 + one[3] * pow(t, 1.12), one[1] + sin(turn) * out))
			radii.append(one[5] * (1.0 - 0.5 * t) * lerpf(0.75, 1.0, smoothstep(0.0, 0.06, t)))
		_arm("coil", path, radii, 9, 0.2)
		for k in [6, 4, 2][_level]:
			var turn: float = TAU * k / 6.0
			_flower("coil", path[-1] + Vector3.UP * radii[-1] * 0.8 + Vector3(cos(turn), 0.0, sin(turn)) * radii[-1] * 0.7, Vector3(cos(turn), 0.8, sin(turn)).normalized(), 0.085, 10)
	return true


## One that rolls itself up at its end as a young fern: where it stands, how high its stem is, how far across the roll, how thick it is, and which way it looks.
func _crozier(how: Dictionary) -> bool:
	for one: Array in how.stems:
		var out := Vector3(cos(one[5]), 0.0, sin(one[5]))
		var path := PackedVector3Array()
		var radii := PackedFloat32Array()
		for i in 8:
			var t := i / 7.0
			path.append(Vector3(one[0], 0.0, one[1]) - out * one[3] * 0.35 * sin(t * PI) + Vector3.UP * lerpf(-0.15, one[2], t))
			radii.append(one[4] * lerpf(1.1, 0.95, t))
		var middle: Vector3 = path[-1] + out * one[3]
		for i in range(1, 27):
			var t := i / 26.0
			var turn := PI - TAU * 1.75 * t
			var far: float = one[3] * (1.0 - 0.72 * pow(t, 0.85))
			path.append(middle + (out * cos(turn) + Vector3.UP * sin(turn)) * far + out.cross(Vector3.UP) * 0.12 * one[3] * t)
			radii.append(one[4] * lerpf(0.95, 0.45, t))
		_arm("coil", path, radii, 9, 0.2)
		for k in [5, 3, 2][_level]:
			var t: float = 0.1 + k * 0.16
			var turn := PI - TAU * 1.75 * t
			var way := out * cos(turn) + Vector3.UP * sin(turn)
			_flower("coil", middle + way * (one[3] * (1.0 - 0.72 * pow(t, 0.85)) + one[4] * lerpf(0.95, 0.45, t) * 0.92), way, 0.075, 10)
	return true


## A dome of small globes, close together, with flowers all over it.
func _cushion(how: Dictionary) -> bool:
	var count: int = how.globes
	for i in count:
		var away := sqrt((i + 0.3) / count)
		var turn := i * 2.39996
		var up: float = how.high * (1.0 - away * away * 0.85)
		var size := _rng.randf_range(0.8, 1.15)
		var wide: float = how.wide / sqrt(count) * 1.02 * size
		var at := Vector3(cos(turn) * how.wide * away, up - wide * 0.7, sin(turn) * how.wide * away)
		var normal := Vector3(at.x, how.wide * 0.75, at.z).normalized()
		_egg("cushion", SKIN, at, normal, wide * 1.1, wide, [14, 8, 5][_level], Vector2(9.0, wide * 3.3), true)
		var flowers := _rng.randf()
		if _level == 0:
			for k in 16:
				var way := (normal + Vector3(_fine.randfn(), _fine.randfn(), _fine.randfn()) * 0.7).normalized()
				_spine(_part("cushion"), at + way * wide, way, wide * 0.35)
		if flowers < 0.8 and (_level < 2 or i % 2 == 0):
			_flower("cushion", at + normal * wide * 1.02, normal, wide * (0.75 if _level < 2 else 1.0), 11)
	return true


# -- Palms -------------------------------------------------------------------------

func _palm(how: Dictionary) -> bool:
	for trunk: Array in how.trunks:
		var out := Vector3(cos(trunk[4]), 0.0, sin(trunk[4]))
		var bow := PackedVector3Array()
		for i in 15:
			var t := i / 14.0
			# It leans out, and rights itself.
			bow.append(Vector3(trunk[0], 0.0, trunk[1]) + out * trunk[3] * sin(t * PI * 0.56) + Vector3.UP * lerpf(-0.3, trunk[2], t))
		var long: float = trunk[2] + 0.3
		var path := PackedVector3Array()
		var radii := PackedFloat32Array()
		# The stubs of its old leaves, ring over ring.
		var rings: int = maxi([roundi(long / 0.17), roundi(long / 0.5), 4][_level], 2)
		for ring in rings + 1:
			var t := float(ring) / rings
			var wide: float = trunk[5] * (1.0 + 0.5 * pow(1.0 - t, 7.0) - 0.1 * t + 0.35 * smoothstep(0.86, 0.98, t))
			if _level == 0 and ring < rings:
				path.append_array([_at(bow, t), _at(bow, t + 0.82 / rings)])
				radii.append_array([wide * 0.93, wide * 1.08])
			else:
				path.append(_at(bow, t))
				radii.append(wide)
		_bark("palm_bark", path, radii, [15, 9, 6][_level], Vector2(1.0, 0.9))
		_crown(how, bow[-1], (bow[-1] - bow[-2]).normalized(), trunk[5])
		for bunch in int(how.dates):
			_dates(bow[-1], TAU * bunch / how.dates + 0.5, trunk[5])
	return true


func _crown(how: Dictionary, top: Vector3, up: Vector3, thick: float) -> void:
	var fronds: int = how.fronds
	for i in fronds + int(how.dry):
		var dry := i >= fronds
		var t: float = float(i) / fronds if not dry else 1.0 + 0.15 * float(i - fronds) / how.dry
		var turn := i * 2.39996 + _rng.randf_range(-0.2, 0.2)
		var numbers := [_rng.randf(), _rng.randf_range(0.88, 1.08), _rng.randf_range(-0.25, 0.25), _rng.randf()]
		if (_level == 1 and i % 3 == 2) or (_level == 2 and i % 5 in [1, 2, 4]):
			continue
		var out := Vector3(cos(turn), 0.0, sin(turn))
		# The young ones stand up in the middle, the old hang round it.
		var rise := lerpf(1.35, -0.45, pow(t, 0.9)) if not dry else lerpf(-0.8, -1.25, numbers[3])
		var long: float = how.long * numbers[1] * (lerpf(0.75, 1.0, smoothstep(0.0, 0.3, t)) if not dry else 0.72)
		var way := (out * cos(rise) + up * sin(rise)).normalized()
		var parts: int = [8, 5, 3][_level]
		var path := PackedVector3Array([top + out * thick * 0.7 - Vector3.UP * 0.35 * maxf(t - 0.5, 0.0)])
		var sinks := 0.42 if not dry else 0.25
		for step in parts:
			path.append(path[-1] + way * long / parts)
			way = (way + Vector3.DOWN * sinks * 1.9 / parts * (0.5 + float(step) / parts) + out * 0.02).normalized()
		_frond(path, "frond_dry" if dry else "frond", long, numbers)


## A bunch of dates on its stalk, that hangs out of the crown.
func _dates(top: Vector3, turn: float, thick: float) -> void:
	var out := Vector3(cos(turn), 0.0, sin(turn))
	var end := top + out * (thick + 0.55) + Vector3.UP * 0.12
	_arm("dates", PackedVector3Array([top + out * thick * 0.6, top + out * (thick + 0.3) + Vector3.UP * 0.2, end]), PackedFloat32Array([0.03, 0.026, 0.02]), 4, 0.0)
	var lots := [_rng.randf(), _rng.randf()]
	if _level > 0:
		_egg("dates", FRUIT, end - Vector3.UP * 0.38, Vector3.UP, 0.42, [0.0, 0.18, 0.14][_level], [0, 6, 4][_level])
		return
	for i in 46:
		var t := (i + 0.5) / 46.0
		var way := Vector3(cos(i * 2.39996 + lots[0]), 0.0, sin(i * 2.39996 + lots[0]))
		_egg("dates", FRUIT, end + way * 0.21 * sin(PI * lerpf(0.12, 0.92, t)) * (0.75 + 0.25 * sin(i * 7.0 + lots[1])) - Vector3.UP * 0.8 * t, Vector3.UP, 0.06, 0.036, 4)


## A frond along [param path]: its two halves stand up a little, as a V.
func _frond(path: PackedVector3Array, cell: String, long: float, numbers: Array) -> void:
	var part := _part("palm_leaf")
	var where: Rect2 = CELLS[cell]
	var ways := _ways(path)
	var half: float = 0.62 * long / 3.2 * (1.0 if _level < 2 else 1.25)
	for sided: float in [-1.0, 1.0]:
		var first: int = part.at.size()
		for i in path.size():
			var t := float(i) / (path.size() - 1)
			var ahead: Vector3 = ways[i][0]
			var aside := ahead.cross(Vector3.UP)
			aside = aside.normalized() if aside.length() > 0.05 else ways[i][1]
			aside = aside.rotated(ahead, numbers[2] * (0.4 + t))
			var over := aside.cross(ahead).normalized()
			if over.y < 0.0:
				over = -over
			var fold := lerpf(0.75, 0.3, t) if cell == "frond" else -0.5
			var edge := (aside * sided * cos(fold) + over * sin(fold)) * half
			var normal := (over * cos(fold) - aside * sided * sin(fold)).normalized().lerp(Vector3.UP, 0.25).normalized()
			var uv := Vector2(where.position.x + 0.0015, where.end.y - (where.size.y - 0.004) * t - 0.002)
			var moves := Vector2(0.4 * long / 3.2 * t * t, numbers[0])
			_corner(part, path[i], normal, uv, moves)
			_corner(part, path[i] + edge, normal, uv + Vector2(where.size.x - 0.004, 0.0), moves * Vector2(1.25, 1.0))
		for i in path.size() - 1:
			var a := first + 2 * i
			part.faces.append_array([a, a + 1, a + 3, a, a + 3, a + 2])


## A trunk or a branch with bark: how many times it goes round, and metres of a tile along it.
func _bark(material: String, path: PackedVector3Array, radii: PackedFloat32Array, sides: int, tiles: Vector2) -> void:
	var ways := _ways(path)
	var rows: Array[Array] = []
	var along := 0.0
	for i in path.size():
		if i > 0:
			along += path[i].distance_to(path[i - 1])
		var row := []
		for side in sides + 1:
			var turn := TAU * (side % sides) / sides
			row.append([path[i] + ((ways[i][1] as Vector3) * cos(turn) + (ways[i][2] as Vector3) * sin(turn)) * radii[i], Vector2(tiles.x * side / sides, -along / tiles.y), 1.0])
		rows.append(row)
	_skin(material, 0.0, rows, path)


# -- Trees with thorns -------------------------------------------------------------

## A trunk that forks and forks again, each time more level, until it is as high as the crown; and leaves or thorns at its ends.
func _tree(how: Dictionary) -> bool:
	var ends := []
	var limbs := _limbs(how, ends)
	if how.has("leaves"):
		_leaves(how, ends)
	elif how.has("thorns"):
		_thorns(how, limbs, ends)
	if how.get("soft", false):
		for material: String in _parts:
			_parts[material].solid.clear()
	return true


## The trunk and the branches of a tree, and where they end.
func _limbs(how: Dictionary, ends: Array) -> Array:
	var limbs := []
	var lean := Vector3(_rng.randfn(), 0.0, _rng.randfn()) * 0.16
	_grow(how, Vector3.DOWN * 0.25, (Vector3.UP + lean).normalized(), how.trunk + 0.25, how.thick, 0, limbs, ends)
	for limb: Array in limbs:
		if limb[2] > [3, 3, 2][_level]:
			continue
		var path: PackedVector3Array = limb[0]
		var radii: PackedFloat32Array = limb[1]
		if _level == 2:
			path = PackedVector3Array([path[0], path[path.size() / 2], path[-1]])
			radii = PackedFloat32Array([radii[0], radii[radii.size() / 2], radii[-1]])
		var sides: int = maxi([[11, 8, 6, 4], [7, 5, 4, 3], [5, 4, 3, 3]][_level][limb[2]], 3)
		_bark(how.bark, path, radii, sides, Vector2(maxf(roundf(TAU * radii[0] / 0.7), 1.0), 0.9))
	return limbs


func _grow(how: Dictionary, from: Vector3, way: Vector3, long: float, thick: float, tier: int, limbs: Array, ends: Array) -> void:
	var path := PackedVector3Array([from])
	var radii := PackedFloat32Array([thick * (1.55 if tier == 0 else 1.0)])
	var parts := 6 if tier < 2 else 4
	var turns: Vector3 = Vector3(_rng.randfn(), _rng.randfn() * 0.4, _rng.randfn()) * how.crooked
	for i in parts:
		var t := (i + 1.0) / parts
		path.append(path[-1] + way * long / parts)
		radii.append(thick * lerpf(1.0, 0.62, t) * (1.0 + 0.3 * pow(1.0 - t, 5.0) * float(tier == 0)))
		turns = turns.lerp(Vector3(_rng.randfn(), _rng.randfn() * 0.5, _rng.randfn()) * how.crooked, 0.6)
		way += turns * (0.75 if tier > 0 else 0.3)
		if tier > 0:
			# Level where the crown is as high as it gets.
			way.y = lerpf(way.y, clampf((how.high - path[-1].y) / (0.35 * how.high), -0.4, 1.1), 0.45)
		way = way.normalized()
	limbs.append([path, radii, tier])
	if tier == 3:
		ends.append([path[-1], way])
		ends.append([path[2], way])
		return
	var forks: int = how.forks if tier == 0 else 2 + int(_rng.randf() < 0.55)
	var start := _rng.randf() * TAU
	for fork in forks:
		var turn := start + TAU * fork / forks + _rng.randf_range(-0.35, 0.35)
		var out := Vector3(cos(turn), 0.0, sin(turn))
		if tier > 0:
			# On from where it goes, to one side and the other.
			out = Vector3(way.x, 0.0, way.z).normalized().rotated(Vector3.UP, (fork - (forks - 1) / 2.0) * 1.05 + _rng.randf_range(-0.2, 0.2))
		var further: Vector3 = (out * [0.0, 0.85, 1.0, 1.0][tier + 1] + way * 0.45 + Vector3.UP * [0.0, 0.5, 0.15, 0.0][tier + 1]).normalized()
		var reach: float = how.wide * [0.0, 0.42, 0.34, 0.26][tier + 1] * _rng.randf_range(0.8, 1.2)
		if tier == 0:
			reach = maxf(reach, (how.high - from.y - long) * 0.75)
		_grow(how, path[-1] - way * thick * 0.35, further, reach, radii[-1] * (0.72 if forks < 4 else 0.62), tier + 1, limbs, ends)


## Cards with twigs on them, that lie flat in layers, so that light comes through.
func _leaves(how: Dictionary, ends: Array) -> void:
	var part := _part("thorn_leaf")
	var count := roundi(how.leaves * [1.0, 0.5, 0.24][_level])
	for i in count:
		var end: Array = ends[i % ends.size()] if _level < 2 else ends[(i * 3) % ends.size()]
		var out := Vector3(end[1].x, 0.0, end[1].z).normalized().rotated(Vector3.UP, _rng.randfn() * 1.0)
		var size: float = how.card * _rng.randf_range(0.75, 1.15) * [1.0, 1.25, 1.65][_level]
		var up := (Vector3.UP + Vector3(_rng.randfn(), 0.0, _rng.randfn()) * 0.3).normalized()
		var foot: Vector3 = (end[0] as Vector3) - out * size * 0.35 + Vector3(_rng.randfn() * 0.18, _rng.randfn() * 0.09 + 0.04, _rng.randfn() * 0.18) * how.card
		out = (out - up * out.dot(up)).normalized()
		var aside := up.cross(out)
		var where: Rect2 = CELLS.thorn_a if _rng.randf() < 0.5 else CELLS.thorn_b
		var lot := _rng.randf()
		var first: int = part.at.size()
		var parts: int = [3, 2, 1][_level]
		for step in parts + 1:
			var t := float(step) / parts
			for sided: float in [-0.5, 0.5]:
				var at := foot + out * size * t + aside * sided * size + up * size * (0.13 * sin(t * PI) - 0.1 * t)
				_corner(part, at, (up + Vector3(at.x, 0.0, at.z) * 0.09 / how.card).normalized(), Vector2(where.position.x + where.size.x * (0.5 + sided), where.end.y - where.size.y * t), Vector2(0.05 + 0.09 * t, lot))
		for step in parts:
			var a := first + 2 * step
			part.faces.append_array([a, a + 1, a + 3, a, a + 3, a + 2])


## Long thorns as clear as glass, in bunches at the ends of the branches and along them.
func _thorns(how: Dictionary, limbs: Array, ends: Array) -> void:
	var tool_ := _part("glassthorn")
	var thin := limbs.filter(func(limb: Array) -> bool: return limb[2] >= 2)
	for i in int(how.thorns):
		var at: Vector3
		var way: Vector3
		var numbers := [_rng.randf(), _rng.randf(), _rng.randf()]
		var wild := Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn())
		if i % 5 < 3:
			var end: Array = ends[(i / 5) % ends.size()]
			at = (end[0] as Vector3) + wild * 0.03
			way = ((end[1] as Vector3) * 0.8 + wild * 0.55 + Vector3.UP * 0.55).normalized()
		else:
			var limb: PackedVector3Array = thin[i % thin.size()][0]
			at = _at(limb, numbers[1])
			way = (wild + Vector3.UP * 0.7).normalized()
		if (_level == 1 and i % 2 == 1) or (_level == 2 and i % 5 != 0):
			continue
		var long: float = how.thorn * lerpf(0.45, 1.25, numbers[0] * numbers[0]) * [1.0, 1.1, 1.3][_level]
		var wide: float = long * 0.052 * [1.0, 1.4, 2.2][_level]
		var one := way.cross(Vector3(0.31, 0.2, 0.93)).normalized()
		var other := way.cross(one)
		for side in 4:
			var out: Array = []
			for k in 2:
				var turn := TAU * (side + k) / 4.0
				out.append(one * cos(turn) + other * sin(turn))
			var normal: Vector3 = ((out[0] as Vector3) + out[1]).normalized()
			var low := [at, at + way * long * 0.14 + (out[0] as Vector3) * wide, at + way * long * 0.14 + (out[1] as Vector3) * wide, at + way * long]
			var numbers_ := [0.0, 0.2, 0.2, 1.0].map(func(up: float) -> Vector2: return Vector2(up, numbers[2]))
			var first: int = tool_.at.size()
			for k in 4:
				_corner(tool_, low[k], normal, numbers_[k], numbers_[k])
			_face(tool_, first, first + 1, first + 2, false)
			_face(tool_, first + 1, first + 3, first + 2, false)


# -- What was scanned, and what is a tuft --------------------------------------------

## A trunk of a quiver tree that fell, along x.
func _dead_trunk(_how: Dictionary) -> bool:
	var arrays := Fallen._scan("dead_quiver_trunk", "")
	if arrays.is_empty():
		return false
	for what: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL]:
		for i in (arrays[what] as PackedVector3Array).size():
			var at: Vector3 = arrays[what][i]
			arrays[what][i] = Vector3(at.y - 1.0, -at.x, at.z) * 1.9 + Vector3.UP * 0.17 if what == Mesh.ARRAY_VERTEX else Vector3(at.y, -at.x, at.z)
	_parts["dead_quiver"] = {"arrays": Fallen._simplified(arrays, [4500, 1300, 350][_level])}
	return true


## What a node of a scan is made of: its place, normal and uv for each corner, and its faces, from its foot in the middle.
static func _scanned(name_: String, node: String) -> Dictionary:
	var path := OS.get_environment("HOME").path_join(Fallen.SCANS).path_join(name_)
	var facts: Variant = JSON.parse_string(FileAccess.get_file_as_string(path + ".gltf"))
	var bytes := FileAccess.get_file_as_bytes(path + ".bin")
	if not facts is Dictionary or bytes.is_empty():
		return {}
	var found := {"at": PackedVector3Array(), "normal": PackedVector3Array(), "uv": PackedVector2Array(), "faces": PackedInt32Array()}
	for one: Dictionary in facts.nodes:
		if not one.has("mesh") or not one.name.ends_with(node):
			continue
		var turned: Array = one.get("rotation", [0, 0, 0, 1])
		var grown: Array = one.get("scale", [1, 1, 1])
		var basis := Basis(Quaternion(turned[0], turned[1], turned[2], turned[3]).normalized())
		for part: Dictionary in facts.meshes[one.mesh].primitives:
			var first: int = found.at.size()
			for at in Fallen._numbers(facts, bytes, part.attributes.POSITION).to_vector3_array():
				found.at.append(basis * (at * grown[0]))
			for normal in Fallen._numbers(facts, bytes, part.attributes.NORMAL).to_vector3_array():
				found.normal.append(basis * normal)
			found.uv.append_array(Fallen._numbers(facts, bytes, part.attributes.TEXCOORD_0).to_vector2_array())
			var raw := Fallen._numbers(facts, bytes, part.indices)
			var wide := 2 if int(facts.accessors[part.indices].componentType) == 5123 else 4
			for i in int(facts.accessors[part.indices].count):
				found.faces.append(first + (raw.decode_u16(i * wide) if wide == 2 else raw.decode_u32(i * wide)))
	return found


func _put(material: String, plant: Dictionary, where: Transform3D, wind: float, lot: float) -> void:
	var part := _part(material)
	var first: int = part.at.size()
	for i in plant.at.size():
		var at: Vector3 = where * (plant.at[i] as Vector3)
		_corner(part, at, (where.basis * (plant.normal[i] as Vector3)).normalized().lerp(Vector3.UP, 0.35).normalized(), plant.uv[i], Vector2(wind * maxf(at.y, 0.0), lot))
	for i: int in plant.faces:
		part.faces.append(first + i)


func _scan(how: Dictionary) -> bool:
	var plant := _scanned(how.scan, how.nodes[_level])
	if plant.is_empty():
		return false
	# A smaller part of the bush, as large as the whole.
	var grown: float = how.grown * [1.0, 1.9, 2.0][_level]
	_put(how.material, plant, Transform3D(Basis.from_scale(Vector3.ONE * grown), Vector3.DOWN * 0.02), how.wind, 0.5)
	if _level == 1:
		_put(how.material, plant, Transform3D(Basis(Vector3.UP, 2.4).scaled(Vector3.ONE * grown), Vector3.DOWN * 0.02), how.wind, 0.2)
	return true


## Plants close together, of which the leaves were scanned and the flowers are the picture of one, a little hollow.
func _patch(how: Dictionary) -> bool:
	var plants: Array = how.nodes.map(func(node: String) -> Dictionary: return _scanned(how.scan, node))
	if plants[0].is_empty():
		return false
	for i in int(how.plants):
		var away: float = how.wide * sqrt((i + 0.4) / how.plants)
		var at := Vector3(cos(i * 2.39996) * away, 0.0, sin(i * 2.39996) * away) + Vector3(_rng.randfn(), 0.0, _rng.randfn()) * 0.05
		var size: float = how.grown * _rng.randf_range(0.8, 1.25)
		var turned := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * size * [1.0, 1.25, 1.0][_level]), at)
		if _level == 0 or (_level == 1 and i % 2 == 0):
			_put(how.material, plants[i % 3 if _level == 0 else i % 2], turned, 0.15, 0.5)
		var part := _part(how.material)
		for flower in 3:
			var turn := _rng.randf() * TAU
			var numbers := [_rng.randf_range(0.04, 0.13), _rng.randf_range(0.1, 0.19), _rng.randf_range(0.085, 0.125)]
			if _level == 2 and flower == 2:
				continue
			var out := Vector3(cos(turn), 0.0, sin(turn))
			var foot := at + out * 0.03
			var top: Vector3 = at + (out * numbers[0] + Vector3.UP * numbers[1]) * size
			var up := (Vector3.UP + out * 0.35).normalized()
			var one: Vector3 = up.cross(Vector3.FORWARD.rotated(Vector3.UP, turn)).normalized() * numbers[2] * size * 0.62
			var other := up.cross(one)
			var moves := Vector2(0.03, _rng.randf())
			var first := _corner(part, top - up * numbers[2] * size * 0.16, up, GAZANIA.get_center(), moves)
			for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				_corner(part, top + one * (corner.x * 2.0 - 1.0) + other * (corner.y * 2.0 - 1.0), up, GAZANIA.position + corner * GAZANIA.size, moves)
			for k in 4:
				part.faces.append_array([first, first + 1 + k, first + 1 + (k + 1) % 4])
			if _level == 0:
				# Its stalk is a strip of the green of the scan.
				var aside := out.cross(Vector3.UP) * 0.004
				var stalk := _corner(part, foot - aside, out, STALK, Vector2.ZERO)
				_corner(part, foot + aside, out, STALK, Vector2.ZERO)
				_corner(part, top, out, STALK, moves)
				part.faces.append_array([stalk, stalk + 1, stalk + 2])
	return true


## Tufts, each of cards that stand through one another.
func _tufts(how: Dictionary) -> bool:
	var part := _part("tuft")
	var where: Rect2 = CELLS[how.cell]
	for i in int(how.tufts):
		var away: float = how.wide * sqrt(float(i) / how.tufts)
		var at := Vector3(cos(i * 2.39996) * away, -0.015, sin(i * 2.39996) * away)
		var turn := _rng.randf() * TAU
		var high: float = how.high * _rng.randf_range(0.65, 1.1)
		var lot := _rng.randf()
		if _level == 2 and i % 2 == 1:
			continue
		for card in [3, 2, 2][_level]:
			var aside := Vector3(cos(turn + PI * card / 3.0), 0.0, sin(turn + PI * card / 3.0)) * high * 0.55
			var over := aside.cross(Vector3.UP).normalized() * high * 0.12
			var first: int = part.at.size()
			for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				_corner(part, at + aside * (corner.x * 2.0 - 1.0) + over * corner.y + Vector3.UP * high * corner.y, (Vector3.UP + aside * (corner.x * 2.0 - 1.0) * 0.6).normalized(),
						Vector2(where.position.x + where.size.x * lerpf(0.01, 0.99, corner.x), where.end.y - where.size.y * lerpf(0.005, 0.99, corner.y)), Vector2(0.14 * high * corner.y, lot))
			part.faces.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
	return true
