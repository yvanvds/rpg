extends SceneTree
## Builds the water plants (#418; docs/design/trees-and-foliage.md, "The water plants"), which WaterPlantField draws: for each of
## [constant PLANTS] a mesh for near by, res://assets/plants/<id>.res, and a lighter one for farther away, <id>_far.res; and of those of
## [constant AFAR] a whole stand of 4 m, <id>_afar.res, for as far as one sees them.
##
## They are put together as those of the woods are (tools/generate_plants.gd, whose Plant this uses), with what they show from the texture of
## tools/generate_water_plant_textures.py. For the shader (scenes/world/water_plant.gdshader) a vertex has, beside its place, normal and UV:
##
## - COLOR: what its texture is multiplied with (linear); alpha 1 on what flowers, whose colour differs from plant to plant;
## - UV2: how many metres the wind and a swimmer move it, against each other, 0 at the root. Below 0 it floats: -1 what lies on the
##   water, and -2 its stalk, whose foot is 1 m down here and on the bed in the world. And the chance of the stalk or leaf that it is on,
##   by which a plant has more or fewer of them;
## - CUSTOM0: how far from the middle of the plant the foot of that stalk is, x and z, so that the whole stalk, or the whole leaf of a lily, goes aside for someone.
##
## Each is an asset of its own (tools/asset_manifest.json), with the rules for --only, --all and --force of
## tools/asset_manifest.gd. Run from the repo root:
##
##     godot --headless -s tools/generate_water_plants.gd -- --only reed

const AssetManifest := preload("res://tools/asset_manifest.gd")
const Plants := preload("res://tools/generate_plants.gd")
const OUT := "res://assets/plants/%s.res"
const MATERIAL := "res://assets/plants/water_plants.tres"
const PLANTS: Array[String] = ["reed", "bulrush", "water_lily", "yellow_water_lily", "yellow_iris", "blue_iris", "starmallow"]
const AFAR: Array[String] = ["reed", "bulrush"]
## Where what is on the texture lies: x, y, width and height, in pixels of its 2048. As in tools/generate_water_plant_textures.py.
const CELLS := {
	"blade": Rect2(0, 0, 96, 1024), "blade_dry": Rect2(96, 0, 96, 1024), "stalk": Rect2(192, 0, 64, 1024),
	"head": Rect2(256, 0, 128, 512), "petal": Rect2(256, 512, 256, 256), "fall": Rect2(256, 768, 256, 256),
	"mallow_leaf": Rect2(512, 0, 384, 384), "star_petal": Rect2(512, 384, 256, 384), "lily_petal": Rect2(512, 768, 192, 256), "plume": Rect2(768, 384, 256, 512),
	"pad_a": Rect2(1024, 0, 512, 512), "pad_b": Rect2(1536, 0, 512, 512), "pad_c": Rect2(1024, 512, 512, 512),
	"reeds_a": Rect2(0, 1024, 640, 1024), "reeds_b": Rect2(640, 1024, 640, 1024), "bulrushes": Rect2(1280, 1024, 640, 1024),
}
const GREEN := Color(1, 1, 1, 0)
## How many metres the top of the tallest reed goes aside, against what the shader gives a plant of the woods.
const SWAYS := 5.0
const TALLEST := 2.7


func _init() -> void:
	var owned := {}
	for id in PLANTS:
		owned[id] = [OUT % id, OUT % (id + "_far")]
		if id in AFAR:
			owned[id].append(OUT % (id + "_afar"))
	var manifest: RefCounted = AssetManifest.open()
	var build: Variant = manifest.select("generate_water_plants.gd", owned, OS.get_cmdline_user_args())
	if build == null:
		quit(1)
		return
	var written: Array = []
	for id: String in build:
		var counts := PackedInt32Array()
		for detail in owned[id].size():
			var mesh := make(id, detail)
			mesh.surface_set_material(0, load(MATERIAL))
			if ResourceSaver.save(mesh, owned[id][detail], ResourceSaver.FLAG_COMPRESS) != OK:
				printerr("generate_water_plants.gd: could not write %s" % owned[id][detail])
				quit(1)
				return
			counts.append(mesh.surface_get_array_index_len(0) / 3)
			written.append(owned[id][detail])
		print("generate_water_plants.gd: wrote %s, %s triangles, %s m" % [id, counts, make(id, 0).get_aabb().size])
	manifest.record(written, "res://tools/generate_water_plants.gd")
	quit()


## The mesh of the plant [param id]: 0 for near by, 1 for farther away, and 2 for a whole stand of them.
static func make(id: String, detail: int) -> ArrayMesh:
	var plant := Plants.Plant.new()
	plant.cells = CELLS
	plant.far = detail > 0
	plant.rng.seed = hash(id)
	plant.fine.seed = hash(id)
	if detail == 2:
		_stand(plant, ["reeds_a", "reeds_b"] if id == "reed" else ["bulrushes", "bulrushes"], Vector2(1.9, 3.04) if id == "reed" else Vector2(1.4, 2.24))
		return _with_feet(plant, [])
	var feet := []
	match id:
		"reed": _reed(plant, feet)
		"bulrush": _bulrush(plant, feet)
		"water_lily": _lily(plant, Color(0.8, 0.36, 0.5, 1), Color(0.94, 0.72, 0.8, 1), 0.062, 3, feet)
		"yellow_water_lily": _lily(plant, Color(0.75, 0.45, 0.02, 1), Color(0.95, 0.68, 0.05, 1), 0.034, 1, feet)
		"yellow_iris": _iris(plant, Color(0.82, 0.5, 0.02, 1), Color(0.95, 0.72, 0.06, 1), feet)
		"blue_iris": _iris(plant, Color(0.13, 0.08, 0.42, 1), Color(0.3, 0.26, 0.82, 1), feet)
		"starmallow": _starmallow(plant, feet)
	return _with_feet(plant, feet)


## The mesh, in which every vertex knows where its stalk stands: [param feet] has from which vertex on, and where. Those before the first stand right below themselves.
static func _with_feet(plant: Plants.Plant, feet: Array) -> ArrayMesh:
	var stand := PackedFloat32Array()
	for at in plant._vertices:
		stand.append_array([at.x, at.z])
	for i in feet.size():
		for vertex in range(feet[i][0], feet[i + 1][0] if i + 1 < feet.size() else plant._vertices.size()):
			stand[2 * vertex] = feet[i][1].x
			stand[2 * vertex + 1] = feet[i][1].z
	var plain := plant.mesh()
	var arrays := plain.surface_get_arrays(0)
	arrays[Mesh.ARRAY_CUSTOM0] = stand
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RG_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return made


## How far the wind moves what is so high on a reed.
static func _swayed(high: float) -> float:
	return SWAYS * pow(clampf(high / TALLEST, 0.0, 1.2), 1.7)


## From [param from] on, all vertices move as far as their height says, and [param more] towards the end of a leaf, and are darker the lower they are,
## up to [param light_from].
static func _moved(plant: Plants.Plant, from: int, more: float, light_from: float) -> void:
	for i in range(from, plant._vertices.size()):
		var high := plant._vertices[i].y
		plant._moves[i].x = _swayed(high) + more * plant._moves[i].x
		var lit := lerpf(0.42, 1.0, smoothstep(0.0, light_from, high))
		plant._colors[i] = Color(plant._colors[i].r * lit, plant._colors[i].g * lit, plant._colors[i].b * lit, plant._colors[i].a)


## A stalk from [param from] on moves only as far as its height says ([method _moved]), or its leaves and its head, which begin at rest on it, would come off it
## in the wind.
static func _as_one(plant: Plants.Plant, from: int) -> void:
	for i in range(from, plant._vertices.size()):
		plant._moves[i].x = 0.0


## Upright cards with a whole bunch on each, for far away. A card: its middle, the way it goes, and what is on it.
static func _cards(plant: Plants.Plant, cards: Array, size: Vector2, light_from: float) -> void:
	for card: Array in cards:
		var first := plant._vertices.size()
		var middle: Vector3 = card[0]
		var way: Vector3 = card[1]
		for row in 3:
			for side in 2:
				var at := middle + way * (side - 0.5) * size.x + Vector3.UP * size.y * row / 2.0
				var u := float(side) if card.size() < 4 else 1.0 - side
				plant._add(at, Vector3.UP * 0.75 + at.normalized() * Vector3(0.6, 0, 0.6), card[2], Vector2(u, row / 2.0), _swayed(at.y), Color(0.86, 0.86, 0.86, 0))
		for row in 2:
			var a := first + row * 2
			plant._indices.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])


## A stand of them of some 4 m across, in three rows.
static func _stand(plant: Plants.Plant, cells: Array, size: Vector2) -> void:
	var cards := []
	var rng := plant.rng
	for row in 3:
		var turn := deg_to_rad(60.0 * row)
		var way := Vector3(cos(turn), 0, sin(turn))
		var aside := Vector3(-way.z, 0, way.x) * rng.randf_range(-0.5, 0.5)
		for k in 2:
			var card := [aside + way * (k - 0.5) * size.x * 1.0, way, cells[(row + k) % 2]]
			if (row + k) % 3 == 0:
				card.append(true)
			cards.append(card)
	_cards(plant, cards, size, 0.0)


## Tall stalks with long leaves by turns, and a brown plume on most.
static func _reed(plant: Plants.Plant, feet: Array) -> void:
	var rng := plant.rng
	if plant.far:
		var cards := []
		for i in 3:
			var turn := deg_to_rad(60.0 * i + 14.0)
			cards.append([Vector3(sin(turn), 0, -cos(turn)) * 0.14 * (i - 1), Vector3(cos(turn), 0, sin(turn)), "reeds_a" if i != 1 else "reeds_b"])
		return _cards(plant, cards, Vector2(1.9, 3.04), 0.0)
	const STALKS := 30
	for i in STALKS:
		plant.part = (i + 0.5) / STALKS
		var turn := i * 2.39996
		var out_ := Vector3(cos(turn), 0, sin(turn))
		var foot := out_ * 0.85 * sqrt((i + 0.5) / STALKS) + Vector3(rng.randf_range(-0.08, 0.08), 0, rng.randf_range(-0.08, 0.08))
		var high := rng.randf_range(1.95, 2.62) * (1.0 - 0.28 * (i + 0.5) / STALKS)
		var lean := out_ * rng.randf_range(0.0, 0.3) * sqrt((i + 0.5) / STALKS) + Vector3(rng.randf_range(-0.12, 0.12), 0, rng.randf_range(-0.12, 0.12))
		var path := PackedVector3Array()
		for step in 5:
			var t := step / 4.0
			path.append(foot + Vector3.UP * high * t + lean * t * t * high * 0.6)
		var light := rng.randf_range(0.82, 1.1)
		var before := plant._vertices.size()
		feet.append([before, foot])
		plant.tube(path, Vector2(0.0066, 0.0032), Color(light, light, light, 0))
		_as_one(plant, before)
		for k in 7:
			var t := 0.22 + 0.72 * k / 6.0 + rng.randf_range(-0.03, 0.03)
			var side := turn * 1.7 + k * (PI + 0.35) + rng.randf_range(-0.5, 0.5)
			var way := Vector3(cos(side), 0, sin(side))
			var long := rng.randf_range(0.36, 0.62) * (1.15 - 0.5 * absf(t - 0.6))
			var steps := 4
			var leaf := PackedVector3Array([Plants._along(path, t)])
			var pitch := deg_to_rad(rng.randf_range(48, 74))
			var bends := rng.randf_range(0.7, 1.9)
			for step in steps:
				var at := pitch - bends * (step + 0.5) / steps
				leaf.append(leaf[-1] + (way * cos(at) + Vector3.UP * sin(at)) * long / steps)
			var dry := rng.randf() < (0.55 if k == 0 else 0.1)
			var shade := light * rng.randf_range(0.85, 1.12)
			plant.strip(leaf, func(along: float) -> float: return lerpf(0.0035, 0.0125, smoothstep(0.0, 0.25, along)), "blade_dry" if dry else "blade", 0.0, Color(shade, shade, shade, 0), 1.0)
		if rng.randf() < 0.6:
			var long := rng.randf_range(0.3, 0.42)
			var way := Vector3(1, 0, 0.4).normalized() if rng.randf() < 0.7 else out_
			for card in 2:
				var across := way.rotated(Vector3.UP, 0.9 * card - 0.45)
				var first := plant._vertices.size()
				for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
					var at := path[-1] + across * (corner.x - 0.21) * long * 0.5 + Vector3.UP * (corner.y - 0.02) * long
					plant._add(at, Vector3.UP * 0.7 + way * 0.3, "plume", corner, 0.25 * corner.y, Color(light, light, light, 0))
				plant._indices.append_array([first, first + 2, first + 1, first + 1, first + 2, first + 3])
		_moved(plant, before, 0.7, 1.0)


## A sheaf of long, upright leaves, with brown heads like cigars between them.
static func _bulrush(plant: Plants.Plant, feet: Array) -> void:
	var rng := plant.rng
	if plant.far:
		var cards := []
		for i in 3:
			var turn := deg_to_rad(60.0 * i + 30.0)
			cards.append([Vector3(sin(turn), 0, -cos(turn)) * 0.1 * (i - 1), Vector3(cos(turn), 0, sin(turn)), "bulrushes"])
		return _cards(plant, cards, Vector2(1.4, 2.24), 0.0)
	const LEAVES := 42
	for i in LEAVES:
		plant.part = (i + 0.5) / LEAVES
		var turn := i * 2.39996
		var out_ := Vector3(cos(turn), 0, sin(turn))
		var foot := out_ * 0.3 * sqrt((i + 0.5) / LEAVES)
		var light := rng.randf_range(0.8, 1.12)
		var before := plant._vertices.size()
		feet.append([before, foot])
		if i % 6 == 3:
			var high := rng.randf_range(1.6, 1.98)
			var top := foot * 0.7 + Vector3.UP * high + out_ * rng.randf_range(0.02, 0.12)
			plant.tube(PackedVector3Array([foot * 0.7, foot * 0.7 + Vector3.UP * high * 0.5, top]), Vector2(0.0055, 0.0035), Color(light, light, light, 0))
			_as_one(plant, before)
			_head(plant, top, rng.randf_range(0.14, 0.2), light)
		else:
			var tall := rng.randf_range(1.2, 2.0)
			var way := out_.rotated(Vector3.UP, rng.randf_range(-0.5, 0.5))
			var bends := rng.randf_range(0.1, 0.6) if rng.randf() < 0.75 else rng.randf_range(0.9, 1.7)
			var path := PackedVector3Array([foot])
			var pitch := deg_to_rad(rng.randf_range(76, 88))
			for step in 5:
				var at := pitch - bends * pow((step + 0.5) / 5, 2.4)
				path.append(path[-1] + (way * cos(at) + Vector3.UP * sin(at)) * tall / 5)
			plant.strip(path, func(_t: float) -> float: return 0.0125, "blade_dry" if rng.randf() < 0.12 else "blade", 0.0, Color(light * 0.86, light * 0.97, light, 0), 0.6)
		_moved(plant, before, 0.5, 0.9)


## The brown head of a bulrush on [param top], with its thin point.
static func _head(plant: Plants.Plant, top: Vector3, long: float, light: float) -> void:
	const SIDES := 5
	var tint := Color(light, light, light, 0)
	var rows := [Vector2(0.0, 0.004), Vector2(0.06, 0.0125), Vector2(0.5, 0.0145), Vector2(0.94, 0.0125), Vector2(1.0, 0.003), Vector2(1.5, 0.0012)]
	var first := plant._vertices.size()
	for row: Vector2 in rows:
		for k in SIDES + 1:
			var out_ := Vector3(cos(TAU * k / SIDES), 0, sin(TAU * k / SIDES))
			# Its point has the colour of straw.
			plant._add(top + Vector3.UP * row.x * long + out_ * row.y, out_ + Vector3.UP * 0.25, "head" if row.x <= 1.0 else "blade_dry", Vector2(float(k) / SIDES, minf(row.x, 1.0) * 0.98), 0.0, tint)
	for row in rows.size() - 1:
		for k in SIDES:
			var a := first + row * (SIDES + 1) + k
			var b := a + SIDES + 1
			plant._indices.append_array([a, b, a + 1, a + 1, b, b + 1])


## Swords in flat fans, and between them stalks with flowers: three petals that hang and three that stand.
static func _iris(plant: Plants.Plant, foot_tint: Color, rim_tint: Color, feet: Array) -> void:
	var rng := plant.rng
	var leaves := 6 if plant.far else 8
	for fan in 3:
		var turn := fan * 2.39996 + 0.4
		var flat := Vector3(cos(turn), 0, sin(turn))
		var middle := Vector3(cos(turn * 2.0 + 1.0), 0, sin(turn * 2.0 + 1.0)) * 0.11
		feet.append([plant._vertices.size(), middle])
		for i in leaves:
			plant.part = (fan * leaves + i + 0.5) / (3 * leaves)
			var aside := (float(i) / (leaves - 1) - 0.5) * 2.0
			var tall := rng.randf_range(0.6, 0.86) * (1.0 - 0.22 * absf(aside))
			var way := (flat * signf(aside + 0.01)).rotated(Vector3.UP, rng.randf_range(-0.2, 0.2))
			var pitch := deg_to_rad(90.0 - 24.0 * absf(aside))
			var bends := rng.randf_range(0.0, 0.25) if rng.randf() < 0.7 else rng.randf_range(0.6, 1.2)
			var path := PackedVector3Array([middle + flat * aside * 0.045])
			var steps := 2 if plant.far else 4
			for step in steps:
				var at := pitch - bends * pow((step + 0.5) / steps, 2.0)
				path.append(path[-1] + (way * cos(at) + Vector3.UP * sin(at)) * tall / steps)
			var light := rng.randf_range(0.85, 1.12)
			plant.strip(path, func(_t: float) -> float: return 0.0135 * (1.5 if plant.far else 1.0), "blade", 0.0, Color(light * 0.8, light * 0.97, light * 1.15, 0), 0.8)
	for i in 4:
		plant.part = [0.1, 0.4, 0.7, 0.95][i]
		var turn := i * 2.39996 + 1.3
		var out_ := Vector3(cos(turn), 0, sin(turn))
		var high := rng.randf_range(0.66, 0.92)
		var foot := out_ * 0.09
		feet.append([plant._vertices.size(), foot])
		var top := foot + Vector3.UP * high + out_ * rng.randf_range(0.02, 0.09)
		plant.tube(PackedVector3Array([foot, foot.lerp(top, 0.5), top]), Vector2(0.0045, 0.003), Color(0.8, 1.0, 1.0, 0))
		var from := rng.randf_range(0.0, TAU)
		var size := 0.055 * (1.2 if plant.far else 1.0)
		_petals(plant, top, Vector3.UP, size * 1.35, 3, "fall", 0.46, 0.55, -2.7, foot_tint.lerp(rim_tint, 0.75), rim_tint, from, 0.8)
		_petals(plant, top + Vector3.UP * 0.006, Vector3.UP, size * 1.1, 3, "petal", 0.44, 0.95, 1.1, foot_tint, foot_tint.lerp(rim_tint, 0.8), from + PI / 3.0, 0.8)


## A flower of [param count] petals round [param way]: each rises by [param rises] radians from flat and bends by [param bends] to its tip.
static func _petals(plant: Plants.Plant, at: Vector3, way: Vector3, long: float, count: int, cell: String, half: float, rises: float, bends: float, foot: Color, rim: Color, from: float, moves := 1.0) -> void:
	var one := way.cross(Vector3(0.21, 0.13, 1.0)).normalized()
	var other := one.cross(way)
	var steps := 1 if plant.far else 3
	for k in count:
		var turn := from + TAU * k / count
		var out_ := one * cos(turn) + other * sin(turn)
		var side := out_.cross(way)
		var first := plant._vertices.size()
		var place := at
		for step in steps + 1:
			var t := float(step) / steps
			var angle := rises + bends * t
			var normal := way * cos(angle) - out_ * sin(angle)
			for u: float in [-1.0, 1.0]:
				plant._add(place + side * u * long * half, normal + Vector3.UP * 0.6, cell, Vector2(u * 0.5 + 0.5, t), moves, foot.lerp(rim, t))
			angle = rises + bends * (t + 0.5 / steps)
			place += (out_ * cos(angle) + way * sin(angle)) * long / steps
		for step in steps:
			var a := first + step * 2
			plant._indices.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])


## Stems with lobed leaves, and large pale pink stars at their tops.
static func _starmallow(plant: Plants.Plant, feet: Array) -> void:
	var rng := plant.rng
	for i in 5:
		plant.part = (i + 0.5) / 5
		var turn := i * 2.39996
		var out_ := Vector3(cos(turn), 0, sin(turn))
		var high := rng.randf_range(0.55, 0.95)
		var foot := out_ * 0.05 * sqrt(i)
		feet.append([plant._vertices.size(), foot])
		var path := PackedVector3Array([foot, foot + Vector3.UP * high * 0.55 + out_ * 0.05, foot + Vector3.UP * high + out_ * rng.randf_range(0.1, 0.26)])
		plant.tube(path, Vector2(0.006, 0.0032), Color(1.0, 0.9, 0.9, 0))
		var leaves := 5 if plant.far else 8
		for k in leaves:
			var t := lerpf(0.08, 0.86, float(k) / (leaves - 1))
			var aside := out_.rotated(Vector3.UP, k * 2.39996)
			var at := Plants._along(path, t)
			var size := lerpf(0.19, 0.08, t) * plant.fine.randf_range(0.85, 1.15) * (1.2 if plant.far else 1.0)
			var tip := at + (aside * 0.8 + Vector3.UP * 0.5) * size * 0.45
			if not plant.far:
				plant.tube(PackedVector3Array([at, tip]), Vector2(0.0022, 0.0016), Color(1.1, 0.9, 0.8, 0))
			plant.leaf(tip, (aside + Vector3.UP * 0.25).normalized(), size, size * 0.9, "mallow_leaf", 0.2, 0.7, t)
		for k in 3 if plant.far else 4:
			var t: float = [1.0, 0.86, 0.72, 0.6][k]
			var aside := out_.rotated(Vector3.UP, k * 2.2 + 0.4)
			var at := Plants._along(path, t)
			var way := (Vector3.UP * (1.1 if k == 0 else 0.55) + aside * 0.75).normalized()
			var tip := at + (way + Vector3.UP * 0.3) * (0.03 if k == 0 else 0.07)
			plant.tube(PackedVector3Array([at, tip]), Vector2(0.0022, 0.0018), Color(1.0, 0.9, 0.8, 0))
			var size := rng.randf_range(0.055, 0.072) * (1.12 if plant.far else 1.0)
			_petals(plant, tip, way, size, 5, "star_petal", 0.36, 0.5, -0.55, Color(0.72, 0.2, 0.32, 1), Color(0.95, 0.66, 0.74, 1), k * 0.7, 0.8)
			if not plant.far:
				_petals(plant, tip + way * 0.004, way, 0.014, 4, "lily_petal", 0.4, 1.2, 0.2, Color(0.9, 0.6, 0.08, 0), Color(0.95, 0.75, 0.2, 0), 0.4, 0.8)


## Round leaves that lie on the water, each on a stalk from the bed, with [param rings] rings of petals in a flower that floats between them.
static func _lily(plant: Plants.Plant, foot_tint: Color, rim_tint: Color, size: float, rings: int, feet: Array) -> void:
	var rng := plant.rng
	const PADS := 9
	for i in PADS:
		plant.part = (i + 0.5) / PADS
		var turn := i * 2.39996 + rng.randf_range(-0.25, 0.25)
		var middle := Vector3(cos(turn), 0, sin(turn)) * 0.56 * sqrt((i + 0.3) / PADS)
		feet.append([plant._vertices.size(), middle])
		var radius := rng.randf_range(0.1, 0.165)
		var turned := turn + PI + rng.randf_range(-1.0, 1.0)
		var one := Vector3(cos(turned), 0, sin(turned))
		var other := Vector3(-one.z, 0, one.x)
		# Those that lie over each other must not lie in each other.
		var lies := 0.004 + 0.016 * float((i * 4) % PADS) / PADS
		var first := plant._vertices.size()
		var across := 2 if plant.far else 4
		var light := rng.randf_range(0.85, 1.12)
		var cell: String = ["pad_a", "pad_b", "pad_a", "pad_c"][i % 4]
		var curl := rng.randf_range(0.0, 0.02)
		for z in across:
			for x in across:
				var uv := Vector2(x, z) / (across - 1)
				var aside := uv * 2.0 - Vector2.ONE
				var up := lies + curl * aside.length_squared() * (0.5 + 0.5 * sin(3.0 * aside.angle() + i))
				plant._add(middle + (one * aside.x + other * aside.y) * radius + Vector3.UP * up, Vector3.UP + (one * aside.x + other * aside.y) * 0.12, cell, uv, -1.0, Color(light, light, light, 0))
		for z in across - 1:
			for x in across - 1:
				var a := first + z * across + x
				plant._indices.append_array([a, a + 1, a + across, a + 1, a + across + 1, a + across])
		if not plant.far and i % 2 == 0:
			_stalk(plant, middle)
	for i in 2:
		plant.part = [0.3, 0.75][i]
		var turn := i * 2.6 + 0.9
		var middle := Vector3(cos(turn), 0, sin(turn)) * 0.2 * (1 + i)
		var stands := 0.02 + (0.045 if rings == 1 else 0.0)
		var at := middle + Vector3.UP * stands
		feet.append([plant._vertices.size(), middle])
		if not plant.far:
			_stalk(plant, at)
		if rings == 1:
			# A small cup, held just over the water.
			_petals(plant, at, Vector3.UP, size, 5, "petal", 0.62, 0.45, 1.0, foot_tint, rim_tint, 0.0, -1.0)
			continue
		for ring in rings if not plant.far else 2:
			_petals(plant, at + Vector3.UP * 0.004 * ring, Vector3.UP, size * (1.0 - 0.16 * ring), 7 if not plant.far else 5, "lily_petal", 0.3 if not plant.far else 0.42,
					0.12 + 0.42 * ring, 0.45, foot_tint.lerp(rim_tint, 0.35 * ring), rim_tint, ring * 0.45, -1.0)
		_petals(plant, at + Vector3.UP * 0.008, Vector3.UP, size * 0.3, 6 if not plant.far else 3, "lily_petal", 0.3, 1.0, 0.3, Color(0.9, 0.5, 0.03, 0), Color(0.95, 0.72, 0.1, 0), 0.2, -1.0)


## A stalk from the bed to [param top], which the shader makes as long as the water is deep.
static func _stalk(plant: Plants.Plant, top: Vector3) -> void:
	var before := plant._vertices.size()
	plant.tube(PackedVector3Array([Vector3(top.x * 0.3, -1.0, top.z * 0.3), Vector3(top.x * 0.75, -0.45, top.z * 0.75), top]), Vector2(0.004, 0.003), Color(0.7, 0.6, 0.4, 0))
	for i in range(before, plant._vertices.size()):
		plant._moves[i].x = -2.0 if plant._vertices[i].y < -0.01 else -1.0
