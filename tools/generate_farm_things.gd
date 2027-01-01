extends SceneTree
## Builds what stands on the fields and between them (#496; docs/design/world-building.md, "The farmland"), which FarmThings puts there: of each of [constant KINDS] a scene,
## res://assets/farm/<id>.scn, with three meshes from the most to the least detail (*_LOD0 to *_LOD2) and convex shapes where it is solid.
##
## All of it is made by hand by people who had no straight wood: every pole is crooked, every board has the edge that its tree had, and no two are as long. The wood is made as that of the woods is
## (tools/generate_fallen.gd, whose Wood this uses, in its materials), and the straw and the cloth are of tools/generate_farm_textures.py.
##
## Each stands with the ground at y = 0. A hurdle and a gate stand along x, and over a stile, a plank and a bridge one goes along x.
##
## Each is an asset of its own (tools/asset_manifest.json), with the rules for --only, --all and --force of
## tools/asset_manifest.gd. Run from the repo root:
##
##     godot --headless -s tools/generate_farm_things.gd -- --only barn

const AssetManifest := preload("res://tools/asset_manifest.gd")
const Fallen := preload("res://tools/generate_fallen.gd")
const OUT := "res://assets/farm/%s.scn"
const MATERIAL := "res://assets/farm/%s.tres"
const KINDS: Array[String] = ["hurdle_a", "hurdle_b", "hurdle_c", "gate", "gate_open", "stile", "plank", "bridge_a", "bridge_b", "scarecrow", "haystack", "haycock_a", "haycock_b", "barn", "trough", "goods_rack"]
## Metres that a tile of the straw and of the cloth covers.
const STRAW := 1.15
const CLOTH := 0.62
## Metres that a hurdle is long, an opening for a gate is wide, a plank reaches, and a piece of a bridge.
const HURDLE := 2.05
const GATE := 3.3
const PLANK := 3.7
const PIECE := 2.4
## How far the splinters of what was hacked off stand out, against its radius.
const HACKED := 0.03


func _init() -> void:
	var owned := {}
	for id in KINDS:
		owned[id] = [OUT % id]
	var manifest: RefCounted = AssetManifest.open()
	var build: Variant = manifest.select("generate_farm_things.gd", owned, OS.get_cmdline_user_args())
	if build == null:
		quit(1)
		return
	var written: Array = []
	for id: String in build:
		var thing := make(id)
		var scene := PackedScene.new()
		scene.pack(thing)
		if ResourceSaver.save(scene, OUT % id, ResourceSaver.FLAG_COMPRESS) != OK:
			printerr("generate_farm_things.gd: could not write %s" % OUT % id)
			quit(1)
			return
		written.append(OUT % id)
		var meshes := TreeField.meshes_of(thing)
		var triangles := meshes.map(func(mesh: ArrayMesh) -> int:
			var count := 0
			for surface in mesh.get_surface_count():
				count += mesh.surface_get_array_index_len(surface) / 3
			return count)
		var box: AABB = meshes[0].get_aabb()
		print("generate_farm_things.gd: wrote %s, %s triangles, %d shapes, from %.2v to %.2v" % [id, triangles, thing.find_children("*", "CollisionShape3D", true, false).size(), box.position, box.end])
		thing.free()
	manifest.record(written, "res://tools/generate_farm_things.gd")
	quit()


## The scene of the kind [param id].
static func make(id: String) -> Node3D:
	var root := Node3D.new()
	root.name = id.to_pascal_case()
	var body := StaticBody3D.new()
	body.name = "Solid"
	for level in 3:
		var stuff := Stuff.new(id, level)
		match id:
			"hurdle_a", "hurdle_b", "hurdle_c": _hurdle(stuff)
			"gate": _gate(stuff, 0.0)
			"gate_open": _gate(stuff, deg_to_rad(103.0))
			"stile": _stile(stuff)
			"plank": _plank(stuff)
			"bridge_a", "bridge_b": _bridge(stuff)
			"scarecrow": _scarecrow(stuff)
			"haystack": _haystack(stuff)
			"haycock_a", "haycock_b": _haycock(stuff)
			"barn": _barn(stuff)
			"trough": _trough(stuff)
			"goods_rack": _goods_rack(stuff)
		var mesh := ArrayMesh.new()
		var surfaces := stuff.surfaces()
		for material in surfaces:
			var tool := SurfaceTool.new()
			tool.create_from_arrays(surfaces[material])
			tool.generate_tangents()
			tool.commit(mesh)
			mesh.surface_set_material(mesh.get_surface_count() - 1, load((MATERIAL if ResourceLoader.exists(MATERIAL % material) else Fallen.MATERIAL) % material))
		var part := MeshInstance3D.new()
		part.name = "%s_LOD%d" % [root.name, level]
		part.mesh = mesh
		part.visible = level == 0
		root.add_child(part)
		part.owner = root
		if level == 0:
			root.add_child(body)
			body.owner = root
			for hull in stuff.hulls:
				var shape := CollisionShape3D.new()
				shape.shape = ConvexPolygonShape3D.new()
				shape.shape.points = hull
				body.add_child(shape, true)
				shape.owner = root
	return root


# -- Fences, gates and stiles --------------------------------------------------

## Rods woven round stakes, as one makes them in winter and carries them on one's back.
static func _hurdle(stuff: Stuff) -> void:
	var rng := stuff.rng
	var stakes := 9
	var tops := PackedFloat32Array()
	var leans := PackedFloat32Array()
	for i in stakes:
		tops.append(rng.randf_range(0.98, 1.2) + (0.12 if i in [0, stakes - 1] else 0.0))
		leans.append(rng.randf_range(-0.05, 0.05))
	var place := func(i: float) -> float: return (i / (stakes - 1) - 0.5) * (HURDLE - 0.06)
	for i in stakes:
		var thick := 0.026 if i in [0, stakes - 1] else 0.017
		if stuff.level == 2 and i % 4 != 0:
			continue
		stuff.pole(PackedVector3Array([Vector3(place.call(i), -0.22, 0), Vector3(place.call(i) + leans[i] * 0.4, 0.5, 0.0), Vector3(place.call(i) + leans[i], tops[i], leans[i] * 0.5)]), thick, thick * 0.8, "beech_bark", 5)
	var y := 0.07
	var row := 0
	while y < 1.0:
		# Farther away a few of them stand for all.
		var thick := rng.randf_range(0.011, 0.018)
		var gap := thick * 2.0 + rng.randf_range(0.002, 0.012) + (0.05 if row > 0 and rng.randf() < 0.07 else 0.0)
		var wavers := rng.randf_range(-0.02, 0.02)
		var from := rng.randf_range(-0.7, 0.1)
		var to := stakes - 1 + rng.randf_range(-0.1, 0.7)
		var bark := "beech_bark" if rng.randf() < 0.6 else "wood"
		if stuff.level == 0 or row % (2 if stuff.level == 1 else 4) == 0:
			var path := PackedVector3Array()
			var steps := (stakes - 1) * 2 if stuff.level == 0 else (stakes - 1 if stuff.level == 1 else 2)
			for step in steps + 1:
				var at := lerpf(from, to, float(step) / steps)
				var side := cos(PI * (at + row)) * 0.021 if stuff.level < 2 else 0.0
				path.append(Vector3(place.call(at), y + wavers * sin(at * 1.1 + row) - 0.012 * sin(PI * clampf(at / (stakes - 1), 0, 1)), side))
			var wider: float = [1.0, 1.9, 3.6][stuff.level]
			stuff.pole(path, thick * wider, thick * 0.75 * wider, bark, 4, false)
		y += gap
		row += 1
	stuff.block(Vector3(-HURDLE / 2, -0.2, -0.05), Vector3(HURDLE / 2, 1.08, 0.05))


## Two posts, and between them a gate of split rails that sags, [param opened] radians open.
static func _gate(stuff: Stuff, opened: float) -> void:
	var rng := stuff.rng
	var half := GATE / 2 - 0.13
	for side: float in [-1.0, 1.0]:
		var foot := Vector3(side * half, -0.4, 0)
		var high := 1.62 if side < 0 else 1.34
		var top := Vector3(side * (half + rng.randf_range(0.0, 0.09)), high, rng.randf_range(-0.06, 0.06))
		stuff.pole(PackedVector3Array([foot, foot.lerp(top, 0.35) + Vector3(0.02, 0, 0.03), foot.lerp(top, 0.7) - Vector3(0.025, 0, 0.01), top]), 0.118, 0.092, "oak_bark", 10)
		stuff.solid(foot, top, 0.11, 0.1)
	# In the way of the leaf: x from its hinge on.
	var hinge := Vector3(-half + 0.13, 0, 0.0)
	var turned := Basis(Vector3.UP, -opened)
	var leaf := func(x: float, y: float, z := 0.0) -> Vector3: return hinge + turned * Vector3(x, y - 0.026 * x, z)
	var long := 2.0 * half - 0.3
	var up: Vector3 = Vector3.UP
	stuff.board(leaf.call(0.0, 0.16), leaf.call(0.01, 1.36), 0.1, 0.055, turned.z, "wood")
	stuff.board(leaf.call(long, 0.2), leaf.call(long - 0.02, 1.2), 0.085, 0.05, turned.z, "wood")
	for i in 5:
		var y: float = [0.27, 0.45, 0.65, 0.88, 1.12][i] + rng.randf_range(-0.02, 0.02)
		stuff.board(leaf.call(-0.03, y), leaf.call(long + rng.randf_range(0.0, 0.09), y + rng.randf_range(-0.025, 0.025)), rng.randf_range(0.075, 0.1), 0.028, up, "wood", 0.02)
	stuff.board(leaf.call(0.05, 0.3, 0.04), leaf.call(long * 0.62, 1.12, 0.035), 0.075, 0.024, up, "wood")
	stuff.board(leaf.call(long * 0.58, 0.24, 0.036), leaf.call(long * 0.6, 1.16, 0.036), 0.07, 0.022, turned.x, "wood")
	# Its hinges are rings of twisted withy, and so is what holds it shut.
	for y: float in [0.34, 1.2]:
		stuff.ring(hinge + turned * Vector3(-0.02, y, 0) + Vector3(-0.09, 0, 0), 0.135, 0.014, "wood")
	if opened == 0.0:
		stuff.ring(Vector3(half - 0.07, 1.1, 0), 0.16, 0.014, "wood")
	var hull := PackedVector3Array()
	for x: float in [0.0, long]:
		for y: float in [0.12, 1.24]:
			for z: float in [-0.05, 0.05]:
				hull.append(leaf.call(x, y, z))
	stuff.hulls.append(hull)


## Steps of split logs over the lowest rail of a fence, with a post at each side to hold on to. At both sides rails lead into the hedge.
static func _stile(stuff: Stuff) -> void:
	var rng := stuff.rng
	# How far from the middle, how high its top is, and how wide: none is higher above the last than one steps.
	for step: Array in [[-0.98, 0.09, 0.34], [-0.62, 0.3, 0.32], [0.0, 0.52, 0.62], [0.6, 0.31, 0.33], [0.97, 0.08, 0.35]]:
		var middle := Vector3(step[0], step[1] - 0.05, rng.randf_range(-0.04, 0.04))
		var aside := Vector3(rng.randf_range(-0.05, 0.05), rng.randf_range(-0.012, 0.012), 0.56 + rng.randf_range(-0.05, 0.05))
		if step[0] == 0.0:
			# Two boards on the rail.
			for side: float in [-0.155, 0.15]:
				stuff.board(middle - aside * 1.08 + Vector3(side, 0.018, 0), middle + aside * 1.05 + Vector3(side + 0.01, 0.022, 0), 0.29, 0.06, Vector3.RIGHT, "wood", 0.03)
		else:
			stuff.board(middle - aside, middle + aside, step[2], 0.085, Vector3.RIGHT, "wood", 0.03)
			for side: float in [-0.36, 0.33]:
				var foot := middle + Vector3(rng.randf_range(-0.03, 0.03), -0.05, side)
				stuff.pole(PackedVector3Array([Vector3(foot.x, -0.45, foot.z), foot]), 0.07, 0.065, "oak_bark", 7)
		var hull := PackedVector3Array()
		for x: float in [-0.5, 0.5]:
			for z: float in [-0.58, 0.58]:
				hull.append(Vector3(step[0] + x * step[2], step[1], z))
				hull.append(Vector3(step[0] + x * step[2], -0.5, z))
		stuff.hulls.append(hull)
	for side: float in [-1.0, 1.0]:
		var foot := Vector3(0.16 * side, -0.45, 0.66 * side)
		var top := foot + Vector3(rng.randf_range(-0.05, 0.05), 1.85 if side > 0 else 1.5, 0.05 * side)
		stuff.pole(PackedVector3Array([foot, foot.lerp(top, 0.4) + Vector3(0.025, 0, -0.02), foot.lerp(top, 0.75) - Vector3(0.02, 0, 0), top]), 0.075, 0.055, "wood", 9)
		stuff.solid(foot, top, 0.075, 0.06)
		var far := Vector3(rng.randf_range(-0.06, 0.06), -0.4, 1.42 * side)
		stuff.pole(PackedVector3Array([far, far + Vector3(0.03, 1.4, 0.03)]), 0.06, 0.05, "oak_bark", 8)
		for y: float in [0.34, 0.68, 0.98]:
			stuff.board(Vector3(foot.x * 0.5 - 0.06, y + rng.randf_range(-0.03, 0.03), 0.55 * side), Vector3(far.x - 0.05, y + rng.randf_range(-0.05, 0.03), 1.62 * side), rng.randf_range(0.075, 0.1), 0.035, Vector3.UP, "wood", 0.02)
		stuff.block(Vector3(-0.1, -0.2, minf(0.6 * side, 1.62 * side)), Vector3(0.1, 1.05, maxf(0.6 * side, 1.62 * side)))


# -- Over the water ------------------------------------------------------------

## Two halves of a log over a ditch.
static func _plank(stuff: Stuff) -> void:
	for side: float in [-0.19, 0.2]:
		stuff.board(Vector3(-PLANK / 2 + stuff.rng.randf_range(-0.1, 0.1), 0.055, side + 0.02), Vector3(PLANK / 2 + stuff.rng.randf_range(-0.1, 0.1), 0.06, side - 0.03), 0.36, 0.11, Vector3.BACK, "wood", 0.05)
	stuff.block(Vector3(-PLANK / 2, 0.0, -0.4), Vector3(PLANK / 2, 0.115, 0.41))


## A piece of a footbridge: boards from one trestle to the next, and a pole to hold on to. The trestle is the one at its beginning.
static func _bridge(stuff: Stuff) -> void:
	var rng := stuff.rng
	for side: float in [-0.36, -0.01, 0.35]:
		stuff.board(Vector3(-PIECE / 2 - 0.09 + rng.randf_range(-0.05, 0.05), -0.04, side), Vector3(PIECE / 2 + 0.05 + rng.randf_range(-0.05, 0.07), -0.045 + rng.randf_range(-0.012, 0.012), side + rng.randf_range(-0.03, 0.03)), rng.randf_range(0.31, 0.35), 0.07, Vector3.BACK, "wood", 0.035)
	var x := -PIECE / 2
	stuff.pole(PackedVector3Array([Vector3(x + 0.03, -0.15, -0.86), Vector3(x, -0.16, 0.0), Vector3(x - 0.02, -0.14, 0.8)]), 0.075, 0.065, "oak_bark", 9)
	for side: float in [-1.0, 1.0]:
		var foot := Vector3(x + rng.randf_range(-0.07, 0.07), -2.9, 0.82 * side)
		var top := Vector3(x + 0.05, 0.98 if side > 0 else -0.02, 0.6 * side)
		stuff.pole(PackedVector3Array([foot, foot.lerp(top, 0.5) + Vector3(0.05, 0, 0), top]), 0.085, 0.055, "oak_bark", 8)
	stuff.pole(PackedVector3Array([Vector3(x - 0.05, 0.9, 0.61), Vector3(0.1, 0.86 + rng.randf_range(-0.03, 0.05), 0.63), Vector3(PIECE / 2 + 0.12, 0.92, 0.6)]), 0.04, 0.032, "wood", 7)
	stuff.block(Vector3(-PIECE / 2 - 0.02, -0.12, -0.53), Vector3(PIECE / 2 + 0.02, 0.0, 0.53))
	stuff.block(Vector3(-PIECE / 2, 0.8, 0.58), Vector3(PIECE / 2, 0.96, 0.66))


# -- On the field ----------------------------------------------------------------

## A coat that was somebody's, on two poles, with a straw hat and the veil of a beekeeper: the birds of Honeywell know what such a one is.
static func _scarecrow(stuff: Stuff) -> void:
	var rng := stuff.rng
	stuff.pole(PackedVector3Array([Vector3(0.02, -0.4, 0), Vector3(0, 0.6, 0.02), Vector3(0.03, 1.72, 0.0)]), 0.036, 0.028, "wood", 7)
	stuff.pole(PackedVector3Array([Vector3(-0.03, 1.3, -0.82), Vector3(0.02, 1.36, 0.0), Vector3(-0.02, 1.27, 0.8)]), 0.026, 0.022, "wood", 6)
	# The coat: wide at its hem, open and torn there.
	var coat: Array[Vector2] = [Vector2(0.34, 0.5), Vector2(0.31, 0.62), Vector2(0.25, 0.85), Vector2(0.21, 1.05), Vector2(0.22, 1.24), Vector2(0.19, 1.38), Vector2(0.08, 1.46)]
	stuff.turned(coat, "cloth", CLOTH, 18, Color(0.72, 0.62, 0.5), Vector3(0.72, 1.0, 1.0), 0.16, 0.085)
	for side: float in [-1.0, 1.0]:
		var path := PackedVector3Array([Vector3(0.0, 1.33, 0.14 * side), Vector3(0.02, 1.33, 0.4 * side), Vector3(0.0, 1.27, 0.62 * side), Vector3(0.0, 1.24, 0.72 * side)])
		stuff.sleeve(path, PackedFloat32Array([0.105, 0.085, 0.088, 0.1]), "cloth", CLOTH, Color(0.72, 0.62, 0.5))
		stuff.tuft(Vector3(0.0, 1.25, 0.7 * side), Vector3(0.0, -0.12, side), 0.2, 16, "straw")
	stuff.tuft(Vector3(0, 0.62, 0), Vector3(0, -1, 0), 0.26, 22, "straw", 0.2)
	stuff.tuft(Vector3(0.05, 1.45, 0), Vector3(0.6, 0.4, 0), 0.16, 10, "straw", 0.06)
	# A sack for a head, tied at the neck.
	var head: Array[Vector2] = [Vector2(0.09, 1.42), Vector2(0.055, 1.47), Vector2(0.11, 1.53), Vector2(0.125, 1.62), Vector2(0.11, 1.71), Vector2(0.03, 1.77)]
	stuff.turned(head, "cloth", CLOTH, 14, Color(1.25, 1.15, 0.92), Vector3(1.0, 1.0, 0.92), 0.05, 0.0)
	# The hat, with a dent and a brim that has seen rain; and the veil, thrown back over it.
	var hat: Array[Vector2] = [Vector2(0.34, 1.66), Vector2(0.3, 1.7), Vector2(0.15, 1.72), Vector2(0.135, 1.8), Vector2(0.1, 1.86), Vector2(0.0, 1.85)]
	stuff.turned(hat, "straw", STRAW * 0.5, 18, Color(1.05, 1.0, 0.9), Vector3(1, 1, 1), 0.07, 0.035)
	var veil: Array[Vector2] = [Vector2(0.27, 1.28), Vector2(0.3, 1.45), Vector2(0.325, 1.62), Vector2(0.3, 1.715)]
	stuff.turned(veil, "cloth", CLOTH, 12, Color(1.5, 1.5, 1.42), Vector3(1, 1, 1), 0.14, 0.05, 0.36, PI)
	stuff.solid(Vector3(0, 0.0, 0), Vector3(0, 1.8, 0), 0.16, 0.12)


## Hay in the round, trodden down round a pole and combed so that the rain runs off. A piece of it is cut out already, straight down, as one cuts a loaf.
static func _haystack(stuff: Stuff) -> void:
	var profile: Array[Vector2] = [Vector2(1.72, -0.15), Vector2(1.8, 0.3), Vector2(1.95, 0.9), Vector2(2.08, 1.5), Vector2(2.14, 1.9), Vector2(2.02, 2.15), Vector2(1.55, 2.62), Vector2(1.0, 3.12), Vector2(0.45, 3.6), Vector2(0.12, 3.86), Vector2(0.0, 3.9)]
	stuff.stack(profile, "hay", 40, 0.075, Vector2(0.35, 1.45), 0.5, 2.05)
	stuff.pole(PackedVector3Array([Vector3(0.02, 3.4, 0), Vector3(0.05, 4.35, 0.03)]), 0.045, 0.035, "wood", 7)
	for i in 40:
		var turn := TAU * i / 40.0 + stuff.fine.randf_range(-0.1, 0.1)
		stuff.tuft(Vector3(cos(turn) * 2.0, stuff.fine.randf_range(1.75, 2.05), sin(turn) * 2.0), Vector3(cos(turn) * 0.6, -1.0, sin(turn) * 0.6), 0.32, 5, "hay", 0.14)
	for i in 14:
		var turn := stuff.fine.randf_range(0, TAU)
		stuff.tuft(Vector3(cos(turn) * 1.85, 0.02, sin(turn) * 1.85), Vector3(cos(turn), 0.08, sin(turn)), 0.45, 6, "hay", 0.25)
	# Stones on cords keep its top on.
	for i in 6:
		var turn := TAU * i / 6.0 + 0.5
		var out_ := Vector3(cos(turn), 0, sin(turn))
		if turn > 0.35 and turn < 1.45:
			continue
		stuff.pole(PackedVector3Array([out_ * 0.14 + Vector3(0, 3.86, 0), out_ * 1.05 + Vector3(0, 3.13, 0), out_ * 2.08 + Vector3(0, 2.14, 0), out_ * 2.18 + Vector3(0, 1.55, 0)]), 0.014, 0.014, "wood", 4, false)
		stuff.pole(PackedVector3Array([out_ * 2.2 + Vector3(0, 1.62, 0), out_ * 2.21 + Vector3(0, 1.5, 0), out_ * 2.2 + Vector3(0, 1.38, 0)]), 0.075, 0.06, "oak_bark", 7)
	for k in 6:
		# Round it, but not where it is cut.
		var from := 1.45 + (TAU - 1.1) * k / 6.0
		var hull := PackedVector3Array([Vector3(0, -0.2, 0), Vector3(0, 3.6, 0)])
		for j in 3:
			var turn := from + (TAU - 1.1) / 6.0 * j / 2.0
			for ring: Vector2 in [Vector2(1.76, -0.2), Vector2(2.1, 1.6), Vector2(2.02, 2.1), Vector2(1.0, 3.1)]:
				hull.append(Vector3(cos(turn) * ring.x, ring.y, sin(turn) * ring.x))
		stuff.hulls.append(hull)
	stuff.block(Vector3(-0.2, -0.2, -0.2), Vector3(0.75, 1.9, 0.9))


## A heap, thrown up with a fork for the night.
static func _haycock(stuff: Stuff) -> void:
	var rng := stuff.rng
	var wide := rng.randf_range(0.92, 1.08)
	var high := rng.randf_range(1.15, 1.4)
	var profile: Array[Vector2] = [Vector2(1.02, -0.12), Vector2(1.05, 0.08), Vector2(0.98, 0.3), Vector2(0.84, 0.55), Vector2(0.6, 0.82), Vector2(0.3, 1.02), Vector2(0.0, 1.1)]
	for i in profile.size():
		profile[i] *= Vector2(wide, high / 1.1)
	stuff.stack(profile, "hay", 24, 0.13, Vector2.ZERO, 1.0, 0.0)
	for i in 46:
		var turn := stuff.fine.randf_range(0, TAU)
		var t := stuff.fine.randf()
		var place := profile[clampi(int(t * 5.0) + 1, 1, 5)]
		stuff.tuft(Vector3(cos(turn) * place.x * 0.93, place.y, sin(turn) * place.x * 0.93), Vector3(cos(turn), lerpf(-0.5, 0.9, t), sin(turn)), 0.34, 5, "hay", 0.12)
	var hull := PackedVector3Array()
	for k in 10:
		var turn := TAU * k / 10.0
		for ring: int in [0, 2, 4]:
			hull.append(Vector3(cos(turn) * profile[ring].x, profile[ring].y, sin(turn) * profile[ring].x))
	hull.append(Vector3(0, profile[-1].y, 0))
	stuff.hulls.append(hull)


## A log that somebody hollowed out with an adze, on two short ones, and full to its rim.
static func _trough(stuff: Stuff) -> void:
	var rng := stuff.rng
	var long := 2.3
	for x: float in [-0.75, 0.7]:
		stuff.pole(PackedVector3Array([Vector3(x, 0.05, -0.42), Vector3(x + 0.04, 0.06, 0.4)]), 0.11, 0.1, "oak_bark", 9)
		stuff.solid(Vector3(x, 0.05, -0.42), Vector3(x, 0.06, 0.4), 0.1, 0.1)
	stuff.hollow_log(long, 0.3, 0.42, "oak_bark", "wood")
	stuff.sheet(PackedVector3Array([Vector3(-long / 2 + 0.16, 0.53, -0.2), Vector3(long / 2 - 0.16, 0.53, -0.2), Vector3(-long / 2 + 0.16, 0.53, 0.2), Vector3(long / 2 - 0.16, 0.53, 0.2)]), "pool", 2.0)
	stuff.block(Vector3(-long / 2, 0.12, -0.29), Vector3(long / 2, 0.6, 0.29))


## Two shelves for what one sells, 1.85 m wide and open to the front (+z), where a hand comes in: goods stand at 0.9 m, and below at 0.45 m (#333). Its posts are split from a log, its boards are what was left
## of others, and wooden pegs hold them.
static func _goods_rack(stuff: Stuff) -> void:
	var rng := stuff.rng
	for side: float in [-1.0, 1.0]:
		for z: float in [-0.215, 0.2]:
			var x := side * 0.855 + rng.randf_range(-0.012, 0.012)
			var high := 0.86 if z > 0 else (1.31 if side < 0 else 1.25)
			var top := Vector3(x + rng.randf_range(-0.02, 0.02), high, z + rng.randf_range(-0.012, 0.008))
			stuff.board(Vector3(x, -0.03, z + rng.randf_range(-0.01, 0.01)), top, rng.randf_range(0.078, 0.1), rng.randf_range(0.062, 0.075), Vector3.RIGHT, "wood", 0.014)
	# What the shelves lie on, at each end from post to post.
	for y: float in [0.45, 0.9]:
		for side: float in [-1.0, 1.0]:
			var x := side * 0.79
			stuff.board(Vector3(x, y - 0.066 + rng.randf_range(-0.004, 0.002), -0.25), Vector3(x + rng.randf_range(-0.01, 0.01), y - 0.064, 0.235), 0.07, 0.04, Vector3.UP, "wood", 0.008)
	# The boards of both, from the back to the front: how deep each is, and its middle. Above they reach over the posts in front, below they lie between those.
	for shelf: Array in [[0.45, [[0.125, -0.108], [0.2, 0.06]]], [0.9, [[0.165, -0.088], [0.095, 0.046], [0.17, 0.183]]]]:
		for own: Array in shelf[1]:
			var reaches := Vector2(rng.randf_range(0.895, 0.94), rng.randf_range(0.895, 0.94))
			var turned := rng.randf_range(-0.006, 0.006)
			var y: float = shelf[0] - 0.0155 + rng.randf_range(-0.002, 0.002)
			stuff.board(Vector3(-reaches.x, y, own[1] + turned), Vector3(reaches.y, y, own[1] - turned), own[0], 0.032, Vector3.BACK, "wood", 0.009)
			for side: float in [-1.0, 1.0]:
				var peg := Vector3(side * (0.79 + rng.randf_range(-0.008, 0.008)), y + 0.015, own[1] + rng.randf_range(-0.2, 0.2) * own[0])
				if stuff.level == 0:
					stuff.pole(PackedVector3Array([peg - Vector3(0, 0.02, 0), peg + Vector3(0.002, 0.0055, 0.001)]), 0.0115, 0.0105, "wood", 7)
	# At the back a board that kept the edge of its tree, and a lath, so that nothing falls off behind.
	stuff.board(Vector3(-0.93, 1.19, -0.166), Vector3(0.915, 1.165, -0.168), 0.15, 0.024, Vector3.UP, "wood", 0.034)
	stuff.board(Vector3(-0.9, 1.015, -0.17), Vector3(0.94, 1.035, -0.168), 0.055, 0.02, Vector3.UP, "wood", 0.018)
	# And a pole across, or it leans over with the first sack.
	stuff.pole(PackedVector3Array([Vector3(-0.9, 0.1, -0.268), Vector3(-0.3, 0.34, -0.285), Vector3(0.28, 0.52, -0.27), Vector3(0.9, 0.81, -0.27)]), 0.024, 0.018, "wood", 7)
	stuff.block(Vector3(-0.925, 0.0, -0.275), Vector3(0.925, 0.9, 0.275))


## Open to one side, where the cows look in: crooked posts, a roof of straw that sags between them, boards against the wind, and hay under it.
static func _barn(stuff: Stuff) -> void:
	var rng := stuff.rng
	var half := 2.35
	# Of the front, the ridge and the back: z, and how high it is under the roof.
	var front := Vector2(1.55, 2.05)
	var ridge := Vector2(-0.35, 3.05)
	var back := Vector2(-1.75, 1.6)
	var tops: Array[Array] = [[], [], []]
	for row in 3:
		var line: Vector2 = [front, ridge, back][row]
		for i in 3:
			if row == 1 and i == 1:
				tops[1].append(Vector3(0.05, line.y - 0.13, line.x))
				continue
			var x := (i - 1) * half * (0.94 if row == 0 else 1.0) + rng.randf_range(-0.12, 0.12)
			var foot := Vector3(x + rng.randf_range(-0.12, 0.12), -0.4, line.x + rng.randf_range(-0.08, 0.08))
			var top := Vector3(x, line.y + rng.randf_range(-0.09, 0.05), line.x)
			var bend := Vector3(rng.randf_range(-0.11, 0.11), 0, rng.randf_range(-0.08, 0.08))
			var path := PackedVector3Array()
			for step in 6:
				var t := step / 5.0
				path.append(foot.lerp(top, t) + bend * sin(PI * t) + bend * 0.4 * sin(t * 7.0))
			stuff.pole(path, rng.randf_range(0.115, 0.14), 0.085, "oak_bark", 10)
			stuff.solid(foot, top, 0.13, 0.1)
			tops[row].append(top)
	for row in 3:
		var path := PackedVector3Array([tops[row][0] + Vector3(-0.35, 0.04, 0), tops[row][0] + Vector3(0, 0.05, 0), (tops[row][0] + tops[row][1]) / 2 + Vector3(0, -0.02, 0.03), tops[row][1] + Vector3(0, 0.04, 0), (tops[row][1] + tops[row][2]) / 2 + Vector3(0, -0.03, -0.02), tops[row][2] + Vector3(0, 0.05, 0), tops[row][2] + Vector3(0.33, 0.03, 0)])
		stuff.pole(path, 0.085, 0.07, "beech_bark", 8)
	# Braces that grew that way.
	for side: float in [-1.0, 1.0]:
		var post: Vector3 = tops[0][1 + int(side)]
		stuff.pole(PackedVector3Array([post + Vector3(-0.02 * side, -0.72, 0), post + Vector3(-0.24 * side, -0.32, 0.01), post + Vector3(-0.68 * side, 0.0, 0)]), 0.06, 0.045, "beech_bark", 7)
	# The rafters show under the eaves.
	for i in 9:
		var x := lerpf(-half - 0.2, half + 0.2, i / 8.0) + rng.randf_range(-0.07, 0.07)
		stuff.pole(PackedVector3Array([Vector3(x, front.y - 0.26, front.x + 0.55), Vector3(x + 0.03, (front.y + ridge.y) / 2 + 0.02, (front.x + ridge.x) / 2), Vector3(x, ridge.y + 0.12, ridge.x)]), 0.045, 0.035, "beech_bark", 6, false)
		stuff.pole(PackedVector3Array([Vector3(x + 0.05, back.y - 0.28, back.x - 0.38), Vector3(x, ridge.y + 0.12, ridge.x)]), 0.045, 0.035, "beech_bark", 6, false)
	stuff.thatch(half + 0.5, Vector2(front.x + 0.72, front.y - 0.0), Vector2(ridge.x, ridge.y + 0.5), Vector2(back.x - 0.52, back.y - 0.02), 0.26)
	# Boards at the back and at one side, and a hurdle's height of them at the other.
	var x := -half - 0.02
	while x < half:
		var wide := rng.randf_range(0.17, 0.3)
		if rng.randf() > 0.05:
			stuff.board(Vector3(x + wide / 2, -0.1, back.x - 0.13), Vector3(x + wide / 2 + rng.randf_range(-0.03, 0.03), back.y + rng.randf_range(-0.12, 0.05), back.x - 0.1), wide, 0.03, Vector3.RIGHT, "wood", 0.02)
		x += wide + rng.randf_range(0.005, 0.03)
	for side: float in [-1.0, 1.0]:
		var z := back.x
		while z < front.x - 0.05:
			var wide := rng.randf_range(0.17, 0.3)
			var under: float = lerpf(back.y, ridge.y, (z - back.x) / (ridge.x - back.x)) if z < ridge.x else lerpf(ridge.y, front.y, (z - ridge.x) / (front.x - ridge.x))
			var high := (under - 0.05 if side < 0 else 1.15) + rng.randf_range(-0.13, 0.04)
			if rng.randf() > 0.04:
				stuff.board(Vector3((half + 0.12) * side, -0.1, z + wide / 2), Vector3((half + 0.1) * side, high, z + wide / 2 + rng.randf_range(-0.03, 0.03)), wide, 0.03, Vector3.BACK, "wood", 0.02)
			z += wide + rng.randf_range(0.005, 0.03)
		stuff.block(Vector3((half + 0.11) * side - 0.05, -0.2, back.x - 0.1), Vector3((half + 0.11) * side + 0.05, 1.9 if side < 0 else 1.1, front.x))
	stuff.block(Vector3(-half - 0.1, -0.2, back.x - 0.2), Vector3(half + 0.1, back.y, back.x - 0.06))
	# What is left of the hay, against the back.
	stuff.pile(Vector3(-0.75, 0, -0.95), Vector3(1.45, 1.3, 1.0), "hay")
	for i in 26:
		stuff.tuft(Vector3(stuff.fine.randf_range(-2.0, 1.5), 0.02, stuff.fine.randf_range(-0.6, 1.7)), Vector3(stuff.fine.randf_range(-1, 1), 0.1, stuff.fine.randf_range(-1, 1)), 0.4, 5, "hay", 0.2)
	stuff.hulls.append(PackedVector3Array([Vector3(-2.1, 0, -1.7), Vector3(0.6, 0, -1.7), Vector3(-2.1, 0, -0.1), Vector3(0.6, 0, -0.1), Vector3(-1.5, 1.1, -1.6), Vector3(0.1, 1.1, -1.6), Vector3(-1.4, 1.0, -0.9), Vector3(0.0, 1.0, -0.9)]))
	# The roof, so that nobody falls through it.
	for slope: Array in [[ridge, front], [ridge, back]]:
		var hull := PackedVector3Array()
		for side: float in [-1.0, 1.0]:
			for end: Vector2 in slope:
				hull.append_array([Vector3((half + 0.4) * side, end.y + 0.45, end.x), Vector3((half + 0.4) * side, end.y + 0.2, end.x)])
		stuff.hulls.append(hull)


## What all of it is put together from.
class Stuff extends Fallen.Wood:
	func _init(id: String, detail: int) -> void:
		super(id, detail)

	## A pole along [param path] that is not quite straight, sawn or hacked off at its ends.
	func pole(path: PackedVector3Array, thick: float, thin: float, bark: String, sides: int, with_ends := true) -> void:
		var fewer := path
		if level == 2 and path.size() > 3:
			fewer = PackedVector3Array([path[0], path[path.size() / 2], path[-1]])
		var radii := PackedFloat32Array()
		for i in fewer.size():
			radii.append(lerpf(thick, thin, float(i) / (fewer.size() - 1)))
		var ends: float = HACKED if with_ends and level < 2 else 0.0
		limb(fewer, radii, bark, sides, ends, ends)

	## A board between two places, [param wide] along [param across] and [param thick] the other way: split from a trunk, so that its edges wander by [param rough] metres, and its middle too.
	func board(from: Vector3, to: Vector3, wide: float, thick: float, across: Vector3, material: String, rough := 0.012) -> void:
		var ahead := (to - from).normalized()
		across = (across - ahead * across.dot(ahead)).normalized()
		var up := ahead.cross(across)
		var part := _part(material)
		var steps: int = [maxi(3, ceili(from.distance_to(to) / 0.4)), 2, 1][level]
		var tone := rng.randf_range(0.78, 1.12)
		var begins := Vector2(rng.randf(), rng.randf())
		var chance := rng.randf_range(0, 50)
		# Its edges are worn round.
		var cut := minf(0.3 * thick, 0.02)
		var outline := PackedVector2Array([Vector2(-1, -0.5), Vector2(-1, 0.4), Vector2(-0.88, 0.5), Vector2(0.88, 0.5), Vector2(1, 0.4), Vector2(1, -0.5)]) if level == 0 else PackedVector2Array([Vector2(-1, -0.5), Vector2(-1, 0.5), Vector2(1, 0.5), Vector2(1, -0.5)])
		var first: int = part.v.size()
		var many := outline.size()
		for step in steps + 1:
			var t := float(step) / steps
			var middle := from.lerp(to, t) + up * rough * 0.5 * _bumps.get_noise_2d(t * 1.3 + chance, 3.0) + across * rough * 0.6 * _bumps.get_noise_2d(t * 1.1 + chance, 9.0)
			var along := t * from.distance_to(to) / Fallen.COVERS.wood
			var came := 0.0
			for k in many + 1:
				var corner := outline[k % many]
				var side := signf(corner.x)
				var edge := wide / 2.0 + rough * 1.6 * _bumps.get_noise_2d(t * from.distance_to(to) * 1.9 + chance, side * 5.0)
				var at := middle + across * (side * (edge - (cut if absf(corner.x) < 0.95 else 0.0))) + up * (corner.y * thick)
				if k > 0:
					var last := outline[(k - 1) % many]
					came += Vector2((corner.x - last.x) * wide / 2, (corner.y - last.y) * thick).length()
				_corner(part, at, Vector2(came / Fallen.COVERS.wood, along) + begins, Color.WHITE * tone)
		_rows(part, first, steps + 1, many, true)
		for end in 2:
			var ring := first + end * steps * (many + 1)
			var hub: int = part.v.size()
			var middle := Vector3.ZERO
			for k in many:
				middle += part.v[ring + k] / many
			_corner(part, middle, begins, Color.WHITE * tone * 0.8)
			for k in many + 1:
				_corner(part, part.v[ring + k], begins + Vector2(k * 0.03, 0.05), Color.WHITE * tone * 0.8)
			for k in many:
				part_face(part, hub, hub + 1 + k, hub + 2 + k, ahead * (end * 2.0 - 1.0))

	## A ring of twisted withy that lies flat.
	func ring(middle: Vector3, radius: float, thick: float, material: String) -> void:
		var path := PackedVector3Array()
		for k in 11:
			path.append(middle + Vector3(cos(TAU * k / 10.0) * radius, 0.015 * sin(k * 2.0), sin(TAU * k / 10.0) * radius))
		if level < 2:
			pole(path, thick, thick, material, 5, false)

	## What is round about [param profile] (how far out, how high), from below upwards: its rim wavers by the share [param uneven], and its folds and the lowest rim by [param falls] metres.
	## Of all the way round it can be only [param share], round about [param way].
	func turned(profile: Array[Vector2], material: String, covers: float, sides: int, tint: Color, flat: Vector3, uneven: float, falls: float, share := 1.0, way := 0.0) -> void:
		var part := _part(material)
		var round_ := maxi([sides, ceili(sides * 0.6), ceili(sides * 0.4)][level], 5)
		var chance := rng.randf_range(0, 50)
		var both := 2 if falls > 0.0 else 1
		for face in both:
			var first: int = part.v.size()
			var came := 0.0
			for row in profile.size():
				if row > 0:
					came += profile[row].distance_to(profile[row - 1])
				for k in round_ + 1:
					var t := float(k) / round_
					var turn := way + TAU * share * (t - 0.5)
					var here := Vector3(cos(turn), 0, sin(turn))
					var bump := 1.0 + uneven * 1.7 * _bumps.get_noise_3dv(here * 1.6 + Vector3(chance, profile[row].y * 1.4, 0))
					var fall := falls * 2.0 * _bumps.get_noise_3dv(here * 2.4 + Vector3(0, chance, 0)) * (1.0 - float(row) / (profile.size() - 1)) ** 2
					var at := here * profile[row].x * bump * flat + Vector3.UP * (profile[row].y + fall)
					_corner(part, at - here * 0.006 * face, Vector2(t * TAU * share * maxf(profile[0].x, 0.2), -came) / covers, tint * (0.62 if face == 1 else 1.0))
			_rows(part, first, profile.size(), round_, face == 0)

	func sleeve(path: PackedVector3Array, radii: PackedFloat32Array, material: String, covers: float, tint: Color) -> void:
		var part := _part(material)
		var first: int = part.v.size()
		var round_: int = [9, 7, 5][level]
		for row in path.size():
			for k in round_ + 1:
				var turn := TAU * (k % round_) / round_
				var fold := 1.0 + 0.3 * _bumps.get_noise_3dv(path[row] * 5.0 + Vector3(cos(turn), sin(turn), 0) * 1.4)
				_corner(part, path[row] + Vector3(cos(turn), sin(turn) - 0.25, 0) * radii[row] * fold, Vector2(float(k) / round_ * 0.6, path[row].z) / covers, tint)
		_rows(part, first, path.size(), round_, path[-1].z < path[0].z)

	## Loose stalks that stick out at [param from] towards [param way].
	func tuft(from: Vector3, way: Vector3, long: float, count: int, material: String, wide := 0.05) -> void:
		if level == 2:
			return
		var part := _part(material)
		way = way.normalized()
		for i in count if level == 0 else maxi(count / 3, 1):
			var foot := from + Vector3(fine.randf_range(-1, 1), fine.randf_range(-0.6, 0.6), fine.randf_range(-1, 1)) * wide
			var out_ := (way + Vector3(fine.randf_range(-1, 1), fine.randf_range(-1, 1), fine.randf_range(-1, 1)) * 0.42).normalized()
			var side := out_.cross(Vector3(fine.randf_range(-1, 1), 1.0, fine.randf_range(-1, 1))).normalized() * (0.007 if level == 0 else 0.016)
			var top := foot + out_ * long * fine.randf_range(0.5, 1.1)
			var uv := Vector2(fine.randf(), fine.randf())
			for face in 2:
				var first: int = part.v.size()
				_corner(part, foot - side, uv, Color.WHITE)
				_corner(part, foot + side, uv + Vector2(0.012, 0), Color.WHITE)
				_corner(part, top + Vector3.DOWN * 0.04 * long, uv + Vector2(0.006, 0.25), Color.WHITE * 1.15)
				part.i.append_array([first, first + 1, first + 2] if face == 0 else [first, first + 2, first + 1])

	## A heap of hay round about [param profile], uneven by that share, with a piece cut out between the turns [param cut], down to [param inner] of its width, up to so many metres high.
	func stack(profile: Array[Vector2], material: String, sides: int, uneven: float, cut: Vector2, inner: float, upto: float) -> void:
		var part := _part(material)
		var turns := PackedFloat32Array()
		var round_: int = [sides, sides / 2, sides / 3][level]
		for k in round_:
			turns.append(TAU * k / round_)
		var is_cut := cut.y > cut.x
		if is_cut:
			for edge: float in [cut.x, cut.y]:
				turns.append_array([edge - 0.012, edge + 0.012])
			turns.sort()
		turns.append(turns[0] + TAU)
		var rows: Array[Vector2] = []
		for row in profile.size():
			if level == 0 and row > 0:
				rows.append((profile[row] + profile[row - 1]) / 2)
			if level < 2 or row % 2 == 0 or row == profile.size() - 1:
				rows.append(profile[row])
		if is_cut:
			for i in range(1, rows.size()):
				if rows[i].y > upto:
					# The step where the cut ends.
					rows.insert(i, Vector2(rows[i - 1].x, upto))
					rows.insert(i + 1, Vector2(rows[i - 1].x, upto + 0.02))
					break
		var first: int = part.v.size()
		var came := 0.0
		for row in rows.size():
			if row > 0:
				came += rows[row].distance_to(rows[row - 1])
			for k in turns.size():
				var turn := turns[k]
				var here := Vector3(cos(turn), 0, sin(turn))
				var bump := 1.0 + uneven * (1.5 * _bumps.get_noise_3dv(here * 0.9 + Vector3(0, rows[row].y * 0.5, 0)) + 0.7 * _spikes.get_noise_3dv(here * 4.0 + Vector3(0, rows[row].y * 2.5, 0)))
				var in_cut := is_cut and turn > cut.x and turn < cut.y and rows[row].y <= upto + 0.001
				var out_ := rows[row].x * bump * (inner * (1.0 + 0.1 * _spikes.get_noise_1d(turn * 4.0)) if in_cut else 1.0)
				var low := smoothstep(-0.1, 0.5, rows[row].y)
				_corner(part, here * out_ + Vector3.UP * rows[row].y * (1.0 + 0.04 * bump), Vector2(turn * rows[0].x + (0.4 if in_cut else 0.0), -came) / STRAW, Color.WHITE * lerpf(0.55, 1.0, low) * (0.8 if in_cut else 1.0))
		_rows(part, first, rows.size(), turns.size() - 1, true)

	## A heap against a wall: the upper half of a ball, uneven.
	func pile(middle: Vector3, size: Vector3, material: String) -> void:
		var part := _part(material)
		var first: int = part.v.size()
		var round_: int = [20, 12, 7][level]
		var rows: int = [7, 5, 3][level]
		for row in rows + 1:
			var up := float(row) / rows * PI / 2
			for k in round_ + 1:
				var turn := TAU * (k % round_) / round_
				var here := Vector3(cos(turn) * cos(up), sin(up), sin(turn) * cos(up))
				var bump := 1.0 + 0.3 * _bumps.get_noise_3dv(here * 1.8)
				_corner(part, middle + here * size * bump, Vector2(turn * size.x, -up * size.y) / STRAW, Color.WHITE * lerpf(0.6, 0.95, float(row) / rows))
		_rows(part, first, rows + 1, round_, true)

	## A roof of straw, so thick, from the front eave over the ridge to the back one (each z and y), and [param half] metres to both sides. It sags and its rims are ragged; one walks under it.
	func thatch(half: float, front: Vector2, top: Vector2, back: Vector2, thick: float) -> void:
		var part := _part("thatch")
		var across: int = [22, 11, 5][level]
		var down: int = [7, 4, 2][level]
		var line: Array[Vector2] = []
		for i in down + 1:
			line.append(front.lerp(top, float(i) / down) + Vector2(0, 0.11 * sin(PI * i / down)))
		# Over the ridge it is round.
		line[-1].y += 0.03
		for i in range(1, down + 1):
			line.append(top.lerp(back, float(i) / down) + Vector2(0, 0.08 * sin(PI * i / down)))
		var place := func(row: int, k: int, below: bool) -> Vector3:
			var u := float(k) / across * 2.0 - 1.0
			var at := line[row]
			var out_ := 1.0 if row == 0 else (-1.0 if row == line.size() - 1 else 0.0)
			var eave := absf(out_)
			var sag := -0.13 * cos(u * PI / 2 * 0.9) + 0.09 * _bumps.get_noise_2d(u * 1.4, at.x * 0.5)
			var rough := 0.05 * _spikes.get_noise_2d(u * 7.0, at.x * 3.0)
			var x := u * (half + 0.16 * _bumps.get_noise_2d(at.x * 1.5, u * 3.0 + 7.0))
			var z := at.x + out_ * 0.1 * _spikes.get_noise_2d(u * 9.0, row)
			return Vector3(x, at.y + sag + (rough - 0.09 * eave if not below else -thick * (0.82 + 0.2 * eave)), z - (out_ * 0.12 if below else 0.0))
		for below: bool in [false, true]:
			var first: int = part.v.size()
			var came := 0.0
			for row in line.size():
				if row > 0:
					came += line[row].distance_to(line[row - 1])
				for k in across + 1:
					var course := 0.9 + 0.1 * fposmod(came * 1.7 + 0.2 * _spikes.get_noise_1d(k), 1.0)
					_corner(part, place.call(row, k, below), Vector2(float(k) / across * 2.0 * half, -came if row <= down else came) / STRAW, Color.WHITE * (0.45 if below else course))
			_rows(part, first, line.size(), across, below)
		# The rims: along both eaves and at both ends, where one sees how thick it is.
		var rims: Array[Array] = [[], [], [], []]
		for k in across + 1:
			rims[0].append([0, k])
			rims[1].append([line.size() - 1, across - k])
		for row in line.size():
			rims[2].append([line.size() - 1 - row, 0])
			rims[3].append([row, across])
		for rim in rims:
			var first: int = part.v.size()
			for below: bool in [true, false]:
				for i in rim.size():
					_corner(part, place.call(rim[i][0], rim[i][1], below), Vector2(i * 0.24, 0.3 if below else 0.0) / STRAW * 1.3, Color.WHITE * (0.6 if below else 0.85))
			_rows(part, first, 2, rim.size() - 1)
		if level == 2:
			return
		# Rods hold it down along the ridge, and it is loose at the eaves.
		for aside: float in [-0.34, 0.36]:
			var path := PackedVector3Array()
			for k in range(0, across + 1, 2):
				var row := down + (-1 if aside > 0 else 1)
				path.append(place.call(down, k, false).lerp(place.call(row, k, false), absf(aside) * 2.0) + Vector3(0, 0.03, 0))
			pole(path, 0.017, 0.015, "wood", 5, false)
		for i in 64:
			var u := fine.randf() * across
			var row := 0 if i % 3 > 0 else line.size() - 1
			var at: Vector3 = place.call(row, int(u), true).lerp(place.call(row, mini(int(u) + 1, across), true), fposmod(u, 1.0))
			tuft(at + Vector3(0, 0.1, 0), Vector3(0, -1, 0.8 if row == 0 else -0.8), 0.26, 4, "thatch", 0.06)

	## A log of so many metres along x, its middle at [param middle] metres, hollowed out from above.
	func hollow_log(long: float, radius: float, middle: float, bark: String, inside: String) -> void:
		var steps: int = [9, 5, 2][level]
		var half_round: int = [10, 7, 4][level]
		var outside := _part(bark)
		var wood := _part(inside)
		var first: int = outside.v.size()
		var within: int = wood.v.size()
		for step in steps + 1:
			var x := (float(step) / steps - 0.5) * long
			for k in half_round + 1:
				# From the one rim below through to the other.
				var turn := PI * (1.0 - 0.12) + (PI + 0.24 * PI) * float(k) / half_round
				var bump := 1.0 + 0.14 * _bumps.get_noise_3d(x * 1.2, cos(turn), sin(turn))
				var at := Vector3(x, middle + sin(turn) * radius * bump, cos(turn) * radius * bump)
				_corner(outside, at, Vector2(float(k) / half_round * 1.0, x / Fallen.COVERS[bark]), Color.WHITE)
			var deep := smoothstep(0.0, 0.14, float(step) / steps) * smoothstep(1.0, 0.86, float(step) / steps)
			for k in half_round + 1:
				var t := float(k) / half_round
				var z := lerpf(-1.0, 1.0, t) * radius * 0.93
				var y := middle + 0.36 * radius - (0.24 * sin(PI * clampf((t - 0.1) / 0.8, 0, 1)) ** 0.5) * deep
				_corner(wood, Vector3(x, y + 0.012 * _spikes.get_noise_2d(x * 6.0, z * 14.0), z), Vector2(z, x) / Fallen.COVERS.wood, Color.WHITE * (0.9 if deep < 0.5 or absf(t - 0.5) > 0.4 else 0.55))
		_rows(outside, first, steps + 1, half_round, true)
		_rows(wood, within, steps + 1, half_round, false)
		for end in 2:
			var ring := first + end * steps * (half_round + 1)
			var hub: int = wood.v.size()
			_corner(wood, Vector3((end - 0.5) * long, middle, 0), Vector2(0.5, 0.5), Color.WHITE)
			for k in half_round + 1:
				var at: Vector3 = outside.v[ring + k]
				_corner(wood, at, Vector2(0.5 + at.z, 0.5 + at.y * 0.3), Color.WHITE * 0.85)
			_corner(wood, outside.v[ring], Vector2(0.5, 0.3), Color.WHITE * 0.85)
			for k in half_round + 1:
				part_face(wood, hub, hub + 1 + k, hub + 2 + k, Vector3(end - 0.5, 0, 0))

	## A face that looks towards [param out_].
	func part_face(part: Dictionary, a: int, b: int, c: int, out_: Vector3) -> void:
		var normal: Vector3 = (part.v[c] - part.v[a]).cross(part.v[b] - part.v[a])
		part.i.append_array([a, b, c] if normal.dot(out_) > 0.0 else [a, c, b])

	## Four corners that lie flat and are seen from above: near left, near right, far left, far right.
	func sheet(corners: PackedVector3Array, material: String, covers: float) -> void:
		var part := _part(material)
		var first: int = part.v.size()
		for at in corners:
			_corner(part, at, Vector2(at.x, at.z) / covers, Color.WHITE)
		part_face(part, first, first + 1, first + 2, Vector3.UP)
		part_face(part, first + 1, first + 3, first + 2, Vector3.UP)

	## Solid, and square.
	func block(from: Vector3, to: Vector3) -> void:
		var hull := PackedVector3Array()
		for corner in 8:
			hull.append(Vector3(to.x if corner & 1 else from.x, to.y if corner & 2 else from.y, to.z if corner & 4 else from.z))
		hulls.append(hull)
