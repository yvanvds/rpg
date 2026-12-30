extends SceneTree
## Builds what grows on the fields round the towns (#496; docs/design/world-building.md, "The farmland"), which CropField draws. For each of [constant CROPS] there are four
## meshes, for farther and farther away: res://assets/plants/<id>.res is a tuft or a plant, <id>_far.res the same with less to it, <id>_stand.res a piece of the field of
## [constant STAND_WIDE] metres, and <id>_afar.res one of [constant AFAR_WIDE].
##
## They are put together as the plants of the woods are (tools/generate_plants.gd, whose Plant this uses, and which says what a vertex has), with what they show from the
## texture of tools/generate_crop_textures.py. The colour of a crop that is ripe is that of its texture: alpha 1 is only on the flowers of the flax.
##
## Each is an asset of its own (tools/asset_manifest.json), with the rules for --only, --all and --force of
## tools/asset_manifest.gd. Run from the repo root:
##
##     godot --headless -s tools/generate_crops.gd -- --only wheat

const AssetManifest := preload("res://tools/asset_manifest.gd")
const Plants := preload("res://tools/generate_plants.gd")
const OUT := "res://assets/plants/%s.res"
const MATERIAL := "res://assets/plants/crops.tres"
const CROPS: Array[String] = ["wheat", "barley", "flax", "beans", "cabbages"]
const DETAILS: Array[String] = ["", "_far", "_stand", "_afar"]
## Where what is on the texture lies: x, y, width and height, in pixels of its 2048. As in tools/generate_crop_textures.py.
const CELLS := {
	"straw": Rect2(0, 0, 64, 1024), "straw_leaf": Rect2(64, 0, 96, 1024), "stalk": Rect2(160, 0, 64, 1024),
	"wheat_ear": Rect2(256, 0, 128, 512), "barley_ear": Rect2(384, 0, 256, 512), "green_leaf": Rect2(256, 512, 128, 512),
	"bean_leaf": Rect2(640, 0, 256, 256), "bean_flower": Rect2(640, 256, 256, 256), "petal": Rect2(384, 512, 256, 256),
	"cabbage_a": Rect2(1024, 0, 512, 512), "cabbage_b": Rect2(1536, 0, 512, 512), "cabbage_stand": Rect2(1024, 512, 1024, 512),
	"wheat_stand": Rect2(0, 1024, 1024, 512), "barley_stand": Rect2(1024, 1024, 1024, 512), "flax_stand": Rect2(0, 1536, 1024, 512), "bean_stand": Rect2(1024, 1536, 1024, 512),
}
## Of each crop its picture as a stand, and how many metres wide and high that is.
const STANDS := {
	"wheat": ["wheat_stand", Vector2(1.3, 1.08)], "barley": ["barley_stand", Vector2(1.3, 0.94)], "flax": ["flax_stand", Vector2(1.3, 0.74)],
	"beans": ["bean_stand", Vector2(1.3, 1.2)], "cabbages": ["cabbage_stand", Vector2(1.86, 0.42)],
}
const STAND_WIDE := 1.2
const AFAR_WIDE := 3.6
const WHITE := Color(1, 1, 1, 0)


func _init() -> void:
	var owned := {}
	for id in CROPS:
		owned[id] = DETAILS.map(func(detail: String) -> String: return OUT % (id + detail))
	var manifest: RefCounted = AssetManifest.open()
	var build: Variant = manifest.select("generate_crops.gd", owned, OS.get_cmdline_user_args())
	if build == null:
		quit(1)
		return
	var written: Array = []
	for id: String in build:
		var counts := PackedInt32Array()
		for detail in DETAILS.size():
			var mesh := make(id, detail)
			mesh.surface_set_material(0, load(MATERIAL))
			if ResourceSaver.save(mesh, owned[id][detail], ResourceSaver.FLAG_COMPRESS) != OK:
				printerr("generate_crops.gd: could not write %s" % owned[id][detail])
				quit(1)
				return
			counts.append(mesh.surface_get_array_index_len(0) / 3)
			written.append(owned[id][detail])
		print("generate_crops.gd: wrote %s, %s triangles, %s m" % [id, counts, make(id, 0).get_aabb().size])
	manifest.record(written, "res://tools/generate_crops.gd")
	quit()


## The mesh of the crop [param id], in one of the [constant DETAILS].
static func make(id: String, detail: int) -> ArrayMesh:
	var plant := Plants.Plant.new()
	plant.cells = CELLS
	plant.far = detail > 0
	plant.rng.seed = hash(id)
	plant.fine.seed = hash(id)
	if detail >= 2:
		_stand(plant, STANDS[id][0], STANDS[id][1], STAND_WIDE if detail == 2 else AFAR_WIDE, detail == 3)
		return plant.mesh()
	match id:
		"wheat": _grain(plant, "wheat_ear", Vector2(0.026, 0.108), Vector2(0.78, 0.94), 0.12)
		"barley": _grain(plant, "barley_ear", Vector2(0.078, 0.2), Vector2(0.6, 0.76), 0.55)
		"flax": _flax(plant)
		"beans": _bean(plant)
		"cabbages": _cabbage(plant)
	return plant.mesh()


## A card that stands at [param foot], along [param way], as [param size] says; its normals are more or less up, as the light falls on the whole field.
static func _card(plant: Plants.Plant, foot: Vector3, way: Vector3, up: Vector3, size: Vector2, cell: String, moves: Vector2, light: Vector2, tint := WHITE, u := Vector2(0, 1)) -> void:
	var first := plant._vertices.size()
	for row in 2:
		for side in 2:
			var at := foot + way * (side - 0.5) * size.x + up * size.y * row
			var normal := Vector3.UP * 0.8 + Vector3(at.x, 0, at.z).normalized() * 0.35 + way.cross(Vector3.UP) * 0.2
			var much := lerpf(light.x, light.y, row)
			plant._add(at, normal, cell, Vector2(lerpf(u.x, u.y, side), row), lerpf(moves.x, moves.y, row), Color(tint.r * much, tint.g * much, tint.b * much, tint.a))
	plant._indices.append_array([first, first + 2, first + 1, first + 1, first + 2, first + 3])


## A tuft of stalks, each with an ear that nods by [param nods] radians, and dry leaves.
static func _grain(plant: Plants.Plant, ear: String, size: Vector2, tall: Vector2, nods: float) -> void:
	var rng := plant.rng
	var count := 9
	for i in count:
		plant.part = (i + 0.5) / count * 0.8
		var turn := i * 2.39996 + rng.randf_range(-0.5, 0.5)
		var out_ := Vector3(cos(turn), 0, sin(turn))
		var foot := out_ * 0.125 * sqrt((i + 0.4) / count)
		var high := rng.randf_range(tall.x, tall.y)
		var leans := rng.randf_range(0.03, 0.13)
		var path := PackedVector3Array([foot])
		var steps := 1 if plant.far else 3
		for step in steps:
			var t := (step + 1.0) / steps
			path.append(foot + Vector3.UP * high * t + out_ * leans * t * t)
		var light := rng.randf_range(0.88, 1.1)
		var tint := Color(light, light, light * 0.98, 0)
		var across := Vector3(-out_.z, 0, out_.x).rotated(Vector3.UP, rng.randf_range(-0.9, 0.9))
		# The stalk, a band that is wide enough to be seen.
		var first := plant._vertices.size()
		for k in path.size():
			var t := float(k) / (path.size() - 1)
			var dark := lerpf(0.4, 1.0, smoothstep(0.1, 0.8, t))
			for side in 2:
				var at := path[k] + across * (side - 0.5) * (0.0085 if plant.far else 0.0062) * (1.2 - 0.4 * t)
				plant._add(at, Vector3.UP * 0.6 + out_ * 0.6, "straw", Vector2(side, t), t * t, Color(tint.r * dark, tint.g * dark, tint.b * dark, 0))
		for k in path.size() - 1:
			var a := first + k * 2
			plant._indices.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])
		var nod := nods * rng.randf_range(0.5, 1.6)
		var way := (Vector3.UP * cos(nod) + out_ * sin(nod)).normalized()
		_card(plant, path[-1], across, way, size, ear, Vector2(1, 1.15), Vector2(0.95, 1.05), tint)
		if not plant.far:
			_card(plant, path[-1], across.cross(way), way, size, ear, Vector2(1, 1.15), Vector2(0.9, 1.0), tint)
			for leaf in 2:
				var t := rng.randf_range(0.25, 0.75)
				var to := out_.rotated(Vector3.UP, rng.randf_range(-1.8, 1.8))
				var at := foot + Vector3.UP * high * t + out_ * leans * t * t
				var long := rng.randf_range(0.13, 0.22)
				var bent := PackedVector3Array([at, at + (to * 0.55 + Vector3.UP * 0.5) * long, at + (to * 1.0 + Vector3.UP * 0.1) * long])
				var before := plant._vertices.size()
				plant.strip(bent, func(_s: float) -> float: return 0.006, "straw_leaf", 0.0, tint * 0.9, 0.0)
				for k in range(before, plant._vertices.size()):
					plant._moves[k].x = t * t + 0.1
					plant._colors[k].a = 0.0


## A tuft of thin stalks with small leaves, and a blue flower on most.
static func _flax(plant: Plants.Plant) -> void:
	var rng := plant.rng
	var count := 9
	for i in count:
		plant.part = (i + 0.5) / count * 0.8
		var turn := i * 2.39996
		var out_ := Vector3(cos(turn), 0, sin(turn))
		var foot := out_ * 0.1 * sqrt((i + 0.4) / count)
		var high := rng.randf_range(0.5, 0.65)
		var top := foot + Vector3.UP * high + out_ * rng.randf_range(0.02, 0.08)
		var across := Vector3(-out_.z, 0, out_.x)
		# The stalk with its leaves is one band, for they lie along it.
		_card(plant, foot, across, (top - foot) / high, Vector2(0.007, high), "stalk", Vector2(0, 0.9), Vector2(0.45, 1.05))
		for leaf in 3 if plant.far else 7:
			var t := lerpf(0.2, 0.95, (leaf + rng.randf()) / (3.0 if plant.far else 7.0))
			var to := out_.rotated(Vector3.UP, leaf * 2.4)
			var at := foot.lerp(top, t)
			_card(plant, at, Vector3(-to.z, 0, to.x), (to * 0.6 + Vector3.UP * 0.8), Vector2(0.011, 0.05) * (1.6 if plant.far else 1.0), "green_leaf", Vector2(t * t, t * t) * 0.9, Vector2(0.5 + 0.5 * t, 0.6 + 0.5 * t))
		if i % 5 != 3:
			var foot_ := Color(0.42, 0.45, 0.85, 1)
			var rim := Color(0.13, 0.2, 0.72, 1)
			if plant.far:
				_card(plant, top + Vector3(0, 0.004, 0), across, out_, Vector2(0.034, 0.03), "petal", Vector2(0.9, 0.9), Vector2(1, 1), Color(0.2, 0.28, 0.75, 1))
			else:
				plant.flower(top, (Vector3.UP + out_ * rng.randf_range(0.1, 0.6)).normalized(), 0.015, 5, foot_, rim, 0.9, 0.3)


## A stout stalk with leaves in pairs, and white flowers in their axils.
static func _bean(plant: Plants.Plant) -> void:
	var rng := plant.rng
	for stalk in 2:
		plant.part = 0.3 * stalk
		var turned := stalk * PI + 0.4
		var foot := Vector3(cos(turned), 0, sin(turned)) * 0.07
		var high := rng.randf_range(0.86, 1.05)
		var top := foot * rng.randf_range(1.6, 2.4) + Vector3.UP * high
		plant.tube(PackedVector3Array([foot, foot.lerp(top, 0.5), top]), Vector2(0.007, 0.004), Color(0.85, 0.95, 0.85, 0))
		var levels := 6 if plant.far else 11
		for level in levels:
			var t := lerpf(0.1, 1.0, float(level) / (levels - 1))
			var at := foot.lerp(top, t)
			for side in 2:
				var turn := level * 1.35 + side * PI + rng.randf_range(-0.3, 0.3)
				var out_ := Vector3(cos(turn), 0, sin(turn))
				var size := lerpf(0.13, 0.075, t) * rng.randf_range(0.9, 1.15) * (1.35 if plant.far else 1.0)
				var way := (out_ * 0.9 + Vector3.UP * lerpf(0.35, 0.8, t)).normalized()
				var light := lerpf(0.42, 1.08, smoothstep(0.0, 0.85, t))
				_card(plant, at + out_ * 0.015, Vector3(-out_.z, 0, out_.x), way, Vector2(size * 0.95, size), "bean_leaf", Vector2(t * t, t * t) * 0.8, Vector2(light * 0.85, light))
				if not plant.far:
					_card(plant, at + out_ * 0.02 + Vector3.DOWN * 0.03, Vector3(-out_.z, 0, out_.x), (out_ + Vector3.UP * 0.1).normalized(), Vector2(size * 0.9, size), "bean_leaf", Vector2(t * t, t * t) * 0.8, Vector2(light * 0.7, light * 0.9))
			if t > 0.3 and t < 0.9 and level % 2 == 0:
				var turn := level * 1.35 + 0.8
				var out_ := Vector3(cos(turn), 0, sin(turn))
				_card(plant, at + out_ * 0.03, Vector3(-out_.z, 0, out_.x), (Vector3.UP + out_ * 0.4).normalized(), Vector2(0.05, 0.05), "bean_flower", Vector2(t * t, t * t) * 0.8, Vector2(1, 1))


## A head, with loose leaves round it.
static func _cabbage(plant: Plants.Plant) -> void:
	var rng := plant.rng
	var rings := [[5, 0.25, 0.12, 0.62], [4, 0.2, 0.7, 0.9]] if plant.far else [[7, 0.29, 0.1, 0.55], [6, 0.24, 0.55, 0.8], [5, 0.19, 1.0, 1.0]]
	for ring: Array in rings:
		for i in int(ring[0]):
			var turn: float = TAU * (i + 0.5 * rings.find(ring)) / ring[0] + rng.randf_range(-0.2, 0.2)
			var out_ := Vector3(cos(turn), 0, sin(turn))
			var side := Vector3(-out_.z, 0, out_.x)
			var long: float = ring[1] * rng.randf_range(0.88, 1.12)
			var first := plant._vertices.size()
			var at := out_ * 0.03 + Vector3.UP * (0.05 + 0.03 * rings.find(ring))
			var steps := 2 if plant.far else 4
			var cell := "cabbage_a" if i % 2 == 0 else "cabbage_b"
			for step in steps + 1:
				var t := float(step) / steps
				# The outer ones lie down at their ends, and the inner ones close over the head.
				var pitch: float = ring[2] + (0.55 - 1.1 * t if ring[2] < 0.5 else 0.25 + 1.1 * t)
				if step > 0:
					at += (out_ * cos(pitch) + Vector3.UP * sin(pitch)) * long / steps
				var wide: float = long * 0.5 * [0.4, 0.95, 1.0][clampi(roundi(t * 2.0), 0, 2)]
				for k in 3:
					var u := k - 1.0
					var light: float = ring[3] * lerpf(0.55, 1.05, t)
					plant._add(at + side * u * wide + Vector3.UP * absf(u) * wide * 0.32 - out_ * absf(u) * wide * 0.18, Vector3.UP * 0.8 + out_ * 0.5 - side * u * 0.3, cell, Vector2(0.5 + 0.5 * u, t), 0.12 * t, Color(light, light, light, 0))
			for step in steps:
				for k in 2:
					var a := first + step * 3 + k
					plant._indices.append_array([a, a + 3, a + 1, a + 1, a + 3, a + 4])
	# The head itself.
	var first := plant._vertices.size()
	var round_ := 6 if plant.far else 9
	for row in 4:
		var t := row / 3.0
		for k in round_ + 1:
			var turn := TAU * k / round_
			var normal := Vector3(cos(turn) * cos(t * PI / 2), sin(t * PI / 2), sin(turn) * cos(t * PI / 2))
			plant._add(Vector3(0, 0.12, 0) + normal * Vector3(0.105, 0.1, 0.105), normal, "cabbage_a", Vector2(0.2 + 0.6 * float(k) / round_, 0.35 + 0.5 * t), 0.04, Color(1.15, 1.2, 1.05, 0) * lerpf(0.75, 1.0, t))
	for row in 3:
		for k in round_:
			var a := first + row * (round_ + 1) + k
			plant._indices.append_array([a, a + 1, a + round_ + 1, a + 1, a + round_ + 2, a + round_ + 1])


## A piece of the field of [param wide] metres: cards that cross each other in all ways, so that it is closed from every side. A large one, for far away, has a cover too.
static func _stand(plant: Plants.Plant, cell: String, size: Vector2, wide: float, afar: bool) -> void:
	var rng := plant.rng
	var rows := 3 if afar else 2
	for way_ in 2 if afar else 3:
		var turn := PI * way_ / (2.0 if afar else 3.0) + 0.2
		var way := Vector3(cos(turn), 0, sin(turn))
		var aside := Vector3(-way.z, 0, way.x)
		for row in rows:
			var off := ((row + 0.5) / rows - 0.5) * wide * 0.9
			var pieces := 3 if afar else 1
			for piece in pieces:
				var middle := aside * (off + rng.randf_range(-0.08, 0.08)) + way * ((piece + 0.5) / pieces - 0.5) * wide
				var light := rng.randf_range(0.9, 1.06)
				var turned := Vector2(1, 0) if rng.randf() < 0.5 else Vector2(0, 1)
				_card(plant, middle, way, Vector3.UP, Vector2(wide / pieces * 1.12, size.y * rng.randf_range(0.93, 1.05)), cell, Vector2(0, 0.8), Vector2(0.62, 1.04) * light, WHITE, turned)
