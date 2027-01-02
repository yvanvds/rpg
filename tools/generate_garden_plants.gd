extends SceneTree
## Builds the small plants of the gardens (#495; docs/design/plots.md, "What grows"), beside those that also grow wild (tools/generate_plants.gd) and the crops (tools/generate_crops.gd): for each of [constant PLANTS]
## res://assets/plants/<id>.res, and a lighter one for farther away, <id>_far.res. How a mesh is made and what its vertices have is as in tools/generate_plants.gd.
##
##     godot --headless -s tools/generate_garden_plants.gd -- --only leek

const AssetManifest := preload("res://tools/asset_manifest.gd")
const Plants := preload("res://tools/generate_plants.gd")
const OUT := "res://assets/plants/%s.res"
const MATERIAL := "res://assets/plants/plants.tres"
const PLANTS: Array[String] = ["onion", "leek", "borage", "marrow", "thyme", "marjoram", "mint", "sage", "strawberry", "chives", "sweet_pea", "caraway", "garden_rose", "turnip"]
const GREEN := Color(1, 1, 1, 0)
const TURN := 2.39996


func _init() -> void:
	var owned := {}
	for id in PLANTS:
		owned[id] = [OUT % id, OUT % (id + "_far")]
	var manifest: RefCounted = AssetManifest.open()
	var build: Variant = manifest.select("generate_garden_plants.gd", owned, OS.get_cmdline_user_args())
	if build == null:
		quit(1)
		return
	var written: Array = []
	for id: String in build:
		var counts := PackedInt32Array()
		for far in 2:
			var mesh := make(id, far == 1)
			mesh.surface_set_material(0, load(MATERIAL))
			if ResourceSaver.save(mesh, owned[id][far], ResourceSaver.FLAG_COMPRESS) != OK:
				printerr("generate_garden_plants.gd: could not write %s" % owned[id][far])
				quit(1)
				return
			counts.append(mesh.surface_get_array_index_len(0) / 3)
			written.append(owned[id][far])
		print("generate_garden_plants.gd: wrote %s, %d and %d triangles, %s m" % [id, counts[0], counts[1], make(id, false).get_aabb().size])
	manifest.record(written, "res://tools/generate_garden_plants.gd")
	quit()


## The mesh of [param id]; the lighter one when [param far].
static func make(id: String, far: bool) -> ArrayMesh:
	var plant := Plants.Plant.new()
	plant.far = far
	plant.rng.seed = hash(id)
	plant.fine.seed = hash(id)
	match id:
		"onion": _onion(plant)
		"leek": _leek(plant)
		"borage": _borage(plant)
		"marrow": _marrow(plant)
		"thyme": _low_herb(plant, 26, Vector2(0.09, 0.17), 0.2, 0.017, Color(0.7, 0.95, 0.75, 0), Color(0.62, 0.3, 0.6, 1))
		"marjoram": _low_herb(plant, 17, Vector2(0.24, 0.4), 0.16, 0.03, Color(0.85, 1.05, 0.65, 0), Color(0.72, 0.36, 0.5, 1))
		"mint": _leafy_herb(plant, 13, Vector2(0.28, 0.46), 0.062, Color(0.7, 1.05, 0.62, 0), Color(0.6, 0.5, 0.75, 1))
		"sage": _leafy_herb(plant, 15, Vector2(0.24, 0.42), 0.075, Color(1.05, 1.15, 1.15, 0), Color(0.35, 0.22, 0.68, 1))
		"strawberry": _strawberry(plant)
		"chives": _chives(plant)
		"sweet_pea": _sweet_pea(plant)
		"caraway": _caraway(plant)
		"garden_rose": _rose(plant)
		"turnip": _turnip(plant)
	return plant.mesh()


static func _way(turn: float) -> Vector3:
	return Vector3(cos(turn), 0, sin(turn))


## Round, hollow leaves out of a bulb that sits half in the ground. Some have folded over.
static func _onion(plant: Plants.Plant) -> void:
	var rng := plant.rng
	plant.bell(Vector3(0, -0.02, 0), Vector3.UP, 0.075, [0.35, 0.5, 0.42, 0.14], Color(0.62, 0.33, 0.1, 0), Color(0.75, 0.62, 0.3, 0), 7, 0.0)
	for i in 4 if plant.far else 7:
		plant.part = (i + 0.5) / 7
		var out_ := _way(i * TURN)
		var high := rng.randf_range(0.26, 0.42)
		var folds := i % 3 == 2
		var path := PackedVector3Array([Vector3.UP * 0.045, out_ * 0.035 + Vector3.UP * high * 0.55, out_ * (0.1 if folds else 0.075) + Vector3.UP * high * (0.72 if folds else 1.0), out_ * (0.2 if folds else 0.1) + Vector3.UP * high * (0.42 if folds else 1.16)])
		plant.strip(path, func(t: float) -> float: return 0.0085 * (1.0 - 0.75 * t) * (1.5 if plant.far else 1.0), "strap", 0.7, Color(0.75, 1.1, 0.8, 0), 0.5)


## A white shaft, and long blades that go out to two sides of it and bend.
static func _leek(plant: Plants.Plant) -> void:
	var rng := plant.rng
	plant.tube(PackedVector3Array([Vector3(0, -0.02, 0), Vector3(0, 0.14, 0)]), Vector2(0.017, 0.019), Color(2.4, 2.3, 1.9, 0))
	var fan := rng.randf() * PI
	for i in 6 if plant.far else 10:
		plant.part = (i + 0.5) / 10
		var out_ := _way(fan + PI * (i % 2) + rng.randf_range(-0.4, 0.4))
		var foot := Vector3.UP * (0.08 + 0.009 * i)
		var long := rng.randf_range(0.34, 0.5)
		var path := PackedVector3Array([foot])
		for step in 4:
			var pitch := lerpf(1.25, -0.5 + 0.09 * i, (step + 0.5) / 4.0)
			path.append(path[-1] + (out_ * cos(pitch) + Vector3.UP * sin(pitch)) * long / 4.0)
		plant.strip(path, func(t: float) -> float: return 0.023 * (1.0 - 0.8 * t * t), "strap", 0.0 if plant.far else 0.5, Color(0.6, 0.95, 0.95, 0), 0.4)


## Hairy leaves and stalks, with blue stars that hang from them.
static func _borage(plant: Plants.Plant) -> void:
	var rng := plant.rng
	for i in 7:
		plant.part = (i + 0.5) / 14
		var out_ := (_way(i * TURN) + Vector3.UP * rng.randf_range(0.3, 0.8)).normalized()
		plant.leaf(Vector3.UP * 0.03, out_, rng.randf_range(0.18, 0.27), 0.095, "foxglove_a" if i % 2 else "foxglove_b", 0.3, 1.0, 0.35, Color(0.9, 1.0, 0.85, 0))
	for i in 4 if plant.far else 6:
		plant.part = (i + 0.5) / 6
		var out_ := _way(i * TURN + 0.7)
		var top := out_ * rng.randf_range(0.1, 0.24) + Vector3.UP * rng.randf_range(0.36, 0.6)
		var path := PackedVector3Array([out_ * 0.02, top * 0.55 - out_ * 0.02, top])
		plant.tube(path, Vector2(0.007, 0.0035), Color(1.05, 0.95, 0.75, 0))
		for k in 3:
			plant.leaf(Plants._along(path, 0.35 + 0.2 * k), (_way(i + k * 2.4) + Vector3.UP * 0.4).normalized(), 0.13 - 0.02 * k, 0.055, "foxglove_a", 0.3, 0.9, 0.5, Color(0.9, 1.0, 0.85, 0))
		for k in 3 if plant.far else 6:
			var aside := _way(k * TURN + i)
			var at := top + aside * rng.randf_range(0.03, 0.085) + Vector3.UP * rng.randf_range(-0.09, 0.035)
			if not plant.far:
				plant.tube(PackedVector3Array([top - Vector3.UP * 0.03, at + Vector3.UP * 0.012, at]), Vector2(0.002, 0.0014), Color(1.3, 0.8, 0.7, 0))
			plant.rays(at, (aside * 0.9 + Vector3.UP * rng.randf_range(-0.5, 0.4)).normalized(), 0.021 * (1.5 if plant.far else 1.0), 5, 0.42, 0.12, Color(0.5, 0.55, 0.85, 1), Color(0.07, 0.13, 0.75, 1), k)


## Broad leaves on hollow stalks that crawl over the ground, with yellow trumpets, and the marrows under them.
static func _marrow(plant: Plants.Plant) -> void:
	var rng := plant.rng
	for i in 9 if plant.far else 14:
		plant.part = (i + 0.5) / 28
		var out_ := _way(i * TURN + rng.randf_range(-0.3, 0.3))
		var away := 0.12 + 0.4 * sqrt(i / 14.0)
		var high := rng.randf_range(0.2, 0.42)
		var top := out_ * away + Vector3.UP * high
		plant.tube(PackedVector3Array([out_ * away * 0.35, out_ * away * 0.85 + Vector3.UP * high * 0.55, top]), Vector2(0.009, 0.006), Color(1.05, 1.1, 0.75, 0))
		var size := rng.randf_range(0.15, 0.21)
		# A leaf is a hand of five lobes, a little like an umbrella.
		for k in 5:
			var way := (out_.rotated(Vector3.UP, (k - 2) * 0.92) + Vector3.DOWN * 0.12 + Vector3.UP * 0.12 * float(k == 2)).normalized()
			plant.leaf(top - way * size * 0.1, way, size * (1.0 if k == 2 else 0.86), size * 0.92, "nettle_a" if (i + k) % 2 else "nettle_b", 0.12, 0.35, 0.3, Color(0.72, 0.95, 0.55, 0))
	for i in 3 if plant.far else 5:
		plant.part = (i + 0.5) / 5
		var out_ := _way(i * TURN + 1.3)
		plant.bell(out_ * rng.randf_range(0.2, 0.42) + Vector3.UP * rng.randf_range(0.16, 0.3), (Vector3.UP + out_ * 0.6).normalized(), 0.1, [0.12, 0.2, 0.36, 0.7], Color(0.75, 0.6, 0.1, 1), Color(0.95, 0.5, 0.02, 1), 6, 0.4)
	for i in 3:
		plant.part = (i + 0.5) / 4
		var out_ := _way(i * TURN + 0.5)
		var along := out_.rotated(Vector3.UP, 1.1 + i)
		var long := rng.randf_range(0.2, 0.34)
		var at := out_ * rng.randf_range(0.26, 0.5) + Vector3.UP * 0.055 - along * long * 0.5
		var tint := Color(0.34, 0.42, 0.08, 0) if i % 2 == 0 else Color(0.6, 0.55, 0.16, 0)
		plant.bell(at, along, long * 0.52, [0.12, 0.36, 0.42, 0.43], tint, tint, 8, 0.0)
		plant.bell(at + along * long, -along, long * 0.52, [0.04, 0.32, 0.4, 0.43], tint, tint, 8, 0.0)


## Many thin stalks with small leaves, low and wide, and a haze of flowers at their ends.
static func _low_herb(plant: Plants.Plant, stalks: int, tall: Vector2, wide: float, leaf: float, tint: Color, blooms: Color) -> void:
	var rng := plant.rng
	for i in stalks / 2 if plant.far else stalks:
		plant.part = (i + 0.5) / stalks
		var out_ := _way(i * TURN)
		var away := wide * sqrt((i + 0.5) / (stalks / 2.0 if plant.far else float(stalks)))
		var high := rng.randf_range(tall.x, tall.y) * (1.1 - 0.4 * away / wide)
		var foot := out_ * away * 0.45
		var top := out_ * away + Vector3.UP * high
		var path := PackedVector3Array([foot, foot.lerp(top, 0.5) + out_ * 0.01, top])
		if not plant.far:
			plant.tube(path, Vector2(0.0022, 0.0014), Color(1.1, 0.8, 0.55, 0))
		var rows := 3 if plant.far else maxi(4, roundi(high / 0.036))
		for k in rows:
			var t := (k + 0.7) / rows
			var side := _way(k * 1.57 + i)
			for s: float in [-1.0, 1.0]:
				var size := leaf * lerpf(1.25, 0.8, t) * (2.0 if plant.far else 1.0)
				plant.leaf(Plants._along(path, t), (side * s + Vector3.UP * 0.55).normalized(), size, size * 0.62, "foxglove_a", 0.2, 0.4, 0.5 * t, tint)
		if i % 4 != 3:
			for k in 2 if plant.far else 5:
				var at := top + Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.6, 1), rng.randf_range(-1, 1)) * 0.016
				plant.flower(at, (Vector3.UP + _way(k * 2.4) * 0.8).normalized(), leaf * 0.42 * (2.0 if plant.far else 1.0), 4, blooms * 0.7, blooms.lerp(Color(1, 0.95, 1, 1), 0.3), k + i)


## Upright stalks with pairs of leaves crosswise, and a short spike of flowers on some.
static func _leafy_herb(plant: Plants.Plant, stalks: int, tall: Vector2, leaf: float, tint: Color, blooms: Color) -> void:
	var rng := plant.rng
	for i in stalks * 2 / 3 if plant.far else stalks:
		plant.part = (i + 0.5) / stalks
		var out_ := _way(i * TURN)
		var foot := out_ * 0.13 * sqrt(i / float(stalks))
		var top := foot * 1.9 + Vector3.UP * rng.randf_range(tall.x, tall.y)
		var path := PackedVector3Array([foot, foot.lerp(top, 0.5) + out_ * 0.012, top])
		plant.tube(path, Vector2(0.0035, 0.0022), Color(1.0, 0.8, 0.65, 0))
		var rows := 4 if plant.far else 7
		for k in rows:
			var t := lerpf(0.16, 0.97, float(k) / (rows - 1))
			var side := _way(k * PI / 2.0 + i)
			for s: float in [-1.0, 1.0]:
				var size := leaf * lerpf(1.15, 0.5, t) * (1.35 if plant.far else 1.0) * plant.fine.randf_range(0.85, 1.15)
				plant.leaf(Plants._along(path, t), (side * s + Vector3.UP * lerpf(0.25, 0.9, t)).normalized(), size, size * 0.6, "nettle_a" if k % 2 else "nettle_b", 0.25, 0.7, 0.5 * t, tint)
		if i % 3 == 0:
			for k in 4 if plant.far else 9:
				var at := top + Vector3.UP * 0.012 * k + _way(k * 2.1) * 0.011
				plant.bell(at, (_way(k * 2.1) + Vector3.UP * 0.4).normalized(), 0.017 * (1.7 if plant.far else 1.0), [0.2, 0.3, 0.35, 0.55], blooms * 0.6, blooms, 4, 0.8, false, [0, 3])


## Three leaflets on each stalk, white flowers, and berries that hang under them.
static func _strawberry(plant: Plants.Plant) -> void:
	var rng := plant.rng
	for i in 9 if plant.far else 15:
		plant.part = (i + 0.5) / 15
		var out_ := _way(i * TURN)
		var top := out_ * rng.randf_range(0.06, 0.19) + Vector3.UP * rng.randf_range(0.1, 0.19)
		plant.tube(PackedVector3Array([out_ * 0.01, top * 0.6 + Vector3.UP * 0.025, top]), Vector2(0.0024, 0.0018), Color(1.25, 0.95, 0.65, 0))
		for k in 3:
			var way := (out_.rotated(Vector3.UP, (k - 1) * 1.25) + Vector3.UP * 0.12).normalized()
			plant.leaf(top, way, 0.075, 0.062, "nettle_a" if k else "nettle_b", 0.35, 0.6, 0.3, Color(0.7, 1.05, 0.55, 0))
	for i in 5 if plant.far else 9:
		plant.part = (i + 0.5) / 9
		var out_ := _way(i * TURN + 0.9)
		var at := out_ * rng.randf_range(0.14, 0.23) + Vector3.UP * rng.randf_range(0.035, 0.09)
		if i % 3 == 2:
			plant.flower(at + Vector3.UP * 0.08, (Vector3.UP + out_ * 0.4).normalized(), 0.018, 5, Color(0.9, 0.85, 0.5, 1), Color(0.95, 0.94, 0.9, 1), i)
		else:
			plant.bell(at, Vector3.DOWN + out_ * 0.2, 0.032 * (1.3 if plant.far else 1.0), [0.32, 0.42, 0.3, 0.06], Color(0.62, 0.02, 0.015, 0), Color(0.7, 0.05, 0.03, 0), 6, 0.3)


## Thin leaves like grass, and purple balls on some stalks.
static func _chives(plant: Plants.Plant) -> void:
	var rng := plant.rng
	for i in 22 if plant.far else 44:
		plant.part = (i + 0.5) / 44
		var out_ := _way(i * TURN)
		var foot := out_ * 0.06 * sqrt(i / 44.0)
		var high := rng.randf_range(0.18, 0.3)
		plant.strip(PackedVector3Array([foot, foot * 1.6 + Vector3.UP * high * 0.6, foot * 2.4 + out_ * 0.02 + Vector3.UP * high]), func(t: float) -> float: return 0.0032 * (1.0 - 0.7 * t) * (2.0 if plant.far else 1.0), "strap", 0.0, Color(0.65, 1.05, 0.6, 0), 0.6)
	for i in 6 if plant.far else 10:
		plant.part = (i + 0.5) / 10
		var out_ := _way(i * TURN + 0.4)
		var top := out_ * rng.randf_range(0.03, 0.12) + Vector3.UP * rng.randf_range(0.27, 0.36)
		plant.tube(PackedVector3Array([out_ * 0.02, top]), Vector2(0.0022, 0.0016), Color(0.8, 1.05, 0.7, 0))
		_ball(plant, top, 0.019, Color(0.5, 0.22, 0.5, 1), Color(0.74, 0.42, 0.72, 1))


static func _ball(plant: Plants.Plant, at: Vector3, radius: float, inside: Color, outside: Color) -> void:
	var count := 6 if plant.far else 16
	for k in count:
		var up := 1.0 - 1.75 * (k + 0.5) / count
		var out_ := (_way(k * TURN) * sqrt(maxf(1.0 - up * up, 0.0)) + Vector3.UP * up).normalized()
		plant.rays(at + out_ * radius * 0.4, out_, radius * (1.3 if plant.far else 0.9), 4, 0.35, 0.8, inside, outside, k)


## It climbs up whatever is behind it, along -X and +X, and flowers in all the colours that there are.
static func _sweet_pea(plant: Plants.Plant) -> void:
	var rng := plant.rng
	var colors := [Color(0.72, 0.24, 0.42, 1), Color(0.5, 0.25, 0.62, 1), Color(0.9, 0.72, 0.74, 1), Color(0.86, 0.42, 0.5, 1)]
	for i in 6 if plant.far else 9:
		plant.part = (i + 0.5) / 9
		var foot := Vector3(rng.randf_range(-0.16, 0.16), 0, rng.randf_range(-0.05, 0.05))
		var path := PackedVector3Array([foot])
		var high := rng.randf_range(0.8, 1.35)
		for step in 5:
			path.append(Vector3(foot.x * (1.0 + 0.25 * step) + 0.07 * sin(step * 1.7 + i), high * (step + 1) / 5.0, foot.z + 0.05 * sin(step * 2.3 + i)))
		plant.tube(path, Vector2(0.0032, 0.0018), Color(0.85, 1.05, 0.8, 0))
		for k in 7 if plant.far else 12:
			var t := (k + 0.5) / 12.0 if not plant.far else (k + 0.5) / 7.0
			var side := _way(k * TURN + i)
			for s: float in [-1.0, 1.0]:
				plant.leaf(Plants._along(path, t), (side * s + Vector3.UP * 0.5).normalized(), 0.068 * (1.4 if plant.far else 1.0), 0.032, "foxglove_a" if k % 2 else "foxglove_b", 0.2, 0.5, 0.5 * t, Color(0.8, 1.08, 0.85, 0))
		for k in 5 if plant.far else 8:
			var t := lerpf(0.32, 1.0, (k + rng.randf()) / 8.0)
			var out_ := _way(k * TURN * 1.3 + i)
			var at := Plants._along(path, minf(t, 1.0)) + out_ * 0.075 + Vector3.UP * 0.03
			var color: Color = colors[(i + k / 3) % 4]
			if not plant.far:
				plant.tube(PackedVector3Array([Plants._along(path, minf(t, 1.0)), at]), Vector2(0.0015, 0.0012), Color(0.9, 1.05, 0.8, 0))
			for s in 1 if plant.far else 2:
				var here := at + Vector3.UP * 0.026 * s
				plant.flower(here, (out_ + Vector3.UP * 0.25).normalized(), 0.026 * (1.5 if plant.far else 1.0), 3, color * Color(0.7, 0.7, 0.7, 1), color, k + s, 0.4)


## Leaves as fine as feathers, and flat, white heads.
static func _caraway(plant: Plants.Plant) -> void:
	var rng := plant.rng
	for i in 10:
		plant.part = (i + 0.5) / 20
		var out_ := (_way(i * TURN) + Vector3.UP * rng.randf_range(0.6, 1.6)).normalized()
		plant.leaf(Vector3.ZERO, out_, rng.randf_range(0.2, 0.3), 0.075, "fern_a" if i % 2 else "fern_b", 0.2, 0.9, 0.4, Color(0.9, 1.1, 0.7, 0))
	for i in 4 if plant.far else 6:
		plant.part = (i + 0.5) / 6
		var out_ := _way(i * TURN + 0.5)
		var top := out_ * rng.randf_range(0.05, 0.17) + Vector3.UP * rng.randf_range(0.42, 0.66)
		plant.tube(PackedVector3Array([out_ * 0.02, top * 0.5 - out_ * 0.01, top]), Vector2(0.004, 0.0024), Color(0.95, 1.05, 0.75, 0))
		for k in 4 if plant.far else 9:
			var away := 0.055 * sqrt((k + 0.3) / (4.0 if plant.far else 9.0))
			var at := top + _way(k * TURN) * away + Vector3.UP * (0.035 - 4.0 * away * away)
			plant.tube(PackedVector3Array([top - Vector3.UP * 0.01, at]), Vector2(0.0012, 0.0009), Color(0.95, 1.05, 0.75, 0))
			plant.flower(at, (Vector3.UP + _way(k * TURN) * 0.4).normalized(), 0.014 * (1.7 if plant.far else 1.0), 5, Color(0.8, 0.78, 0.6, 1), Color(0.93, 0.9, 0.86, 1), k)


## A small bush, cut back each year, with full, round flowers.
static func _rose(plant: Plants.Plant) -> void:
	var rng := plant.rng
	var color := Color(0.62, 0.07, 0.1, 1)
	for i in 7 if plant.far else 11:
		plant.part = (i + 0.5) / 22
		var out_ := _way(i * TURN)
		var top := out_ * rng.randf_range(0.12, 0.36) + Vector3.UP * rng.randf_range(0.42, 0.86)
		var path := PackedVector3Array([out_ * 0.03, top * 0.5 + out_ * 0.03, top])
		plant.tube(path, Vector2(0.008, 0.004), Color(0.85, 0.75, 0.5, 0))
		for k in 7 if plant.far else 13:
			var t := lerpf(0.18, 1.0, k / (6.0 if plant.far else 12.0))
			var side := _way(k * TURN + i)
			var at := Plants._along(path, t)
			for s in 3:
				var way := (side.rotated(Vector3.UP, (s - 1) * 0.9) + Vector3.UP * 0.35).normalized()
				plant.leaf(at + side * 0.035, way, 0.075 * (1.35 if plant.far else 1.0), 0.05, "nettle_a" if s else "nettle_b", 0.25, 0.6, 0.4 * t, Color(0.62, 0.86, 0.6, 0))
		if i % 4 != 3:
			var up := (Vector3.UP + out_ * 0.45).normalized()
			var size := rng.randf_range(0.042, 0.058)
			for ring in 2 if plant.far else 4:
				plant.flower(top + up * (0.012 + 0.006 * ring), up, size * (1.0 - 0.2 * ring), 5, color * Color(0.5, 0.5, 0.5, 1), color.lerp(Color(0.85, 0.3, 0.32, 1), 0.22 * ring), ring * 0.7 + i, 0.35 + 0.4 * ring)


## Rough leaves in a tuft, and under them half of the turnip, which is white below and purple where the sun came.
static func _turnip(plant: Plants.Plant) -> void:
	var rng := plant.rng
	plant.bell(Vector3(0, -0.05, 0), Vector3.UP, 0.13, [0.22, 0.46, 0.43, 0.12], Color(0.86, 0.8, 0.68, 0), Color(0.5, 0.13, 0.3, 0), 6 if plant.far else 9, 0.0)
	for i in 6 if plant.far else 11:
		plant.part = (i + 0.5) / 11
		var out_ := _way(i * TURN + rng.randf_range(-0.3, 0.3))
		var long := rng.randf_range(0.24, 0.4)
		var root := out_ * 0.012 + Vector3.UP * 0.07
		var neck := root + (out_ * 0.45 + Vector3.UP).normalized() * long * 0.34
		plant.tube(PackedVector3Array([root, root.lerp(neck, 0.5) - out_ * 0.006, neck]), Vector2(0.005, 0.0035), Color(1.15, 1.2, 0.8, 0))
		plant.leaf(neck, (out_ * rng.randf_range(0.5, 1.0) + Vector3.UP).normalized(), long * 0.78, long * 0.36, "foxglove_a" if i % 2 else "foxglove_b", 0.2, 1.1, 0.35, Color(0.72, 1.0, 0.6, 0))
