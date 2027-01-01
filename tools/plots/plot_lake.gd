extends "res://tools/plots/plot_museum.gd"
## What stands in the yards of a town on a lake and over the water (#500; docs/design/plots.md, "Over the water"): decks on piles, boats, nets, reed and fish.
##
## The things are things as all others (THINGS in plot_things.gd names them too). A deck is not one: it goes along a line, as an edge does, and what stands on it stands on its planks.

const NET := "plot/net"
const TAR := "outside/tar"
const REED := "outside/reed"
const CLAY_WALL := "outside/clay"
const NET_BROWN := Color(0.27, 0.19, 0.12)
## The fish of the lake, by the colours that one knows them by, and how "deep" they are against a perch; "bars" are the dark ones on its flanks. "flesh" and "bone" are what one sees of one that was cut open.
const FISH := {
	"perch": {"back": Color(0.2, 0.23, 0.12), "side": Color(0.5, 0.49, 0.25), "belly": Color(0.86, 0.82, 0.68), "fins": Color(0.68, 0.27, 0.12), "deep": 1.0, "bars": true},
	"roach": {"back": Color(0.2, 0.24, 0.25), "side": Color(0.47, 0.5, 0.49), "belly": Color(0.84, 0.84, 0.78), "fins": Color(0.52, 0.27, 0.19), "deep": 0.88},
	"dried": {"back": Color(0.25, 0.23, 0.15), "side": Color(0.5, 0.45, 0.31), "belly": Color(0.8, 0.72, 0.53), "fins": Color(0.45, 0.29, 0.15), "deep": 0.9, "flesh": Color(0.85, 0.71, 0.5), "bone": Color(0.56, 0.35, 0.22)},
	"smoked": {"back": Color(0.27, 0.14, 0.05), "side": Color(0.62, 0.36, 0.11), "belly": Color(0.8, 0.55, 0.22), "fins": Color(0.33, 0.17, 0.06), "deep": 0.9, "flesh": Color(0.74, 0.43, 0.15), "bone": Color(0.4, 0.2, 0.07)},
}
const EYE := Color(0.05, 0.05, 0.04)
## A fish from its nose to where its tail begins: how far along, half as high and half as thick as that, against its length.
const BODY: PackedVector3Array = [Vector3(0.0, 0.018, 0.012), Vector3(0.1, 0.075, 0.046), Vector3(0.25, 0.122, 0.06), Vector3(0.44, 0.126, 0.058), Vector3(0.65, 0.08, 0.036), Vector3(0.84, 0.028, 0.013)]
## One that was cut open and laid flat: how far along, and half as wide as that. Its head is narrower than its shoulders.
const OPENED: PackedVector2Array = [Vector2(0.0, 0.045), Vector2(0.09, 0.13), Vector2(0.19, 0.125), Vector2(0.27, 0.2), Vector2(0.48, 0.19), Vector2(0.68, 0.1), Vector2(0.84, 0.026)]
const RUSH_GREEN := Color(0.43, 0.46, 0.24)
const RUSH_GOLD := Color(0.62, 0.52, 0.28)
const REED_STALK := Color(0.66, 0.57, 0.37)
## Metres from one pile of a deck to the next, and how far they go into the bed.
const PILES := Vector2(1.5, 2.7)
const DRIVEN := 0.6
## Where the bed is no deeper than this under the deck it lies on stones.
const ON_LAND := 0.34
const RAMP := 2.2
const DECK_RAIL := 0.95
## How far down the steps into the water go, under the deck, and how deep each is: a swimmer finds the lowest with his feet.
const STEPS_DOWN := 2.45
const STEP := Vector2(0.27, 0.32)


## Where a deck is: how far along its middle, how wide to each side, and how high. PlotBuilder asks it for the floor under what stands there.
class Deck:
	var track: PlotHand.Track
	var up := 0.0
	var wides := PackedFloat32Array()
	## At its begin and at its end: whether it comes down to the ground there.
	var ramps := Vector2i.ZERO
	var ground: Callable
	var _noise := FastNoiseLite.new()

	func half(s: float) -> float:
		var t := clampf(s / track.long, 0.0, 1.0) * (wides.size() - 1)
		return lerpf(wides[floori(t)], wides[ceili(t)], t - floorf(t)) / 2.0 * (1.0 + 0.09 * _noise.get_noise_1d(s * 3.0))

	## It has sunk here and there, by a few centimetres.
	func top(s: float) -> float:
		var high := up + 0.022 * _noise.get_noise_1d(s * 1.6 + 90.0) * smoothstep(0.0, 1.5, minf(s, track.long - s))
		for end in 2:
			if ramps[end] != 0:
				var far := s if end == 0 else track.long - s
				var at := track.at(0.0 if end == 0 else track.long)
				high = lerpf(float(ground.call(at)) + 0.04, high, smoothstep(0.0, 1.0, clampf(far / RAMP, 0.0, 1.0)))
		return high

	## How high it is at [param at], or -INF beside it. It counts as going on for [param more] metres, where what stands on its edge has a foot.
	func floor_at(at: Vector2, more := 0.0) -> float:
		var s := track.nearest(at)
		return top(s) if at.distance_to(track.at(s)) <= half(s) + more else -INF


## How a deck on [param line] lies, by what a plot says of it: "wide" metres, or a list of that from its begin to its end; "up", its height; and "ramp", at which ends it comes down to the ground ("begin", "end").
static func deck_of(line: PackedVector2Array, how: Dictionary, on: Callable, seed_number: int) -> Deck:
	var deck := Deck.new()
	deck.track = PlotHand.Track.new(line)
	deck.up = how.get("up", 0.0)
	deck.wides = PackedFloat32Array(how.wide if how.wide is Array else [how.wide])
	deck.ground = on
	deck.ramps = Vector2i(int("begin" in how.get("ramp", [])), int("end" in how.get("ramp", [])))
	deck._noise.seed = seed_number
	deck._noise.frequency = 0.31
	return deck


## The planks of [param deck], what carries them, and its piles: some are as high as a table still, for a boat. "rail": at which sides it has one ("left", "right", as one goes along it), and "from" and "to" which part.
func lay_deck(deck: Deck, how: Dictionary) -> void:
	var track := deck.track
	# The planks: what there was, sawn by hand, and each nailed down where the last one ended.
	var s := 0.0
	while s < track.long:
		var deep := rng.randf_range(0.15, 0.27)
		var middle := minf(s + deep / 2.0, track.long)
		var half := deck.half(middle)
		var far: Array[float] = [half + off(0.09), half + off(0.09)]
		if _is_off(16.0):
			# One that was too long, and nobody had a saw with them.
			far[rng.randi() % 2] += rng.randf_range(0.08, 0.3)
		var aside := track.aside(middle).rotated(off(0.035))
		var way := track.way(middle)
		var at := track.at(middle) + aside * (far[0] - far[1]) / 2.0
		var slope := atan2(deck.top(middle + 0.1) - deck.top(middle - 0.1), 0.2)
		var out := _up_of(way, slope)
		if not _is_off(46.0):
			board(BOARDS, _deck3(at - aside * (far[0] + far[1]) / 2.0, deck.top(middle) - 0.026 + off(0.006)), _deck3(at + aside * (far[0] + far[1]) / 2.0, deck.top(middle) - 0.026 + off(0.006)),
					deep - rng.randf_range(0.012, 0.03), 0.05, Vector3(way.x, 0, way.y).slide(out))
		s += deep
	# Two beams under them, or three, that go along bit by bit.
	var widest := Array(deck.wides).max() as float
	for a: float in ([-0.72, 0.72] if widest < 2.7 else [-0.8, 0.03, 0.8]):
		var marks := track.marks(2.2, 3.7, rng)
		for i in marks.size() - 1:
			var path := PackedVector3Array()
			for k in 5:
				var there := lerpf(marks[i] - 0.12, marks[i + 1] + 0.12, k / 4.0)
				there = clampf(there, 0.03, track.long - 0.03)
				path.append(_deck3(track.at(there) + track.aside(there) * deck.half(there) * (a + 0.05 * (i % 2)), deck.top(there) - 0.125))
			skin.timber(TIMBER, path, 0.13 + off(0.02), 0.15, UP, 0.0, HouseSkin.SEEN, 0.5)
	# The piles: driven where the raft lay, each as thick as the tree was.
	for mark in track.marks(PILES.x, PILES.y, rng):
		var there := clampf(mark, 0.12, track.long - 0.12)
		var tops: Array[Vector3] = []
		for side: float in [-1.0, 1.0]:
			var along := clampf(there + off(0.24), 0.08, track.long - 0.08)
			var half := deck.half(along)
			var stands := rng.randf() < float(how.get("posts", 0.26))
			var out := half + 0.03 if stands else half * rng.randf_range(0.62, 0.86)
			var at := track.at(along) + track.aside(along) * side * out
			var bed: float = deck.ground.call(at)
			var high := deck.top(along)
			tops.append(_deck3(track.at(along) + track.aside(along) * side * (half - 0.04), high - 0.26))
			if bed > high - ON_LAND:
				if bed < high - 0.12:
					lump(STONE, _deck3(at.lerp(track.at(along), 0.2), (bed + high) / 2.0 - 0.12), Vector3(0.36, high - bed + 0.14, 0.4) * rng.randf_range(0.85, 1.2), 0.08, 0.02, Basis(UP, off(1.5)))
				continue
			var leans := Vector3(off(0.045), 0.0, off(0.045)) * (high - bed)
			var thick := rng.randf_range(0.075, 0.125)
			var ends := high - 0.17
			if stands:
				ends = high + (rng.randf_range(0.35, 0.62) if rng.randf() < 0.6 else rng.randf_range(0.75, 1.15))
				solid_round(_deck3(at, high - 0.2), thick * 2.0, ends - high + 0.2)
				if rng.randf() < 0.6:
					for k in 3:
						ring(ROPE, _deck3(at, high + (ends - high) * 0.62 + 0.028 * k), thick + 0.012, 0.014, UP + off3(0.12))
			stick(_deck3(at, bed - DRIVEN) - leans, _deck3(at, ends), thick * 1.1, thick * 0.94, BARK, 8, 0.8)
			if not stands and high - bed > 1.0 and rng.randf() < 0.3:
				# One that gave way has got a friend.
				var by := at + Vector2.from_angle(rng.randf() * TAU) * 0.24
				stick(_deck3(by, bed - DRIVEN) - leans * 3.0, _deck3(by, high - 0.2), thick * 0.9, thick * 0.8, BARK, 7)
		if (tops[0] - tops[1]).length() > 0.3 and deck.ground.call(track.at(there)) < deck.top(there) - ON_LAND:
			skin.timber(TIMBER, PackedVector3Array([tops[0], tops[1]]), 0.14, 0.15, UP, 0.0, HouseSkin.SEEN, 0.6)
	# What one walks on.
	var from := 0.0
	while from < track.long - 0.01:
		var to := minf(from + 0.9, track.long)
		if track.long - to < 0.3:
			to = track.long
		var a := _deck3(track.at(from), deck.top(from))
		var b := _deck3(track.at(to), deck.top(to))
		var ahead := (b - a).normalized()
		var side := Vector3(-ahead.z, 0, ahead.x).normalized()
		var out := side.cross(ahead) if side.cross(ahead).y > 0.0 else -side.cross(ahead)
		var half := maxf(deck.half(from), deck.half(to))
		solid((a + b) / 2.0 - out * 0.15, Vector3(half * 2.0 + 0.04, 0.3, a.distance_to(b) + 0.16), Basis(ahead.cross(out).normalized() * -1.0, out, ahead) if ahead.cross(out).dot(side) > 0.0 else Basis(out.cross(ahead).normalized(), out, ahead))
		from = to
	for side: String in how.get("rail", []):
		_rail_deck(deck, -1.0 if side == "left" else 1.0, track.long * float(how.get("from", 0.0)), track.long * float(how.get("to", 1.0)))


static func _deck3(at: Vector2, high: float) -> Vector3:
	return Vector3(at.x, high, at.y)


static func _up_of(way: Vector2, slope: float) -> Vector3:
	return Vector3(-way.x * sin(slope), cos(slope), -way.y * sin(slope))


## A rail along [param side] of a deck: posts as they came, and two poles that sag.
func _rail_deck(deck: Deck, side: float, from: float, to: float) -> void:
	var place := func(s: float, up: float) -> Vector3: return _deck3(deck.track.at(s) + deck.track.aside(s) * side * (deck.half(s) - 0.05), deck.top(s) + up)
	var posts := [from]
	while to - float(posts[-1]) > 2.3:
		posts.append(float(posts[-1]) + rng.randf_range(1.2, 2.1))
	posts.append(to)
	for i in posts.size():
		var high := DECK_RAIL + rng.randf_range(0.0, 0.13)
		var there: Vector3 = place.call(posts[i], 0.0)
		stick(there - UP * 0.3, there + UP * high + off3(0.03), 0.042, 0.036, BARK, 7)
		if i == 0:
			continue
		for up: float in [DECK_RAIL - 0.05, 0.47]:
			if up < 0.6 and _is_off(9.0):
				continue
			stick(place.call(posts[i - 1] - 0.1, up + off(0.035)), place.call(posts[i] + 0.12, up + off(0.035)), 0.034, 0.028, BARK, 6)
		var a: Vector3 = place.call(posts[i - 1], 0.0)
		var b: Vector3 = place.call(posts[i], 0.0)
		var ahead := (b - a).normalized()
		solid((a + b) / 2.0 + UP * 0.5, Vector3(0.07, 1.0, a.distance_to(b)), Basis(UP.cross(ahead).normalized(), ahead.cross(UP.cross(ahead)).normalized(), ahead))


# -- Into the water and out of it ---------------------------------------------------------------

## Steps from the edge of a deck down into the water, for who fell in or washes something: its front is where they go. "wide" metres, "down" how deep.
func _landing_steps(how: Dictionary) -> void:
	var wide: float = how.get("wide", 1.2)
	var down: float = how.get("down", STEPS_DOWN)
	var count := ceili(down / STEP.x)
	for i in count:
		var y := -STEP.x * (i + 1)
		var z := STEP.y * (i + 0.5)
		board(BOARDS if i > 1 else TIMBER, Vector3(-wide / 2.0 + off(0.03), y - 0.03, z), Vector3(wide / 2.0 + off(0.03), y - 0.03 + off(0.012), z), STEP.y + 0.03, 0.055, Vector3.BACK)
		if i == 0:
			solid(Vector3(0, y - 0.2, z), Vector3(wide, 0.4, STEP.y + 0.02))
	# A swimmer slides along what is in the way and doesn't step on it: under the first step it is a slope, so that they come up over it until they can stand.
	var first := Vector3(0, -STEP.x * 1.5, STEP.y)
	var last := Vector3(0, -STEP.x * count, STEP.y * (count - 0.5))
	var slope := Basis(Vector3.RIGHT, atan2(first.y - last.y, last.z - first.z))
	solid((first + last) / 2.0 - slope.y * 0.15, Vector3(wide, 0.3, first.distance_to(last)), slope)
	for x: float in [-1.0, 1.0]:
		var path := PackedVector3Array()
		for i in 4:
			path.append(Vector3(x * (wide / 2.0 - 0.02), lerpf(-0.12, -down - 0.12, i / 3.0), lerpf(-0.12, STEP.y * count, i / 3.0)))
		skin.timber(TIMBER, path, 0.2, 0.07, Vector3.RIGHT, 0.0, HouseSkin.SEEN, 0.4)
	# A post to hold on to, and one that has gone.
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	stick(Vector3(side * (wide / 2.0 + 0.08), -down, STEP.y * 2.4), Vector3(side * (wide / 2.0 + 0.1), 0.85, STEP.y * 2.1), 0.06, 0.05, BARK, 8)
	stick(Vector3(side * (wide / 2.0 + 0.1), 0.76, STEP.y * 2.1), Vector3(side * (wide / 2.0 + 0.04), 0.83, -0.35), 0.03, 0.026, BARK, 6)
	stick(Vector3(side * (wide / 2.0 + 0.04), -0.2, -0.35), Vector3(side * (wide / 2.0 + 0.04), 0.9, -0.35), 0.045, 0.04, BARK, 7)


## A slip: two greased beams over sleepers, from the yard down into the water. "long" metres, "falls" by so much over that.
func _slip(how: Dictionary) -> void:
	var long: float = how.get("long", 9.0)
	var falls: float = how.get("falls", 1.9)
	var place := func(x: float, s: float, up: float) -> Vector3: return Vector3(x, 0.1 - falls * smoothstep(-0.1, 1.0, s) + up, long * s)
	var s := 0.02
	while s < 0.99:
		var turn := off(0.09)
		pole(BARK, PackedVector3Array([(place.call(-0.95 + off(0.12), s, 0.0) as Vector3) - Vector3(0, 0, turn), (place.call(0.95 + off(0.12), s, 0.0) as Vector3) + Vector3(0, 0, turn)]), [0.1, 0.085], 8, true, TIMBER)
		s += rng.randf_range(0.6, 1.05) / long
	for x: float in [-0.42, 0.4]:
		var path := PackedVector3Array()
		for i in 7:
			path.append(place.call(x + 0.05 * sin(i * 1.3 + x), i / 6.0, 0.13))
		skin.timber(TIMBER, path, 0.17, 0.13, UP, 0.35, HouseSkin.SEEN, 0.5)
	for i in 8:
		var a: Vector3 = place.call(0.0, i / 8.0, 0.05)
		var b: Vector3 = place.call(0.0, (i + 1) / 8.0, 0.05)
		solid((a + b) / 2.0 - UP * 0.15, Vector3(1.9, 0.3, a.distance_to(b) + 0.06), Basis(Vector3.RIGHT, -asin((b.y - a.y) / a.distance_to(b))))


## One pile that stands alone in the water, or two that lean together, with a rope on it.
func _mooring_post(how: Dictionary) -> void:
	var high: float = how.get("high", 0.7)
	for i in int(how.get("count", 1)):
		var x := 0.2 * i
		stick(Vector3(x * 2.2, -3.4, off(0.2)), Vector3(x * 0.4, high - 0.13 * i, 0.02), 0.115, 0.095, BARK, 9, 0.7)
	for k in 4:
		ring(ROPE, Vector3(0.0, high * 0.55 + 0.03 * k, 0.01), 0.12, 0.016, UP + off3(0.15))
	rope(Vector3(0.1, high * 0.58, 0.05), Vector3(0.24, high * 0.1, 0.2), 0.015, 0.1)
	solid_round(UP * -1.4, 0.24, high + 1.4)


## The trunk of an oak in the water, in which each spring somebody cut how high that stood: the years that anybody still speaks of have a board. "years": [[metres over the water today, what it says]].
func _water_mark(how: Dictionary) -> void:
	var high: float = how.get("high", 2.5)
	var leans := Vector3(off(0.08), 0.0, off(0.08))
	stick(Vector3(0, -3.4, 0), leans + UP * high, 0.27, 0.21, BARK, 13, 0.5)
	lump(TIMBER, leans + UP * high, Vector3(0.4, 0.1, 0.4), 0.05)
	var y := -0.3
	while y < high - 0.25:
		var middle := leans * y / high
		var turn := off(0.34)
		var out := Vector3(sin(turn), 0, cos(turn))
		var wide := rng.randf_range(0.1, 0.24)
		tint(CHALK if rng.randf() < 0.3 else SOOT, func() -> void: beam(middle + out * 0.225 - out.cross(UP) * wide / 2.0 + UP * off(0.012), middle + out * 0.225 + out.cross(UP) * wide / 2.0, 0.03, 0.035, out))
		y += rng.randf_range(0.035, 0.15)
	for year: Array in how.get("years", []):
		var at := leans * float(year[0]) / high + Vector3(0.02, year[0], 0.265)
		# A piece of whatever was long enough for what had to be said.
		var half := maxf(0.21, HandWords.width_of(year[1], "quick", 0.045) / 2.0 + 0.04)
		board(BOARDS, at - Vector3(half, off(0.02), 0), at + Vector3(half + 0.01, off(0.02), 0), 0.13, 0.025)
		say(year[1], Transform3D(Basis.IDENTITY, at + Vector3(0, 0, 0.022)), Vector2(half * 2.0, 0.13), 0.045, "quick", "paint", CHALK)
	solid_round(UP * -1.4, 0.5, high + 1.4)


# -- Boats ----------------------------------------------------------------------------------

## A boat of planks that lie over each other, "long" metres and "wide". "lies": "floats" on its water line, "keel" upright on blocks, "side" on the ground, on its keel and on one of its sides, "over" (upside down on two trestles)
## or "ribs", when it was only begun. "holds": "net", "straw", "cushion", "earth" (a garden), "fish" or "nothing". "stern": "round", or "flat" for one that was sawn off. "oars": false when somebody took them. "tar": whether
## it is black.
func _boat(how: Dictionary) -> void:
	var lies: String = how.get("lies", "floats")
	var long: float = how.get("long", 4.4)
	var wide: float = how.get("wide", 1.4)
	var form := Hull.new(long, wide, how.get("stern", "round") == "flat", off(0.02))
	var makes := func() -> void: _hull(form, how)
	match lies:
		"side":
			# It fell over until it lay on its side, and has sunk in a little since.
			var leans := form.leans() * (1.0 if rng.randf() < 0.5 else -1.0)
			_hull_at(Basis(Vector3.BACK, leans), -0.07, makes)
		"over":
			# Its rails lie on the trestles.
			var on := maxf(form.rail(0.21), form.rail(0.76)) + 0.03
			_at_place(Transform3D(Basis(Vector3.BACK, PI + off(0.03)), Vector3(0, on + 0.5, 0)), makes)
			for z: float in [-0.29, 0.26]:
				_at_place(Transform3D(Basis(UP, PI / 2.0 + off(0.1)), Vector3(0, 0, z * long)), func() -> void: _trestles(0.5, wide * 1.1, 0.5))
			solid(UP * ((form.deep + 0.4) / 2.0), Vector3(wide * 0.82, form.deep + 0.7, long * 0.52))
		"keel", "ribs":
			# The blocks go into the ground, so that they reach it where that falls.
			for z: float in [-0.27, 0.0, 0.24]:
				beam(Vector3(-0.35, -0.03, z * long + off(0.1)), Vector3(0.36, -0.03, z * long + off(0.1)), 0.2, 0.42, UP)
			_at_place(Transform3D(Basis(Vector3.BACK, off(0.03)), UP * 0.24), makes)
			for x: float in [-1.0, 1.0]:
				for z: float in [-0.2, 0.17]:
					stick(Vector3(x * wide * 0.78, -0.24, z * long + off(0.2)), Vector3(x * wide * 0.42, 0.24 + form.deep * 0.72, z * long), 0.045, 0.035)
		_:
			# As deep in the water as what it carries is heavy.
			_at_place(Transform3D(Basis.from_euler(Vector3(off(0.012), 0, off(0.035))), UP * -(0.17 + (0.06 if how.get("holds", "") in ["net", "earth", "fish"] else 0.0))), makes)
			for one: Array in [[0.0, 0.82, 0.52], [-0.34, 0.46, 0.24], [0.34, 0.46, 0.24]]:
				solid(Vector3(0, -0.07, long * one[0]), Vector3(wide * one[1], 0.46, long * one[2]))


## What [param makes] makes, turned by [param turned], its lowest place at [param low].
func _hull_at(turned: Basis, low: float, makes: Callable) -> void:
	var before := {}
	for name: String in skin.surfaces:
		before[name] = skin.surfaces[name].vertices.size()
	var first := solids.size()
	_at_place(Transform3D(turned), makes)
	var lowest := INF
	for name: String in skin.surfaces:
		var on: HouseSkin.Surface = skin.surfaces[name]
		for i in range(before.get(name, 0), on.vertices.size()):
			lowest = minf(lowest, on.vertices[i].y)
	for name: String in skin.surfaces:
		var on: HouseSkin.Surface = skin.surfaces[name]
		for i in range(before.get(name, 0), on.vertices.size()):
			on.vertices[i].y += low - lowest
	for i in range(first, solids.size()):
		solids[i].at.origin.y += low - lowest


## The form of a hull, its keel at 0 and its bow to the front.
class Hull:
	## The keel under its planks.
	const KEEL := 0.075
	const PARTS := 14
	var long: float
	var wide: float
	var deep: float
	var is_flat: bool
	## How far it is bent to a side.
	var skew: float

	func _init(is_long: float, is_wide: float, has_flat_stern := false, bends := 0.0) -> void:
		long = is_long
		wide = is_wide
		deep = 0.3 + wide * 0.22
		is_flat = has_flat_stern
		skew = bends

	## Where its planks have their corners: closer to each other at the ends, where they bend most.
	func at(k: int) -> float:
		var t := float(k) / PARTS
		return lerpf(t, 0.5 - 0.5 * cos(PI * t), 0.6)

	## Half as wide as it is at its rail.
	func half(t: float) -> float:
		var end := absf(2.0 * t - 1.0)
		if t < 0.5 and is_flat:
			end *= 0.72
		return wide / 2.0 * pow(maxf(1.0 - pow(end, 2.3), 0.0), 0.72)

	func rail(t: float) -> float:
		return deep * (1.0 + (0.62 if t > 0.5 else 0.34) * pow(absf(2.0 * t - 1.0), 2.4))

	func keel(t: float) -> float:
		return 0.09 * pow(absf(2.0 * t - 1.0), 3.0)

	func bends(t: float) -> float:
		return skew * sin(t * 3.0)

	## How far along it is from its middle, at that share [param v] of its side.
	func along(t: float, v: float) -> float:
		return (t - 0.5) * long * (1.0 + 0.05 * v * signf(t - 0.5) * absf(2.0 * t - 1.0))

	## How thick its planks are there, against its middle: where they come together they end in the wood of a post.
	func thick(t: float) -> float:
		return lerpf(0.3, 1.0, smoothstep(0.0, 0.09, 1.0 - t if is_flat else minf(t, 1.0 - t)))

	## A place on its skin: along it, up its side from the keel, and which side; [param out] is how far before that.
	func place(t: float, v: float, side: float, out: float) -> Vector3:
		var turn := v * PI / 2.0
		out *= thick(t)
		return Vector3(side * (half(t) * pow(sin(turn), 0.74) + out * 0.9) + bends(t), lerpf(keel(t), rail(t), pow(1.0 - cos(turn), 0.82)) - out * 0.35, along(t, v))

	## The share of its side that is [param high], and so [method place] takes.
	func share(t: float, high: float) -> float:
		return acos(1.0 - pow(clampf((high - keel(t)) / (rail(t) - keel(t)), 0.0, 1.0), 1.0 / 0.82)) / (PI / 2.0)

	## How far from its middle its planks are, so [param high], from within.
	func within(t: float, high: float) -> float:
		return half(t) * pow(sin(share(t, high) * PI / 2.0), 0.74)

	## How far it leans when it lies on the ground: then its keel and its side are both on that.
	func leans() -> float:
		var least := PI / 2.0
		for k in range(1, 20):
			var on := place(0.5, k / 20.0, 1.0, 0.044)
			least = minf(least, atan2(on.y + KEEL, on.x - bends(0.5) - 0.05))
		return least


## The hull itself.
func _hull(form: Hull, how: Dictionary) -> void:
	var long := form.long
	var wide := form.wide
	var deep := form.deep
	var is_begun: bool = how.get("lies", "") == "ribs"
	const STRAKES := 6
	var name: String = TAR if how.get("tar", true) else BOARDS
	for side: float in [-1.0, 1.0]:
		for i in STRAKES:
			if is_begun and i > 1 + int(side > 0.0):
				continue
			for inner: bool in [false, true]:
				var on := skin.surface(name if not inner else BOARDS)
				var tile: float = HouseSkin.TILES[(name if not inner else BOARDS).get_file()]
				var own := skin.piece()
				var starts := Vector2(rng.randf(), (rng.randi() % 10) / 12.0)
				var rows: Array[PackedInt32Array] = []
				for k in Hull.PARTS + 1:
					var t := form.at(k)
					var row := PackedInt32Array()
					for edge in 2:
						var v := (i + edge * 1.12) / STRAKES if i < STRAKES - 1 else (i + edge) / float(STRAKES)
						# Each lies over the one below it. From within too, or one would look down into the crack behind that.
						var out := (0.03 if not inner else 0.006) + (0.014 if edge == 0 else 0.0) * (-1.0 if inner else 1.0)
						var at := form.place(t, minf(v, 1.0), side, out)
						var along := form.place(minf(t + 0.03, 1.0), minf(v, 1.0), side, out) - form.place(maxf(t - 0.03, 0.0), minf(v, 1.0), side, out)
						var up := form.place(t, minf(v + 0.06, 1.0), side, out) - form.place(t, maxf(v - 0.06, 0.0), side, out)
						var normal := along.cross(up).normalized() if along.cross(up).length() > 1e-6 else Vector3(side, 0, 0)
						normal *= signf(normal.dot(Vector3(side, -0.4, 0)) + 0.0001) * (-1.0 if inner else 1.0)
						row.append(on.add(at, normal, along.normalized(), starts + Vector2(t * long / tile, edge * 0.075), 0.15 if inner else 0.0, own, 0.3 if inner else 0.1))
					rows.append(row)
				for k in Hull.PARTS:
					skin._two(on, [rows[k][0], rows[k + 1][0], rows[k + 1][1], rows[k][1]], on.normals[rows[k][0]] + on.normals[rows[k + 1][1]])
	# Its rail and its ribs.
	for side: float in [-1.0, 1.0]:
		var rail := PackedVector3Array()
		for k in Hull.PARTS + 1:
			rail.append(form.place(form.at(k), 1.0, side, 0.02))
		if not is_begun:
			skin.timber(TIMBER, rail, 0.05, 0.045, UP, 0.0, HouseSkin.SEEN, 0.0)
		for k in 6 if not is_begun else 9:
			var t := (k + 1.0) / (7.0 if not is_begun else 10.0) + off(0.012)
			var rib := PackedVector3Array()
			for j in 5:
				rib.append(form.place(t, j / 4.0 * (0.97 if not is_begun else rng.randf_range(0.99, 1.0)), side, -0.02))
			pole(TIMBER, rib, [0.021, 0.018], 5, false)
	# Its keel, and the posts in which its planks end, before and behind.
	var keel := PackedVector3Array()
	for k in Hull.PARTS + 1:
		var t := form.at(k)
		keel.append(Vector3(form.bends(t), form.keel(t) - 0.03, form.along(t, 0.0)))
	skin.timber(TIMBER, keel, 0.1, 0.09, UP, 0.0, HouseSkin.SEEN, 0.0)
	for t: float in [1.0] if form.is_flat else [1.0, 0.0]:
		var post := PackedVector3Array()
		for k in 6:
			# One holds the boat by it, so it stands out over the rail; behind less.
			var over := (0.12 if t > 0.5 else 0.05) * float(k == 5) - 0.05 * float(k == 0)
			post.append(Vector3(form.bends(t), form.place(t, k / 5.0, 1.0, 0.0).y + over, form.along(t, k / 5.0) + (0.02 if t > 0.5 else -0.02)))
		skin.timber(TIMBER, post, 0.08, 0.1, Vector3.BACK, 0.0, HouseSkin.SEEN, 0.0)
	if form.is_flat:
		_transom(form)
	# So high that nobody is in its way; and one lies higher in what floats than in what stands on land.
	if how.get("lies", "floats") in ["side", "keel", "ribs"]:
		for one: Array in [[0.0, 0.8, 0.5], [-0.34, 0.44, 0.24], [0.34, 0.44, 0.24]]:
			solid(Vector3(0, deep * 0.44, long * one[0]), Vector3(wide * one[1], deep * 1.04, long * one[2]))
	if is_begun:
		return
	# To sit on.
	for t: float in ([0.3, 0.55, 0.76] if long > 3.6 else [0.34, 0.68]):
		var there := t + off(0.02)
		var half := form.within(there, deep * 0.64)
		board(BOARDS, Vector3(form.bends(there) - half, deep * 0.66, (there - 0.5) * long), Vector3(form.bends(there) + half, deep * 0.66 + off(0.01), (there - 0.5) * long), 0.23, 0.035, Vector3.BACK)
	# Its floor, each board as long as there is room for it.
	for x: float in [-0.16, 0.0, 0.15]:
		var ends := Vector2(0.5, 0.5)
		for end in 2:
			while absf(ends[end] - 0.5) < 0.31 + off(0.02) and form.within(ends[end], 0.08) > (absf(x) + 0.08) * wide:
				ends[end] += 0.01 * (1.0 if end == 1 else -1.0)
		if ends.y - ends.x > 0.1:
			board(BOARDS, Vector3(x * wide, 0.09, (ends.x - 0.5) * long), Vector3(x * wide, 0.09, (ends.y - 0.5) * long), 0.15 * wide, 0.02, Vector3.RIGHT)
	if how.get("oars", true) and how.get("lies", "floats") in ["floats", "keel"]:
		for side: float in [-1.0, 1.0]:
			_oar(Vector3(side * wide * 0.2, deep * 0.72, long * (0.2 + off(0.05))), Vector3(side * wide * 0.12 + off(0.1), deep * 0.76, -long * 0.38), 1.0)
	var middle := Vector3(0, deep * 0.3, -long * 0.08)
	# What lies in it touches its sides and doesn't come through them.
	var room := form.within(0.42, middle.y)
	match how.get("holds", "nothing"):
		"net":
			_net_lies(middle, room / 1.25, 0.3)
		"straw":
			heap(STRAW, middle - UP * 0.1, [Vector2(room * 0.8, 0.0), Vector2(room * 0.76, 0.14), Vector2(0.1, 0.22), Vector2(0.0, 0.22)], 0.2, 14, Vector3(1.0, 1.0, 1.7))
		"fish":
			for z: float in [-0.3, 0.32]:
				_fish_heap(middle + Vector3(off(0.05), 0.0, z), wide * 0.3)
		"cushion":
			tint(Color(0.45, 0.16, 0.13), func() -> void: lump(MATTE, Vector3(0, deep * 0.66 + 0.07, 0.05 * long), Vector3(0.44, 0.12, 0.38), 0.05, 0.01, Basis(UP, 0.2)))
		"earth":
			heap(SOIL, Vector3(0, deep * 0.35, 0), [Vector2(wide * 0.44, 0.0), Vector2(wide * 0.4, 0.12), Vector2(wide * 0.2, 0.2), Vector2(0.0, 0.22)], 0.1, 16, Vector3(0.84, 1.0, long / wide * 0.72))
	if how.get("lies", "floats") == "floats":
		_keep_dry(form)


## The lake stands higher than the floor of what floats. From rail to rail, and into its planks, there is something that nobody sees, and behind which no lake is drawn (#543; scenes/world/boat_dry.gdshader).
func _keep_dry(form: Hull) -> void:
	var on := skin.surface(DRY)
	var own := skin.piece()
	var before := PackedInt32Array()
	for k in Hull.PARTS + 1:
		var t := form.at(k)
		var y := form.rail(t) - 0.012
		var row := PackedInt32Array()
		for side: float in [-1.0, 1.0]:
			var x := side * (form.within(t, y) + 0.012 * form.thick(t))
			row.append(on.add(Vector3(form.bends(t) + x, y, form.along(t, form.share(t, y))), UP, Vector3.RIGHT, Vector2(x, form.along(t, 0.0)), 0.0, own))
		if not before.is_empty():
			skin._two(on, [before[0], before[1], row[1], row[0]], UP)
		before = row


## The boards that close a stern that was sawn off, from its keel to its rail.
func _transom(form: Hull) -> void:
	const ROWS := 6
	var on := skin.surface(BOARDS)
	for looks: float in [-1.0, 1.0]:
		var own := skin.piece()
		var before := PackedInt32Array()
		for i in ROWS + 1:
			var row := PackedInt32Array()
			for side: float in [-1.0, 1.0]:
				var at := form.place(0.0, float(i) / ROWS, side, 0.034)
				at.z += looks * 0.02 - 0.005
				row.append(on.add(at, Vector3(0, 0, looks), Vector3.RIGHT, Vector2(at.x, at.y / 1.9), 0.0, own, 0.2))
			if i > 0:
				skin._two(on, [before[0], before[1], row[1], row[0]], Vector3(0, 0, looks))
			before = row
	var rail := form.place(0.0, 1.0, 1.0, 0.03)
	beam(Vector3(-rail.x, rail.y, rail.z), Vector3(rail.x, rail.y, rail.z), 0.07, 0.045, UP)


## An oar, its blade at [param blade].
func _oar(blade: Vector3, grip: Vector3, size: float) -> void:
	var way := (blade - grip).normalized()
	stick(grip, blade - way * 0.5 * size, 0.024, 0.026, TIMBER, 7, 0.4)
	board(BOARDS, blade - way * 0.62 * size, blade, 0.13 * size, 0.022, UP if absf(way.y) < 0.7 else Vector3.RIGHT)


## Oars that were taken from people, stuck in the ground: "count" of them.
func _oars(how: Dictionary) -> void:
	var x := 0.0
	for i in int(how.get("count", 4)):
		var high := rng.randf_range(1.5, 2.0)
		_oar(Vector3(x + off(0.17), high, off(0.24)), Vector3(x, -0.35, off(0.05)), rng.randf_range(0.9, 1.15))
		solid_round(Vector3(x, 0, 0), 0.08, high)
		x += rng.randf_range(0.42, 0.95)


## A raft of trunks with what the Stoops drive piles with: three legs, a wheel, a rope and a stone.
func _raft(_how: Dictionary) -> void:
	var x := -1.25
	while x < 1.25:
		var thick := rng.randf_range(0.11, 0.17)
		pole(BARK, PackedVector3Array([Vector3(x + thick, 0.02, -1.9 + off(0.25)), Vector3(x + thick + off(0.03), 0.03, 0), Vector3(x + thick, 0.02, 1.9 + off(0.25))]), [thick, thick * 0.85], 9, true, TIMBER)
		x += thick * 1.92
	for z: float in [-1.2, 1.1]:
		stick(Vector3(-1.4, 0.2, z), Vector3(1.4, 0.21, z + off(0.1)), 0.06, 0.05)
	var top := Vector3(0.1, 3.5, 0.5)
	for foot: Vector3 in [Vector3(-0.95, 0.16, -0.2), Vector3(1.05, 0.16, -0.1), Vector3(0.1, 0.16, 1.75)]:
		stick(foot, top + (foot - top).normalized() * -0.2 + off3(0.04), 0.07, 0.055)
	for k in 5:
		ring(ROPE, top - UP * (0.05 + 0.03 * k), 0.11, 0.016, UP + off3(0.2))
	_solid_wheel(top - UP * 0.42, 0.15, 0.07)
	rope(top - UP * 0.3 + Vector3(0, 0, 0.1), Vector3(0.12, 1.5, 0.62), 0.016)
	rope(top - UP * 0.35 + Vector3(0, 0, -0.1), Vector3(-0.2, 0.24, -0.9), 0.016, 0.12)
	lump(STONE, Vector3(0.12, 1.25, 0.62), Vector3(0.44, 0.56, 0.42), 0.09, 0.02, Basis(UP, 0.3))
	for k in 3:
		ring(ROPE, Vector3(-0.35, 0.22 + 0.03 * k, -1.0), 0.2 - 0.02 * k, 0.016)
	solid(UP * 0.02, Vector3(2.7, 0.36, 3.9))
	for foot: Vector3 in [Vector3(-0.8, 0.2, 0.0), Vector3(0.9, 0.2, 0.05), Vector3(0.1, 0.2, 1.6)]:
		solid_round(foot, 0.16, 1.5)
	solid_round(Vector3(0.12, 0.95, 0.62), 0.45, 0.6)


# -- Nets and fish --------------------------------------------------------------------------------

## A net that lies in a heap, with its corks.
func _net_lies(middle: Vector3, wide: float, high: float) -> void:
	tint(NET_BROWN, func() -> void: heap(MATTE, middle - UP * 0.04, [Vector2(wide * 0.9, 0.0), Vector2(wide * 0.76, high * 0.34), Vector2(wide * 0.46, high * 0.66), Vector2(wide * 0.16, high * 0.8), Vector2(0.0, high * 0.8)], 0.14, 18), 0.1)
	# The folds on top of it, through which one sees the rest.
	var chance := rng.randf() * TAU
	for lies in 2:
		var over := 1.06 + 0.1 * lies
		cloth(func(u: float, v: float) -> Vector4:
			var turn := u * TAU + chance * (lies + 1.0)
			var far := wide * v * over * (1.0 + 0.2 * sin(turn * 3.0 + chance) + 0.1 * sin(turn * 7.0))
			var y := high * over * (1.0 - pow(v, 2.2)) * (1.0 + 0.16 * sin(turn * 5.0 + 6.0 * v + chance)) + 0.02
			return Vector4(middle.x + cos(turn) * far, middle.y + y, middle.z + sin(turn) * far, 0.0), 26, 7, NET_BROWN.lerp(Color(0.62, 0.52, 0.36), 0.45 + 0.35 * lies), NET)
	for i in 5:
		# The rope of its edge goes in and out of it.
		var turn := rng.randf() * TAU
		var from := middle + Vector3(cos(turn), 0, sin(turn)) * wide * 0.9 + UP * 0.05
		var to := middle + Vector3(cos(turn + 1.9), 0, sin(turn + 1.9)) * wide * 0.55 + UP * high * 0.85
		pole(ROPE, PackedVector3Array([from, from.lerp(to, 0.5) + UP * high * 0.36 + off3(0.05), to]), [0.012, 0.012], 5, false)
	for i in 9:
		var turn := rng.randf() * TAU
		var far := sqrt(rng.randf()) * wide * 0.85
		lathe(BARK, middle + Vector3(cos(turn) * far, high * (1.0 - 0.75 * far / wide), sin(turn) * far), [Vector2(0.0, 0.0), Vector2(0.045, 0.0), Vector2(0.045, 0.05), Vector2(0.0, 0.05)], 7, (UP + off3(0.8)).normalized())


## The same on the ground: "wide" metres.
func _net_heap(how: Dictionary) -> void:
	var wide: float = how.get("wide", 1.0) / 2.0
	_net_lies(Vector3.ZERO, wide, wide * 0.62)
	solid_round(UP * -0.05, wide * 1.6, wide * 0.55)


## Posts with a net on them to dry, or to be mended: "long" metres, about, "high", and the net hangs from post to post as it was thrown. "corks" along its foot. "color": when the bark has not been at it yet.
func _net_rack(how: Dictionary) -> void:
	var long: float = how.get("long", 5.0)
	var high: float = how.get("high", 1.75)
	var posts: Array[Vector3] = []
	var bows := off(0.05) * long
	var at := 0.0
	while true:
		posts.append(Vector3(at - long / 2.0, high + off(0.13), bows * sin(PI * at / long) + off(0.09)))
		if at >= long - 0.01:
			break
		at = long if long - at < 2.5 else at + rng.randf_range(1.3, 2.1)
	for post in posts:
		stick(Vector3(post.x + off(0.06), -0.5, post.z + off(0.06)), post + UP * 0.12, 0.05, 0.036)
		if rng.randf() < 0.5:
			# With what is left of a branch, to hang something on.
			stick(post - UP * 0.1, post + Vector3(off(0.05), 0.1, 0.17), 0.018, 0.012, BARK, 5)
		solid_round(Vector3(post.x, 0, post.z), 0.12, high)
	var top := func(u: float) -> Vector3:
		var x := (u - 0.5) * long
		var i := 0
		while i < posts.size() - 2 and x > posts[i + 1].x:
			i += 1
		var share := clampf(inverse_lerp(posts[i].x, posts[i + 1].x, x), 0.0, 1.0)
		var apart := posts[i].distance_to(posts[i + 1])
		return posts[i].lerp(posts[i + 1], share) - UP * 0.13 * apart * 4.0 * share * (1.0 - share)
	var path := PackedVector3Array()
	for i in 4 * posts.size():
		path.append(top.call(i / (4.0 * posts.size() - 1.0)))
	pole(ROPE, path, [0.012, 0.012], 5, false)
	var chance := rng.randf() * 9.0
	var hem := func(u: float) -> float: return 0.16 + 0.12 * sin(u * 9.0 + chance) + 0.1 * sin(u * 21.0 + chance * 2.0) + float(how.get("lifts", 0.0)) * smoothstep(0.55, 1.0, u)
	var color := Color(how.get("color", "#" + NET_BROWN.to_html(false)))
	cloth(func(u: float, v: float) -> Vector4:
		var from: Vector3 = top.call(u)
		var folds := (0.09 * sin(u * long * 3.1 + chance) + 0.05 * sin(u * long * 7.7 + 2.0 * v)) * v
		return Vector4(from.x + 0.05 * sin(v * 5.0 + u * 11.0), lerpf(from.y, hem.call(u), v), from.z + folds + 0.12 * v * v, 0.09 * v), maxi(12, ceili(long / 0.28)), 9, color, NET)
	if how.get("corks", true):
		var x := 0.03
		while x < 0.98:
			var there: Vector3 = top.call(x)
			var y: float = hem.call(x)
			lathe(BARK, Vector3(there.x, y, there.z + 0.12 + 0.09 * sin(x * long * 3.1 + chance)), [Vector2(0.0, 0.0), Vector2(0.036, 0.0), Vector2(0.036, 0.05), Vector2(0.0, 0.05)], 6, (Vector3.RIGHT + off3(0.5)).normalized())
			x += rng.randf_range(0.22, 0.42) / long


## A trap for eels: willow, woven to the shape of a bottle that lies down, its mouth to the front. "long" metres.
func _eel_trap(how: Dictionary) -> void:
	var long: float = how.get("long", 0.95) * rng.randf_range(0.9, 1.1)
	var wide := long * 0.17
	var up := Vector3(0, 0, 1)
	lathe(WICKER, Vector3(0, wide * 0.95, -long / 2.0), [Vector2(0.0, 0.0), Vector2(wide * 0.35, 0.0), Vector2(wide * 0.4, long * 0.14), Vector2(wide * 0.92, long * 0.32), Vector2(wide, long * 0.6), Vector2(wide * 0.9, long * 0.86), Vector2(wide * 1.12, long),
			Vector2(wide * 1.02, long), Vector2(wide * 0.3, long * 0.74), Vector2(0.0, long * 0.74)], 14, up)
	for s: float in [0.16, 0.36, 0.62, 0.86, 0.98]:
		ring(WICKER, Vector3(0, wide * 0.95, (s - 0.5) * long), wide * ({0.16: 0.43, 0.36: 0.97, 0.98: 1.12}.get(s, 1.0) as float) + 0.006, 0.011, up)
	rope(Vector3(0, wide * 1.9, 0.1), Vector3(wide * 1.6, 0.02, 0.26), 0.009, 0.0)
	solid(UP * wide, Vector3(wide * 1.9, wide * 2.0, long * 0.9))


## A fish with its nose at [param nose] and its tail along [param way], [param long] metres; [param flank] is where one of its sides looks. [param of] is a key of FISH, and [param bends] how far its middle is
## from a straight line, against its length. [param sways]: the metres that its nose goes in a strong wind, when it hangs. Its back is dark and its belly pale, and its tail and fins are thin: that is what one knows it by. It is matte: what shines mirrors the sky, and that takes its colours away.
func _fish(nose: Vector3, way: Vector3, flank: Vector3, long: float, of: String, bends := 0.0, sways := 0.0) -> void:
	var on := skin.surface(MATTE)
	var looks: Dictionary = FISH[of]
	var light := rng.randf_range(0.86, 1.12)
	var chance := rng.randf()
	var out := (flank - way * flank.dot(way)).normalized()
	var back := way.cross(out)
	var deep: float = looks.deep * rng.randf_range(0.92, 1.08)
	# (0 to 1 from its nose to its tail, up to its back, out to its flank), all against its length.
	var place := func(at: Vector3) -> Vector3: return nose + (way * at.x + back * at.y + out * (at.z + bends * sin(PI * at.x))) * long
	var corner := func(at: Vector3, normal: Vector3, color: Color) -> int:
		var there: Vector3 = place.call(at)
		_corner(on, there, (back * normal.y + out * normal.z + way * normal.x).normalized(), Vector2(chance + at.x * long, at.y * long), Vector2(sways * (1.0 - at.x), 0.95), Color(color.r * light, color.g * light, color.b * light, 0.0))
		return on.vertices.size() - 1
	var rows: Array[PackedInt32Array] = []
	for i in BODY.size():
		var part := BODY[i]
		var bar := (0.72 if i % 2 == 0 else 1.06) if looks.get("bars", false) else 1.0
		var row := PackedInt32Array()
		for one: Array in [[1.0, 0.0, looks.back], [0.42, 1.0, looks.side * bar], [-0.42, 0.9, (looks.belly as Color).lerp(looks.side, 0.6)], [-1.0, 0.0, looks.belly], [-0.42, -0.9, (looks.belly as Color).lerp(looks.side, 0.6)], [0.42, -1.0, looks.side * bar]]:
			row.append(corner.call(Vector3(part.x, one[0] * part.y * deep, one[1] * part.z), Vector3(-0.6 if i == 0 else 0.0, one[0] * 0.7, one[1]), one[2]))
		rows.append(row)
	for i in rows.size() - 1:
		for k in 6:
			var next := (k + 1) % 6
			on.indices.append_array([rows[i][k], rows[i + 1][k], rows[i][next], rows[i][next], rows[i + 1][k], rows[i + 1][next]])
	var fin := func(corners: Array[Vector2]) -> void:
		var first := on.vertices.size()
		for at in corners:
			corner.call(Vector3(at.x, at.y, 0.0), Vector3(0, 0.3, 1), looks.fins)
		for k in range(1, corners.size() - 1):
			on.indices.append_array([first, first + k, first + k + 1])
	var wide := rng.randf_range(0.9, 1.15)
	# The two halves of its tail, with the notch between them; the fin on its back; and two under it.
	fin.call([Vector2(0.95, 0.0), Vector2(1.02, 0.135 * wide), Vector2(0.83, 0.02), Vector2(0.83, -0.02), Vector2(1.0, -0.13 * wide)] as Array[Vector2])
	fin.call([Vector2(0.27, 0.11 * deep), Vector2(0.35, 0.11 * deep + 0.08), Vector2(0.53, 0.1 * deep + 0.045), Vector2(0.63, 0.08 * deep)] as Array[Vector2])
	fin.call([Vector2(0.34, -0.12 * deep), Vector2(0.46, -0.12 * deep - 0.065), Vector2(0.44, -0.115 * deep)] as Array[Vector2])
	fin.call([Vector2(0.6, -0.085 * deep), Vector2(0.73, -0.06 * deep - 0.055), Vector2(0.7, -0.06 * deep)] as Array[Vector2])
	for side: float in [-1.0, 1.0]:
		var first := on.vertices.size()
		for at: Vector2 in [Vector2(-1, 0), Vector2(0, 1), Vector2(1, 0), Vector2(0, -1)]:
			corner.call(Vector3(0.105 + 0.017 * at.x, (0.028 + 0.017 * at.y) * deep, side * 0.05), Vector3(0, 0, side), EYE)
		on.indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])


## The same fish cut open along its belly and laid flat, as one dries or smokes it: one sees its pale flesh with the bone in the middle from where [param flank] looks, and its skin from behind.
func _split_fish(nose: Vector3, way: Vector3, flank: Vector3, long: float, of: String, sways := 0.0) -> void:
	var on := skin.surface(MATTE)
	var looks: Dictionary = FISH[of]
	var light := rng.randf_range(0.84, 1.14)
	var chance := rng.randf()
	var out := (flank - way * flank.dot(way)).normalized()
	var aside := way.cross(out)
	# It dries as it likes: one half curls more than the other.
	var curls := Vector2(rng.randf_range(0.1, 0.5), rng.randf_range(0.1, 0.5))
	var twist := off(0.12)
	var corner := func(s: float, x: float, over: float, normal: float, color: Color) -> int:
		var z := absf(x) * (curls.x if x < 0.0 else curls.y) + over + twist * x * (1.0 - s) * 2.0
		_corner(on, nose + (way * s + aside * x + out * z) * long, (out * normal - aside * x * 2.0 * normal).normalized(), Vector2(chance + s * long, x * long), Vector2(sways * (1.0 - s), 0.95), Color(color.r * light, color.g * light, color.b * light, 0.0))
		return on.vertices.size() - 1
	for is_skin: bool in [false, true]:
		var across: Array = [-1.0, 0.0, 1.0] if is_skin else [-1.0, -0.13, 0.13, 1.0]
		var rows: Array[PackedInt32Array] = []
		for part in OPENED:
			var row := PackedInt32Array()
			for x: float in across:
				var color: Color
				if is_skin:
					color = looks.back if x == 0.0 else looks.side
				else:
					color = looks.bone if absf(x) < 1.0 else looks.flesh
				row.append(corner.call(part.x, x * part.y, -0.014 if is_skin else 0.0, -1.0 if is_skin else 1.0, color))
			rows.append(row)
		for i in rows.size() - 1:
			for k in across.size() - 1:
				on.indices.append_array([rows[i][k], rows[i + 1][k], rows[i][k + 1], rows[i][k + 1], rows[i + 1][k], rows[i + 1][k + 1]])
	var first := on.vertices.size()
	for at: Vector2 in [Vector2(0.94, 0.0), Vector2(1.02, 0.13), Vector2(0.82, 0.022), Vector2(0.82, -0.022), Vector2(1.0, -0.14)]:
		corner.call(at.x, at.y, -0.006, 1.0, looks.fins)
	on.indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3, first, first + 3, first + 4])


## Fish as they were tipped into something round, [param radius] metres wide to each side: on their flanks, across each other, and here and there a tail over the rim.
func _fish_heap(middle: Vector3, radius: float) -> void:
	var count := clampi(roundi(radius * 26.0), 4, 9)
	var turn := rng.randf() * TAU
	for i in count:
		turn += rng.randf_range(1.6, 2.9)
		# The large ones don't fit: they lie bent, on top, with their tails out. What is under them is small.
		var is_large := i >= count - 4
		var long := radius * (rng.randf_range(1.45, 1.85) if is_large else rng.randf_range(0.9, 1.3))
		var way := Vector3(cos(turn), rng.randf_range(0.05, 0.42) if is_large else off(0.08), sin(turn)).normalized()
		var from := middle + Vector3(off(radius * 0.2), 0.05 + radius * 0.36 * i / count, off(radius * 0.2)) - way * long * (rng.randf_range(0.28, 0.42) if is_large else 0.5)
		_fish(from, way, (UP * (1.0 if rng.randf() < 0.5 else -1.0) + off3(0.3)).normalized(), long, "roach" if rng.randf() < 0.3 else "perch", off(0.09))


## Poles with fish on them to dry in the wind, or brown from the smoke: "long" metres, "rows" of them, "smoked", and how "full". Most were cut open first: "split" is how many of them.
func _fish_rack(how: Dictionary) -> void:
	var long: float = how.get("long", 3.0)
	var rows: int = how.get("rows", 2)
	var full: float = how.get("full", 0.8)
	var split: float = how.get("split", 0.6)
	var is_smoked: bool = how.get("smoked", false)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			stick(Vector3(x * long / 2.0 + off(0.05), -0.4, z * 0.62), Vector3(x * long / 2.0 + off(0.05), 1.86, z * -0.12), 0.042, 0.032)
		solid(Vector3(x * long / 2.0, 0.8, 0), Vector3(0.12, 1.7, 0.7))
	stick(Vector3(-long / 2.0 - 0.18, 1.72, 0), Vector3(long / 2.0 + 0.2, 1.76, 0), 0.04, 0.034)
	for row in rows:
		var high := 1.68 - 0.62 * row
		var z := (0.0 if row == 0 else 0.16 * (1.0 if row % 2 == 0 else -1.0) + 0.02)
		if row > 0:
			stick(Vector3(-long / 2.0 - 0.1, high, z), Vector3(long / 2.0 + 0.1, high + off(0.04), z), 0.028, 0.024)
		var x := -long / 2.0 + 0.2
		# They were hung as they were caught: a few large ones, then small ones, and a gap where somebody took what he needed.
		var catch := rng.randf() * 9.0
		while x < long / 2.0 - 0.14:
			var size := 0.31 + 0.09 * sin(x * 2.3 + catch) + off(0.05)
			if rng.randf() < full:
				var side := -1.0 if rng.randf() < 0.5 else 1.0
				var hangs := Vector3(off(0.13), 1.0, off(0.09)).normalized()
				var looks := Vector3(off(0.55), 0.0, side).normalized()
				var from := Vector3(x, high - 0.03 - off(0.02), z + side * 0.05) - hangs * size
				if rng.randf() < split:
					_split_fish(from, hangs, looks, size, "smoked" if is_smoked else "dried", 0.02)
				else:
					# Whole ones are tied by their tails, two and two.
					_fish(from, hangs, looks, size, "smoked" if is_smoked else "perch", off(0.05), 0.02)
					var other := size * rng.randf_range(0.75, 1.1)
					var falls := (hangs + Vector3(off(0.12), 0, 0)).normalized()
					_fish(Vector3(x + off(0.03), high - 0.03, z - side * 0.05) - falls * other, falls, looks, other, "smoked" if is_smoked else "roach", off(0.05), 0.02)
				ring(ROPE, Vector3(x, high, z), 0.045, 0.006, Vector3.RIGHT)
			x += size * rng.randf_range(0.42, 0.75)


# -- Reed and rushes --------------------------------------------------------------------------------

## A sheaf of reed from [param foot] to [param top], bound twice, with its plumes.
func _sheaf(foot: Vector3, top: Vector3, thick: float, plumes := true, name := HAY, sides := 9) -> void:
	var way := (top - foot).normalized()
	var long := foot.distance_to(top)
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	for one: Vector2 in [Vector2(0.0, 1.1), Vector2(0.16, 0.92), Vector2(0.22, 0.86), Vector2(0.45, 0.98), Vector2(0.62, 0.8), Vector2(0.8, 0.86), Vector2(0.97, 0.7)]:
		# In a heap one sees less of it.
		if sides < 9 and one.x in [0.16, 0.45, 0.8]:
			continue
		path.append(foot + way * long * one.x + off3(thick * 0.12))
		radii.append(thick * one.y * rng.randf_range(0.93, 1.07))
	pole(name, path, Array(radii), sides, true)
	for t: float in [0.2, 0.62] if sides >= 9 else [0.2]:
		ring(ROPE, foot.lerp(top, t) + off3(0.01), thick * 0.88, 0.012, way + off3(0.1))
	if plumes:
		tuft(name, foot.lerp(top, 0.93), way, long * 0.2, 16, thick * 0.9)


## Sheaves on end that lean together, as they stand to dry: "count" of them, "high" metres.
func _reed_tent(how: Dictionary) -> void:
	var count: int = how.get("count", rng.randi_range(5, 8))
	var high: float = how.get("high", 2.1)
	var turn := rng.randf() * TAU
	var wide := 0.36 + 0.05 * count
	for i in count:
		turn += TAU / count * rng.randf_range(0.72, 1.26)
		var foot := Vector3(cos(turn), 0, sin(turn)) * wide * rng.randf_range(0.86, 1.2)
		_sheaf(foot - UP * 0.03, Vector3(foot.x * 0.12, high * rng.randf_range(0.9, 1.08), foot.z * 0.12) + off3(0.08), rng.randf_range(0.11, 0.165))
	if _is_off(2.0):
		# One has had enough.
		var way := Vector2.from_angle(rng.randf() * TAU)
		_sheaf(Vector3(way.x, 0.12, way.y) * (wide + 0.35), Vector3(way.x + way.y * 1.4, 0.12, way.y - way.x * 1.4) * (wide + 0.5), 0.13)
	solid_round(UP * -0.05, wide * 1.7, high * 0.8)


## Sheaves on a heap, all one way: "long" as they are, "wide" and "high" the heap.
func _reed_stack(how: Dictionary) -> void:
	var long: float = how.get("long", 2.1)
	var wide: float = how.get("wide", 2.4)
	var high: float = how.get("high", 1.0)
	for z: float in [-0.3, 0.32]:
		stick(Vector3(-wide / 2.0, 0.06, z * long), Vector3(wide / 2.0, 0.07, z * long), 0.07)
	var y := 0.24
	var row := 0
	while y < high + 0.1:
		var half := wide / 2.0 * (1.0 - 0.32 * y / maxf(high, 0.1))
		var x := -half + 0.1 * (row % 2)
		while x < half:
			var thick := rng.randf_range(0.11, 0.15)
			var turned := 1.0 if row % 2 == 0 else -1.0
			_sheaf(Vector3(x + off(0.03), y + off(0.025), -turned * long / 2.0 + off(0.14)), Vector3(x + off(0.06), y + off(0.04), turned * long / 2.0 + off(0.14)), thick, rng.randf() < 0.3, HAY, 6)
			x += thick * 1.85
		y += 0.215
		row += 1
	solid(UP * high * 0.45, Vector3(wide * 0.96, high + 0.2, long * 0.92))


## Rushes spread out to dry, green on one side and gold on the other.
func _rushes(how: Dictionary) -> void:
	var long: float = how.get("long", 2.6)
	var x := -long / 2.0
	var green := RUSH_GREEN
	while x < long / 2.0:
		var deep := rng.randf_range(0.85, 1.15)
		var share := smoothstep(-0.4, 0.4, x / long + off(0.06))
		var foot := Vector3(x, 0.02, -deep / 2.0 + off(0.1))
		tint(green.lerp(RUSH_GOLD, share), func() -> void:
			for i in 5:
				pole(MATTE, PackedVector3Array([foot + Vector3(off(0.05), 0.006 * i, 0), foot + Vector3(off(0.07), 0.02 + 0.006 * i, deep * 0.5), foot + Vector3(off(0.11), 0.004 * i, deep)]), [0.009, 0.005], 4, false), 0.2)
		x += rng.randf_range(0.05, 0.1)


# -- What only one household has --------------------------------------------------------------------

## A roof on four posts, as high as one's waist, for learning on: half of it is thatched, and one sees with whose hands.
func _teaching_roof(_how: Dictionary) -> void:
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			stick(Vector3(x * 1.15 + off(0.05), -0.45, z * 0.85), Vector3(x * 1.1, 0.72 + off(0.03), z * 0.82), 0.05, 0.045)
		for z: float in [-1.0, 1.0]:
			stick(Vector3(x * 1.12, 0.62, z * 1.02), Vector3(x * 1.12, 1.5, -z * 0.03), 0.035, 0.03)
	stick(Vector3(-1.32, 1.47, 0), Vector3(1.32, 1.5, 0), 0.04, 0.035)
	for z: float in [-1.0, 1.0]:
		for i in 4:
			var t := i / 3.6 + off(0.03)
			stick(Vector3(-1.32, lerpf(0.7, 1.4, t), z * lerpf(0.95, 0.1, t)), Vector3(1.32, lerpf(0.71, 1.42, t), z * lerpf(0.95, 0.1, t)), 0.02, 0.017)
	_at_place(Transform3D(Basis.IDENTITY, Vector3(-0.35, 0, 0)), func() -> void: thatch(Vector2(1.0, 1.12), func(at: Vector2) -> float: return 1.68 - 0.84 * sqrt(at.y * at.y + 0.01) + 0.03 * sin(at.x * 7.0) + 0.03 * sin(at.y * 11.0 + at.x * 4.0), 0.2))
	for i in 3:
		_sheaf(Vector3(0.84 + 0.13 * i, 1.0, 0.98), Vector3(0.84 + 0.13 * i, 1.62, 0.12), 0.07, false)
	solid(UP * 0.75, Vector3(2.5, 1.7, 1.9))


## A pair of scales on which one could weigh a cow.
func _scale(_how: Dictionary) -> void:
	beam(Vector3(0, -0.5, 0), Vector3(0, 2.35, 0), 0.2, 0.2)
	for x: float in [-1.0, 1.0]:
		beam(Vector3(x * 0.75, 0.06, 0), Vector3(x * 0.06, 0.8, 0), 0.12, 0.12)
	beam(Vector3(-0.95, 0.06, 0), Vector3(0.95, 0.06, 0), 0.18, 0.16, UP)
	var tilt := 0.07
	beam(Vector3(-1.35, 2.2 + tilt * 1.35, 0.14), Vector3(1.35, 2.2 - tilt * 1.35, 0.14), 0.13, 0.09)
	lathe(IRON, Vector3(0, 2.2, 0.05), [Vector2(0.06, 0.0), Vector2(0.06, 0.2), Vector2(0.0, 0.2)], 10, Vector3.BACK)
	for x: float in [-1.0, 1.0]:
		var hook := Vector3(x * 1.3, 2.14 - x * tilt * 1.3, 0.14)
		var down := 0.34 - x * tilt * 1.3
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			rope(hook, Vector3(hook.x + corner.x * 0.42, down, 0.14 + corner.y * 0.4), 0.011, 0.0, IRON)
		for i in 4:
			board(BOARDS, Vector3(hook.x - 0.46, down, 0.14 + (i - 1.5) * 0.22), Vector3(hook.x + 0.46, down, 0.14 + (i - 1.5) * 0.22), 0.21, 0.04, Vector3.BACK)
		solid(Vector3(hook.x, down - 0.1, 0.14), Vector3(0.95, 0.3, 0.9))
	for i in 3:
		lathe(IRON, Vector3(1.12 + 0.2 * i, 0.27, 0.05 + 0.17 * (i % 2)), [Vector2(0.0, 0.0), Vector2(0.09, 0.0), Vector2(0.075, 0.15), Vector2(0.03, 0.18), Vector2(0.0, 0.2)], 9)
	solid(UP * 1.1, Vector3(0.26, 2.4, 0.26))
	solid(UP * 0.1, Vector3(1.9, 0.3, 0.24))


## Jars with a cloth over them, on a shelf in the shade: one knows what is in them by how nobody asks. "count".
func _jars(how: Dictionary) -> void:
	var count: int = how.get("count", 7)
	var long := count * 0.13 + 0.3
	board(BOARDS, Vector3(-long / 2.0, 0.55, 0), Vector3(long / 2.0, 0.55, 0), 0.28, 0.035, Vector3.BACK)
	board(BOARDS, Vector3(-long / 2.0, 0.2, 0), Vector3(long / 2.0, 0.21, 0), 0.28, 0.035, Vector3.BACK)
	for x: float in [-1.0, 1.0]:
		beam(Vector3(x * long * 0.44, -0.3, 0), Vector3(x * long * 0.44, 0.55, 0), 0.24, 0.045, Vector3.RIGHT)
	var x := -long / 2.0 + 0.14
	for i in count:
		var size := rng.randf_range(0.8, 1.25)
		var foot := Vector3(x, 0.57 if i % 3 != 2 else 0.225, off(0.05))
		tint(GLASS.lightened(0.25), func() -> void: lathe(SHINY, foot, [Vector2(0.0, 0.0), Vector2(0.055 * size, 0.0), Vector2(0.058 * size, 0.13 * size), Vector2(0.042 * size, 0.165 * size), Vector2(0.045 * size, 0.18 * size), Vector2(0.0, 0.18 * size)], 10))
		tint(LINEN, func() -> void: lathe(MATTE, foot + UP * 0.165 * size, [Vector2(0.07 * size, -0.025), Vector2(0.05 * size, 0.012), Vector2(0.0, 0.022)], 9))
		x += rng.randf_range(0.1, 0.15)
	solid(UP * 0.3, Vector3(long, 0.65, 0.3))


## A pond: still water in a rim of mud, "wide" metres and "deep" the other way, with a "ramp" for who has short legs. It lies in the ground, and one wades through it.
func _pond(how: Dictionary) -> void:
	var half := Vector2(how.get("wide", 4.0), how.get("deep", 3.0)) / 2.0
	var chance := rng.randf() * 9.0
	# What is much longer than it is wide was not dug but worn or cut, and bends.
	var bends := 0.13 * half.y * clampf(half.y / half.x - 1.7, 0.0, 1.0)
	# The water's edge at that turn, or so many metres outside it.
	var rim := func(turn: float, out: float) -> Vector3:
		var wide := 1.0 + 0.1 * sin(turn * 2.0 + chance) + 0.07 * sin(turn * 3.0 + chance * 2.0) + 0.04 * sin(turn * 7.0 + chance)
		var at := Vector3(cos(turn) * half.x, 0, sin(turn) * half.y) * wide + Vector3(cos(turn) / half.x, 0, sin(turn) / half.y).normalized() * out
		return at + Vector3.RIGHT * bends * (cos(at.z / half.y * 2.0 + 0.4) + 0.35 * sin(at.z / half.y * 5.0 + chance))
	const SIDES := 40
	const WET := 0.03
	var on := skin.surface(WATER)
	var around := PackedInt32Array()
	for i in SIDES:
		var turn := TAU * i / SIDES
		around.append(on.add(rim.call(turn, 0.04) + UP * WET, UP, Vector3.RIGHT, Vector2(cos(turn), sin(turn)), 0.0))
	# In strips across it: the middle of what bends can lie outside of it.
	for k in range(1 - SIDES / 4, SIDES / 4 + 1):
		var right := [around[posmod(k - 1, SIDES)], around[posmod(k, SIDES)]]
		var left := [around[posmod(SIDES / 2 - k + 1, SIDES)], around[posmod(SIDES / 2 - k, SIDES)]]
		if right[0] != left[0]:
			skin._three(on, right[0], right[1], left[0], UP)
		if right[1] != left[1]:
			skin._three(on, right[1], left[1], left[0], UP)
	# The mud goes round all of it, from under the water into the ground.
	var mud := skin.surface(SOIL)
	var own := skin.piece()
	var rows: Array[PackedInt32Array] = []
	for part: Vector2 in [Vector2(-0.12, WET - 0.06), Vector2(0.05, WET + 0.035), Vector2(0.17, WET + 0.03), Vector2(0.4, -0.16)]:
		var row := PackedInt32Array()
		for i in SIDES + 1:
			var turn := TAU * (i % SIDES) / SIDES
			var high := part.y + 0.022 * sin(turn * 5.0 + chance) * sin(turn * 11.0) * float(part.y > 0.0)
			var at: Vector3 = rim.call(turn, part.x * (1.0 + 0.35 * sin(turn * 4.0 + chance * 3.0) * float(part.x > 0.1)))
			var out := (at - (rim.call(turn, 0.0) as Vector3)).normalized() * signf(part.x)
			row.append(mud.add(at + UP * high, (UP + out * (part.x - 0.1) * 1.6).normalized(), Vector3.RIGHT, Vector2(at.x, at.z) / float(HouseSkin.TILES[SOIL.get_file()]), 0.0, own))
		rows.append(row)
	for i in rows.size() - 1:
		for k in SIDES:
			skin._two(mud, [rows[i][k], rows[i][k + 1], rows[i + 1][k + 1], rows[i + 1][k]], UP)
	# And stones and clods lie in that, here a few together and there none.
	var gone := rng.randf_range(0.0, 0.5)
	var last: Vector3 = rim.call(0.0, 0.0)
	covers = Rect2(last.x, last.z, 0, 0)
	for i in range(1, 121):
		var turn := TAU * i / 120.0
		var at: Vector3 = rim.call(turn, 0.0)
		covers = covers.expand(Vector2(at.x, at.z))
		gone -= at.distance_to(last)
		if gone < 0.0:
			var way := (at - last).normalized()
			lump(SOIL if rng.randf() < 0.45 else STONE, rim.call(turn, 0.09 + off(0.06)) + UP * 0.02, Vector3(rng.randf_range(0.2, 0.52), rng.randf_range(0.1, 0.2), rng.randf_range(0.18, 0.36)), 0.06, 0.03, Basis(UP, atan2(-way.z, way.x) + off(0.5)))
			gone = rng.randf_range(0.3, 0.65) if rng.randf() < 0.7 else rng.randf_range(0.8, 1.5)
		last = at
	if how.get("ramp", false):
		board(BOARDS, Vector3(0, 0.05, half.y * 0.6), Vector3(0.1, 0.16, half.y + 0.75), 0.42, 0.04, Vector3.RIGHT)
		for i in 5:
			board(BOARDS, Vector3(-0.17, 0.09 + 0.02 * i, half.y * 0.68 + 0.2 * i), Vector3(0.24, 0.09 + 0.02 * i, half.y * 0.68 + 0.2 * i), 0.03, 0.03, Vector3.BACK)


## Boxes for ducks to lay in, in rows, with a number on each: "count" next to each other, "rows" on each other.
func _nest_boxes(how: Dictionary) -> void:
	var count: int = how.get("count", 4)
	var rows: int = how.get("rows", 2)
	var number: int = how.get("first", 1)
	for row in rows:
		var x := -count * 0.21
		for i in count:
			var foot := Vector3(x + 0.21, 0.16 + 0.42 * row, off(0.02))
			var turned := Basis(UP, off(0.03))
			for side: Array in [[Vector3(-0.19, 0.19, 0), Vector3(0.022, 0.38, 0.42)], [Vector3(0.19, 0.19, 0), Vector3(0.022, 0.38, 0.42)], [Vector3(0, 0.19, -0.2), Vector3(0.38, 0.38, 0.022)], [Vector3(0, 0.01, 0), Vector3(0.38, 0.022, 0.42)], [Vector3(0, 0.4, 0.02), Vector3(0.44, 0.024, 0.5)]]:
				box(BOARDS, foot + turned * (side[0] as Vector3), side[1], turned)
			box(BOARDS, foot + Vector3(0, 0.07, 0.2), Vector3(0.38, 0.12, 0.022), turned)
			dark(foot + Vector3(0, 0.2, -0.155), Vector3(0.34, 0.33, 0.06))
			# A nest, with a hollow in it. It comes up over the front board, but not through it: that has the number on it (#577).
			heap(STRAW, foot + Vector3(0, 0.02, 0.01), [Vector2(0.14, 0.0), Vector2(0.15, 0.08), Vector2(0.135, 0.13), Vector2(0.1, 0.155), Vector2(0.05, 0.145), Vector2(0.0, 0.135)], 0.22, 14, Vector3(1.15, 1.0, 1.0))
			say(str(number), Transform3D(turned, foot + Vector3(0, 0.07, 0.215)), Vector2(0.38, 0.12), 0.064, "brush", "paint")
			number += 1
			x += 0.43
	for x: float in [-1.0, 1.0]:
		beam(Vector3(x * count * 0.19, -0.3, 0), Vector3(x * count * 0.19, 0.16, 0), 0.08, 0.34, Vector3.BACK)
	solid(UP * (0.05 + 0.21 * rows), Vector3(count * 0.44, 0.45 * rows + 0.3, 0.5))


## Fishing rods that lean in a fork, of which one is used: "count".
func _fishing_rods(how: Dictionary) -> void:
	var count: int = how.get("count", 9)
	var wide := count * 0.085
	for x: float in [-1.0, 1.0]:
		stick(Vector3(x * wide, -0.2, 0), Vector3(x * wide, 1.12, 0), 0.03, 0.025)
		solid_round(Vector3(x * wide, 0, 0), 0.07, 1.1)
	stick(Vector3(-wide - 0.06, 1.06, 0.02), Vector3(wide + 0.06, 1.1, 0.02), 0.022, 0.02)
	for i in count:
		var x := -wide + (i + 0.7) * 2.0 * wide / count + off(0.03)
		var long := rng.randf_range(2.5, 3.6)
		stick(Vector3(x + off(0.03), 0.01, 0.42 + off(0.05)), Vector3(x + off(0.16), long * 0.93, 0.42 - long * 0.37), 0.014, 0.004, TIMBER, 5, 1.4)


## A post with an arm, for barrels: over the water, or over a cart.
func _hoist(how: Dictionary) -> void:
	var high: float = how.get("high", 3.0)
	var out: float = how.get("out", 1.5)
	beam(Vector3(0, -0.4, 0), Vector3(0, high, 0), 0.2, 0.19)
	beam(Vector3(0, high - 0.12, -0.5), Vector3(0, high - 0.02, out + 0.15), 0.17, 0.15, UP)
	beam(Vector3(0, high - 1.0, 0.06), Vector3(0, high - 0.16, out * 0.62), 0.12, 0.12, Vector3.RIGHT)
	_solid_wheel(Vector3(0, high - 0.24, out), 0.13, 0.06)
	rope(Vector3(0, high - 0.24, out + 0.13), Vector3(0.02, 1.0, out + 0.12), 0.015)
	rope(Vector3(0, high - 0.24, out - 0.13), Vector3(0.06, 1.15, 0.12), 0.015, 0.06)
	for k in 3:
		ring(ROPE, Vector3(0, 1.08 + 0.03 * k, 0), 0.14, 0.015, UP + off3(0.2))
	pole(IRON, PackedVector3Array([Vector3(0.02, 1.0, out + 0.12), Vector3(0.02, 0.9, out + 0.12), Vector3(0.05, 0.84, out + 0.15), Vector3(0.02, 0.8, out + 0.19), Vector3(-0.02, 0.85, out + 0.2)]), [0.012, 0.008], 6)
	solid(UP * (high / 2.0 - 0.1), Vector3(0.24, high, 0.24))


## What one makes a noise with when the fog is in, each house its own (docs/towns/reedby.md): "of" "bell", "horn", "pans" or "drum", on a post.
func _fog_voice(how: Dictionary) -> void:
	stick(Vector3(0, -0.5, 0), Vector3(off(0.04), 1.9, off(0.04)), 0.06, 0.05, BARK, 8)
	stick(Vector3(0, 1.72, -0.08), Vector3(0.02, 1.78, 0.52), 0.032, 0.026)
	stick(Vector3(0, 1.3, 0.03), Vector3(0.01, 1.72, 0.3), 0.022, 0.02)
	var at := Vector3(0.02, 1.7, 0.44)
	# What it hangs on is tied round the peg.
	for k in 2:
		ring(ROPE, Vector3(0.017, 1.77, 0.43 + 0.02 * k), 0.032, 0.006, Vector3.BACK + off3(0.1), 1.0, 5)
	rope(at + UP * 0.045, at, 0.007)
	match how.get("of", "bell"):
		"horn":
			# It hangs across the peg as a bow does, on a cord to each side of its middle, its wide end the lower for its weight.
			var path := PackedVector3Array()
			var radii := []
			for i in 10:
				var turn := lerpf(-1.25, 1.2, i / 9.0)
				path.append(at + Vector3(0.245 * sin(turn), -0.13 - 0.19 * cos(turn) - 0.035 * sin(turn), 0.025 * sin(turn * 2.0)))
				radii.append(lerpf(0.012, 0.058, pow(i / 9.0, 1.3)))
			var before := skin.surface(SHINY).vertices.size()
			tint(Color(0.62, 0.5, 0.32), func() -> void: pole(SHINY, path, radii, 10))
			# Dark towards its mouthpiece, as horns are, and hollow at the other end.
			stain(SHINY, before, Color(0.13, 0.09, 0.06), func(there: Vector3) -> float: return 0.85 * (1.0 - smoothstep(-0.24, 0.02, there.x - at.x)))
			var ahead := (path[9] - path[8]).normalized()
			tint(SOOT, func() -> void: _disc(MATTE, path[9] + ahead * 0.003, 0.047, ahead))
			for i: int in [2, 7]:
				rope(at, path[i] + UP * float(radii[i]), 0.006)
				ring(ROPE, path[i], float(radii[i]) + 0.004, 0.006, (path[i + 1] - path[i - 1]).normalized())
		"pans":
			for i in 3:
				rope(at - Vector3(0, 0, 0.13 * i), at - Vector3(off(0.03), 0.2 + 0.09 * i, 0.13 * i), 0.006)
				lathe(IRON, at - Vector3(0, 0.36 + 0.09 * i, 0.13 * i - 0.01), [Vector2(0.0, 0.0), Vector2(0.09 + 0.02 * i, 0.0), Vector2(0.12 + 0.02 * i, 0.05), Vector2(0.1, 0.03), Vector2(0.0, 0.015)], 12, (Vector3.BACK + off3(0.3)).normalized())
		"drum":
			_staves(at - UP * 0.62, 0.36, 0.42, UP, 0.03, TIMBER, false, 0.0)
			tint(Color(0.7, 0.6, 0.44), func() -> void: _disc(MATTE, at - UP * 0.25, 0.21, UP))
			for side: float in [-1.0, 1.0]:
				rope(at, at + Vector3(side * 0.2, -0.28, 0), 0.008)
		_:
			rope(at, at - UP * 0.1, 0.01)
			lathe(BRASS, at - UP * 0.4, [Vector2(0.0, 0.05), Vector2(0.13, 0.0), Vector2(0.17, 0.0), Vector2(0.125, 0.09), Vector2(0.1, 0.2), Vector2(0.07, 0.28), Vector2(0.03, 0.31), Vector2(0.0, 0.31)], 14)
			rope(at - UP * 0.36, at - UP * 0.72, 0.008)
	solid_round(UP * -0.05, 0.14, 1.95)


## Radishes in trays of brass, on rails that can be driven into the sun: "count" trays, of a size for who is half as tall as a human. What grows in them the plot says.
func _tray_rails(how: Dictionary) -> void:
	var count: int = how.get("count", 3)
	var long := 1.0 + count * 0.72
	for z: float in [-0.17, 0.17]:
		var path := PackedVector3Array()
		for i in 7:
			path.append(Vector3((i / 6.0 - 0.5) * long * 1.5, 0.1, z + 0.12 * pow((i / 6.0 - 0.3), 2.0) * long * 0.5))
		pole(BRASS, path, [0.014, 0.014], 6)
		for at: Vector3 in [path[0], path[2], path[4], path[6]]:
			box(TIMBER, Vector3(at.x + off(0.05), 0.03, at.z), Vector3(0.09, 0.13, 0.16), Basis(UP, off(0.2)))
	for i in count:
		var x := (i - (count - 1) / 2.0) * 0.66 + off(0.07)
		for side: Array in [[Vector3(0, 0.2, -0.2), Vector3(0.52, 0.12, 0.015)], [Vector3(0, 0.2, 0.2), Vector3(0.52, 0.12, 0.015)], [Vector3(-0.26, 0.2, 0), Vector3(0.015, 0.12, 0.4)], [Vector3(0.26, 0.2, 0), Vector3(0.015, 0.12, 0.4)]]:
			skin.box(BRASS, Vector3(x, 0, 0) + side[0], Basis.IDENTITY, side[1], HouseSkin.SEEN)
		skin.box(SOIL, Vector3(x, 0.2, 0), Basis.IDENTITY, Vector3(0.5, 0.08, 0.38), HouseSkin.SEEN)
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			lathe(IRON, Vector3(x + corner.x * 0.18, 0.135, corner.y * 0.17 - 0.015), [Vector2(0.0, 0.0), Vector2(0.045, 0.0), Vector2(0.045, 0.03), Vector2(0.0, 0.03)], 10, Vector3.BACK)
	solid(UP * 0.12, Vector3(count * 0.66, 0.3, 0.42))


## A crane with a seat, for who is as tall as a table: a pole, an arm of trusses, and a hook with something on it.
func _crane(_how: Dictionary) -> void:
	for x: float in [-1.0, 1.0]:
		beam(Vector3(x * 0.7, 0.05, -0.75), Vector3(x * 0.12, 0.07, 0.75), 0.14, 0.12, UP)
		beam(Vector3(-x * 0.7, 0.05, 0.75), Vector3(-x * 0.3, 0.05, -0.2), 0.12, 0.1, UP)
	var top := Vector3(0, 2.7, 0)
	beam(Vector3(0, 0.0, 0), top, 0.17, 0.17)
	lathe(BRASS, UP * 0.62, [Vector2(0.09, 0.0), Vector2(0.3, 0.0), Vector2(0.32, 0.05), Vector2(0.3, 0.1), Vector2(0.09, 0.1)], 18)
	var tip := Vector3(0.5, 3.5, 2.5)
	for x: float in [-0.13, 0.13]:
		beam(Vector3(x, 0.95, 0.08), tip + Vector3(x * 0.3, 0, 0), 0.08, 0.07)
	for i in 7:
		var t := (i + 0.7) / 7.6
		var at := Vector3(0, 0.95, 0.08).lerp(tip, t)
		beam(at + Vector3(-0.13 * (1.0 - 0.7 * t), 0, 0), at + Vector3(0.13 * (1.0 - 0.7 * t), 0.02, 0.05), 0.04, 0.035)
	rope(top, tip, 0.014, 0.0, IRON)
	rope(top, Vector3(0, 0.75, -0.6), 0.014, 0.0, IRON)
	rope(tip, Vector3(tip.x, 1.25, tip.z), 0.012)
	pole(IRON, PackedVector3Array([Vector3(tip.x, 1.25, tip.z), Vector3(tip.x, 1.14, tip.z), Vector3(tip.x + 0.05, 1.08, tip.z), Vector3(tip.x + 0.09, 1.14, tip.z)]), [0.014, 0.01], 6)
	board(BOARDS, Vector3(-0.2, 0.86, -0.38), Vector3(0.2, 0.86, -0.38), 0.26, 0.04, Vector3.BACK)
	board(BOARDS, Vector3(-0.18, 1.02, -0.52), Vector3(0.18, 1.02, -0.54), 0.22, 0.03, UP)
	for x: float in [-0.16, 0.16]:
		stick(Vector3(x, 0.7, -0.02), Vector3(x * 1.2, 1.18, -0.14), 0.012, 0.012, BRASS, 6, 0.2)
	solid(UP * 1.3, Vector3(0.36, 2.8, 0.36))
	solid(UP * 0.1, Vector3(1.4, 0.24, 1.5))
	solid(Vector3(0, 0.8, -0.38), Vector3(0.42, 0.5, 0.3))


## Something as tall as a man under a tarpaulin, tied down. One sees a knee in it when one knows: "size".
func _covered(how: Dictionary) -> void:
	var size: float = how.get("size", 1.0)
	var chance := rng.randf() * 9.0
	cloth(func(u: float, v: float) -> Vector4:
		var turn := TAU * u
		var wide := lerpf(0.12, 0.62, pow(v, 0.7)) * (1.0 + 0.2 * exp(-pow((v - 0.42) / 0.12, 2.0)) * (1.0 + cos(turn)))
		wide *= 1.0 + 0.05 * sin(turn * 5.0 + chance) * v + 0.04 * sin(turn * 11.0 + chance) * v
		return Vector4(cos(turn) * wide * size + 0.24 * size * sin(PI * v), (1.72 - 1.7 * v + 0.03 * sin(turn * 6.0 + chance) * v) * size, sin(turn) * wide * size * 0.85, 0.02 * v), 36, 16, Color(how.get("color", "#8d8166")))
	for y: float in [0.5, 1.02]:
		ring(ROPE, Vector3(0.2, y, 0) * size, 0.6 * size * (1.0 if y < 0.7 else 0.84), 0.012, UP + off3(0.12))
	solid_round(Vector3(0.1 * size, 0, 0), 1.0 * size, 1.6 * size)


## Mats of rushes on a line: a wall with a gap to talk through. "long" metres.
func _mats(how: Dictionary) -> void:
	var long: float = how.get("long", 4.4)
	for x: float in [-1.0, 1.0]:
		stick(Vector3(x * long / 2.0, -0.45, 0), Vector3(x * long / 2.0, 1.7, off(0.05)), 0.05, 0.04)
		solid_round(Vector3(x * long / 2.0, 0, 0), 0.11, 1.7)
	rope(Vector3(-long / 2.0, 1.62, 0), Vector3(long / 2.0, 1.6, 0), 0.012, 0.07)
	var x := -long / 2.0 + 0.15
	var gap := rng.randi_range(1, 2)
	var i := 0
	while x < long / 2.0 - 0.7:
		var wide := rng.randf_range(0.72, 1.15)
		var down := rng.randf_range(1.0, 1.4)
		var chance := rng.randf() * 9.0
		cloth(func(u: float, v: float) -> Vector4: return Vector4(x + u * wide, 1.62 - 0.05 * sin(PI * (x + u * wide + long / 2.0) / long) - down * v, 0.03 * sin(u * 4.0 + chance) + 0.05 * v * v, 0.02 * v), 8, 7, RUSH_GOLD.lerp(RUSH_GREEN, rng.randf() * 0.7))
		x += wide + (0.62 if i == gap else rng.randf_range(0.03, 0.1))
		i += 1
