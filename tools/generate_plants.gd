extends SceneTree
## Builds the small plants of the woods (#409; docs/design/trees-and-foliage.md, "The undergrowth"), which PlantField draws:
## for each of [constant PLANTS] a mesh for near by, res://assets/plants/<id>.res, and a lighter one for farther away,
## <id>_far.res. Bushes and young trees are species of tools/generate_trees.gd.
##
## A plant is as large as a full-grown one, in metres, with its foot at the origin. Its leaves and stalks are strips, and its
## bells tubes, with what they show from the one texture of tools/generate_plant_textures.py. For the shader (scenes/world/plant.gdshader)
## a vertex has, beside its place, normal and UV:
##
## - COLOR: what its texture is multiplied with (linear), darker at the foot of the plant; alpha 1 on what flowers, whose
##   colour differs from plant to plant;
## - UV2: how much the wind and feet move it, 0 at the root to 1 at the tip; and the chance of the frond or stalk that it is on,
##   by which a plant has more or fewer of them.
##
## Each is an asset of its own (tools/asset_manifest.json), with the rules for --only, --all and --force of
## tools/asset_manifest.gd. Run from the repo root:
##
##     godot --headless -s tools/generate_plants.gd -- --only fern

const AssetManifest := preload("res://tools/asset_manifest.gd")
const OUT := "res://assets/plants/%s.res"
const MATERIAL := "res://assets/plants/plants.tres"
const PLANTS: Array[String] = ["fern", "fern_young", "nettle", "bluebell", "primrose", "foxglove", "ladys_lantern", "duskbell", "daisy", "yarrow", "bluewick", "lavender",
	"poppy", "cornflower", "buttercup", "clover", "lupin", "thistle", "aster", "crocus", "tansy", "scabious", "thrift",
	"pennybright", "foamcup", "sunthread", "starmallow_damp", "blue_flag", "snowbell", "ling"]
## Where what is on the texture lies: x, y, width and height, in pixels of its 2048. As in tools/generate_plant_textures.py.
const CELLS := {
	"fern_a": Rect2(0, 0, 448, 1408), "fern_b": Rect2(448, 0, 448, 1408), "fern_c": Rect2(896, 0, 448, 1408),
	"nettle_a": Rect2(1344, 0, 352, 384), "nettle_b": Rect2(1696, 0, 352, 384),
	"foxglove_a": Rect2(1344, 384, 352, 640), "foxglove_b": Rect2(1696, 384, 352, 640),
	"primrose_a": Rect2(1344, 1024, 352, 384), "primrose_b": Rect2(1696, 1024, 352, 384),
	"strap": Rect2(0, 1408, 128, 640), "stalk": Rect2(128, 1408, 64, 640), "petal": Rect2(256, 1408, 256, 256), "bell": Rect2(512, 1408, 256, 256),
}
const SIDE := 2048.0
const GREEN := Color(1, 1, 1, 0)


func _init() -> void:
	var owned := {}
	for id in PLANTS:
		owned[id] = [OUT % id, OUT % (id + "_far")]
	var manifest: RefCounted = AssetManifest.open()
	var build: Variant = manifest.select("generate_plants.gd", owned, OS.get_cmdline_user_args())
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
				printerr("generate_plants.gd: could not write %s" % owned[id][far])
				quit(1)
				return
			counts.append(mesh.surface_get_array_index_len(0) / 3)
			written.append(owned[id][far])
		print("generate_plants.gd: wrote %s, %d and %d triangles, %s m" % [id, counts[0], counts[1], make(id, false).get_aabb().size])
	manifest.record(written, "res://tools/generate_plants.gd")
	quit()


## The mesh of the plant [param id], or its lighter one.
static func make(id: String, far: bool) -> ArrayMesh:
	var plant := Plant.new()
	plant.far = far
	plant.rng.seed = hash(id)
	plant.fine.seed = hash(id)
	match id:
		"fern": _fern(plant, 12, ["fern_a", "fern_b"], Vector2(0.72, 1.0), Vector2(62, 82), 1.75)
		"fern_young": _fern(plant, 7, ["fern_c", "fern_a"], Vector2(0.45, 0.7), Vector2(66, 84), 1.35)
		"nettle": _nettle(plant)
		"bluebell": _bluebell(plant)
		"primrose": _primrose(plant)
		"foxglove": _foxglove(plant)
		"ladys_lantern": _ladys_lantern(plant)
		"duskbell": _duskbell(plant)
		"daisy": _daisy(plant)
		"yarrow": _yarrow(plant)
		"bluewick": _bluewick(plant)
		"lavender": _lavender(plant)
		"poppy": _poppy(plant)
		"cornflower": _cornflower(plant)
		"buttercup": _buttercup(plant)
		"clover": _clover(plant)
		"lupin": _lupin(plant)
		"thistle": _thistle(plant)
		"aster": _aster(plant)
		"crocus": _crocus(plant)
		"tansy": _tansy(plant)
		"scabious": _scabious(plant)
		"thrift": _thrift(plant)
		"pennybright": _pennybright(plant)
		"foamcup": _foamcup(plant)
		"sunthread": _sunthread(plant)
		"starmallow_damp": _starmallow(plant)
		"blue_flag": _blue_flag(plant)
		"snowbell": _snowbell(plant)
		"ling": _ling(plant)
	return plant.mesh()


## Fronds all round, that rise from one crown and bend over under their own weight. The outer ones lie lowest.
static func _fern(plant: Plant, fronds: int, cells: Array, long: Vector2, rises: Vector2, bends: float) -> void:
	var rng := plant.rng
	for i in fronds:
		var outer := float(i % 3) / 2.0
		plant.part = (i + 0.5) / fronds
		var way := Vector2.from_angle(i * 2.39996 + rng.randf_range(-0.25, 0.25))
		var length := rng.randf_range(long.x, long.y) * lerpf(1.0, 0.86, 1.0 - outer)
		var angle := deg_to_rad(lerpf(rises.y, rises.x, outer) + rng.randf_range(-5, 5))
		var steps := 4 if plant.far else 8
		var path := PackedVector3Array([Vector3(way.x, 0, way.y) * 0.03])
		var twist := rng.randf_range(-0.5, 0.5)
		for step in steps:
			var t := (step + 0.5) / steps
			var pitch := angle - bends * lerpf(0.75, 1.0, outer) * pow(t, 1.5)
			var turned := way.rotated(twist * t * t)
			path.append(path[-1] + (Vector3(turned.x, 0, turned.y) * cos(pitch) + Vector3.UP * sin(pitch)) * length / steps)
		plant.strip(path, func(_t: float) -> float: return 0.159 * length, cells[i % cells.size()], 0.0 if plant.far else 0.32, GREEN, 0.7)


static func _nettle(plant: Plant) -> void:
	var rng := plant.rng
	for i in 5:
		plant.part = (i + 0.5) / 5
		var way := Vector2.from_angle(i * 2.39996)
		var foot := Vector3(way.x, 0, way.y) * 0.1 * sqrt(i)
		var high := rng.randf_range(0.62, 1.0)
		var top := foot + Vector3(way.x * 0.12, high, way.y * 0.12) + Vector3(rng.randf_range(-0.06, 0.06), 0, rng.randf_range(-0.06, 0.06))
		var path := PackedVector3Array([foot, foot.lerp(top, 0.5) - Vector3(way.x, 0, way.y) * 0.02, top])
		plant.tube(path, Vector2(0.0045, 0.0025), Color(1.1, 0.8, 0.8, 0))
		var nodes := 5 if plant.far else 8
		for node in nodes:
			var t := lerpf(0.22, 1.0, float(node) / (nodes - 1))
			var at := _along(path, t)
			var size := lerpf(0.16, 0.06, pow(t, 1.6)) * plant.fine.randf_range(0.85, 1.15) * (1.25 if plant.far else 1.0)
			for side in 2:
				var turn := node * PI / 2.0 + side * PI + i + plant.fine.randf_range(-0.3, 0.3)
				var out_ := Vector3(cos(turn), 0, sin(turn))
				var droops := lerpf(0.1, -0.9, t) if node == nodes - 1 else plant.fine.randf_range(0.15, 0.75)
				plant.leaf(at + out_ * size * 0.25, (out_ - Vector3.UP * droops).normalized(), size, size * 0.92, "nettle_a" if side == 0 else "nettle_b", 0.35, 0.5, t * 0.8)


static func _bluebell(plant: Plant) -> void:
	var rng := plant.rng
	_straps(plant, 15, Vector2(0.24, 0.4), 0.011, GREEN)
	for i in 7:
		plant.part = (i + 0.5) / 7
		var way := Vector2.from_angle(i * 2.39996 + 0.6)
		var foot := Vector3(way.x, 0, way.y) * 0.065 * sqrt(i)
		var out_ := Vector3(way.x, 0, way.y).rotated(Vector3.UP, rng.randf_range(-0.6, 0.6))
		var high := rng.randf_range(0.26, 0.4)
		# Its tip nods to one side, where all its bells hang.
		var path := PackedVector3Array([foot, foot + Vector3.UP * high * 0.55 + out_ * 0.02, foot + Vector3.UP * high * 0.9 + out_ * 0.06, foot + Vector3.UP * high + out_ * 0.12,
				foot + Vector3.UP * high * 0.95 + out_ * 0.165])
		plant.tube(path if not plant.far else PackedVector3Array([path[0], path[2], path[4]]), Vector2(0.0028, 0.0014), Color(0.9, 0.8, 0.9, 0))
		var bells := 4 if plant.far else 8
		for k in bells:
			var t := lerpf(0.52, 1.0, float(k) / (bells - 1))
			var at := _along(path, t)
			var sway := out_.rotated(Vector3.UP, plant.fine.randf_range(-0.9, 0.9))
			var hangs := (Vector3.DOWN * 0.9 + sway * plant.fine.randf_range(0.3, 0.6)).normalized()
			var size := lerpf(0.031, 0.02, float(k) / bells) * (1.55 if plant.far else 1.0)
			plant.bell(at + sway * 0.012, hangs, size, [0.16, 0.27, 0.26, 0.47], Color(0.115, 0.105, 0.52, 1), Color(0.27, 0.27, 0.86, 1), 5, 0.7 + 0.3 * t)


static func _primrose(plant: Plant) -> void:
	var rng := plant.rng
	for i in 9:
		plant.part = (i + 0.5) / 18.0
		var turn := i * 2.39996
		var out_ := Vector3(cos(turn), rng.randf_range(0.3, 0.7), sin(turn)).normalized()
		plant.leaf(Vector3.ZERO, out_, rng.randf_range(0.11, 0.165), 0.06, "primrose_a" if i % 2 == 0 else "primrose_b", 0.3, 1.1, 0.4)
	var flowers := 7 if plant.far else 10
	for i in flowers:
		plant.part = (i + 0.5) / flowers
		var turn := i * 2.39996 + 1.0
		var out_ := Vector3(cos(turn), 0, sin(turn))
		var at := out_ * rng.randf_range(0.02, 0.085) + Vector3.UP * rng.randf_range(0.085, 0.14)
		plant.tube(PackedVector3Array([out_ * 0.01, at]), Vector2(0.0018, 0.0014), Color(1.2, 1.1, 1.0, 0))
		plant.flower(at, (Vector3.UP + out_ * rng.randf_range(0.2, 0.9)).normalized(), 0.0185 * (1.3 if plant.far else 1.0), 5, Color(0.9, 0.42, 0.04, 1), Color(0.95, 0.86, 0.3, 1), turn)


static func _foxglove(plant: Plant) -> void:
	var rng := plant.rng
	for i in 9:
		plant.part = 0.1
		var turn := i * 2.39996
		var out_ := Vector3(cos(turn), rng.randf_range(0.25, 0.8), sin(turn)).normalized()
		plant.leaf(Vector3.ZERO, out_, rng.randf_range(0.2, 0.32), 0.1, "foxglove_a" if i % 2 == 0 else "foxglove_b", 0.25, 0.9, 0.3)
	for i in 2:
		plant.part = 0.2 + 0.6 * i
		var high := 1.42 if i == 0 else 1.0
		var foot := Vector3(0.09, 0, 0.05) * i
		var lean := Vector3(rng.randf_range(-0.06, 0.06), 0, rng.randf_range(-0.06, 0.06))
		var path := PackedVector3Array([foot, foot + Vector3.UP * high * 0.4 + lean * 0.3, foot + Vector3.UP * high * 0.8 + lean, foot + Vector3.UP * high + lean * 2.4])
		plant.tube(path, Vector2(0.0085, 0.0022), Color(1.0, 0.85, 0.85, 0))
		var leaves := 4 if plant.far else 7
		for k in leaves:
			var t := lerpf(0.08, 0.36, float(k) / leaves)
			var turn := k * 2.39996 + i
			var size := lerpf(0.2, 0.08, float(k) / leaves)
			plant.leaf(_along(path, t), Vector3(cos(turn), 0.6, sin(turn)).normalized(), size, size * 0.34, "foxglove_a", 0.3, 1.0, t)
		var bells := (17 if i == 0 else 12) if plant.far else (38 if i == 0 else 26)
		for k in bells:
			var up := float(k) / bells
			var t := lerpf(0.4, 0.985, pow(up, 0.85))
			# Most on the side of the light.
			var turn := fmod(k * 2.39996, TAU) - PI
			turn = turn * 0.72 + i * 0.7
			var out_ := Vector3(cos(turn), 0, sin(turn))
			var size := lerpf(0.054, 0.017, pow(up, 1.35)) * plant.fine.randf_range(0.92, 1.08) * (1.35 if plant.far else 1.0)
			var opens := 1.0 - smoothstep(0.72, 0.9, up)
			var hangs := (out_ * lerpf(0.9, 0.62, up) + Vector3.DOWN * lerpf(0.72, 0.3, up)).normalized()
			var dark := Color(0.55, 0.085, 0.32, 1).lerp(Color(0.32, 0.36, 0.14, 1), 1.0 - opens)
			var light := Color(0.86, 0.32, 0.62, 1).lerp(Color(0.5, 0.52, 0.24, 1), 1.0 - opens)
			plant.bell(_along(path, t) + out_ * 0.006, hangs, size, [0.13, 0.25, 0.3, 0.42 if opens > 0.5 else 0.12], dark, light, 6, t, true)


## Hanging orange bells, puffed up like paper lanterns, on arching stalks with leaves by turns.
static func _ladys_lantern(plant: Plant) -> void:
	var rng := plant.rng
	for i in 5:
		plant.part = (i + 0.5) / 5
		var turn := i * 2.39996
		var out_ := Vector3(cos(turn), 0, sin(turn))
		var high := rng.randf_range(0.42, 0.66)
		var foot := out_ * 0.03 * i
		var path := PackedVector3Array([foot, foot + Vector3.UP * high * 0.6 + out_ * 0.05, foot + Vector3.UP * high * 0.95 + out_ * 0.17, foot + Vector3.UP * high + out_ * 0.32,
				foot + Vector3.UP * high * 0.9 + out_ * 0.45])
		plant.tube(path, Vector2(0.0042, 0.0018), Color(1.1, 0.8, 0.6, 0))
		var leaves := 6 if plant.far else 10
		for k in leaves:
			var t := lerpf(0.15, 0.98, float(k) / (leaves - 1))
			var side := out_.cross(Vector3.UP) * (1.0 if k % 2 == 0 else -1.0)
			var size := lerpf(0.13, 0.07, t) * (1.2 if plant.far else 1.0)
			plant.leaf(_along(path, t), (side + out_ * 0.5 + Vector3.UP * 0.45).normalized(), size, size * 0.42, "foxglove_a" if k % 2 == 0 else "foxglove_b", 0.25, 0.8, t, Color(0.95, 1.1, 0.7, 0))
		var bells := 4 if plant.far else 5
		for k in bells:
			var t := lerpf(0.55, 1.0, float(k) / (bells - 1))
			var at := _along(path, t)
			var hook := at + Vector3.DOWN * 0.028 + out_ * 0.012
			plant.tube(PackedVector3Array([at, hook]), Vector2(0.0014, 0.0011), Color(1.3, 0.8, 0.5, 0))
			var size := plant.fine.randf_range(0.04, 0.052) * (1.2 if plant.far else 1.0)
			plant.bell(hook, (Vector3.DOWN + out_ * plant.fine.randf_range(-0.12, 0.2)).normalized(), size, [0.2, 0.52, 0.5, 0.34], Color(0.8, 0.16, 0.012, 1), Color(1.0, 0.46, 0.05, 1), 6, 0.7 + 0.3 * t)


## Large, dark bells with a pale rim, one or two on each stalk.
static func _duskbell(plant: Plant) -> void:
	var rng := plant.rng
	_straps(plant, 8, Vector2(0.18, 0.3), 0.011, Color(0.75, 0.95, 1.5, 0))
	for i in 6:
		plant.part = (i + 0.5) / 6
		var turn := i * 2.39996 + 0.4
		var out_ := Vector3(cos(turn), 0, sin(turn))
		var foot := out_ * 0.05 * sqrt(i)
		var high := rng.randf_range(0.3, 0.48)
		var path := PackedVector3Array([foot, foot + Vector3.UP * high * 0.6 + out_ * 0.01, foot + Vector3.UP * high + out_ * 0.045, foot + Vector3.UP * high * 0.97 + out_ * 0.085])
		plant.tube(path, Vector2(0.0032, 0.002), Color(0.8, 0.55, 0.9, 0))
		var size := rng.randf_range(0.052, 0.066) * (1.1 if plant.far else 1.0)
		plant.bell(path[3], (Vector3.DOWN + out_ * rng.randf_range(0.1, 0.45)).normalized(), size, [0.2, 0.42, 0.42, 0.62], Color(0.1, 0.018, 0.2, 1), Color(0.5, 0.2, 0.72, 1), 6, 1.0)
		if i % 2 == 0:
			var at := _along(path, 0.72)
			plant.bell(at + out_ * 0.012, (Vector3.DOWN * 0.8 + out_.rotated(Vector3.UP, 2.0)).normalized(), size * 0.75, [0.2, 0.42, 0.4, 0.5], Color(0.1, 0.018, 0.2, 1), Color(0.46, 0.18, 0.68, 1), 6, 0.8)


## White flowers with a yellow heart (#413), each on its stalk over low leaves, in a tuft.
static func _daisy(plant: Plant) -> void:
	var rng := plant.rng
	for i in 8:
		plant.part = (i + 0.5) / 16.0
		var out_ := Vector3(cos(i * 2.39996), rng.randf_range(0.2, 0.6), sin(i * 2.39996)).normalized()
		plant.leaf(out_ * 0.02 * i * Vector3(1, 0, 1), out_, rng.randf_range(0.08, 0.13), 0.035, "foxglove_a" if i % 2 == 0 else "foxglove_b", 0.3, 0.9, 0.3)
	for i in 9:
		plant.part = (i + 0.5) / 9
		var out_ := Vector3(cos(i * 2.39996 + 0.8), 0, sin(i * 2.39996 + 0.8))
		var foot := out_ * 0.06 * sqrt(i)
		var at := foot + out_ * rng.randf_range(0.02, 0.07) + Vector3.UP * rng.randf_range(0.2, 0.36)
		plant.tube(PackedVector3Array([foot, foot.lerp(at, 0.55) - out_ * 0.012, at]), Vector2(0.0024, 0.0018), Color(0.95, 1.0, 0.7, 0))
		var way := (Vector3.UP + out_ * rng.randf_range(0.1, 0.8)).normalized()
		var reach := rng.randf_range(0.025, 0.032) * (1.3 if plant.far else 1.0)
		plant.flower(at, way, reach, 5 if plant.far else 9, Color(0.85, 0.8, 0.62, 1), Color(0.95, 0.94, 0.9, 1), i)
		plant.bell(at + way * reach * 0.42, -way, reach * 0.3, [0.5, 1.15, 1.35, 1.2], Color(0.95, 0.55, 0.03, 1), Color(0.75, 0.36, 0.02, 1), 5, 0.7)


## Flat heads of many small, golden flowers on stiff stalks.
static func _yarrow(plant: Plant) -> void:
	var rng := plant.rng
	for i in 9:
		plant.part = (i + 0.5) / 18.0
		var out_ := Vector3(cos(i * 2.39996), rng.randf_range(0.5, 1.2), sin(i * 2.39996)).normalized()
		plant.leaf(Vector3.ZERO, out_, rng.randf_range(0.14, 0.24), 0.06, "foxglove_b", 0.4, 0.9, 0.35, Color(0.8, 0.95, 0.85, 0))
	for i in 5:
		plant.part = (i + 0.5) / 5
		var out_ := Vector3(cos(i * 2.39996 + 0.5), 0, sin(i * 2.39996 + 0.5))
		var foot := out_ * 0.05 * sqrt(i)
		var top := foot + out_ * rng.randf_range(0.03, 0.12) + Vector3.UP * rng.randf_range(0.42, 0.66)
		var path := PackedVector3Array([foot, foot.lerp(top, 0.5) - out_ * 0.02, top])
		plant.tube(path, Vector2(0.0042, 0.003), Color(0.95, 0.95, 0.75, 0))
		for k in 2 if plant.far else 4:
			var side := Vector3(cos(k * 2.4 + i), 0.7, sin(k * 2.4 + i)).normalized()
			plant.leaf(_along(path, 0.2 + 0.16 * k), side, 0.09 - 0.012 * k, 0.03, "foxglove_a", 0.3, 0.7, 0.4, Color(0.8, 0.95, 0.85, 0))
		var wide := rng.randf_range(0.055, 0.08)
		var heads := 5 if plant.far else 13
		for k in heads:
			var away := wide * sqrt((k + 0.3) / heads)
			var aside := Vector3(cos(k * 2.39996), 0, sin(k * 2.39996))
			var at := top + aside * away + Vector3.UP * (0.03 - 1.8 * away * away)
			if not plant.far and k % 2 == 0:
				plant.tube(PackedVector3Array([top - Vector3.UP * 0.035, at]), Vector2(0.0016, 0.001), Color(0.95, 0.95, 0.75, 0))
			plant.flower(at, (Vector3.UP + aside * away * 4.0).normalized(), wide * (0.52 if plant.far else 0.3), 4 if plant.far else 5, Color(0.6, 0.34, 0.03, 1),
					Color(0.95, 0.66, 0.12, 1), k)


## Upright, blue spikes like candles, lighter at the tip, where they still are in bud.
static func _bluewick(plant: Plant) -> void:
	var rng := plant.rng
	_straps(plant, 11, Vector2(0.2, 0.36), 0.013, Color(0.85, 1.0, 1.1, 0))
	for i in 5:
		plant.part = (i + 0.5) / 5
		var out_ := Vector3(cos(i * 2.39996 + 1.1), 0, sin(i * 2.39996 + 1.1))
		var foot := out_ * 0.055 * sqrt(i)
		var top := foot + out_ * rng.randf_range(0.0, 0.05) + Vector3.UP * rng.randf_range(0.5, 0.8)
		var path := PackedVector3Array([foot, foot.lerp(top, 0.5), top])
		plant.tube(path, Vector2(0.0045, 0.0025), Color(0.8, 0.95, 0.9, 0))
		var rows := 9 if plant.far else 22
		for k in rows:
			var up := float(k) / (rows - 1)
			var side := Vector3(cos(k * 2.39996), 0, sin(k * 2.39996))
			var size := lerpf(0.034, 0.012, pow(up, 1.6)) * (1.6 if plant.far else 1.0)
			var way := (side + Vector3.UP * lerpf(0.35, 1.5, up)).normalized()
			plant.bell(_along(path, lerpf(0.46, 1.0, up)), way, size, [0.24, 0.42, 0.4, 0.62], Color(0.03, 0.09, 0.5, 1).lerp(Color(0.3, 0.55, 0.8, 1), up * up),
					Color(0.12, 0.3, 0.95, 1).lerp(Color(0.6, 0.85, 1.0, 1), up * up), 5, 0.5 + 0.5 * up)


## A low, grey bush with a spike of purple on each of its many stalks.
static func _lavender(plant: Plant) -> void:
	var rng := plant.rng
	_straps(plant, 20, Vector2(0.18, 0.3), 0.008, Color(1.05, 1.15, 1.35, 0))
	for i in 15:
		plant.part = (i + 0.5) / 15
		var out_ := Vector3(cos(i * 2.39996), 0, sin(i * 2.39996))
		var away := sqrt(i / 15.0)
		var foot := out_ * 0.07 * away
		var top := foot + out_ * 0.24 * away + Vector3.UP * rng.randf_range(0.4, 0.54) * lerpf(1.0, 0.82, away)
		var path := PackedVector3Array([foot, foot.lerp(top, 0.5) + Vector3.UP * 0.03 * away, top])
		plant.tube(path if not plant.far else PackedVector3Array([foot, top]), Vector2(0.0022, 0.0016), Color(0.95, 1.05, 1.05, 0))
		var rows := 3 if plant.far else 7
		for k in rows:
			var up := float(k) / (rows - 1)
			var side := Vector3(cos(k * 2.4 + i), 0, sin(k * 2.4 + i))
			plant.bell(_along(path, lerpf(0.78, 1.0, up)), (Vector3.UP * 1.3 + side).normalized(), lerpf(0.026, 0.018, up) * (1.7 if plant.far else 1.0), [0.3, 0.42, 0.36, 0.3],
					Color(0.16, 0.07, 0.34, 1), Color(0.42, 0.24, 0.72, 1), 4, 0.8)


# -- The flowers of the open land (#416) -----------------------------------------

## [param count] stalks from one foot that spread out by [param wide] metres, each between so many metres high ([param high]) and with a bend in it; how many
## of a plant's stalks there are is by chance. Of each its path.
static func _stalks(plant: Plant, count: int, wide: float, high: Vector2, thick: float, tint: Color, turned := 0.0) -> Array[PackedVector3Array]:
	var found: Array[PackedVector3Array] = []
	for i in count:
		plant.part = (i + 0.5) / count
		var out_ := Vector3(cos(i * 2.39996 + turned), 0, sin(i * 2.39996 + turned))
		var away := sqrt((i + 0.4) / count)
		var foot := out_ * 0.22 * wide * away
		var top := foot + out_ * wide * away * plant.rng.randf_range(0.6, 1.0) + Vector3.UP * plant.rng.randf_range(high.x, high.y) * lerpf(1.0, 0.88, away)
		var path := PackedVector3Array([foot, foot.lerp(top, 0.52) - out_ * 0.12 * wide * away + Vector3.UP * 0.02 * high.y, top])
		plant.tube(path if not plant.far else PackedVector3Array([foot, top]), Vector2(thick, thick * 0.65), tint)
		found.append(path)
	return found


## Leaves round the foot of a plant, that rise by [param rises] from the ground.
static func _low_leaves(plant: Plant, count: int, long: Vector2, half: float, cells: Array, rises: Vector2, tint := GREEN, bends := 0.9) -> void:
	for i in count:
		plant.part = (i + 0.5) / count * 0.7
		var out_ := Vector3(cos(i * 2.39996), plant.rng.randf_range(rises.x, rises.y), sin(i * 2.39996)).normalized()
		plant.leaf(Vector3(out_.x, 0, out_.z) * 0.015, out_, plant.rng.randf_range(long.x, long.y), half, cells[i % cells.size()], 0.3, bends, 0.35, tint)


## A round head of [param count] small flowers on [param at], as large as [param radius].
static func _globe(plant: Plant, at: Vector3, radius: float, count: int, foot: Color, rim: Color, up_to := -0.35) -> void:
	for k in count:
		var y := lerpf(1.0, up_to, (k + 0.5) / count)
		var ring := sqrt(maxf(1.0 - y * y, 0.0))
		var way := Vector3(cos(k * 2.39996) * ring, y, sin(k * 2.39996) * ring)
		plant.bell(at + way * radius * 0.3, way, radius * 0.75, [0.18, 0.3, 0.36, 0.42] if not plant.far else [0.35, 0.5, 0.6, 0.75], foot, rim, 3, 0.8, false, [0, 3])


## Large scarlet flowers of a few crumpled petals round a black heart, each on a thin, hairy stalk.
static func _poppy(plant: Plant) -> void:
	_low_leaves(plant, 6 if plant.far else 9, Vector2(0.16, 0.27), 0.075, ["nettle_a", "nettle_b"], Vector2(0.7, 1.6), Color(1.0, 1.05, 0.95, 0))
	var paths := _stalks(plant, 6, 0.15, Vector2(0.42, 0.66), 0.0022, Color(1.0, 1.05, 0.8, 0))
	for i in paths.size():
		plant.part = (i + 0.5) / paths.size()
		var out_ := Vector3(cos(i * 2.39996), 0, sin(i * 2.39996))
		var at := paths[i][2]
		if i == 4:
			# One in bud, which nods.
			plant.bell(at, (Vector3.DOWN + out_ * 0.4).normalized(), 0.032, [0.2, 0.42, 0.4, 0.05], Color(0.12, 0.2, 0.07, 1), Color(0.2, 0.28, 0.1, 1), 5, 1.0)
			continue
		var way := (Vector3.UP + out_ * plant.rng.randf_range(0.15, 0.75)).normalized()
		var reach := plant.rng.randf_range(0.043, 0.058) * (1.12 if plant.far else 1.0)
		plant.flower(at, way, reach, 4, Color(0.28, 0.008, 0.004, 1), Color(0.86, 0.045, 0.012, 1), i * 1.3, 0.42)
		if not plant.far:
			plant.flower(at + way * 0.004, way, reach * 0.86, 4, Color(0.05, 0.004, 0.006, 1), Color(0.95, 0.08, 0.02, 1), i * 1.3 + 0.78, 0.62)
		plant.bell(at + way * 0.022, -way, 0.02, [0.5, 0.62, 0.5, 0.3], Color(0.02, 0.024, 0.012, 1), Color(0.012, 0.01, 0.012, 1), 5, 1.0)


## Deep blue, ragged heads on stiff, grey stalks.
static func _cornflower(plant: Plant) -> void:
	_straps(plant, 8, Vector2(0.16, 0.3), 0.007, Color(1.05, 1.1, 1.15, 0))
	var paths := _stalks(plant, 7, 0.17, Vector2(0.44, 0.7), 0.0024, Color(0.95, 1.05, 1.0, 0))
	for i in paths.size():
		plant.part = (i + 0.5) / paths.size()
		var out_ := Vector3(cos(i * 2.39996), 0, sin(i * 2.39996))
		for k in 0 if plant.far else 3:
			plant.leaf(_along(paths[i], 0.25 + 0.2 * k), (out_.rotated(Vector3.UP, k * 2.3) + Vector3.UP * 1.3).normalized(), 0.1, 0.012, "strap", 0.0, 0.6, 0.4, Color(1.05, 1.1, 1.15, 0))
		var way := (Vector3.UP + out_ * plant.rng.randf_range(0.1, 0.7)).normalized()
		var at := paths[i][2]
		plant.bell(at - way * 0.004, way, 0.02, [0.25, 0.45, 0.45, 0.35], Color(0.1, 0.13, 0.05, 1), Color(0.14, 0.14, 0.1, 1), 5, 1.0)
		var reach := plant.rng.randf_range(0.03, 0.038) * (1.25 if plant.far else 1.0)
		plant.rays(at + way * 0.014, way, reach, 5 if plant.far else 9, 0.34, 0.45, Color(0.06, 0.05, 0.5, 1), Color(0.05, 0.16, 0.92, 1), i)
		if not plant.far:
			plant.rays(at + way * 0.016, way, reach * 0.5, 7, 0.4, 1.3, Color(0.16, 0.02, 0.3, 1), Color(0.3, 0.06, 0.6, 1), i + 0.4)


## Glossy yellow cups on branching stalks, over cut leaves.
static func _buttercup(plant: Plant) -> void:
	_low_leaves(plant, 5 if plant.far else 8, Vector2(0.11, 0.18), 0.09, ["nettle_b", "nettle_a"], Vector2(0.6, 1.5), Color(0.85, 1.05, 0.75, 0))
	var paths := _stalks(plant, 5, 0.17, Vector2(0.3, 0.52), 0.0019, Color(0.85, 1.05, 0.7, 0))
	for i in paths.size():
		plant.part = (i + 0.5) / paths.size()
		for k in 2 if plant.far else 3:
			var side := Vector3(cos(k * 2.1 + i * 1.7), 0, sin(k * 2.1 + i * 1.7))
			var from := _along(paths[i], 0.6 + 0.12 * k)
			var at := paths[i][2] if k == 0 else from + side * plant.rng.randf_range(0.04, 0.08) + Vector3.UP * plant.rng.randf_range(0.07, 0.14)
			if k > 0 and not plant.far:
				plant.tube(PackedVector3Array([from, at]), Vector2(0.0014, 0.0011), Color(0.85, 1.05, 0.7, 0))
			var way := (Vector3.UP + side * 0.4).normalized()
			plant.flower(at, way, 0.0165 * (1.6 if plant.far else 1.0), 5, Color(0.72, 0.4, 0.0, 1), Color(0.98, 0.72, 0.01, 1), i + k, 0.55)


## Leaves of three, close to the ground, with round heads over them, white to pink.
static func _clover(plant: Plant) -> void:
	for i in 7 if plant.far else 12:
		plant.part = (i + 0.5) / 12.0
		var out_ := Vector3(cos(i * 2.39996), 0, sin(i * 2.39996))
		var at := out_ * 0.11 * sqrt((i + 0.5) / 12.0) + Vector3.UP * plant.rng.randf_range(0.05, 0.1)
		plant.flower(at, (Vector3.UP + out_ * 0.35).normalized(), 0.03 * (1.3 if plant.far else 1.0), 3, Color(0.035, 0.1, 0.02, 0), Color(0.075, 0.19, 0.035, 0), i, 0.1)
	var paths := _stalks(plant, 5, 0.1, Vector2(0.11, 0.2), 0.0018, Color(0.85, 1.0, 0.7, 0), 0.7)
	for i in paths.size():
		plant.part = (i + 0.5) / paths.size()
		_globe(plant, paths[i][2], 0.0165 * (1.2 if plant.far else 1.0), 6 if plant.far else 18, Color(0.62, 0.42, 0.4, 1), Color(0.88, 0.78, 0.76, 1))


## Stout spires full of blossom, from violet to pink, over leaves like open hands.
static func _lupin(plant: Plant) -> void:
	for i in 6 if plant.far else 10:
		plant.part = (i + 0.5) / 14.0
		var out_ := Vector3(cos(i * 2.39996), 0, sin(i * 2.39996))
		var at := out_ * plant.rng.randf_range(0.1, 0.26) + Vector3.UP * plant.rng.randf_range(0.18, 0.42)
		if not plant.far:
			plant.tube(PackedVector3Array([out_ * 0.03, at]), Vector2(0.003, 0.002), Color(0.9, 1.0, 0.8, 0))
		for k in 4 if plant.far else 7:
			var side := Vector3(cos(k * TAU / (4.0 if plant.far else 7.0)), 0.22, sin(k * TAU / (4.0 if plant.far else 7.0))).normalized()
			plant.leaf(at, side, 0.11, 0.055 if plant.far else 0.032, "foxglove_a", 0.25, 0.5, 0.45, Color(0.85, 1.0, 0.9, 0))
	var paths := _stalks(plant, 5, 0.27, Vector2(0.62, 1.0), 0.0055, Color(0.85, 0.85, 0.8, 0), 0.9)
	for i in paths.size():
		plant.part = (i + 0.5) / paths.size()
		var rows := 14 if plant.far else 36
		for k in rows:
			var up := float(k) / (rows - 1)
			var side := Vector3(cos(k * 2.39996), 0, sin(k * 2.39996))
			var size := lerpf(0.046, 0.014, pow(up, 1.5)) * (1.8 if plant.far else 1.0)
			var tint := Color(0.13, 0.045, 0.42, 1).lerp(Color(0.34, 0.24, 0.6, 1), up)
			plant.bell(_along(paths[i], lerpf(0.42, 1.0, up)), (side + Vector3.UP * lerpf(0.25, 1.4, up)).normalized(), size, [0.22, 0.42, 0.44, 0.3], tint, Color(0.4, 0.16, 0.72, 1).lerp(Color(0.62, 0.5, 0.82, 1), up), 4,
					0.4 + 0.5 * up, false, [0, 1, 3])


## Prickly, grey-green candlesticks with purple brushes.
static func _thistle(plant: Plant) -> void:
	_low_leaves(plant, 6 if plant.far else 9, Vector2(0.24, 0.36), 0.12, ["nettle_a", "nettle_b"], Vector2(0.25, 0.8), Color(1.15, 1.15, 1.35, 0))
	var paths := _stalks(plant, 4, 0.26, Vector2(0.8, 1.25), 0.0068, Color(1.05, 1.05, 1.1, 0), 0.4)
	for i in paths.size():
		plant.part = (i + 0.5) / paths.size()
		for k in 4 if plant.far else 8:
			var turn := k * 2.39996 + i
			var size := lerpf(0.2, 0.08, k / (4.0 if plant.far else 8.0))
			plant.leaf(_along(paths[i], lerpf(0.1, 0.86, k / (4.0 if plant.far else 8.0))), Vector3(cos(turn), 0.55, sin(turn)).normalized(), size, size * 0.42, "nettle_a", 0.5, 0.7, 0.5, Color(1.15, 1.15, 1.35, 0))
		for k in 2 if plant.far else 3:
			var side := Vector3(cos(k * 2.3 + i), 0, sin(k * 2.3 + i))
			var from := _along(paths[i], 0.72 + 0.1 * k)
			var at := paths[i][2] if k == 0 else from + side * 0.1 + Vector3.UP * 0.12
			var way := (Vector3.UP + side * (0.15 if k == 0 else 0.5)).normalized()
			if k > 0:
				plant.tube(PackedVector3Array([from, at]), Vector2(0.004, 0.003), Color(1.05, 1.05, 1.1, 0))
			var size := (0.052 if k == 0 else 0.042) * (1.15 if plant.far else 1.0)
			plant.bell(at, way, size, [0.3, 0.52, 0.5, 0.34], Color(0.12, 0.17, 0.08, 1), Color(0.24, 0.27, 0.16, 1), 6, 0.9)
			plant.rays(at + way * size * 0.85, way, size * 0.92, 5 if plant.far else 11, 0.3, 1.5, Color(0.36, 0.03, 0.34, 1), Color(0.68, 0.16, 0.66, 1), k)
			if not plant.far:
				plant.rays(at + way * size * 0.85, way, size * 0.8, 7, 0.3, 3.2, Color(0.4, 0.04, 0.38, 1), Color(0.76, 0.24, 0.72, 1), k + 0.3)


## A bush of stalks that ends in many violet stars with a yellow heart.
static func _aster(plant: Plant) -> void:
	var paths := _stalks(plant, 8, 0.24, Vector2(0.34, 0.6), 0.0028, Color(0.95, 0.85, 0.8, 0))
	for i in paths.size():
		plant.part = (i + 0.5) / paths.size()
		for k in 2 if plant.far else 5:
			var turn := k * 2.39996 + i
			plant.leaf(_along(paths[i], 0.12 + 0.75 * k / (2.0 if plant.far else 5.0)), Vector3(cos(turn), 0.7, sin(turn)).normalized(), 0.1, 0.024, "foxglove_b", 0.25, 0.6, 0.45, Color(0.85, 0.95, 0.85, 0))
		for k in 2 if plant.far else 3:
			var side := Vector3(cos(k * 2.2 + i * 1.3), 0, sin(k * 2.2 + i * 1.3))
			var from := _along(paths[i], 0.8)
			var at := paths[i][2] if k == 0 else from + side * 0.055 + Vector3.UP * plant.rng.randf_range(0.05, 0.1)
			if k > 0 and not plant.far:
				plant.tube(PackedVector3Array([from, at]), Vector2(0.0016, 0.0013), Color(0.95, 0.85, 0.8, 0))
			var way := (Vector3.UP + side * plant.rng.randf_range(0.2, 0.7)).normalized()
			var reach := plant.rng.randf_range(0.023, 0.029) * (1.35 if plant.far else 1.0)
			plant.rays(at, way, reach, 6 if plant.far else 11, 0.22 if not plant.far else 0.45, 0.15, Color(0.3, 0.16, 0.55, 1), Color(0.44, 0.27, 0.8, 1), k + i)
			plant.bell(at + way * reach * 0.36, -way, reach * 0.34, [0.6, 1.1, 1.2, 1.0], Color(0.95, 0.6, 0.05, 1), Color(0.7, 0.36, 0.02, 1), 5, 0.8)


## Cups that stand right on the ground, violet with an orange heart, with a few thin leaves.
static func _crocus(plant: Plant) -> void:
	_straps(plant, 7, Vector2(0.07, 0.12), 0.0035, Color(0.85, 1.0, 0.95, 0))
	for i in 6:
		plant.part = (i + 0.5) / 6
		var out_ := Vector3(cos(i * 2.39996), 0, sin(i * 2.39996))
		var foot := out_ * 0.065 * sqrt(i + 0.2)
		var at := foot + out_ * 0.008 + Vector3.UP * plant.rng.randf_range(0.045, 0.075)
		var way := (Vector3.UP + out_ * plant.rng.randf_range(0.0, 0.3)).normalized()
		plant.tube(PackedVector3Array([foot, at]), Vector2(0.0028, 0.0032), Color(2.4, 1.9, 2.6, 0))
		var reach := plant.rng.randf_range(0.04, 0.05) * (1.1 if plant.far else 1.0)
		plant.flower(at, way, reach * 0.72, 3, Color(0.3, 0.16, 0.5, 1), Color(0.46, 0.27, 0.82, 1), i, 1.5)
		plant.flower(at, way, reach * 0.72, 3, Color(0.36, 0.2, 0.58, 1), Color(0.6, 0.42, 0.9, 1), i + PI / 3.0, 1.25)
		if not plant.far:
			plant.bell(at, way, reach * 0.95, [0.05, 0.07, 0.09, 0.07], Color(0.95, 0.4, 0.02, 1), Color(1.0, 0.5, 0.03, 1), 3, 1.0)


## Tall, with flat clusters of gold buttons over feathery leaves.
static func _tansy(plant: Plant) -> void:
	_low_leaves(plant, 5 if plant.far else 8, Vector2(0.2, 0.32), 0.1, ["nettle_b", "nettle_a"], Vector2(0.6, 1.5), Color(0.8, 1.0, 0.8, 0))
	var paths := _stalks(plant, 6, 0.24, Vector2(0.62, 0.95), 0.0042, Color(0.95, 0.9, 0.7, 0))
	for i in paths.size():
		plant.part = (i + 0.5) / paths.size()
		for k in 3 if plant.far else 6:
			var turn := k * 2.39996 + i
			var size := lerpf(0.17, 0.09, k / (3.0 if plant.far else 6.0))
			plant.leaf(_along(paths[i], lerpf(0.15, 0.85, k / (3.0 if plant.far else 6.0))), Vector3(cos(turn), 0.6, sin(turn)).normalized(), size, size * 0.42, "nettle_b", 0.3, 0.7, 0.45, Color(0.8, 1.0, 0.8, 0))
		var wide := plant.rng.randf_range(0.05, 0.075)
		var heads := 5 if plant.far else 13
		for k in heads:
			var away := wide * sqrt((k + 0.3) / heads)
			var aside := Vector3(cos(k * 2.39996 + i), 0, sin(k * 2.39996 + i))
			var at := paths[i][2] + aside * away + Vector3.UP * (0.035 - 2.2 * away * away)
			if not plant.far and k % 2 == 0:
				plant.tube(PackedVector3Array([paths[i][2] - Vector3.UP * 0.05, at]), Vector2(0.0016, 0.0011), Color(0.95, 0.9, 0.7, 0))
			var size := 0.0125 * (2.0 if plant.far else 1.0)
			plant.bell(at + Vector3.UP * size * 0.7, (Vector3.DOWN - aside * away * 3.0).normalized(), size, [0.12, 0.62, 0.8, 0.72], Color(0.98, 0.62, 0.015, 1), Color(0.8, 0.42, 0.005, 1), 5, 0.9, false, [0, 1, 3])


## Pincushions of a soft, light blue-violet, nodding high over the grass on thin, bare stalks.
static func _scabious(plant: Plant) -> void:
	_low_leaves(plant, 5 if plant.far else 8, Vector2(0.12, 0.2), 0.045, ["foxglove_a", "foxglove_b"], Vector2(0.4, 1.2), Color(0.85, 1.0, 0.95, 0))
	var paths := _stalks(plant, 6, 0.2, Vector2(0.42, 0.68), 0.0021, Color(0.9, 1.0, 0.85, 0))
	for i in paths.size():
		plant.part = (i + 0.5) / paths.size()
		var out_ := Vector3(cos(i * 2.39996), 0, sin(i * 2.39996))
		var way := (Vector3.UP + out_ * plant.rng.randf_range(0.05, 0.6)).normalized()
		var at := paths[i][2]
		var reach := plant.rng.randf_range(0.028, 0.036) * (1.2 if plant.far else 1.0)
		plant.flower(at, way, reach, 5 if plant.far else 8, Color(0.3, 0.26, 0.6, 1), Color(0.5, 0.46, 0.86, 1), i, 0.1)
		if not plant.far:
			plant.flower(at + way * 0.006, way, reach * 0.66, 7, Color(0.36, 0.3, 0.62, 1), Color(0.58, 0.54, 0.9, 1), i + 0.4, 0.35)
		plant.bell(at + way * reach * 0.42, -way, reach * 0.36, [0.4, 1.0, 1.2, 1.1], Color(0.7, 0.66, 0.86, 1), Color(0.42, 0.36, 0.62, 1), 5, 0.8)


## A tight cushion of thin leaves, with round pink heads just over it.
static func _thrift(plant: Plant) -> void:
	_straps(plant, 26 if not plant.far else 12, Vector2(0.07, 0.12), 0.004, Color(0.85, 1.0, 0.95, 0))
	var paths := _stalks(plant, 9, 0.1, Vector2(0.12, 0.21), 0.0017, Color(1.1, 0.95, 0.75, 0))
	for i in paths.size():
		plant.part = (i + 0.5) / paths.size()
		_globe(plant, paths[i][2], 0.0175 * (1.2 if plant.far else 1.0), 5 if plant.far else 15, Color(0.6, 0.13, 0.28, 1), Color(0.9, 0.42, 0.56, 1), -0.2)


## Low, creeping sprigs of small, round copper discs that turn to the light, as pennies lost beside the road.
static func _pennybright(plant: Plant) -> void:
	for i in 8 if plant.far else 14:
		plant.part = (i + 0.5) / 16.0
		var out_ := Vector3(cos(i * 2.39996), 0, sin(i * 2.39996))
		plant.leaf(out_ * 0.05 * sqrt(i / 14.0), (out_ + Vector3.UP * plant.rng.randf_range(0.2, 0.7)).normalized(), plant.rng.randf_range(0.06, 0.1), 0.045, "primrose_a" if i % 2 == 0 else "primrose_b", 0.25, 0.7, 0.3,
				Color(0.8, 0.85, 0.75, 0))
	var paths := _stalks(plant, 9, 0.13, Vector2(0.13, 0.27), 0.0015, Color(1.2, 0.75, 0.5, 0), 0.3)
	for i in paths.size():
		plant.part = (i + 0.5) / paths.size()
		var out_ := Vector3(cos(i * 2.39996 + 0.3), 0, sin(i * 2.39996 + 0.3))
		for k in 1 if plant.far else 2:
			var at := _along(paths[i], 1.0 - 0.3 * k) + out_.rotated(Vector3.UP, 1.8) * 0.015 * k
			var way := (Vector3.UP + out_ * plant.rng.randf_range(0.2, 0.9)).normalized()
			var reach := plant.rng.randf_range(0.014, 0.018) * (1.45 if plant.far else 1.0)
			plant.disc(at, way, reach, 5 if plant.far else 8, Color(0.26, 0.07, 0.02, 1), Color(0.66, 0.2, 0.05, 1))


## White cups with a turquoise throat, as if a wave had left them.
static func _foamcup(plant: Plant) -> void:
	_low_leaves(plant, 6 if plant.far else 10, Vector2(0.1, 0.17), 0.05, ["primrose_a", "foxglove_b"], Vector2(0.4, 1.3), Color(0.65, 1.0, 1.15, 0))
	var paths := _stalks(plant, 7, 0.13, Vector2(0.2, 0.34), 0.0026, Color(0.8, 1.1, 1.1, 0), 0.5)
	for i in paths.size():
		plant.part = (i + 0.5) / paths.size()
		var out_ := Vector3(cos(i * 2.39996 + 0.5), 0, sin(i * 2.39996 + 0.5))
		var way := (Vector3.UP + out_ * plant.rng.randf_range(0.1, 0.55)).normalized()
		var size := plant.rng.randf_range(0.04, 0.052) * (1.15 if plant.far else 1.0)
		plant.bell(paths[i][2], way, size, [0.1, 0.36, 0.44, 0.62], Color(0.06, 0.46, 0.48, 1), Color(0.93, 0.96, 0.95, 1), 7, 0.9)
		if not plant.far:
			plant.rays(paths[i][2] + way * size * 0.2, way, size * 0.3, 5, 0.25, 2.4, Color(0.05, 0.5, 0.5, 1), Color(0.3, 0.85, 0.8, 1), i)


## Tufts of threads that shine like gold, which bend with every breath of wind.
static func _sunthread(plant: Plant) -> void:
	_straps(plant, 12 if not plant.far else 7, Vector2(0.2, 0.36), 0.005, Color(1.5, 1.2, 0.6, 0))
	for i in 34 if not plant.far else 15:
		plant.part = (i + 0.5) / (34.0 if not plant.far else 15.0)
		var out_ := Vector3(cos(i * 2.39996), 0, sin(i * 2.39996))
		var away := sqrt(plant.part)
		var length := plant.fine.randf_range(0.55, 0.85)
		var path := PackedVector3Array([out_ * 0.05 * away])
		var steps := 3 if plant.far else 5
		for step in steps:
			var pitch := deg_to_rad(88.0 - 14.0 * away) - (0.7 + 0.9 * away) * pow((step + 0.5) / steps, 1.8)
			path.append(path[-1] + (out_ * cos(pitch) + Vector3.UP * sin(pitch)) * length / steps)
		plant.thread(path, 0.0028 * (2.3 if plant.far else 1.0), Color(0.36, 0.27, 0.05, 1), Color(0.98, 0.7, 0.09, 1))


## Large, pale pink stars over round leaves, on damp ground. In the water it is of tools/generate_water_plants.gd.
static func _starmallow(plant: Plant) -> void:
	_low_leaves(plant, 6 if plant.far else 10, Vector2(0.16, 0.26), 0.13, ["primrose_b", "primrose_a"], Vector2(0.6, 1.8), Color(0.85, 1.0, 0.95, 0))
	var paths := _stalks(plant, 5, 0.2, Vector2(0.5, 0.82), 0.0042, Color(1.0, 0.9, 0.85, 0))
	for i in paths.size():
		plant.part = (i + 0.5) / paths.size()
		for k in 1 if plant.far else 3:
			var turn := k * 2.39996 + i
			plant.leaf(_along(paths[i], 0.25 + 0.2 * k), Vector3(cos(turn), 0.6, sin(turn)).normalized(), 0.12, 0.1, "primrose_a", 0.25, 0.7, 0.45, Color(0.85, 1.0, 0.95, 0))
		for k in 1 if plant.far else 2:
			var side := Vector3(cos(k * 2.6 + i * 2.4), 0, sin(k * 2.6 + i * 2.4))
			var at := paths[i][2] if k == 0 else _along(paths[i], 0.72) + side * 0.075 + Vector3.UP * 0.03
			var way := (Vector3.UP * 0.9 + side * plant.rng.randf_range(0.35, 0.9)).normalized()
			var reach := plant.rng.randf_range(0.068, 0.086) * (1.0 if k == 0 else 0.78)
			plant.rays(at, way, reach, 5, 0.31, 0.22, Color(0.78, 0.2, 0.36, 1), Color(0.95, 0.68, 0.76, 1), i + k)
			plant.bell(at + way * 0.026, -way, 0.022, [0.24, 0.3, 0.3, 0.24], Color(0.98, 0.72, 0.2, 1), Color(0.8, 0.3, 0.3, 1), 5, 0.9)


## Blue irises between upright, sword-shaped leaves.
static func _blue_flag(plant: Plant) -> void:
	for i in 9 if plant.far else 14:
		plant.part = (i + 0.5) / 14.0
		var out_ := Vector3(cos(i * 2.39996), 0, sin(i * 2.39996))
		var foot := out_ * 0.1 * sqrt(i / 14.0)
		var long := plant.rng.randf_range(0.42, 0.72)
		var path := PackedVector3Array([foot, foot + Vector3.UP * long * 0.5 + out_ * 0.03, foot + Vector3.UP * long * 0.92 + out_ * 0.11, foot + Vector3.UP * long + out_ * 0.17])
		plant.strip(path, func(t: float) -> float: return 0.0135 * (1.25 if plant.far else 1.0) * (1.0 - 0.6 * t * t), "strap", 0.0 if plant.far else 0.35, Color(0.85, 1.0, 1.0, 0), 0.45)
	var paths := _stalks(plant, 4, 0.1, Vector2(0.62, 0.86), 0.0045, Color(0.85, 1.0, 0.85, 0), 0.8)
	for i in paths.size():
		plant.part = (i + 0.5) / paths.size()
		for k in 1 if plant.far else 2:
			var at := paths[i][2] - Vector3.UP * 0.12 * k + Vector3(cos(i), 0, sin(i)) * 0.02 * k
			var size := 0.066 if k == 0 else 0.052
			for petal in 3:
				var turn := petal * TAU / 3.0 + i
				var side := Vector3(cos(turn), 0, sin(turn))
				# Three that hang, with a gold tongue, and three that stand.
				plant.petal(PackedVector3Array([at, at + side * size * 0.55 + Vector3.UP * size * 0.22, at + side * size * 1.0 - Vector3.UP * size * 0.35]), size * 0.42,
						[Color(0.9, 0.62, 0.08, 1), Color(0.3, 0.24, 0.72, 1), Color(0.13, 0.09, 0.56, 1)])
				var other := Vector3(cos(turn + PI / 3.0), 0, sin(turn + PI / 3.0))
				plant.petal(PackedVector3Array([at, at + other * size * 0.3 + Vector3.UP * size * 0.5, at + other * size * 0.12 + Vector3.UP * size * 1.05]), size * 0.27,
						[Color(0.18, 0.13, 0.55, 1), Color(0.26, 0.2, 0.72, 1), Color(0.4, 0.34, 0.86, 1)])


## White bells that nod right over the snow, with a green rim.
static func _snowbell(plant: Plant) -> void:
	_straps(plant, 9, Vector2(0.1, 0.17), 0.0058, Color(0.85, 1.05, 1.15, 0))
	for i in 6:
		plant.part = (i + 0.5) / 6
		var out_ := Vector3(cos(i * 2.39996 + 0.5), 0, sin(i * 2.39996 + 0.5))
		var foot := out_ * 0.045 * sqrt(i)
		var high := plant.rng.randf_range(0.14, 0.23)
		var path := PackedVector3Array([foot, foot + Vector3.UP * high * 0.7, foot + Vector3.UP * high + out_ * 0.022, foot + Vector3.UP * high * 0.93 + out_ * 0.046])
		plant.tube(path if not plant.far else PackedVector3Array([path[0], path[2]]), Vector2(0.0022, 0.0014), Color(0.85, 1.05, 0.9, 0))
		var way := (Vector3.DOWN + out_ * plant.rng.randf_range(0.0, 0.5)).normalized()
		plant.bell(path[3], way, plant.rng.randf_range(0.026, 0.033) * (1.3 if plant.far else 1.0), [0.18, 0.46, 0.5, 0.6], Color(0.86, 0.9, 0.86, 1), Color(0.96, 0.98, 0.98, 1), 6, 0.9)


## Heather that covers the ground: a low cushion of wiry stalks, each full of the smallest mauve bells.
static func _ling(plant: Plant) -> void:
	for i in 10 if plant.far else 22:
		plant.part = (i + 0.5) / (10.0 if plant.far else 22.0)
		var out_ := Vector3(cos(i * 2.39996), 0, sin(i * 2.39996))
		var away := sqrt(plant.part)
		var foot := out_ * 0.09 * away
		var top := foot + out_ * 0.17 * away + Vector3.UP * plant.fine.randf_range(0.2, 0.33) * lerpf(1.0, 0.7, away)
		if not plant.far:
			plant.tube(PackedVector3Array([foot, top]), Vector2(0.0022, 0.0012), Color(0.75, 0.6, 0.5, 0))
		var side := out_.cross(Vector3.UP)
		# Its leaves are too small for one each: the green along a stalk is a narrow strip.
		plant.strip(PackedVector3Array([foot, foot.lerp(top, 0.5), foot.lerp(top, 0.8)]), func(_t: float) -> float: return 0.011 * (1.7 if plant.far else 1.0), "foxglove_b", 0.0, Color(0.6, 0.62, 0.55, 0), 0.4)
		var rows := 3 if plant.far else 10
		for k in rows:
			var up := float(k) / (rows - 1)
			var way := (side.rotated(Vector3.UP, k * 2.39996) + Vector3.UP * 0.5).normalized()
			plant.bell(foot.lerp(top, lerpf(0.42, 1.0, up)), way, lerpf(0.0165, 0.0105, up) * (2.5 if plant.far else 1.0), [0.3, 0.5, 0.5, 0.42], Color(0.3, 0.09, 0.27, 1), Color(0.62, 0.3, 0.56, 1), 3, 0.7, false, [0, 2, 3])


## Long leaves from the ground, which bend over.
static func _straps(plant: Plant, count: int, long: Vector2, half: float, tint: Color) -> void:
	var rng := plant.rng
	for i in count:
		plant.part = (i + 0.5) / count
		var turn := i * 2.39996 + rng.randf_range(-0.4, 0.4)
		var out_ := Vector3(cos(turn), 0, sin(turn))
		var length := rng.randf_range(long.x, long.y)
		var path := PackedVector3Array([out_ * rng.randf_range(0.0, 0.07)])
		var steps := 2 if plant.far else 4
		for step in steps:
			var pitch := deg_to_rad(80) - 1.9 * pow((step + 0.5) / steps, 1.5)
			path.append(path[-1] + (out_ * cos(pitch) + Vector3.UP * sin(pitch)) * length / steps)
		plant.strip(path, func(_t: float) -> float: return half * (1.3 if plant.far else 1.0), "strap", 0.0 if plant.far else 0.3, tint, 0.5)


## The place so far along a path, 0 to 1.
static func _along(path: PackedVector3Array, t: float) -> Vector3:
	var at := clampf(t, 0.0, 1.0) * (path.size() - 1)
	var i := mini(int(at), path.size() - 2)
	return path[i].lerp(path[i + 1], at - i)


## What a plant is put together from.
class Plant:
	var far := false
	## Where what it can show lies on its texture.
	var cells := CELLS
	## For what both of its meshes have, and for what one of them has more of.
	var rng := RandomNumberGenerator.new()
	var fine := RandomNumberGenerator.new()
	## The chance of what is put on it now.
	var part := 0.0
	var _vertices := PackedVector3Array()
	var _normals := PackedVector3Array()
	var _uvs := PackedVector2Array()
	var _moves := PackedVector2Array()
	var _colors := PackedColorArray()
	var _indices := PackedInt32Array()

	func _add(at: Vector3, normal: Vector3, cell: String, uv: Vector2, moves: float, color: Color) -> void:
		var rect: Rect2 = cells[cell]
		_vertices.append(at)
		_normals.append(normal.normalized())
		# From the foot of the cell up, and not right at its edge.
		_uvs.append((rect.position + Vector2(2, 2) + Vector2(uv.x, 1.0 - uv.y) * (rect.size - Vector2(4, 4))) / SIDE)
		_moves.append(Vector2(moves, part))
		_colors.append(color)

	## A long leaf along [param path], as wide to each side as [param half] of how far along it is, whose halves are folded up by [param fold].
	func strip(path: PackedVector3Array, half: Callable, cell: String, fold: float, tint: Color, moves: float) -> void:
		var across := 3 if fold > 0.0 else 2
		var first := _vertices.size()
		for i in path.size():
			var t := float(i) / (path.size() - 1)
			var ahead := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
			var side := ahead.cross(Vector3.UP)
			side = side.normalized() if side.length() > 0.05 else Vector3.RIGHT
			var up := side.cross(ahead).normalized()
			var wide: float = half.call(t)
			for k in across:
				var u := float(k) / (across - 1) * 2.0 - 1.0
				var at := path[i] + side * u * wide * cos(fold) + up * absf(u) * wide * sin(fold)
				# Lit much as the whole plant is, or each leaf would be a stripe of its own.
				var normal := (up * 0.7 + side * u * -sin(fold) + Vector3.UP * 0.5 + Vector3(path[i].x, 0, path[i].z).normalized() * 0.25)
				_add(at, normal, cell, Vector2(u * 0.5 + 0.5, t), moves * t * t, _shaded(tint, 0.42 + 0.58 * smoothstep(0.0, 0.5, t)))
		for i in path.size() - 1:
			for k in across - 1:
				var a := first + i * across + k
				_indices.append_array([a, a + across, a + 1, a + 1, a + across, a + across + 1])

	## A broad leaf from [param at] towards [param way], that bends down by [param bends] radians to its tip.
	func leaf(at: Vector3, way: Vector3, long: float, half: float, cell: String, fold: float, bends: float, moves: float, tint := GREEN) -> void:
		var steps := 1 if far else 3
		var side := way.cross(Vector3.UP)
		side = side.normalized() if side.length() > 0.05 else Vector3.RIGHT
		var path := PackedVector3Array([at])
		for step in steps:
			path.append(path[-1] + way.rotated(side, -bends * (step + 0.5) / steps) * long / steps)
		var before := _vertices.size()
		strip(path, func(_t: float) -> float: return half * 0.5 if cell.begins_with("foxglove") or cell.begins_with("primrose") else half * 0.55, cell, 0.0 if far else fold, tint, 0.0)
		for i in range(before, _vertices.size()):
			_moves[i].x = moves
			# A small leaf is as light as its place on the plant.
			var foot := smoothstep(0.0, 0.25, _vertices[i].y)
			_colors[i] = _shaded(tint, lerpf(0.5, 1.0, foot))

	## A stalk with three sides, from [param radii].x thick to .y.
	func tube(path: PackedVector3Array, radii: Vector2, tint: Color) -> void:
		var first := _vertices.size()
		var thicker := 1.7 if far else 1.0
		for i in path.size():
			var t := float(i) / (path.size() - 1)
			var ahead := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
			var one := ahead.cross(Vector3(0.3, 0.1, 1.0)).normalized()
			var other := one.cross(ahead)
			for k in 4:
				var out_ := one * cos(TAU * k / 3.0) + other * sin(TAU * k / 3.0)
				_add(path[i] + out_ * lerpf(radii.x, radii.y, t) * thicker, out_ + Vector3.UP * 0.3, "stalk", Vector2(k / 3.0, t), 0.0, _shaded(tint, 0.5 + 0.5 * smoothstep(0.0, 0.4, t)))
				_moves[-1].x = clampf(path[i].y / maxf(path[-1].y, 0.01), 0.0, 1.0) ** 2 * 0.8
		for i in path.size() - 1:
			for k in 3:
				var a := first + i * 4 + k
				_indices.append_array([a, a + 4, a + 1, a + 1, a + 4, a + 5])

	## A bell that opens towards [param way]. [param widths]: how wide it is, against its length, at its foot, a third and two thirds down, and at its mouth.
	## With [param spots] there are some in its mouth. A small one needs no more than some of those four [param rings].
	func bell(at: Vector3, way: Vector3, long: float, widths: Array, foot: Color, rim: Color, sides: int, moves: float, spots := false, rings := [0, 1, 2, 3]) -> void:
		var one := way.cross(Vector3(0.21, 0.13, 1.0)).normalized()
		var other := one.cross(way)
		var rows: Array = [0, 3] if far else rings
		var round_ := 3 if far else sides
		var first := _vertices.size()
		for row: int in rows:
			var t := row / 3.0
			for k in round_ + 1:
				var turn := TAU * k / round_
				var out_ := one * cos(turn) + other * sin(turn)
				# The rim is cut in as many points as it has sides.
				var place: Vector3 = at + way * long * (t if row < 3 else 0.97) + out_ * long * widths[row]
				var tint := foot.lerp(rim, t * t if row < 3 else 1.0)
				_add(place, out_ + Vector3.UP * 0.35 - way * 0.2, "bell", Vector2(float(k) / round_ * (1.0 if spots else 0.18), t), moves, tint)
		for row in rows.size() - 1:
			for k in round_:
				var a := first + row * (round_ + 1) + k
				var b := a + round_ + 1
				_indices.append_array([a, b, a + 1, a + 1, b, b + 1])

	## An open flower of flat petals that looks towards [param way]; with a larger [param cup] they stand up more.
	func flower(at: Vector3, way: Vector3, reach: float, petals: int, foot: Color, rim: Color, moves: float, cup := 0.18) -> void:
		var one := way.cross(Vector3(0.21, 0.13, 1.0)).normalized()
		var other := one.cross(way)
		for k in petals:
			var turn := TAU * k / petals + moves
			var out_ := one * cos(turn) + other * sin(turn)
			var side := out_.cross(way)
			var first := _vertices.size()
			for corner: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(-1, 1), Vector2(1, 1)]:
				var place := at + out_ * reach * corner.y + side * corner.x * reach * 0.62 + way * reach * cup * corner.y
				_add(place, way + Vector3.UP * 0.5, "petal", Vector2(corner.x * 0.5 + 0.5, corner.y), 0.7, foot.lerp(rim, corner.y))
			_indices.append_array([first, first + 2, first + 1, first + 1, first + 2, first + 3])

	## A flower of [param count] narrow, pointed petals, as wide at their middle as [param half] times their length, that stand up by [param cup].
	func rays(at: Vector3, way: Vector3, reach: float, count: int, half: float, cup: float, foot: Color, rim: Color, turned: float) -> void:
		var one := way.cross(Vector3(0.21, 0.13, 1.0)).normalized()
		var other := one.cross(way)
		for k in count:
			var turn := TAU * k / count + turned
			var out_ := (one * cos(turn) + other * sin(turn) + way * cup).normalized()
			var side := out_.cross(way).normalized()
			var up := side.cross(out_).normalized()
			var normal := way + Vector3.UP * 0.5
			var first := _vertices.size()
			_add(at, normal, "petal", Vector2(0.5, 0.35), 0.7, foot)
			_add(at + (out_ * 0.6 - side * half + up * 0.06) * reach, normal, "petal", Vector2(0.35, 0.6), 0.7, foot.lerp(rim, 0.7))
			_add(at + (out_ * 0.6 + side * half + up * 0.06) * reach, normal, "petal", Vector2(0.65, 0.6), 0.7, foot.lerp(rim, 0.7))
			_add(at + out_ * reach, normal, "petal", Vector2(0.5, 0.65), 0.7, rim)
			_indices.append_array([first, first + 1, first + 2, first + 1, first + 3, first + 2])

	## A round, flat disc that looks towards [param way].
	func disc(at: Vector3, way: Vector3, reach: float, sides: int, middle: Color, rim: Color) -> void:
		var one := way.cross(Vector3(0.21, 0.13, 1.0)).normalized()
		var other := one.cross(way)
		var first := _vertices.size()
		_add(at, way + Vector3.UP * 0.4, "petal", Vector2(0.5, 0.5), 0.8, middle)
		for k in sides:
			var out_ := one * cos(TAU * k / sides) + other * sin(TAU * k / sides)
			_add(at + (out_ + way * 0.12) * reach, way + Vector3.UP * 0.4 + out_ * 0.3, "petal", Vector2(0.5, 0.6), 0.8, rim)
			_indices.append_array([first, first + 1 + k, first + 1 + (k + 1) % sides])

	## One petal along three places of [param path], as wide to each side as [param half] in its middle, with the colours from its foot to its tip.
	func petal(path: PackedVector3Array, half: float, tints: Array) -> void:
		var ahead := path[2] - path[0]
		var side := ahead.cross(Vector3.UP)
		side = side.normalized() if side.length() > 0.001 else Vector3.RIGHT
		var first := _vertices.size()
		for i in 3:
			for u: float in [-1.0, 1.0]:
				_add(path[i] + side * u * half * [0.25, 1.0, 0.6][i], Vector3.UP + ahead.normalized() * 0.4, "petal", Vector2(0.5 + 0.12 * u, 0.4 + 0.1 * i), 0.9, tints[i])
		for i in 2:
			var a := first + 2 * i
			_indices.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])

	## A thin blade along [param path] whose colour goes from [param foot] to [param tip], and that counts as what flowers.
	func thread(path: PackedVector3Array, half: float, foot: Color, tip: Color) -> void:
		var side := Vector3(path[-1].z - path[0].z, 0, path[0].x - path[-1].x).normalized()
		var first := _vertices.size()
		for i in path.size():
			var t := float(i) / (path.size() - 1)
			var wide := half * lerpf(1.0, 1.7, smoothstep(0.5, 0.8, t)) * (1.0 - smoothstep(0.85, 1.0, t) * 0.8)
			for u: float in [-1.0, 1.0]:
				_add(path[i] + side * u * wide, Vector3.UP + Vector3(path[-1].x, 0, path[-1].z), "petal", Vector2(0.5 + 0.1 * u, 0.5), t * t, foot.lerp(tip, smoothstep(0.15, 0.75, t)))
		for i in path.size() - 1:
			var a := first + 2 * i
			_indices.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])

	static func _shaded(tint: Color, light: float) -> Color:
		return Color(tint.r * light, tint.g * light, tint.b * light, tint.a)

	func mesh() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _vertices
		arrays[Mesh.ARRAY_NORMAL] = _normals
		arrays[Mesh.ARRAY_TEX_UV] = _uvs
		arrays[Mesh.ARRAY_TEX_UV2] = _moves
		arrays[Mesh.ARRAY_COLOR] = _colors
		arrays[Mesh.ARRAY_INDEX] = _indices
		var made := ArrayMesh.new()
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return made
