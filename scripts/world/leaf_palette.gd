@tool
class_name LeafPalette
extends RefCounted
## The leaf colours of a forest (#406; docs/design/trees-and-foliage.md, "Leaf colours"), from data/world/leaf_palettes.json.
##
## Each tree gets its colour from where it stands and the palette's seed ([method color_at]), so it is the same after
## every load, however it is drawn. The colours come in drifts, patches of uneven size and outline: neighbours are often
## alike, with an odd tree among them.
##
## [codeblock]
## LeafPalette.named(&"elderwood").color_at(tree.global_position)
## [/codeblock]

const FILE := "res://data/world/leaf_palettes.json"
## The chances that are drawn for one tree or drift, each apart from the others.
enum { DRIFT_X, DRIFT_Z, DRIFT_COLOR, ODD, OWN_COLOR, STRAY_X, STRAY_Z, LIGHTNESS, HUE, UNCOMMON = 100 }
## How far a tree may be taken for one that stands elsewhere, as a share of the drift: the drifts mix at their borders.
const STRAY := 0.15
## How much lighter or darker, and how much further round the colour circle, a tree is at most when "differs" is 1.
const LIGHTER := 0.35
const ROUND := 0.035

static var _known := {}

var drift := 30.0
var odd := 0.0
var differs := 0.0
var uncommon_share := 0.0
var uncommon_drift := 10.0
## [[name, colour, up to which chance of 0 to 1 it is this one], ...]
var main: Array[Array] = []
var uncommon: Array[Array] = []

var _seed := 0


## The palette [param id], or null, with an error, if there is none.
static func named(id: StringName) -> LeafPalette:
	if _known.is_empty():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
		for each: String in data.palettes:
			_known[StringName(each)] = LeafPalette.new(data.palettes[each])
	if not _known.has(id):
		push_error("LeafPalette: there is no palette \"%s\" in %s" % [id, FILE])
		return null
	return _known[id]


## The palette of the trees of that [param family] in the forest that has the palette [param id]: "<id>.<family>", if there is one, or else the forest's own.
static func of(id: StringName, family: String) -> LeafPalette:
	var own := StringName("%s.%s" % [id, family])
	return _known[own] if named(id) != null and _known.has(own) else named(id)


func _init(data: Dictionary) -> void:
	_seed = int(data.get("seed", 0))
	drift = data.drift_m
	odd = data.get("odd", 0.0)
	differs = data.get("differs", 0.0)
	main = _colors(data.main)
	if data.has("uncommon"):
		uncommon_share = data.uncommon.share
		uncommon_drift = data.uncommon.drift_m
		uncommon = _colors(data.uncommon.colors)


## The colour of the leaves of a tree at [param place] in the world. Only x and z count, to the centimetre.
func color_at(place: Vector3) -> Color:
	var spot := _spot(place)
	var color: Color = _pick_at(spot)[1]
	var lighter := (_chance(spot, LIGHTNESS) * 2.0 - 1.0) * LIGHTER * differs
	var further := (_chance(spot, HUE) * 2.0 - 1.0) * ROUND * differs
	return Color.from_hsv(fposmod(color.h + further, 1.0), color.s, clampf(color.v * (1.0 + lighter), 0.0, 1.0))


## The name of the palette's colour that a tree at [param place] has.
func name_at(place: Vector3) -> String:
	return _pick_at(_spot(place))[0]


## [param color] as the leaf shader (scenes/world/painterly_foliage.gdshader) takes it: linear, in x, y and z.
## Nothing, which is a tree without a palette, is zero there.
static func for_shader(color: Color) -> Vector3:
	var linear := color.srgb_to_linear()
	return Vector3(linear.r, linear.g, linear.b)


func _pick_at(spot: Vector2i) -> Array:
	if not uncommon.is_empty():
		var group := _drift_of(spot, uncommon_drift, UNCOMMON)
		if _chance(group, UNCOMMON + ODD) < uncommon_share:
			return _pick(uncommon, _chance(group, UNCOMMON + DRIFT_COLOR))
	if _chance(spot, ODD) < odd:
		return _pick(main, _chance(spot, OWN_COLOR))
	return _pick(main, _chance(_drift_of(spot, drift, 0), DRIFT_COLOR))


## Which drift, about [param size] metres across, the tree at [param spot] is in: that of the nearest middle. Each
## square of that size has one middle, somewhere in it.
func _drift_of(spot: Vector2i, size: float, salt: int) -> Vector2i:
	var stray := Vector2(_chance(spot, salt + STRAY_X) - 0.5, _chance(spot, salt + STRAY_Z) - 0.5) * 2.0 * STRAY
	var at := Vector2(spot) * 0.01 / size + stray
	var square := Vector2i(at.floor())
	var nearest := square
	var least := INF
	for x in range(-1, 2):
		for z in range(-1, 2):
			var other := square + Vector2i(x, z)
			var middle := Vector2(other) + Vector2(_chance(other, salt + DRIFT_X), _chance(other, salt + DRIFT_Z))
			var far := at.distance_squared_to(middle)
			if far < least:
				least = far
				nearest = other
	return nearest


## A chance from 0 to 1 that is always the same for [param of] and [param which].
func _chance(of: Vector2i, which: int) -> float:
	return hash(Vector4i(of.x, of.y, which, _seed)) / float(0xFFFFFFFF)


static func _spot(place: Vector3) -> Vector2i:
	return Vector2i(roundi(place.x * 100.0), roundi(place.z * 100.0))


static func _pick(colors: Array[Array], chance: float) -> Array:
	for color in colors:
		if chance <= color[2]:
			return color
	return colors[-1]


static func _colors(entries: Array) -> Array[Array]:
	var all := 0.0
	for entry: Dictionary in entries:
		all += entry.weight
	var out: Array[Array] = []
	var up_to := 0.0
	for entry: Dictionary in entries:
		up_to += entry.weight / all
		out.append([entry.name, Color.html(entry.color), up_to])
	return out
