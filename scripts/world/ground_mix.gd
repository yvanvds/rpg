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
const MAX_FAMILIES := 25
const MAX_LAYERS := 128
const MAX_LAYERS_EACH := 12

## Every setting, with what it is when the file does not say. What each means is in
## docs/design/world-building.md, "How a ground is mixed".
const FAMILY := {"cool": [1.0, 1.0, 1.0], "warm": [1.0, 1.0, 1.0], "tone": [0.0, 0.0, 0.0, 0.0, 0.0],
	"bands": 0.0, "band_metres": 3.0, "shore": 1.0, "damp": 0.0, "by_region": 0.0, "layers": []}
const LAYER := {"texture": "", "times": 1.0, "hexagon": 0.8, "turn": 1.0, "cover": 1.0, "sizes": [1.0, 1.0, 1.0, 1.0, 1.0],
	"soft": 0.2, "relief": 1.0, "bump": 1.0, "sides": false, "shades": false, "slope": [90.0, 90.0], "bare": 0.0,
	"wet": 0.0, "loose": 0.0, "stones": 0.0,
	"shore": 0.0, "line": [0.0, 1.0, 0.0], "tint": [1.0, 1.0, 1.0], "from": 0.0, "holds": 1.0, "own": 0.0}
const PAINTED := {"family": "", "bare": 0.0, "afar": [1.0, 1.0, 1.0], "afar_dry": [1.0, 1.0, 1.0], "afar_strength": 0.0, "grass": 0.0, "tufts": "",
	"by_water": "", "bed": 0.0, "tracks": "", "tracks_wet": "", "loose": "", "road": 0.0, "worn": [0.0, 1.0, 0.0]}
const TUFTS := {"on": "", "strays": 0.0, "high": [0.15, 0.35], "wide": [0.05, 0.18], "full": 0.5, "blade": 1.0, "lean": 0.4,
	"sways": 1.0, "fresh": [0.42, 0.46, 0.23], "old": [0.66, 0.58, 0.34], "dry": 0.2, "heads": 0.0, "above": [0.0, 0.0]}
## What a foot does to a ground (GroundTracks). The lengths are in metres, and "lasts" is in seconds.
const TRACKS := {"deep": 0.03, "rim": 0.01, "wall": 0.03, "ragged": 0.01, "sole": 0.0, "drag": 0.0, "sinks": 0.0, "lasts": 120.0,
	"puff": 0.0, "puff_colour": [1.0, 1.0, 1.0], "puff_hangs": 1.0}
## What lies loose on a ground ([LooseGround]): how many of its grains glint, how much of it the wind takes along, both
## from 0 to 1, and the colour of that in the air.
const LOOSE := {"glints": 0.0, "blows": 0.0, "colour": [1.0, 1.0, 1.0]}
## The place across a road where there is none near, as tools/worldgen/paint.py puts it in the red of the colour map: 0 in
## the middle of a road, and 1 at its edge.
const NO_ROAD := 4.0
## How many times four numbers a ground has in grass_tufts.glsl.
const TUFTS_SIZE := 8


static func read(path := PATH) -> Dictionary:
	var found: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return found if found is Dictionary else {}


## The grounds that the regions are painted with, in the order of their numbers.
static func grounds(mix := read()) -> Array:
	return mix.get("painted", {}).keys()


## Whether grass covers the ground [param painted] as a sward. On others that have grass it stands in
## separate tufts, of the kind that "tufts" says.
static func is_sward(painted: Dictionary) -> bool:
	return painted.get("grass", 0.0) > 0.0 and painted.get("tufts", "").is_empty()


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
		for key: String in ["tufts", "by_water"]:
			var kind: String = painted[id].get(key, "")
			if not kind.is_empty() and not mix.get("tufts", {}).has(kind):
				found.append("painted %s has no known tufts: \"%s\"" % [id, kind])
		for key: String in ["tracks", "tracks_wet"]:
			var kind: String = painted[id].get(key, "")
			if not kind.is_empty() and not mix.get("tracks", {}).has(kind):
				found.append("painted %s has no known tracks: \"%s\"" % [id, kind])
		var lies: String = painted[id].get("loose", "")
		if not lies.is_empty() and not mix.get("loose", {}).has(lies):
			found.append("painted %s has nothing known that lies loose: \"%s\"" % [id, lies])
	for id: String in mix.get("loose", {}):
		_check(mix.loose[id], LOOSE, "loose " + id, found)
	for id: String in mix.get("tufts", {}):
		_check(mix.tufts[id], TUFTS, "tufts " + id, found)
	for id: String in mix.get("tracks", {}):
		_check(mix.tracks[id], TRACKS, "tracks " + id, found)
		if mix.tracks[id].get("lasts", 1.0) <= 0.0:
			found.append("tracks %s do not last" % id)
	return found


## The shader's parameters for [param mix], which has no [method problems].
static func parameters(mix: Dictionary, assets: Terrain3DAssets) -> Dictionary:
	var names := _names(assets)
	var arrays := {}
	for array: Array in [["painted_as", MAX_PAINTED], ["painted_afar", MAX_PAINTED], ["painted_dry", MAX_PAINTED],
			["painted_loose", MAX_PAINTED], ["family_layers", MAX_FAMILIES],
			["family_cool", MAX_FAMILIES], ["family_warm", MAX_FAMILIES], ["family_tone", MAX_FAMILIES], ["family_finest", MAX_FAMILIES],
			["layer_texture", MAX_LAYERS], ["layer_cover", MAX_LAYERS], ["layer_sizes", MAX_LAYERS], ["layer_finest", MAX_LAYERS],
			["layer_place", MAX_LAYERS], ["layer_land", MAX_LAYERS], ["layer_line", MAX_LAYERS], ["layer_tint", MAX_LAYERS]]:
		var values := PackedVector4Array()
		values.resize(array[1])
		arrays[array[0]] = values
	var ids: Array = mix.families.keys()
	# The families of the grounds that take tracks, or on which something lies loose: the shader draws those on them alone.
	var soft := {}
	for id: String in mix.painted:
		if not (mix.painted[id].get("tracks", "") + mix.painted[id].get("loose", "")).is_empty():
			soft[mix.painted[id].family] = true
	var at := 0
	for f in ids.size():
		var family := FAMILY.merged(mix.families[ids[f]], true)
		arrays.family_layers[f] = Vector4(at, family.layers.size(), family.bands, family.band_metres)
		arrays.family_cool[f] = _colour(family.cool, family.shore)
		arrays.family_warm[f] = _colour(family.warm, family.damp)
		arrays.family_finest[f] = Vector4(family.tone[0], family.by_region, 0, 0)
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
			arrays.layer_finest[at] = Vector4(layer.sizes[0] / strength, layer.own, 0, 0)
			# On every slope, unless it says otherwise.
			var ends := cos(deg_to_rad(layer.slope[1])) if layer.slope[1] < 90.0 else -2.0
			var all := cos(deg_to_rad(layer.slope[0])) if layer.slope[1] < 90.0 else -1.0
			arrays.layer_place[at] = Vector4(ends, all, layer.bare, layer.shore)
			arrays.layer_land[at] = Vector4(layer.wet, layer.loose, layer.stones, layer.holds if soft.has(ids[f]) else 0.0)
			arrays.layer_line[at] = Vector4(layer.line[0], layer.line[1], layer.line[2], layer.bump)
			arrays.layer_tint[at] = _colour(layer.tint, layer.from)
			at += 1
	var painted_ids: Array = mix.painted.keys()
	for i in painted_ids.size():
		var painted := PAINTED.merged(mix.painted[painted_ids[i]], true)
		arrays.painted_as[i] = Vector4(ids.find(painted.family), painted.bare, painted.afar_strength, painted.grass if is_sward(painted) else 0.0)
		var colour := Color(painted.afar[0], painted.afar[1], painted.afar[2]).srgb_to_linear()
		arrays.painted_afar[i] = Vector4(colour.r, colour.g, colour.b, painted.bed)
		var dry := _dry(painted)
		arrays.painted_dry[i] = Vector4(dry.r, dry.g, dry.b, 0)
		if painted.road > 0.0:
			# A road has no colour of its own from afar.
			arrays.painted_dry[i] = Vector4(painted.worn[0], maxf(painted.worn[1], 0.01), painted.worn[2], painted.road / 2.0)
		if not painted.loose.is_empty():
			var lies := LOOSE.merged(mix.loose[painted.loose], true)
			arrays.painted_loose[i] = Vector4(lies.glints, lies.blows, 0, 0)
	return arrays


## The parameters of scenes/world/grass.gdshader that depend on the ground: the colours of the first
## that is covered with it, and where its first layer of turf lies, for the grass is thin where that is
## not.
static func look_of_grass(mix := read()) -> Dictionary:
	for id: String in mix.painted:
		var painted := PAINTED.merged(mix.painted[id], true)
		if not is_sward(painted):
			continue
		var family := FAMILY.merged(mix.families[painted.family], true)
		var look := {"green": Color(painted.afar[0], painted.afar[1], painted.afar[2]), "dry": _dry(painted).linear_to_srgb(),
				"cool": Vector3(family.cool[0], family.cool[1], family.cool[2]), "warm": Vector3(family.warm[0], family.warm[1], family.warm[2])}
		for i in family.layers.size():
			var layer := LAYER.merged(family.layers[i], true)
			if layer.texture == TURF:
				look.merge(_patches_of(layer, i))
				break
		return look
	return {"green": Color.WHITE, "dry": Color.WHITE, "cool": Vector3.ONE, "warm": Vector3.ONE}


## The tufts of every ground, by its number, as the Grounds in grass_tufts.glsl: four numbers
## [constant TUFTS_SIZE] times for each of [constant MAX_PAINTED].
static func tufts(mix := read()) -> PackedVector4Array:
	var values := PackedVector4Array()
	values.resize(MAX_PAINTED * TUFTS_SIZE)
	var ids: Array = mix.painted.keys()
	for i in ids.size():
		var painted := PAINTED.merged(mix.painted[ids[i]], true)
		var sward := is_sward(painted)
		if painted.grass <= 0.0 or sward and painted.by_water.is_empty():
			continue
		var kind := TUFTS.merged(mix.tufts[painted.by_water if sward else painted.tufts], true)
		var patches := _foot_of(painted, kind.on, mix)
		var afar := Color(painted.afar[0], painted.afar[1], painted.afar[2]).srgb_to_linear()
		var fresh := Color(kind.fresh[0], kind.fresh[1], kind.fresh[2]).srgb_to_linear()
		var old := Color(kind.old[0], kind.old[1], kind.old[2]).srgb_to_linear()
		var numbers := [
			# Below 0 for those that stand in a sward, only by the water.
			Vector4(-1.0 if sward else painted.grass, kind.strays, patches.turf_from, patches.turf_finest),
			patches.turf_sizes,
			patches.turf_field,
			Vector4(kind.high[0], kind.high[1], kind.wide[0], kind.wide[1]),
			Vector4(fresh.r, fresh.g, fresh.b, kind.blade),
			Vector4(old.r, old.g, old.b, kind.dry),
			Vector4(afar.r, afar.g, afar.b, painted.afar_strength),
			Vector4(kind.lean, kind.sways, kind.heads, kind.full),
		]
		for k in TUFTS_SIZE:
			values[i * TUFTS_SIZE + k] = numbers[k]
	return values


## How much more there is of the layer on which the grass of each ground stands, by its number, where the
## land is damp, where loose soil gathered and where stones lie: as "wet", "loose" and "stones" of that layer.
static func turf_by_causes(mix := read()) -> PackedVector3Array:
	var values := PackedVector3Array()
	values.resize(MAX_PAINTED)
	var ids: Array = mix.painted.keys()
	for i in ids.size():
		var painted := PAINTED.merged(mix.painted[ids[i]], true)
		if painted.grass > 0.0:
			values[i] = _foot_of(painted, TURF if is_sward(painted) else mix.tufts[painted.tufts].get("on", ""), mix).turf_land
	return values


## Metres from the middle of a road to its edge, of every ground by its number; 0 for what is no road (#382).
static func roads(mix := read()) -> PackedFloat32Array:
	var found := PackedFloat32Array()
	for id: String in grounds(mix):
		found.append(mix.painted[id].get("road", 0.0) / 2.0)
	found.resize(MAX_PAINTED)
	return found


## How far the middle of a road is from [param place], 1 being its edge, and [constant NO_ROAD] where none is near, as
## the ground's shader has it from the red of the colour map. [param halves] is what [method roads] gives. At the vertices
## beside a road, the maps say that half is road and half what lies beside it: this says which of them a place is.
static func across_road(terrain: Terrain3D, place: Vector3, halves: PackedFloat32Array) -> float:
	var on := Vector2(place.x, place.z) / terrain.vertex_spacing
	var corner := on.floor()
	var part := on - corner
	var across := PackedFloat32Array()
	var half := 0.1
	for i in 4:
		var vertex := Vector3(corner.x + (i & 1), 0.0, corner.y + (i >> 1)) * terrain.vertex_spacing
		if not terrain.data.has_regionp(vertex):
			across.append(NO_ROAD)
			continue
		var control := terrain.data.get_control(vertex)
		half = maxf(half, maxf(halves[control >> 27 & 31], halves[control >> 22 & 31]))
		across.append(2.0 * NO_ROAD * (terrain.data.get_color(vertex).r - 0.5))
	# Two sides of one road are no farther apart than that: these are of two roads, with land between them.
	var most := maxf(maxf(across[0], across[1]), maxf(across[2], across[3]))
	var least := minf(minf(across[0], across[1]), minf(across[2], across[3]))
	if most > 0.0 and least < 0.0 and most - least > 1.6 * terrain.vertex_spacing / half:
		for i in 4:
			across[i] = absf(across[i])
	return absf(lerpf(lerpf(across[0], across[1], part.x), lerpf(across[2], across[3], part.x), part.y))


## What a foot does to each ground, by its number: its settings as [constant TRACKS] has them, dry and wet by the sea, or
## null twice where it leaves nothing.
static func tracks(mix := read()) -> Array[Array]:
	var found: Array[Array] = []
	for id: String in grounds(mix):
		var dry: String = mix.painted[id].get("tracks", "")
		var wet: String = mix.painted[id].get("tracks_wet", "")
		if dry.is_empty():
			found.append([null, null])
			continue
		var of_dry := TRACKS.merged(mix.tracks[dry], true)
		found.append([of_dry, of_dry if wet.is_empty() else TRACKS.merged(mix.tracks[wet], true)])
	return found


## What lies loose on each ground, by its number: its settings as [constant LOOSE] has them, or an empty dictionary.
static func loose(mix := read()) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for id: String in grounds(mix):
		var lies: String = mix.painted[id].get("loose", "")
		found.append({} if lies.is_empty() else LOOSE.merged(mix.loose[lies], true))
	return found


## Where the first layer with the texture [param on] lies on the ground [param painted]; everywhere, if it
## has none.
static func _foot_of(painted: Dictionary, on: String, mix: Dictionary) -> Dictionary:
	var layers: Array = mix.families[painted.family].layers
	for i in layers.size():
		var layer := LAYER.merged(layers[i], true)
		if layer.texture == on:
			var patches := _patches_of(layer, i)
			patches.turf_from -= layer.bare * painted.bare
			return patches
	return {"turf_sizes": Vector4.ZERO, "turf_finest": 0.0, "turf_from": -9.0, "turf_field": Vector4.ZERO, "turf_land": Vector3.ZERO}


## The colour that the ground [param painted] has from afar where it is dry: linear.
static func _dry(painted: Dictionary) -> Color:
	var colour: Array = painted.afar if painted.afar_dry == PAINTED.afar_dry else painted.afar_dry
	return Color(colour[0], colour[1], colour[2]).srgb_to_linear()


## Where the patches of [param layer] lie, the [param number]-th of its family, as in parameters() and
## in the ground's shader.
static func _patches_of(layer: Dictionary, number: int) -> Dictionary:
	var sizes := _four(layer.sizes.slice(1))
	var strength := sqrt(sizes.length_squared() + layer.sizes[0] * layer.sizes[0])
	return {
		"turf_sizes": sizes / strength,
		"turf_finest": layer.sizes[0] / strength,
		"turf_from": normal_above(layer.cover) * sqrt(1.0 + 0.35 * 0.35 + layer.soft * layer.soft),
		"turf_field": Vector4(int(number % 4 == 0), int(number % 4 == 1), int(number % 4 == 2), int(number % 4 == 3)),
		"turf_land": Vector3(layer.wet, layer.loose, layer.stones),
	}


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
