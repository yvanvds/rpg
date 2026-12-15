extends SceneTree
## Paints the stand-in textures of the procedural trees and bushes
## (docs/DESIGN.md, "Trees and foliage") into res://assets/trees/textures/:
## a tiling bark and RGBA leaf clumps, the stem at the bottom, the kind of
## image the AI asset pipeline is to make for trees later. They are drawn
## here in flat, painted steps of the foliage palette so that
## tools/generate_trees.gd has something of our own to build with.
##
## - bark: 256 x 256, tiles both ways; ridges running up the trunk, in
##   four browns.
## - leaves: 256 x 256; a rounded clump of broad leaves on a stem, in teal-
##   leaning greens, lighter at the top.
## - berry_leaves: the same clump with red berries among the leaves.
##
## Each texture's .import file gets mipmaps (and, for the leaves, mipmaps
## that keep their alpha-test coverage), so Godot imports it for 3D.
##
## The output is deterministic. Each texture is an asset of its own
## (tools/asset_manifest.json): a run builds the textures named with
## --only, every one with --all, or else those missing or draft; it refuses
## to overwrite an approved one without --force. Run from the repo root,
## then import:
##
##     godot --headless -s tools/generate_tree_textures.gd -- --only leaves
##     godot --headless --import

const AssetManifest := preload("res://tools/asset_manifest.gd")

const OUT_DIR := "res://assets/trees/textures/"
const SIZE := 256
## Leaves are drawn this many times larger and scaled down, for soft edges.
const SUPERSAMPLE := 3

const BARK: Array[Color] = [Color(0.2, 0.15, 0.11), Color(0.3, 0.22, 0.16), Color(0.4, 0.31, 0.22),
	Color(0.5, 0.41, 0.3)]
## Foliage greens that lean teal (docs/DESIGN.md, "Art direction"), dark to
## light.
const LEAVES: Array[Color] = [Color(0.16, 0.33, 0.24), Color(0.24, 0.45, 0.31), Color(0.34, 0.56, 0.35),
	Color(0.48, 0.66, 0.4)]
const STEM := Color(0.3, 0.24, 0.15)
const BERRY := Color(0.68, 0.13, 0.18)
const BERRY_LIGHT := Color(0.9, 0.45, 0.42)

const TEXTURES: Array[String] = ["bark", "leaves", "berry_leaves"]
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
		var image: Image = call("_" + id)
		var path: String = owned[id][0]
		var err := image.save_png(path)
		if err != OK:
			push_error("generate_tree_textures.gd: could not write %s: %s" % [path, error_string(err)])
			quit(1)
			return
		_set_import_params(path, id != "bark")
		print("generate_tree_textures.gd: wrote %s" % path)
		written.append(path)
	manifest.record(written, "res://tools/generate_tree_textures.gd")
	quit()


## Sets the import parameters of [param path] in its .import file, made if
## missing, before Godot imports it: mipmaps, for textures seen at a
## distance in 3D; and for a cut-out ([param cutout]), mipmaps that keep the
## share of texels above the shader's alpha_cutoff, so the leaves don't thin
## out with distance.
static func _set_import_params(path: String, cutout: bool) -> void:
	var import := ConfigFile.new()
	import.load(path + ".import")
	import.set_value("remap", "importer", "texture")
	import.set_value("remap", "type", "CompressedTexture2D")
	import.set_value("params", "mipmaps/generate", true)
	import.set_value("params", "mipmaps/preserve_alpha_test_coverage", cutout)
	import.set_value("params", "mipmaps/alpha_test_threshold", ALPHA_CUTOFF)
	import.save(path + ".import")


## Every texture this script makes, by id, to its one file.
static func textures() -> Dictionary:
	var out := {}
	for id in TEXTURES:
		out[id] = [OUT_DIR + id + ".png"]
	return out


## Bark: seamless noise stretched up the trunk into ridges, in flat steps.
func _bark() -> Image:
	var noise := FastNoiseLite.new()
	noise.seed = 11
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.05
	noise.fractal_octaves = 3
	# Wide and short, then stretched to square: the ridges run up the trunk.
	var image: Image = noise.get_seamless_image(SIZE, SIZE / 8)
	image.convert(Image.FORMAT_RGBA8)
	image.resize(SIZE, SIZE, Image.INTERPOLATE_CUBIC)
	var detail := FastNoiseLite.new()
	detail.seed = 12
	detail.frequency = 0.08
	var grain: Image = detail.get_seamless_image(SIZE, SIZE)
	for y in SIZE:
		for x in SIZE:
			var value := image.get_pixel(x, y).r * 0.8 + grain.get_pixel(x, y).r * 0.2
			var step := clampi(int(value * BARK.size()), 0, BARK.size() - 1)
			image.set_pixel(x, y, BARK[step])
	return image


func _leaves() -> Image:
	return _clump(false)


func _berry_leaves() -> Image:
	return _clump(true)


## A rounded clump of leaves on a stem from the bottom edge, drawn large and
## scaled down. The leaves at the back are darker; each leaf is lighter on
## its upper half, as if lit from above. With [param berries], clusters of
## red berries sit among the front leaves.
func _clump(berries: bool) -> Image:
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
	if berries:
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
