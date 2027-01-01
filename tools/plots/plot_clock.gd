extends "res://tools/plots/plot_trades.gd"
## The clock that a gnome puts at a race track, which times a lap by itself (#580; docs/design/plots.md, "The gnome's clock"), and what goes with it: the posts with an ear by which it knows that somebody passes, and the line
## that one starts from. scripts/world/lap_clock.gd makes it go; the parts that it moves are made here, each with the name that it has there.

const LAP_CLOCK := "res://scripts/world/lap_clock.gd"
## The middle of its dial, and how large that is; where its two rows of plates are.
const DIAL := Vector3(0.04, 3.16, 0.0)
const DIAL_WIDE := 0.8
const ROD := 0.27
## Of each row: how high, where its first figure is, how far they are apart, and how far more it is after the minutes and before the tenths.
const PLATE_ROWS := {"Now": [2.08, -0.5, 0.29, 0.1], "Best": [1.655, -0.2, 0.225, 0.075]}
## Its wheels, each in the next: where, how large, and how many teeth. They turn by a tooth for each tick.
const LAP_WHEELS := [["Wheel0", Vector3(0.98, 2.72, -0.17), 0.42, 20], ["Wheel1", Vector3(1.22, 2.172, -0.17), 0.231, 11], ["Wheel2", Vector3(1.49, 1.946, -0.17), 0.168, 8]]
const LAP_BELLS := [[Vector3(-0.66, 3.98, 0.1), 0.15], [Vector3(-0.97, 3.91, 0.06), 0.115], [Vector3(-1.2, 3.75, 0.12), 0.09]]
## What its arms point with, and its small hand.
const SIGNAL := Color(0.62, 0.11, 0.05)
const BLUED := Color(0.035, 0.045, 0.075)
const FELT := Color(0.34, 0.045, 0.035)
const ENAMEL := Color(0.86, 0.82, 0.69)


## "track": the name under which its times are kept; "start", and "finish" when that is somewhere else; "gates": what one has to pass in between, in their order. Each is a line over the track from one place to another, as x and
## z of the plot, like all else in its file. "called": what its plate calls the track.
func _lap_clock(how: Dictionary) -> void:
	var start := _lap_line_of(how.get("start", []))
	var finish := _lap_line_of(how.get("finish", []))
	var gates: Array[PackedVector2Array] = []
	for one: Array in how.get("gates", []):
		gates.append(_lap_line_of(one))
	var track: String = how.get("track", "")
	var wrong := LapRun.problem_of(start, finish, gates) if not track.is_empty() else "it needs a 'track', the name that its times are kept under"
	if not wrong.is_empty():
		problems.append("the lap_clock of '%s': %s" % [track, wrong])
	_clock_stand()
	_clock_case()
	_clock_sides()
	_clock_plates_hold()
	var says: Array[Dictionary] = []
	for i in 12:
		var turn := TAU * (i + 1) / 12.0
		_engrave(says, str((i + 1) * 5), DIAL + Vector3(sin(turn) * 0.605, cos(turn) * 0.605, 0.137), 0.125 if i % 3 == 2 else 0.1)
	for i in 5:
		var turn := TAU * (i + 1) / 5.0
		_engrave(says, str((i + 1) * 2), DIAL + Vector3(sin(turn) * 0.125, cos(turn) * 0.125 - 0.3, 0.139), 0.036)
	_engrave(says, "LAP", Vector3(-0.86, 2.08, 0.262), 0.105)
	_engrave(says, "BEST", Vector3(-0.72, 1.655, 0.262), 0.105)
	if how.has("called"):
		_clock_name(says, how.called)
	if wrong.is_empty():
		moves.append({"script": LAP_CLOCK, "at": Transform3D.IDENTITY, "set": {"track": track, "start": start, "finish": finish, "gates": gates, "says": says}, "parts": _clock_parts(gates.size())})
	solid(Vector3(0.0, 1.96, 0.02), Vector3(1.9, 4.32, 0.5))
	solid(Vector3(1.3, 2.27, -0.17), Vector3(0.75, 1.1, 0.12))
	solid(Vector3(0.03, 0.3, -0.85), Vector3(0.16, 1.4, 0.5))


static func _lap_line_of(of: Variant) -> PackedVector2Array:
	var line := PackedVector2Array()
	for at: Variant in of if of is Array else []:
		if at is Array and at.size() == 2:
			line.append(Vector2(at[0], at[1]))
	return line


func _engrave(says: Array[Dictionary], text: String, at: Vector3, high: float) -> void:
	says.append({"text": text, "at": Transform3D(Basis(Vector3.BACK, off(0.03)), at), "high": high, "on": ""})


## Two legs before and one behind, as whoever made it had them.
func _clock_stand() -> void:
	for side: float in [-1.0, 1.0]:
		var foot := Vector3(side * (1.0 + off(0.04)), -0.5, 0.06)
		var knee := Vector3(side * (0.83 + off(0.03)), 1.08, 0.03 + off(0.02))
		var top := Vector3(side * (0.6 + off(0.02)), 2.66, -0.02)
		skin.timber(TIMBER, PackedVector3Array([foot, knee, top]), 0.17, 0.15, Vector3.BACK)
		for at: Vector3 in [knee + Vector3(side * 0.02, -0.5, 0.0), knee]:
			box(IRON, at, Vector3(0.2, 0.05, 0.18), Basis(Vector3.BACK, side * 0.15))
		# It stood a little lower on this side.
		lump(STONE, Vector3(foot.x, 0.01, 0.06), Vector3(0.42, 0.13, 0.36), 0.05, 0.012, Basis(UP, off(0.5)))
	skin.timber(TIMBER, PackedVector3Array([Vector3(0.06, -0.5, -1.12), Vector3(0.02, 1.42, -0.66), Vector3(0.05, 2.92, -0.24)]), 0.14, 0.14, Vector3.BACK)
	beam(Vector3(-0.88, 0.78, -0.02), Vector3(0.89, 0.85, -0.02), 0.1, 0.09)


## A drum with a rim of brass and a dial of enamel in it.
func _clock_case() -> void:
	var wide := DIAL_WIDE
	# It was a barrel once.
	lathe(TIMBER, DIAL + Vector3.FORWARD * 0.34, [Vector2(0.0, 0.03), Vector2(wide - 0.06, 0.03), Vector2(wide - 0.055, 0.0), Vector2(wide - 0.02, 0.0), Vector2(wide + 0.035, 0.2), Vector2(wide + 0.03, 0.41)] as Array[Vector2], 40, Vector3.BACK)
	# With its bottom still in it, in boards.
	var at := -wide + 0.07
	while at < wide - 0.12:
		var across := minf(rng.randf_range(0.2, 0.34), wide - 0.07 - at)
		var half := sqrt(maxf(pow(wide - 0.075, 2.0) - pow(maxf(absf(at), absf(at + across)), 2.0), 0.02))
		box(TIMBER, DIAL + Vector3(at + across / 2.0, 0.0, -0.315), Vector3(across - 0.008, 2.0 * half, 0.03))
		at += across
	for hoop: Vector2 in [Vector2(-0.29, 0.0), Vector2(-0.1, 0.04)]:
		lathe(IRON, DIAL + Vector3.BACK * hoop.x, [Vector2(wide + hoop.y - 0.02, 0.0), Vector2(wide + hoop.y + 0.008, 0.0), Vector2(wide + hoop.y + 0.018, 0.05), Vector2(wide + hoop.y - 0.02, 0.05)] as Array[Vector2], 40, Vector3.BACK)
	lathe(BRASS, DIAL + Vector3.FORWARD * 0.24, [Vector2(wide + 0.02, 0.27), Vector2(wide + 0.1, 0.285), Vector2(wide + 0.105, 0.365), Vector2(wide + 0.04, 0.395), Vector2(wide - 0.02, 0.37), Vector2(wide - 0.03, 0.34)] as Array[Vector2], 40, Vector3.BACK)
	tint(ENAMEL, func() -> void: lathe(SHINY, DIAL + Vector3.BACK * 0.1, [Vector2(wide + 0.01, 0.0), Vector2(wide - 0.06, 0.026), Vector2(0.0, 0.03)] as Array[Vector2], 40, Vector3.BACK))
	tint(BLUED, func() -> void:
		for i in 60:
			var turn := TAU * i / 60.0
			var long := 0.085 if i % 5 == 0 else 0.04
			skin.box(MATTE, DIAL + Vector3(sin(turn), cos(turn), 0.0) * (0.735 - long / 2.0) + Vector3.BACK * 0.131, Basis(Vector3.BACK, -turn), Vector3(0.02 if i % 5 == 0 else 0.009, long, 0.006), HouseSkin.SEEN)
		for i in 10:
			var turn := TAU * i / 10.0
			skin.box(MATTE, DIAL + Vector3(sin(turn) * 0.185, cos(turn) * 0.185 - 0.3, 0.133), Basis(Vector3.BACK, -turn), Vector3(0.008, 0.032, 0.006), HouseSkin.SEEN))
	ring(BRASS, DIAL + Vector3(0, -0.3, 0.132), 0.215, 0.011, Vector3.BACK, 1.0, 6)
	# What holds the drum together; one of them is from something else.
	for i in 11:
		var turn := TAU * i / 11.0 + off(0.04)
		lump(IRON if i == 4 else BRASS, DIAL + Vector3(sin(turn), cos(turn), 0.0) * (wide + 0.065) + Vector3.BACK * 0.15, Vector3.ONE * (0.045 if i != 4 else 0.065), 0.018, 0.0)
	# The neck that its hat sits on.
	lathe(BRASS, DIAL + Vector3(0.0, wide + 0.02, -0.06), [Vector2(0.2, 0.0), Vector2(0.15, 0.05), Vector2(0.13, 0.14), Vector2(0.17, 0.16), Vector2(0.17, 0.19), Vector2(0.0, 0.19)] as Array[Vector2], 16)
	# A lamp that hangs out before it, so that one can also read it at night.
	var arm := PackedVector3Array([DIAL + Vector3(0.5, wide - 0.14, -0.1), DIAL + Vector3(0.72, wide + 0.12, 0.08), DIAL + Vector3(0.86, wide + 0.22, 0.42), DIAL + Vector3(0.93, wide + 0.13, 0.74)])
	pole(IRON, arm, [0.028, 0.026, 0.022, 0.018], 7)
	rope(arm[3], arm[3] + Vector3.DOWN * 0.1, 0.009, 0.0, IRON)
	lantern(arm[3] + Vector3.DOWN * 0.48)


## What sticks out on both sides: the bar with its bells, the horn, and the iron that the wheels turn on.
func _clock_sides() -> void:
	pole(IRON, PackedVector3Array([Vector3(-0.38, 3.79, -0.06), Vector3(-0.5, 4.1, 0.06), Vector3(-0.72, 4.1, 0.1), Vector3(-1.0, 4.0, 0.07), Vector3(-1.27, 3.78, 0.13)]), [0.034, 0.03, 0.026, 0.022, 0.016], 7)
	# A horn with a ball.
	var mouth := Vector3(-0.72, -0.32, 0.62).normalized()
	var root := Vector3(-0.82, 2.75, 0.0)
	lathe(BRASS, root, [Vector2(0.03, 0.0), Vector2(0.035, 0.2), Vector2(0.055, 0.36), Vector2(0.11, 0.5), Vector2(0.2, 0.58), Vector2(0.205, 0.585), Vector2(0.1, 0.5), Vector2(0.03, 0.34), Vector2(0.0, 0.3)] as Array[Vector2], 18, mouth)
	tint(SOOT, func() -> void: lump(MATTE, root - mouth * 0.07 + Vector3(-0.02, 0.05, 0), Vector3(0.17, 0.2, 0.17), 0.08, 0.004))
	pole(IRON, PackedVector3Array([Vector3(-0.56, 2.62, -0.05), root + mouth * 0.05]), [0.02, 0.016], 6)
	# Between its wheels the iron goes as they do.
	var on := PackedVector3Array([Vector3(0.55, 2.92, -0.22)])
	for one: Array in LAP_WHEELS:
		on.append((one[1] as Vector3) + Vector3(0, 0, -0.07))
	pole(IRON, on, [0.035, 0.032, 0.028, 0.022], 6)
	for one: Array in LAP_WHEELS:
		pole(IRON, PackedVector3Array([(one[1] as Vector3) + Vector3(0, 0, -0.08), (one[1] as Vector3) + Vector3(0, 0, 0.06)]), [0.022, 0.022], 7)
	beam(Vector3(0.75, 1.72, -0.1), Vector3(1.49, 1.92, -0.26), 0.05, 0.05)
	pole(BRASS, PackedVector3Array([Vector3(-0.7, 3.28, -0.06), Vector3(-0.96, 3.28, -0.06)]), [0.05, 0.04], 9)


## The boards behind the plates, and the rods that those turn on.
func _clock_plates_hold() -> void:
	var low := 1.4
	for one: Vector2 in [Vector2(0.37, 1.0), Vector2(0.27, 1.07), Vector2(0.35, 1.02)]:
		box(PAINT, Vector3(off(0.02), low + one.x / 2.0, 0.07), Vector3(2.0 * one.y, one.x - 0.012, 0.035), Basis(Vector3.BACK, off(0.008)))
		low += one.x
	for x: float in [-0.97, 0.94]:
		box(TIMBER, Vector3(x, 1.9, 0.13), Vector3(0.1, 1.14, 0.09), Basis(Vector3.BACK, off(0.02)))
	for row: String in PLATE_ROWS:
		var y: float = PLATE_ROWS[row][0]
		var ends := [_plate_at(row, 0).x - PLATE_ROWS[row][2] * 0.62, _plate_at(row, 3).x + PLATE_ROWS[row][2] * 0.62]
		pole(BRASS, PackedVector3Array([Vector3(ends[0], y, ROD), Vector3(ends[1], y, ROD)]), [0.014, 0.014], 7)
		for x: float in ends:
			pole(BRASS, PackedVector3Array([Vector3(x, y, ROD), Vector3(x, y - 0.02, 0.06)]), [0.019, 0.026], 7)
			lump(BRASS, Vector3(x, y, ROD), Vector3.ONE * 0.06, 0.025, 0.0)
		# What is between the figures: two knobs after the minutes, and one before the tenths.
		var high: float = LapClock.ROWS[row]
		var after := (_plate_at(row, 0).x + _plate_at(row, 1).x) / 2.0
		var before := (_plate_at(row, 2).x + _plate_at(row, 3).x) / 2.0
		for at: Vector2 in [Vector2(after, high * 0.28), Vector2(after, high * -0.28), Vector2(before, high * -0.45)]:
			pole(IRON, PackedVector3Array([Vector3(at.x, y + at.y, 0.07), Vector3(at.x, y + at.y, ROD - 0.01)]), [0.008, 0.008], 5)
			lump(BRASS, Vector3(at.x, y + at.y, ROD + 0.01), Vector3.ONE * high * 0.17, high * 0.07, 0.0)
	# What each row is, on its own piece of brass.
	box(BRASS, Vector3(-0.86, 2.08, 0.25), Vector3(0.3, 0.17, 0.016), Basis(Vector3.BACK, 0.02))
	box(BRASS, Vector3(-0.72, 1.655, 0.25), Vector3(0.37, 0.16, 0.016), Basis(Vector3.BACK, -0.025))
	for at: Vector3 in [Vector3(-0.9, 2.08, 0.25), Vector3(-0.82, 1.655, 0.25)]:
		pole(IRON, PackedVector3Array([at, at - Vector3(0, 0, 0.18)]), [0.012, 0.012], 5)
	# And a lamp at the side, for the plates.
	pole(IRON, PackedVector3Array([Vector3(-0.95, 2.44, 0.1), Vector3(-1.16, 2.58, 0.3), Vector3(-1.26, 2.52, 0.55)]), [0.022, 0.02, 0.015], 6)
	rope(Vector3(-1.26, 2.52, 0.55), Vector3(-1.26, 2.44, 0.55), 0.008, 0.0, IRON)
	lantern(Vector3(-1.26, 2.05, 0.55))


static func _plate_at(row: String, i: int) -> Vector3:
	var how: Array = PLATE_ROWS[row]
	return Vector3(how[1] + how[2] * i + how[3] * (float(i > 0) + float(i > 2)), how[0], ROD)


## The plate under the clock with what the track is called, on two chains.
func _clock_name(says: Array[Dictionary], called: String) -> void:
	const LONGEST := 1.38
	var high := minf(0.085, LONGEST / SignTree.width_of(called, 1.0))
	var wide := SignTree.width_of(called, high) + 0.16
	if high < 0.055:
		problems.append("'%s' is too long for the plate of a lap_clock" % called)
		return
	var turned := Basis(Vector3.BACK, off(0.02))
	box(BRASS, Vector3(0, 1.24, 0.13), Vector3(wide, 0.17, 0.014), turned, -1, 0.0, true)
	for x: float in [-1.0, 1.0]:
		rope(Vector3(x * (wide / 2.0 - 0.06), 0.89, 0.13), Vector3(x * (wide / 2.0 - 0.05), 1.03, 0.1), 0.008, 0.0, IRON)
	_engrave(says, called, Vector3(0, 1.24, 0.145), high)


func _clock_parts(gates: int) -> Array:
	var parts := []
	var part := func(name: String, at: Transform3D, makes: Callable) -> void:
		var other: Variant = _another()
		makes.call(other)
		parts.append({"name": name, "at": at, "stuff": other})
	var facing := func(at: Vector3) -> Transform3D: return Transform3D(Basis.IDENTITY, at)
	part.call("Hand", facing.call(DIAL + Vector3.BACK * 0.175), func(on: Variant) -> void: on._clock_hand(0.66, BLUED))
	part.call("Minutes", facing.call(DIAL + Vector3(0, -0.3, 0.15)), func(on: Variant) -> void: on._clock_hand(0.17, SIGNAL))
	for one: Array in LAP_WHEELS:
		part.call(one[0], facing.call(one[1]), func(on: Variant) -> void: on._cog(one[2], 0.045, one[3]))
	part.call("Key", Transform3D(Basis(UP, -PI / 2.0), Vector3(-0.98, 3.28, -0.06)), func(on: Variant) -> void: on._cog(0.0, 0.0, 0))
	part.call("Pendulum", facing.call(Vector3(-0.05, 1.42, -0.12)), func(on: Variant) -> void: on._clock_pendulum())
	part.call("Hat", facing.call(DIAL + Vector3(0.0, DIAL_WIDE + 0.2, -0.06)), func(on: Variant) -> void: on._clock_hat())
	for i in LAP_BELLS.size():
		part.call("Bell%d" % i, facing.call(LAP_BELLS[i][0]), func(on: Variant) -> void: on._clock_bell(LAP_BELLS[i][1]))
	var arms := mini(gates, LapClock.ARMS)
	for i in arms:
		var turn := deg_to_rad(lerpf(54.0, -4.0, (i + 0.5) / arms) + off(1.5))
		part.call("Arm%d" % i, facing.call(DIAL + Vector3(cos(turn), sin(turn), 0.0) * (DIAL_WIDE + 0.13) + Vector3.BACK * 0.06), func(on: Variant) -> void: on._clock_arm(0.34 if arms < 6 else 0.23))
	for row: String in PLATE_ROWS:
		for i in LapClock.PLATES:
			part.call("%s%d" % [row, i], Transform3D(Basis(Vector3.BACK, off(0.025)), _plate_at(row, i)), func(on: Variant) -> void: on._clock_plate(LapClock.ROWS[row]))
	return parts


## It points up, and turns round its foot.
func _clock_hand(long: float, color: Color) -> void:
	var thick := 0.055 * long
	tint(color, func() -> void:
		pole(SHINY, PackedVector3Array([Vector3.DOWN * long * 0.26, UP * long * 0.56]), [thick * 0.75, thick * 0.55], 6)
		ring(SHINY, UP * long * 0.64, long * 0.085, thick * 0.5, Vector3.BACK, 1.0, 6)
		for way: float in [-1.0, 1.0]:
			skin.face(SHINY, PackedVector3Array([Vector3(-long * 0.095, long * 0.71, 0), Vector3(long * 0.095, long * 0.71, 0), Vector3(0, long, 0)]), Vector3(0, 0, way), UP, Vector3.ZERO, HouseSkin.SEEN)
		ring(SHINY, Vector3.DOWN * long * 0.3, long * 0.06, thick * 0.5, Vector3.BACK, 0.72, 6))
	lathe(BRASS, Vector3.FORWARD * 0.01, [Vector2(thick * 1.7, 0.0), Vector2(thick * 1.6, 0.02), Vector2(0.0, 0.035)] as Array[Vector2], 12, Vector3.BACK)


func _clock_pendulum() -> void:
	pole(BRASS, PackedVector3Array([UP * 0.04, Vector3.DOWN * 0.66]), [0.013, 0.011], 6)
	lathe(BRASS, Vector3(0, -0.7, -0.035), [Vector2(0.0, 0.0), Vector2(0.1, 0.012), Vector2(0.135, 0.035), Vector2(0.1, 0.058), Vector2(0.0, 0.07)] as Array[Vector2], 20, Vector3.BACK)
	lump(IRON, Vector3.DOWN * 0.87, Vector3(0.03, 0.05, 0.03), 0.012, 0.0)


## Every gnome has one. This is its own.
func _clock_hat() -> void:
	var rings := []
	for one: Array in [[0.42, 0.0, 0.0], [0.43, 0.03, 0.0], [0.33, 0.07, 0.0], [0.29, 0.2, 0.01], [0.2, 0.42, 0.035], [0.115, 0.62, 0.1], [0.06, 0.74, 0.19], [0.025, 0.79, 0.27]]:
		rings.append([Vector3(one[2], one[1], one[2] * 0.3), Vector3.RIGHT * one[0], Vector3.BACK * one[0]])
	tint(FELT, func() -> void: _loft(MATTE, rings, 18))
	ring(BRASS, UP * 0.1, 0.33, 0.018, UP, 1.0, 6)
	lump(BRASS, Vector3(0.29, 0.79, 0.09), Vector3.ONE * 0.085, 0.035, 0.0)


func _clock_bell(half: float) -> void:
	rope(UP * 0.09, Vector3.ZERO, 0.008, 0.0, IRON)
	_bell(Vector3.ZERO, half)


func _clock_arm(long: float) -> void:
	pole(BRASS, PackedVector3Array([UP * 0.05, Vector3.DOWN * long * 0.75]), [0.011, 0.009], 6)
	lump(BRASS, Vector3.ZERO, Vector3.ONE * 0.045, 0.018, 0.0)
	tint(SIGNAL, func() -> void: lathe(MATTE, Vector3.DOWN * long * 0.8 + Vector3.FORWARD * 0.008, [Vector2(0.0, 0.0), Vector2(long * 0.27, 0.0), Vector2(long * 0.27, 0.016), Vector2(0.0, 0.016)] as Array[Vector2], 14, Vector3.BACK))


## With a figure on it that is [param high].
func _clock_plate(high: float) -> void:
	var size := Vector3(high * 0.86, high * 1.36, 0.022)
	tint(ENAMEL, func() -> void: skin.box(SHINY, Vector3.ZERO, Basis.IDENTITY, size, HouseSkin.SEEN))
	for y: float in [-1.0, 1.0]:
		skin.box(BRASS, Vector3(0, y * size.y / 2.0, 0), Basis.IDENTITY, Vector3(size.x + 0.014, 0.02, 0.03), HouseSkin.SEEN)
	for x: float in [-1.0, 1.0]:
		skin.box(BRASS, Vector3(x * size.x / 2.0, 0, 0), Basis.IDENTITY, Vector3(0.014, size.y, 0.028), HouseSkin.SEEN)


## Where one has to pass: a stick with an ear of brass that listens over the track, to its front. The gnome says that they are joined to the clock. "high" metres.
func _lap_post(how: Dictionary) -> void:
	var high: float = how.get("high", 1.35) * rng.randf_range(0.93, 1.07)
	var top := Vector3(off(0.07), high, off(0.07))
	stick(UP * -0.5, top, 0.042, 0.03, BARK, 7, 1.4)
	tint(SIGNAL, func() -> void: pole(MATTE, PackedVector3Array([top * 0.8, top * 0.91]), [0.038, 0.037], 9))
	var out := Vector3(off(0.2), 0.12, 1.0).normalized()
	lathe(BRASS, top - out * 0.04 + UP * 0.03, [Vector2(0.018, 0.0), Vector2(0.024, 0.07), Vector2(0.05, 0.15), Vector2(0.105, 0.21), Vector2(0.11, 0.215), Vector2(0.045, 0.15), Vector2(0.0, 0.1)] as Array[Vector2], 14, out)
	# The wire goes round it, and into the ground.
	var wire := PackedVector3Array()
	for i in 23:
		var t := i / 22.0
		var turn := TAU * 2.6 * t + 1.0
		wire.append(top * (1.0 - t) + UP * -0.1 * t + Vector3(cos(turn), 0, sin(turn)) * lerpf(0.045, 0.06, t))
	pole(IRON, wire, [0.006, 0.006], 4, false)
	solid(top / 2.0, Vector3(0.11, high + 0.3, 0.11))


## What one starts from: boards on edge in the ground over the track, limed, whose edges one sees. "long" metres.
func _lap_line(how: Dictionary) -> void:
	var long: float = how.get("long", 3.0)
	var at := -long / 2.0
	while at < long / 2.0 - 0.1:
		var piece := minf(rng.randf_range(0.55, 1.1), long / 2.0 - at)
		if long / 2.0 - at - piece < 0.25:
			piece = long / 2.0 - at
		tint(CHALK, func() -> void: skin.box(MATTE, Vector3(at + piece / 2.0, -0.035 + off(0.005), off(0.02)), Basis(UP, off(0.025)), Vector3(piece - 0.015, 0.15, 0.13), HouseSkin.SEEN), 0.1)
		at += piece
