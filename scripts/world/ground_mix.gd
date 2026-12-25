class_name GroundMix
extends RefCounted
## The grounds of the continent and how they are mixed (#282, #305;
## docs/design/world-building.md, "How a ground is mixed"): reads [constant PATH] and puts it in
## the arrays of the ground's shader, scenes/world/ground.gdshader. A new ground is a family in
## that file, and its textures.
##
## The regions are painted with the numbers of the grounds, not of the textures: a ground's
## number is its place in [code]painted[/code]. tools/worldgen/paint.py reads the same list.

const PATH := "res://data/world/ground_mix.json"
const TEXTURES := "res://assets/ground/ground_textures.tres"
const MATERIAL := "res://assets/ground/ground_material.tres"
## From where to where the grounds take on their colour from afar, in metres: "afar" in the shader.
const AFAR := Vector2(18.0, 130.0)
## How much every ground varies over tens and over hundreds of metres: ground_variation.gdshaderinc.
const VARY := Vector2(0.16, 0.22)
## The texture that is the foot of the grass.
const TURF := "soil_turf"
## As in the shader.
const MAX_PAINTED := 32
const MAX_FAMILIES := 16
const MAX_LAYERS := 96
const MAX_LAYERS_EACH := 12

## Every setting, with what it is when the file does not say. What each means is in
## docs/design/world-building.md, "How a ground is mixed".
const FAMILY := {"cool": [1.0, 1.0, 1.0], "warm": [1.0, 1.0, 1.0], "tone": [0.0, 0.0, 0.0, 0.0, 0.0],
	"bands": 0.0, "band_metres": 3.0, "shore": 1.0, "damp": 0.0, "layers": []}
const LAYER := {"texture": "", "times": 1.0, "hexagon": 0.8, "turn": 1.0, "cover": 1.0, "sizes": [1.0, 1.0, 1.0, 1.0, 1.0],
	"soft": 0.2, "relief": 1.0, "bump": 1.0, "sides": false, "shades": false, "slope": [90.0, 90.0], "bare": 0.0,
	"shore": 0.0, "line": [0.0, 1.0, 0.0], "tint": [1.0, 1.0, 1.0], "from": 0.0}
const PAINTED := {"family": "", "bare": 0.0, "afar": [1.0, 1.0, 1.0], "afar_strength": 0.0, "grass": 0.0}


static func read(path := PATH) -> Dictionary:
	var found: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return found if found is Dictionary else {}


## The grounds that the regions are painted with, in the order of their numbers.
static func grounds(mix := read()) -> Array:
	return mix.get("painted", {}).keys()


## Lays the grounds on [param terrain], in or out of the tree.
static func lay_on(terrain: Terrain3D, sea_level: float) -> void:
	terrain.material = load(MATERIAL)
	terrain.assets = load(TEXTURES)
	# Not with set_shader_param(): Terrain3D 1.1.0 forgets what it is told before the terrain
	# is in the tree.
	var given: Dictionary = terrain.material.get(&"_shader_parameters").duplicate()
	given.merge(parameters(read(), terrain.assets), true)
	given["sea_level"] = sea_level
	# Until there is grass (GrassField).
	given["afar_with_grass"] = Vector3(AFAR.x, AFAR.y, 0.0)
	terrain.material.set(&"_shader_parameters", given)


## What is wrong with [param mix] for the textures of [param assets], a line for each; empty
## when it is all right.
static func problems(mix: Dictionary, assets: Terrain3DAssets) -> PackedStringArray:
	var found := PackedStringArray()
	var names := _names(assets)
	var families: Dictionary = mix.get("families", {})
	var painted: Dictionary = mix.get("painted", {})
	if families.is_empty() or families.size() > MAX_FAMILIES:
		found.append("it has %d families, and must have 1 to %d" % [families.size(), MAX_FAMILIES])
	var count := 0
	for id: String in families:
		_check(families[id], FAMILY, "family " + id, found)
		var layers: Array = families[id].get("layers", [])
		count += layers.size()
		if layers.is_empty() or layers.size() > MAX_LAYERS_EACH:
			found.append("family %s has %d layers, and must have 1 to %d" % [id, layers.size(), MAX_LAYERS_EACH])
		for i in layers.size():
			var what := "layer %d of family %s" % [i, id]
			_check(layers[i], LAYER, what, found)
			if not names.has(layers[i].get("texture", "")):
				found.append("%s has no known texture: \"%s\"" % [what, layers[i].get("texture", "")])
			if layers[i].get("times", 1.0) <= 0.0:
				found.append(what + " has no size")
	if count > MAX_LAYERS:
		found.append("it has %d layers, and can have %d" % [count, MAX_LAYERS])
	if painted.is_empty() or painted.size() > MAX_PAINTED:
		found.append("it paints %d grounds, and must paint 1 to %d" % [painted.size(), MAX_PAINTED])
	for id: String in painted:
		_check(painted[id], PAINTED, "painted " + id, found)
		if not families.has(painted[id].get("family", "")):
			found.append("painted %s has no known family: \"%s\"" % [id, painted[id].get("family", "")])
	return found


## The shader's parameters for [param mix], which has no [method problems].
static func parameters(mix: Dictionary, assets: Terrain3DAssets) -> Dictionary:
	var names := _names(assets)
	var arrays := {}
	for array: Array in [["painted_as", MAX_PAINTED], ["painted_afar", MAX_PAINTED], ["family_layers", MAX_FAMILIES],
			["family_cool", MAX_FAMILIES], ["family_warm", MAX_FAMILIES], ["family_tone", MAX_FAMILIES], ["family_finest", MAX_FAMILIES],
			["layer_texture", MAX_LAYERS], ["layer_cover", MAX_LAYERS], ["layer_sizes", MAX_LAYERS], ["layer_finest", MAX_LAYERS],
			["layer_place", MAX_LAYERS], ["layer_line", MAX_LAYERS], ["layer_tint", MAX_LAYERS]]:
		var values := PackedVector4Array()
		values.resize(array[1])
		arrays[array[0]] = values
	var ids: Array = mix.families.keys()
	var at := 0
	for f in ids.size():
		var family := FAMILY.merged(mix.families[ids[f]], true)
		arrays.family_layers[f] = Vector4(at, family.layers.size(), family.bands, family.band_metres)
		arrays.family_cool[f] = _colour(family.cool, family.shore)
		arrays.family_warm[f] = _colour(family.warm, family.damp)
		arrays.family_finest[f] = Vector4(family.tone[0], 0, 0, 0)
		arrays.family_tone[f] = _four(family.tone.slice(1))
		for given: Dictionary in family.layers:
			var layer := LAYER.merged(given, true)
			var sizes := _four(layer.sizes.slice(1))
			# The five together are as strong as one noise.
			var strength := sqrt(sizes.length_squared() + layer.sizes[0] * layer.sizes[0])
			# On how much of the ground it lies is how much of the noise is above this.
			var above := normal_above(layer.cover) * sqrt(1.0 + 0.35 * 0.35 + layer.soft * layer.soft)
			arrays.layer_texture[at] = Vector4(names[layer.texture], 1.0 / layer.times, layer.hexagon, layer.turn)
			arrays.layer_cover[at] = Vector4(above, layer.soft, layer.relief, (1 if layer.sides else 0) + (2 if layer.shades else 0))
			arrays.layer_sizes[at] = sizes / strength
			arrays.layer_finest[at] = Vector4(layer.sizes[0] / strength, 0, 0, 0)
			# On every slope, unless it says otherwise.
			var ends := cos(deg_to_rad(layer.slope[1])) if layer.slope[1] < 90.0 else -2.0
			var all := cos(deg_to_rad(layer.slope[0])) if layer.slope[1] < 90.0 else -1.0
			arrays.layer_place[at] = Vector4(ends, all, layer.bare, layer.shore)
			arrays.layer_line[at] = Vector4(layer.line[0], layer.line[1], layer.line[2], layer.bump)
			arrays.layer_tint[at] = _colour(layer.tint, layer.from)
			at += 1
	var painted_ids: Array = mix.painted.keys()
	for i in painted_ids.size():
		var painted := PAINTED.merged(mix.painted[painted_ids[i]], true)
		arrays.painted_as[i] = Vector4(ids.find(painted.family), painted.bare, painted.afar_strength, painted.grass)
		var colour := Color(painted.afar[0], painted.afar[1], painted.afar[2]).srgb_to_linear()
		arrays.painted_afar[i] = Vector4(colour.r, colour.g, colour.b, 0)
	return arrays


## The parameters of scenes/world/grass.gdshader that depend on the ground: the colours of the first
## that has grass on it, and where its first layer of turf lies, for the grass is thin where that is
## not.
static func look_of_grass(mix := read()) -> Dictionary:
	for id: String in mix.painted:
		var painted := PAINTED.merged(mix.painted[id], true)
		if painted.grass <= 0.0:
			continue
		var family := FAMILY.merged(mix.families[painted.family], true)
		var look := {"green": Color(painted.afar[0], painted.afar[1], painted.afar[2]),
				"cool": Vector3(family.cool[0], family.cool[1], family.cool[2]), "warm": Vector3(family.warm[0], family.warm[1], family.warm[2])}
		for i in family.layers.size():
			var layer := LAYER.merged(family.layers[i], true)
			if layer.texture == TURF:
				# As in parameters() and in the ground's shader.
				var sizes := _four(layer.sizes.slice(1))
				look.turf_sizes = sizes / sqrt(sizes.length_squared() + layer.sizes[0] * layer.sizes[0])
				look.turf_from = normal_above(layer.cover) * sqrt(1.0 + 0.35 * 0.35 + layer.soft * layer.soft)
				look.turf_field = Vector4(int(i % 4 == 0), int(i % 4 == 1), int(i % 4 == 2), int(i % 4 == 3))
				break
		return look
	return {}


## Above which value this [param share] of a normal spread lies, 0 to 1.
static func normal_above(share: float) -> float:
	if share >= 0.999:
		return -9.0
	if share <= 0.001:
		return 9.0
	# Abramowitz and Stegun, 26.2.23, which is within 0.0005.
	var t := sqrt(-2.0 * log(minf(share, 1.0 - share)))
	var found := t - (2.515517 + 0.802853 * t + 0.010328 * t * t) / (1.0 + 1.432788 * t + 0.189269 * t * t + 0.001308 * t * t * t)
	return found if share < 0.5 else -found


static func _names(assets: Terrain3DAssets) -> Dictionary:
	var names := {}
	for id in assets.get_texture_count():
		names[assets.get_texture_asset(id).name] = id
	return names


static func _check(given: Dictionary, known: Dictionary, what: String, found: PackedStringArray) -> void:
	for key: String in given:
		if not known.has(key):
			found.append("%s has an unknown setting: %s" % [what, key])
		elif known[key] is Array and key != "layers" and (not given[key] is Array or given[key].size() != known[key].size()):
			found.append("%s needs %d numbers for %s" % [what, known[key].size(), key])


static func _colour(three: Array, w: float) -> Vector4:
	return Vector4(three[0], three[1], three[2], w)


static func _four(four: Array) -> Vector4:
	return Vector4(four[0], four[1], four[2], four[3])
