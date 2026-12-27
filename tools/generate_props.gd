extends SceneTree
## Generates the props in res://assets/mossbrook_props/: steampunk accents
## (gears, pipe pieces, a valve and a boiler) and bushes, and the item models
## in res://assets/mossbrook_items/ (the base item types and the shapes the
## materials are drawn with), modelled in code as flat-shaded low-poly meshes
## and written out as .glb files (docs/design/art-direction.md and
## docs/design/items.md).
##
## The free packs checked had no brass gears or pipes, and their bushes were
## textured leaf cards rather than flat low-poly, so these are made here.
## Models are in metres (1 unit = 1 m) and stand on y = 0. The output is
## deterministic: running the script again rewrites the same models.
##
## Item models have one or more surfaces in [constant TINT] (white), whose
## material is named "tint": an item's tint colour replaces it at run time
## (ItemVisuals), so one model serves every item of a base type.
##
## Each model is an asset of its own (tools/asset_manifest.json,
## docs/design/assets.md), named by its file name. A run builds
## the models named with --only, every one with --all, or else only those
## missing or draft in the manifest; it refuses to overwrite an approved
## model without --force (tools/asset_manifest.gd). Run from the repo root,
## then reimport, and render the model's item icon again when an item model
## changed (tools/render_item_icons.gd):
##
##     godot --headless -s tools/generate_props.gd -- --only amulet
##     godot --headless --import

const AssetManifest := preload("res://tools/asset_manifest.gd")

const OUT_DIR := "res://assets/mossbrook_props/"
const ITEMS_DIR := "res://assets/mossbrook_items/"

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
## The tinted parts of item models: white, in a material named "tint".
const TINT := Color(1, 1, 1)
const TINT_MATERIAL := "tint"
## Item model accents.
const WOOD := Color(0.48, 0.33, 0.2)
## The shelves of the goods rack.
const SHELF := Color(0.6, 0.44, 0.28)
const LEATHER := Color(0.3, 0.2, 0.14)
const GLASS := Color(0.72, 0.84, 0.88)
const CORK := Color(0.62, 0.46, 0.3)
const STONE := Color(0.45, 0.44, 0.42)
const STEM := Color(0.88, 0.86, 0.78)
const CORD := Color(0.66, 0.55, 0.38)
const DIAL := Color(0.9, 0.87, 0.78)

## One SurfaceTool per colour; each becomes a surface of the model's mesh.
var _surfaces: Dictionary = {}


## The props in OUT_DIR.
const PROPS: Array[String] = ["gear_small", "gear_medium", "gear_large", "pipe_straight", "pipe_elbow",
	"pipe_valve", "boiler", "goods_rack", "bush_small", "bush_large", "bush_berries"]
## The item models in ITEMS_DIR: the base item types
## (data/items/base_types.json; the weapons drawn as gear pieces and the
## armour use their gear models, and the tool is a Kenney Survival Kit model)
## and the material shapes (data/items/materials.json). Each is made by its
## _item_<name>().
const ITEMS: Array[String] = ["spear", "gauntlet", "goggles", "amulet", "potion", "gadget",
	"trinket", "food",
	"lump", "stone", "ingot", "cog", "pipe", "crystal", "branch", "mushroom", "moss", "herbs", "reeds",
	"spool", "feather", "dust"]


func _init() -> void:
	var owned := models()
	var manifest: RefCounted = AssetManifest.open()
	var build: Variant = manifest.select("generate_props.gd", owned, OS.get_cmdline_user_args())
	if build == null:
		quit(1)
		return
	var written: Array = []
	for model_name: String in build:
		var path: String = owned[model_name][0]
		var maker := "_" + model_name if model_name in PROPS else "_item_" + model_name
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
		if not _save(path, Callable(self, maker)):
			quit(1)
			return
		written.append(path)
	manifest.record(written, "res://tools/generate_props.gd")
	quit()


## Every model this script makes, by name, to its one file.
static func models() -> Dictionary:
	var out := {}
	for model_name in PROPS:
		out[model_name] = [OUT_DIR + model_name + ".glb"]
	for model_name in ITEMS:
		out[model_name] = [ITEMS_DIR + model_name + ".glb"]
	return out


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


## A wooden rack for goods, 1.8 m wide and open at the front (+z): four posts
## with iron feet, shelves at 0.45 and 0.9 m, and a board along the back.
func _goods_rack() -> void:
	for x: float in [-0.85, 0.85]:
		_cube(WOOD, Vector3(x, 0.65, -0.2), Vector3(0.05, 0.65, 0.05))
		_cube(WOOD, Vector3(x, 0.45, 0.2), Vector3(0.05, 0.45, 0.05))
		for z: float in [-0.2, 0.2]:
			_cube(IRON, Vector3(x, 0.04, z), Vector3(0.065, 0.04, 0.065))
	for y: float in [0.43, 0.88]:
		_cube(SHELF, Vector3(0, y, 0), Vector3(0.92, 0.025, 0.27))
	_cube(SHELF, Vector3(0, 1.18, -0.16), Vector3(0.92, 0.08, 0.02))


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


# --- Item models --------------------------------------------------------------
# Hand-sized, lying on the ground or standing as they would be set down.


## A spear lying along x, 2 m long: a wooden shaft, a brass binding and a
## tinted leaf-shaped head.
func _item_spear() -> void:
	var y := 0.03
	var along_x := Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, y, 0))
	_cylinder(WOOD, along_x, 0.022, -0.95, 0.72, 8)
	_cylinder(IRON, along_x, 0.028, -0.98, -0.94, 8)
	_cylinder(BRASS, along_x, 0.03, 0.68, 0.76, 8)
	var flat := Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(0.9, y - 0.01, 0))
	_prism(TINT, flat, PackedVector2Array([Vector2(-0.15, 0.0), Vector2(-0.05, -0.06),
			Vector2(0.2, 0.0), Vector2(-0.05, 0.06)]), PackedVector2Array(), 0.0, 0.02)


## A gauntlet lying on its palm, fingers along +x: a tinted cuff, hand and
## fingers, with brass knuckle plates. No two parts share a face: the tinted
## cuff starts inside the leather wrist band, so the band's end cap is the
## only surface at the open end, and the front plate stops short of the
## hand's front (coplanar faces of different colours z-fight).
func _item_gauntlet() -> void:
	var along_x := Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 0.07, 0))
	_cylinder(TINT, along_x, 0.07, -0.185, 0.0, 10)
	_cylinder(LEATHER, along_x, 0.075, -0.2, -0.17, 10)
	_cube(TINT, Vector3(0.075, 0.05, 0), Vector3(0.075, 0.04, 0.065))
	for i in 4:
		var z := -0.048 + i * 0.032
		var length := 0.09 - absf(i - 1.5) * 0.015
		_cube(TINT, Vector3(0.15 + length / 2.0, 0.03, z), Vector3(length / 2.0, 0.02, 0.013))
	_cube(TINT, Vector3(0.06, 0.03, 0.0825), Vector3(0.04, 0.02, 0.0175))
	_cube(BRASS, Vector3(0.129, 0.095, 0), Vector3(0.02, 0.008, 0.06))
	_cube(BRASS, Vector3(0.04, 0.095, 0), Vector3(0.02, 0.008, 0.05))


## Goggles standing up, lenses to the front (+z): tinted rims, pale glass, a
## brass bridge and a leather strap round the back.
func _item_goggles() -> void:
	for x in [-0.075, 0.075]:
		var lens := Transform3D(Basis(), Vector3(x, 0.06, 0))
		_ring(TINT, lens, 0.038, 0.058, -0.025, 0.025, 12)
		_cylinder(GLASS, lens, 0.04, -0.01, 0.01, 12)
		_cube(LEATHER, Vector3(x + signf(x) * 0.05, 0.06, -0.08), Vector3(0.012, 0.018, 0.06))
	_cube(BRASS, Vector3(0, 0.07, 0), Vector3(0.025, 0.012, 0.012))
	_cube(LEATHER, Vector3(0, 0.06, -0.15), Vector3(0.14, 0.018, 0.01))


## An amulet lying flat: a brass chain loop and a tinted gem in a brass
## setting. The gem is a little wider than the setting's hole, so it starts
## just above the setting's bottom, or their bottom caps would overlap in one
## plane and z-fight (#71).
func _item_amulet() -> void:
	var flat := Basis(Vector3.RIGHT, -PI / 2.0)
	_ring(BRASS, Transform3D(flat, Vector3(0, 0, -0.06)), 0.085, 0.1, 0.0, 0.012, 16)
	_ring(BRASS, Transform3D(flat, Vector3(0, 0, 0.07)), 0.045, 0.058, 0.0, 0.022, 8)
	_cylinder(TINT, Transform3D(flat, Vector3(0, 0, 0.07)), 0.046, 0.002, 0.03, 8)


## A round flask standing up: tinted contents, a glass neck and a cork.
func _item_potion() -> void:
	_lump(_rng(11), TINT, Vector3(0, 0.072, 0), Vector3(0.067, 0.067, 0.067), 1)
	var up := Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3.ZERO)
	_cylinder(GLASS, up, 0.024, 0.12, 0.2, 8)
	_cylinder(GLASS, up, 0.03, 0.19, 0.205, 8)
	_cylinder(CORK, up, 0.02, 0.205, 0.24, 8)


## A tinted box with a brass gear on its front, a dial on top and a little
## iron antenna.
func _item_gadget() -> void:
	_cube(TINT, Vector3(0, 0.05, 0), Vector3(0.08, 0.05, 0.06))
	_gear(BRASS, Transform3D(Basis(), Vector3(-0.025, 0.05, 0.07)), 0.03, 0.04, 8, 0.0, 0.016)
	_cylinder(IRON, Transform3D(Basis(), Vector3(-0.025, 0.05, 0.06)), 0.008, 0.0, 0.03, 6)
	var up := Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(0.035, 0, 0.0))
	_cylinder(BRASS, up, 0.03, 0.1, 0.11, 10)
	_cylinder(DIAL, up, 0.024, 0.11, 0.113, 10)
	_cylinder(IRON, Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(-0.055, 0, -0.035)), 0.005, 0.1, 0.17, 6)
	_lump(_rng(12), VALVE_RED, Vector3(-0.055, 0.175, -0.035), Vector3.ONE * 0.012, 0)


## A charm: a tinted gem on a brass ring.
func _item_trinket() -> void:
	var up := Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3.ZERO)
	_ring(BRASS, up, 0.028, 0.042, 0.0, 0.014, 10)
	_lump(_rng(13), TINT, Vector3(0, 0.045, 0), Vector3(0.035, 0.035, 0.035), 0)


## Food on a wooden plate: a tinted loaf or helping.
func _item_food() -> void:
	var up := Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3.ZERO)
	_cylinder(WOOD, up, 0.13, 0.0, 0.016, 12)
	_lump(_rng(14), TINT, Vector3(0, 0.055, 0), Vector3(0.09, 0.042, 0.065), 1)


## A tinted lump of clay or ore, with a smaller one beside it.
func _item_lump() -> void:
	var rng := _rng(21)
	_lump(rng, TINT, Vector3(0, 0.06, 0), Vector3(0.1, 0.06, 0.085), 1)
	_lump(rng, TINT, Vector3(0.1, 0.035, 0.05), Vector3(0.045, 0.035, 0.04), 1)


## Two sharp-faceted tinted stones.
func _item_stone() -> void:
	var rng := _rng(22)
	_lump(rng, TINT, Vector3(0, 0.05, 0), Vector3(0.09, 0.05, 0.065), 0)
	_lump(rng, TINT, Vector3(0.09, 0.03, 0.04), Vector3(0.05, 0.03, 0.035), 0)


## A tinted ingot, 0.2 m long along x.
func _item_ingot() -> void:
	var along_x := Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 0.025, 0))
	_prism(TINT, along_x, PackedVector2Array([Vector2(-0.045, -0.025), Vector2(0.045, -0.025),
			Vector2(0.032, 0.025), Vector2(-0.032, 0.025)]), PackedVector2Array(), -0.1, 0.1)


## A small tinted cog standing on edge.
func _item_cog() -> void:
	var at := Transform3D(Basis(), Vector3(0, 0.075, 0))
	_gear(TINT, at, 0.06, 0.075, 10, 0.022, 0.025)


## A short tinted pipe along x, with brass flanges at both ends.
func _item_pipe() -> void:
	var along_x := Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 0.042, 0))
	_cylinder(TINT, along_x, 0.03, -0.13, 0.13, 10)
	for z in [-0.14, 0.12]:
		_cylinder(BRASS, along_x, 0.042, z, z + 0.02, 10)


## A cluster of tinted crystals on a grey stone.
func _item_crystal() -> void:
	_lump(_rng(23), STONE, Vector3(0, 0.03, 0), Vector3(0.09, 0.035, 0.08), 0)
	_crystal(TINT, Vector3(0, 0.02, 0), Vector3(0.1, 1, 0.05), 0.028, 0.16)
	_crystal(TINT, Vector3(0.04, 0.02, 0.03), Vector3(0.6, 1, 0.3), 0.02, 0.1)
	_crystal(TINT, Vector3(-0.04, 0.02, 0.02), Vector3(-0.6, 1, 0.2), 0.018, 0.09)
	_crystal(TINT, Vector3(0.0, 0.02, -0.04), Vector3(0.1, 1, -0.7), 0.016, 0.08)


## A tinted branch lying along x, with a twig and two leaves.
func _item_branch() -> void:
	var along_x := Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 0.025, 0))
	_cylinder(TINT, along_x, 0.025, -0.28, 0.26, 7)
	var twig := Transform3D(Basis(Vector3.UP, PI / 2.0 - 0.6), Vector3(0.05, 0.02, 0))
	_cylinder(TINT, twig, 0.013, 0.0, 0.16, 6)
	var rng := _rng(24)
	_lump(rng, LEAF_LIGHT, Vector3(0.14, 0.02, 0.1), Vector3(0.04, 0.012, 0.025), 0)
	_lump(rng, LEAF_DARK, Vector3(0.3, 0.025, 0.0), Vector3(0.045, 0.012, 0.028), 0)


## Two mushrooms with pale stems and tinted caps.
func _item_mushroom() -> void:
	var rng := _rng(25)
	for m in [[Vector3.ZERO, 1.0], [Vector3(0.07, 0, 0.04), 0.7]]:
		var at: Vector3 = m[0]
		var s: float = m[1]
		_cylinder(STEM, Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), at), 0.016 * s, 0.0, 0.08 * s, 8)
		_lump(rng, TINT, at + Vector3(0, 0.085 * s, 0), Vector3(0.06, 0.03, 0.06) * s, 1)


## A grey stone with tinted moss on top.
func _item_moss() -> void:
	var rng := _rng(26)
	_lump(rng, STONE, Vector3(0, 0.035, 0), Vector3(0.1, 0.035, 0.08), 0)
	_lump(rng, TINT, Vector3(-0.02, 0.07, 0), Vector3(0.07, 0.025, 0.06), 1)
	_lump(rng, TINT, Vector3(0.05, 0.06, 0.03), Vector3(0.045, 0.02, 0.04), 0)


## A bundle of tinted leaves tied with cord, lying along x.
func _item_herbs() -> void:
	var rng := _rng(27)
	for i in 3:
		var z := (i - 1) * 0.035
		_lump(rng, TINT, Vector3(0.03 + absf(z), 0.025, z), Vector3(0.13, 0.022, 0.03), 0)
	_cylinder(WOOD, Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 0.02, 0)), 0.012, -0.18, -0.05, 6)
	_cylinder(CORD, Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 0.025, 0)), 0.028, -0.09, -0.07, 8)


## A bundle of tinted reeds tied with cord, lying along x.
func _item_reeds() -> void:
	for i in 5:
		var z := (i - 2) * 0.014
		var y := 0.013 + (i % 2) * 0.012
		var along_x := Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, y, z))
		_cylinder(TINT, along_x, 0.009, -0.28 + (i % 3) * 0.02, 0.27 - (i % 2) * 0.03, 6)
	_cylinder(CORD, Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 0.022, 0)), 0.022, -0.01, 0.01, 8)


## A wooden spool wound with tinted thread, lying along x.
func _item_spool() -> void:
	var along_x := Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 0.05, 0))
	_cylinder(TINT, along_x, 0.04, -0.045, 0.045, 12)
	for z in [-0.06, 0.045]:
		_cylinder(WOOD, along_x, 0.05, z, z + 0.015, 12)


## A tinted feather lying along x on its quill, the vane a little raised.
## (At least 2 cm tall, so its bounding box is not too thin for the asset
## showcase's overlap check.)
func _item_feather() -> void:
	var flat := Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(0.03, 0.012, 0))
	_prism(TINT, flat, PackedVector2Array([Vector2(-0.12, 0.0), Vector2(-0.05, -0.035),
			Vector2(0.1, -0.025), Vector2(0.16, 0.0), Vector2(0.08, 0.03), Vector2(-0.06, 0.03)]),
			PackedVector2Array(), 0.0, 0.008)
	_cylinder(STEM, Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 0.012, 0)), 0.012, -0.15, 0.17, 6)


## A heap of tinted dust in the hollow of a curled leaf, with grains of it on the leaf and beside it.
func _item_dust() -> void:
	var rng := _rng(28)
	# The leaf: across it goes up to both sides, and along it to its tip. Both of its sides are there, so it has some thickness.
	var rows: Array[Array] = []
	const LONG := 14
	var leaf_high := func(t: float, side: float) -> float:
		return 0.012 + 0.035 * side * side * sin(PI * t) + 0.05 * pow(absf(t - 0.42) / 0.58, 2.5)
	var leaf_wide := func(t: float) -> float: return 0.112 * pow(sin(PI * pow(t, 0.85)), 0.7) + 0.002
	for i in LONG + 1:
		var t := float(i) / LONG
		var wide: float = leaf_wide.call(t)
		var row: Array[Vector3] = []
		for j in 7:
			var side := (j - 3) / 3.0
			var high: float = leaf_high.call(t, side) - (0.003 if j == 3 else 0.0)
			row.append(Vector3(lerpf(-0.13, 0.145, t), high, side * wide * (1.0 + 0.08 * sin(9.0 * t + side))))
		rows.append(row)
	for i in LONG:
		for j in 6:
			var color := Color(0.52, 0.55, 0.24) if j in [2, 3] else Color(0.42, 0.47, 0.19)
			var a: Vector3 = rows[i][j]
			var b: Vector3 = rows[i][j + 1]
			var c: Vector3 = rows[i + 1][j + 1]
			var d: Vector3 = rows[i + 1][j]
			_quad(color, a, b, c, d)
			var under := Vector3.DOWN * 0.004
			_quad(color, d + under, c + under, b + under, a + under)
	_cylinder(WOOD, Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 0.033, 0)), 0.005, -0.18, -0.12, 5)
	# The heap: high in the middle, uneven, and flat at its edge.
	var rings: Array[Array] = []
	const ROUND := 18
	for i in 6:
		var far := i / 5.0
		var ring: Array[Vector3] = []
		for j in ROUND:
			var way := TAU * j / ROUND
			var out := far * (1.0 + 0.1 * sin(3.0 * way + 1.0) + rng.randf_range(-0.03, 0.03))
			var at := Vector2(cos(way) * out * 0.085 - 0.01, sin(way) * out * 0.066)
			var t := (at.x + 0.13) / 0.275
			var high := 0.066 * pow(cos(0.5 * PI * far), 1.3) * (1.0 + 0.07 * sin(2.0 * way)) + (rng.randf_range(-0.0015, 0.0015) if i in [1, 2, 3, 4] else 0.0)
			# At its edge it lies on the leaf.
			ring.append(Vector3(at.x, lerpf(0.016, leaf_high.call(t, at.y / leaf_wide.call(t)) + 0.0005, far * far) + high, at.y))
		rings.append(ring)
	for i in 5:
		for j in ROUND:
			var next := (j + 1) % ROUND
			_quad(TINT, rings[i][j], rings[i][next], rings[i + 1][next], rings[i + 1][j])
	for i in 26:
		var way := rng.randf() * TAU
		var out := rng.randf_range(0.7, 1.35)
		var x := cos(way) * out * 0.085 - 0.01
		var z := sin(way) * out * 0.066
		_lump(rng, TINT, Vector3(x, 0.018 + 0.035 * pow(absf(z) / 0.112, 2.0) + 0.05 * pow(absf(x + 0.02) / 0.18, 2.5), z), Vector3.ONE * rng.randf_range(0.003, 0.0065), 0)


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


## A six-sided crystal: a prism from [param base] along [param direction]
## for 70% of [param length], then a point.
func _crystal(color: Color, base: Vector3, direction: Vector3, radius: float, length: float) -> void:
	var axis := direction.normalized()
	var side := axis.cross(Vector3.FORWARD if absf(axis.z) < 0.9 else Vector3.RIGHT).normalized()
	var other := axis.cross(side)
	var top := base + axis * length * 0.7
	var tip := base + axis * length
	var ring: Array[Vector3] = []
	for i in 6:
		var a := TAU * i / 6.0
		ring.append(side * cos(a) * radius + other * sin(a) * radius)
	for i in 6:
		var p := ring[i]
		var q := ring[(i + 1) % 6]
		var faces_out := (q - p).cross(axis).dot(p + q) > 0.0
		if faces_out:
			_quad(color, base + p, base + q, top + q, top + p)
			_tri(color, top + p, top + q, tip)
		else:
			_quad(color, base + p, top + p, top + q, base + q)
			_tri(color, top + p, tip, top + q)
		if faces_out:
			_tri(color, base, base + q, base + p)
		else:
			_tri(color, base, base + p, base + q)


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


## An axis-aligned box around [param centre], [param half] each way.
func _cube(color: Color, centre: Vector3, half: Vector3) -> void:
	_box(color, Transform3D(Basis(), centre), Vector3(-half.x, 0, -half.z), Vector3(half.x, 0, half.z), half.y)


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


func _save(path: String, build: Callable) -> bool:
	var model_name := path.get_file().get_basename()
	_surfaces.clear()
	build.call()
	var mesh := ArrayMesh.new()
	for color: Color in _surfaces:
		var st: SurfaceTool = _surfaces[color]
		st.index()
		st.commit(mesh)
		var material := StandardMaterial3D.new()
		if color == TINT:
			material.resource_name = TINT_MATERIAL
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
		err = doc.write_to_filesystem(state, path)
	root.free()
	if err != OK:
		push_error("could not write %s: %s" % [path, error_string(err)])
		return false
	print("wrote ", path)
	return true
