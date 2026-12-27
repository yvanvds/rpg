extends SceneTree
## Paints the stand-in textures of the procedural trees and bushes
## (docs/design/trees-and-foliage.md) into res://assets/trees/textures/:
## RGBA leaf clumps, the stem at the bottom, the kind of image the AI asset
## pipeline makes for trees. They are drawn here in flat, painted steps of
## the foliage palette, for a species that has no pipeline texture yet.
##
## - berry_leaves: 256 x 256; a rounded clump of broad leaves on a stem, in
##   teal-leaning greens, lighter at the top, with red berries among them.
##
## - oak_leaf_map: which leaf of the oak's leaf clump a texel is on, for the
##   foliage shader, which gives each leaf a colour of its own (#406): a grey
##   for each leaf. LEAF_MAPS has where the midribs of the leaves are; each
##   spreads over its leaf from there, and stops where the painted colour
##   changes sharply.
##
## Each texture's .import file gets mipmaps that keep their alpha-test
## coverage, so Godot imports it for 3D.
##
## The output is deterministic. Each texture is an asset of its own
## (tools/asset_manifest.json): a run builds the textures named with
## --only, every one with --all, or else those missing or draft; it refuses
## to overwrite an approved one without --force. Run from the repo root,
## then import:
##
##     godot --headless -s tools/generate_tree_textures.gd -- --only berry_leaves
##     godot --headless --import

const AssetManifest := preload("res://tools/asset_manifest.gd")

const OUT_DIR := "res://assets/trees/textures/"
const SIZE := 256
## Leaves are drawn this many times larger and scaled down, for soft edges.
const SUPERSAMPLE := 3

## Foliage greens that lean teal (docs/design/art-direction.md), dark to
## light.
const LEAVES: Array[Color] = [Color(0.16, 0.33, 0.24), Color(0.24, 0.45, 0.31), Color(0.34, 0.56, 0.35),
	Color(0.48, 0.66, 0.4)]
const STEM := Color(0.3, 0.24, 0.15)
const BERRY := Color(0.68, 0.13, 0.18)
const BERRY_LIGHT := Color(0.9, 0.45, 0.42)

const TEXTURES: Array[String] = ["berry_leaves", "oak_leaf_map"]
## The leaf clump that a leaf map is of, and the midrib of each leaf in it, from stem to tip, as shares of its size.
const LEAF_MAPS := {
	"oak_leaf_map": {
		"of": "res://assets/generated/trees_01/oak_leaves_2.png",
		"midribs": [
			[Vector2(0.505, 0.30), Vector2(0.505, 0.03)], [Vector2(0.36, 0.53), Vector2(0.08, 0.22)],
			[Vector2(0.68, 0.52), Vector2(0.89, 0.24)], [Vector2(0.42, 0.74), Vector2(0.04, 0.51)],
			[Vector2(0.59, 0.75), Vector2(0.97, 0.53)], [Vector2(0.505, 0.73), Vector2(0.50, 0.34)],
		],
	},
}
## How much further it is, in texels, across a change of colour from black to white than over an even one.
const EDGE := 400.0
## The alpha_cutoff of scenes/world/painterly_foliage.gdshader.
const ALPHA_CUTOFF := 0.5


func _init() -> void:
	var owned := textures()
	var manifest: RefCounted = AssetManifest.open()
	var build: Variant = manifest.select("generate_tree_textures.gd", owned, OS.get_cmdline_user_args())
	if build == null:
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var written: Array = []
	for id: String in build:
		var image: Image = leaf_map(load(LEAF_MAPS[id].of).get_image(), LEAF_MAPS[id].midribs) if LEAF_MAPS.has(id) \
				else call("_" + id)
		var path: String = owned[id][0]
		var err := image.save_png(path)
		if err != OK:
			push_error("generate_tree_textures.gd: could not write %s: %s" % [path, error_string(err)])
			quit(1)
			return
		_set_import_params(path, not LEAF_MAPS.has(id))
		print("generate_tree_textures.gd: wrote %s" % path)
		written.append(path)
	manifest.record(written, "res://tools/generate_tree_textures.gd")
	quit()


## Sets the import parameters of [param path] in its .import file, made if
## missing, before Godot imports it: mipmaps, for textures seen at a
## distance in 3D, that keep the share of texels above the shader's
## alpha_cutoff, so the leaves don't thin out with distance. A leaf map has no
## [param alpha], and stays as exact as it is.
static func _set_import_params(path: String, alpha: bool) -> void:
	var import := ConfigFile.new()
	import.load(path + ".import")
	import.set_value("remap", "importer", "texture")
	import.set_value("remap", "type", "CompressedTexture2D")
	import.set_value("params", "mipmaps/generate", true)
	import.set_value("params", "mipmaps/preserve_alpha_test_coverage", alpha)
	import.set_value("params", "mipmaps/alpha_test_threshold", ALPHA_CUTOFF)
	if not alpha:
		import.set_value("params", "compress/mode", 0)
		import.set_value("params", "detect_3d/compress_to", 0)
	import.save(path + ".import")


## Every texture this script makes, by id, to its one file.
static func textures() -> Dictionary:
	var out := {}
	for id in TEXTURES:
		out[id] = [OUT_DIR + id + ".png"]
	return out


## Which of the leaves with [param midribs] each texel of [param clump] is on, at half its size: the leaf whose midrib
## is nearest, where it is far to cross an edge in the picture. Each leaf has a grey of its own, far from its neighbours'.
static func leaf_map(clump: Image, midribs: Array) -> Image:
	if clump.is_compressed():
		clump.decompress()
	clump.convert(Image.FORMAT_RGBAF)
	clump.resize(clump.get_width() / 2, clump.get_height() / 2, Image.INTERPOLATE_BILINEAR)
	var size := clump.get_size()
	var colors: Array[Vector3] = []
	for i in size.x * size.y:
		var pixel := clump.get_pixel(i % size.x, i / size.x)
		colors.append(Vector3(pixel.r, pixel.g, pixel.b) * pixel.a)
	# The nearest first: a list of texels for each whole distance.
	var leaf_of := PackedInt32Array()
	leaf_of.resize(colors.size())
	leaf_of.fill(-1)
	var waiting := {0: []}
	for leaf in midribs.size():
		for step in 101:
			var at := Vector2i((midribs[leaf][0] as Vector2).lerp(midribs[leaf][1], step / 100.0) * Vector2(size))
			waiting[0].append(Vector2i(at.y * size.x + at.x, leaf))
	var distance := 0
	while not waiting.is_empty():
		var now: Array = waiting.get(distance, [])
		while not now.is_empty():
			var next: Vector2i = now.pop_back()
			if leaf_of[next.x] != -1:
				continue
			leaf_of[next.x] = next.y
			for way: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var to := Vector2i(next.x % size.x, next.x / size.x) + way
				var i := to.y * size.x + to.x
				if not Rect2i(Vector2i.ZERO, size).has_point(to) or leaf_of[i] != -1:
					continue
				var further := distance + 1 + int(EDGE * colors[next.x].distance_to(colors[i]))
				if not waiting.has(further):
					waiting[further] = []
				waiting[further].append(Vector2i(i, next.y))
		waiting.erase(distance)
		distance += 1
	var map := Image.create(size.x, size.y, false, Image.FORMAT_L8)
	for i in leaf_of.size():
		var grey := (leaf_of[i] + 0.5) / midribs.size()
		map.set_pixel(i % size.x, i / size.x, Color(grey, grey, grey))
	return map


## A rounded clump of leaves on a stem from the bottom edge, drawn large and
## scaled down. The leaves at the back are darker; each leaf is lighter on
## its upper half, as if lit from above. Clusters of red berries sit among
## the front leaves.
func _berry_leaves() -> Image:
	var size := SIZE * SUPERSAMPLE
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	image.fill(Color(STEM, 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var centre := Vector2(0.5, 0.42) * size
	var radius := 0.36 * size
	_line(image, Vector2(0.5, 1.0) * size, centre, 0.018 * size, STEM)
	for layer in 3:
		for i in 16:
			var at := centre + Vector2.from_angle(rng.randf() * TAU) * radius * sqrt(rng.randf()) * 0.85
			var outward := (at - centre).angle() if at.distance_to(centre) > 1.0 else -PI / 2.0
			var angle := outward + rng.randf_range(-0.5, 0.5)
			var length := rng.randf_range(0.17, 0.24) * size
			var shade := clampi(layer + rng.randi_range(0, 1), 0, LEAVES.size() - 1)
			_line(image, at - Vector2.from_angle(angle) * length * 0.5, at, 0.008 * size, STEM)
			_leaf(image, at, angle, length, length * rng.randf_range(0.42, 0.52), shade)
	for i in 7:
		var at := centre + Vector2.from_angle(rng.randf() * TAU) * radius * sqrt(rng.randf()) * 0.75
		for b in 3:
			_berry(image, at + Vector2.from_angle(rng.randf() * TAU) * 0.025 * size, 0.022 * size)
	image.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
	return image


## A leaf: an ellipse along [param angle], centred on [param at]. Its half
## facing up is a step lighter than [param shade].
func _leaf(image: Image, at: Vector2, angle: float, length: float, width: float, shade: int) -> void:
	var along := Vector2.from_angle(angle)
	var across := along.orthogonal()
	var reach := int(length * 0.5) + 1
	var light := LEAVES[mini(shade + 1, LEAVES.size() - 1)]
	for y in range(maxi(int(at.y) - reach, 0), mini(int(at.y) + reach, image.get_height())):
		for x in range(maxi(int(at.x) - reach, 0), mini(int(at.x) + reach, image.get_width())):
			var offset := Vector2(x, y) - at
			var u := offset.dot(along) / (length * 0.5)
			var v := offset.dot(across) / (width * 0.5)
			# Pointed at the tip, round at the base.
			var taper := 1.0 - maxf(u, 0.0) * 0.35
			if u * u + (v / taper) * (v / taper) > 1.0:
				continue
			image.set_pixel(x, y, light if offset.dot(Vector2.UP) > 0.0 else LEAVES[shade])


func _berry(image: Image, at: Vector2, radius: float) -> void:
	for y in range(maxi(int(at.y - radius), 0), mini(int(at.y + radius) + 1, image.get_height())):
		for x in range(maxi(int(at.x - radius), 0), mini(int(at.x + radius) + 1, image.get_width())):
			var offset := Vector2(x, y) - at
			if offset.length() > radius:
				continue
			var lit := (offset - Vector2(-0.35, -0.35) * radius).length() < radius * 0.35
			image.set_pixel(x, y, BERRY_LIGHT if lit else BERRY)


## A stroke [param width] wide from [param from] to [param to].
func _line(image: Image, from: Vector2, to: Vector2, width: float, color: Color) -> void:
	var steps := int(from.distance_to(to)) + 1
	var half := int(width * 0.5) + 1
	for s in steps + 1:
		var p := from.lerp(to, float(s) / steps)
		for y in range(maxi(int(p.y) - half, 0), mini(int(p.y) + half, image.get_height())):
			for x in range(maxi(int(p.x) - half, 0), mini(int(p.x) + half, image.get_width())):
				if Vector2(x, y).distance_to(p) <= width * 0.5:
					image.set_pixel(x, y, color)
