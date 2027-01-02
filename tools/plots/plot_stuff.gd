extends RefCounted
## What the things of a plot are put together from (#495; docs/design/plots.md): the pieces of a house (HouseSkin), with what a house has none of: poles, rods, ropes, cloth, leaves, and stuff that has one colour,
## such as clay, wax and glass. PlotThings makes the things with it, PlotEdges what stands round a plot, and PlotBuilder puts all of it together.
##
## A surface is named after its material: "outside/<name>" is that of the houses (assets/houses/), and "plot/<name>" one of assets/plots/. What is on "plot/matte", "plot/shiny" and "plot/cloth" has its colour in its
## corners, and so has a leaf; [method tint] says which.

const HouseSkin := preload("res://tools/houses/house_skin.gd")
const HouseHand := preload("res://tools/houses/house_hand.gd")
const PlotHand := preload("res://tools/plots/plot_hand.gd")
const PlotBend := preload("res://tools/plots/plot_bend.gd")
const TIMBER := "outside/timber"
const BOARDS := "outside/boards"
const PAINT := "outside/paint"
const STONE := "outside/stone"
const IRON := "outside/iron"
const BRASS := "outside/brass"
const BARK := "plot/bark"
const ROPE := "plot/rope"
const STRAW := "plot/straw"
const HAY := "plot/hay"
const WICKER := "plot/wicker"
const SOIL := "plot/soil"
const MATTE := "plot/matte"
const SHINY := "plot/shiny"
const CLOTH := "plot/cloth"
const LEAVES := "plot/leaves"
const DARK := "plot/dark"
const WATER := "plot/water"
## What keeps the lake out of a boat: nobody sees it, and no water is drawn behind it (#543).
const DRY := "plot/dry"
const FOLDERS := {"outside": "res://assets/houses/outside_%s.tres", "plot": "res://assets/plots/%s.tres"}
## The green between the leaves of a hedge.
const LEAFY := Color(0.17, 0.2, 0.09)
const UP := Vector3.UP

var skin: HouseSkin
var rng: RandomNumberGenerator
## What is solid: {"at": Transform3D, "size": Vector3} of a box, or with "round" for a cylinder of that width.
var solids: Array[Dictionary] = []
## What is written somewhere, as [member Plot.words] has it.
var words: Array[Dictionary] = []
## What is wrong with what was made: words that don't fit on their board (#546), which are not written. The builder then has them in its own problems.
var problems: PackedStringArray = []
## Where a flame burns at dusk: {"at": Vector3}.
var lamps: Array[Vector3] = []
## What moves by itself: {"script": what it is, "at": Transform3D, "set": its properties, "parts": what hangs on it}. Each part has a "name", "at", "of" when it is on another part, and "stuff", what made it, or a "script" and "set" of its own.
var moves: Array[Dictionary] = []
## What of it leans on what is behind it, towards its -Z, as [from, to]: somewhere along that there has to be something (check_plots.gd).
var leaning: Array[PackedVector3Array] = []
## What it covers of the ground without being solid, such as a pond; no grass grows there.
var covers := Rect2()
## How high the ground is at (x, z), seen from where it stands: for what "spans" it (THINGS in plot_things.gd), each foot of which goes down to where the ground is there. Else it is flat.
var under := func(_at: Vector2) -> float: return 0.0
## Where what spans the ground has a foot on it.
var feet: Array[Vector3] = []
## How tidy they are who made it, 0 to 1: how much it leans, sags and misses. Not even at 1 is anything straight.
var tidy := 0.35
## How well they keep what they have, 0 to 1, by their means (HouseHand.KEPT); below 0 nobody knows. Only a [method structure] goes by it.
var kept := -1.0

## How each large structure of it bends, and the one that is being made, with the boards of that which stay flat: {"on": Surface, "from", "to": its corners, "at", "size"}.
var _structures: Array[PlotBend] = []
var _bending: PlotBend
var _flats: Array[Dictionary] = []
var _parts := 0
var _sways := FastNoiseLite.new()
var _seed := 0


func _init(seed_number: int, age := 0.45) -> void:
	_seed = seed_number
	skin = HouseSkin.new(seed_number)
	rng = skin.rng
	skin.hand = HouseHand.new()
	skin.hand.age = age
	skin.hand.bow = 0.8
	# What stands out in the rain and is used each day has no sharp edges left.
	skin.wear = 1.45
	_sways.seed = seed_number
	_sways.frequency = 0.34


## A number of chance, up to [param most] either way.
func off(most: float) -> float:
	return rng.randf_range(-most, most)


func off3(most: float) -> Vector3:
	return Vector3(off(most), off(most), off(most))


## How far it has gone from where it was put, there and so far along: from -1 to 1. What stands together leans together. [param of] keeps one thing that does from another.
func _sway(s: float, of := 0.0) -> float:
	return clampf(_sways.get_noise_2d(s, of * 37.0) * 1.7, -1.0, 1.0) * (1.0 - 0.65 * tidy)


## Whether one in [param among] of its pieces is not as the others: gone, mended or fallen. Where people are tidy that is seldom so.
func _is_off(among: float) -> bool:
	return rng.randf() < (1.0 - 0.6 * tidy) / among


# -- What is solid ----------------------------------------------------------------

func solid(middle: Vector3, size: Vector3, turned := Basis.IDENTITY) -> void:
	solids.append({"at": Transform3D(turned, middle), "size": size})


## Something round that stands upright.
func solid_round(foot: Vector3, wide: float, high: float) -> void:
	solids.append({"at": Transform3D(Basis.IDENTITY, foot + UP * high / 2.0), "size": Vector3(wide, high, wide), "round": true})


# -- Pieces of a house ---------------------------------------------------------------

## [param planed]: it is flat however long it is, because something is written on it or lies on it ([method say]).
func box(name: String, middle: Vector3, size: Vector3, turned := Basis.IDENTITY, grain := -1, soot := 0.0, planed := false) -> void:
	if planed and _bending != null:
		var on := skin.surface(name)
		_flats.append({"on": on, "from": on.vertices.size(), "at": Transform3D(turned, middle), "size": size})
		on._known.clear()
		_make_box(name, middle, size, turned, grain, soot, true)
		_flats[-1].to = on.vertices.size()
		on._known.clear()
	else:
		_make_box(name, middle, size, turned, grain, soot, planed)


func _make_box(name: String, middle: Vector3, size: Vector3, turned: Basis, grain: int, soot: float, planed: bool) -> void:
	var along: int = size.max_axis_index()
	if size[along] > 0.6 and (grain < 0 or grain == along) and maxf(size[(along + 1) % 3], size[(along + 2) % 3]) < size[along] * 0.6:
		_plank(name, middle, size, turned, along, soot, planed)
		return
	skin.box(name, middle, turned, size, HouseSkin.SEEN, soot, grain)


## A long piece, such as a board: a little hollow or round, turned in itself, nowhere quite as wide, its edges worn and its ends not cut square. When it is [param planed], its face stays where it is told, and the rest is as it was.
func _plank(name: String, middle: Vector3, size: Vector3, turned: Basis, along: int, soot: float, planed: bool) -> void:
	var on := skin.surface(name)
	var tile: float = HouseSkin.TILES[name.get_file()]
	var is_board := name.get_file() in ["boards", "paint"]
	var u := (along + 1) % 3
	var v := (along + 2) % 3
	if size[v] > size[u]:
		u = v
		v = (along + 1) % 3
	var way := turned[along].normalized()
	var wide := turned[u].normalized()
	var out := turned[v].normalized()
	var long := size[along]
	var half := Vector2(size[u], size[v]) / 2.0
	var own := skin.piece()
	var starts := Vector2(rng.randf(), rng.randf())
	var which := rng.randi() % 12
	var parts := clampi(ceili(long / 0.7), 2, 6)
	var bows := Vector2(off(0.007), off(0.009)) * minf(long, 2.6)
	var twists := off(0.045) * minf(long, 2.0)
	if planed:
		bows.y = 0.0
		twists = 0.0
	var narrows := off(0.05)
	var ends := Vector2(off(0.09), off(0.09)) * half.x
	var before := PackedInt32Array()
	for i in parts + 1:
		var t := float(i) / parts
		var is_end := i in [0, parts]
		var at := middle + way * long * (t - 0.5) + wide * bows.x * sin(PI * t) + out * bows.y * sin(PI * t)
		var a := wide.rotated(way, twists * (t - 0.5))
		var b := out.rotated(way, twists * (t - 0.5))
		var w := half.x * (1.0 + narrows * (t * 2.0 - 1.0) + off(0.022)) - 0.004 * float(is_end)
		var d := half.y * (1.0 + off(0.05) * float(not planed)) - 0.2 * half.y * float(is_end)
		var worn := minf(d * rng.randf_range(0.5, 0.8), 0.02)
		var here := PackedInt32Array()
		var points := PackedVector3Array()
		var ways := PackedVector3Array()
		var places := PackedFloat32Array()
		for corner: Array in [[-1.0, -1.0, true], [1.0, -1.0, false], [1.0, 1.0, true], [-1.0, 1.0, false]]:
			for first: bool in [corner[2], not corner[2]]:
				# On the edge, then on the flat of it, or the other way round.
				var x: float = corner[0] * (w - (0.0 if first else worn * 1.3))
				var y: float = corner[1] * (d - (worn if first else 0.0))
				points.append(at + a * x + b * y + (way * (ends.x if i == 0 else ends.y) * x / half.x if is_end else Vector3.ZERO))
				ways.append((a * corner[0] * (1.0 if first else 0.35) + b * corner[1] * (0.35 if first else 1.0)).normalized())
				places.append(x)
		for k in 9:
			var j := k % 8
			var uv := Vector2(t * long, places[j]) / tile + starts
			if is_board:
				uv.y = (HouseSkin.FIRST_BOARD + which + 0.05 + 0.9 * (places[j] / (2.2 * half.x) + 0.5)) / HouseSkin.BOARDS_ACROSS
			here.append(on.add(points[j], ways[j], way, uv, soot, own, 0.3 * float(is_end)))
		for k in 8 if i > 0 else 0:
			skin._two(on, [before[k], before[k + 1], here[k + 1], here[k]], ways[k] + ways[(k + 1) % 8])
		if is_end:
			var looks := way * (-1.0 if i == 0 else 1.0)
			var corners := PackedInt32Array()
			for k in 8:
				var from := points[k] - at
				corners.append(on.add(points[k], looks, wide, starts + Vector2(from.dot(a), from.dot(b)) / tile, soot, own, 0.35))
			for k in range(1, 7):
				skin._three(on, corners[0], corners[k], corners[k + 1], looks)
		before = here


## A board from [param from] to [param to], [param wide] along [param across]; [param planed] as of [method box].
func board(name: String, from: Vector3, to: Vector3, wide: float, thick: float, across := UP, planed := false) -> void:
	var ahead := (to - from).normalized()
	var side := (across - ahead * across.dot(ahead)).normalized()
	box(name, (from + to) / 2.0, Vector3(from.distance_to(to), wide, thick), Basis(ahead, side, ahead.cross(side)), 0, 0.0, planed)


## A squared timber.
func beam(from: Vector3, to: Vector3, wide: float, deep: float, out := Vector3.BACK, name := TIMBER) -> void:
	if absf((to - from).normalized().dot(out)) > 0.9:
		out = Vector3.RIGHT
	skin.timber(name, PackedVector3Array([from, to]), wide, deep, out)


func lathe(name: String, foot: Vector3, profile: Array[Vector2], count := 14, up := UP) -> void:
	skin.lathe(name, foot, profile, count, up)


func lump(name: String, middle: Vector3, size: Vector3, round := 0.05, rough := 0.012, turned := Basis.IDENTITY) -> void:
	skin.lump(name, middle, turned, size, round, rough, HouseSkin.SEEN)


# -- What is large ------------------------------------------------------------------

## What is as good as new again when it gets a new coat, for who can afford that.
const COATED: PackedStringArray = ["paint", "tar"]
## How somebody builds: how thick the timbers are and how bent, against those of their age, and how worn the edges. What was put together of "scrap" has wood of any age in it.
const BUILT := {"hewn": {"wide": 1.1, "bow": 1.1, "wear": 1.45}, "sawn": {"wide": 0.88, "bow": 0.65, "wear": 1.0}, "scrap": {"wide": 1.0, "bow": 1.5, "wear": 1.6}}
## Nothing that bends has a side that is longer than this.
const LONGEST := 1.0
## Younger than this it was sawn, when nobody says how it was built.
const SAWN := 45


## A large structure (#582; docs/design/buildings.md, "How a large structure bends"): whatever [param makes] makes is then as crooked as somebody builds, all of it together: what is seen, solid, written and lit, and where its
## moving parts hang. It stands on [param foot], seen from above, and is [param high]; [param how] says how crooked, as PlotBend has it, and how many "years" ago it was built and how ("built"), as [method part] has them.
## What is borne by it goes along ([method carries]). It is not for what is within an [code]_at_place()[/code], but that can be within it.
func structure(foot: Rect2, high: float, how: Dictionary, makes: Callable) -> void:
	assert(_bending == null, "a structure in a structure: that is a part")
	var bend := PlotBend.new(foot, high, hash([_seed, _structures.size()]), {"crooked": lerpf(1.25, 0.75, (tidy + _well_kept()) / 2.0)}.merged(how, true), under)
	var before := {}
	for name: String in skin.surfaces:
		before[name] = skin.surfaces[name].vertices.size()
		skin.surfaces[name]._known.clear()
	var counts := [solids.size(), words.size(), lamps.size(), moves.size(), leaning.size(), feet.size()]
	_bending = bend
	_flats = []
	# As old as the rest of the plot, if nobody says so.
	part(how.get("years", roundi(HouseHand.OLD * pow(skin.hand.age, 1.0 / 0.7))), {"built": how.built} if how.has("built") else {}, makes)
	_bending = null
	_structures.append(bend)
	for name: String in skin.surfaces:
		_bend_surface(skin.surfaces[name], before.get(name, 0), bend, kept if name.get_file() in COATED else -1.0)
	var all := solids.slice(counts[0])
	solids.resize(counts[0])
	for one in all:
		solids.append_array(bend.solids_of(one))
	for i in range(counts[1], words.size()):
		words[i].at = _word_on(words[i].at, bend)
	for i in range(counts[2], lamps.size()):
		lamps[i] = bend.at(lamps[i])
	for i in range(counts[3], moves.size()):
		moves[i].at = bend.lay(moves[i].at, Vector3.ONE * 2.0)
	for i in range(counts[4], leaning.size()):
		leaning[i] = PackedVector3Array(Array(leaning[i]).map(bend.at))
	for i in range(counts[5], feet.size()):
		feet[i] = bend.at(feet[i])
	_flats = []


## What was built by itself: so many [param years] ago, in the way of those days, and of the wood of then. [param how] can say how it was "built" (BUILT), and what it is made "of": {surface: the one that it has instead}. When it was added to
## a [method structure] it says on which "side" and "from" where, as [method PlotBend.adds] has them; then it stands there as something that was added does.
func part(years: int, how: Dictionary, makes: Callable) -> void:
	var was := [skin.hand, skin.wear, skin.instead]
	_parts += 1
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([_seed, _parts, "part"])
	var hand := HouseHand.new()
	hand._build(years, false, false, dice)
	hand.keep(kept, kept)
	var built: String = how.get("built", "sawn" if years < SAWN else "hewn")
	hand.wide *= BUILT[built].wide
	hand.bow *= BUILT[built].bow
	skin.hand = hand
	skin.wear = BUILT[built].wear
	skin.instead = skin.instead.merged(how.get("of", {}), true)
	if how.has("side") and _bending != null:
		_bending.adds(how.side, how.from, how)
	var before := {}
	for name: String in [TIMBER, BOARDS, PAINT, BARK] if built == "scrap" else []:
		before[name] = skin.surface(name).vertices.size()
	makes.call()
	for name: String in before:
		var on := skin.surface(name)
		for i in range(before[name], on.vertices.size()):
			# Far more apart in age than the boards of one tree are; but not what is a part of its own in it.
			var older := on.others[i].y - hand.age
			if absf(older) < 0.21:
				on.others[i].y = clampf(hand.age + older * 5.0, 0.0, 1.0)
	skin.hand = was[0]
	skin.wear = was[1]
	skin.instead = was[2]


## One in [param among] of its pieces didn't last. Who keeps things has put another in since, of newer wood, and who can't has a hole there; where people are tidy it is seldom so.
func mended(among: float, makes: Callable) -> void:
	if not _is_off(among):
		makes.call()
	elif rng.randf() < lerpf(0.4, 1.0, _well_kept()):
		part(rng.randi_range(0, maxi(1, skin.hand.years / 3)), {}, makes)


## One in [param among] of its pieces is newer than the rest, and none is missing: it has to keep the rain out, or somebody walks on it.
func _or_newer(among: float, makes: Callable) -> void:
	if _is_off(among):
		part(rng.randi_range(2, maxi(4, skin.hand.years / 3)), {}, makes)
	else:
		makes.call()


## How what stands at [param place] has moved with it: on a structure that leans it does too, and everywhere else it hasn't.
func carries(place: Vector3) -> Transform3D:
	for i in range(_structures.size() - 1, -1, -1):
		if _structures[i].foot.grow(0.6).has_point(Vector2(place.x, place.z)):
			return _structures[i].lay(Transform3D(Basis.IDENTITY, place), Vector3(0.6, 0.1, 0.6)) * Transform3D(Basis.IDENTITY, -place)
	return Transform3D.IDENTITY


func _well_kept() -> float:
	return kept if kept >= 0.0 else tidy


## Cuts what is longer than LONGEST of what was put on since it had [param first] corners, so that a long side can bend with what lies against it. What stays flat is left as it is. Two sides that share an edge are both cut there.
func _divide(on: HouseSkin.Surface, first: int) -> void:
	var flat: Dictionary[int, bool] = {}
	for one in _flats:
		if is_same(one.on, on):
			for i in range(one.from, one.to):
				flat[i] = true
	var halves: Dictionary[Vector2i, int] = {}
	var done := PackedInt32Array()
	var left: Array[Vector3i] = []
	for i in range(0, on.indices.size(), 3):
		left.append(Vector3i(on.indices[i], on.indices[i + 1], on.indices[i + 2]))
	while not left.is_empty():
		var one: Vector3i = left.pop_back()
		var longest := 0
		var most := 0.0
		if one[one.min_axis_index()] >= first and not flat.has(one.x):
			for k in 3:
				var long := on.vertices[one[k]].distance_to(on.vertices[one[(k + 1) % 3]])
				if long > most + 0.0001:
					most = long
					longest = k
		if most <= LONGEST:
			done.append_array([one.x, one.y, one.z])
			continue
		var a := one[longest]
		var b := one[(longest + 1) % 3]
		var c := one[(longest + 2) % 3]
		var edge := Vector2i(mini(a, b), maxi(a, b))
		if not halves.has(edge):
			halves[edge] = on.vertices.size()
			on.vertices.append((on.vertices[a] + on.vertices[b]) / 2.0)
			on.normals.append((on.normals[a] + on.normals[b]).normalized())
			for k in 3:
				on.tangents.append((on.tangents[a * 4 + k] + on.tangents[b * 4 + k]) / 2.0)
			on.tangents.append(on.tangents[a * 4 + 3])
			on.uvs.append((on.uvs[a] + on.uvs[b]) / 2.0)
			on.others.append((on.others[a] + on.others[b]) / 2.0)
			on.colors.append(on.colors[a].lerp(on.colors[b], 0.5))
		left.append(Vector3i(a, halves[edge], c))
		left.append(Vector3i(halves[edge], b, c))
	on.indices = done


func _bend_surface(on: HouseSkin.Surface, first: int, bend: PlotBend, coated: float) -> void:
	on._known.clear()
	_divide(on, first)
	var laid: Dictionary[int, Transform3D] = {}
	for flat in _flats:
		if is_same(flat.on, on):
			var moves_to := bend.lay(flat.at, flat.size) * (flat.at as Transform3D).affine_inverse()
			for i in range(flat.from, flat.to):
				laid[i] = moves_to
	var known: Dictionary[Vector3, Transform3D] = {}
	for i in range(first, on.vertices.size()):
		var at := on.vertices[i]
		var there: Transform3D
		if laid.has(i):
			there = laid[i]
			on.vertices[i] = there * at
		else:
			if not known.has(at):
				known[at] = bend.near(at)
			there = known[at]
			on.vertices[i] = there.origin
		on.normals[i] = (there.basis.inverse().transposed() * on.normals[i]).normalized()
		var along := (there.basis * Vector3(on.tangents[i * 4], on.tangents[i * 4 + 1], on.tangents[i * 4 + 2])).normalized()
		for k in 3:
			on.tangents[i * 4 + k] = along[k]
		if coated >= 0.0:
			on.others[i] = Vector2(clampf(on.others[i].x + 0.5 - coated, 0.0, 1.0), HouseHand._washed(on.others[i].y, coated))


## Words go with the board that they are on, which stays flat.
func _word_on(at: Transform3D, bend: PlotBend) -> Transform3D:
	for flat in _flats:
		var from := ((flat.at as Transform3D).affine_inverse() * at.origin).abs() - (flat.size as Vector3) / 2.0
		if from[from.max_axis_index()] < 0.05:
			return bend.lay(flat.at, flat.size) * (flat.at as Transform3D).affine_inverse() * at
	return bend.lay(at, Vector3(0.8, 0.4, 0.02))


# -- Round, bent and soft -------------------------------------------------------------

## Something round along [param path], as thick there as [param radii] say, or from the first to the last of only two. With [param ends] it is cut off flat.
func pole(name: String, path: PackedVector3Array, radii: Array, sides := 7, ends := true, end_name := "") -> void:
	var on := skin.surface(name)
	var tile: float = HouseSkin.TILES.get(name.get_file(), 1.0)
	var own := skin.piece()
	var starts := Vector2(rng.randf(), rng.randf())
	var aside := Vector3.ZERO
	var rows: Array[PackedInt32Array] = []
	var gone := 0.0
	for i in path.size():
		if i > 0:
			gone += path[i].distance_to(path[i - 1])
		var way := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		if aside == Vector3.ZERO:
			aside = way.cross(Vector3(0.31, 0.17, 0.93))
		aside = (aside - way * aside.dot(way)).normalized()
		var ahead := way.cross(aside)
		var t := float(i) / (path.size() - 1)
		var thick: float = radii[i] if radii.size() == path.size() else lerpf(radii[0], radii[-1], t)
		var row := PackedInt32Array()
		for k in sides + 1:
			var turn := TAU * k / sides
			var out := aside * cos(turn) + ahead * sin(turn)
			# The grain of all wood goes up in its texture.
			row.append(on.add(path[i] + out * thick, out, way.cross(out), starts + Vector2(turn * thick, gone) / tile, 0.0, own))
		rows.append(row)
		if ends and i in [0, path.size() - 1]:
			var cut := skin.surface(end_name) if not end_name.is_empty() else on
			var looks := way * (-1.0 if i == 0 else 1.0)
			var corners := PackedInt32Array()
			for k in sides:
				var turn := TAU * k / sides
				var out := (aside * cos(turn) + ahead * sin(turn)) * thick
				corners.append(cut.add(path[i] + out, looks, aside, starts + Vector2(out.dot(aside), out.dot(ahead)) / tile, 0.0, own, 0.3))
			for k in range(1, sides - 1):
				skin._three(cut, corners[0], corners[k], corners[k + 1], looks)
	for i in rows.size() - 1:
		for k in sides:
			var middle := (on.normals[rows[i][k]] + on.normals[rows[i][k + 1]])
			skin._two(on, [rows[i][k], rows[i][k + 1], rows[i + 1][k + 1], rows[i + 1][k]], middle)


## A pole that somebody cut in the wood: with its bark, or without, and never straight; [param bow] is how much it is not, against the usual.
func stick(from: Vector3, to: Vector3, thick: float, thin := 0.0, name := BARK, sides := 6, bow := 1.0) -> void:
	var long := from.distance_to(to)
	var parts := clampi(roundi(long / 0.5), 1, 5)
	var bend := off3(0.02 * minf(long, 2.5) * bow)
	var turns := off3(0.011 * minf(long, 2.5) * bow)
	var path := PackedVector3Array()
	for i in parts + 1:
		var t := float(i) / parts
		path.append(from.lerp(to, t) + bend * sin(PI * t) + turns * sin(TAU * t) + (off3(thick * 0.25) if i > 0 and i < parts else Vector3.ZERO))
	pole(name, path, [thick, thin if thin > 0.0 else thick * 0.8], sides, true, TIMBER if name == BARK else "")


## A rope or a cord from one place to another, that hangs down by [param sags] metres in its middle.
func rope(from: Vector3, to: Vector3, thick := 0.012, sags := 0.0, name := ROPE) -> void:
	var parts := maxi(1, ceili(from.distance_to(to) / 0.35)) if sags > 0.0 else 1
	var path := PackedVector3Array()
	for i in parts + 1:
		var t := float(i) / parts
		path.append(from.lerp(to, t) + Vector3.DOWN * sags * 4.0 * t * (1.0 - t))
	pole(name, path, [thick, thick], 5, false)


## A ring round [param middle] that lies across [param up].
func ring(name: String, middle: Vector3, radius: float, thick: float, up := UP, share := 1.0, sides := 5) -> void:
	var one := up.cross(Vector3(0.2, 0.3, 0.93)).normalized()
	var other := up.cross(one)
	var path := PackedVector3Array()
	var parts := maxi(6, ceili(16 * share))
	for i in parts + 1:
		var turn := TAU * share * i / parts
		path.append(middle + (one * cos(turn) + other * sin(turn)) * radius)
	pole(name, path, [thick, thick], sides, share < 1.0)


## A piece of cloth over the squares of a grid: [param place] says of (0 to 1 across, 0 to 1 down) where it is, and how far the wind moves it, in w.
func cloth(place: Callable, across: int, down: int, color: Color, name := CLOTH) -> void:
	var on := skin.surface(name)
	var first := on.vertices.size()
	var grid: Array[Vector3] = []
	var moves := PackedFloat32Array()
	for j in down + 1:
		for i in across + 1:
			var at: Vector4 = place.call(float(i) / across, float(j) / down)
			grid.append(Vector3(at.x, at.y, at.z))
			moves.append(at.w)
	var row := across + 1
	for j in down + 1:
		for i in across + 1:
			var k := j * row + i
			var u := grid[k + 1 if i < across else k] - grid[k - 1 if i > 0 else k]
			var v := grid[k + row if j < down else k] - grid[k - row if j > 0 else k]
			_corner(on, grid[k], u.cross(v).normalized(), Vector2(float(i) / across * u.length() * across / 2.0, grid[k].y), Vector2(moves[k], 1.0), Color(color, 0.35))
	for j in down:
		for i in across:
			var a := first + j * row + i
			on.indices.append_array([a, a + row, a + 1, a + 1, a + row, a + row + 1])


## Whatever [param makes] puts on a surface of one colour is of that [param color], each piece a little lighter or darker.
func tint(color: Color, makes: Callable, varies := 0.06) -> void:
	var before := {}
	for name: String in [MATTE, SHINY]:
		before[name] = skin.surface(name).vertices.size()
	makes.call()
	for name: String in before:
		var on := skin.surface(name)
		for i in range(before[name], on.vertices.size()):
			var light := 1.0 + varies * (on.colors[i].a * 2.0 - 1.0)
			on.colors[i] = Color(color.r * light, color.g * light, color.b * light, 0.0)
			on.others[i] = Vector2(0.0, 1.0 - 0.6 * on.others[i].x)


## Colours what was put on the surface [param name] since it had [param first] corners: so much of [param color] as [param share] says of a place.
func stain(name: String, first: int, color: Color, share: Callable) -> void:
	var on := skin.surface(name)
	for i in range(first, on.vertices.size()):
		var is_so := clampf(share.call(on.vertices[i]), 0.0, 1.0)
		on.colors[i] = Color(on.colors[i].lerp(color, is_so), on.colors[i].a)


## Leaves on the skin of something, such as a hedge: [param count] twigs, each where [param place] says: [where, which way is out].
func leaves(count: int, place: Callable, size: float, name := LEAVES, wild := 0.03) -> void:
	var on := skin.surface(name)
	for i in count:
		var there: Array = place.call()
		var at: Vector3 = there[0]
		var normal: Vector3 = there[1]
		var is_wild := rng.randf() < wild
		var across := Vector3(rng.randfn(), 0.7 + rng.randfn(), rng.randfn()).slide(normal).normalized()
		var way := (across + normal * (rng.randf_range(1.0, 2.0) if is_wild else rng.randf_range(0.12, 0.42)) + UP * float(is_wild)).normalized()
		var large := size * rng.randf_range(0.8, 1.2) * (1.3 if is_wild else 1.0)
		var up := (normal + 0.35 * off3(1.0)).slide(way).normalized()
		var side := way.cross(up)
		var foot := at - way * large * 0.4 - normal * 0.02
		var cell := Rect2(0.5 * (rng.randi() % 2), 0.5 * (rng.randi() % 2), 0.5, 0.5).grow(-0.004)
		var chance := rng.randf()
		var first := on.vertices.size()
		var looks := (normal + 0.25 * way).normalized()
		for corner: Vector2 in [Vector2(-0.5, 0), Vector2(0.5, 0), Vector2(-0.5, 1), Vector2(0.5, 1)]:
			_corner(on, foot + way * large * corner.y + side * large * corner.x, looks, Vector2(cell.position.x + cell.size.x * (0.5 + corner.x), cell.end.y - cell.size.y * corner.y), Vector2((0.03 if is_wild else 0.008) * corner.y, chance), Color.WHITE)
		on.indices.append_array([first, first + 1, first + 3, first, first + 3, first + 2])


## The dark within the leaves, or of [param color] within something else: a box with its [param size], its corners cut off.
func dark(middle: Vector3, size: Vector3, turned := Basis.IDENTITY, color := LEAFY) -> void:
	var on := skin.surface(DARK)
	var before := on.vertices.size()
	skin.lump(DARK, middle, turned, size, minf(0.12, size[size.min_axis_index()] * 0.4), 0.02, HouseSkin.SEEN)
	for i in range(before, on.vertices.size()):
		on.colors[i] = Color(color, 0.0)
		on.others[i] = Vector2(0.0, 0.6)


static func _corner(on: HouseSkin.Surface, at: Vector3, normal: Vector3, uv: Vector2, other: Vector2, color: Color) -> void:
	on.vertices.append(at)
	on.normals.append(normal)
	on.tangents.append_array([1.0, 0.0, 0.0, 1.0])
	on.uvs.append(uv)
	on.others.append(other)
	on.colors.append(color)


# -- Straw, thatch and earth ------------------------------------------------------------

## Loose stalks at [param from] that stick out towards [param way].
func tuft(name: String, from: Vector3, way: Vector3, long: float, count: int, wide := 0.05) -> void:
	var on := skin.surface(name)
	way = way.normalized()
	for i in count:
		var foot := from + off3(wide)
		var out := (way + off3(0.42)).normalized()
		var side := out.cross(Vector3(off(1.0), 1.0, off(1.0))).normalized() * 0.006
		var top := foot + out * long * rng.randf_range(0.5, 1.1)
		var uv := Vector2(rng.randf(), rng.randf())
		var own := skin.piece()
		for turned in 2:
			var normal := (out.cross(side).normalized() * (1.0 if turned == 0 else -1.0) + UP * 0.8).normalized()
			var three := PackedInt32Array([on.add(foot - side, normal, out, uv, 0.0, own), on.add(foot + side, normal, out, uv + Vector2(0.0, 0.012), 0.0, own), on.add(top + Vector3.DOWN * 0.04 * long, normal, out, uv + Vector2(0.2, 0.006), 0.0, own)])
			on.indices.append_array([three[0], three[1], three[2]] if turned == 0 else [three[0], three[2], three[1]])


## Something round and uneven that was heaped or grown: from [param foot] up, with [param profile] of (radius, height); its rim wavers by the share [param uneven], and its top is off its middle by the share [param lop].
func heap(name: String, foot: Vector3, profile: Array[Vector2], uneven := 0.12, sides := 18, squash := Vector3.ONE, lop := 0.0) -> void:
	var on := skin.surface(name)
	var tile: float = HouseSkin.TILES.get(name.get_file(), 1.0)
	var own := skin.piece()
	var from := Vector3(rng.randf(), rng.randf(), rng.randf()) * 60.0
	var rows: Array[PackedInt32Array] = []
	var highest := maxf(profile[-1].y, 0.001)
	var falls := Vector3(cos(from.x), 0.0, sin(from.x)) * lop * profile[0].x
	var place := func(i: int, turn: float) -> Vector3:
		var way := Vector3(cos(turn), 0.0, sin(turn))
		var bump := 1.0 + uneven * (1.5 * skin._noise.get_noise_3dv(from + way * 1.1 + UP * profile[i].y * 1.3) + 0.8 * skin._noise.get_noise_3dv(from + way * 3.7 + UP * profile[i].y * 4.0))
		return foot + (way * profile[i].x * bump + UP * profile[i].y * (1.0 + 0.3 * (bump - 1.0)) + falls * pow(clampf(profile[i].y / highest, 0.0, 1.0), 1.4)) * squash
	var gone := 0.0
	for i in profile.size():
		if i > 0:
			gone += profile[i].distance_to(profile[i - 1])
		var row := PackedInt32Array()
		for k in sides + 1:
			var turn := TAU * (k % sides) / sides
			var at: Vector3 = place.call(i, turn)
			var along: Vector3 = place.call(i, turn + 0.15) - place.call(i, turn - 0.15)
			var up: Vector3 = place.call(mini(i + 1, profile.size() - 1), turn) - place.call(maxi(i - 1, 0), turn)
			var normal := along.cross(up).normalized() if along.length() > 0.001 else UP
			if normal.dot(Vector3(cos(turn), 0.3, sin(turn))) < 0.0:
				normal = -normal
			row.append(on.add(at, normal, along.normalized() if along.length() > 0.001 else Vector3.RIGHT, Vector2(TAU * k / sides * maxf(profile[0].x, 0.2), gone) / tile, 0.0, own, clampf(0.7 - profile[i].y * 2.0, 0.0, 0.7)))
		rows.append(row)
	for i in rows.size() - 1:
		for k in sides:
			skin._two(on, [rows[i][k], rows[i][k + 1], rows[i + 1][k + 1], rows[i + 1][k]], on.normals[rows[i][k]] + on.normals[rows[i + 1][k + 1]])


## A roof of straw over a rectangle round (0, 0), [param half] as wide and deep: as high as [param height] says of (x, z), and so [param thick].
func thatch(half: Vector2, height: Callable, thick := 0.24) -> void:
	var xs := HouseSkin.lines(-half.x, half.x, 0.35)
	var zs := HouseSkin.lines(-half.y, half.y, 0.3, [0.0])
	skin.sheet("outside/thatch", xs, zs, height, true, Callable(), HouseSkin.SEEN)
	skin.sheet("outside/thatch", xs, zs, func(at: Vector2) -> float: return height.call(at) - thick, false, Callable(), HouseSkin.SEEN)
	for side: float in [-1.0, 1.0]:
		for rim: Array in [[xs, true], [zs, false]]:
			var marks: PackedFloat32Array = rim[0]
			var is_x: bool = rim[1]
			for i in marks.size() - 1:
				var four := PackedVector3Array()
				for one: Array in [[marks[i], 0.0], [marks[i + 1], 0.0], [marks[i + 1], thick], [marks[i], thick]]:
					var at := Vector2(one[0], half.y * side) if is_x else Vector2(half.x * side, one[0])
					four.append(Vector3(at.x, height.call(at) - one[1], at.y))
				skin.face("outside/thatch", four, Vector3(0, 0, side) if is_x else Vector3(side, 0, 0), Vector3.RIGHT if is_x else Vector3.BACK, Vector3.ZERO, HouseSkin.SEEN, 0.5)


## A roof with two sides over something small, which it rests on: its ridge along [param long] metres of x, over what is [param half] deep to each side, [param low] high there and [param high] in the middle. It goes on
## [param over] metres past that. The sides meet under a ridge piece, whatever chance does to them. Every small roof is this one, or thatch.
func gable_roof(name: String, long: float, half: float, low: float, high: float, over: float, rows := 1, there := Transform3D.IDENTITY) -> void:
	var falls := (high - low) / half
	var is_slate := name.get_file() == "slate"
	var thick := 0.025
	for side: float in [-1.0, 1.0]:
		var down := Vector3(0, -falls, side).normalized()
		var out := Vector3(0, 1, side * falls).normalized()
		var far := (half + over) * sqrt(1.0 + falls * falls)
		var row := far / rows
		for i in rows:
			# Each lies with its foot on the one below it.
			var from := maxf(row * i - 0.05, 0.0)
			var to := row * (i + 1)
			var lies := down if rows == 1 else (down + out * thick * 0.7 / row).normalized()
			var middle := Vector3(0, high, 0) + out * thick * 0.55 + lies * (to - from) / 2.0 + down * from
			var x := -long / 2.0
			while x < long / 2.0 - 0.02:
				var wide := long
				if is_slate:
					wide = rng.randf_range(0.3, 0.52)
					if long / 2.0 - x - wide < 0.2:
						wide = long / 2.0 - x
				var turned := Basis(Vector3.RIGHT, lies, Vector3.RIGHT.cross(lies))
				box(name, there * (middle + Vector3(x + wide / 2.0, 0, 0)), Vector3(wide - 0.006, to - from, thick), there.basis * turned, 0)
				x += wide
	var ridge := PackedVector3Array()
	for i in 4:
		ridge.append(there * Vector3(long * (i / 3.0 - 0.5) * 1.01, high + 0.025 + off(0.006), off(0.006)))
	pole(name if is_slate else TIMBER, ridge, [0.05, 0.046], 6)


## Words that the [param hand] of somebody wrote in the middle of something that has [param room] for them, metres wide and high; their middle is at [param at], seen from where that looks along +Z. [param stuff] is what
## it was written with; both are as [HandWords] has them. Words that come too near the edge are a problem ([member problems]).
## They lie only millimetres before what they are on, and a long board bends by more: one that is written on is "planed" ([method box]), or it comes out through its letters (#575).
func say(text: String, at: Transform3D, room: Vector2, high: float, hand: String, stuff: String, color := Color(0.09, 0.06, 0.04), list := false) -> void:
	var time := _time()
	var problem := HandWords.problem_of(text, hand, room, high, list, time)
	if not problem.is_empty():
		problems.append(problem)
		return
	words.append({"text": text, "at": at, "high": high, "color": color, "hand": hand, "stuff": stuff, "list": list, "time": time})


## The same for words that begin at [param at], however long they are: that is the middle of the left side of the [param room].
func say_from(text: String, at: Transform3D, room: Vector2, high: float, hand: String, stuff: String, color := Color(0.09, 0.06, 0.04)) -> void:
	var long := HandWords.size_of(text, hand, high, false, _time()).x if HandWords.HANDS.has(hand) else 0.0
	say(text, at.translated_local(Vector3.RIGHT * (long / 2.0 + HandWords.MARGIN * high)), room, high, hand, stuff, color)


## How the next words are written goes by what they are on, without a number of chance, which would change what comes after it.
func _time() -> int:
	return hash([_seed, words.size()]) % 100000


## The same for what is engraved, burned in or printed (CutWords).
func cut(text: String, at: Transform3D, room: Vector2, high: float, color := Color(0.09, 0.06, 0.04)) -> void:
	var problem := CutWords.problem_of(text, room, high)
	if not problem.is_empty():
		problems.append(problem)
		return
	words.append({"text": text, "at": at, "high": high, "color": color, "cut": true})
