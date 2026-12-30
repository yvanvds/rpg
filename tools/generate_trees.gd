extends SceneTree
## Builds the procedural trees and bushes (docs/design/trees-and-foliage.md)
## with Cosmo Tree Gen (addons/cosmo_tree_gen/): one species per data file in
## res://data/trees/, written to res://assets/trees/<id>.scn.
##
## A species file names the generator's parameters (the addon's
## CosmoTrunkParams, CosmoBranchLevel and CosmoFoliageParams properties, by
## name) and the two materials: the bark in the prop shader
## (scenes/world/painterly_prop.gdshader) and the leaf cards in the foliage
## shader (scenes/world/painterly_foliage.gdshader). Its keys:
##
## - [code]name[/code]: the root node's name.
## - [code]seed[/code]: the generator's noise seed; the same file and seed
##   always make the same tree.
## - [code]bark_material[/code], [code]leaf_material[/code]: res:// paths.
## - [code]texel_density[/code]: bark texels per metre.
## - [code]bark_brightness[/code] (optional): [darkest, brightest], how far
##   the bark differs from tree to tree, times its texture's colour; each
##   placed tree gets its own value between them
##   (scripts/world/procedural_tree.gd). Without it every tree is alike.
## - [code]takes_leaf_palette[/code] (default false): true for a tree whose
##   leaves take the colours of the forest it stands in
##   (scripts/world/leaf_palette.gd). Its leaf material's [code]leaf_light[/code]
##   must then say how light the leaves of its texture are.
## - [code]create_trunk[/code] (default true): false for a bush of leaves
##   only.
## - [code]lod_trunk_share[/code] (optional): the trunk's share of each
##   LOD's triangles.
## - [code]trunk[/code]: CosmoTrunkParams; its [code]roots[/code] is a
##   branch level.
## - [code]branch_levels[/code]: CosmoBranchLevel each, from the trunk out.
## - [code]foliage[/code]: CosmoFoliageParams; [code]type[/code] is
##   "none", "icospheres" or "leaves".
## - A curve of the generator ([code]length_curve[/code],
##   [code]leaf_size_curve[/code]) is a list of points, [[0, 1], [1, 0.3]],
##   with straight lines between them.
## - [code]leaves_lie[/code] (optional): 0 to 1, how far every leaf card is
##   turned about its own stem to lie flat, for a tree whose branches spread
##   their leaves in layers. Not with [code]leaf_double[/code]: both cards
##   would come to lie in one plane.
## - [code]hollow[/code] (optional): a hollow trunk that is open at the foot,
##   in metres: [code]height[/code] and [code]width[/code] of the opening,
##   [code]wall[/code], how thick the wood is, and [code]facing[/code], the
##   way it looks, in degrees round the trunk; its inside has the bark material's
##   neighbour [code]material[/code]. The collider is then open too: one can go in.
##   It can also have [code]through[/code], a second opening with a [code]height[/code] and a [code]width[/code] of its own,
##   [code]turn[/code] degrees on from the first; [code]arch[/code] (default 0.7), how much an opening narrows on its way up, where 1.4
##   is a cleft; and [code]broken[/code], for a trunk that broke off: 0 to 1, how far down its splinters go. That one is
##   open to the sky.
## - [code]like[/code] (optional): the id of another species, whose settings it has where it has none of its own. With the same
##   seed it is the same tree.
## - [code]ivy[/code] (optional): ivy up its trunk, as a surface of its own, "ivy": its leaf [code]material[/code], up to which
##   [code]height[/code] it climbs, in how many [code]strands[/code], and the [code]size[/code] of a clump of leaves, in metres.
## - [code]buttresses[/code] (optional): roots like walls round the foot of the trunk (#412), between which one can walk: how many there are
##   ([code]count[/code]), how far they [code]reach[/code] from the trunk's middle, their [code]height[/code] at the trunk, how [code]thick[/code]
##   they are there, and the [code]depth[/code] to which they stand in the ground, in metres; and which share of them [code]forks[/code]. They are solid
##   as they are drawn. None stands before the opening of a hollow trunk.
## - [code]hangs[/code] (optional): what hangs from the branches (#412), as surfaces of their own, "hang_0" and so on; a list of cards with a
##   [code]material[/code] whose pictures hang from their feet, how many there are ([code]count[/code]), how long and how wide one is
##   ([code]size[/code], [code]wide[/code]), and from which height to which it can hang ([code]from[/code], [code]to[/code]), in metres. None comes
##   lower than [code]clear[/code].
## - [code]fronds[/code] (optional): a crown of fronds on the trunk's tip, instead of leaf cards (#412): how many ([code]count[/code]), how
##   [code]long[/code] they are, in metres, how [code]wide[/code], as a share of that, how steeply they [code]rise[/code] and how far they bend over to
##   their tips ([code]droop[/code]), in degrees. The leaf material has a frond on each clump.
## - [code]legs[/code], [code]shimmer[/code] and [code]drops[/code] (optional): what only the magical trees have (#455), as tools/tree_wonders.gd says. One with legs is solid as it is drawn, and
##   its hangs hang from those too.
## - [code]coil[/code] (optional): a trunk wound like a corkscrew (#456), of which tools/tree_wonders.gd has the settings too.
## - [code]lamp[/code] (optional): the knot on the tip of a lamp tree, and the arms round it (#458), of which it has them too. The knot is a surface of its own, "lamp".
## - [code]machine[/code] (optional): an old machine that the tree grew round (#456), as tools/tree_machines.gd says: a surface "metal", solid where one can reach it, and lips in the bark round it.
##   Its bark material then has to say with [code]verdigris[/code] how green the bark is below those.
## - [code]snapped[/code] (optional): for a dead tree, whose trunk and boughs broke off: how far the splinters of what is thicker than
##   a twig stand out, against how thick it is there.
## - [code]winds[/code] (optional): a trunk that winds on its way up, in soft curves (#439), with all that grows on it: how far to a side
##   ([code]by[/code]) and how many metres up from one curve to the next ([code]each[/code]). The generator's [code]wobble[/code] has corners when it is large.
## - [code]storeys[/code] (optional): a crown in flat layers above each other with air between them (#414): how many metres up the lowest is
##   ([code]from[/code]) and each next one above it ([code]each[/code]), and how [code]flat[/code] they are, 0 to 0.8. Best with
##   [code]leaves_lie[/code].
## - [code]fan[/code] (optional): a flat tree like a fan, with holes in it, instead of what the generator makes (#457): its keys are in
##   tools/windharp_shape.gd. Its [code]trunk[/code], [code]branch_levels[/code] and [code]foliage[/code] are empty then.
## - [code]bare_above[/code] (optional): a crown that died back from its top (#439): about so many metres up its leaves end, and its branches go on.
## - [code]collision_max_height[/code] (optional): a trimesh collider on
##   the trunk and roots up to this height, in metres; none without it.
## - [code]solid_as_drawn[/code] (default false): for [TreeField], which else gives a tree a solid trunk that goes round its roots (#413). A hollow
##   one, and one with buttresses, is so without saying it.
##
## After the generator, the tool maps the bark round each trunk and branch in
## whole repeats, and tapers each branch's underside into its parent. Twigs get
## half the sides of a branch, and the bark gets tangents when its material has a
## normal map.
##
## The tree has three LODs (<Part>_LOD0 to _LOD2, from the addon's LOD
## ratios), whose visibility ranges swap them at 50 and 100 m. The addon's
## own export (export_gltf) runs only in the editor, and a .glb can't keep
## our shader materials, so the tree is saved as a Godot scene with its
## meshes in it and the materials linked. The same species always makes
## the same meshes, but the file's bytes differ from build to build: Godot
## gives a saved scene's nodes and links random ids. No impostor is baked:
## that needs a renderer, and the trees' last LOD stays in view.
##
## Each species is an asset of its own (tools/asset_manifest.json), named
## by its data file: a run builds the species named with --only, every one
## with --all, or else those missing or draft; it refuses to overwrite an
## approved one without --force. The materials' textures must be imported
## first. Run from the repo root:
##
##     godot --headless -s tools/generate_trees.gd -- --only oak
##     godot --headless --import

const AssetManifest := preload("res://tools/asset_manifest.gd")
const WindharpShape := preload("res://tools/windharp_shape.gd")
const MeshUtils := preload("res://addons/cosmo_tree_gen/core/mesh_utils.gd")
const TreeWonders := preload("res://tools/tree_wonders.gd")
const TreeMachines := preload("res://tools/tree_machines.gd")

const DATA_DIR := "res://data/trees/"
const OUT_DIR := "res://assets/trees/"
const LOD_COUNT := 3

## How far down its parent a branch's underside starts, in radii of the
## branch (_taper_joins), and how close under the parent's bark a first ring
## may come: the share of the way from the parent's axis to its surface.
const HEEL_DROP := 2.0
const HEEL_DEPTH := 0.9

## A branch that is thinner than this at its foot, in metres (its radius), gets half the sides, when it has more than
## six of them.
const TWIG := 0.06
## From this radius on, in metres, what broke off a "snapped" tree has splinters.
const SNAPS_FROM := 0.03
## Branches that are thinner than this, their radius in metres, are not in a LOD: less than a pixel wide from there.
const UNSEEN: Array[float] = [0.0, 0.03, 0.06]
## The sides and rows of a hollow trunk in each LOD, and in the collider.
const HOLLOW_SIDES: Array[int] = [26, 16, 8]
const HOLLOW_ROWS: Array[int] = [14, 8, 4]
const HOLLOW_KEYS: Array[String] = ["height", "width", "wall", "facing", "material"]
## What is solid of a trunk that one can walk into is open up to so many metres, and so far to both sides of the middle: a head may touch the arch over it.
const DOOR := Vector2(0.62, 2.4)
const THROUGH_KEYS: Array[String] = ["height", "width", "turn"]
## A trunk that broke has so many times as many sides, for its splinters, and a row each so many metres above its opening in each LOD.
const SPLINTERED := 2
const BROKEN_ROWS: Array[float] = [0.3, 0.6, 1.2]

## Metres along a strand of ivy from one clump of leaves to the next; and for each LOD, of how many clumps one is there, and how much larger.
const IVY_STEP := 0.3
const IVY_LODS: Array[Vector2] = [Vector2(1, 1.0), Vector2(2, 1.4), Vector2(4, 1.9)]
const IVY_KEYS: Array[String] = ["material", "height", "strands", "size"]

const BUTTRESS_KEYS: Array[String] = ["count", "reach", "height", "thick", "depth", "forks"]
## The rows along a buttress in each LOD, and across it: how far up each is, from its foot in the ground to its top, and how thick it is there.
const BUTTRESS_ROWS: Array[int] = [12, 7, 4]
const BUTTRESS_ACROSS: Array[Array] = [
	[Vector2(0.0, 2.1), Vector2(0.28, 1.5), Vector2(0.45, 1.12), Vector2(0.75, 0.9), Vector2(0.95, 0.66), Vector2(1.0, 0.0)],
	[Vector2(0.0, 2.1), Vector2(0.36, 1.3), Vector2(0.92, 0.72), Vector2(1.0, 0.0)],
	[Vector2(0.0, 2.1), Vector2(0.5, 1.05), Vector2(1.0, 0.0)],
]
const HANG_KEYS: Array[String] = ["material", "count", "size", "wide", "from", "to", "clear"]
const WIND_KEYS: Array[String] = ["by", "each"]
const STOREY_KEYS: Array[String] = ["from", "each", "flat"]
## No flatter than this: all of a storey would come to lie in one plane.
const FLATTEST := 0.8
const CARD_FLATTER := 0.6
## A trunk that winds has so many times as many rings; how far up it stands straight, as a share of a curve; and how far over and under its height a crown ends that died back, in metres.
const MORE_RINGS := 3
const STRAIGHT := 0.4
const RAGGED := 1.6
const FROND_KEYS: Array[String] = ["count", "long", "wide", "rise", "droop"]
## How many pieces a frond has in each LOD, and which share of the fronds is there.
const FROND_PIECES: Array[int] = [8, 5, 3]
const FROND_SHARE: Array[float] = [1.0, 1.0, 0.6]

## A LOD whose cards are more than so many times as large as LOD0's shows all clumps of its leaf texture on each.
const ALL_CLUMPS_FROM := 1.4

## How far a leaf material's leaf_light may be off, as a share of what its texture has.
const LEAF_LIGHT_OFF := 0.05

const FOLIAGE_TYPES := {"none": 0, "icospheres": 1, "leaves": 2}
## The top-level keys of a species file, and whether each is required.
const KEYS := {
	"_comment": false, "name": true, "seed": true, "bark_material": true, "leaf_material": true,
	"texel_density": true, "bark_brightness": false, "takes_leaf_palette": false,
	"create_trunk": false, "lod_trunk_share": false, "trunk": true,
	"branch_levels": true, "foliage": true, "leaves_lie": false, "hollow": false, "collision_max_height": false,
	"solid_as_drawn": false, "like": false, "ivy": false, "snapped": false, "buttresses": false, "hangs": false, "fronds": false,
	"winds": false, "storeys": false, "fan": false, "bare_above": false, "legs": false, "shimmer": false, "drops": false,
	"coil": false, "machine": false, "lamp": false,
}


func _init() -> void:
	var owned := species()
	var manifest: RefCounted = AssetManifest.open()
	var build_ids: Variant = manifest.select("generate_trees.gd", owned, OS.get_cmdline_user_args())
	if build_ids == null:
		quit(1)
		return
	var written: Array = []
	for id: String in build_ids:
		var data := read_species(DATA_DIR + id + ".json")
		if not data.errors.is_empty():
			for error: String in data.errors:
				printerr("generate_trees.gd: %s: %s" % [id, error])
			quit(1)
			return
		var started := Time.get_ticks_msec()
		var tree := build(data.species)
		var path: String = owned[id][0]
		var scene := PackedScene.new()
		var err := scene.pack(tree)
		if err == OK:
			err = ResourceSaver.save(scene, path, ResourceSaver.FLAG_COMPRESS)
		var triangles := lod_triangles(tree)
		tree.free()
		if err != OK:
			printerr("generate_trees.gd: could not write %s: %s" % [path, error_string(err)])
			quit(1)
			return
		print("generate_trees.gd: wrote %s in %d ms, triangles per LOD %s" % [
			path, Time.get_ticks_msec() - started, triangles])
		written.append(path)
	manifest.record(written, "res://tools/generate_trees.gd")
	quit()


## Every species, by id (its data file's name), to its one file.
static func species() -> Dictionary:
	var out := {}
	var files := Array(DirAccess.get_files_at(DATA_DIR))
	files.sort()
	for file: String in files:
		if file.get_extension() == "json":
			out[file.get_basename()] = [OUT_DIR + file.get_basename() + ".scn"]
	return out


## What the species file at [param path] says, with what it takes from the one it
## is "like", as {"data", "errors": why there is none}.
static func species_data(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		return {"data": {}, "errors": ["%s is not a JSON object" % path] as Array[String]}
	var data: Dictionary = parsed
	if data.has("like"):
		var like := path.get_base_dir().path_join("%s.json" % data.like)
		var other: Variant = JSON.parse_string(FileAccess.get_file_as_string(like)) if FileAccess.file_exists(like) else null
		if not other is Dictionary:
			return {"data": {}, "errors": ["like: there is no species %s" % data.like] as Array[String]}
		data = data.merged(other)
	return {"data": data, "errors": [] as Array[String]}


## The species file at [param path] as {"species": a CosmoTreePreset with
## the file's "name", "seed", "bark_brightness", "takes_leaf_palette" and
## "collision_max_height" as metadata,
## "errors": what is wrong with the file}.
static func read_species(path: String) -> Dictionary:
	var said := species_data(path)
	var errors: Array[String] = said.errors
	if not errors.is_empty():
		return {"species": null, "errors": errors}
	var data: Dictionary = said.data
	for key: String in KEYS:
		if KEYS[key] and not data.has(key):
			errors.append("missing \"%s\"" % key)
	for key: String in data:
		if not KEYS.has(key):
			errors.append("unknown key \"%s\"" % key)
	if not errors.is_empty():
		return {"species": null, "errors": errors}

	var preset := CosmoTreePreset.new()
	preset.set_meta(&"name", str(data.name))
	preset.set_meta(&"seed", int(data.seed))
	preset.set_meta(&"collision_max_height", float(data.get("collision_max_height", 0.0)))
	preset.set_meta(&"bark_brightness", _brightness_range(data.get("bark_brightness", [1.0, 1.0]), errors))
	preset.set_meta(&"takes_leaf_palette", data.get("takes_leaf_palette", false) == true)
	preset.set_meta(&"leaves_lie", float(data.get("leaves_lie", 0.0)))
	preset.set_meta(&"snapped", float(data.get("snapped", 0.0)))
	preset.set_meta(&"hollow", _with_material("hollow", data.get("hollow"), HOLLOW_KEYS, errors))
	_check_openings(preset.get_meta(&"hollow"), errors)
	preset.set_meta(&"ivy", _with_material("ivy", data.get("ivy"), IVY_KEYS, errors))
	preset.set_meta(&"buttresses", _with_material("buttresses", data.get("buttresses"), BUTTRESS_KEYS, errors))
	preset.set_meta(&"fronds", _with_material("fronds", data.get("fronds"), FROND_KEYS, errors))
	preset.set_meta(&"winds", _with_material("winds", data.get("winds"), WIND_KEYS, errors))
	preset.set_meta(&"storeys", _with_material("storeys", data.get("storeys"), STOREY_KEYS, errors))
	preset.set_meta(&"shimmer", _with_material("shimmer", data.get("shimmer"), TreeWonders.SHIMMER_KEYS, errors))
	preset.set_meta(&"drops", _with_material("drops", data.get("drops"), TreeWonders.DROP_KEYS, errors))
	if data.has("legs") and not TreeWonders.wrong_with(data.legs).is_empty():
		errors.append(TreeWonders.wrong_with(data.legs))
	elif data.has("shimmer") and not data.has("legs"):
		errors.append("shimmer: only a tree with legs has an arch for it")
	preset.set_meta(&"legs", data.get("legs", {}))
	preset.set_meta(&"coil", _with_material("coil", data.get("coil"), TreeWonders.COIL_KEYS, errors))
	preset.set_meta(&"lamp", _with_material("lamp", data.get("lamp"), TreeWonders.LAMP_KEYS, errors))
	if data.has("coil") and data.has("legs"):
		errors.append("coil: a tree stands on that or on legs, not on both")
	if data.has("machine") and not TreeMachines.wrong_with(data.machine).is_empty():
		errors.append(TreeMachines.wrong_with(data.machine))
	preset.set_meta(&"machine", data.get("machine", {}))
	preset.set_meta(&"fan", data.get("fan", {}))
	if data.has("fan") and WindharpShape.problem(data.fan) != "":
		errors.append(WindharpShape.problem(data.fan))
	if data.has("bare_above") and not data.bare_above is float:
		errors.append("bare_above: %s is not a number" % JSON.stringify(data.bare_above))
	preset.set_meta(&"bare_above", data.bare_above if data.get("bare_above") is float else INF)
	var hangs: Array[Dictionary] = []
	for hang: Variant in data.get("hangs", []):
		hangs.append(_with_material("hangs[%d]" % hangs.size(), hang, HANG_KEYS, errors))
	preset.set_meta(&"hangs", hangs)
	preset.texel_density = float(data.texel_density)
	preset.create_trunk = bool(data.get("create_trunk", true))
	if data.has("lod_trunk_share"):
		preset.lod_trunk_share = float(data.lod_trunk_share)
	for key: String in ["bark_material", "leaf_material"]:
		var material: Variant = load(data[key]) if ResourceLoader.exists(data[key]) else null
		if not material is ShaderMaterial or (material as ShaderMaterial).get_shader_parameter(&"albedo_texture") == null:
			errors.append("%s: %s is not a shader material with an albedo_texture (import the textures first)" % [
				key, data[key]])
		elif key == "bark_material":
			preset.trunk_material = material
		else:
			preset.foliage_material = material
			if preset.get_meta(&"takes_leaf_palette"):
				_check_leaf_light(material, errors)

	var trunk_data: Dictionary = data.trunk if data.trunk is Dictionary else {}
	preset.trunk_params = CosmoTrunkParams.new()
	if trunk_data.has("roots"):
		preset.trunk_params.roots = _branch_level(trunk_data.roots, "trunk.roots", errors)
	_set_properties(preset.trunk_params, trunk_data, "trunk", errors, ["roots"])

	var levels: Array[CosmoBranchLevel] = []
	var level_data: Array = data.branch_levels if data.branch_levels is Array else []
	for i in level_data.size():
		levels.append(_branch_level(level_data[i], "branch_levels[%d]" % i, errors))
	preset.branch_levels = levels

	var foliage_data: Dictionary = data.foliage if data.foliage is Dictionary else {}
	preset.foliage_params = CosmoFoliageParams.new()
	if foliage_data.has("type"):
		if not FOLIAGE_TYPES.has(foliage_data.type):
			errors.append("foliage.type: \"%s\" is not one of %s" % [foliage_data.type, FOLIAGE_TYPES.keys()])
		else:
			preset.foliage_params.type = FOLIAGE_TYPES[foliage_data.type]
	_set_properties(preset.foliage_params, foliage_data, "foliage", errors, ["type"])
	return {"species": preset if errors.is_empty() else null, "errors": errors}


## [param value], [darkest, brightest], as a Vector2.
static func _brightness_range(value: Variant, errors: Array[String]) -> Vector2:
	if value is Array and value.size() == 2 and value[0] is float and value[1] is float \
			and 0.0 < value[0] and value[0] <= value[1]:
		return Vector2(value[0], value[1])
	errors.append("bark_brightness: %s is not [darkest, brightest], two numbers above 0" % JSON.stringify(value))
	return Vector2.ONE


## [param value], what a species has as [param named] ("hollow", "ivy"), with all [param keys] and the material that they name loaded; empty without one.
static func _with_material(named: String, value: Variant, keys: Array[String], errors: Array[String]) -> Dictionary:
	if value == null:
		return {}
	var given: Dictionary = value if value is Dictionary else {}
	for key in keys:
		if not given.has(key) or (key != "material" and not given[key] is float):
			errors.append("%s: it needs a \"%s\"" % [named, key])
			return {}
	if "material" not in keys:
		return given
	var material: Variant = load(given.material) if ResourceLoader.exists(given.material) else null
	if not material is Material:
		errors.append("%s.material: %s is not a material" % [named, given.material])
		return {}
	return given.merged({"material": material}, true)


## Reports what is wrong with what a [param hollow] can have beside what it needs.
static func _check_openings(hollow: Dictionary, errors: Array[String]) -> void:
	for key: String in hollow:
		if key not in HOLLOW_KEYS + (["through", "arch", "broken"] as Array[String]):
			errors.append("hollow: unknown \"%s\"" % key)
	for key: String in ["arch", "broken"]:
		if hollow.has(key) and not hollow[key] is float:
			errors.append("hollow.%s: %s is not a number" % [key, JSON.stringify(hollow[key])])
	if hollow.has("through") and not (hollow.through is Dictionary
			and THROUGH_KEYS.all(func(key: String) -> bool: return hollow.through.get(key) is float)):
		errors.append("hollow.through: it needs a \"height\", a \"width\" and a \"turn\"")


## Reports a leaf [param material] whose [code]leaf_light[/code] is not that of its texture.
static func _check_leaf_light(material: ShaderMaterial, errors: Array[String]) -> void:
	var is_light := leaf_light(material)
	var says: Variant = material.get_shader_parameter(&"leaf_light")
	if not says is float or absf(says - is_light) > LEAF_LIGHT_OFF * is_light:
		errors.append("leaf_material: %s needs leaf_light %.3f, not %s, for takes_leaf_palette" % [
			material.resource_path, is_light, says])


## The mean luminance, linear, of the leaves in the texture of [param material] times its tint.
static func leaf_light(material: ShaderMaterial) -> float:
	var image := (material.get_shader_parameter(&"albedo_texture") as Texture2D).get_image()
	if image.is_compressed():
		image.decompress()
	var tint_of: Variant = material.get_shader_parameter(&"tint")
	var tint: Color = (tint_of as Color).srgb_to_linear() if tint_of is Color else Color.WHITE
	var sum := 0.0
	var count := 0
	for y in range(0, image.get_height(), 4):
		for x in range(0, image.get_width(), 4):
			var pixel := image.get_pixel(x, y)
			if pixel.a > 0.5:
				sum += (pixel.srgb_to_linear() * tint).get_luminance()
				count += 1
	return sum / maxi(count, 1)


static func _branch_level(value: Variant, where: String, errors: Array[String]) -> CosmoBranchLevel:
	var level := CosmoBranchLevel.new()
	if not value is Dictionary:
		errors.append("%s is not an object" % where)
		return level
	_set_properties(level, value, where, errors)
	return level


## Sets each of [param values] on [param resource] by its property name,
## numbers as the property's int or float; reports unknown names and wrong
## types in [param errors]. [param skip] are handled by the caller.
static func _set_properties(resource: Resource, values: Dictionary, where: String, errors: Array[String],
		skip: Array = []) -> void:
	# The script's own list: the resource's hides the parameters of the
	# other foliage types (CosmoFoliageParams._validate_property).
	var types := {}
	for property in (resource.get_script() as Script).get_script_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			types[property.name] = property.type
	for key: String in values:
		if key in skip:
			continue
		if not types.has(key):
			errors.append("%s: unknown parameter \"%s\"" % [where, key])
			continue
		var value: Variant = values[key]
		match types[key]:
			TYPE_INT when value is float and value == floorf(value):
				resource.set(key, int(value))
			TYPE_FLOAT when value is float:
				resource.set(key, value)
			TYPE_BOOL when value is bool:
				resource.set(key, value)
			TYPE_VECTOR3 when value is Array and value.size() == 3:
				resource.set(key, Vector3(value[0], value[1], value[2]))
			TYPE_OBJECT when _is_curve(value):
				resource.set(key, _curve(value))
			_:
				errors.append("%s.%s: %s is not a %s" % [where, key, JSON.stringify(value), type_string(types[key])])


static func _is_curve(value: Variant) -> bool:
	return value is Array and value.size() > 1 and value.all(func(point: Variant) -> bool:
		return point is Array and point.size() == 2 and point[0] is float and point[1] is float)


static func _curve(points: Array) -> Curve:
	var curve := Curve.new()
	curve.max_value = maxf(1.0, points.map(func(point: Array) -> float: return point[1]).max())
	for point: Array in points:
		curve.add_point(Vector2(point[0], point[1]), 0.0, 0.0, Curve.TANGENT_LINEAR, Curve.TANGENT_LINEAR)
	return curve


## The tree of [param species] (from [method read_species]): a
## [ProceduralTree] with the LOD meshes and, with a collision_max_height, the
## trunk's collider, each owned by the root so the scene packs them.
static func build(species: CosmoTreePreset) -> ProceduralTree:
	if not (species.get_meta(&"fan") as Dictionary).is_empty():
		return _fan(species)
	var generator := CosmoTreeGen.new()
	generator.auto_generate = false
	generator.noise_seed = species.get_meta(&"seed")
	generator.apply_preset(species)
	generator.generate_lod = true
	var collision_height: float = species.get_meta(&"collision_max_height")
	if collision_height > 0.0:
		generator.collision_type = CosmoTreeGen.CollisionType.TRIMESH
		generator.collision_level = 1
		generator.collision_max_height = collision_height
	generator.generate()

	var root := ProceduralTree.new()
	root.name = species.get_meta(&"name")
	root.bark_brightness = species.get_meta(&"bark_brightness")
	root.takes_leaf_palette = species.get_meta(&"takes_leaf_palette")
	for child in generator.get_children():
		generator.remove_child(child)
		root.add_child(child)
		child.owner = root
		for grandchild in child.get_children():
			grandchild.owner = root
	generator.free()
	_finish_bark(root, species)
	if _is_moved(species):
		_move_crown(root, species)
	var legs: Dictionary = species.get_meta(&"legs")
	if not legs.is_empty():
		TreeWonders.raise(root, legs, _change_surface)
	var coil: Dictionary = species.get_meta(&"coil")
	if not coil.is_empty():
		TreeWonders.raise(root, coil, _change_surface)
	var first := (root.find_children("*_LOD0", "MeshInstance3D", false, false)[0] as MeshInstance3D).mesh as ArrayMesh
	var bark := first.surface_get_arrays(first.surface_find_by_name("bark")) if first.surface_find_by_name("bark") != -1 else []
	if not (species.get_meta(&"hollow") as Dictionary).is_empty():
		_hollow_out(root, species)
	if not (species.get_meta(&"buttresses") as Dictionary).is_empty():
		_add_buttresses(root, species, bark)
	# Lines that something can hang from, beside the branches.
	var lines: Array[PackedVector3Array] = []
	var density := species.texel_density / ((species.trunk_material as ShaderMaterial).get_shader_parameter(&"albedo_texture").get_width() as float) if species.trunk_material is ShaderMaterial else 1.0
	if not coil.is_empty():
		TreeWonders.add_coil(root, coil, species.get_meta(&"seed"), density, bark, bark_tubes(bark)[0], _change_surface)
	var lamp: Dictionary = species.get_meta(&"lamp")
	var knots: Array[Array] = []
	if not lamp.is_empty():
		knots = TreeWonders.add_lamp(root, lamp, species.get_meta(&"seed"), density, bark, bark_tubes(bark)[0], _change_surface)
	var machine: Dictionary = species.get_meta(&"machine")
	if not machine.is_empty():
		_add_machine(root, machine, bark, density, species.get_meta(&"seed"))
	if not legs.is_empty():
		lines = TreeWonders.add_legs(root, legs, species.get_meta(&"seed"), density, bark, bark_tubes(bark)[0], _change_surface)
	if (species.trunk_material as ShaderMaterial).get_shader_parameter(&"normal_texture") != null:
		_add_tangents(root)
	_lay_cards(root, species.get_meta(&"leaves_lie"))
	_tell_cards_apart(root, species.get_meta(&"seed"))
	if not machine.is_empty():
		_stain(root, machine, bark)
	if is_finite(species.get_meta(&"bare_above")):
		_bare_top(root, species.get_meta(&"bare_above"))
	if not (species.get_meta(&"ivy") as Dictionary).is_empty():
		_grow_ivy(root, species.get_meta(&"ivy"), species.get_meta(&"seed"),
				bark if not (species.get_meta(&"buttresses") as Dictionary).is_empty() else [])
	var hangs: Array[Dictionary] = species.get_meta(&"hangs")
	for i in hangs.size():
		_hang(root, "hang_%d" % i, hangs[i], bark, species.get_meta(&"seed") + i, lines)
	if not (species.get_meta(&"shimmer") as Dictionary).is_empty():
		# Not in the last LOD: from so far one doesn't see it.
		for lod in LOD_COUNT - 1:
			_add_surface(root, lod, "shimmer", TreeWonders.shimmer(legs, bark, bark_tubes(bark)[0]), species.get_meta(&"shimmer").material)
	var drops: Dictionary = species.get_meta(&"drops")
	if not drops.is_empty():
		var hanging := TreeWonders.drops(drops, bark, bark_tubes(bark), species.get_meta(&"seed"))
		for lod in LOD_COUNT:
			_add_surface(root, lod, "drops", hanging[lod], drops.material)
	for lod in knots.size():
		_add_surface(root, lod, "lamp", knots[lod], lamp.material)
	if not (species.get_meta(&"fronds") as Dictionary).is_empty():
		_unfold_fronds(root, species, bark)
	return root


## A tree that is a fan (tools/windharp_shape.gd), with its LODs and what is solid of it as [method build] gives any other.
static func _fan(species: CosmoTreePreset) -> ProceduralTree:
	var root := ProceduralTree.new()
	root.name = species.get_meta(&"name")
	root.bark_brightness = species.get_meta(&"bark_brightness")
	var bark := (species.trunk_material as ShaderMaterial).get_shader_parameter(&"albedo_texture") as Texture2D
	var made := WindharpShape.build(species.get_meta(&"fan"), species.get_meta(&"seed"), bark.get_width() / species.texel_density)
	var swaps: Array[float] = [0.0, 50.0, 100.0, 0.0]
	for lod in LOD_COUNT:
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made[lod])
		mesh.surface_set_name(0, "bark")
		mesh.surface_set_material(0, species.trunk_material)
		var shown := MeshInstance3D.new()
		shown.name = "Trunk_LOD%d" % lod
		shown.mesh = mesh
		shown.visibility_range_begin = swaps[lod]
		shown.visibility_range_begin_margin = CosmoTreeGen.LOD_HYSTERESIS
		shown.visibility_range_end = swaps[lod + 1]
		shown.visibility_range_end_margin = CosmoTreeGen.LOD_HYSTERESIS
		root.add_child(shown)
		shown.owner = root
	var body := StaticBody3D.new()
	body.name = "Collision"
	var shape := CollisionShape3D.new()
	shape.shape = ConcavePolygonShape3D.new()
	(shape.shape as ConcavePolygonShape3D).set_faces(made[LOD_COUNT])
	body.add_child(shape)
	root.add_child(body)
	body.owner = root
	shape.owner = root
	return root


## Calls [param change] with the arrays of the surface called [param named] in LOD [param lod] of [param tree], and puts
## the arrays that it returns there instead.
static func _change_surface(tree: Node3D, lod: int, named: String, change: Callable) -> void:
	for node: MeshInstance3D in tree.find_children("*_LOD%d" % lod, "MeshInstance3D", false, false):
		var mesh := node.mesh as ArrayMesh
		var surface := mesh.surface_find_by_name(named)
		if surface != -1:
			node.mesh = _with_surface_arrays(mesh, surface, change.call(mesh.surface_get_arrays(surface)))


## Turns every leaf card about the line from its stem to its tip until it lies as flat as that line lets it, or
## [param share] of the way there.
static func _lay_cards(tree: Node3D, share: float) -> void:
	if share <= 0.0:
		return
	for lod in LOD_COUNT:
		_change_surface(tree, lod, "foliage", func(arrays: Array) -> Array:
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for first in range(0, vertices.size(), 4):
				var foot := (vertices[first] + vertices[first + 1]) * 0.5
				var up := foot.direction_to((vertices[first + 2] + vertices[first + 3]) * 0.5)
				var flat := Vector3.UP.slide(up)
				if flat.length() < 0.05:
					continue  # It stands or hangs straight.
				var faces := up.cross(vertices[first + 1] - vertices[first]).normalized()
				if faces.dot(flat) < 0.0:
					faces = -faces
				var turn := Basis(up, faces.signed_angle_to(flat, up) * share)
				for i in range(first, first + 4):
					vertices[i] = foot + turn * (vertices[i] - foot)
			arrays[Mesh.ARRAY_VERTEX] = vertices
			return arrays)


## The bark of LOD0, [param arrays], as [param lod] has it: with fewer sides and, further off, without the branches that
## are too thin to be seen there. The generator gives every branch as many sides, down to the thinnest twig, and its own
## further LODs, made for any mesh, lose whole pieces of a thin trunk. The first [param trunks] tubes are always there.
static func _thinned_bark(arrays: Array, lod: int, trunks: int) -> Array:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var kept := PackedInt32Array()  # Of the vertices, in their order.
	var indices := PackedInt32Array()
	var tubes := bark_tubes(arrays)
	for t in tubes.size():
		var first: int = tubes[t].first
		var columns: int = tubes[t].columns
		var rings: int = tubes[t].rings
		var radius := _tube_axis(tubes[t], vertices)[1].distance_to(vertices[first + columns + 1])
		if t >= trunks and radius < UNSEEN[lod]:
			continue
		var sides := columns
		if lod > 0 or (columns > 6 and radius < TWIG):
			sides = maxi(columns / 2 if lod < 2 and (lod == 0 or radius > TWIG) else columns / 3, 3)
		var each: int = 2 if lod == 2 and rings > 3 else 1
		var rows: Array = range(0, rings - 1, each) + [rings - 1]
		var start := kept.size()
		for row: int in rows:
			for side in sides + 1:
				kept.append(first + row * (columns + 1) + roundi(float(side) * columns / sides))
		kept.append(first + rings * (columns + 1))
		var tip := kept.size() - 1
		for row in rows.size():
			for side in sides:
				var a: int = start + row * (sides + 1) + side
				if row == rows.size() - 1:
					indices.append_array([tip, a, a + 1])
				else:
					var above := a + sides + 1
					indices.append_array([above + 1, above, a, above + 1, a, a + 1])
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_INDEX] = indices
	for attribute: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV]:
		var values: Variant = arrays[attribute].duplicate()
		values.resize(kept.size())
		for i in kept.size():
			values[i] = arrays[attribute][kept[i]]
		out[attribute] = values
	return out


## Gives the bark of [param tree] the tangents that a normal map needs.
static func _add_tangents(tree: Node3D) -> void:
	for lod in LOD_COUNT:
		for named: String in ["bark", "hollow", "metal"]:
			_change_surface(tree, lod, named, func(arrays: Array) -> Array:
				var tool := SurfaceTool.new()
				tool.create_from_arrays(arrays)
				tool.generate_tangents()
				return tool.commit_to_arrays())


## Has [param ivy] climb the trunk of [param tree], in every LOD: strands that wander up the bark, some of them only a little way, with
## clumps of leaves that lie on it, smaller towards their ends. [param bark] is that of a trunk without its buttresses, or empty.
static func _grow_ivy(tree: Node3D, ivy: Dictionary, chance_seed: int, bark: Array) -> void:
	if bark.is_empty():
		var first := (tree.find_children("*_LOD0", "MeshInstance3D", false, false)[0] as MeshInstance3D).mesh as ArrayMesh
		bark = first.surface_get_arrays(first.surface_find_by_name("bark"))
	var vertices: PackedVector3Array = bark[Mesh.ARRAY_VERTEX]
	var tube := bark_tubes(bark)[0]
	var axis := _tube_axis(tube, vertices)
	var chance := RandomNumberGenerator.new()
	chance.seed = chance_seed + 409
	# Of each clump: where it holds on, the way out of the bark, the way to its tip, its size and its chance.
	var clumps: Array[Array] = []
	var strands := int(ivy.strands)
	for strand in 2 * strands:
		var turn := (strand + chance.randf_range(-0.3, 0.3)) / strands
		var top: float = ivy.height * (chance.randf_range(0.55, 1.0) if strand < strands else chance.randf_range(0.12, 0.35))
		var height := chance.randf_range(0.0, IVY_STEP)
		var side := 1.0
		while height < top:
			var ring := 0
			while ring < axis.size() - 2 and axis[ring + 1].y < height:
				ring += 1
			var up := clampf((height - axis[ring].y) / (axis[ring + 1].y - axis[ring].y), 0.0, 1.0)
			var middle := axis[ring].lerp(axis[ring + 1], up)
			var column: float = fposmod(turn, 1.0) * tube.columns
			var at: int = tube.first + ring * (tube.columns + 1) + int(column)
			var above: int = at + tube.columns + 1
			var place := vertices[at].lerp(vertices[at + 1], fmod(column, 1.0)).lerp(vertices[above].lerp(vertices[above + 1], fmod(column, 1.0)), up)
			var out := (place - middle).normalized()
			var tip := (Vector3.UP * chance.randf_range(0.1, 0.9) + out.cross(Vector3.UP) * side * chance.randf_range(0.4, 1.0) + out * chance.randf_range(0.15, 0.5)).normalized()
			var size: float = ivy.size * lerpf(1.1, 0.55, height / top) * chance.randf_range(0.8, 1.2)
			clumps.append([place - out * 0.03, out, tip, size, chance.randf()])
			side = -side
			height += IVY_STEP * chance.randf_range(0.8, 1.2)
			turn += chance.randf_range(-0.045, 0.045)
	for lod in LOD_COUNT:
		var arrays := _no_arrays()
		var places := PackedVector3Array()
		var normals := PackedVector3Array()
		var uvs := PackedVector2Array()
		var colors := PackedColorArray()
		var indices := PackedInt32Array()
		for i in range(0, clumps.size(), int(IVY_LODS[lod].x)):
			var clump := clumps[i]
			var size: float = clump[3] * IVY_LODS[lod].y
			var across := (clump[2] as Vector3).cross(clump[1]).normalized() * size / 2.0
			var corner := places.size()
			for k in 4:
				var side := -1.0 if k in [0, 3] else 1.0
				places.append(clump[0] + across * side + (clump[2] * size if k > 1 else Vector3.ZERO))
				normals.append((clump[1] + Vector3.UP * 0.35 + across.normalized() * 0.3 * side).normalized())
				uvs.append(Vector2(0.5 + 0.5 * side, 0.0 if k > 1 else 1.0))
				colors.append(Color(1.0, clump[4], 1.0 if IVY_LODS[lod].y > ALL_CLUMPS_FROM else 0.0))
			indices.append_array([corner, corner + 1, corner + 2, corner, corner + 2, corner + 3])
		arrays[Mesh.ARRAY_VERTEX] = places
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		_add_surface(tree, lod, "ivy", arrays, ivy.material)


static func _no_arrays() -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	return arrays


## Gives LOD [param lod] of [param tree] one more surface.
static func _add_surface(tree: Node3D, lod: int, named: String, arrays: Array, material: Material) -> void:
	for node: MeshInstance3D in tree.find_children("*_LOD%d" % lod, "MeshInstance3D", false, false):
		var mesh := node.mesh as ArrayMesh
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_name(mesh.get_surface_count() - 1, named)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)


## Puts the metal of a [param machine] in [param tree], with the lips of its bark round it. [param bark] is that of LOD0, and [param density] how many repeats of it a metre has.
static func _add_machine(tree: Node3D, machine: Dictionary, bark: Array, density: float, chance_seed: int) -> void:
	var trunk := bark_tubes(bark)[0]
	for lod in LOD_COUNT:
		_add_surface(tree, lod, "metal", TreeMachines.metal(machine, bark, trunk, lod), load(machine.material))
		var pieces := []
		for lip: Dictionary in machine.lips:
			var line := TreeMachines.lip_line(lip, bark, trunk, TreeMachines.LIP_ROWS[lod])
			var wide := PackedFloat32Array()
			for i in line.size():
				wide.append(lip.thick * (1.0 + 0.22 * sin(TAU * 2.0 * i / (line.size() - 1) + lip.up)))
			pieces.append(TreeWonders._swept(line, wide, TreeMachines.LIP_SIDES[lod], density, chance_seed + int(lip.turn), true))
		_change_surface(tree, lod, "bark", func(arrays: Array) -> Array: return TreeWonders._joined([arrays] + pieces))
	var coarse := TreeMachines.metal(machine, bark, trunk, LOD_COUNT - 1)
	var solid := PackedVector3Array()
	var places: PackedVector3Array = coarse[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = coarse[Mesh.ARRAY_INDEX]
	for t in range(0, indices.size(), 3):
		var corners := PackedVector3Array([places[indices[t]], places[indices[t + 1]], places[indices[t + 2]]])
		if minf(corners[0].y, minf(corners[1].y, corners[2].y)) < TreeMachines.SOLID_UP_TO:
			solid.append_array(corners)
	for one: CollisionShape3D in tree.find_children("*", "CollisionShape3D", true, false):
		var shape := one.shape as ConcavePolygonShape3D
		shape.set_faces(shape.get_faces() + solid)


## Tells the bark of [param tree] in the red of its colour how much verdigris ran down there from its [param machine].
static func _stain(tree: Node3D, machine: Dictionary, bark: Array) -> void:
	var trunk := bark_tubes(bark)[0]
	var middles: Array[Vector3] = []
	for lip: Dictionary in machine.lips:
		middles.append(TreeMachines.middle_at(bark, trunk, lip.up))
	for lod in LOD_COUNT:
		_change_surface(tree, lod, "bark", func(arrays: Array) -> Array:
			var colors := PackedColorArray()
			for place: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
				colors.append(Color(TreeMachines.stained(place, machine.lips, middles), 0.0, 0.0))
			arrays[Mesh.ARRAY_COLOR] = colors
			return arrays)


## Hangs cards of [param hang] from the branches of [param tree], whose [param bark] is that of LOD0, as a surface called [param named]:
## each along its branch, as a curtain; and from those [param lines].
static func _hang(tree: Node3D, named: String, hang: Dictionary, bark: Array, chance_seed: int, lines: Array[PackedVector3Array] = []) -> void:
	var vertices: PackedVector3Array = bark[Mesh.ARRAY_VERTEX]
	var chance := RandomNumberGenerator.new()
	chance.seed = chance_seed + 412
	# The pieces of all branches where one can hang: [from, to].
	var pieces: Array[PackedVector3Array] = []
	var longs := PackedFloat32Array()
	for axis: PackedVector3Array in bark_tubes(bark).slice(1).map(func(tube: Dictionary) -> PackedVector3Array: return _tube_axis(tube, vertices)) + lines:
		for i in axis.size() - 1:
			var middle := (axis[i].y + axis[i + 1].y) / 2.0
			if middle > hang.from and middle < hang.to:
				pieces.append(PackedVector3Array([axis[i], axis[i + 1]]))
				longs.append(axis[i].distance_to(axis[i + 1]))
	if pieces.is_empty():
		return
	# Of each: where it hangs, half its width along the branch, how long it is and its chance.
	var cards: Array[Array] = []
	for i in int(hang.count):
		var piece := pieces[chance.rand_weighted(longs)]
		var place := piece[0].lerp(piece[1], chance.randf())
		var size: float = hang.size * chance.randf_range(0.6, 1.25)
		size = minf(size, place.y - hang.clear)
		if size < 0.35 * hang.size:
			continue
		var along := Vector3(piece[1].x - piece[0].x, 0, piece[1].z - piece[0].z)
		along = (along.normalized() if along.length() > 0.02 else Vector3.RIGHT).rotated(Vector3.UP, chance.randf_range(-0.5, 0.5))
		cards.append([place + Vector3.UP * 0.02, along * size * hang.wide / 2.0, size, chance.randf()])
	for lod in LOD_COUNT:
		var arrays := _no_arrays()
		var places := PackedVector3Array()
		var normals := PackedVector3Array()
		var uvs := PackedVector2Array()
		var colors := PackedColorArray()
		var indices := PackedInt32Array()
		for i in range(0, cards.size(), int(IVY_LODS[lod].x)):
			var card := cards[i]
			var across: Vector3 = card[1] * IVY_LODS[lod].y
			var corner := places.size()
			var out := across.normalized().cross(Vector3.UP)
			out *= signf(out.dot(card[0] * Vector3(1, 0, 1)) + 0.0001)
			for k in 4:
				var side := -1.0 if k in [0, 3] else 1.0
				places.append(card[0] + across * side + (Vector3.DOWN * card[2] if k > 1 else Vector3.ZERO))
				normals.append((out + Vector3.UP * 0.6 + across.normalized() * 0.3 * side).normalized())
				uvs.append(Vector2(0.5 + 0.5 * side, 0.0 if k > 1 else 1.0))
				colors.append(Color(0.85, card[3], 0.0))
			indices.append_array([corner, corner + 1, corner + 2, corner, corner + 2, corner + 3])
		if places.is_empty():
			return
		arrays[Mesh.ARRAY_VERTEX] = places
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		_add_surface(tree, lod, named, arrays, hang.material)


## Unfolds the fronds of a fern on the tip of the trunk of [param tree]: each a strip that arches over, folded a little along its stalk. The inner ones
## are younger: shorter, and steeper.
static func _unfold_fronds(tree: Node3D, species: CosmoTreePreset, bark: Array) -> void:
	var fronds: Dictionary = species.get_meta(&"fronds")
	var tip := _tube_axis(bark_tubes(bark)[0], bark[Mesh.ARRAY_VERTEX])[-1]
	var chance := RandomNumberGenerator.new()
	chance.seed = species.get_meta(&"seed")
	# Of each: the way round, how steep, how far it bends, how long, how far to a side, and its chance.
	var all: Array[PackedFloat32Array] = []
	for i in int(fronds.count):
		var inner: float = float(i) / fronds.count
		all.append(PackedFloat32Array([i * 2.39996 + chance.randf_range(-0.25, 0.25),
				deg_to_rad(lerpf(fronds.rise, 82.0, inner * inner) + chance.randf_range(-7, 7)), deg_to_rad(fronds.droop * chance.randf_range(0.8, 1.2) * lerpf(1.0, 0.75, inner)),
				fronds.long * lerpf(1.0, 0.55, inner * inner) * chance.randf_range(0.85, 1.1), chance.randf_range(-0.35, 0.35), chance.randf()]))
	for lod in LOD_COUNT:
		var arrays := _no_arrays()
		var places := PackedVector3Array()
		var normals := PackedVector3Array()
		var uvs := PackedVector2Array()
		var colors := PackedColorArray()
		var indices := PackedInt32Array()
		for i in roundi(all.size() * FROND_SHARE[lod]):
			var one := all[i]
			var place := tip - Vector3.UP * 0.08
			var pieces := FROND_PIECES[lod]
			var first := places.size()
			for piece in pieces + 1:
				var t := float(piece) / pieces
				var turn := one[0] + one[4] * t
				var out := Vector3(cos(turn), 0, sin(turn))
				var pitch := one[1] - one[2] * pow(t, 1.25)
				var ahead := out * cos(pitch) + Vector3.UP * sin(pitch)
				var side := Vector3.UP.cross(out)
				var up := side.cross(ahead) * -1.0 if side.cross(ahead).y < 0.0 else side.cross(ahead)
				for k: int in [-1, 0, 1]:
					var half: float = 0.5 * fronds.wide * one[3]
					places.append(place + side * half * k * 0.96 + up * (0.24 * half if k != 0 else 0.0))
					normals.append((up + out * 0.35 + Vector3.UP * 0.3 - side * 0.3 * k).normalized())
					# A clump is square, and the frond is in its middle.
					uvs.append(Vector2(0.5 + 0.5 * fronds.wide * k, 1.0 - t))
					colors.append(Color(lerpf(0.45, 1.0, smoothstep(0.0, 0.45, t)), one[5], 0.0))
				place += ahead * one[3] / pieces
			for piece in pieces:
				for k in 2:
					var a := first + piece * 3 + k
					indices.append_array([a, a + 3, a + 4, a, a + 4, a + 1])
		arrays[Mesh.ARRAY_VERTEX] = places
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		_add_surface(tree, lod, "foliage", arrays, species.foliage_material)


## Gives the trunk of [param tree] its buttresses, in its bark in every LOD, and in its collider. [param bark] is that of LOD0 before any hollow.
static func _add_buttresses(tree: Node3D, species: CosmoTreePreset, bark: Array) -> void:
	var said: Dictionary = species.get_meta(&"buttresses")
	var hollow: Dictionary = species.get_meta(&"hollow")
	var chance := RandomNumberGenerator.new()
	chance.seed = species.get_meta(&"seed") + 411
	var vertices: PackedVector3Array = bark[Mesh.ARRAY_VERTEX]
	var tube := bark_tubes(bark)[0]
	var axis := _tube_axis(tube, vertices)
	# How far the bark is from the trunk's middle at that height, on that side; and where that middle is.
	var middle_at := func(y: float) -> Vector3:
		var ring := 0
		while ring < axis.size() - 2 and axis[ring + 1].y < y:
			ring += 1
		return axis[ring].lerp(axis[ring + 1], clampf((y - axis[ring].y) / (axis[ring + 1].y - axis[ring].y), 0.0, 1.0))
	var radius_at := func(y: float, way: Vector3) -> float:
		var ring := 0
		while ring < axis.size() - 2 and axis[ring + 1].y < y:
			ring += 1
		var found := [0.0, 0.0]
		for k in 2:
			var best := -INF
			for column: int in tube.columns:
				var out: Vector3 = vertices[tube.first + (ring + k) * (tube.columns + 1) + column] - axis[ring + k]
				if out.normalized().dot(way) > best:
					best = out.normalized().dot(way)
					found[k] = out.length()
		return lerpf(found[0], found[1], clampf((y - axis[ring].y) / (axis[ring + 1].y - axis[ring].y), 0.0, 1.0))
	# So far under the bark a buttress begins.
	var under: float = 0.5 * hollow.wall if not hollow.is_empty() else 0.35
	# Of each wall: where it starts (or null, for one that starts at the trunk), the way it goes, how far, how high, how thick, how it bends, and its chance.
	var walls: Array[Dictionary] = []
	for i in int(said.count):
		var turn: float = (i + 0.5 + chance.randf_range(-0.16, 0.16) * (0.5 if not hollow.is_empty() else 1.0)) / said.count * TAU
		var way := Vector3.BACK.rotated(Vector3.UP, turn + deg_to_rad(hollow.get("facing", 0.0)))
		var wall := {"start": null, "way": way, "reach": said.reach * chance.randf_range(0.8, 1.12), "height": said.height * chance.randf_range(0.7, 1.15),
				"thick": said.thick * chance.randf_range(0.85, 1.15), "bend": chance.randf_range(-0.9, 0.9), "wave": chance.randf_range(0, TAU), "from": 0.0}
		walls.append(wall)
		if chance.randf() < said.forks:
			var fork := wall.duplicate()
			fork.start = wall
			fork.from = chance.randf_range(0.32, 0.5)
			fork.way = way.rotated(Vector3.UP, chance.randf_range(0.45, 0.7) * (1.0 if wall.bend < 0.0 else -1.0))
			fork.thick = wall.thick * 0.7
			fork.bend = -0.4 * wall.bend
			walls.append(fork)
	var top_at := func(wall: Dictionary, s: float) -> float:
		return wall.height * pow(maxf(1.0 - s, 0.0), 1.9) + 0.42 * (1.0 - s) - 0.5 * s * s
	# The place of a wall's middle line, [param s] of the way out, at height [param y].
	var line_at := func(wall: Dictionary, s: float, y: float) -> Vector3:
		var side: Vector3 = Vector3.UP.cross(wall.way)
		var inner: float = maxf(radius_at.call(maxf(y, 0.0), wall.way) - under, 0.1)
		return middle_at.call(maxf(y, 0.0)) * Vector3(1, 0, 1) + wall.way * lerpf(inner, wall.reach, s) + side * (wall.bend * s * s + 0.16 * sin(s * 7.0 + wall.wave) * s)
	var uneven := FastNoiseLite.new()
	uneven.frequency = 0.55
	var width := (species.trunk_material as ShaderMaterial).get_shader_parameter(&"albedo_texture").get_width() as float
	var density := species.texel_density / width
	var shape := func(lod: int) -> Array:
		var arrays := _no_arrays()
		var places := PackedVector3Array()
		var uvs := PackedVector2Array()
		var indices := PackedInt32Array()
		var half := BUTTRESS_ACROSS[lod]
		var across := 2 * half.size() - 1
		for wall in walls:
			var first := places.size()
			var along := 0.0
			var before := Vector3.INF
			for row in BUTTRESS_ROWS[lod] + 1:
				var s := float(row) / BUTTRESS_ROWS[lod]
				var top: float
				if wall.start != null:
					top = top_at.call(wall.start, lerpf(wall.from, 1.0, s)) * (0.94 if row == 0 else 1.0)
				else:
					top = top_at.call(wall, s)
				var thick: float = wall.thick * lerpf(1.25, 0.62, pow(clampf(s, 0.0, 1.0), 0.7)) * (1.3 - 0.3 * minf(4.0 * s, 1.0))
				var round_it := 0.0
				for column in across:
					var on: Vector2 = half[column if column < half.size() else across - 1 - column]
					var sided := -1.0 if column < half.size() - 1 else 1.0
					var y: float = lerpf(-said.depth, top, on.x)
					var middle: Vector3
					var ahead: Vector3
					if wall.start != null:
						var foot: Vector3 = line_at.call(wall.start, wall.from, y)
						ahead = wall.way
						middle = foot + ahead * (wall.reach * (1.0 - wall.from) * 0.85 * s) + Vector3.UP.cross(ahead) * wall.bend * s * s
					else:
						middle = line_at.call(wall, s, y)
						ahead = wall.way
					var place := middle + Vector3.UP * y + Vector3.UP.cross(ahead) * (sided * 0.5 * thick * on.y * (1.0 + 0.45 * uneven.get_noise_3dv(middle * 2.0 + Vector3(sided, y, 0))))
					if column > 0:
						round_it += place.distance_to(places[-1])
					elif before != Vector3.INF:
						along += place.distance_to(before)
					if column == 0:
						before = place
					places.append(place)
					uvs.append(Vector2(round_it * density, -along * density))
			# Its grain runs along it, and turns up where it climbs the trunk.
			for row in BUTTRESS_ROWS[lod]:
				for column in across - 1:
					var a := first + row * across + column
					indices.append_array([a, a + across, a + across + 1, a, a + across + 1, a + 1])
		arrays[Mesh.ARRAY_VERTEX] = places
		arrays[Mesh.ARRAY_INDEX] = indices
		arrays[Mesh.ARRAY_NORMAL] = MeshUtils._smooth_normals(places, indices)
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		return arrays
	for lod in LOD_COUNT:
		var some: Array = shape.call(lod)
		_change_surface(tree, lod, "bark", func(arrays: Array) -> Array:
			var first: int = arrays[Mesh.ARRAY_VERTEX].size()
			var joined := _no_arrays()
			for attribute: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV]:
				joined[attribute] = arrays[attribute] + some[attribute]
			joined[Mesh.ARRAY_INDEX] = arrays[Mesh.ARRAY_INDEX] + PackedInt32Array(Array(some[Mesh.ARRAY_INDEX]).map(func(i: int) -> int: return i + first))
			return joined)
	var solid: Array = shape.call(0)
	var more := PackedVector3Array()
	for i: int in solid[Mesh.ARRAY_INDEX]:
		more.append(solid[Mesh.ARRAY_VERTEX][i])
	for one: CollisionShape3D in tree.find_children("*", "CollisionShape3D", true, false):
		var faces := one.shape as ConcavePolygonShape3D
		faces.set_faces(faces.get_faces() + more)


## Opens the trunk of [param tree] at its foot, by the species' "hollow": its bark ends in a rolled lip round the opening,
## behind which is a chamber of its own surface, "hollow". The generator's trunk is a closed tube, so it is replaced, in
## every LOD and in the collider, by one in the same place with the same bark.
static func _hollow_out(tree: Node3D, species: CosmoTreePreset) -> void:
	var hollow: Dictionary = species.get_meta(&"hollow")
	var whole := (tree.find_children("*_LOD0", "MeshInstance3D", false, false)[0] as MeshInstance3D).mesh as ArrayMesh
	var bark := whole.surface_get_arrays(whole.surface_find_by_name("bark"))
	var tube := bark_tubes(bark)[0]
	var of_trunk := {}
	for i in range(tube.first, tube.first + tube.rings * (tube.columns + 1) + 1):
		of_trunk[[bark[Mesh.ARRAY_VERTEX][i], bark[Mesh.ARRAY_TEX_UV][i]]] = true
	for lod in LOD_COUNT:
		var trunk := _hollow_trunk(bark, tube, hollow, HOLLOW_SIDES[lod], HOLLOW_ROWS[lod])
		for node: MeshInstance3D in tree.find_children("*_LOD%d" % lod, "MeshInstance3D", false, false):
			var mesh := node.mesh as ArrayMesh
			var surface := mesh.surface_find_by_name("bark")
			var arrays := mesh.surface_get_arrays(surface)
			if hollow.has("broken"):
				arrays[Mesh.ARRAY_VERTEX] = _from_the_wall(arrays, bark, tube, hollow.wall)
				arrays[Mesh.ARRAY_NORMAL] = MeshUtils._smooth_normals(arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_INDEX])
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			var branches := PackedInt32Array()
			for t in range(0, arrays[Mesh.ARRAY_INDEX].size(), 3):
				var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX].slice(t, t + 3)
				if not of_trunk.has([vertices[corners[0]], uvs[corners[0]]]):
					branches.append_array(corners)
			arrays[Mesh.ARRAY_INDEX] = branches
			var others := MeshUtils._remove_unused_vertices(arrays)
			var first: int = trunk.bark[Mesh.ARRAY_VERTEX].size()
			var joined := []
			joined.resize(Mesh.ARRAY_MAX)
			for attribute: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV]:
				joined[attribute] = trunk.bark[attribute] + others[attribute]
			joined[Mesh.ARRAY_INDEX] = trunk.bark[Mesh.ARRAY_INDEX] \
				+ PackedInt32Array(Array(others[Mesh.ARRAY_INDEX]).map(func(i: int) -> int: return i + first))
			var opened := _with_surface_arrays(mesh, surface, joined)
			opened.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, trunk.inside)
			opened.surface_set_name(opened.get_surface_count() - 1, "hollow")
			opened.surface_set_material(opened.get_surface_count() - 1, hollow.material)
			node.mesh = opened
	var reach: float = species.get_meta(&"collision_max_height")
	for shape: CollisionShape3D in tree.find_children("*", "CollisionShape3D", true, false):
		var faces := PackedVector3Array()
		var trunk := _hollow_trunk(bark, tube, hollow, HOLLOW_SIDES[1], HOLLOW_ROWS[1], true)
		for part: Array in [trunk.bark, trunk.inside]:
			for t in range(0, part[Mesh.ARRAY_INDEX].size(), 3):
				var corners: Array = [0, 1, 2].map(func(k: int) -> Vector3: return part[Mesh.ARRAY_VERTEX][part[Mesh.ARRAY_INDEX][t + k]])
				if corners.any(func(corner: Vector3) -> bool: return corner.y < reach):
					faces.append_array(PackedVector3Array(corners))
		(shape.shape as ConcavePolygonShape3D).set_faces(faces)


## The vertices of the bark of a LOD, [param arrays], whose branches start on the axis of the trunk, the [param tube] of [param bark]: what of them would
## hang in its open middle is drawn into its [param wall].
static func _from_the_wall(arrays: Array, bark: Array, tube: Dictionary, wall: float) -> PackedVector3Array:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX].duplicate()
	var of_trunk: PackedVector3Array = bark[Mesh.ARRAY_VERTEX]
	var trunk := _tube_axis(tube, of_trunk)
	# How far a place is outside the middle of the wall; below 0 inside it.
	var outside := func(place: Vector3) -> float:
		var ring := 0
		while ring < trunk.size() - 2 and trunk[ring + 1].y < place.y:
			ring += 1
		var up := clampf((place.y - trunk[ring].y) / (trunk[ring + 1].y - trunk[ring].y), 0.0, 1.0)
		var middle := trunk[ring].lerp(trunk[ring + 1], up)
		var first: int = tube.first + ring * (tube.columns + 1)
		var radius := lerpf(trunk[ring].distance_to(of_trunk[first]), trunk[ring + 1].distance_to(of_trunk[first + tube.columns + 1]), up)
		return Vector2(place.x - middle.x, place.z - middle.z).length() - radius + 0.5 * wall
	# The first is the trunk.
	for branch: Dictionary in bark_tubes(arrays).slice(1):
		var axis := _tube_axis(branch, arrays[Mesh.ARRAY_VERTEX])
		var out := 0
		while out < axis.size() - 1 and outside.call(axis[out]) < 0.0:
			out += 1
		if out == 0:
			continue
		var from := axis[out]
		for step in 21:
			from = axis[out - 1].lerp(axis[out], step / 20.0)
			if outside.call(from) >= 0.0:
				break
		var each: int = branch.columns + 1
		for ring in out:
			for column in each:
				vertices[branch.first + ring * each + column] = arrays[Mesh.ARRAY_VERTEX][branch.first + out * each + column] - axis[out] + from
	return vertices


## A trunk like the [param tube] of [param arrays], open as [param hollow] says, with [param sides] round it and
## [param rows] up to the top of the opening: {"bark", "inside"}, the arrays of its two surfaces. With [param is_solid] it is the one that stops
## who walks: its opening is a [constant DOOR], without lips.
static func _hollow_trunk(arrays: Array, tube: Dictionary, hollow: Dictionary, sides: int, rows: int, is_solid := false) -> Dictionary:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var axis := _tube_axis(tube, vertices)
	var columns: int = tube.columns
	var is_broken := hollow.has("broken")
	# A place on the trunk: [param ring] and [param turn] (0 to 1, round it) need not be whole.
	var bark_at := func(ring: float, turn: float) -> Array:
		var low := mini(int(ring), tube.rings - 2)
		var left := posmod(int(floorf(turn * columns)), columns)
		var here: float = turn * columns - floorf(turn * columns)
		var first: int = tube.first + low * (columns + 1) + left
		var above: int = first + columns + 1
		var place := vertices[first].lerp(vertices[first + 1], here).lerp(vertices[above].lerp(vertices[above + 1], here), ring - low)
		var uv := uvs[first].lerp(uvs[first + 1], here).lerp(uvs[above].lerp(uvs[above + 1], here), ring - low)
		# Past the seam the bark goes on where it would have.
		uv.x += floorf(turn) * (uvs[tube.first + columns].x - uvs[tube.first].x)
		return [place, uv, axis[low].lerp(axis[low + 1], ring - low)]
	var ring_at := func(y: float) -> float:
		for ring in axis.size() - 1:
			if y < axis[ring + 1].y:
				return ring + clampf((y - axis[ring].y) / (axis[ring + 1].y - axis[ring].y), 0.0, 1.0)
		return axis.size() - 1.0
	# Which column looks where an opening does.
	var turn_to := func(facing: float) -> float:
		var looks := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(facing))
		var best := -INF
		var found := 0.0
		for step in 360:
			var place: Array = bark_at.call(ring_at.call(1.0), step / 360.0)
			var towards := (place[0] - place[2] as Vector3).normalized().dot(looks)
			if towards > best:
				best = towards
				found = step / 360.0
		return found
	var foot: Vector3 = axis[0]
	# Each opening: which column it is at, how high and wide it is, and where in the noise its edge is.
	var openings: Array[Dictionary] = [{"turn": turn_to.call(hollow.facing), "height": hollow.height, "width": hollow.width, "own": 0.0}]
	if hollow.has("through"):
		openings.append({"turn": turn_to.call(hollow.facing + hollow.through.turn), "height": hollow.through.height, "width": hollow.through.width, "own": 20.0})
		openings[1].turn += 1.0 if openings[1].turn < openings[0].turn else 0.0
	var highest: float = openings.map(func(one: Dictionary) -> float: return one.height).max()
	var arch: float = hollow.get("arch", 0.7)
	var uneven := FastNoiseLite.new()
	uneven.frequency = 0.9
	uneven.seed = tube.columns

	# Row by row from the foot. In the opening a row goes round as a C: the bark, the lip, the inside and the other lip.
	var heights := PackedFloat32Array([foot.y])
	for row in rows + 1:
		heights.append(highest * (1.0 - pow(1.0 - float(row) / rows, 1.5)))
	for opening in openings:
		# One that is lower ends at a row too.
		if opening.height < highest:
			var nearest := 1
			for row in range(1, heights.size() - 1):
				if absf(heights[row] - opening.height) < absf(heights[nearest] - opening.height):
					nearest = row
			heights[nearest] = opening.height
	var last_open := heights.size() - 1
	if is_broken:
		var each: float = BROKEN_ROWS[HOLLOW_SIDES.find(sides)]
		var above := maxi(roundi((axis[-1].y - highest) / each), 2)
		for row in above:
			heights.append(lerpf(highest, axis[-1].y, (row + 1.0) / above))
		last_open = heights.size() - 1
	else:
		for ring in range(1, axis.size()):
			if axis[ring].y > highest + 0.3:
				heights.append(axis[ring].y)
	# How high a row is at that turn: the upper ones of a trunk that broke go up and down with its splinters.
	var height_at := func(row: int, turn: float) -> float:
		var over := heights[row] - highest - 0.1
		if not is_broken or over <= 0.0:
			return heights[row]
		var way := Vector2.from_angle(turn * TAU)
		var torn := 0.5 + 0.9 * uneven.get_noise_2d(way.x * 1.1 + 40.0, way.y * 1.1)
		var splinters := absf(uneven.get_noise_2d(way.x * 6.0 - 40.0, way.y * 6.0))
		return highest + 0.1 + over * (1.0 - hollow.broken * clampf(0.75 * torn + 0.9 * splinters, 0.0, 1.0))
	const LIP := 3
	var strips := openings.size()
	var of_strip := maxi(ceili(float(sides) / strips), 4) * (SPLINTERED if is_broken else 1)
	var across := of_strip + 1 + 2 * LIP
	# Of each strip of wood, from one opening to the next, its two sides.
	var parts: Array[Array] = []
	for strip in strips:
		parts.append([{"place": PackedVector3Array(), "uv": PackedVector2Array()}, {"place": PackedVector3Array(), "uv": PackedVector2Array()}])
	for row in heights.size():
		# Where each opening begins and ends in this row, and how open it is.
		var edges: Array[Dictionary] = []
		for opening in openings:
			var up := clampf(heights[row] / opening.height, 0.0, 1.0)
			var sample: Array = bark_at.call(ring_at.call(heights[row]), opening.turn)
			var radius: float = (sample[0] - sample[2] as Vector3).length()
			# A pointed arch that is widest near the ground.
			var open: float = opening.width * 0.5 * pow(1.0 - up * up, arch) * (1.0 + 0.35 * uneven.get_noise_1d(heights[row] * 1.5 + opening.own))
			var side_shift: float = 0.12 * opening.width * uneven.get_noise_2d(heights[row], 50.0 + opening.own) * (1.0 - up)
			var is_door: bool = is_solid and opening.height > DOOR.y
			if is_door and heights[row] < DOOR.y:
				open = maxf(open, DOOR.x)
				side_shift = 0.0
			edges.append({"open": open, "radius": radius, "middle": opening.turn + side_shift / radius / TAU, "gap": open / radius / TAU,
					"is_open": minf(open / 0.04, 1.0) if not is_door else 0.0,
					"lip": smoothstep(1.35, 0.95, heights[row] / opening.height) if not is_door else 0.0})
		for strip in strips:
			var one := edges[strip]
			var other := edges[(strip + 1) % strips]
			var from: float = one.middle + one.gap
			var to: float = other.middle - other.gap + (1.0 if strip == strips - 1 else 0.0)
			var on_row := func(turn: float, deep: float) -> Array:
				var place: Array = bark_at.call(ring_at.call(height_at.call(row, turn)), turn)
				var wall: float = hollow.wall * deep
				var out: Vector3 = place[0] - place[2]
				# The wood has grown thicker round the opening, all the way over it.
				var lip := maxf(exp(-pow(absf(turn - from) * TAU * one.radius / 0.16, 2.0)) * one.lip,
						exp(-pow(absf(turn - to) * TAU * other.radius / 0.16, 2.0)) * other.lip)
				out *= 1.0 + (0.07 * lip if deep < 0.5 else 0.0) - wall * (1.0 + 0.3 * uneven.get_noise_2d(turn * 9.0, heights[row] * 2.0)) / out.length()
				return [place[2] + out, place[1]]
			for side in 2:
				if side == 1 and row > last_open:
					continue
				var part: Dictionary = parts[strip][side]
				for column in across:
					var turn := from + (to - from) * clampf(float(column - LIP) / of_strip, 0.0, 1.0)
					var deep := float(side)
					if column < LIP or column > of_strip + LIP:
						# The lip is rolled: a quarter of a circle from the bark, and one from the inside.
						var edge := one if column < LIP else other
						var round_it := PI * 0.5 * (LIP - column if column < LIP else column - of_strip - LIP) / LIP
						deep = lerpf(side, 0.5, (1.0 - cos(round_it)) * edge.is_open)
						var bulge: float = 0.45 * hollow.wall * sin(round_it) / edge.radius / TAU * edge.is_open
						turn += -bulge if column < LIP else bulge
					var place: Array = on_row.call(turn, deep)
					part.place.append(place[0])
					part.uv.append(place[1])
		for strip in strips:
			var next := (strip + 1) % strips
			if edges[next].open != 0.0:
				continue
			for side in 2:
				if side == 1 and row > last_open:
					continue
				for column in range(of_strip + LIP, across):
					# Exactly, or the light shows a seam.
					parts[strip][side].place[row * across + column] = parts[next][side].place[row * across]
	if is_broken:
		# Over its broken edge, from the inside to the bark.
		for strip in strips:
			var top := (heights.size() - 1) * across
			for column in across:
				parts[strip][1].place.append(parts[strip][0].place[top + column])
				parts[strip][1].uv.append(parts[strip][1].uv[top + column] + Vector2(0.0, -hollow.wall))
	var out := {}
	for side in 2:
		var places := PackedVector3Array()
		var coordinates := PackedVector2Array()
		var indices := PackedInt32Array()
		for strip in strips:
			var part: Dictionary = parts[strip][side]
			var first := places.size()
			places.append_array(part.place)
			coordinates.append_array(part.uv)
			for row in part.place.size() / across - 1:
				for column in across - 1:
					var a: int = first + row * across + column
					var quad: Array = [a + across + 1, a + across, a, a + across + 1, a, a + 1]
					if side == 1:
						quad.reverse()
					indices.append_array(PackedInt32Array(quad))
		if not is_broken:
			# Its top: the trunk's tip, and the chamber's roof.
			var rim := PackedInt32Array()
			var first := 0
			for strip in strips:
				first += parts[strip][side].place.size()
				rim.append_array(PackedInt32Array(range(first - across, first)))
			var end := Vector3.ZERO
			for i in rim:
				end += places[i] / rim.size()
			var size: float = end.distance_to(places[rim[0]])
			places.append(end + Vector3.UP * (size if side == 0 else minf(size, 0.5 * highest)))
			coordinates.append(coordinates[rim[across / 2]] + Vector2(0.0, -0.3))
			for i in rim.size() - 1:
				var cap: Array = [places.size() - 1, rim[i], rim[i + 1]]
				if side == 1:
					cap.reverse()
				indices.append_array(PackedInt32Array(cap))
		var made := []
		made.resize(Mesh.ARRAY_MAX)
		made[Mesh.ARRAY_VERTEX] = places
		made[Mesh.ARRAY_NORMAL] = MeshUtils._smooth_normals(places, indices)
		made[Mesh.ARRAY_TEX_UV] = coordinates
		made[Mesh.ARRAY_INDEX] = indices
		out["bark" if side == 0 else "inside"] = made
	return out


## Gives every leaf card of [param tree] a chance of its own, 0 to 1, in the green of its vertices' colour, the same in
## every LOD: with it the foliage shader colours a card, and the leaves on it, unlike the others, and picks its clump of
## leaves. The blue says whether it shows one clump of the texture (0) or all of them (1): the further LODs have fewer
## and larger cards, and one clump on those would have giant leaves.
static func _tell_cards_apart(tree: Node3D, chance_seed: int) -> void:
	var chance := RandomNumberGenerator.new()
	chance.seed = chance_seed
	var middles := PackedVector3Array()  # Of LOD0's cards: a further LOD has some of them, larger, at the same places.
	var chances := PackedFloat32Array()
	for lod in LOD_COUNT:
		for node: MeshInstance3D in tree.find_children("*_LOD%d" % lod, "MeshInstance3D", false, false):
			var mesh := node.mesh as ArrayMesh
			var foliage := mesh.surface_find_by_name("foliage")
			if foliage == -1:
				continue
			var arrays := mesh.surface_get_arrays(foliage)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			if colors.is_empty():
				continue  # Balls of leaves, not cards.
			var one_or_all := float(lod > 0 and sqrt(middles.size() / (vertices.size() / 4.0)) > ALL_CLUMPS_FROM)
			var before := -1
			for first in range(0, vertices.size(), 4):
				var middle := (vertices[first] + vertices[first + 2]) * 0.5
				var card := chances.size()
				if lod == 0:
					middles.append(middle)
					chances.append(chance.randf())
				else:
					for other in middles.size():
						if middles[other].distance_to(middle) < 0.0005:
							card = other
							break
					if card == before:
						card += 1  # Two cards can cross at one place.
					before = card
				for i in 4:
					colors[first + i].g = chances[card]
					colors[first + i].b = one_or_all
			arrays[Mesh.ARRAY_COLOR] = colors
			node.mesh = _with_surface_arrays(mesh, foliage, arrays)


## Finishes the bark the generator made: whole texture repeats round each tube ([method wrapped_bark_uvs]), branches
## that run out into their parents ([method _taper_joins]), and fewer sides and branches in the further LODs of
## [param tree] ([method _thinned_bark]).
static func _finish_bark(tree: Node3D, species: CosmoTreePreset) -> void:
	var node := tree.find_children("*_LOD0", "MeshInstance3D", false, false)[0] as MeshInstance3D
	var mesh := node.mesh as ArrayMesh
	var bark := mesh.surface_find_by_name("bark")
	if bark == -1:
		return
	var whole := mesh.surface_get_arrays(bark)
	var width := (species.trunk_material as ShaderMaterial).get_shader_parameter(&"albedo_texture").get_width() as float
	var uvs := wrapped_bark_uvs(whole, species.texel_density / width)
	whole[Mesh.ARRAY_VERTEX] = _taper_joins(whole, uvs)
	if species.get_meta(&"snapped") > 0.0:
		_snap(whole, species.get_meta(&"snapped"), species.get_meta(&"seed"))
	whole[Mesh.ARRAY_TEX_UV] = uvs
	if not (species.get_meta(&"winds") as Dictionary).is_empty():
		whole = _more_rings(whole, species.trunk_params.amount)
	if _is_moved(species):
		whole[Mesh.ARRAY_VERTEX] = _moved(whole[Mesh.ARRAY_VERTEX], species)
	whole[Mesh.ARRAY_NORMAL] = MeshUtils._smooth_normals(whole[Mesh.ARRAY_VERTEX], whole[Mesh.ARRAY_INDEX])
	for lod in LOD_COUNT:
		_change_surface(tree, lod, "bark", func(_arrays: Array) -> Array:
			return _thinned_bark(whole, lod, species.trunk_params.amount))


## Whether the tree of [param species] winds or has storeys.
static func _is_moved(species: CosmoTreePreset) -> bool:
	return not (species.get_meta(&"winds") as Dictionary).is_empty() or not (species.get_meta(&"storeys") as Dictionary).is_empty()


static func _moved(places: PackedVector3Array, species: CosmoTreePreset) -> PackedVector3Array:
	var moved := places
	if not (species.get_meta(&"storeys") as Dictionary).is_empty():
		moved = _in_storeys(moved, species.get_meta(&"storeys"))
	if not (species.get_meta(&"winds") as Dictionary).is_empty():
		moved = _wound(moved, species)
	return moved


## [param places] of a tree, moved up or down towards the nearest of its [param storeys].
static func _in_storeys(places: PackedVector3Array, storeys: Dictionary) -> PackedVector3Array:
	var closer := 1.0 / (1.0 - clampf(storeys.flat, 0.0, FLATTEST))
	var moved := places.duplicate()
	for i in moved.size():
		var up: float = (moved[i].y - storeys.from) / storeys.each
		var storey := roundf(up)
		if storey >= 0.0:
			# Halfway between two it stays where it is, so that nothing passes anything else.
			var off := 2.0 * (up - storey)
			moved[i].y = storeys.from + storeys.each * (storey + 0.5 * signf(off) * pow(absf(off), closer))
	return moved


## [param places] of the tree of [param species], moved to the side as far as its trunk winds at their height.
static func _wound(places: PackedVector3Array, species: CosmoTreePreset) -> PackedVector3Array:
	var winds: Dictionary = species.get_meta(&"winds")
	var way := Vector3.RIGHT.rotated(Vector3.UP, fposmod(species.get_meta(&"seed") * 2.39996, TAU))
	var aside := way.cross(Vector3.UP)
	var moved := places.duplicate()
	for i in moved.size():
		var up := maxf(moved[i].y, 0.0)
		var far: float = winds.by * smoothstep(0.0, STRAIGHT * winds.each, up)
		moved[i] += far * (way * sin(TAU * up / winds.each) + 0.6 * aside * sin(TAU * 0.63 * up / winds.each))
	return moved


## The bark [param arrays] with [constant MORE_RINGS] times as many rings on the first [param trunks] tubes, on the straight lines between those that there are.
static func _more_rings(arrays: Array, trunks: int) -> Array:
	var tubes := bark_tubes(arrays)
	var out := _no_arrays()
	var places := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for t in tubes.size():
		var first: int = tubes[t].first
		var across: int = tubes[t].columns + 1
		var rings: int = tubes[t].rings
		var times := MORE_RINGS if t < trunks else 1
		var start := places.size()
		var rows := (rings - 1) * times + 1
		for row in rows:
			var ring := mini(row / times, rings - 1)
			var up := float(row % times) / times
			for side in across:
				var at := first + ring * across + side
				var above := at + across if up > 0.0 else at
				places.append((arrays[Mesh.ARRAY_VERTEX][at] as Vector3).lerp(arrays[Mesh.ARRAY_VERTEX][above], up))
				uvs.append((arrays[Mesh.ARRAY_TEX_UV][at] as Vector2).lerp(arrays[Mesh.ARRAY_TEX_UV][above], up))
		var tip := places.size()
		places.append(arrays[Mesh.ARRAY_VERTEX][first + rings * across])
		uvs.append(arrays[Mesh.ARRAY_TEX_UV][first + rings * across])
		for row in rows:
			for side in across - 1:
				var a := start + row * across + side
				if row == rows - 1:
					indices.append_array([tip, a, a + 1])
				else:
					indices.append_array([a + across + 1, a + across, a, a + across + 1, a, a + 1])
	out[Mesh.ARRAY_VERTEX] = places
	out[Mesh.ARRAY_TEX_UV] = uvs
	out[Mesh.ARRAY_INDEX] = indices
	return out


## Has the leaves of [param tree], and what is solid of it, go with its bark, which winds or has storeys ([method _moved]).
static func _move_crown(tree: Node3D, species: CosmoTreePreset) -> void:
	# A card in a storey is flatter too, but seen from the side there must be something of it.
	var flatter: float = 1.0 - CARD_FLATTER * float(species.get_meta(&"storeys").get("flat", 0.0))
	for lod in LOD_COUNT:
		_change_surface(tree, lod, "foliage", func(arrays: Array) -> Array:
			# Each card as a whole: the same card of a further LOD, which is larger, has the same middle.
			var places: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var middles := PackedVector3Array()
			for first in range(0, places.size(), 4):
				middles.append((places[first] + places[first + 2]) * 0.5)
			var moved := _moved(middles, species)
			for i in places.size():
				var away := places[i] - middles[i / 4]
				away.y *= flatter
				places[i] = moved[i / 4] + away
			arrays[Mesh.ARRAY_VERTEX] = places
			return arrays)
	for solid: CollisionShape3D in tree.find_children("*", "CollisionShape3D", true, false):
		var shape := solid.shape as ConcavePolygonShape3D
		shape.set_faces(_moved(shape.get_faces(), species))


## Takes the leaf cards of [param tree] away that are higher than some [param height] metres, in every LOD the same ones.
static func _bare_top(tree: Node3D, height: float) -> void:
	for lod in LOD_COUNT:
		_change_surface(tree, lod, "foliage", func(arrays: Array) -> Array:
			var places: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			var kept := PackedInt32Array()
			var old: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for i in range(0, old.size(), 6):
				var card := old[i] / 4 * 4
				if (places[card].y + places[card + 2].y) / 2.0 < height + RAGGED * (2.0 * colors[card].g - 1.0):
					kept.append_array(old.slice(i, i + 6))
			# Only the indices: the generator's cards have six each.
			arrays[Mesh.ARRAY_INDEX] = kept
			return arrays)


## The vertices of a LOD0 bark surface's [param arrays], with the underside
## of every branch starting further down its parent, in a point just under the
## bark. The generator starts a branch as a blunt tube on its parent's axis:
## a thick one comes out of the bark at its full width, like a sawn-off beam
## (#198). Only first rings change, so the crown keeps its shape. Roots, and
## branches that don't lean along their parent, have no underside towards its
## base and stay as they are. Lengthens the bark's coordinates in [param uvs]
## along with the underside.
static func _taper_joins(arrays: Array, uvs: PackedVector2Array) -> PackedVector3Array:
	var original: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var vertices := original.duplicate()
	var tubes := bark_tubes(arrays)
	var triangles := _tube_triangles(tubes, arrays[Mesh.ARRAY_INDEX])
	var axes: Array[PackedVector3Array] = []
	for tube in tubes:
		axes.append(_tube_axis(tube, original))
		var centre := axes[-1][0]
		var radius := centre.distance_to(original[tube.first])
		# The parent comes before its branches, and they start on its axis.
		var nearest := radius * 0.5
		var parent := -1
		var segment := 0
		for p in axes.size() - 1:
			for s in axes[p].size() - 1:
				var distance := centre.distance_to(
					Geometry3D.get_closest_point_to_segment(centre, axes[p][s], axes[p][s + 1]))
				if distance < nearest:
					nearest = distance
					parent = p
					segment = s
		if parent == -1:
			continue
		var along := axes[parent]
		var direction := centre.direction_to(axes[-1][1])
		if direction.dot(along[segment].direction_to(along[segment + 1])) < 0.1:
			continue

		# Down the parent's axis, round its bends, short of its open base.
		var drop := radius * HEEL_DROP
		var down := centre
		while segment > 0 and down.distance_to(along[segment]) < drop:
			drop -= down.distance_to(along[segment])
			down = along[segment]
			segment -= 1
		down = down.move_toward(along[segment], minf(drop, down.distance_to(along[segment]) * 0.8))
		var outwards := direction.slide(along[segment].direction_to(along[segment + 1])).normalized()
		# The parent's surface is as its own join left it.
		var heel := _under_bark(down, down + outwards * radius * 100.0, vertices, triangles[parent])
		var under := (heel - centre).slide(direction).normalized()
		for i: int in range(tube.first, tube.first + tube.columns + 1):
			var place := original[i]
			var share := smoothstep(0.3, 0.7, centre.direction_to(place).dot(under))
			# Not quite to one point: no two vertices of a ring may coincide.
			var moved := _under_bark(down, place.lerp(heel, 0.95 * share), vertices, triangles[parent])
			var next: int = i + tube.columns + 1
			var stretch := moved.distance_to(original[next]) / place.distance_to(original[next])
			uvs[i].y = uvs[next].y + (uvs[i].y - uvs[next].y) * stretch
			vertices[i] = moved
	return vertices


## Has whatever in the bark of [param arrays] is thicker than a twig end in splinters, up to [param far] times its radius long, round a hole that goes
## as deep, instead of in a point.
static func _snap(arrays: Array, far: float, chance_seed: int) -> void:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var chance := RandomNumberGenerator.new()
	chance.seed = chance_seed + 410
	for tube in bark_tubes(arrays):
		var axis := _tube_axis(tube, vertices)
		var first: int = tube.first + (tube.rings - 1) * (tube.columns + 1)
		var radius := axis[-1].distance_to(vertices[first])
		if radius < SNAPS_FROM:
			continue
		var along := axis[-2].direction_to(axis[-1])
		# It broke slantwise: one side stands higher.
		var high_side := (vertices[first + chance.randi_range(0, tube.columns - 1)] - axis[-1]).normalized()
		for column: int in tube.columns:
			var i := first + column
			var out := vertices[i] - axis[-1]
			var long := 0.45 * out.normalized().dot(high_side) + (chance.randf_range(0.2, 0.7) if column % 2 else chance.randf_range(-0.6, -0.1))
			vertices[i] = axis[-1] + out * (0.8 if column % 2 else 1.0) + along * long * far * radius
		vertices[first + tube.columns] = vertices[first]
		vertices[first + tube.columns + 1] = axis[-1] - along * far * radius * 0.8
	arrays[Mesh.ARRAY_VERTEX] = vertices


## The middle of each ring of [param tube], from its base.
static func _tube_axis(tube: Dictionary, vertices: PackedVector3Array) -> PackedVector3Array:
	var axis := PackedVector3Array()
	for ring: int in tube.rings:
		var middle := Vector3.ZERO
		for j: int in tube.columns:
			middle += vertices[tube.first + ring * (tube.columns + 1) + j]
		axis.append(middle / tube.columns)
	return axis


## The part of a bark surface's [param indices] that each of [param tubes]
## has.
static func _tube_triangles(tubes: Array[Dictionary], indices: PackedInt32Array) -> Array[PackedInt32Array]:
	var out: Array[PackedInt32Array] = []
	# The generator writes the triangles tube by tube, like the vertices.
	var start := 0
	for t in tubes.size():
		var end := start
		while end < indices.size() and (t == tubes.size() - 1 or indices[end] < tubes[t + 1].first):
			end += 1
		out.append(indices.slice(start, end))
		start = end
	return out


## [param to], or the point that far under the bark of [param triangles]
## towards it (HEEL_DEPTH) when it lies further out. [param from] is inside.
static func _under_bark(from: Vector3, to: Vector3, vertices: PackedVector3Array,
		triangles: PackedInt32Array) -> Vector3:
	var share := 1.0
	for t in range(0, triangles.size(), 3):
		var hit: Variant = Geometry3D.segment_intersects_triangle(from, from + (to - from) / HEEL_DEPTH,
			vertices[triangles[t]], vertices[triangles[t + 1]], vertices[triangles[t + 2]])
		if hit != null:
			share = minf(share, from.distance_to(hit) * HEEL_DEPTH / from.distance_to(to))
	return from.lerp(to, share)


## The tubes of a LOD0 bark surface's [param arrays], each as {"first": its
## first vertex, "columns": the vertices round it without the one that closes
## the ring, "rings"}. The generator writes a tube's vertices ring after
## ring, then the tip of its cap, and the last vertex of a ring repeats the
## first one's place.
static func bark_tubes(arrays: Array) -> Array[Dictionary]:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	# No triangle joins two tubes: one ends where no triangle reaches past it.
	var reach := PackedInt32Array(range(vertices.size()))
	for t in range(0, indices.size(), 3):
		var low := mini(indices[t], mini(indices[t + 1], indices[t + 2]))
		reach[low] = maxi(reach[low], maxi(indices[t], maxi(indices[t + 1], indices[t + 2])))
	var tubes: Array[Dictionary] = []
	var first := 0
	var last := 0
	for i in vertices.size():
		last = maxi(last, reach[i])
		if i < last:
			continue
		var columns := 1
		while vertices[first + columns] != vertices[first]:
			columns += 1
		tubes.append({"first": first, "columns": columns, "rings": (i + 1 - first) / (columns + 1)})
		first = i + 1
		last = first
	return tubes


## The texture coordinates of a LOD0 bark surface's [param arrays] with whole
## repeats round each tube: as many as fit best, at [param density] repeats
## per metre, a tenth of the way along it (low on the trunk, where the
## player sees the bark up close), at least one.
## The generator maps the bark by the distance round the tube, so where the
## tube widens or narrows the grain slants, and it meets in a V on the far
## side (#197). Only the horizontal coordinate changes here.
static func wrapped_bark_uvs(arrays: Array, density: float) -> PackedVector2Array:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	# A copy: a packed array in an Array is shared, not copied.
	var uvs := (arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array).duplicate()
	for tube in bark_tubes(arrays):
		var first: int = tube.first
		var columns: int = tube.columns
		# The generator centres each ring's coordinates on the tube's offset.
		var centre := (uvs[first].x + uvs[first + columns].x) / 2.0
		# The last ring up to a tenth of the way: v falls from the base to the tip.
		var tenth := lerpf(uvs[first].y, uvs[first + (tube.rings - 1) * (columns + 1)].y, 0.1)
		var ring := first
		while uvs[ring + columns + 1].y >= tenth:
			ring += columns + 1
		var girth := 0.0
		for j in columns:
			girth += vertices[ring + j].distance_to(vertices[ring + j + 1])
		var repeats := maxi(1, roundi(girth * density))
		for i in tube.rings * (columns + 1):
			uvs[first + i].x = centre + repeats * (0.5 - float(i % (columns + 1)) / columns)
	return uvs


## A copy of [param mesh] with [param arrays] as its surface [param changed].
static func _with_surface_arrays(mesh: ArrayMesh, changed: int, arrays: Array) -> ArrayMesh:
	var out := ArrayMesh.new()
	for i in mesh.get_surface_count():
		out.add_surface_from_arrays(mesh.surface_get_primitive_type(i),
			arrays if i == changed else mesh.surface_get_arrays(i))
		out.surface_set_name(i, mesh.surface_get_name(i))
		out.surface_set_material(i, mesh.surface_get_material(i))
	return out


## The triangles of each LOD of [param tree], from LOD0.
static func lod_triangles(tree: Node) -> Array[int]:
	var out: Array[int] = []
	for lod in LOD_COUNT:
		var count := 0
		for node in tree.find_children("*_LOD%d" % lod, "MeshInstance3D", false, false):
			var mesh: Mesh = (node as MeshInstance3D).mesh
			for surface in mesh.get_surface_count():
				count += (mesh as ArrayMesh).surface_get_array_index_len(surface) / 3
		out.append(count)
	return out
