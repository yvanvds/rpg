class_name LapRun
extends RefCounted
## Whether somebody runs a lap of a track, and how long it takes them (#580; docs/design/plots.md, "The gnome's clock"). It knows nothing of a clock that shows it ([LapClock]), or of who runs.
##
## A track is a start, a finish, and the lines that one has to cross on the way, each from one place to another on the ground. With a finish that is the start, one runs rounds.
##
## The time begins when one crosses the start towards the first line, and ends at the finish. It counts when all lines were crossed in between, in their order: who missed one may go back for it. On a round the next lap
## begins where one ends, but is [member is_quiet] until its first line: most who finish only stand there, and want to see their time.

## What happened in a step.
enum {NOTHING, STARTED, PASSED, FINISHED, MISSED, GAVE_UP}

## Seconds after which nobody counts on them any more: the clock has one figure for the minutes. And metres from all lines where they have gone home.
const LONGEST := 599.9
const AWAY := 80.0
## Nobody runs so many metres in a second: who does was put there.
const FASTEST := 40.0
## Who was so many metres from the start and comes over it again has run something, and not only stepped back.
const SET_OFF := 10.0

var start: PackedVector2Array
var finish: PackedVector2Array
var gates: Array[PackedVector2Array] = []
var is_running := false
var is_quiet := false
## Seconds since the start.
var time := 0.0
## How many of [member gates] were passed in this lap.
var passed := 0
## Of the lap that came in last, whether it counted or not: what it took, and how many gates it had.
var took := NAN
var had := 0

var _is_round := false
## Across the start, the way that one runs.
var _ahead := Vector2.ZERO
var _round_it := Rect2()
var _has_set_off := false


func _init(start_: PackedVector2Array, finish_: PackedVector2Array, gates_: Array[PackedVector2Array]) -> void:
	start = start_
	_is_round = finish_.is_empty() or finish_ == start_
	finish = start if _is_round else finish_
	gates = gates_
	_ahead = way_ahead(start, gates[0] if not gates.is_empty() else finish)
	_round_it = Rect2(start[0], Vector2.ZERO)
	for line: PackedVector2Array in [start, finish] + gates:
		for at in line:
			_round_it = _round_it.expand(at)


## What is wrong with a track, or "".
static func problem_of(start_: PackedVector2Array, finish_: PackedVector2Array, gates_: Array[PackedVector2Array]) -> String:
	var is_round := finish_.is_empty() or finish_ == start_
	for line: PackedVector2Array in [start_] + ([] if is_round else [finish_]) + gates_:
		if line.size() != 2 or line[0].distance_to(line[1]) < 1.0:
			return "the start, the finish and each gate go from one place to another, a metre or more apart"
	if is_round and gates_.size() < 2:
		return "a round needs two gates or more, or one could turn back halfway"
	var next := gates_[0] if not gates_.is_empty() else finish_
	if absf(way_ahead(start_, next).dot(_middle(next) - _middle(start_))) < 1.0:
		return "what one passes first has to lie before the start, and not beside it"
	return ""


static func _middle(line: PackedVector2Array) -> Vector2:
	return (line[0] + line[1]) / 2.0


## Across [param line], on the side where [param next] is.
static func way_ahead(line: PackedVector2Array, next: PackedVector2Array) -> Vector2:
	var across := (line[1] - line[0]).orthogonal().normalized()
	return across if across.dot(_middle(next) - _middle(line)) >= 0.0 else -across


## Who runs went from [param from] to [param to] in [param delta] seconds. Returns what happened, mostly one thing.
func step(from: Vector2, to: Vector2, delta: float) -> PackedInt32Array:
	var happened := PackedInt32Array()
	if from.distance_to(to) > FASTEST * delta + 1.0:
		# Put somewhere else.
		return _give_up() if is_running else happened
	# What is crossed, in its order: [share of the step, line]; -1 is the start, and -2 a finish that isn't.
	var crossed: Array[Vector2] = []
	for i in range(-1 if _is_round else -2, gates.size()):
		var line := start if i == -1 else finish if i == -2 else gates[i]
		var share := _share(from, to, line)
		if share >= 0.0 and (i != -1 or (to - from).dot(_ahead) > 0.0):
			crossed.append(Vector2(share, i))
	crossed.sort()
	var gone := 0.0
	for one in crossed:
		if is_running:
			time += delta * (one.x - gone)
		gone = one.x
		match int(one.y):
			-1:
				var comes_in := is_running and _is_round and (_has_set_off or passed > 0)
				happened.append(_come_in() if comes_in else STARTED)
				is_running = true
				is_quiet = comes_in
				_has_set_off = false
				time = 0.0
				passed = 0
			-2:
				if is_running:
					happened.append(_come_in())
					is_running = false
			var gate:
				if is_running and gate == passed:
					passed += 1
					is_quiet = false
					happened.append(PASSED)
	if is_running:
		time += delta * (1.0 - gone)
		_has_set_off = _has_set_off or to.distance_to(_middle(start)) > SET_OFF
		if time > LONGEST or not _round_it.grow(AWAY).has_point(to):
			happened.append_array(_give_up())
	return happened


func _come_in() -> int:
	took = time
	had = passed
	return FINISHED if passed == gates.size() else MISSED


func _give_up() -> PackedInt32Array:
	var was_quiet := is_quiet
	is_running = false
	is_quiet = false
	passed = 0
	# Nobody knew of a lap that hadn't begun for them.
	return PackedInt32Array() if was_quiet else PackedInt32Array([GAVE_UP])


## Where between [param from] and [param to] one crosses [param line], 0 to 1, or -1. Who stops on it crosses it once.
static func _share(from: Vector2, to: Vector2, line: PackedVector2Array) -> float:
	var along := line[1] - line[0]
	var a := along.cross(from - line[0])
	var b := along.cross(to - line[0])
	if (a < 0.0) == (b < 0.0):
		return -1.0
	var share := a / (a - b)
	var at := (from.lerp(to, share) - line[0]).dot(along) / along.length_squared()
	return share if at >= 0.0 and at <= 1.0 else -1.0
