extends "res://tools/plots/plot_lake.gd"
## The Punctual of Reedby (#501; docs/design/plots.md, "The Punctual"): the walking boat that was to be finished three years ago, and what the tinkerers have standing round it. What is true of it is in data/towns/reedby.json
## ("big_thing"), and where it stands in data/plots/reedby_punctual.json.
##
## It "spans" the ground (THINGS in plot_things.gd): it stands upright whatever the land does, and each of its feet and posts goes down to where [member under] says that the ground is there. The bow is to the front.

const REEDBY := "res://data/towns/reedby.json"
const LEG := "res://scripts/world/walking_leg.gd"
const SAILCLOTH := "outside/sail"
## How high the keel is over the ground in its middle, and the deck over the keel.
const KEEL_UP := 3.3
const DECK_UP := 1.75
const DECK := KEEL_UP + DECK_UP
## The stairs: how high and deep a step is at the most, and how wide they are.
const TREAD := Vector2(0.285, 0.29)
const STAIR := 1.05
## Where one steps over its rail, along the boat.
const OVER := Vector2(1.45, 2.75)
const BEFORE_RAIL := 2.34
const CURTAIN := Color(0.4, 0.17, 0.12)
const SAIL := Color(0.42, 0.36, 0.26)
## It has been out in the rain, and nobody polishes it.
const DULL_COPPER := Color(0.34, 0.15, 0.05)

var _reedby: Dictionary


## The form of her hull: of oak, broad, and with more belly than is good for what has to walk.
class Ship extends Hull:
	const HANGS := 0.13

	func _init() -> void:
		super(12.6, 4.5, true)
		deep = 2.35

	func half(t: float) -> float:
		var end := absf(2.0 * t - 1.0) * (0.62 if t < 0.5 else 1.0)
		return wide / 2.0 * pow(maxf(1.0 - pow(end, 2.5), 0.0), 0.7)

	func rail(t: float) -> float:
		return deep * (1.0 + (0.42 if t > 0.5 else 0.2) * pow(absf(2.0 * t - 1.0), 2.4))

	## Between the three beams on which she hangs she has come down a little, as a shelf does.
	func keel(t: float) -> float:
		return (-HANGS * pow(sin(PI * (t - 0.196) / 0.317), 2.0) if t > 0.196 and t < 0.83 else 0.0) + 0.75 * pow(maxf((t - 0.62) / 0.38, 0.0), 2.4) + 0.3 * pow(maxf((0.25 - t) / 0.25, 0.0), 2.0)

	func share_at(z: float) -> float:
		return clampf(z / long + 0.5, 0.0, 1.0)


func _town() -> Dictionary:
	if _reedby.is_empty():
		_reedby = JSON.parse_string(FileAccess.get_file_as_string(REEDBY))
	return _reedby


## How high the ground is there, a little lower than that: for what goes into it.
func _in(x: float, z: float, deep := 0.45) -> Vector3:
	var there := Vector3(x, under.call(Vector2(x, z)), z)
	feet.append(there)
	return there - UP * deep


# -- The boat --------------------------------------------------------------------------------------

## What she stands on, seen from above, with her scaffold; and what has become of her by now (#583). Her deck hangs through in its middle, but no corner of her has sunk, and she doesn't lean: that is what is wrong with her.
const ROOM := Rect2(-3.6, -6.6, 8.6, 14.3)
const BEND := {"years": 14, "built": "hewn", "by": 0.0, "leans": [0.05, 0.0], "sags": 0.17, "ridge": "z"}


## She was built in one winter, of what there was, and has been out in the open since, while people went on working on her. So she is of planks of three ages; what was ready first is the most worn; and what was only to hold for a week still does.
func _punctual(_how: Dictionary) -> void:
	var form := Ship.new()
	structure(ROOM, 6.2, BEND, func() -> void:
		_at_place(Transform3D(Basis.IDENTITY, UP * KEEL_UP), func() -> void:
			_planks(form)
			_bones(form)
			_patches(form)
			_sailcloth(form))
		_deck(form)
		# It was put there by eye, and isn't upright by what it stands on.
		_at_place(Transform3D(Basis.from_euler(Vector3(-0.022, 0.03, 0.04)), Vector3(0.0, DECK - 0.045, CABIN.get_center().y)) * Transform3D(Basis.IDENTITY, Vector3(0.0, -DECK, -CABIN.get_center().y)), _cabin)
		_boiler()
		_helm()
		_walks(form)
		_shores(form)
		part(3, {"built": "scrap"}, func() -> void:
			_scaffold(form)
			_sums())
		_names(form))
	_list()


## Where a strake is not yet there, by its number from the keel: [side, from, to along the boat]. One looks through there at her ribs.
const GAPS := {6: [[1.0, 0.57, 0.8]], 7: [[1.0, 0.5, 0.86], [-1.0, 0.7, 0.9]], 8: [[-1.0, 0.62, 1.0]], 5: [[1.0, 0.63, 0.74]]}
const STRAKES := 10
## Where one strake ends and the next begins, as a share of her side: no two of her planks were sawn equally wide.
const SEAMS := [0.0, 0.115, 0.205, 0.318, 0.395, 0.508, 0.597, 0.702, 0.786, 0.9, 1.0]
## The colours of the boats that her older planks come out of.
const OLD_PAINT := [Color(0.12, 0.2, 0.25), Color(0.38, 0.12, 0.07), Color(0.42, 0.33, 0.14)]


func _planks(form: Ship) -> void:
	for side: float in [-1.0, 1.0]:
		for i in STRAKES:
			var spans: Array[Vector2] = [Vector2(0.0, 1.0)]
			for gap: Array in GAPS.get(i, []):
				if gap[0] == side:
					spans = [Vector2(0.0, gap[1]), Vector2(gap[2], 1.0)]
			for span in spans:
				if span.y - span.x < 0.01:
					continue
				# Two or three planks to a strake, each with its own wood.
				var cuts := PackedFloat32Array([span.x])
				while span.y - cuts[-1] > 0.55:
					cuts.append(cuts[-1] + rng.randf_range(0.27, 0.42))
				cuts.append(span.y)
				for c in cuts.size() - 1:
					var name := BOARDS if i in range(4, STRAKES - 1) else TAR if i < 4 else PAINT
					var lays := func() -> void:
						for inner: bool in [false, true]:
							_strake(form, side, i, cuts[c], cuts[c + 1], BOARDS if inner else name, inner)
					# What wasn't there when they needed it came out of boats that had been broken up, and some of it has been renewed since.
					var luck := rng.randf()
					if name == BOARDS and luck < 0.2:
						var first := skin.surface(BOARDS).vertices.size()
						part(70, {}, lays)
						var turns := rng.randf() * TAU
						stain(BOARDS, first, OLD_PAINT[rng.randi() % OLD_PAINT.size()], func(at: Vector3) -> float: return clampf(0.35 + 0.45 * sin(at.z * 2.1 + turns) * sin(at.z * 5.3 + at.y * 9.0) + 0.2 * sin(at.z * 17.0 + turns), 0.0, 0.7))
					elif luck < 0.42:
						part(1, {}, lays)
					elif i == 4 and luck < 0.7:
						name = TAR
						lays.call()
					else:
						lays.call()
	_stern(form)


func _strake(form: Ship, side: float, i: int, from: float, to: float, name: String, inner: bool) -> void:
	var on := skin.surface(name)
	var tile: float = HouseSkin.TILES[name.get_file()]
	var own := skin.piece()
	var starts := Vector2(rng.randf(), (rng.randi() % 10) / 12.0)
	var ts := PackedFloat32Array([from])
	for k in Hull.PARTS + 1:
		if form.at(k) > from + 0.01 and form.at(k) < to - 0.01:
			ts.append(form.at(k))
	ts.append(to)
	# One in four has come loose at an end.
	var loose := Vector2(0.05 if rng.randf() < 0.13 else 0.0, 0.05 if rng.randf() < 0.13 else 0.0)
	var rows: Array[PackedInt32Array] = []
	for t in ts:
		var row := PackedInt32Array()
		for edge in 2:
			var v := minf(_seam(i + edge, t, side) + 0.01 * edge, 1.0)
			# Each lies over the one below it.
			var out := (0.075 if not inner else 0.0) + (0.03 if edge == 0 else 0.0) * (-1.0 if inner else 1.0) + loose.x * maxf(1.0 - (t - from) / 0.05, 0.0) + loose.y * maxf(1.0 - (to - t) / 0.05, 0.0)
			var at := form.place(t, v, side, out)
			var along := form.place(minf(t + 0.02, 1.0), v, side, out) - form.place(maxf(t - 0.02, 0.0), v, side, out)
			var up := form.place(t, minf(v + 0.05, 1.0), side, out) - form.place(t, maxf(v - 0.05, 0.0), side, out)
			var normal := along.cross(up).normalized() if along.cross(up).length() > 1e-6 else Vector3(side, 0, 0)
			normal *= signf(normal.dot(Vector3(side, -0.4, 0)) + 0.0001) * (-1.0 if inner else 1.0)
			row.append(on.add(at, normal, along.normalized(), starts + Vector2(t * form.long / tile, edge * 0.11), 0.15 if inner else 0.0, own, 0.3 if inner else 0.12))
		rows.append(row)
	for k in rows.size() - 1:
		skin._two(on, [rows[k][0], rows[k + 1][0], rows[k + 1][1], rows[k][1]], on.normals[rows[k][0]] + on.normals[rows[k + 1][1]])


func _seam(i: int, t: float, side: float) -> float:
	return SEAMS[i] + (0.011 * sin(t * 6.1 + i * 2.3 + side) if i > 0 and i < STRAKES else 0.0)


## What was nailed over where she leaked before she had ever been in the water: [side, where along her, up her side, metres along and up, turned, of what].
const PATCHES := [[1.0, 0.3, 0.62, 1.05, 0.62, 0.06, "boards"], [1.0, 0.13, 0.5, 0.6, 0.5, -0.09, "green"], [-1.0, 0.36, 0.56, 1.25, 0.7, -0.05, "boards"], [-1.0, 0.57, 0.42, 0.72, 0.46, 0.12, "tarred"], [-1.0, 0.1, 0.72, 0.55, 0.42, 0.05, "copper"],
		[1.0, 0.68, 0.46, 1.3, 0.34, -0.04, "boards"]]


func _patches(form: Ship) -> void:
	for one: Array in PATCHES:
		var t: float = one[1]
		var v: float = one[2]
		var side: float = one[0]
		var size := Vector2(one[3], one[4])
		var at := form.place(t, v, side, 0.1)
		var along := (form.place(t + 0.03, v, side, 0.1) - form.place(t - 0.03, v, side, 0.1)).normalized()
		var up := (form.place(t, v + 0.08, side, 0.1) - form.place(t, v - 0.08, side, 0.1)).slide(along).normalized()
		var turned := Basis(along, up, along.cross(up)).orthonormalized() * Basis(Vector3.BACK, one[5])
		if one[6] in ["copper", "green"]:
			# It has been out in the rain: brown, or green by now.
			tint(Color(0.15, 0.085, 0.05) if one[6] == "copper" else Color(0.13, 0.2, 0.17), func() -> void:
				lump(MATTE, at, Vector3(size.x, size.y, 0.05), 0.02, 0.008, turned)
				lump(MATTE, at + turned * Vector3(size.x * 0.42, size.y * -0.3, 0.015 * side), Vector3(size.x * 0.5, size.y * 0.6, 0.05), 0.02, 0.008, turned * Basis(Vector3.BACK, 0.2)))
			continue
		part(2, {}, func() -> void:
			var rows := maxi(2, roundi(size.y / 0.2))
			for i in rows:
				var y := size.y * ((i + 0.5) / rows - 0.5)
				box(TAR if one[6] == "tarred" else BOARDS, at + turned * Vector3(off(0.12), y, 0.0), Vector3(size.x * rng.randf_range(0.75, 1.1), size.y / rows + 0.012, 0.045), turned * Basis(Vector3.BACK, off(0.03)))
			for x: float in [-0.3, 0.33]:
				box(BOARDS, at + turned * Vector3(size.x * x, off(0.03), 0.035 * signf((turned.z * side).x)), Vector3(0.11, size.y * 1.12, 0.035), turned * Basis(Vector3.BACK, off(0.06)), 1))


## Where planks are missing on the side of the lake, a sail of somebody keeps the rain out. It is tied to her rail, and one corner of it has come loose.
func _sailcloth(form: Ship) -> void:
	const MANY := Vector2i(16, 9)
	var first := Vector2(0.685, 0.855)
	var on := skin.surface(SAILCLOTH)
	for looks: float in [-1.0, 1.0]:
		var own := skin.piece()
		var rows: Array[PackedInt32Array] = []
		for j in MANY.y + 1:
			var row := PackedInt32Array()
			for i in MANY.x + 1:
				var here := func(u: float, v: float) -> Vector3:
					var t := lerpf(first.x, first.y, u) + 0.008 * sin(v * 5.0)
					var falls := v * (0.47 + 0.05 * sin(u * 8.0) - 0.2 * pow(u, 5.0))
					return form.place(t, clampf(1.0 - falls, 0.0, 1.0), -1.0, 0.17 + 0.03 * sin(u * 21.0) * (0.3 + v) + 0.16 * pow(u, 6.0) * v) + UP * 0.07 * (1.0 - v) * (1.0 - 0.9 * absf(sin(u * PI * 4.0)))
				var u := float(i) / MANY.x
				var v := float(j) / MANY.y
				var at: Vector3 = here.call(u, v)
				var along: Vector3 = (here.call(u + 0.02, v) - here.call(u - 0.02, v)).normalized()
				var normal: Vector3 = along.cross(here.call(u, v + 0.02) - here.call(u, v - 0.02)).normalized()
				normal *= signf(normal.dot(Vector3(-1.0, 0.0, 0.0)) + 0.0001) * looks
				row.append(on.add(at + normal * 0.004, normal, along, Vector2(u * 2.1, v * 1.5), 0.0, own, 0.15))
			rows.append(row)
		for j in MANY.y:
			for i in MANY.x:
				skin._two(on, [rows[j][i], rows[j][i + 1], rows[j + 1][i + 1], rows[j + 1][i]], on.normals[rows[j][i]] + on.normals[rows[j + 1][i + 1]])
	for k in 5:
		var t := lerpf(first.x, first.y, k / 4.0)
		ring(ROPE, form.place(t, 1.0, -1.0, 0.07) + UP * 0.02, 0.13, 0.013, Vector3(off(0.3), off(0.1), 1.0).normalized(), 0.9, 5)
	# A batten over its lower half, or the wind would have it.
	part(2, {}, func() -> void:
		board(BOARDS, form.place(first.x - 0.01, 0.71, -1.0, 0.22), form.place(first.y - 0.04, 0.685, -1.0, 0.23), 0.1, 0.035))


## What was put under her "for the night" when she began to hang through: a trunk with a fork under her keel, and another against her stern.
func _shores(form: Ship) -> void:
	part(4, {"built": "scrap"}, func() -> void:
		var z := 2.2
		var keel := KEEL_UP + form.keel(form.share_at(z)) - 0.24
		var foot := _in(0.16, z)
		var head := Vector3(-0.04, keel - 0.14, z + 0.05)
		stick(foot, head, 0.17, 0.13, BARK, 9, 0.9)
		for side: float in [-1.0, 1.0]:
			stick(head - UP * 0.3, Vector3(head.x + side * 0.27, keel + 0.3, z + off(0.05)), 0.1, 0.07, BARK, 7, 0.6)
		for i in 2:
			box(BOARDS, Vector3(off(0.04), keel - 0.03 - 0.06 * i, z + 0.04), Vector3(0.5 - 0.08 * i, 0.055, 0.3), Basis(UP, off(0.35)))
		solid_round(Vector3(0.1, foot.y, z), 0.34, keel - foot.y)
		var at := form.place(0.0, 0.52, 1.0, 0.0)
		var top := Vector3(0.5, KEEL_UP + at.y, at.z - 0.2)
		foot = _in(0.95, top.z - 0.85)
		stick(foot, top, 0.12, 0.09, BARK, 8, 0.9)
		board(BOARDS, top + Vector3(-0.55, 0.02, 0.05), top + Vector3(0.6, -0.03, 0.05), 0.24, 0.07)
		solid((foot + top) / 2.0, Vector3(0.2, foot.distance_to(top), 0.2), Basis(Quaternion(UP, (top - foot).normalized()))))


func _stern(form: Ship) -> void:
	const ROWS := 8
	for looks: float in [-1.0, 1.0]:
		var before := PackedVector3Array()
		for i in ROWS + 1:
			var row := PackedVector3Array()
			for side: float in [-1.0, 1.0]:
				row.append(form.place(0.0, float(i) / ROWS, side, 0.06) + Vector3(0, 0, looks * 0.035))
			if i > 0:
				var name := PAINT if i == ROWS else BOARDS if i > 3 else TAR
				var on := skin.surface(name)
				var own := skin.piece()
				var starts := rng.randf()
				var four := []
				for at: Vector3 in [before[0], before[1], row[1], row[0]]:
					four.append(on.add(at, Vector3(0, 0, looks), Vector3.RIGHT, Vector2(at.x / 1.9 + starts, at.y / 1.9), 0.0, own, 0.2))
				skin._two(on, four, Vector3(0, 0, looks))
			before = row


## What her planks are nailed to: a keel, two posts, and ribs, which still stand out over her rail where nobody has sawn them off.
func _bones(form: Ship) -> void:
	var keel := PackedVector3Array()
	for k in Hull.PARTS + 1:
		keel.append(Vector3(0, form.keel(form.at(k)) - 0.1, form.along(form.at(k), 0.0)))
	skin.timber(TIMBER, keel, 0.26, 0.3, UP, 0.0, HouseSkin.SEEN, 0.0)
	for t: float in [1.0, 0.0]:
		var post := PackedVector3Array()
		for k in 7:
			var v := k / 6.0
			post.append(Vector3(0, form.place(t, v, 1.0, 0.0).y + (0.55 if t > 0.5 else 0.12) * float(k == 6) - 0.15 * float(k == 0), form.along(t, v) + (0.07 if t > 0.5 else -0.09)))
		skin.timber(TIMBER, post, 0.2, 0.26, Vector3.BACK, 0.0, HouseSkin.SEEN, 0.0)
	for side: float in [-1.0, 1.0]:
		var rail := PackedVector3Array()
		for k in Hull.PARTS + 1:
			rail.append(form.place(form.at(k), 1.0, side, 0.05) + UP * 0.03)
		skin.timber(TIMBER, rail, 0.17, 0.09, UP, 0.0, HouseSkin.SEEN, 0.0)
		for k in 15:
			var t := (k + 0.8) / 15.6 + off(0.006)
			var rib := PackedVector3Array()
			for j in 7:
				rib.append(form.place(t, j / 6.0, side, -0.07))
			if t > 0.52 and (t < 0.57 or t > 0.73) and k % 3 != 1:
				rib.append(rib[-1] + UP * rng.randf_range(0.15, 0.6) + Vector3(off(0.03), 0, off(0.03)))
			pole(TIMBER, rib, [0.085, 0.06], 5)


func _deck(form: Ship) -> void:
	# The boards, each as long as there is room for it.
	var x := -2.05
	while x < 2.1:
		var wide := rng.randf_range(0.17, 0.25)
		var here := x + wide / 2.0
		var ends := Vector2(0.02, 0.02)
		for t in 60:
			if form.within(0.02 + t * 0.0163, DECK_UP) > absf(here) + wide / 2.0 + 0.03:
				if ends.x < 0.03:
					ends.x = 0.02 + t * 0.0163
				ends.y = 0.02 + t * 0.0163
		var z := (ends.x - 0.5) * form.long
		var end := (ends.y - 0.5) * form.long
		while z < end - 0.1:
			var to := minf(z + rng.randf_range(2.2, 4.4), end)
			if end - to < 0.8:
				to = end
			var from := z
			_or_newer(5.0, func() -> void: skin.box(BOARDS, Vector3(here, DECK - 0.03 + off(0.007), (from + to) / 2.0), Basis(UP, off(0.002)), Vector3(wide - rng.randf_range(0.008, 0.02), 0.06, to - from - rng.randf_range(0.01, 0.03)), HouseSkin.SEEN, 0.0, 2))
			z = to
		x += wide
	for i in 9:
		var z := lerpf(-5.9, 5.0, i / 8.0)
		var half := form.within(form.share_at(z), DECK_UP - 0.1)
		beam(Vector3(-half, DECK - 0.15, z), Vector3(half, DECK - 0.15, z), 0.14, 0.18)
	# What one stands on, and what keeps one there.
	var at := PackedFloat32Array()
	for k in Hull.PARTS + 1:
		at.append((form.at(k) - 0.5) * form.long)
	for more in [OVER.x, OVER.y]:
		at.append(more)
	at.sort()
	for i in at.size() - 1:
		var z := Vector2(at[i], at[i + 1])
		if z.y - z.x < 0.02:
			continue
		var halves := Vector2(form.within(form.share_at(z.x), DECK_UP), form.within(form.share_at(z.y), DECK_UP))
		var wide := maxf(halves.x, halves.y)
		solid(Vector3(0, DECK - 0.15, (z.x + z.y) / 2.0), Vector3(wide * 2.0, 0.3, z.y - z.x))
		var keel := KEEL_UP + form.keel(form.share_at((z.x + z.y) / 2.0))
		solid(Vector3(0, (keel + DECK - 0.3) / 2.0, (z.x + z.y) / 2.0), Vector3(wide * 1.5, DECK - 0.3 - keel, z.y - z.x))
		for side: float in [-1.0, 1.0]:
			var is_over := side > 0.0 and z.x > OVER.x - 0.01 and z.y < OVER.y + 0.01
			var from := Vector3(side * (halves.x + 0.06), 0, z.x)
			var to := Vector3(side * (halves.y + 0.06), 0, z.y)
			var high := KEEL_UP + form.rail(form.share_at((z.x + z.y) / 2.0)) + 0.06 - DECK if is_over else maxf(1.05, KEEL_UP + form.rail(form.share_at((z.x + z.y) / 2.0)) - DECK)
			solid((from + to) / 2.0 + UP * (DECK + high / 2.0 - 0.1), Vector3(0.14, high + 0.2, from.distance_to(to) + 0.08), Basis(UP, atan2(to.x - from.x, to.z - from.z)))
	var back := KEEL_UP + form.rail(0.0) - DECK
	solid(Vector3(0, DECK + 0.5, -form.long / 2.0), Vector3(3.6, maxf(1.0, back) + 0.3, 0.16))
	solid(Vector3(0, DECK + 0.7, form.long / 2.0 - 0.25), Vector3(1.1, 1.7, 0.2))
	# A rail over hers, where she is low: of what there was.
	for side: float in [-1.0, 1.0]:
		var posts := PackedVector3Array()
		for z: float in [-5.9, -4.3, -2.5, -0.9, 0.5, OVER.x - 0.05, OVER.y + 0.05, 3.9]:
			if side < 0.0 and z == OVER.x - 0.05:
				z = 2.1
			elif side < 0.0 and z == OVER.y + 0.05:
				continue
			var foot := form.place(form.share_at(z + off(0.08)), 1.0, side, 0.0) + UP * KEEL_UP
			var top := Vector3(foot.x + side * 0.02, maxf(DECK + 1.0, foot.y + 0.14) + off(0.03), foot.z)
			stick(foot - UP * 0.15, top + UP * 0.05, 0.045, 0.04, TIMBER, 6, 0.4)
			posts.append(top)
		for i in posts.size() - 1:
			if absf(posts[i].z - OVER.x) < 0.1 and side > 0.0:
				continue
			if i in [1, 3]:
				rope(posts[i], posts[i + 1], 0.022, 0.07)
			else:
				stick(posts[i] + (posts[i] - posts[i + 1]).normalized() * 0.12, posts[i + 1] + (posts[i + 1] - posts[i]).normalized() * 0.1, 0.042, 0.035, BARK, 6)
	# A hatch nobody has needed yet, and what was put down on it.
	box(TIMBER, Vector3(0.1, DECK + 0.09, 4.25), Vector3(1.0, 0.18, 0.95))
	for i in 4:
		skin.box(BOARDS, Vector3(-0.28 + 0.255 * i, DECK + 0.2 + off(0.005), 4.25), Basis(UP, off(0.02)), Vector3(0.24, 0.04, 1.06 + off(0.04)), HouseSkin.SEEN, 0.0, 2)
	solid(Vector3(0.1, DECK + 0.11, 4.25), Vector3(1.05, 0.22, 1.05))


# -- Her cabin -------------------------------------------------------------------------------------

const CABIN := Rect2(-1.28, -5.42, 2.56, 2.95)
const CABIN_HIGH := 2.3
const DOOR := Vector2(-0.3, 0.68)
const DOOR_HIGH := 2.08


## It was finished before anything else: number 140. So it has been out in the rain for the longest, and was mended first as well.
func _cabin() -> void:
	var front := CABIN.end.y
	var back := CABIN.position.y
	var left := CABIN.position.x
	var right := CABIN.end.x
	# Each wall: where it begins, along, out, how long, its holes as (along, up), and whether they are windows.
	var walls := [
		[Vector3(left, DECK, front), Vector3.RIGHT, Vector3.BACK, CABIN.size.x, [Rect2(DOOR.x - left, -0.1, DOOR.y - DOOR.x, DOOR_HIGH + 0.1)]],
		[Vector3(left, DECK, back), Vector3.RIGHT, Vector3.FORWARD, CABIN.size.x, [Rect2(0.86, 1.05, 0.82, 0.62)]],
		[Vector3(left, DECK, back), Vector3.BACK, Vector3.LEFT, CABIN.size.y, [Rect2(1.62, 1.08, 0.72, 0.64)]],
		[Vector3(right, DECK, back), Vector3.BACK, Vector3.RIGHT, CABIN.size.y, [Rect2(0.52, 1.1, 0.66, 0.6), Rect2(1.72, 1.07, 0.7, 0.66)]],
	]
	for i in walls.size():
		var from: Vector3 = walls[i][0]
		var along: Vector3 = walls[i][1]
		var out: Vector3 = walls[i][2]
		var long: float = walls[i][3]
		var holes: Array[Rect2] = []
		holes.assign(walls[i][4])
		var is_end := i < 2
		var top := func(s: float) -> float: return CABIN_HIGH + 0.06 + (0.24 * (1.0 - pow(2.0 * s / long - 1.0, 2.0)) if is_end else 0.0)
		# It is so high over the sea of its own, and not over the ground.
		_at_place(Transform3D(Basis.IDENTITY, from), func() -> void:
			skin.clad(PAINT, out * 0.045, along, out, Vector2(-0.05, long + 0.05), 0.0, top, holes)
			skin.wall(BOARDS, Vector3.ZERO, along, -out, Vector2(0.0, long), 0.0, top, holes, [], 0.5, HouseSkin.SEEN)
			for hole in holes:
				_frame(hole, along, out)
				if i > 0:
					_curtains(hole, along, out)
			if i == 2:
				_reboarded(along, out, long))
		if i == 0:
			var hole := holes[0]
			for part: Vector2 in [Vector2(0.0, hole.position.x), Vector2(hole.end.x, long)]:
				solid(from + along * (part.x + part.y) / 2.0 + UP * CABIN_HIGH / 2.0, Vector3(part.y - part.x, CABIN_HIGH, 0.1))
			solid(from + along * hole.get_center().x + UP * (DOOR_HIGH + CABIN_HIGH + 0.2) / 2.0, Vector3(hole.size.x, CABIN_HIGH + 0.2 - DOOR_HIGH, 0.1))
		else:
			solid(from + along * long / 2.0 + UP * CABIN_HIGH / 2.0, Vector3(long if is_end else 0.1, CABIN_HIGH, 0.1 if is_end else long))
	for x: float in [left, right]:
		for z: float in [back, front]:
			beam(Vector3(x, DECK - 0.08, z), Vector3(x, DECK + CABIN_HIGH + 0.03, z), 0.2, 0.2)
	# The roof: boards to a round that nobody measured, tarred, and none as long as the next.
	const BOARDS_OVER := 8
	for i in BOARDS_OVER:
		var half := CABIN.size.x / 2.0 + 0.17
		var xs := Vector2(lerpf(-half, half, float(i) / BOARDS_OVER), lerpf(-half, half, (i + 1.0) / BOARDS_OVER))
		var ys := Vector2(0.27 * (1.0 - pow(xs.x / half, 2.0)), 0.27 * (1.0 - pow(xs.y / half, 2.0)))
		var more := off(0.13)
		skin.box(TAR, Vector3((xs.x + xs.y) / 2.0, DECK + CABIN_HIGH + 0.035 + (ys.x + ys.y) / 2.0, (front + back) / 2.0 + 0.06 + more), Basis(Vector3.BACK, atan2(ys.y - ys.x, xs.y - xs.x)), Vector3(xs.distance_to(Vector2(xs.y, xs.x)) / sqrt(2.0) * 1.06, 0.045, CABIN.size.y + 0.42), HouseSkin.SEEN, 0.0, 2)
	solid(Vector3(0, DECK + CABIN_HIGH + 0.15, (front + back) / 2.0), Vector3(CABIN.size.x + 0.3, 0.3, CABIN.size.y + 0.4))
	_roof_mended(back)
	_berth(left, right, back)
	# A lantern beside the door.
	pole(IRON, PackedVector3Array([Vector3(1.03, DECK + 1.95, front + 0.04), Vector3(1.03, DECK + 1.99, front + 0.24)]), [0.013, 0.013], 5)
	lantern(Vector3(1.03, DECK + 1.68, front + 0.24))
	# The curtain of the door, that is tied back: there is no door yet, but there is a curtain.
	cloth(func(u: float, v: float) -> Vector4:
		var waist := 1.0 - 0.62 * exp(-pow((v - 0.58) / 0.16, 2.0))
		return Vector4(DOOR.x - 0.12 + (0.05 + 0.3 * u) * waist, DECK + lerpf(DOOR_HIGH + 0.06, 0.12, v), front + 0.1 + 0.035 * sin(u * 24.0) * waist, 0.03 * v), 14, 9, CURTAIN)
	stick(Vector3(DOOR.x - 0.2, DECK + DOOR_HIGH + 0.07, front + 0.1), Vector3(DOOR.y + 0.12, DECK + DOOR_HIGH + 0.08, front + 0.1), 0.016, 0.015, BRASS, 6, 0.0)
	rope(Vector3(DOOR.x - 0.11, DECK + 0.9, front + 0.06), Vector3(DOOR.x + 0.03, DECK + 0.89, front + 0.15), 0.016, 0.03)


## On the side where the rain comes from, what was under the window was nailed over with what was left of the deck.
func _reboarded(along: Vector3, out: Vector3, long: float) -> void:
	part(2, {}, func() -> void:
		var y := 0.06
		var ends := [Vector2(-0.05, 2.1), Vector2(0.25, 3.0), Vector2(-0.1, 1.45), Vector2(0.1, 2.62)]
		for one: Vector2 in ends:
			var wide := rng.randf_range(0.19, 0.27)
			board(BOARDS, along * one.x + UP * (y + wide / 2.0 + off(0.015)) + out * 0.1, along * minf(one.y, long + 0.06) + UP * (y + wide / 2.0 + off(0.025)) + out * 0.1, wide, 0.03)
			y += wide + 0.005)


## And on its roof lies a sail, with three boards on it, since it leaked on whoever was asleep there.
func _roof_mended(back: float) -> void:
	var over := func(at: Vector2) -> float: return DECK + CABIN_HIGH + 0.085 + 0.27 * (1.0 - pow(at.x / (CABIN.size.x / 2.0 + 0.17), 2.0)) + 0.012 * sin(at.y * 9.0 + at.x * 6.0)
	_at_place(Transform3D(Basis(UP, 0.07), Vector3(0.0, 0.0, back + 1.15)) , func() -> void: skin.sheet(SAILCLOTH, HouseSkin.lines(-1.3, 0.42, 0.2), HouseSkin.lines(-0.8, 0.85, 0.24), over, true, Callable(), HouseSkin.SEEN))
	part(3, {}, func() -> void:
		for one: Array in [[-1.12, 0.1, 1.9], [-0.42, -0.05, 2.15], [0.3, 0.12, 1.8]]:
			var at := Vector3(one[0], float(over.call(Vector2(one[0], 0.0))) + 0.02, back + 1.15 + one[1])
			var leans := -atan(0.54 * float(one[0]) / pow(CABIN.size.x / 2.0 + 0.17, 2.0))
			box(BOARDS, at, Vector3(0.13, 0.035, one[2]), Basis(Vector3.BACK, leans) * Basis(UP, off(0.05)), 2))


func _frame(hole: Rect2, along: Vector3, out: Vector3) -> void:
	var at := func(s: float, y: float) -> Vector3: return along * s + UP * y + out * 0.05
	var low := maxf(hole.position.y, 0.0)
	for s: float in [hole.position.x - 0.03, hole.end.x + 0.03]:
		beam(at.call(s, low), at.call(s, hole.end.y + 0.06), 0.1, 0.13, out)
	board(TIMBER, at.call(hole.position.x - 0.08, hole.end.y + 0.04), at.call(hole.end.x + 0.08, hole.end.y + 0.04), 0.1, 0.14)
	if hole.position.y > 0.0:
		board(TIMBER, at.call(hole.position.x - 0.1, low - 0.03), at.call(hole.end.x + 0.1, low - 0.03), 0.06, 0.2)
		board(TIMBER, at.call(hole.get_center().x, low), at.call(hole.get_center().x, hole.end.y), 0.035, 0.04, along)


func _curtains(hole: Rect2, along: Vector3, out: Vector3) -> void:
	for side: float in [-1.0, 1.0]:
		cloth(func(u: float, v: float) -> Vector4:
			var narrow := lerpf(0.5, 0.24, smoothstep(0.1, 0.7, v)) + 0.07 * smoothstep(0.7, 1.0, v)
			var s := hole.get_center().x + side * hole.size.x * (0.52 - narrow * u)
			var place := along * s + UP * lerpf(hole.end.y + 0.02, hole.position.y + 0.01, v) - out * (0.05 + 0.022 * sin(u * 19.0))
			return Vector4(place.x, place.y, place.z, 0.01 * v), 9, 5, CURTAIN)


## A bed in which somebody naps, a table, and a teapot that can't slide.
func _berth(left: float, right: float, back: float) -> void:
	var bed := Vector3(left + 0.46, DECK, back + 1.06)
	for z: float in [-0.97, 0.97]:
		box(BOARDS, bed + Vector3(0, 0.3, z), Vector3(0.8, 0.6, 0.05))
	box(BOARDS, bed + Vector3(0.38, 0.26, 0), Vector3(0.045, 0.3, 1.9))
	tint(LINEN, func() -> void:
		lump(MATTE, bed + Vector3(0, 0.33, 0), Vector3(0.74, 0.22, 1.88), 0.08, 0.012)
		lump(MATTE, bed + Vector3(-0.02, 0.48, -0.72), Vector3(0.5, 0.14, 0.32), 0.07, 0.014, Basis(UP, 0.14)))
	tint(Color(0.27, 0.33, 0.36), func() -> void: lump(MATTE, bed + Vector3(0.02, 0.41, 0.25), Vector3(0.8, 0.17, 1.28), 0.08, 0.025, Basis(UP, -0.05)))
	solid(bed + UP * 0.25, Vector3(0.8, 0.5, 1.95))
	# The table, with a rim of brass round where the teapot stands; and that on rings.
	var table := Vector3(right - 0.36, DECK + 0.74, back + 0.72)
	board(BOARDS, table + Vector3(0, 0, -0.52), table + Vector3(0, 0, 0.5), 0.56, 0.04, Vector3.RIGHT)
	for z: float in [-0.42, 0.4]:
		beam(table + Vector3(-0.2, -0.74, z), table + Vector3(-0.2, -0.02, z), 0.06, 0.06)
	solid(table - UP * 0.36, Vector3(0.58, 0.76, 1.04))
	var pot := table + Vector3(0.02, 0.03, 0.2)
	ring(BRASS, pot + UP * 0.1, 0.125, 0.012, UP, 1.0, 5)
	for i in 3:
		var turn := TAU * i / 3.0
		pole(BRASS, PackedVector3Array([pot + Vector3(cos(turn) * 0.13, -0.01, sin(turn) * 0.13), pot + Vector3(cos(turn) * 0.125, 0.1, sin(turn) * 0.125)]), [0.009, 0.009], 5)
	tint(DULL_COPPER, func() -> void:
		lathe(MATTE, pot + UP * 0.02, [Vector2(0.0, 0.0), Vector2(0.06, 0.0), Vector2(0.105, 0.06), Vector2(0.1, 0.12), Vector2(0.05, 0.16), Vector2(0.012, 0.17), Vector2(0.018, 0.19), Vector2(0.0, 0.2)] as Array[Vector2], 14)
		pole(MATTE, PackedVector3Array([pot + Vector3(-0.09, 0.07, 0), pot + Vector3(-0.15, 0.1, 0), pot + Vector3(-0.18, 0.16, 0)]), [0.02, 0.014, 0.012], 7)
		ring(MATTE, pot + Vector3(0.11, 0.1, 0), 0.045, 0.008, Vector3.BACK, 1.0, 5))
	tint(PAPER, func() -> void: box(MATTE, table + Vector3(-0.06, 0.026, -0.24), Vector3(0.36, 0.006, 0.42), Basis(UP, 0.2)))
	# A stool, and a shelf with the log of a boat that hasn't been anywhere.
	lathe(TIMBER, Vector3(right - 0.72, DECK, back + 1.72), [Vector2(0.16, 0.0), Vector2(0.12, 0.2), Vector2(0.17, 0.42), Vector2(0.17, 0.46), Vector2(0.0, 0.47)] as Array[Vector2], 10)
	solid_round(Vector3(right - 0.72, DECK, back + 1.72), 0.32, 0.46)
	board(BOARDS, Vector3(left + 0.13, DECK + 1.5, back + 0.25), Vector3(left + 0.13, DECK + 1.5, back + 1.35), 0.2, 0.03, Vector3.RIGHT)
	for i in 5:
		tint([Color(0.35, 0.16, 0.1), Color(0.2, 0.26, 0.2), Color(0.4, 0.32, 0.18)][i % 3], func() -> void: box(MATTE, Vector3(left + 0.13, DECK + 1.63, back + 0.36 + 0.062 * i), Vector3(0.15, 0.22 + off(0.03), 0.045), Basis(Vector3.RIGHT, off(0.05) + (0.3 if i == 4 else 0.0))))


# -- What is to move her ---------------------------------------------------------------------------

const BOILER := Vector3(-0.82, DECK, 1.0)
## Where it lets off steam.
const VALVE := Vector3(-0.47, DECK + 2.5, 1.18)


func _boiler() -> void:
	var foot := BOILER
	# On stone, so that the deck doesn't burn.
	for i in 5:
		var turn := TAU * i / 5.0 + 0.3
		skin.box(STONE, foot + Vector3(cos(turn) * 0.42, 0.06, sin(turn) * 0.42), Basis(UP, -turn + off(0.1)), Vector3(0.62, 0.13, 0.66), HouseSkin.SEEN)
	lathe(IRON, foot + UP * 0.1, [Vector2(0.0, 0.0), Vector2(0.6, 0.0), Vector2(0.62, 0.05), Vector2(0.62, 1.62), Vector2(0.58, 1.68), Vector2(0.0, 1.68)] as Array[Vector2], 22)
	tint(DULL_COPPER, func() -> void: lathe(MATTE, foot + UP * 1.76, [Vector2(0.6, 0.0), Vector2(0.56, 0.18), Vector2(0.42, 0.36), Vector2(0.24, 0.45), Vector2(0.22, 0.5), Vector2(0.0, 0.5)] as Array[Vector2], 22))
	for y: float in [0.24, 0.86, 1.7]:
		_hoop(foot + UP * y, 0.636, 0.075, UP, BRASS)
	for y: float in [0.24, 1.7]:
		for i in 20:
			var out := Vector3(cos(TAU * i / 20.0), 0, sin(TAU * i / 20.0))
			lathe(BRASS, foot + UP * y + out * 0.639, [Vector2(0.018, 0.0), Vector2(0.0, 0.015)] as Array[Vector2], 5, out)
	# The fire, for which there is reed beside it; and a shelf over it, on which bread is baked.
	var fire := foot + Vector3(0.0, 0.52, -0.6)
	box(IRON, fire, Vector3(0.52, 0.42, 0.1))
	tint(SOOT, func() -> void: box(MATTE, fire + Vector3(0, 0, -0.052), Vector3(0.4, 0.3, 0.01)))
	box(IRON, fire + Vector3(-0.36, 0.0, -0.17), Vector3(0.03, 0.34, 0.42), Basis(UP, -0.5))
	lamps.append(fire + Vector3(0, -0.06, -0.1))
	box(IRON, fire + Vector3(0, 0.34, -0.13), Vector3(0.66, 0.03, 0.34))
	for x: float in [-0.17, 0.12]:
		tint(Color(0.55, 0.32, 0.13), func() -> void: lump(MATTE, fire + Vector3(x, 0.41, -0.14), Vector3(0.24, 0.13, 0.2), 0.06, 0.014, Basis(UP, off(0.4))))
	_at_place(Transform3D(Basis(UP, 0.5), foot + Vector3(-0.35, 0.02, -1.25)), func() -> void:
		for i in 4:
			_sheaf(Vector3(off(0.05) - 0.3, 0.1 + 0.11 * (i / 2), 0.14 * (i % 2)), Vector3(0.75, 0.12 + 0.11 * (i / 2), 0.14 * (i % 2) + off(0.06)), 0.07, false))
	# The gauge: what it says is that there is steam.
	var gauge := foot + Vector3(0.53, 1.36, -0.36)
	var looks := Vector3(0.83, 0, -0.56)
	lathe(BRASS, gauge, [Vector2(0.11, 0.0), Vector2(0.115, 0.04), Vector2(0.095, 0.05)] as Array[Vector2], 14, looks)
	tint(Color(0.8, 0.74, 0.58), func() -> void: _disc(MATTE, gauge + looks * 0.045, 0.097, looks))
	tint(CURTAIN, func() -> void: board(MATTE, gauge + looks * 0.05, gauge + looks * 0.05 + Vector3(0.03, 0.05, 0.045), 0.012, 0.004, UP))
	# The valve, and the funnel, which needed a piece more at the last moment.
	pole(BRASS, PackedVector3Array([VALVE - Vector3(0.02, 0.45, 0.0), VALVE - UP * 0.02]), [0.05, 0.045], 9)
	lathe(BRASS, VALVE - UP * 0.16, [Vector2(0.09, 0.0), Vector2(0.095, 0.05), Vector2(0.05, 0.07)] as Array[Vector2], 10)
	pole(BRASS, PackedVector3Array([VALVE - UP * 0.2, VALVE + Vector3(0.3, -0.16, 0.03)]), [0.014, 0.014], 5)
	lump(IRON, VALVE + Vector3(0.3, -0.2, 0.03), Vector3(0.09, 0.11, 0.09), 0.03, 0.002)
	var pipe := PackedVector3Array([foot + UP * 2.2, foot + UP * 3.35, foot + Vector3(0.05, 3.6, -0.12), foot + Vector3(0.14, 3.85, -0.32), foot + Vector3(0.16, 4.1, -0.38), foot + Vector3(0.2, 5.6, -0.4)])
	pole(IRON, pipe, [0.24, 0.235, 0.235, 0.235, 0.235, 0.25], 14, false)
	var way := (pipe[5] - pipe[4]).normalized()
	for s: float in [0.02, 0.75, 1.3]:
		_hoop(pipe[4] + way * s, 0.245, 0.07, way, BRASS if s > 1.0 else IRON)
	lathe(BRASS, pipe[5] - way * 0.05, [Vector2(0.25, 0.0), Vector2(0.27, 0.08), Vector2(0.36, 0.26), Vector2(0.38, 0.28), Vector2(0.34, 0.27), Vector2(0.22, 0.05)] as Array[Vector2], 18, way)
	tint(SOOT, func() -> void: _disc(MATTE, pipe[5] + way * 0.03, 0.24, way))
	for to: Vector3 in [Vector3(-2.15, DECK + 0.72, 3.0), Vector3(2.1, DECK + 0.66, 0.1), Vector3(-2.2, DECK + 0.72, -1.6)]:
		rope(pipe[4] + way * 0.78, to, 0.011, 0.06)
	solid_round(foot, 1.3, 2.3)
	solid(foot + Vector3(0, 0.5, -0.75), Vector3(0.6, 1.0, 0.3))


## Six levers, one for each leg, of which one is a broomstick; and a wheel for when she walks.
func _helm() -> void:
	var stand := Vector3(-0.35, DECK, 3.15)
	box(TIMBER, stand + UP * 0.34, Vector3(1.5, 0.68, 0.34), Basis.IDENTITY, 0)
	for i in 6:
		var foot := stand + Vector3(-0.6 + 0.24 * i, 0.68, 0.0)
		var way := Vector3(off(0.05), 1.0, [-0.3, 0.22, -0.25, 0.3, -0.1, -0.34][i]).normalized()
		box(BRASS, foot + UP * 0.005, Vector3(0.05, 0.012, 0.26))
		if i == 5:
			stick(foot - way * 0.1, foot + way * 0.72, 0.018, 0.016, TIMBER, 7, 0.3)
			tuft(STRAW, foot + way * 0.7, way, 0.24, 22, 0.05)
			continue
		pole(IRON, PackedVector3Array([foot - way * 0.05, foot + way * 0.42]), [0.016, 0.013], 6)
		lathe(BRASS, foot + way * 0.4, [Vector2(0.0, 0.0), Vector2(0.03, 0.012), Vector2(0.036, 0.035), Vector2(0.03, 0.058), Vector2(0.0, 0.07)] as Array[Vector2], 8, way)
	solid(stand + UP * 0.45, Vector3(1.5, 0.9, 0.4))
	var axle := stand + Vector3(1.0, 1.02, 0.18)
	beam(axle + Vector3(0, -1.02, 0.0), axle + UP * 0.1, 0.14, 0.14)
	pole(BRASS, PackedVector3Array([axle - Vector3(0, 0, 0.26), axle + Vector3(0, 0, 0.12)]), [0.035, 0.035], 8)
	ring(TIMBER, axle - Vector3(0, 0, 0.2), 0.36, 0.028, Vector3.BACK, 1.0, 6)
	for i in 8:
		var out := Vector3(cos(TAU * i / 8.0 + 0.2), sin(TAU * i / 8.0 + 0.2), 0)
		stick(axle - Vector3(0, 0, 0.2), axle - Vector3(0, 0, 0.2) + out * 0.5, 0.016, 0.02, TIMBER, 6, 0.0)
	solid(axle - UP * 0.35, Vector3(0.7, 1.35, 0.3))


# -- Her legs --------------------------------------------------------------------------------------

const WIDE := 0.235
## Each: which side, where along her, how far it is turned to her front, how far out its foot stands, and how long its halves are. The third is the one that stretches.
const LEGS := [[-1.0, 4.05, 0.5, 0.55, 2.0, 2.5], [-1.0, 0.25, -0.05, 0.75, 2.05, 2.45], [1.0, -3.95, -0.42, 0.6, 2.05, 2.5], [-1.0, -3.7, -0.5, 0.5, 1.95, 2.5]]
const HIP_UP := 1.0


func _hip(form: Ship, side: float, z: float) -> Vector3:
	return Vector3(side * (form.within(form.share_at(z), HIP_UP + 0.15) + 0.5), KEEL_UP + HIP_UP, z)


func _walks(form: Ship) -> void:
	# What carries her: beams of oak through her from side to side.
	for z: float in [4.15, 0.15, -3.83]:
		var ends := [_hip(form, -1.0, z), _hip(form, 1.0, z)]
		beam(ends[0] + Vector3(-0.35, 0.36, 0), ends[1] + Vector3(0.35, 0.36, 0), 0.36, 0.4)
		for end: Vector3 in ends:
			box(IRON, end + Vector3(signf(end.x) * 0.24, 0.36, 0), Vector3(0.09, 0.44, 0.4))
			box(IRON, end + Vector3(signf(end.x) * -0.22, 0.36, 0), Vector3(0.09, 0.44, 0.4))
		solid((ends[0] + ends[1]) / 2.0 + UP * 0.36, Vector3(ends[1].x - ends[0].x + 0.7, 0.44, 0.4))
	var ankles: Array[Vector3] = []
	for i in LEGS.size():
		var leg: Array = LEGS[i]
		var hip := _hip(form, leg[0], leg[1])
		var out := Vector3(leg[0] * cos(leg[2]), 0, sin(leg[2]))
		var frame := Transform3D(Basis(out, UP, out.cross(UP)), hip)
		var foot := hip + out * float(leg[3])
		# As deep as it has to for the whole of its sole to be on something.
		var ground := INF
		var lowest := foot
		for k in 8:
			var at := foot + Vector3(cos(TAU * k / 8.0), 0, sin(TAU * k / 8.0)) * WalkingLeg.FOOT * 0.8
			if under.call(Vector2(at.x, at.z)) < ground:
				ground = under.call(Vector2(at.x, at.z))
				lowest = Vector3(at.x, ground, at.z)
		feet.append(lowest)
		var ankle := Vector2(leg[3], ground - 0.02 + WalkingLeg.ANKLE - hip.y)
		if i == 2:
			# What moves by itself doesn't bend with her, and has to stand on the ground all the same.
			var laid := _bending.lay(frame, Vector3.ONE * 2.0)
			var stands := laid * Vector3(ankle.x, ankle.y, 0)
			stands.y = ground - 0.02 + WalkingLeg.ANKLE
			ankle.y = (laid.affine_inverse() * stands).y
		ankles.append(frame * Vector3(ankle.x, ankle.y, 0))
		var turns := WalkingLeg.bent(ankle, leg[4], leg[5])
		var thigh := Transform3D(Basis(Vector3.BACK, turns.x), Vector3.ZERO)
		var shin := Transform3D(Basis(Vector3.BACK, turns.y - turns.x), Vector3(0, -leg[4], 0))
		var sole := Transform3D(Basis(Vector3.BACK, -turns.y), Vector3(0, -leg[5], 0))
		_at_place(Transform3D(Basis.IDENTITY, hip), _socket)
		if i == 2:
			var parts: Array[Dictionary] = []
			for one: Array in [["Thigh", thigh, "", func(by: Variant) -> void: by._thigh(leg[4])], ["Shin", shin, "Thigh", func(by: Variant) -> void: by._shin(leg[5])], ["Foot", sole, "Shin", func(by: Variant) -> void: by._sole()]]:
				var by: Variant = _another()
				one[3].call(by)
				parts.append({"name": one[0], "at": one[1], "of": one[2], "stuff": by})
			# Nothing grows where it comes down.
			covers = Rect2(foot.x - 0.95, foot.z - 0.95, 1.9, 1.9)
			moves.append({"script": LEG, "at": frame, "set": {"upper": leg[4], "lower": leg[5], "rest": ankle, "valve": _bending.lay(frame, Vector3.ONE * 2.0).affine_inverse() * _bending.at(VALVE)}, "parts": parts})
		else:
			_at_place(frame * thigh, func() -> void:
				_thigh(leg[4])
				solid(Vector3(0, -leg[4] / 2.0, 0), Vector3(0.5, leg[4], 0.5)))
			_at_place(frame * thigh * shin, func() -> void:
				_shin(leg[5])
				solid(Vector3(0, -leg[5] / 2.0 - 0.05, 0), Vector3(0.44, leg[5] - 0.3, 0.44)))
			_at_place(Transform3D(Basis(UP, rng.randf() * TAU), ankles[-1]), _sole)
			solid_round(ankles[-1] - UP * (WalkingLeg.ANKLE + 0.3), WalkingLeg.FOOT * 2.0 - 0.12, 0.54)
		# The steam goes to it in copper.
		tint(DULL_COPPER, func() -> void:
			var high := hip.y + 0.78
			var path := PackedVector3Array([BOILER + Vector3(leg[0] * 0.5, 0.5 + 0.12 * i, 0.3 * signf(leg[1])), Vector3(leg[0] * 1.35, DECK + 0.14, lerpf(BOILER.z, leg[1], 0.25)), Vector3(leg[0] * minf(1.72, absf(hip.x) - 0.5), DECK + 0.1, lerpf(BOILER.z, leg[1], 0.55)), Vector3(hip.x - leg[0] * 0.55, DECK + 0.16, leg[1] + 0.3),
				Vector3(hip.x - leg[0] * 0.2, KEEL_UP + form.rail(form.share_at(leg[1])) + 0.16, leg[1] + 0.27), Vector3(hip.x + leg[0] * 0.06, high, leg[1] + 0.25), hip + Vector3(leg[0] * 0.05, 0.1, 0.24)])
			pole(MATTE, path, [0.045, 0.045], 7))
	# The fifth has no knee yet. It was tied up, so that it doesn't swing; and a cloth keeps the rain out.
	var fifth := _hip(form, 1.0, 0.15)
	_at_place(Transform3D(Basis.IDENTITY, fifth), _socket)
	var hangs := Transform3D(Basis(Vector3.BACK, 0.96), fifth)
	_at_place(hangs, func() -> void:
		_thigh(1.95, false)
		solid(Vector3(0, -0.98, 0), Vector3(0.5, 1.95, 0.5))
		tint(SAIL, func() -> void: lump(MATTE, Vector3(0, -1.98, 0), Vector3(0.52, 0.42, 0.52), 0.14, 0.035))
		ring(ROPE, Vector3(0, -1.84, 0), 0.25, 0.022, UP, 1.0, 5))
	for s: float in [1.25, 1.35]:
		rope(hangs * Vector3(0.1, -s, 0.2), Vector3(fifth.x - 0.42, KEEL_UP + form.rail(0.5) + 0.05, 0.35 + 0.1 * (s - 1.25)), 0.018, 0.02)
	_pile(_hip(form, 1.0, 4.15))
	_nets(form, ankles)


## Under a beam, what a leg hangs in.
func _socket() -> void:
	lathe(BRASS, UP * 0.2, [Vector2(0.38, -0.02), Vector2(0.44, -0.1), Vector2(0.4, -0.24), Vector2(0.3, -0.3)] as Array[Vector2], 16)
	lathe(IRON, UP * 0.0, [Vector2(0.0, -0.2), Vector2(0.2, -0.17), Vector2(0.29, 0.0), Vector2(0.27, 0.2), Vector2(0.0, 0.2)] as Array[Vector2], 14)


## From its hip down -Y to the knee, +X its outside.
func _thigh(long: float, has_knee := true) -> void:
	var thin := 0.165
	lathe(IRON, UP * 0.05, [Vector2(0.0, 0.0), Vector2(WIDE * 1.3, 0.0), Vector2(WIDE * 1.35, 0.14), Vector2(WIDE, 0.2), Vector2(WIDE * 1.08, long * 0.34), Vector2(thin, long * 0.75), Vector2(thin * 1.35, long - 0.24), Vector2(thin * 1.35, long - 0.02), Vector2(0.0, long - 0.02)] as Array[Vector2], 14, Vector3.DOWN)
	for s: float in [0.42, 1.18]:
		_hoop(Vector3(0, -s, 0), WIDE * (1.06 if s < 1.0 else 0.92), 0.09, UP, BRASS)
	# What pulls it, outside: brass on iron.
	pole(BRASS, PackedVector3Array([Vector3(WIDE + 0.13, -0.3, 0), Vector3(WIDE + 0.13, -1.12, 0)]), [0.085, 0.085], 10)
	for s: float in [0.34, 1.08]:
		box(IRON, Vector3(WIDE + 0.05, -s, 0), Vector3(0.24, 0.07, 0.2))
	pole(IRON, PackedVector3Array([Vector3(WIDE + 0.13, -1.1, 0), Vector3(WIDE + 0.07, -long + 0.08, 0)]), [0.038, 0.038], 7)
	if has_knee:
		_at_place(Transform3D(Basis.IDENTITY, Vector3(0, -long, 0)), _knee)


## Made by Bodkin Plum, who says that it wasn't the knee.
func _knee() -> void:
	lathe(BRASS, Vector3(0, 0, -0.36), [Vector2(0.0, 0.0), Vector2(0.29, 0.0), Vector2(0.35, 0.07), Vector2(0.35, 0.27), Vector2(0.325, 0.3), Vector2(0.325, 0.42), Vector2(0.35, 0.45), Vector2(0.35, 0.65), Vector2(0.29, 0.72), Vector2(0.0, 0.72)] as Array[Vector2], 20, Vector3.BACK)
	pole(IRON, PackedVector3Array([Vector3(0, 0, -0.44), Vector3(0, 0, 0.44)]), [0.1, 0.1], 8)
	for z: float in [-0.365, 0.365]:
		for i in 7:
			var turn := TAU * i / 7.0
			lathe(IRON, Vector3(cos(turn) * 0.21, sin(turn) * 0.21, z), [Vector2(0.026, 0.0), Vector2(0.026, 0.016), Vector2(0.0, 0.022)] as Array[Vector2], 6, Vector3(0, 0, signf(z)))


## From the knee down -Y to the ankle.
func _shin(long: float) -> void:
	var thin := 0.125
	lathe(IRON, Vector3(0, -0.2, 0), [Vector2(0.0, 0.0), Vector2(0.22, 0.0), Vector2(0.23, 0.18), Vector2(0.185, 0.26), Vector2(0.2, long * 0.3), Vector2(thin, long * 0.68), Vector2(thin * 1.5, long - 0.42), Vector2(thin * 1.5, long - 0.22), Vector2(0.0, long - 0.2)] as Array[Vector2], 14, Vector3.DOWN)
	for s: float in [0.62, 1.5]:
		_hoop(Vector3(0, -s, 0), 0.205 if s < 1.0 else 0.168, 0.08, UP, BRASS)
	pole(IRON, PackedVector3Array([Vector3(-0.27, -0.24, 0), Vector3(-0.24, -long * 0.55, 0), Vector3(-0.15, -long + 0.3, 0)]), [0.035, 0.035, 0.035], 7)
	lathe(BRASS, Vector3(0, -long, -0.2), [Vector2(0.0, 0.0), Vector2(0.17, 0.0), Vector2(0.19, 0.05), Vector2(0.19, 0.35), Vector2(0.17, 0.4), Vector2(0.0, 0.4)] as Array[Vector2], 14, Vector3.BACK)


## As large as a barrel. The ankle is at 0.
func _sole() -> void:
	var wide := WalkingLeg.FOOT
	lathe(IRON, UP * -WalkingLeg.ANKLE, [Vector2(0.0, -0.12), Vector2(wide * 0.95, -0.12), Vector2(wide, 0.0), Vector2(wide * 0.97, 0.13), Vector2(wide * 0.62, 0.25), Vector2(0.24, 0.34), Vector2(0.19, WalkingLeg.ANKLE), Vector2(0.0, WalkingLeg.ANKLE)] as Array[Vector2], 20)
	_hoop(UP * (0.05 - WalkingLeg.ANKLE), wide, 0.08, UP, BRASS)
	for i in 9:
		var out := Vector3(cos(TAU * i / 9.0), 0, sin(TAU * i / 9.0))
		lathe(BRASS, UP * (0.19 - WalkingLeg.ANKLE) + out * wide * 0.8, [Vector2(0.035, 0.0), Vector2(0.03, 0.02), Vector2(0.0, 0.03)] as Array[Vector2], 6, (UP + out * 0.35).normalized())


## In place of the sixth: a pile of alder, lent, with a boot nailed under it, so that it is a leg.
func _pile(hip: Vector3) -> void:
	var x := hip.x - 0.12
	var ground: float = under.call(Vector2(x, hip.z))
	feet.append(Vector3(x, ground, hip.z))
	var boot := 1.25
	var foot := Vector3(x, ground, hip.z)
	stick(foot + Vector3(0, 0.5, 0), Vector3(x + 0.05, hip.y + 0.05, hip.z), 0.19, 0.155, BARK, 10, 0.5)
	_at_place(Transform3D(Basis(UP, 1.15).scaled(Vector3.ONE * boot), foot + Basis(UP, 1.15) * Vector3(0, -0.02, 0.19)), func() -> void: _boot(false, MATTE))
	# What makes up for what it is too short: a wedge, and another, and a book.
	for i in 3:
		box(BOARDS, Vector3(x + 0.05 + off(0.03), hip.y + 0.07 + 0.045 * i, hip.z), Vector3(0.42 - 0.05 * i, 0.04, 0.34), Basis(UP, off(0.5)))
	tint(Color(0.35, 0.13, 0.09), func() -> void: box(MATTE, Vector3(x + 0.05, hip.y + 0.185, hip.z), Vector3(0.24, 0.05, 0.31), Basis(UP, 0.5)))
	solid_round(foot, 0.5, hip.y - ground)


## The first was hung there three years ago. Hooks came later.
func _nets(form: Ship, ankles: Array[Vector3]) -> void:
	var hips := [_hip(form, -1.0, 4.15), _hip(form, -1.0, 0.15), _hip(form, -1.0, -3.83)]
	for i in 2:
		var from: Vector3 = hips[i] + Vector3(-0.42, 0.12, -0.55)
		var to: Vector3 = hips[i + 1] + Vector3(-0.42, 0.12, 0.6)
		var long := from.distance_to(to)
		var sags: float = [0.42, 0.28][i]
		var top := func(u: float) -> Vector3: return from.lerp(to, u) - UP * sags * 4.0 * u * (1.0 - u) + Vector3(-0.1 * sin(PI * u), 0, 0)
		var path := PackedVector3Array()
		for k in 9:
			path.append(top.call(k / 8.0))
		pole(ROPE, path, [0.016, 0.016], 5, false)
		for end: Vector3 in [from, to]:
			ring(IRON, end + Vector3(0.05, 0.05, 0), 0.06, 0.012, Vector3.BACK, 0.7, 5)
		var drop: float = [1.9, 2.35][i]
		cloth(func(u: float, v: float) -> Vector4:
			var at: Vector3 = top.call(lerpf(0.04, 0.96, u))
			var hem := drop * (0.85 + 0.14 * sin(u * 4.3 + i * 2.0) + 0.02 * sin(u * 17.0))
			return Vector4(at.x - (0.08 * sin(u * long * 2.6 + i) + 0.015 * sin(u * long * 7.3 + 2.0 * v)) * v - 0.12 * v * v, at.y - hem * v, at.z + 0.1 * v * sin(u * 7.0), 0.11 * v), 22, 8, [NET_BROWN, Color(0.13, 0.17, 0.15)][i], NET)
	# One that was thrown over the rail at the stern, out of the way.
	var z := -4.7
	cloth(func(u: float, v: float) -> Vector4:
		var t := form.share_at(z + (u - 0.5) * 1.9)
		var rail := form.place(t, 1.0, -1.0, 0.2) + UP * (KEEL_UP + 0.1)
		var down := v * (1.3 + 0.3 * sin(u * 6.0))
		var at := form.place(t, clampf(form.share(t, form.rail(t) - minf(down, 1.6)), 0.0, 1.0), -1.0, 0.24 + 0.04 * sin(u * 17.0)) + UP * KEEL_UP
		return Vector4(minf(at.x, rail.x + 0.2), rail.y - down, at.z, 0.05 * v), 12, 7, Color(0.33, 0.27, 0.18), NET)


# -- How one gets up ---------------------------------------------------------------------------------

## Two flights and two landings, of what was over. Somebody measured the boat with her rail, and somebody else the scaffold: so one goes over it, and down two steps again.
func _scaffold(form: Ship) -> void:
	var over := KEEL_UP + form.rail(form.share_at(2.1)) + 0.1
	var inner := BEFORE_RAIL
	var outer := inner + STAIR + 0.14
	# From the top down. Each flight has as many steps as it has to.
	var turn_z := 6.3
	var high := Vector2(over, over * 0.49)
	var foot_ground: float = under.call(Vector2(outer + STAIR / 2.0, OVER.y + 0.1))
	high.y = (over + foot_ground) / 2.0
	_landing(Rect2(form.half(form.share_at(2.1)) - 0.16, OVER.x + 0.03, inner + STAIR - form.half(form.share_at(2.1)) + 0.16, OVER.y - OVER.x - 0.06), over)
	_landing(Rect2(inner - 0.02, turn_z, STAIR * 2.0 + 0.2, 1.25), high.y)
	_flight(inner + STAIR / 2.0, OVER.y - 0.03, turn_z, over, high.y)
	_flight(outer + STAIR / 2.0, turn_z, OVER.y + 0.35, high.y, foot_ground)
	# Down to the deck.
	var inside := form.half(form.share_at(2.1)) - 0.1
	var falls := (over - DECK) / 3.0
	for i in 2:
		var x := inside - 0.18 - 0.36 * i
		var y := over - falls * (i + 1)
		box(BOARDS, Vector3(x, y - 0.025, 2.1 + off(0.03)), Vector3(0.38, 0.05, 1.1), Basis(UP, off(0.02)))
		for z: float in [1.66, 2.54]:
			beam(Vector3(x, DECK, z), Vector3(x, y - 0.05, z), 0.07, 0.07)
		solid(Vector3(x, (DECK + y) / 2.0, 2.1), Vector3(0.38, y - DECK, 1.14))
	# The poles, each with its own idea of what is upright.
	var ends := inner + STAIR * 2.0 + 0.24
	for one: Array in [[inner + 0.02, OVER.x - 0.02, over + 1.15], [inner + STAIR + 0.1, OVER.x - 0.05, over + 1.3], [inner + STAIR + 0.08, OVER.y + 0.14, over + 1.05], [inner - 0.04, turn_z + 1.3, high.y + 1.25], [ends, turn_z + 1.26, high.y + 1.1], [ends + 0.02, turn_z - 0.1, high.y + 1.7],
			[inner - 0.06, turn_z - 0.12, over - 0.4], [ends + 0.04, 4.35, high.y + 1.0]]:
		var foot := _in(one[0], one[1])
		stick(foot, Vector3(one[0] + off(0.05), one[2] + off(0.1), one[1] + off(0.05)), 0.075, 0.05, BARK, 8, 0.8)
		solid_round(Vector3(one[0], foot.y, one[1]), 0.13, float(one[2]) - foot.y)
	for one: Array in [[Vector3(inner + STAIR + 0.17, 0.9, OVER.x - 0.05), Vector3(inner + STAIR + 0.17, over - 0.5, OVER.y + 0.14)], [Vector3(ends + 0.08, 0.1, turn_z + 1.26), Vector3(ends + 0.1, high.y - 0.15, turn_z - 0.1)], [Vector3(inner, 0.2, turn_z + 1.36), Vector3(ends, high.y - 0.2, turn_z + 1.34)]]:
		stick(one[0], one[1], 0.05, 0.04, BARK, 7)
	for one: Array in [[inner + STAIR + 0.1, over - 0.14, OVER.x - 0.05], [inner + STAIR + 0.08, over - 0.14, OVER.y + 0.14], [ends, high.y - 0.14, turn_z + 1.26], [ends + 0.02, high.y - 0.14, turn_z - 0.1], [inner - 0.04, high.y - 0.14, turn_z + 1.3]]:
		for i in 3:
			ring(ROPE, Vector3(one[0], float(one[1]) + 0.045 * (i - 1), one[2]), 0.082, 0.018, (UP + off3(0.25)).normalized(), 1.0, 5)
	# Two of the poles were too short, and have another tied to them; and where it swayed somebody put one more across.
	for one: Array in [[inner + STAIR + 0.1, OVER.x - 0.05, 2.1, 1.5], [ends, turn_z + 1.26, 1.0, 1.7]]:
		var low := Vector3(float(one[0]) + 0.13, one[2], float(one[1]) - 0.03)
		stick(low, low + Vector3(-0.02, one[3], 0.03), 0.06, 0.05, BARK, 7, 1.4)
		for y: float in [0.22, 0.8]:
			for k in 3:
				ring(ROPE, low + Vector3(-0.07, float(one[3]) * y + 0.04 * k, 0.02), 0.135, 0.016, (UP + off3(0.2)).normalized(), 1.0, 5)
	stick(Vector3(inner - 0.1, 0.5, turn_z + 1.3), Vector3(inner - 0.06, high.y + 0.5, turn_z - 0.25), 0.05, 0.035, BARK, 7, 1.5)
	stick(Vector3(inner + STAIR * 0.5, over - 0.35, OVER.x - 0.12), Vector3(ends, high.y + 0.7, 4.3), 0.045, 0.035, BARK, 7, 1.3)
	# A lantern for who works late, and a pulley with a bucket.
	lantern(Vector3(ends + 0.02, high.y + 1.3, turn_z + 0.06))
	rope(Vector3(ends + 0.02, high.y + 1.6, turn_z - 0.08), Vector3(ends + 0.02, high.y + 1.52, turn_z + 0.06), 0.012)


## A floor of planks that are not all as long, and its rails on the sides where there is nothing.
func _landing(at: Rect2, high: float) -> void:
	var is_long := at.size.x > at.size.y
	var across := at.size.y if is_long else at.size.x
	var count := ceili(across / 0.23)
	for i in count:
		var s := (i + 0.5) / count
		var more := rng.randf_range(0.0, 0.16)
		if is_long:
			board(BOARDS, Vector3(at.position.x, high - 0.025 + off(0.004), at.position.y + s * across), Vector3(at.end.x + more, high - 0.025, at.position.y + s * across + off(0.01)), across / count - 0.012, 0.05, Vector3.BACK)
		else:
			board(BOARDS, Vector3(at.position.x + s * across, high - 0.025 + off(0.004), at.position.y - more), Vector3(at.position.x + s * across + off(0.01), high - 0.025, at.end.y), across / count - 0.012, 0.05, Vector3.RIGHT)
	for s: float in [0.06, 0.94]:
		if is_long:
			stick(Vector3(lerpf(at.position.x + 0.3, at.end.x, s), high - 0.12, at.position.y - 0.12), Vector3(lerpf(at.position.x + 0.3, at.end.x, s), high - 0.12, at.end.y + 0.14), 0.065, 0.055)
		else:
			stick(Vector3(at.position.x - 0.12, high - 0.12, lerpf(at.position.y, at.end.y, s)), Vector3(at.end.x + 0.14, high - 0.12, lerpf(at.position.y, at.end.y, s)), 0.065, 0.055)
	solid(Vector3(at.get_center().x, high - 0.1, at.get_center().y), Vector3(at.size.x, 0.2, at.size.y))
	# The top one is open to the boat and to its stairs, the other to both stairs.
	var rails := [[Vector2(at.position.x + 0.5, at.position.y), Vector2(at.end.x, at.position.y)], [Vector2(at.end.x, at.position.y), at.end]] if high > DECK else [[Vector2(at.position.x, at.position.y), Vector2(at.position.x, at.end.y)], [Vector2(at.position.x, at.end.y), at.end], [at.end, Vector2(at.end.x, at.position.y)]]
	for rail: Array in rails:
		_handrail(Vector3(rail[0].x, high, rail[0].y), Vector3(rail[1].x, high, rail[1].y))


## One can walk past its first [param free] metres: a rail that leans with a flight would stick out over the landing at its foot.
func _handrail(from: Vector3, to: Vector3, free := 0.0) -> void:
	for y: float in [0.5, 0.98]:
		stick(from + UP * y, to + UP * (y + off(0.04)), 0.036, 0.03, BARK, 6)
	from = from.move_toward(to, free)
	var way := to - from
	solid((from + to) / 2.0 + UP * 0.5, Vector3(0.08, 1.05, way.length()), Basis.looking_at(-way.normalized()) if absf(way.normalized().y) < 0.99 else Basis.IDENTITY)


## Stairs from [param top] at one end down to [param low] at the other, at [param x].
func _flight(x: float, from: float, to: float, top: float, low: float) -> void:
	var count := ceili((top - low) / TREAD.x)
	var falls := (top - low) / count
	var way := signf(to - from)
	var deep := absf(to - from) / (count - 1)
	for i in range(1, count):
		var y := top - falls * i
		var z := from + way * deep * (i - 0.5)
		board(BOARDS, Vector3(x - STAIR / 2.0 - 0.03, y - 0.025 + off(0.003), z + off(0.008)), Vector3(x + STAIR / 2.0 + 0.03 + off(0.03), y - 0.025, z + off(0.008)), deep + 0.02, 0.045, Vector3.BACK)
		# So high that nobody puts a foot between two.
		solid(Vector3(x, y - 0.15, z), Vector3(STAIR, 0.3, deep + 0.01))
	var drop := Vector3(0, low - top, to - from)
	var along := drop.normalized()
	for side: float in [-1.0, 1.0]:
		var at := Vector3(x + side * (STAIR / 2.0 + 0.01), top - 0.16, from)
		var ends := [at, at + drop + UP * 0.1]
		if low < 1.5:
			ends[1] = ends[1] + along * 0.25
		skin.timber(TIMBER, PackedVector3Array(ends), 0.07, 0.22, Vector3.RIGHT, 0.0, HouseSkin.SEEN, 1.0)
	for side: float in [-1.0, 1.0]:
		var at := Vector3(x + side * (STAIR / 2.0 + 0.04), 0, 0)
		_handrail(at + Vector3(0, top, from + way * 0.05), at + Vector3(0, low + 0.06, to - way * 0.1), 0.3)
		stick(at + Vector3(0, low - 0.1, to - way * 0.1), at + Vector3(0, low + 1.1, to - way * 0.1), 0.045, 0.04, BARK, 6)


# -- What is written on her -------------------------------------------------------------------------

func _names(form: Ship) -> void:
	# Painted on first, when there was only one plank.
	var z := 4.55
	var t := form.share_at(z)
	var at := form.place(t, 0.935, 1.0, 0.13) + UP * KEEL_UP
	var along := (form.place(t - 0.05, 0.935, 1.0, 0.13) - form.place(t + 0.05, 0.935, 1.0, 0.13)).normalized()
	var turned := Basis(along, UP, along.cross(UP)).orthonormalized()
	var size := Vector2(1.75, 0.4)
	box(BOARDS, at, Vector3(size.x, size.y, 0.05), turned, 0, 0.0, true)
	say("The Punctual", Transform3D(turned, at + turned.z * 0.029), size, 0.184, "brush", "paint", CREAM)
	# And what was paid for: larger.
	var up := 0.74
	var stern := form.place(0.0, up, 1.0, 0.06) * Vector3(0, 1, 1) + Vector3(0, KEEL_UP, -0.245)
	var looks := Basis(UP, PI)
	box(BRASS, stern, Vector3(2.5, 0.52, 0.03), looks, 0, 0.0, true)
	for x: float in [-1.16, 1.16]:
		for y: float in [-0.18, 0.18]:
			lathe(IRON, stern + Vector3(x, y, -0.014), [Vector2(0.03, 0.0), Vector2(0.02, 0.014), Vector2(0.0, 0.02)] as Array[Vector2], 7, Vector3.FORWARD)
	cut("SEPTIMUS BRACK", Transform3D(looks, stern + Vector3(0, 0.05, -0.017)), Vector2(2.3, 0.36), 0.175)
	cut("gave as much again", Transform3D(looks, stern + Vector3(0, -0.17, -0.017)), Vector2(2.3, 0.16), 0.09)


## What still has to be done, on a board at the scaffold that was large enough for forty lines. It stands on its own two legs.
func _list() -> void:
	var x := BEFORE_RAIL + STAIR * 2.0 + 0.42
	var ground: float = under.call(Vector2(x, 5.3))
	var place := Transform3D(Basis(UP, PI / 2.0 + 0.03), Vector3(x, ground, 5.35))
	_at_place(place, func() -> void:
		for side: float in [-0.86, 0.84]:
			stick(Vector3(side, -0.4, -0.08), Vector3(side + off(0.03), 2.75, -0.07), 0.055, 0.045)
		var size := Vector2(1.66, 1.5)
		for i in 6:
			skin.box(BOARDS, Vector3(off(0.02), 2.4 - 0.25 * (i + 0.5), 0), Basis(Vector3.BACK, off(0.004)), Vector3(size.x + off(0.05), 0.244, 0.035), HouseSkin.SEEN, 0.0, 0)
		var lines: Array = _town().big_thing.list.lines
		var text := PackedStringArray()
		for line: Dictionary in lines.slice(0, 7):
			text.append("%d. %s" % [line.number, line.text])
		say("\n".join(text), Transform3D(Basis.IDENTITY, Vector3(0, 1.65, 0.0195)), size - Vector2(0.06, 0.06), 0.0655, "neat", "paint", Color(0.8, 0.77, 0.66), true)
		# Then a plank was put under it, and then another, and then paper.
		for i in 2:
			var one: Dictionary = lines[7 + i]
			var turned := Basis(Vector3.BACK, [0.03, -0.045][i])
			var at := Vector3([0.03, -0.06][i], [0.78, 0.55][i], 0.01)
			skin.box(BOARDS, at, turned, Vector3(1.6, 0.2, 0.03), HouseSkin.SEEN, 0.0, 0)
			say("%d. %s" % [one.number, one.text], Transform3D(turned, at + turned * Vector3(0, 0, 0.0165)), Vector2(1.58, 0.19), 0.067, "neat", "paint", Color(0.8, 0.77, 0.66))
		tint(PAPER, func() -> void:
			for i in 7:
				var at := Vector3(0.93 + 0.1 * (i % 2) + off(0.03), 2.3 - 0.24 * i, 0.03 + 0.003 * i)
				box(MATTE, at, Vector3(0.24, 0.3, 0.003), Basis.from_euler(Vector3(0.05, 0, off(0.14)))))
		var last: Dictionary = lines[-1]
		tint(PAPER, func() -> void: box(MATTE, Vector3(-0.5, 0.3, 0.03), Vector3(0.62, 0.2, 0.003), Basis(Vector3.BACK, 0.07)))
		say("%d. %s" % [last.number, last.text], Transform3D(Basis(Vector3.BACK, 0.07), Vector3(-0.5, 0.3, 0.033)), Vector2(0.62, 0.2), 0.043, "neat", "ink")
		solid(Vector3(0.05, 1.3, 0), Vector3(1.9, 2.5, 0.16)))


## The two sums about her, of who made her hull and of who made her legs.
func _sums() -> void:
	# They hang side by side at the lower landing, where nobody gets past them.
	var over := KEEL_UP + Ship.new().rail(0.667) + 0.1
	var high: float = (over + float(under.call(Vector2(BEFORE_RAIL + STAIR * 1.5 + 0.14, OVER.y + 0.1)))) / 2.0
	for i in 2:
		var at := Vector3(BEFORE_RAIL + 0.55 + 1.08 * i, high + 1.32 + 0.03 * i, 7.5)
		var turned := Basis(UP, PI) * Basis(Vector3.BACK, [0.02, -0.03][i])
		box(BOARDS, at, Vector3(0.94, 0.62, 0.03), turned, 0, 0.0, true)
		say(["Strake boats: 41\nthat leaned: 0\nthis one: 0", "To walk is to fall\nand catch oneself.\nIt has to lean."][i], Transform3D(turned, at + turned.z * 0.0165), Vector2(0.92, 0.6), [0.084, 0.078][i], ["quick", "neat"][i], "chalk", CHALK)
		for side: float in [-0.35, 0.35]:
			rope(at + turned * Vector3(side, 0.3, 0), at + turned * Vector3(side * 0.9, 0.5, -0.03), 0.01)
	stick(Vector3(BEFORE_RAIL - 0.05, high + 1.83, 7.54), Vector3(BEFORE_RAIL + STAIR * 2.0 + 0.24, high + 1.86, 7.54), 0.035, 0.03)
	for x_: float in [BEFORE_RAIL - 0.04, BEFORE_RAIL + STAIR * 2.0 + 0.24]:
		stick(Vector3(x_, high + 0.8, 7.57), Vector3(x_, high + 1.95, 7.55), 0.045, 0.04)


# -- Round her ----------------------------------------------------------------------------------------

## A crane of poles, from which the knee of the fifth leg hangs. It was the first thing that was ready for it. It reaches over "out" metres to the front, and the knee hangs at "hangs".
func _punctual_crane(how: Dictionary) -> void:
	var out: float = how.get("out", 2.9)
	var high: float = how.get("high", 6.6)
	var hangs: float = how.get("hangs", 2.5)
	var mast := Vector3(0.05, high * 0.86, 0.0)
	stick(_in(0, 0, 0.7), mast, 0.17, 0.12, TIMBER, 10, 0.4)
	solid_round(Vector3(0, -0.4, 0), 0.36, high * 0.8)
	for x: float in [-1.35, 1.25]:
		var foot := _in(x, -1.5)
		stick(foot, mast - UP * 0.5, 0.085, 0.06, BARK, 8)
		solid_round(foot, 0.2, 1.6)
	var heel := Vector3(0.02, 1.35, 0.18)
	var tip := Vector3(0.08, high, out)
	stick(heel, tip, 0.12, 0.08, TIMBER, 9, 0.5)
	box(IRON, heel - Vector3(0, 0.05, 0.02), Vector3(0.3, 0.2, 0.26))
	for s: float in [0.3, 0.62, 0.94]:
		_hoop(heel.lerp(tip, s), lerpf(0.125, 0.09, s), 0.09, (tip - heel).normalized(), IRON)
	for i in 2:
		rope(mast - UP * (0.1 + 0.12 * i), tip + (heel - tip).normalized() * (0.12 + 0.3 * i), 0.02, 0.05)
	# The winch: a drum, a wheel that a gnome can turn, and a pin that holds it.
	var drum := Vector3(0, 0.95, -0.32)
	for x: float in [-0.36, 0.36]:
		beam(Vector3(x, drum.y - 1.5 + 0.1, drum.z), Vector3(x, drum.y + 0.16, drum.z), 0.1, 0.12)
	pole(IRON, PackedVector3Array([drum - Vector3(0.62, 0, 0), drum + Vector3(0.5, 0, 0)]), [0.03, 0.03], 7)
	lathe(ROPE, drum - Vector3(0.27, 0, 0), [Vector2(0.0, 0.0), Vector2(0.13, 0.0), Vector2(0.14, 0.05), Vector2(0.135, 0.5), Vector2(0.12, 0.54), Vector2(0.0, 0.54)] as Array[Vector2], 12, Vector3.RIGHT)
	_at_place(Transform3D(Basis(UP, PI / 2.0), drum + Vector3(0.48, 0, 0)), func() -> void: _cog(0.36, 0.05, 20))
	_at_place(Transform3D(Basis(UP, PI / 2.0), drum + Vector3(0.48, 0.44, 0.06)), func() -> void: _cog(0.12, 0.05, 8))
	pole(IRON, PackedVector3Array([drum - Vector3(0.6, 0, 0), drum + Vector3(-0.62, 0.18, -0.26)]), [0.02, 0.018], 6)
	pole(TIMBER, PackedVector3Array([drum + Vector3(-0.6, 0.18, -0.26), drum + Vector3(-0.82, 0.18, -0.26)]), [0.024, 0.026], 7)
	solid(Vector3(0, 0.5, -0.3), Vector3(0.9, 1.3, 0.5))
	rope(drum + Vector3(0.05, 0.1, 0.1), tip + Vector3(0.03, -0.1, -0.12), 0.018)
	pole(IRON, PackedVector3Array([tip + Vector3(-0.1, -0.06, 0), tip + Vector3(0.14, -0.06, 0)]), [0.02, 0.02], 6)
	_solid_wheel(tip + Vector3(0.02, -0.12, 0), 0.12, 0.06)
	rope(tip + Vector3(0.03, -0.2, 0.06), Vector3(0.1, hangs + 0.62, out + 0.06), 0.018)
	var knee := Vector3(0.1, hangs, out + 0.06)
	pole(IRON, PackedVector3Array([knee + Vector3(0, 0.66, 0), knee + Vector3(0.06, 0.56, 0), knee + Vector3(0.0, 0.48, 0), knee + Vector3(-0.07, 0.54, 0)]), [0.02, 0.022, 0.022, 0.014], 7)
	for z: float in [-0.3, 0.3]:
		rope(knee + Vector3(0, 0.5, 0), knee + Vector3(0.0, 0.3, z), 0.015)
	_at_place(Transform3D(Basis.from_euler(Vector3(0.05, 0.5, 0.2)), knee), _knee)


## What is ready of the fifth leg, on two trestles, with its foot beside it.
func _punctual_shin(_how: Dictionary) -> void:
	for x: float in [-0.75, 0.7]:
		for side: float in [-1.0, 1.0]:
			beam(Vector3(x, -0.35, side * 0.42), Vector3(x + off(0.03), 0.66, side * 0.1), 0.075, 0.075)
		beam(Vector3(x, 0.6, -0.3), Vector3(x, 0.6, 0.3), 0.1, 0.1, UP)
	_at_place(Transform3D(Basis(Vector3.BACK, PI / 2.0 + 0.02) * Basis(UP, 0.4), Vector3(-1.45, 0.83, 0.02)), func() -> void: _shin(2.5))
	solid(Vector3(0, 0.5, 0), Vector3(2.6, 1.0, 0.7))
	_at_place(Transform3D(Basis(Vector3.RIGHT, 1.36) * Basis(UP, 0.7), Vector3(1.9, 0.64, 0.5)), _sole)
	beam(Vector3(1.75, -0.2, -0.3), Vector3(1.85, 0.75, 0.22), 0.07, 0.07)
	solid(Vector3(1.9, 0.6, 0.3), Vector3(1.35, 1.3, 0.6))


## Parts, by what they are and then by how large they are, on planks: whoever laid them there knew what came next.
func _punctual_parts(_how: Dictionary) -> void:
	for z: float in [-0.34, 0.02, 0.36]:
		board(BOARDS, Vector3(-1.75 + off(0.15), 0.05, z), Vector3(1.7 + off(0.15), 0.05, z + off(0.03)), 0.33, 0.05, Vector3.BACK)
	_at_place(Transform3D(Basis(Vector3.RIGHT, PI / 2.0) * Basis(Vector3.BACK, 0.3), Vector3(-1.3, 0.43, -0.06)), _knee)
	# Number five's first one, in two halves.
	_at_place(Transform3D(Basis(Vector3.RIGHT, 0.2) * Basis(UP, 0.5), Vector3(-0.45, 0.42, 0.06)), func() -> void:
		lathe(BRASS, Vector3(0, 0, -0.3), [Vector2(0.0, 0.0), Vector2(0.29, 0.0), Vector2(0.35, 0.07), Vector2(0.35, 0.24), Vector2(0.28, 0.27), Vector2(0.1, 0.2), Vector2(0.0, 0.2)] as Array[Vector2], 18, Vector3.BACK))
	var x := 0.12
	for i in 5:
		var radius: float = [0.25, 0.19, 0.15, 0.1, 0.075][i]
		x += radius
		_at_place(Transform3D(Basis.from_euler(Vector3(-PI / 2.0, 0, off(0.5))), Vector3(x, 0.105, -0.12 + off(0.06))), func() -> void: _cog(radius, 0.05, [18, 14, 11, 8, 7][i]))
		x += radius + 0.06
	for i in 7:
		pole(BRASS if i % 3 else IRON, PackedVector3Array([Vector3(0.2 + 0.17 * i + off(0.02), 0.1, 0.2), Vector3(0.2 + 0.17 * i + off(0.03), 0.1, 0.5 - 0.03 * i)]), [0.026, 0.026], 7)
	solid(Vector3(0, 0.08, 0), Vector3(3.5, 0.2, 1.1))
	solid(Vector3(-0.9, 0.35, 0), Vector3(1.5, 0.8, 0.75))


## A board with the drawing of her, as she was to be; and Wilhelmina's of what went wrong, beside it.
func _punctual_drawing(_how: Dictionary) -> void:
	for side: float in [-0.62, 0.6]:
		beam(Vector3(side, -0.5, 0.05), Vector3(side * 0.9, 1.95, -0.06), 0.07, 0.07)
	beam(Vector3(0, -0.4, -0.75), Vector3(0, 1.85, -0.1), 0.06, 0.06)
	var lies := Transform3D(Basis(Vector3.RIGHT, -0.06), Vector3(0, 1.28, 0.05))
	_at_place(lies, func() -> void:
		for i in 4:
			skin.box(BOARDS, Vector3(off(0.01), 0.39 - 0.26 * i, 0), Basis.IDENTITY, Vector3(1.55 + off(0.03), 0.254, 0.03), HouseSkin.SEEN, 0.0, 0)
		tint(PAPER, func() -> void:
			box(MATTE, Vector3(-0.15, 0.03, 0.018), Vector3(1.05, 0.78, 0.003), Basis(Vector3.BACK, 0.012))
			box(MATTE, Vector3(0.57, 0.2, 0.021), Vector3(0.36, 0.46, 0.003), Basis(Vector3.BACK, -0.06))
			box(MATTE, Vector3(0.56, -0.25, 0.023), Vector3(0.4, 0.3, 0.003), Basis(Vector3.BACK, 0.05)))
		tint(Color(0.12, 0.13, 0.2), func() -> void:
			var line := func(points: Array, thick := 0.0045) -> void:
				var path := PackedVector3Array()
				for at: Vector2 in points:
					path.append(Vector3(at.x - 0.15, at.y + 0.08, 0.021))
				pole(MATTE, path, [thick, thick], 4)
			# She leans forward here.
			var leans := func(x: float, y: float) -> Vector2: return Vector2(x, y).rotated(-0.16)
			line.call([leans.call(-0.33, 0.15), leans.call(-0.3, 0.02), leans.call(-0.1, -0.03), leans.call(0.2, -0.01), leans.call(0.38, 0.17)])
			line.call([leans.call(-0.33, 0.15), leans.call(0.0, 0.1), leans.call(0.38, 0.17)])
			line.call([leans.call(-0.26, 0.15), leans.call(-0.26, 0.24), leans.call(-0.1, 0.25), leans.call(-0.1, 0.12)])
			line.call([leans.call(0.02, 0.11), leans.call(0.02, 0.29), leans.call(0.06, 0.29), leans.call(0.06, 0.11)])
			for i in 6:
				var x := -0.27 + 0.1 * i
				var lifts := 0.07 if i == 5 else 0.0
				line.call([leans.call(x, 0.0), Vector2(x + 0.06 + lifts, -0.14 + lifts), Vector2(x + 0.01 + lifts * 1.6, -0.3 + lifts), Vector2(x + 0.05 + lifts * 1.6, -0.3 + lifts)], 0.0035)
			line.call([Vector2(-0.46, -0.305), Vector2(0.47, -0.3)], 0.003)
			line.call([Vector2(0.3, 0.27), Vector2(0.45, 0.24), Vector2(0.41, 0.28)], 0.003)
			line.call([Vector2(0.45, 0.24), Vector2(0.41, 0.215)], 0.003)
			# What went wrong: a foot, and a roof.
			line.call([Vector2(0.6, 0.0), Vector2(0.71, 0.1), Vector2(0.84, 0.0)], 0.004)
			line.call([Vector2(0.71, 0.28), Vector2(0.75, 0.16), Vector2(0.7, 0.05), Vector2(0.77, 0.05)], 0.004)))
	tint(SAIL, func() -> void: lump(MATTE, Vector3(0.05, 0.9, 0.16), Vector3(0.2, 0.05, 0.1), 0.02, 0.01))
	board(TIMBER, Vector3(-0.74, 0.74, 0.14), Vector3(0.72, 0.745, 0.14), 0.14, 0.03, Vector3.BACK)
	solid(Vector3(0, 1.0, 0.03), Vector3(1.5, 1.95, 0.16))


## Boots of every size, on a plank: what was tried under the pile.
func _punctual_boots(_how: Dictionary) -> void:
	board(BOARDS, Vector3(-0.95, 0.05, 0), Vector3(0.95, 0.05, 0.03), 0.34, 0.05, Vector3.BACK)
	var x := -0.78
	for i in 5:
		var size: float = [0.24, 0.3, 0.36, 0.44, 0.52][i]
		x += size * 0.3
		_at_place(Transform3D(Basis(UP, off(0.25)).scaled(Vector3.ONE * size), Vector3(x, 0.075, 0.0)), func() -> void: _boot(i == 3, MATTE))
		x += size * 0.3 + 0.05
	solid(Vector3(0, 0.15, 0), Vector3(1.9, 0.3, 0.36))
