extends SceneTree
## Generates the props in res://assets/mossbrook_props/: steampunk accents
## (gears, pipe pieces, a valve and a boiler) and bushes, modelled in code as
## flat-shaded low-poly meshes and written out as .glb files (docs/DESIGN.md,
## "Art direction").
##
## The free packs checked had no brass gears or pipes, and their bushes were
## textured leaf cards rather than flat low-poly, so these are made here.
## Models are in metres (1 unit = 1 m) and stand on y = 0. The output is
## deterministic: running the script again rewrites the same models.
##
## Run from the repo root, then reimport:
##
##     godot --headless -s tools/generate_props.gd
##     godot --headless --import

const OUT_DIR := "res://assets/mossbrook_props/"

## Flat, unlit-looking colours from the shared palette: warm brass and copper
## next to the packs' wood browns, dark iron for axles and handwheels.
const BRASS := Color(0.78, 0.6, 0.3)
const COPPER := Color(0.7, 0.42, 0.26)
const IRON := Color(0.27, 0.26, 0.25)
const VALVE_RED := Color(0.62, 0.2, 0.16)
## Foliage greens that lean teal, like the KayKit and Kenney trees.
const LEAF_DARK := Color(0.24, 0.47, 0.33)
const LEAF_LIGHT := Color(0.36, 0.58, 0.36)
const BERRY_RED := Color(0.72, 0.16, 0.2)

## One SurfaceTool per colour; each becomes a surface of the model's mesh.
var _surfaces: Dictionary = {}


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_save("gear_small", _gear_small)
	_save("gear_medium", _gear_medium)
	_save("gear_large", _gear_large)
	_save("pipe_straight", _pipe_straight)
	_save("pipe_elbow", _pipe_elbow)
	_save("pipe_valve", _pipe_valve)
	_save("boiler", _boiler)
	_save("bush_small", _bush_small)
	_save("bush_large", _bush_large)
	_save("bush_berries", _bush_berries)
	quit()


# --- Models -------------------------------------------------------------------


## A brass gear standing on edge, 0.6 m across, with an iron axle hub.
func _gear_small() -> void:
	var at := Transform3D(Basis(), Vector3(0, 0.3, 0))
	_gear(BRASS, at, 0.24, 0.3, 10, 0.0, 0.08)
	_cylinder(IRON, at, 0.07, -0.07, 0.07, 8)


## A brass gear standing on edge, 1.0 m across: a toothed rim, four spokes
## and an iron hub.
func _gear_medium() -> void:
	var at := Transform3D(Basis(), Vector3(0, 0.5, 0))
	_gear(BRASS, at, 0.42, 0.5, 16, 0.32, 0.1)
	_cylinder(BRASS, at, 0.11, -0.06, 0.06, 8)
	_cylinder(IRON, at, 0.05, -0.09, 0.09, 8)
	for i in 4:
		var spoke := at * Transform3D(Basis(Vector3.BACK, TAU * (i + 0.5) / 4.0), Vector3.ZERO)
		_box(BRASS, spoke, Vector3(0.09, 0.0, -0.03), Vector3(0.34, 0.0, 0.03), 0.05)


## A brass gear standing on edge, 1.6 m across: a toothed rim, six spokes
## and an iron hub.
func _gear_large() -> void:
	var at := Transform3D(Basis(), Vector3(0, 0.8, 0))
	_gear(BRASS, at, 0.7, 0.8, 22, 0.58, 0.12)
	_cylinder(BRASS, at, 0.16, -0.08, 0.08, 10)
	_cylinder(IRON, at, 0.07, -0.12, 0.12, 8)
	for i in 6:
		var spoke := at * Transform3D(Basis(Vector3.BACK, TAU * i / 6.0), Vector3.ZERO)
		_box(BRASS, spoke, Vector3(0.14, 0.0, -0.04), Vector3(0.6, 0.0, 0.04), 0.07)


## A copper pipe 1.5 m long, lying along x, with brass flanges at both ends.
func _pipe_straight() -> void:
	var along_x := Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 0.16, 0))
	_cylinder(COPPER, along_x, 0.11, -0.75, 0.75, 10)
	for z in [-0.75, 0.67, -0.1]:
		_cylinder(BRASS, along_x, 0.16, z, z + 0.08, 10)


## A copper pipe elbow: a leg along x, a quarter bend, and a leg going up,
## with brass flanges on both open ends.
func _pipe_elbow() -> void:
	var radius := 0.11
	var bend := 0.35
	var height := 0.16
	var corner := Vector3(0, height, 0)
	# Horizontal leg from x = -0.8 to the start of the bend.
	var along_x := Transform3D(Basis(Vector3.UP, PI / 2.0), corner)
	_cylinder(COPPER, along_x, radius, -0.8, -bend, 10)
	_cylinder(BRASS, along_x, 0.16, -0.8, -0.72, 10)
	# Quarter bend around a centre above the end of the leg.
	_bend(COPPER, corner + Vector3(-bend, bend, 0), bend, radius, 10, 6)
	# Vertical leg from the end of the bend up to y = height + 1.0.
	var up := Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), corner)
	_cylinder(COPPER, up, radius, bend, 1.0, 10)
	_cylinder(BRASS, up, 0.16, 0.92, 1.0, 10)


## A short copper pipe along x with a brass valve body in the middle and a
## red handwheel on an iron stem.
func _pipe_valve() -> void:
	# Raised so the valve body, the widest part, rests on the ground.
	var along_x := Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 0.2, 0))
	_cylinder(COPPER, along_x, 0.11, -0.6, 0.6, 10)
	for z in [-0.6, 0.52]:
		_cylinder(BRASS, along_x, 0.16, z, z + 0.08, 10)
	_cylinder(BRASS, along_x, 0.2, -0.18, 0.18, 10)
	var up := Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(0, 0.2, 0))
	_cylinder(BRASS, up, 0.1, 0.0, 0.32, 8)
	_cylinder(IRON, up, 0.03, 0.32, 0.55, 6)
	var wheel := Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(0, 0.7, 0))
	_ring(VALVE_RED, wheel, 0.15, 0.2, -0.025, 0.025, 12)
	_cylinder(IRON, wheel, 0.04, -0.04, 0.04, 6)
	for i in 3:
		var spoke := wheel * Transform3D(Basis(Vector3.BACK, TAU * i / 3.0), Vector3.ZERO)
		_box(VALVE_RED, spoke, Vector3(0.0, 0.0, -0.015), Vector3(0.16, 0.0, 0.015), 0.025)


## An upright copper boiler on an iron base: brass bands, a domed top, a
## chimney, a pressure gauge and an outlet pipe.
func _boiler() -> void:
	var up := Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3.ZERO)
	_cylinder(IRON, up, 0.62, 0.0, 0.25, 12)
	_cylinder(COPPER, up, 0.55, 0.25, 1.65, 12)
	for z in [0.35, 0.95, 1.55]:
		_cylinder(BRASS, up, 0.58, z, z + 0.08, 12)
	_cylinder(COPPER, up, 0.42, 1.65, 1.8, 12)
	_cylinder(COPPER, up, 0.25, 1.8, 1.9, 12)
	_cylinder(IRON, up, 0.1, 1.9, 2.5, 8)
	_cylinder(IRON, up, 0.14, 2.5, 2.58, 8)
	# Pressure gauge on the front (+z), facing out.
	var gauge := Transform3D(Basis(), Vector3(0, 1.2, 0.55))
	_cylinder(BRASS, gauge, 0.14, 0.0, 0.06, 10)
	_cylinder(Color(0.9, 0.87, 0.78), gauge, 0.1, 0.06, 0.07, 10)
	# Outlet pipe to the side (+x) with a flange.
	var side := Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 0.6, 0))
	_cylinder(COPPER, side, 0.09, 0.5, 0.85, 8)
	_cylinder(BRASS, side, 0.13, 0.79, 0.85, 8)


## A knee-high bush of three lumps.
func _bush_small() -> void:
	var rng := _rng(1)
	_lump(rng, LEAF_DARK, Vector3(0, 0.32, 0), Vector3(0.45, 0.36, 0.42))
	_lump(rng, LEAF_LIGHT, Vector3(0.3, 0.26, 0.12), Vector3(0.3, 0.26, 0.3))
	_lump(rng, LEAF_LIGHT, Vector3(-0.22, 0.3, -0.16), Vector3(0.32, 0.3, 0.3))


## A chest-high bush of five lumps, about 2 m across.
func _bush_large() -> void:
	var rng := _rng(2)
	_lump(rng, LEAF_DARK, Vector3(0, 0.62, 0), Vector3(0.8, 0.66, 0.75))
	_lump(rng, LEAF_DARK, Vector3(0.6, 0.45, 0.25), Vector3(0.5, 0.46, 0.5))
	_lump(rng, LEAF_LIGHT, Vector3(-0.55, 0.42, 0.2), Vector3(0.5, 0.42, 0.48))
	_lump(rng, LEAF_LIGHT, Vector3(0.15, 0.95, 0.2), Vector3(0.48, 0.42, 0.45))
	_lump(rng, LEAF_LIGHT, Vector3(-0.1, 0.4, -0.55), Vector3(0.46, 0.4, 0.42))


## A waist-high bush with red berries.
func _bush_berries() -> void:
	var rng := _rng(3)
	_lump(rng, LEAF_DARK, Vector3(0, 0.45, 0), Vector3(0.6, 0.48, 0.55))
	_lump(rng, LEAF_LIGHT, Vector3(0.38, 0.36, -0.2), Vector3(0.38, 0.34, 0.36))
	_lump(rng, LEAF_DARK, Vector3(-0.35, 0.34, 0.22), Vector3(0.4, 0.34, 0.38))
	for i in 14:
		# Spread berries over the upper surface of the bush.
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(0.1, 1), rng.randf_range(-1, 1)).normalized()
		var p := Vector3(0, 0.42, 0) + dir * Vector3(0.62, 0.5, 0.57)
		_lump(rng, BERRY_RED, p, Vector3.ONE * 0.05, 0)


# --- Primitives ---------------------------------------------------------------


func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


## A lumpy low-poly ball: an icosahedron, split [param subdivisions] times,
## scaled to [param size] (radii) around [param centre], with every corner
## pushed in or out a little so the facets catch the light differently.
func _lump(rng: RandomNumberGenerator, color: Color, centre: Vector3, size: Vector3,
		subdivisions := 1) -> void:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var points: Array[Vector3] = []
	for p in [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
			Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
			Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]:
		points.append(p.normalized())
	var faces: Array[Vector3i] = [
		Vector3i(0, 11, 5), Vector3i(0, 5, 1), Vector3i(0, 1, 7), Vector3i(0, 7, 10),
		Vector3i(0, 10, 11), Vector3i(1, 5, 9), Vector3i(5, 11, 4), Vector3i(11, 10, 2),
		Vector3i(10, 7, 6), Vector3i(7, 1, 8), Vector3i(3, 9, 4), Vector3i(3, 4, 2),
		Vector3i(3, 2, 6), Vector3i(3, 6, 8), Vector3i(3, 8, 9), Vector3i(4, 9, 5),
		Vector3i(2, 4, 11), Vector3i(6, 2, 10), Vector3i(8, 6, 7), Vector3i(9, 8, 1),
	]
	for _i in subdivisions:
		var midpoints := {}
		var split: Array[Vector3i] = []
		for f in faces:
			var ab := _midpoint(points, midpoints, f.x, f.y)
			var bc := _midpoint(points, midpoints, f.y, f.z)
			var ca := _midpoint(points, midpoints, f.z, f.x)
			split.append_array([Vector3i(f.x, ab, ca), Vector3i(f.y, bc, ab),
					Vector3i(f.z, ca, bc), Vector3i(ab, bc, ca)])
		faces = split
	var corners: Array[Vector3] = []
	for p in points:
		corners.append(centre + p * size * rng.randf_range(0.88, 1.08))
	for f in faces:
		var a := corners[f.x]
		var b := corners[f.y]
		var c := corners[f.z]
		# The lump is convex: wind every face to look away from its centre.
		if (b - a).cross(c - a).dot((a + b + c) / 3.0 - centre) < 0.0:
			_tri(color, a, c, b)
		else:
			_tri(color, a, b, c)


func _midpoint(points: Array[Vector3], cache: Dictionary, a: int, b: int) -> int:
	var key := Vector2i(mini(a, b), maxi(a, b))
	if not cache.has(key):
		points.append((points[a] + points[b]).normalized())
		cache[key] = points.size() - 1
	return cache[key]


## A gear in the xy plane of [param at], axis along its z, between z = ±width/2.
## Teeth run from [param root] to [param tip]; a [param hole] radius above 0
## makes it a rim instead of a solid disc.
func _gear(color: Color, at: Transform3D, root: float, tip: float, teeth: int,
		hole: float, width: float) -> void:
	var outline := PackedVector2Array()
	for i in teeth:
		var a := TAU * i / teeth
		var step := TAU / teeth
		outline.append(Vector2.from_angle(a) * root)
		outline.append(Vector2.from_angle(a + step * 0.15) * tip)
		outline.append(Vector2.from_angle(a + step * 0.45) * tip)
		outline.append(Vector2.from_angle(a + step * 0.6) * root)
	var inner := PackedVector2Array()
	if hole > 0.0:
		for p in outline:
			inner.append(p.normalized() * hole)
	_prism(color, at, outline, inner, -width / 2.0, width / 2.0)


func _cylinder(color: Color, at: Transform3D, radius: float, z0: float, z1: float, sides: int) -> void:
	_prism(color, at, _circle(radius, sides), PackedVector2Array(), z0, z1)


func _ring(color: Color, at: Transform3D, inner_radius: float, outer_radius: float,
		z0: float, z1: float, sides: int) -> void:
	_prism(color, at, _circle(outer_radius, sides), _circle(inner_radius, sides), z0, z1)


## A box from [param from] to [param to] in x and z, [param half_height]
## either side of y = 0.
func _box(color: Color, at: Transform3D, from: Vector3, to: Vector3, half_height: float) -> void:
	var outline := PackedVector2Array([
		Vector2(from.x, -half_height), Vector2(to.x, -half_height),
		Vector2(to.x, half_height), Vector2(from.x, half_height),
	])
	_prism(color, at, outline, PackedVector2Array(), from.z, to.z)


func _circle(radius: float, sides: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in sides:
		points.append(Vector2.from_angle(TAU * (i + 0.5) / sides) * radius)
	return points


## Extrudes [param outline] (counter-clockwise, star-shaped around the origin)
## along z from [param z0] to [param z1]. A non-empty [param inner], one point
## per outline point, cuts a hole: the caps then run between the two.
func _prism(color: Color, at: Transform3D, outline: PackedVector2Array,
		inner: PackedVector2Array, z0: float, z1: float) -> void:
	var n := outline.size()
	var front := func(p: Vector2) -> Vector3: return at * Vector3(p.x, p.y, z1)
	var back := func(p: Vector2) -> Vector3: return at * Vector3(p.x, p.y, z0)
	for i in n:
		var a := outline[i]
		var b := outline[(i + 1) % n]
		# Outer wall.
		_quad(color, front.call(a), back.call(a), back.call(b), front.call(b))
		if inner.is_empty():
			_tri(color, at * Vector3(0, 0, z1), front.call(a), front.call(b))
			_tri(color, at * Vector3(0, 0, z0), back.call(b), back.call(a))
		else:
			var c := inner[i]
			var d := inner[(i + 1) % n]
			_quad(color, front.call(c), front.call(d), back.call(d), back.call(c))
			_quad(color, front.call(a), front.call(b), front.call(d), front.call(c))
			_quad(color, back.call(b), back.call(a), back.call(c), back.call(d))


## A quarter-circle pipe bend in the xy plane around [param centre], from
## straight down of it (pointing +x) to straight right of it (pointing up).
func _bend(color: Color, centre: Vector3, bend_radius: float, radius: float,
		sides: int, steps: int) -> void:
	var rings: Array[PackedVector3Array] = []
	for s in steps + 1:
		var angle := -PI / 2.0 + PI / 2.0 * s / steps
		var out := Vector3(cos(angle), sin(angle), 0.0)
		var spine := centre + out * bend_radius
		var ring := PackedVector3Array()
		for i in sides:
			var p := Vector2.from_angle(TAU * (i + 0.5) / sides) * radius
			ring.append(spine + out * p.x + Vector3.BACK * p.y)
		rings.append(ring)
	for s in steps:
		for i in sides:
			var j := (i + 1) % sides
			var a := rings[s][i]
			var b := rings[s][j]
			var c := rings[s + 1][j]
			var d := rings[s + 1][i]
			# Face outward from the pipe's spine.
			var mid := (a + b + c + d) / 4.0
			var angle := -PI / 2.0 + PI / 2.0 * (s + 0.5) / steps
			var spine := centre + Vector3(cos(angle), sin(angle), 0.0) * bend_radius
			if (b - a).cross(d - a).dot(mid - spine) < 0.0:
				_quad(color, a, d, c, b)
			else:
				_quad(color, a, b, c, d)


# --- Mesh output --------------------------------------------------------------


## A quad a-b-c-d, counter-clockwise seen from the side it faces.
func _quad(color: Color, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_tri(color, a, b, c)
	_tri(color, a, c, d)


## A flat-shaded triangle, counter-clockwise seen from the side it faces.
func _tri(color: Color, a: Vector3, b: Vector3, c: Vector3) -> void:
	var normal := (b - a).cross(c - a)
	if normal.length_squared() < 1e-12:
		return
	normal = normal.normalized()
	# Clear rounding noise: Godot's compressed vertex normals decode a normal
	# like (0, 1, -1e-8) as (0, 0, 1), which lights the face wrongly.
	for axis in 3:
		if absf(normal[axis]) < 1e-5:
			normal[axis] = 0.0
	normal = normal.normalized()
	if not _surfaces.has(color):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		_surfaces[color] = tool
	var st: SurfaceTool = _surfaces[color]
	# Godot's front faces wind clockwise.
	for p in [a, c, b]:
		st.set_normal(normal)
		st.add_vertex(p)


func _save(model_name: String, build: Callable) -> void:
	_surfaces.clear()
	build.call()
	var mesh := ArrayMesh.new()
	for color: Color in _surfaces:
		var st: SurfaceTool = _surfaces[color]
		st.index()
		st.commit(mesh)
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 0.7
		material.metallic = 0.0
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)
	var root := Node3D.new()
	root.name = model_name
	var instance := MeshInstance3D.new()
	instance.name = model_name
	instance.mesh = mesh
	root.add_child(instance)
	instance.owner = root
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(root, state)
	if err == OK:
		err = doc.write_to_filesystem(state, OUT_DIR + model_name + ".glb")
	root.free()
	if err != OK:
		push_error("could not write %s: %s" % [model_name, error_string(err)])
	else:
		print("wrote ", OUT_DIR, model_name, ".glb")
