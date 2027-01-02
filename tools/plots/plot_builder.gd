extends RefCounted
## Lays out what lies round a house (#495; docs/design/plots.md), from its description in data/plots/<household>.json, on whatever ground the house has got.
##
##     var builder := PlotBuilder.new()
##     var plot := builder.build(PlotBuilder.read("hobday"), house, func(at: Vector2) -> float: return 0.0)
##
## The ground is asked at (x, z) seen from the house, and says how much higher it is there than where the house stands. [member problems] says what is wrong with a description; then build() returns null.

const PlotDice := preload("res://tools/plots/plot_dice.gd")
const PlotHand := preload("res://tools/plots/plot_hand.gd")
const PlotEdges := preload("res://tools/plots/plot_edges.gd")
const PlotGround := preload("res://tools/plots/plot_ground.gd")
const PlotStuff := preload("res://tools/plots/plot_stuff.gd")
const HouseSkin := preload("res://tools/houses/house_skin.gd")
const HouseHand := preload("res://tools/houses/house_hand.gd")
const DATA := "res://data/plots/%s.json"
const PLANT := "res://assets/plants/%s.res"
const TREE := "res://assets/trees/%s.scn"
const KEYS := {
	"plot": ["_comment", "household", "town", "house", "age", "tidy", "kept", "paint", "gravel", "land", "edge", "paths", "ground", "beds", "patches", "rows", "things", "trees", "stands", "decks", "water", "lake", "far", "in_order"],
	"deck": ["_comment", "line", "wide", "up", "ramp", "rail", "from", "to", "posts", "dice"],
	"land": ["_comment", "around", "grass", "wild", "soft", "rough", "dice"], "edge": ["_comment", "kind", "line", "high", "wall", "gates", "leaves", "holes", "thick", "flowers", "rails", "knots", "paint", "closed", "chewed", "aside", "rags", "moved", "dice"], "gate": ["at", "kind", "wide", "high", "two", "piers", "open", "closes_after", "paint", "lantern", "dice"],
	"path": ["_comment", "of", "line", "wide", "much", "ruts", "step", "dice"], "ground": ["_comment", "of", "around", "line", "wide", "at", "size", "turn", "round", "soft", "much", "grass", "wild", "dice"],
	"bed": ["_comment", "at", "size", "turn", "line", "wide", "rim", "high", "rows", "labels", "weeds", "dice"], "bed_row": ["plant", "gap", "from", "to", "scale", "label", "picked", "sown"],
	"patch": ["_comment", "plant", "around", "at", "size", "round", "turn", "line", "wide", "gap", "scale", "grass", "strays", "dice"],
	"row": ["_comment", "plant", "line", "by", "aside", "from", "to", "gap", "wide", "scale", "dice"], "tree": ["tree", "at", "size", "turn", "up"],
	"grows": ["plant", "count", "high", "wide", "scale"],
	"thing": ["_comment", "thing", "at", "faces", "how", "paint", "row", "groups", "apart", "up", "bears", "with", "kept", "from", "to", "grows", "dice"], "group": ["_comment", "at", "count", "faces", "dice"],
}
## Whatever is lower than SMALL is gone from FAR_SMALL metres on, and what is thinner than a pixel is from FAR_THIN on: it would only flicker.
const SMALL := 0.62
const FAR_SMALL := 62.0
const FAR_THIN := 34.0
const FADES := 6.0
## A plot that is larger than PlotGround.LARGE is drawn in squares of so many metres, each with its own distances, and a long fence of it is made in pieces that are no longer than LONGEST (#506).
const SQUARE := 48.0
const LONGEST := 24.0
## A picket is so many metres of a pixel at that distance; the leaves and what is drawn as cards has no coarser meshes.
const WITHOUT_LOD: PackedStringArray = ["plot/leaves", "plot/leaves_beech", "plot/leaves_rose", "plot/cloth", "plot/water", "plot/dry"]
## No thing stands closer to a wall of the house than this, unless it is one that hangs on it.
const FROM_WALL := 0.05
const STAMP := 0.12
## Metres from the hinge of a gate to the middle of the pier that it hangs on, where it has those.
const PIER := 0.42
## Metres beside a deck that are still its floor, for the foot of what stands on its edge.
const DECK_MORE := 0.5

var problems: PackedStringArray = []
## What was put where: {"thing", "at": Transform3D, "solids": Array[Dictionary], "foot": Rect2 of what of it stands on the ground, "seen": AABB of all of it; both seen from itself}.
var placed: Array[Dictionary] = []
var laid: PlotGround

var _plot: Dictionary
var _house: House
var _ground: Callable
## The ground under the decks, where there are any.
var _bed: Callable
var _groups := {}
var _solids: Array[Dictionary] = []
var _words: Array[Dictionary] = []
var _lamps := PackedVector3Array()
## What moves by itself, as PlotStuff has it, with the "forms" of each part.
var _moves: Array[Dictionary] = []
var _plants: Dictionary[String, PackedFloat32Array] = {}
var _gates: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _count := 0
## The state of [member _rng] at the start, which the dice (PlotDice) count from.
var _first := 0
## All dice go on from the last, in the order of building, as they did everywhere before #581: for common land, of which nothing has dice in its file.
var _is_in_order := false
var _paint := Color.WHITE
var _tidy := 0.35
## How well they keep what is large, 0 to 1, or below 0 when nobody knows (#582).
var _kept := -1.0
## Each {"line": as it was bent, "edge"}.
var _edges: Array[Dictionary] = []
var _keeps_free: Array[Dictionary] = []
var _decks: Array[PlotEdges.Deck] = []
## How high the water is, or NAN where there is none.
var _water := NAN
## Larger than PlotGround.LARGE, by what its file says.
var _is_large := false
## What work() leaves for finish().
var _made: Array[Dictionary] = []
var _grass := []


static func read(household: String) -> Dictionary:
	var path := DATA % household
	if not FileAccess.file_exists(path):
		return {}
	var all: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return all if all is Dictionary else {}


static func all_of(town := "") -> PackedStringArray:
	var ids := PackedStringArray()
	for file in DirAccess.get_files_at(DATA.get_base_dir()):
		if file.ends_with(".json") and (town.is_empty() or read(file.get_basename()).get("town", "") == town):
			ids.append(file.get_basename())
	return ids


## The plot that [param plot] describes round [param house], or null when it is wrong. Without a house nothing is known about where the walls and the doors are, and what colour those have.
func build(plot: Dictionary, house: House, ground: Callable) -> Plot:
	if not begin(plot, house, ground):
		return null
	work()
	return finish()


## The three steps of [method build], for who lays out many: work() may run in a thread of its own, and is nearly all of the work; begin() and finish() ask the renderer for things, so they can't.
func begin(plot: Dictionary, house: House, ground: Callable) -> bool:
	check(plot)
	if not problems.is_empty():
		return false
	_is_in_order = plot.get("in_order", false)
	_plot = plot if _is_in_order else PlotDice.ready(plot)
	_house = house
	_ground = ground
	_rng.seed = hash([plot.household, "plot"])
	_first = _rng.state
	_paint = _color(plot.get("paint", ""), _paint_of(house))
	_tidy = plot.get("tidy", 0.35)
	_kept = kept_of(plot)
	laid = PlotGround.new(ground, hash(plot.household))
	_water = plot.get("water", NAN)
	_is_large = _wide_of(plot) > PlotGround.LARGE
	return true


## How well who lives on [param plot] keeps what is large, 0 to 1: what it says itself, or else by the means of its household in the file of their town; below 0 when neither says so.
static func kept_of(plot: Dictionary) -> float:
	if plot.has("kept"):
		return _how_kept(plot.kept)
	if plot.get("town", "") in TownRecords.ids():
		for household: Dictionary in TownRecords.read(plot.town).get("households", []):
			if household.id == plot.household:
				return _how_kept(household.get("means", ""))
	return -1.0


## A number, or the means of who keeps it so.
static func _how_kept(of: Variant) -> float:
	return HouseHand.KEPT.get(of, -1.0) if of is String else float(of)


## Metres from one end to the other of what it says of its ground and its edge.
static func _wide_of(plot: Dictionary) -> float:
	var box := Rect2()
	for of: String in ["paths", "ground", "edge"]:
		for one: Dictionary in plot.get(of, []):
			for point: Array in one.get("line", one.get("around", [])):
				box = box.expand(_at(point)) if box.has_area() or box.position != Vector2.ZERO else Rect2(_at(point), Vector2.ONE * 0.001)
	return maxf(box.size.x, box.size.y)


func work() -> void:
	_lay_ground()
	_lay_decks()
	for edge: Dictionary in _plot.get("edge", []):
		_put_edge(edge)
	for tree: Dictionary in _plot.get("trees", []):
		_keep_free({"at": _at(tree.at), "half": Vector2.ONE * 0.4, "round": true})
	for bed: Dictionary in _plot.get("beds", []):
		_dig(bed)
	# What comes in numbers is put where there is still room.
	for thing: Dictionary in _plot.get("things", []):
		if not thing.has("groups"):
			_put_things(thing)
	for thing: Dictionary in _plot.get("things", []):
		if thing.has("groups"):
			_put_groups(thing)
	for row: Dictionary in _plot.get("rows", []):
		_plant_row(row)
	for patch: Dictionary in _plot.get("patches", []):
		_plant_patch(patch)
	_made = _forms_of(_groups)
	_grass = laid.grass()


# -- What a description may say -------------------------------------------------------------

## Fills [member problems] with what is wrong with [param plot].
func check(plot: Dictionary) -> void:
	problems = []
	if plot.is_empty():
		problems.append("there is no such plot")
		return
	_known("plot", plot, "the plot")
	_check_kept(plot, "the plot")
	if not plot.has("household"):
		problems.append("the plot has no household")
	if plot.has("land"):
		_known("land", plot.land, "the land")
		if plot.land.get("around", []).size() < 3:
			problems.append("the land needs an outline of three points or more")
	for edge: Dictionary in plot.get("edge", []):
		_known("edge", edge, "an edge")
		if not PlotEdges.KINDS.has(edge.get("kind", "")):
			problems.append("there is no edge '%s': %s" % [edge.get("kind", ""), ", ".join(PlotEdges.KINDS.keys())])
		if edge.get("line", []).size() < 2:
			problems.append("the edge '%s' needs a line of two points or more" % edge.get("kind", ""))
		for gate: Dictionary in edge.get("gates", []):
			_known("gate", gate, "a gate")
			if not PlotEdges.GATES.has(gate.get("kind", "gap")):
				problems.append("there is no gate '%s': %s" % [gate.kind, ", ".join(PlotEdges.GATES.keys())])
			if float(gate.get("wide", 1.3)) < PlotEdges.NARROWEST:
				problems.append("a gate of %s m is too narrow: at least %s" % [gate.wide, PlotEdges.NARROWEST])
	for deck: Dictionary in plot.get("decks", []):
		_known("deck", deck, "a deck")
		if deck.get("line", []).size() < 2 or not deck.has("wide"):
			problems.append("a deck needs a line of two points or more, and how wide it is")
	for path: Dictionary in plot.get("paths", []):
		_known("path", path, "a path")
		if not path.get("of", "worn") in PlotGround.KINDS + PackedStringArray(["flags"]):
			problems.append("there is no path of '%s'" % path.of)
	for one: Dictionary in plot.get("ground", []):
		_known("ground", one, "a piece of ground")
		if one.has("of") and not one.of in PlotGround.KINDS:
			problems.append("there is no ground of '%s': %s" % [one.of, ", ".join(PlotGround.KINDS)])
	for bed: Dictionary in plot.get("beds", []):
		_known("bed", bed, "a bed")
		if not bed.get("rim", "none") in ["none", "boards", "stones", "wattle"]:
			problems.append("there is no rim of '%s'" % bed.rim)
		for row: Dictionary in bed.get("rows", []):
			_known("bed_row", row, "a row in a bed")
			_is_plant(row.get("plant", ""), true)
	for row: Dictionary in plot.get("rows", []):
		_known("row", row, "a row")
		_is_plant(row.get("plant", ""))
	for patch: Dictionary in plot.get("patches", []):
		_known("patch", patch, "a patch")
		_is_plant(patch.get("plant", ""), true)
	for tree: Dictionary in plot.get("trees", []):
		_known("tree", tree, "a tree")
		if not ResourceLoader.exists(TREE % tree.get("tree", "")):
			problems.append("there is no tree '%s'" % tree.get("tree", ""))
	for thing: Dictionary in plot.get("things", []):
		_check_thing(thing)


func _check_thing(thing: Dictionary) -> void:
	_known("thing", thing, "the thing '%s'" % thing.get("thing", ""))
	_check_kept(thing, "the thing '%s'" % thing.get("thing", ""))
	if not PlotEdges.THINGS.has(thing.get("thing", "")):
		problems.append("there is no thing '%s'" % thing.get("thing", ""))
	for one: Dictionary in thing.get("groups", []):
		_known("group", one, "a group of '%s'" % thing.get("thing", ""))
	for one: Dictionary in thing.get("bears", []):
		_check_thing(one)
	if thing.has("grows"):
		_known("grows", thing.grows, "what grows in '%s'" % thing.get("thing", ""))
		_is_plant(thing.grows.get("plant", ""))


func _check_kept(one: Dictionary, called: String) -> void:
	if one.has("kept") and not (one.kept is String and HouseHand.KEPT.has(one.kept) or (one.kept is float or one.kept is int) and one.kept >= 0.0 and one.kept <= 1.0):
		problems.append("%s can't be kept '%s': 0 to 1, or as by who is %s" % [called, one.kept, ", ".join(HouseHand.KEPT.keys())])


func _known(what: String, one: Dictionary, called: String) -> void:
	for key: String in one:
		if not key in KEYS[what]:
			problems.append("%s doesn't know '%s': %s" % [called, key, ", ".join(KEYS[what])])


func _is_plant(id: String, may_be_none := false) -> void:
	if not (may_be_none and id.is_empty()) and not ResourceLoader.exists(PLANT % id):
		problems.append("there is no plant '%s'" % id)


# -- Small helps ----------------------------------------------------------------------------

static func _at(of: Variant) -> Vector2:
	return Vector2(of[0], of[1])


static func _line(of: Array) -> PackedVector2Array:
	var line := PackedVector2Array()
	for one: Array in of:
		line.append(_at(one))
	return line


static func _paint_of(house: House) -> Color:
	if house == null:
		return Color(0.5, 0.42, 0.33)
	return (house.get_node(^"Outside") as GeometryInstance3D).get_instance_shader_parameter(&"paint")


static func _color(of: String, otherwise: Color) -> Color:
	return otherwise if of.is_empty() else Color(of)


## From here on chance is that of [param one], whatever was made before it. The next time it is another: for where a group goes and then for what is in it, or for what stands on the next table of a row.
func _throw(one: Dictionary) -> void:
	if _is_in_order:
		return
	var next: Array[int] = (one.dice as PlotDice).next()
	_count = next[0]
	_rng.state = PlotDice.state_after(_first, next[1])


func _new_stuff() -> PlotEdges:
	_count += 1
	var stuff := PlotEdges.new(hash([_plot.household, _count]), float(_plot.get("age", 0.45)))
	stuff.ground = _ground
	stuff.tidy = _tidy
	stuff.kept = _kept
	return stuff


func _keep_free(shape: Dictionary) -> void:
	_keeps_free.append_array(PlotGround.parts_of(shape))


func _mow(shape: Dictionary) -> void:
	laid.mown.append_array(PlotGround.parts_of(shape))


## [param of] as it was walked, dug or built: never quite as it was meant.
func _bent(of: Array, closed := false, wanders := 1.0) -> PackedVector2Array:
	_count += 1
	return PlotHand.bent(_line(of), closed, wanders * lerpf(1.0, 0.6, _tidy), hash([_plot.household, _count, "line"]))


## Every [param by] metres of a line that was bent, for what doesn't have to be that fine.
static func _coarse(line: PackedVector2Array, by := 0.9) -> PackedVector2Array:
	var track := PlotHand.Track.new(line)
	var count := maxi(2, ceili(track.long / by))
	var all := PackedVector2Array()
	for i in count + 1:
		all.append(track.at(track.long * i / count))
	return all


## Whether [param at] is where the house stands, or closer to it than [param by].
func _is_in_house(at: Vector2, by := 0.0) -> bool:
	if _house == null:
		return false
	return _house.rooms.any(func(room: Dictionary) -> bool:
		var box: AABB = room.box
		if box.position.y > 1.5 or box.end.y < 0.5:
			return false
		return Rect2(box.position.x, box.position.z, box.size.x, box.size.z).grow(by).has_point(at))


# -- The ground -----------------------------------------------------------------------------

func _lay_ground() -> void:
	for path: Dictionary in _plot.get("paths", []):
		_throw(path)
		var line := _bent(path.line, false, 0.8)
		var wide: float = path.get("wide", 1.1)
		var of: String = path.get("of", "worn")
		var is_laid := of in ["flags", "cobbles", "gravel"]
		var shape := {"of": of if of != "flags" else "worn", "line": _coarse(line), "half": wide / 2.0, "soft": 0.35, "much": path.get("much", 0.55 if of == "flags" else 1.0), "wild": 0.18 if is_laid else 0.36}
		if path.has("ruts"):
			shape["ruts"] = path.ruts
		laid.shapes.append_array(PlotGround.parts_of(shape))
		_keep_free({"line": _coarse(line), "half": wide / 2.0})
		if of == "flags":
			_lay_flags(PlotHand.Track.new(line), wide, float(path.get("step", 0.62)))
	for one: Dictionary in _plot.get("ground", []):
		_throw(one)
		var shape := _shape(one)
		shape["wild"] = one.get("wild", 0.7)
		if one.has("of"):
			laid.shapes.append_array(PlotGround.parts_of(shape))
		if one.has("grass"):
			var mown := shape.duplicate()
			mown["grass"] = one.grass
			_mow(mown)
	if _plot.has("land"):
		# Theirs, also where nothing stands round it: cut or eaten up to there, and beyond it the grass is as it likes (#547).
		_throw(_plot.land)
		var shape := _shape(_plot.land)
		shape.merge({"wild": _plot.land.get("wild", 1.2), "soft": _plot.land.get("soft", 0.9), "grass": _plot.land.get("grass", 0.6), "rough": _plot.land.get("rough", 0.0)}, true)
		_mow(shape)
	if _house != null:
		for room in _house.rooms:
			var box: AABB = room.box
			if box.position.y < 1.5 and box.end.y > 0.5:
				_mow({"at": Vector2(box.get_center().x, box.get_center().z), "half": Vector2(box.size.x, box.size.z) / 2.0 + Vector2.ONE * 0.25, "grass": 0.0})


## The decks, before all that stands on them: from then on they are the ground there.
func _lay_decks() -> void:
	var bed := _ground
	for how: Dictionary in _plot.get("decks", []):
		_throw(how)
		var deck := PlotEdges.deck_of(_bent(how.line, false, 0.8), how, bed, hash([_plot.household, _count, "deck"]))
		_decks.append(deck)
		var stuff := _new_stuff()
		stuff.lay_deck(deck, how)
		_take(stuff, Transform3D.IDENTITY, true, _paint)
		var line := _coarse(deck.track.points)
		_mow({"line": line, "half": Array(deck.wides).max() / 2.0 + 0.1, "grass": 0.0})
		placed.append({"thing": "deck", "at": Transform3D.IDENTITY, "solids": stuff.solids, "line": deck.track.points})
	if not _decks.is_empty():
		_bed = bed
		_ground = floor_at


## How high what one stands on is at [param at], once the plot is made: the highest deck there, or else the ground. A deck over a drop counts as going on for [param more] metres beside it.
func floor_at(at: Vector2, more := DECK_MORE) -> float:
	var high: float = (_bed if not _decks.is_empty() else _ground).call(at)
	for deck in _decks:
		high = maxf(high, deck.floor_at(at, more if deck.up - high > 0.8 else 0.0))
	return high


## Of each deck the middle of its planks from end to end, about every two metres, and how far it goes to each side of that: [{"line", "half"}], for who asks what is under somebody.
func decks() -> Array:
	var found := []
	for deck in _decks:
		var line := PackedVector3Array()
		var count := maxi(1, ceili(deck.track.long / 2.0))
		var half := 0.0
		for i in count + 1:
			var s: float = deck.track.long * i / count
			var at: Vector2 = deck.track.at(s)
			line.append(Vector3(at.x, deck.top(s), at.y))
			half += deck.half(s) / (count + 1.0)
		found.append({"line": line, "half": half})
	return found


func _shape(one: Dictionary) -> Dictionary:
	var shape := {"of": one.get("of", ""), "soft": one.get("soft", PlotGround.SOFT), "much": one.get("much", 1.0)}
	if one.has("around"):
		shape["around"] = _coarse(_bent(one.around, true), 0.7)
	elif one.has("line"):
		shape["line"] = _coarse(_bent(one.line), 0.7)
		shape["half"] = float(one.get("wide", 1.0)) / 2.0
	else:
		var size: Vector2 = _at(one.size) if one.size is Array else Vector2.ONE * float(one.size)
		# There is nothing round or square that nobody measured.
		shape.merge({"at": _at(one.at), "half": size / 2.0, "turn": -deg_to_rad(float(one.get("turn", 0.0))), "round": one.get("round", true)})
	return shape


## Flat stones, about as far apart as a step: whatever came out of the quarry, laid as it fitted.
func _lay_flags(track: PlotHand.Track, wide: float, step: float) -> void:
	var stuff := _new_stuff()
	var s := 0.0
	while s < track.long:
		var deep := step * stuff.rng.randf_range(0.78, 1.25)
		var count := maxi(1, roundi(wide / 0.62) + (1 if stuff.rng.randf() < 0.25 else 0) - (1 if wide > 1.5 and stuff.rng.randf() < 0.25 else 0))
		var from := -wide / 2.0 + stuff.off(0.12)
		var shares := PackedFloat32Array()
		var sum := 0.0
		for k in count:
			shares.append(stuff.rng.randf_range(0.7, 1.4))
			sum += shares[-1]
		for k in count:
			var share := shares[k] / sum * wide
			var middle := s + deep / 2.0 + stuff.off(0.07)
			var at := track.at(middle) + track.aside(middle) * (from + share / 2.0)
			from += share
			if stuff.rng.randf() < 0.035:
				continue
			var way := track.way(middle)
			var turned := _level(at, 0.3) * Basis(Vector3.UP, atan2(way.x, way.y) + stuff.off(0.13)) * Basis.from_euler(stuff.off3(0.012))
			stuff.lump(PlotStuff.STONE, Vector3(at.x, _ground.call(at) - 0.042 + stuff.off(0.011), at.y), Vector3(share - 0.05 - stuff.rng.randf() * 0.05, 0.14, deep - 0.05 - stuff.rng.randf() * 0.06), 0.06, 0.03, turned)
		s += deep
	_take(stuff, Transform3D.IDENTITY, false, _paint)


## How the ground lies round [param at]: up is out of it.
func _level(at: Vector2, by: float) -> Basis:
	var x: float = (_ground.call(at + Vector2(by, 0)) - _ground.call(at - Vector2(by, 0))) / (2.0 * by)
	var z: float = (_ground.call(at + Vector2(0, by)) - _ground.call(at - Vector2(0, by))) / (2.0 * by)
	var up := Vector3(-x, 1.0, -z).normalized()
	return Basis(Quaternion(Vector3.UP, up))


# -- The edge -------------------------------------------------------------------------------

func _put_edge(edge: Dictionary) -> void:
	_throw(edge)
	# A string goes straight from stick to stick; nothing else does.
	var closed: bool = edge.get("closed", false)
	var line := _line(edge.line) if edge.kind == "string" else _bent(edge.line, closed, 1.0)
	_edges.append({"line": line, "edge": edge})
	var paint := _color(edge.get("paint", ""), _paint)
	var high: float = edge.get("high", PlotEdges.KINDS[edge.kind].high)
	var track := PlotHand.Track.new(line)
	# The gates cut it in pieces: [how far along it is, the gate].
	var cuts := []
	for gate: Dictionary in edge.get("gates", []):
		cuts.append([track.nearest(_at(gate.at)), gate])
	if closed and not cuts.is_empty():
		# It begins and ends at a gate, where nobody sees how the two ends meet.
		var first: float = cuts[0][0]
		var turned := track.cut(first, track.long)
		turned.append_array(track.cut(0.0, first).slice(1))
		track = PlotHand.Track.new(turned)
		for cut: Array in cuts:
			cut[0] = fposmod(cut[0] - first, track.long)
	cuts.sort_custom(func(one: Array, other: Array) -> bool: return one[0] < other[0])
	var from := 0.0
	var pieces: Array[PackedVector2Array] = []
	for cut: Array in cuts:
		var wide: float = cut[1].get("wide", 1.3)
		var middle: Vector2 = track.at(cut[0])
		var way := track.way(cut[0])
		if closed and cut == cuts[0]:
			way = (track.at(0.5) - track.at(track.long - 0.5)).normalized()
		var free := wide / 2.0 + (0.16 if not cut[1].get("piers", false) else PIER + 0.24)
		if cut[0] - free > from + 0.05:
			pieces.append(track.cut(from, cut[0] - free))
			# The fence comes to the post, also where it bends just there.
			pieces[-1].append(middle - way * free)
		from = cut[0] + free
		cut.append(middle + way * free)
		_gates.append({"how": cut[1], "hinge": middle - way * wide / 2.0, "way": way, "wide": wide, "high": float(cut[1].get("high", maxf(high, 0.8))), "paint": _color(cut[1].get("paint", ""), paint), "middle": middle})
		_keep_free({"at": middle, "half": Vector2.ONE * (wide / 2.0 + 0.5), "round": true})
	var to := track.long - (float(cuts[0][1].get("wide", 1.3)) / 2.0 + 0.16 if closed and not cuts.is_empty() else 0.0)
	if to - from > 0.05:
		pieces.append(track.cut(from, to))
	for piece in pieces:
		for cut: Array in cuts:
			if piece[0].distance_to(cut[2]) < 0.5:
				piece[0] = cut[2]
	var goes_on := {}
	if _is_large:
		pieces = _in_lengths(pieces, goes_on)
	for i in pieces.size():
		var piece := pieces[i]
		var stuff := _new_stuff()
		stuff.edge(edge.kind, piece, edge.merged({"goes_on": true}) if goes_on.has(i) else edge)
		_take(stuff, Transform3D.IDENTITY, high > 0.4, paint)
		var thick: float = edge.get("thick", PlotEdges.KINDS[edge.kind].thick)
		var coarse := _coarse(piece) if edge.kind != "string" else piece
		_mow({"line": coarse, "half": thick / 2.0 + 0.04, "grass": 0.45 if edge.kind in ["string", "rope", "hoops", "rails"] else 0.0})
		_keep_free({"line": coarse, "half": thick / 2.0, "edge": true})
		placed.append({"thing": "edge", "kind": edge.kind, "at": Transform3D.IDENTITY, "solids": stuff.solids, "line": piece})


## Those [param pieces] in lengths of LONGEST at most; [param goes_on] gets the numbers of those that are not the first of theirs.
static func _in_lengths(pieces: Array[PackedVector2Array], goes_on: Dictionary) -> Array[PackedVector2Array]:
	var all: Array[PackedVector2Array] = []
	for piece in pieces:
		var track := PlotHand.Track.new(piece)
		var count := maxi(1, ceili(track.long / LONGEST))
		for i in count:
			if i > 0:
				goes_on[all.size()] = true
			all.append(track.cut(track.long * i / count, track.long * (i + 1) / count))
	return all


func _hang_gate(root: Plot, gate: Dictionary) -> void:
	var how: Dictionary = gate.how
	_throw(how)
	var kind: String = how.get("kind", "gap")
	var hinge: Vector2 = gate.hinge
	var way: Vector2 = gate.way
	var wide: float = gate.wide
	var other := hinge + way * wide
	var highest: float = maxf(_ground.call(hinge), maxf(_ground.call(gate.middle), _ground.call(other)))
	var frame := Transform3D(Basis(Vector3(way.x, 0, way.y), Vector3.UP, Vector3(way.x, 0, way.y).cross(Vector3.UP)), Vector3(hinge.x, highest, hinge.y))
	var posts := _new_stuff()
	posts.gate_posts(kind, wide, gate.high, float(_ground.call(hinge)) - highest)
	if how.get("lantern", false) and how.get("piers", false):
		# On each pier, on an iron arm to the road.
		for x: float in [-PIER, wide + PIER]:
			posts.pole(PlotEdges.IRON, PackedVector3Array([Vector3(x, gate.high - 0.12, 0.2), Vector3(x, gate.high - 0.02, 0.44), Vector3(x, gate.high - 0.08, 0.56)]), [0.014, 0.011, 0.009], 5)
			posts.lantern(Vector3(x, gate.high - 0.49, 0.56))
	elif how.get("lantern", false):
		posts.beam(Vector3(-0.09, gate.high, 0), Vector3(-0.09, gate.high + 0.85, 0), 0.09, 0.09)
		posts.beam(Vector3(-0.09, gate.high + 0.78, 0), Vector3(-0.09, gate.high + 0.8, 0.36), 0.05, 0.05, Vector3.UP)
		posts.lantern(Vector3(-0.09, gate.high + 0.34, 0.31))
	_take(posts, frame, true, gate.paint)
	placed.append({"thing": "gate", "kind": kind, "at": frame, "solids": posts.solids, "middle": gate.middle, "wide": wide})
	if how.get("piers", false):
		for x: float in [-PIER, wide + PIER]:
			var pier := _new_stuff()
			pier.make("gate_pier", {"high": gate.high + 0.25})
			_take(pier, frame * Transform3D(Basis.IDENTITY, Vector3(x, 0, 0)), true, gate.paint)
			placed[-1].solids.append_array(pier.solids.map(func(one: Dictionary) -> Dictionary: return {"at": Transform3D(Basis.IDENTITY, Vector3(x, 0, 0)) * (one.at as Transform3D), "size": one.size}))
	if not PlotEdges.GATES[kind]:
		return
	if how.get("two", false):
		_hang_leaf(root, frame, gate, wide / 2.0, "Gate")
		_hang_leaf(root, frame * Transform3D(Basis(Vector3.UP, PI), Vector3(wide, 0, 0)), gate, wide / 2.0, "OtherGate")
	else:
		_hang_leaf(root, frame, gate, wide, "Gate")


## One leaf of a gate, [param wide] from its hinge along the x of [param frame].
func _hang_leaf(root: Plot, frame: Transform3D, gate: Dictionary, wide: float, named: String) -> void:
	var how: Dictionary = gate.how
	var leaf := _new_stuff()
	leaf.gate_leaf(how.kind, wide, gate.high)
	var node := PlotGate.new()
	node.name = named
	node.transform = frame
	node.called = "Gate"
	# It opens towards the house.
	var inside := -Vector2(gate.middle)
	node.turns = 1.75 if Vector2(-frame.basis.z.x, -frame.basis.z.z).dot(inside) > 0.0 else -1.75
	node.size = Vector3(wide, gate.high, 0.08)
	node.way = frame.basis.z * signf(Vector2(frame.basis.z.x, frame.basis.z.z).dot(inside))
	node.closes_after = how.get("closes_after", 0.0)
	node.starts_open = how.get("open", false)
	_add(root, root, node)
	var body := AnimatableBody3D.new()
	body.name = "Leaf"
	body.sync_to_physics = false
	_add(root, node, body)
	var groups := {}
	_gather(groups, leaf, Transform3D.IDENTITY, "big", gate.paint)
	for mesh in _meshes_of(_forms_of(groups)):
		_add(root, body, mesh)
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	var box := BoxShape3D.new()
	box.size = Vector3(wide - 0.05, gate.high, 0.08)
	shape.shape = box
	shape.position = Vector3(wide / 2.0, gate.high / 2.0, 0)
	_add(root, body, shape)
	var use := Interactable.new()
	use.name = "Use"
	use.position = Vector3(wide / 2.0, 0, 0)
	use.prompt_verb = "Open"
	_add(root, node, use)


# -- The things -----------------------------------------------------------------------------

func _put_things(thing: Dictionary) -> void:
	_throw(thing)
	var count := int(thing.row.count) if thing.has("row") else 1
	var at := _at(thing.at)
	for i in count:
		if i > 0:
			at += _uneven(_at(thing.row.step))
		_put(thing, _how(thing, i, count), at, deg_to_rad(float(thing.get("faces", 0.0))) + _askew(2.0 if count == 1 else 7.0))


## What is said "how" of number [param i] of [param count].
func _how(thing: Dictionary, i: int, count: int) -> Dictionary:
	var how: Dictionary = (thing.get("how", {}) as Dictionary).duplicate()
	for key: String in thing.get("from", {}):
		how[key] = lerpf(float(thing.from[key]), float(thing.to[key]), float(i) / maxi(count - 1, 1))
	if thing.has("with"):
		how.merge(thing.with[i % thing.with.size()], true)
	return how


## A step of [param step], as somebody takes it who puts the next beside the last.
func _uneven(step: Vector2) -> Vector2:
	var long := step.length()
	return step * _rng.randf_range(0.9, 1.0 + 0.3 * lerpf(1.0, 0.4, _tidy)) + step.orthogonal().normalized() * _rng.randf_range(-0.12, 0.12) * minf(long, 1.2)


## A turn by up to so many degrees either way.
func _askew(degrees: float) -> float:
	return deg_to_rad(_rng.randf_range(-degrees, degrees)) * lerpf(1.0, 0.6, _tidy)


## What comes in numbers: a few here, a few there, each group where somebody had a reason for it, and in it one next to the other where there was room.
func _put_groups(thing: Dictionary) -> void:
	var count := 0
	for group: Dictionary in thing.groups:
		count += int(group.count)
	var i := 0
	var apart: float = thing.get("apart", 0.9)
	var is_free := func(at: Vector2) -> bool: return not _is_taken(at, false, apart * 0.42)
	for group: Dictionary in thing.groups:
		_throw(group)
		var all := PlotHand.next_to(_at(group.at), int(group.count), apart, is_free, _rng)
		# What stands in the way changes where they go, and not how they look.
		_throw(group)
		for at in all:
			_put(thing, _how(thing, i, count), at, deg_to_rad(float(group.get("faces", 0.0)) + _rng.randfn(0.0, 15.0) * lerpf(1.0, 0.6, _tidy)))
			i += 1
		if all.size() < int(group.count):
			problems.append("there is only room for %d of the %d '%s' at %s" % [all.size(), group.count, thing.thing, group.at])


func _put(thing: Dictionary, how: Dictionary, at: Vector2, faces: float, on := Transform3D.IDENTITY, is_borne := false) -> void:
	var stuff := _new_stuff()
	if thing.has("kept"):
		stuff.kept = _how_kept(thing.kept)
	if thing.thing == "lantern_post" and not is_borne and _water > float(_ground.call(at)):
		# It stands in the bed beside a deck, and is so high over that, or over the water (#545).
		how = how.merged({"high": float(how.get("high", 2.1)) + _over_water(at) - float(_ground.call(at))}, true)
	var turned := Basis(Vector3.UP, faces)
	var stands: String = PlotEdges.THINGS[thing.thing]
	if stands == "spans":
		var level: float = _ground.call(at)
		stuff.under = func(spot: Vector2) -> float: return float(_ground.call(at + _flat(turned * Vector3(spot.x, 0, spot.y)))) - level
	stuff.make(thing.thing, how)
	# How far it reaches over the ground, by what is solid of it.
	var foot := Rect2(-0.12, -0.12, 0.24, 0.24)
	for one in stuff.solids:
		var box: AABB = one.at * AABB(-one.size / 2.0, one.size)
		if box.position.y < 0.25:
			foot = foot.merge(Rect2(box.position.x, box.position.z, box.size.x, box.size.z))
	var there: Transform3D
	var up: float = thing.get("up", 0.0)
	if stands == "floats" and how.get("lies", "floats") != "floats":
		# A boat on land: on its side it lies there, and else it stands on something (#543).
		stands = "lies" if how.lies == "side" else "up"
	if is_borne:
		there = on * Transform3D(turned, Vector3(at.x, up, at.y))
	elif stands == "wall":
		there = Transform3D(turned, Vector3(at.x, up, at.y))
	elif stands == "spans":
		there = Transform3D(turned, Vector3(at.x, _ground.call(at), at.y))
	elif stands == "floats" and _water > float(_ground.call(at)):
		there = Transform3D(turned, Vector3(at.x, _water + up, at.y))
	else:
		# A pond lies as the land does, over all of that: or the ground comes up through the water at one end of it (#545).
		there = _stand(at, turned, foot, 0.0 if stands == "lies" else _how_deep(stuff)) if not stuff.covers.has_area() else _stand(at, turned, stuff.covers, 0.001)
		there.origin.y += up
	if not is_borne and stands not in ["wall", "spans"]:
		# One foot has sunk since, or stood on a stone from the first.
		var sinks := minf(deg_to_rad(2.2), 0.028 / maxf(foot.size.length() / 2.0, 0.1)) * lerpf(1.0, 0.5, _tidy)
		there.basis = there.basis * Basis.from_euler(Vector3(_rng.randf_range(-sinks, sinks), 0.0, _rng.randf_range(-sinks, sinks)))
	var paint := _paint.lerp(_paint.darkened(0.3), (_rng.randi() % 4) * 0.27)
	paint = _color(thing.get("paint", ""), paint)
	var seen := _take(stuff, there, false, paint, true)
	placed.append({"thing": thing.thing, "at": there, "solids": stuff.solids, "seen": seen, "foot": foot, "leaning": stuff.leaning, "borne": is_borne or up > 0.0 or stands in ["wall", "floats"]})
	if stands == "spans":
		# The ground is free between its feet, and grass grows there.
		placed[-1].feet = stuff.feet
		for one in stuff.solids:
			var box: AABB = one.at * AABB(-one.size / 2.0, one.size)
			var middle := _flat(box.get_center())
			if box.position.y < float(stuff.under.call(middle)) + 0.25:
				var spot := {"at": at + _flat(turned * Vector3(middle.x, 0, middle.y)), "half": _flat(box.size) / 2.0, "turn": -faces}
				_mow(spot.merged({"half": spot.half + Vector2.ONE * STAMP, "grass": 0.25, "soft": 0.2}, true))
				_keep_free(spot.merged({"half": spot.half + Vector2.ONE * 0.1}, true))
	elif not is_borne and stands != "wall":
		_mow({"at": at + _flat(turned * Vector3(foot.get_center().x, 0, foot.get_center().y)), "half": foot.size / 2.0 + Vector2.ONE * STAMP, "turn": -faces, "grass": 0.25, "soft": 0.2})
		_keep_free({"at": at + _flat(turned * Vector3(foot.get_center().x, 0, foot.get_center().y)), "half": foot.size / 2.0 + Vector2.ONE * 0.1, "turn": -faces})
	if stuff.covers.has_area():
		var covers := {"at": at + _flat(turned * Vector3(stuff.covers.get_center().x, 0, stuff.covers.get_center().y)), "half": stuff.covers.size / 2.0 + Vector2.ONE * 0.2, "turn": -faces, "round": true}
		_mow(covers.merged({"grass": 0.0, "soft": 0.2}))
		_keep_free(covers)
	if thing.has("grows"):
		# In a tub, or in a bucket.
		var grows: Dictionary = thing.grows
		var count := int(grows.get("count", 3))
		for i in count:
			var out := Vector2.from_angle(i * 2.39996 + _rng.randf()) * float(grows.get("wide", 0.4)) / 2.0 * sqrt((i + 0.6 * _rng.randf()) / count)
			var place := Vector3(out.x, float(grows.get("high", 0.35)), out.y)
			_grow(grows.plant, there * stuff.carries(place) * place, float(grows.get("scale", 1.0)))
	var goes_on := [_count, _rng.state]
	for one: Dictionary in thing.get("bears", []):
		_throw(one)
		var count := int(one.row.count) if one.has("row") else 1
		var step := Vector2.ZERO
		for i in count:
			if i > 0:
				step += _uneven(_at(one.row.step))
			var stands_at := _at(one.at) + step
			_put(one, _how(one, i, count), stands_at, deg_to_rad(float(one.get("faces", 0.0))) + _askew(6.0), there * stuff.carries(Vector3(stands_at.x, one.get("up", 0.0), stands_at.y)), true)
	if not _is_in_order:
		_count = goes_on[0]
		_rng.state = goes_on[1]


## How high one stands over the bed by [param at]: on the deck next to it, or else the water.
func _over_water(at: Vector2) -> float:
	var high := _water
	for deck in _decks:
		var s := deck.track.nearest(at)
		if at.distance_to(deck.track.at(s)) < deck.half(s) + 1.5:
			high = maxf(high, deck.top(s))
	return high


## How far what [param stuff] made goes into the ground.
static func _how_deep(stuff: PlotStuff) -> float:
	var deep := 0.0
	for name: String in stuff.skin.surfaces:
		for at: Vector3 in stuff.skin.surfaces[name].vertices:
			deep = maxf(deep, -at.y)
	return deep


static func _flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


## Where something stands whose foot is [param foot]: on the highest of the ground under it, its feet in the lower. Those reach [param deep] into the ground; where that is not
## enough it leans with the slope, and what lies does so altogether.
func _stand(at: Vector2, turned: Basis, foot: Rect2, deep: float) -> Transform3D:
	var corners := PackedVector2Array()
	for x: float in [foot.position.x, foot.get_center().x, foot.end.x]:
		for z: float in [foot.position.y, foot.get_center().y, foot.end.y]:
			corners.append(Vector2(x, z))
	var highs := PackedFloat32Array()
	var mean := 0.0
	for corner in corners:
		highs.append(_ground.call(at + _flat(turned * Vector3(corner.x, 0, corner.y))))
		mean += highs[-1] / corners.size()
	# The plane through them, seen from the thing.
	var size := foot.size
	var x := ((highs[6] + highs[7] + highs[8]) - (highs[0] + highs[1] + highs[2])) / 3.0 / size.x
	var z := ((highs[2] + highs[5] + highs[8]) - (highs[0] + highs[3] + highs[6])) / 3.0 / size.y
	if deep > 0.0:
		var falls := absf(x) * size.x + absf(z) * size.y
		var share := clampf(1.0 - 0.85 * deep / maxf(falls, 0.001), 0.0, 1.0)
		x *= share
		z *= share
	var up := Vector3(-x, 1.0, -z).normalized()
	var leans := turned * Basis(Quaternion(Vector3.UP, up))
	# As high as the ground comes anywhere under it; what lies may be a little in it.
	var middle := foot.get_center()
	var top := -INF
	for i in corners.size():
		var plane := x * (corners[i].x - middle.x) + z * (corners[i].y - middle.y)
		top = maxf(top, highs[i] - plane)
	var high := top if deep > 0.0 else lerpf(top, mean, 0.6)
	var origin := Vector3(at.x, high, at.y) - leans * Vector3(middle.x, 0, middle.y)
	origin += turned * Vector3(middle.x, 0, middle.y)
	return Transform3D(leans, origin)


# -- What grows -----------------------------------------------------------------------------

## Digs a bed: along a "line" and so "wide", or "at" a place with a "size" and a "turn". Whichever, it is no rectangle: it bends, is wider here than there, and its ends are round. Its rows bend with it, begin and end where
## the seed did, and have gaps; part of them has been "picked".
func _dig(bed: Dictionary) -> void:
	_throw(bed)
	var stuff := _new_stuff()
	var through := PackedVector2Array()
	var wides: Array = []
	if bed.has("line"):
		through = _line(bed.line)
		wides = bed.wide if bed.wide is Array else [bed.wide]
	else:
		var size := _at(bed.size)
		var ahead := Vector2.RIGHT.rotated(-deg_to_rad(float(bed.get("turn", 0.0)))) * size.x / 2.0
		var bows := ahead.orthogonal().normalized() * size.x * _rng.randf_range(0.03, 0.07) * (1.0 if _rng.randf() < 0.5 else -1.0)
		through = PackedVector2Array([_at(bed.at) - ahead - bows, _at(bed.at) + bows, _at(bed.at) + ahead - bows * 0.6])
		wides = [size.y * 0.9, size.y * 1.06, size.y * 0.94]
	_count += 1
	var track := PlotHand.Track.new(PlotHand.bent(through, false, 0.4, hash([_plot.household, _count, "bed"])))
	var long := track.long
	var noise := FastNoiseLite.new()
	noise.seed = hash([_plot.household, _count])
	noise.frequency = 1.6
	var high: float = bed.get("high", 0.12)
	var rim: String = bed.get("rim", "none")
	var rows: Array = bed.get("rows", [])
	# How wide it is on one side of its middle.
	var half := func(s: float, side: float) -> float:
		var t := clampf(s / long, 0.0, 1.0) * (wides.size() - 1)
		var wide := lerpf(float(wides[floori(t)]), float(wides[ceili(t)]), t - floorf(t)) / 2.0
		var ends := minf(wide * 0.75, long * 0.24)
		var near := clampf(minf(s, long - s) / ends, 0.0, 1.0)
		return wide * (1.0 + 0.17 * noise.get_noise_2d(s * 0.35, side * 9.0)) * lerpf(0.5, 1.0, sqrt(1.0 - pow(1.0 - near, 2.4)))
	var place := func(s: float, v: float) -> Vector2: return track.at(s) + track.aside(s) * v * half.call(s, signf(v))
	var has_rim := rim != "none"
	# It is as high as [param high] in the middle of a row, and lower between two and at its edge.
	var top := func(s: float, v: float) -> float:
		var at: Vector2 = place.call(s, v)
		var wide: float = half.call(s, signf(v))
		var rises := 1.0 if has_rim else smoothstep(0.0, 0.3, minf((1.0 - absf(v)) * wide, minf(s, long - s) + 0.02))
		var ridge := 0.0 if rows.is_empty() else 0.036 * cos(TAU * ((v + 1.0) / 2.0 * rows.size() + 0.22 * noise.get_noise_2d(s * 0.5, 40.0)) - PI)
		return _ground.call(at) + high * rises - 0.03 * (1.0 - rises) + (ridge + 0.045 * noise.get_noise_2dv(at) + 0.022 * noise.get_noise_2dv(at * 4.3)) * rises
	var on := stuff.skin.surface(PlotStuff.SOIL)
	var across := Vector2i(maxi(3, ceili(long / 0.2)), maxi(4, ceili(float(half.call(long / 2.0, 1.0)) * 2.0 / 0.14)))
	var known := PackedInt32Array()
	for k in across.y + 1:
		for i in across.x + 1:
			var s := long * i / across.x
			var v := 2.0 * k / across.y - 1.0
			var there: Vector2 = place.call(s, v)
			var ahead := track.way(s)
			var aside := track.aside(s)
			var wide := maxf(half.call(s, signf(v)), 0.1)
			var along := (float(top.call(maxf(s - 0.05, 0.0), v)) - float(top.call(minf(s + 0.05, long), v))) / 0.1
			var over := (float(top.call(s, v - 0.05 / wide)) - float(top.call(s, v + 0.05 / wide))) / 0.1
			var normal := Vector3(ahead.x * along + aside.x * over, 1.0, ahead.y * along + aside.y * over).normalized()
			known.append(on.add(Vector3(there.x, top.call(s, v), there.y), normal, Vector3(ahead.x, 0, ahead.y), there / 1.6 + Vector2(0.37 * (_count % 997), 0), 0.0, Vector2(0.5, 0.4)))
	for k in across.y:
		for i in across.x:
			var a := k * (across.x + 1) + i
			stuff.skin._two(on, [known[a], known[a + 1], known[a + across.x + 2], known[a + across.x + 1]], Vector3.UP)
	var around := PackedVector2Array()
	for i in across.x + 1:
		around.append(place.call(long * i / across.x, 1.0))
	for i in range(across.x, -1, -1):
		around.append(place.call(long * i / across.x, -1.0))
	if has_rim:
		_rim(stuff, rim, PlotHand.Track.new(around + PackedVector2Array([around[0]])), high)
	_take(stuff, Transform3D.IDENTITY, false, _paint)
	var coarse := _coarse(around, 0.45)
	_mow({"around": coarse, "grass": 0.0})
	_keep_free({"around": coarse})
	placed.append({"thing": "bed", "at": Transform3D(Basis.IDENTITY, Vector3(track.at(long / 2.0).x, _ground.call(track.at(long / 2.0)), track.at(long / 2.0).y)), "solids": [], "around": around})
	# Somebody has begun to pick it, from an end where one gets to it.
	var pick_at := 0.0 if _rng.randf() < 0.5 else 1.0
	for k in rows.size():
		var row: Dictionary = rows[k]
		var middle := (k + 0.5) / rows.size() * 2.0 - 1.0
		var plant: String = row.get("plant", "")
		var picked: Array = row.get("picked", [])
		if picked.is_empty() and not plant.is_empty() and _rng.randf() < 0.3:
			var share := _rng.randf_range(0.14, 0.36)
			picked = [0.0, share] if pick_at == 0.0 else [1.0 - share, 1.0]
		if not plant.is_empty():
			var gap: float = row.get("gap", 0.35)
			var from := long * lerpf(0.02, 0.98, float(row.get("from", 0.0))) + _rng.randf_range(0.08, 0.3)
			var to := long * lerpf(0.02, 0.98, float(row.get("to", 1.0))) - _rng.randf_range(0.08, 0.45)
			var s := from
			while s < to:
				var t := s / long
				var v := middle + (0.44 * noise.get_noise_2d(s * 0.5, 40.0) + _rng.randf_range(-0.16, 0.16) * (1.0 if not row.get("sown", false) else 5.5)) / rows.size()
				var grown := noise.get_noise_2d(s * 0.7 + 11.0 * k, 5.0 * k)
				# Some of the seed was eaten.
				if grown > -0.52 and _rng.randf() > 0.05 and absf(v) < 0.97 and not (picked.size() == 2 and t >= picked[0] and t <= picked[1]):
					var there: Vector2 = place.call(s, v)
					_grow(plant, Vector3(there.x, float(top.call(s, v)) - 0.015, there.y), float(row.get("scale", 1.0)) * clampf(1.0 + 0.34 * grown, 0.62, 1.25))
				s += gap * _rng.randf_range(0.66, 1.38) * (0.7 if row.get("sown", false) else 1.0)
		if row.has("label"):
			var at: Vector2 = place.call(0.24, middle * 0.92)
			var way := -track.way(0.2)
			_put({"thing": "label"}, {"text": row.label}, at, lerp_angle(0.0, atan2(way.x, way.y), float(bed.get("labels", 0.0))) + _askew(14.0))
	# What nobody sowed.
	for i in ceili(long * float(half.call(long / 2.0, 1.0)) * 2.0 * float(bed.get("weeds", lerpf(0.9, 0.15, _tidy)))):
		var s := _rng.randf_range(0.1, long - 0.1)
		var v := 1.0 - pow(_rng.randf(), 1.7) * 0.9
		v *= 1.0 if _rng.randf() < 0.5 else -1.0
		var there: Vector2 = place.call(s, v)
		_grow(["clover", "daisy", "nettle", "clover", "buttercup"][_rng.randi() % 5], Vector3(there.x, float(top.call(s, v)) - 0.015, there.y), _rng.randf_range(0.4, 0.75))


## What holds the earth of a bed, along [param track] round it: put there bit by bit, and pushed out by that earth since.
func _rim(stuff: PlotEdges, rim: String, track: PlotHand.Track, high: float) -> void:
	match rim:
		"boards":
			var at := track.marks(0.7, 1.7, stuff.rng)
			for i in at.size() - 1:
				var a := track.at(at[i] - stuff.rng.randf_range(0.01, 0.07))
				var b := track.at(at[i + 1] + stuff.rng.randf_range(0.01, 0.07))
				var out := Vector2(-(b - a).y, (b - a).x).normalized()
				var wide := high + stuff.rng.randf_range(0.1, 0.19)
				stuff.board(PlotStuff.BOARDS, stuff._on(a, high - 0.03 + stuff.off(0.02)) - Vector3.UP * 0.05, stuff._on(b, high - 0.03 + stuff.off(0.02)) - Vector3.UP * 0.05, wide, 0.035, Vector3.UP + Vector3(out.x, 0, out.y) * stuff.off(0.22))
				if stuff.rng.randf() < 0.75:
					var peg := track.at(at[i])
					stuff.stick(stuff._on(peg, -0.3), stuff._on(peg, high + stuff.rng.randf_range(0.05, 0.16)) + stuff.off3(0.02), 0.028, 0.022, PlotStuff.BARK, 6)
		"wattle":
			stuff._edge_wattle(track, high + 0.09, {})
		"stones":
			var s := 0.0
			while s < track.long:
				var long := stuff.rng.randf_range(0.16, 0.44)
				var middle := s + long / 2.0
				if stuff.rng.randf() > 0.05:
					var way := track.way(middle)
					stuff.lump(PlotStuff.STONE, stuff._on(track.at(middle) + track.aside(middle) * stuff.off(0.045), high * 0.35 + stuff.off(0.03)), Vector3(long - 0.02, high + stuff.rng.randf_range(0.1, 0.24), stuff.rng.randf_range(0.13, 0.24)), 0.07, 0.03,
							Basis(Vector3.UP, -way.angle() + stuff.off(0.25)) * Basis.from_euler(stuff.off3(0.09)))
				s += long


func _grow(plant: String, at: Vector3, scale: float) -> void:
	if not _plants.has(plant):
		_plants[plant] = PackedFloat32Array()
	_plants[plant].append_array([at.x, at.y, at.z, _rng.randf() * TAU, scale * _rng.randf_range(0.84, 1.14)])


## Throws the dice of a plant for which there is no room, so that the next ones stay as they are. What was sown before #581 didn't: where something is put in that, it grows otherwise from there on.
func _grow_not(sown: Dictionary) -> void:
	if not _is_in_order and not sown.dice.is_from_before:
		_rng.randf()
		_rng.randf()


## Plants along a "line", or "by" one of the edges (its number) and so far "aside" of it. They come up where they like it, close together here and none there.
func _plant_row(row: Dictionary) -> void:
	_throw(row)
	var line := _bent(row.line) if row.has("line") else _edges[int(row.by)].line as PackedVector2Array
	var track := PlotHand.Track.new(line)
	var noise := FastNoiseLite.new()
	noise.seed = _count
	noise.frequency = 0.4
	var wide: float = row.get("wide", 0.1)
	var gap: float = row.get("gap", 0.3)
	var s := track.long * float(row.get("from", 0.0)) + _rng.randf() * gap
	while s < track.long * float(row.get("to", 1.0)):
		var there := track.at(s) + track.aside(s) * (float(row.get("aside", 0.0)) + _rng.randf_range(-wide, wide) / 2.0)
		var likes := noise.get_noise_1d(s)
		if likes > -0.25:
			if _is_taken(there, true):
				_grow_not(row)
			else:
				_grow(row.plant, Vector3(there.x, _ground.call(there), there.y), float(row.get("scale", 1.0)) * (1.0 + 0.3 * likes))
		s += gap * _rng.randf_range(0.6, 1.5)


## Whether nothing can stand at [param at], because something does, or people walk there; [param by] is how far off that must be. What is planted [param in_edge] may stand by it.
func _is_taken(at: Vector2, in_edge := false, by := 0.04) -> bool:
	if _is_in_house(at, 0.11 + by):
		return true
	return _keeps_free.any(func(shape: Dictionary) -> bool: return not (in_edge and shape.has("edge")) and (shape.box as Rect2).grow(by).has_point(at) and PlotGround.within(shape, at) > -by)


## What grows as it likes: thick in one place, thin or not at all in the next, with some that strayed ("strays": how many metres).
func _plant_patch(patch: Dictionary) -> void:
	_throw(patch)
	var shape := _shape(patch)
	shape["wild"] = 0.7
	if patch.has("grass"):
		shape["grass"] = patch.grass
		_mow(shape)
	if String(patch.get("plant", "")).is_empty():
		return
	_count += 1
	var noise := FastNoiseLite.new()
	noise.seed = hash([_plot.household, _count, "drift"])
	noise.frequency = 0.3
	noise.fractal_octaves = 2
	var strays: float = patch.get("strays", 1.4)
	var box := PlotGround.box_of(shape).grow(strays)
	var gap: float = patch.get("gap", 0.4)
	var stand := {}
	for i in ceili(box.get_area() / (gap * gap) * 1.7):
		var at := box.position + Vector2(_rng.randf(), _rng.randf()) * box.size
		var inside := laid.inside(shape, at)
		if inside < -strays:
			continue
		var drift := smoothstep(-0.3, 0.22, noise.get_noise_2dv(at))
		var likes := drift * smoothstep(-0.25, 0.7, inside) if inside > -0.25 else 0.0
		likes = maxf(likes, 0.05 * (1.0 + inside / strays) if inside < 0.0 else 0.05)
		if _rng.randf() > likes:
			continue
		# Not in each other, but some do stand close.
		var square := Vector2i((at / gap).floor())
		var least := gap * _rng.randf_range(0.35, 0.85)
		var is_close := false
		for x in [-1, 0, 1]:
			for z in [-1, 0, 1]:
				for other: Vector2 in stand.get(square + Vector2i(x, z), []):
					is_close = is_close or other.distance_to(at) < least
		if is_close or _is_taken(at) or laid.is_bare(at) > 0.35:
			_grow_not(patch)
			continue
		if not stand.has(square):
			stand[square] = []
		stand[square].append(at)
		_grow(patch.plant, Vector3(at.x, _ground.call(at) - 0.01, at.y), float(patch.get("scale", 1.0)) * lerpf(0.72, 1.08, drift))


# -- Together -------------------------------------------------------------------------------

## Takes what [param stuff] made to [param there]. Returns the box round it, seen from itself.
func _take(stuff: PlotStuff, there: Transform3D, is_big: bool, paint: Color, by_size := false) -> AABB:
	var box := AABB()
	for name: String in stuff.skin.surfaces:
		var on: HouseSkin.Surface = stuff.skin.surfaces[name]
		if on.vertices.is_empty():
			continue
		var own := AABB(on.vertices[0], Vector3.ZERO)
		for at in on.vertices:
			own = own.expand(at)
		box = own if box.size == Vector3.ZERO else box.merge(own)
	if by_size:
		is_big = box.end.y > SMALL or box.size.x > 1.6
	_gather(_groups, stuff, there, "big" if is_big else "small", paint)
	for one in stuff.solids:
		var solid := one.duplicate()
		solid.at = there * (one.at as Transform3D)
		_solids.append(solid)
	for one in stuff.words:
		var word := one.duplicate()
		word.at = there * (one.at as Transform3D)
		_words.append(word)
	problems.append_array(stuff.problems)
	for at in stuff.lamps:
		_lamps.append(there * at)
	for one in stuff.moves:
		var parts := []
		for part: Dictionary in one.parts:
			var made := part.duplicate()
			if part.has("stuff"):
				var groups := {}
				_gather(groups, part.stuff, Transform3D.IDENTITY, "big", paint)
				made["forms"] = _forms_of(groups)
			parts.append(made)
		_moves.append({"script": one.script, "at": there * (one.at as Transform3D), "set": one.set, "parts": parts})
	return box


func _gather(groups: Dictionary, stuff: PlotStuff, there: Transform3D, group: String, paint: Color) -> void:
	for name: String in stuff.skin.surfaces:
		var on: HouseSkin.Surface = stuff.skin.surfaces[name]
		if on.indices.is_empty():
			continue
		var in_group := "thin" if name.ends_with("_thin") else "dry" if name == PlotStuff.DRY else group
		if _is_large:
			var square := Vector2i((_flat(there * on.vertices[on.indices[0]]) / SQUARE).floor())
			in_group += "@%d_%d" % [square.x, square.y]
		var key := name.trim_suffix("_thin")
		if key.ends_with("paint"):
			key += "#" + paint.to_html(false)
		if not groups.has(in_group):
			groups[in_group] = {}
		if not groups[in_group].has(key):
			groups[in_group][key] = HouseSkin.Surface.new()
		var to: HouseSkin.Surface = groups[in_group][key]
		var first := to.vertices.size()
		var has_sky := key.begins_with("outside/") or key.get_file() in ["bark", "rope", "straw", "hay", "wicker"]
		for i in on.vertices.size():
			var normal := (there.basis * on.normals[i]).normalized()
			to.normals.append(normal)
			var color := on.colors[i]
			if key == PlotStuff.DARK and color.r > 0.9:
				# What nobody told a colour is the dark inside something.
				color = Color(0.13, 0.11, 0.09, 0.0)
			if has_sky:
				# It is dim close to the ground, and under what hangs over it.
				color.r *= lerpf(0.78, 1.0, smoothstep(-0.02, 0.22, on.vertices[i].y)) * lerpf(1.0, 0.72, smoothstep(0.3, 0.95, -normal.y))
			to.colors.append(color)
			# Dirt is there where a plant says how far the wind moves it, and what is dark stands still (#544).
			to.others.append(Vector2(0.0, on.others[i].y) if key == PlotStuff.DARK else on.others[i])
			var along := there.basis * Vector3(on.tangents[i * 4], on.tangents[i * 4 + 1], on.tangents[i * 4 + 2])
			to.tangents.append_array([along.x, along.y, along.z, on.tangents[i * 4 + 3]])
		to.vertices.append_array(there * on.vertices)
		to.uvs.append_array(on.uvs)
		for i in on.indices:
			to.indices.append(first + i)


## A form for each colour that is painted, because that is not in the corners but in the instance; the rest is in the first. Each {"group", "paint", "mesh": ImporterMesh, "of": the names of its surfaces}.
func _forms_of(groups: Dictionary) -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	for group: String in groups:
		var by_paint := {}
		for key: String in groups[group]:
			var paint := key.get_slice("#", 1) if "#" in key else ""
			if not by_paint.has(paint):
				by_paint[paint] = []
			by_paint[paint].append(key)
		for paint: String in by_paint:
			var made := ImporterMesh.new()
			for key: String in by_paint[paint]:
				made.add_surface(Mesh.PRIMITIVE_TRIANGLES, groups[group][key].arrays(), [], {}, null, key)
			if not by_paint[paint].all(func(key: String) -> bool: return key in WITHOUT_LOD):
				made.generate_lods(25.0, 60.0, [])
			all.append({"group": group, "paint": paint, "mesh": made, "of": by_paint[paint]})
	return all


func _meshes_of(forms: Array[Dictionary]) -> Array[MeshInstance3D]:
	var all: Array[MeshInstance3D] = []
	for form in forms:
		var made: ImporterMesh = form.mesh
		var group: String = form.group.get_slice("@", 0)
		var paint: String = form.paint
		for i in form.of.size():
			var kind: String = form.of[i].get_slice("#", 0)
			made.set_surface_material(i, load(PlotStuff.FOLDERS[kind.get_slice("/", 0)] % kind.get_file()))
		var node := MeshInstance3D.new()
		node.name = group.capitalize() + ("_" + form.group.get_slice("@", 1) if "@" in form.group else "") + ("_" + paint if not paint.is_empty() else "")
		node.mesh = made.get_mesh()
		if not paint.is_empty():
			node.set_instance_shader_parameter(&"paint", Color(paint))
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED if group != "big" else GeometryInstance3D.GI_MODE_STATIC
		if group == "dry":
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if group == "small":
			node.visibility_range_end = FAR_SMALL
			node.visibility_range_end_margin = FADES
		elif group == "thin":
			node.visibility_range_end = FAR_THIN
			node.visibility_range_end_margin = FADES
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if node.visibility_range_end > 0.0:
			node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		all.append(node)
	return all


static func _moving(one: Dictionary) -> Node3D:
	var node: Node3D = (load(one.script) as GDScript).new()
	node.name = String(one.script).get_file().get_basename().to_pascal_case()
	node.transform = one.at
	for key: String in one.get("set", {}):
		node.set(key, one.set[key])
	return node


static func _add(root: Node, parent: Node, node: Node) -> Node:
	parent.add_child(node, true)
	node.owner = root
	return node


func finish() -> Plot:
	var root := Plot.new()
	root.name = "Plot"
	root.household = _plot.household
	for gate in _gates:
		_hang_gate(root, gate)
	var holes: Array[Rect2] = []
	if _house != null:
		for cellar in _house.cellars():
			holes.append(Rect2(cellar.position.x, cellar.position.z, cellar.size.x, cellar.size.z).grow(0.05))
	var under := laid.mesh(holes)
	if under != null:
		under.surface_set_material(0, load("res://assets/plots/ground.tres"))
		var node := MeshInstance3D.new()
		node.name = "Ground"
		node.mesh = under
		if _plot.get("gravel", "") == "white":
			node.set_instance_shader_parameter(&"gravel_white", 1.0)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		_add(root, root, node)
	for mesh in _meshes_of(_made):
		_add(root, root, mesh)
	var body := StaticBody3D.new()
	body.name = "Solid"
	_add(root, root, body)
	for one in _solids:
		var shape := CollisionShape3D.new()
		if one.get("round", false):
			var round := CylinderShape3D.new()
			round.radius = one.size.x / 2.0
			round.height = one.size.y
			shape.shape = round
		else:
			var box := BoxShape3D.new()
			box.size = one.size
			shape.shape = box
		shape.transform = (one.at as Transform3D).orthonormalized()
		_add(root, body, shape)
	for one in _moves:
		var node := _moving(one)
		_add(root, root, node)
		var on := {"": node}
		for part: Dictionary in one.parts:
			var piece := _moving(part) if part.has("script") else Node3D.new()
			piece.name = part.name
			piece.transform = part.at
			_add(root, on[part.get("of", "")], piece)
			on[part.name] = piece
			for mesh in _meshes_of(part.forms) if part.has("forms") else []:
				_add(root, piece, mesh)
	for tree: Dictionary in _plot.get("trees", []):
		var node := (load(TREE % tree.tree) as PackedScene).instantiate() as Node3D
		var at := _at(tree.at)
		node.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(float(tree.get("turn", 0.0)))).scaled(Vector3.ONE * float(tree.get("size", 1.0))), Vector3(at.x, float(_ground.call(at)) - 0.05 + float(tree.get("up", 0.0)), at.y))
		_add(root, root, node)
		placed.append({"thing": "tree", "tree": tree.tree, "node": node, "at": node.transform, "solids": []})
	var plants: Array[Dictionary] = []
	for plant in _plants:
		plants.append({"plant": plant, "places": _plants[plant]})
	root.plants = plants
	root.lamps = _lamps
	root.words = _words
	for place: String in _plot.get("stands", {}):
		var at := _at(_plot.stands[place])
		root.stands[place] = Vector3(at.x, _ground.call(at), at.y)
	root.reaches = laid.whole()
	root.grass_from = _grass[0]
	root.grass_wide = _grass[1]
	root.grass = _grass[2]
	root.grass_cell = PlotGround.GRASS_CELL
	return root
