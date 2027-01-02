class_name LapClock
extends Node3D
## The clock that a gnome put at the finish of a race track (#580; docs/design/plots.md, "The gnome's clock"). It starts by itself when the player crosses the start, and stops when they come in ([LapRun]). Its large hand goes
## round in a minute and the small one in ten; of its plates the upper row has the time of this lap, and after it that of the last one, and the lower row the best ([LapTimes]). For each gate it lifts an arm, so one sees
## which one was missed: then the lap doesn't count, and it says so.
##
## tools/plots/plot_clock.gd makes it, with the track from the data of the plot, whose node it is in. The parts that move are its children, by the names used here.

## Seconds from tick to tick; the pendulum goes there and back in two of them.
const TICK := 0.5
## Of a row of plates: how high its figures are. There are four in each: minutes, tens of seconds, seconds, tenths.
const ROWS: Dictionary[String, float] = {"Now": 0.27, "Best": 0.2}
const PLATES := 4
## At most so many arms: with more gates than that each has more than one.
const ARMS := 8
const BELLS := 3
## What the plates say when a lap doesn't count, and for how many seconds.
const NO := "NOPE"
const SAYS_NO := 7.0
## Seconds in which a plate turns round; and turns in a second of the last one, which nobody can read while it runs.
const FLIPS := 0.22
const WHIRLS := 3.4
## Turns of an arm that is up, and how wide the pendulum goes.
const ARM_UP := 2.15
const SWINGS := 0.3
## The wheels: turns for each tick.
const WHEELS: Dictionary[String, float] = {"Wheel0": 1.0 / 20.0, "Wheel1": -1.0 / 11.0, "Wheel2": 1.0 / 8.0, "Key": -1.0 / 14.0}
## For a best time its hat comes up so far, and turns, for so many seconds.
const HAT_UP := 0.42
const CHEERS := 5.5
## What it says goes at so many metres; with how large it is, that is long past where one can read it.
const FAR_WORDS := 75.0
## The parts that cast no shadow.
const FLAT: Array[String] = ["Now", "Best", "Hand", "Minutes", "Arm", "Bell", "Key"]
const THICKER := 5
const INK := Color(0.07, 0.05, 0.035)
const HEARD := 60.0
const RATE := 22050

## Under this name the player's times are kept, and saved.
@export var track := ""
## The lines of the track (LapRun), x and z seen from the plot.
@export var start := PackedVector2Array()
@export var finish := PackedVector2Array()
@export var gates: Array[PackedVector2Array] = []
## What is engraved on it: each {"text", "at": Transform3D, "high", "on": the name of the part, or ""}.
@export var says: Array[Dictionary] = []

## Whose laps it times: the player, when nobody else is named.
var runner: Node3D
var run: LapRun

var _times := LapTimes.new()
var _was := Vector3.INF
## What its hands show now, in seconds.
var _shown := 0.0
var _ticks := 0
var _says_no := 0.0
var _cheers := 0.0
var _swing := 0.0
var _goes := 0.0
var _plates: Array[Dictionary] = []
var _arms: Array[Node3D] = []
var _arms_at := PackedFloat32Array()
var _bells: Array[Node3D] = []
var _struck := PackedFloat32Array()
## Strokes of a bell that are still to come: [seconds, bell].
var _strokes: Array[Vector2] = []
var _hat: Node3D
var _hat_at := Vector3.ZERO
var _voices: Dictionary[StringName, AudioStreamPlayer3D] = {}

static var _sounds: Dictionary[StringName, AudioStreamWAV] = {}
static var _making := -1


func _ready() -> void:
	run = LapRun.new(start, finish, gates)
	for word in says:
		_write(get_node(NodePath(word.on)) if not String(word.on).is_empty() else self, word.text, word.at, word.high)
	for row in ROWS:
		for i in PLATES:
			var plate := get_node(NodePath("%s%d" % [row, i])) as Node3D
			_plates.append({"node": plate, "row": row, "i": i, "turned": plate.basis, "label": _write(plate, "-", Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.016)), ROWS[row]), "gone": 1.0, "next": "-"})
	for i in ARMS:
		if has_node(NodePath("Arm%d" % i)):
			_arms.append(get_node(NodePath("Arm%d" % i)))
	_arms_at.resize(_arms.size())
	for i in BELLS:
		_bells.append(get_node(NodePath("Bell%d" % i)))
	_struck.resize(BELLS)
	_struck.fill(10.0)
	# What lies close before the clock casts no shadow that one would see, and each would be drawn again for the sun and both lanterns.
	for child in get_children():
		if FLAT.any(func(begins: String) -> bool: return child.name.begins_with(begins)):
			for mesh: GeometryInstance3D in child.find_children("*", "GeometryInstance3D", true, false):
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hat = get_node(^"Hat")
	_hat_at = _hat.position
	_prepare()


func _write(on: Node3D, text: String, at: Transform3D, high: float) -> CutWords:
	var label := CutWords.new()
	label.text = text
	label.high = high
	label.modulate = INK
	# Thin letters go pale a few metres off.
	label.outline_size = THICKER
	label.double_sided = false
	label.shaded = true
	label.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	label.visibility_range_end = FAR_WORDS
	label.transform = at
	on.add_child(label)
	return label


# -- Who runs ----------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not is_instance_valid(runner):
		_was = Vector3.INF
		runner = get_tree().get_first_node_in_group(Player.GROUP)
		if runner == null:
			return
	if runner is Player:
		_times = (runner as Player).lap_times
	var here := (get_parent() as Node3D).to_local(runner.global_position)
	if _was != Vector3.INF:
		for what in run.step(Vector2(_was.x, _was.z), Vector2(here.x, here.z), delta):
			_take_note(what)
	_was = here


func _take_note(what: int) -> void:
	match what:
		LapRun.STARTED:
			_says_no = 0.0
			_ticks = 0
			_strike([Vector2(0.0, 1)])
		LapRun.PASSED:
			_says_no = 0.0
			_say(&"clack", 0.0)
		LapRun.FINISHED:
			_says_no = 0.0
			if _times.add(track, run.took):
				_cheers = CHEERS
				_strike([Vector2(0.0, 0), Vector2(0.17, 1), Vector2(0.34, 2), Vector2(0.68, 1), Vector2(0.85, 2), Vector2(1.3, 0), Vector2(1.32, 2)])
			else:
				_strike([Vector2(0.0, 1), Vector2(0.3, 0)])
		LapRun.MISSED:
			_says_no = SAYS_NO
			_say(&"honk", 0.0)
		LapRun.GAVE_UP:
			_say(&"clack", -6.0)


## Whether it times a lap that whoever runs it knows of.
func is_timing() -> bool:
	return run.is_running and not run.is_quiet


## What its plates say: the lap, and the best one.
func reads() -> PackedStringArray:
	var now := PackedStringArray()
	for row in ROWS:
		now.append("".join(range(PLATES).map(func(i: int) -> String: return _wants(row, i))))
	return now


func _wants(row: String, i: int) -> String:
	if row == "Best":
		return figures(_times.best(track))[i]
	if is_timing():
		return figures(run.time)[i]
	return NO[i] if _says_no > 0.0 else figures(_times.last(track))[i]


## A time as four figures: minutes, tens of seconds, seconds, and tenths, of which none is given away.
static func figures(seconds: float) -> String:
	if is_nan(seconds):
		return "----"
	var tenths := mini(floori(seconds * 10.0 + 0.0001), 5999)
	return "%d%02d%d" % [tenths / 600, tenths / 10 % 60, tenths % 10]


# -- What one sees -----------------------------------------------------------------------------

func _process(delta: float) -> void:
	var runs := is_timing()
	_says_no = maxf(_says_no - delta, 0.0)
	_cheers = maxf(_cheers - delta, 0.0)
	_turn_hands(delta, runs)
	_turn_plates(delta, runs)
	# As many arms up as gates were passed; what one missed stays to be seen for a while.
	var up := run.had if _says_no > 0.0 else run.passed if is_timing() else 0
	for i in _arms.size():
		var goes := 1.0 if up * _arms.size() > i * maxi(gates.size(), 1) else 0.0
		_arms_at[i] = lerpf(_arms_at[i], goes, 1.0 - exp(-delta * 9.0))
		_arms[i].rotation.z = ARM_UP * _arms_at[i] * (1.0 - 0.12 * sin(PI * _arms_at[i]))
	for stroke in _strokes.duplicate():
		_strokes.erase(stroke)
		if stroke.x > delta:
			_strokes.append(Vector2(stroke.x - delta, stroke.y))
		else:
			_struck[int(stroke.y)] = 0.0
			_say(&"bell", -2.0, [1.0, 1.19, 1.5][int(stroke.y)])
	for i in BELLS:
		_struck[i] = minf(_struck[i] + delta, 10.0)
		_bells[i].rotation.z = 0.34 * exp(-2.1 * _struck[i]) * sin(15.0 * _struck[i]) if _struck[i] < 4.0 else 0.0
	if _cheers > 0.0 or _hat.position != _hat_at:
		var gone := CHEERS - _cheers
		_hat.position = _hat_at + Vector3.UP * HAT_UP * smoothstep(0.0, 0.25, gone) * smoothstep(0.0, 0.5, _cheers) * (1.0 + 0.16 * sin(gone * 9.0))
		_hat.rotation.y = TAU * 6.0 * smoothstep(0.0, CHEERS, gone)


func _turn_hands(delta: float, runs: bool) -> void:
	var to := run.time if runs else (0.0 if _says_no > 0.0 or is_nan(_times.last(track)) else _times.last(track))
	if runs:
		# From tick to tick, each time a little too far.
		var ticks := floori(run.time / TICK)
		var since := fposmod(run.time, TICK)
		to = (ticks - exp(-26.0 * since) * cos(34.0 * since)) * TICK if ticks > 0 else 0.0
		if ticks > _ticks:
			_say(&"tick", -9.0, 1.0 if ticks % 2 else 0.84)
		_ticks = ticks
		_goes += delta
	_shown = to if absf(_shown - to) < 2.0 * TICK else lerpf(_shown, to, 1.0 - exp(-delta * 9.0))
	get_node(^"Hand").rotation.z = -TAU * _shown / 60.0
	get_node(^"Minutes").rotation.z = -TAU * _shown / 600.0
	for wheel in WHEELS:
		get_node(NodePath(wheel)).rotation.z = TAU * WHEELS[wheel] * _shown / TICK
	_swing = lerpf(_swing, 1.0 if runs else 0.0, 1.0 - exp(-delta * (3.0 if runs else 0.7)))
	if not runs and _swing > 0.01:
		_goes += delta
	get_node(^"Pendulum").rotation.z = SWINGS * _swing * sin(PI * _goes / TICK)


func _turn_plates(delta: float, runs: bool) -> void:
	for plate in _plates:
		var wants := _wants(plate.row, plate.i)
		var turned := 0.0
		if runs and plate.row == "Now" and plate.i == PLATES - 1:
			turned = TAU * fposmod(run.time * WHIRLS, 1.0)
			plate.label.text = wants
			plate.next = wants
			plate.gone = 1.0
		else:
			if plate.next != wants and plate.gone >= 1.0:
				plate.next = wants
				plate.gone = 0.0
			if plate.gone < 1.0:
				# Half round with the old figure, and half with the new one.
				plate.gone = minf(plate.gone + delta / FLIPS, 1.0)
				turned = PI * (plate.gone if plate.gone < 0.5 else plate.gone - 1.0)
				if plate.gone >= 0.5:
					plate.label.text = plate.next
		plate.node.basis = (plate.turned as Basis) * Basis(Vector3.RIGHT, turned)


# -- What one hears ----------------------------------------------------------------------------

func _strike(strokes: Array[Vector2]) -> void:
	_strokes.assign(strokes)


func _say(id: StringName, louder: float, pitch := 1.0) -> void:
	var sound := _sound(id)
	if not _voices.has(id):
		var voice := AudioStreamPlayer3D.new()
		voice.name = String(id).capitalize()
		voice.stream = sound
		voice.bus = Bees.BUS
		voice.unit_size = 9.0
		voice.max_distance = HEARD
		voice.max_polyphony = 4
		voice.position = _hat_at
		add_child(voice)
		_voices[id] = voice
	_voices[id].volume_db = louder
	_voices[id].pitch_scale = pitch
	_voices[id].play()


## Its sounds are worked out once, on another thread, when the first clock comes into the world.
static func _prepare() -> void:
	if _making < 0 and _sounds.is_empty():
		_making = WorkerThreadPool.add_task(_make_sounds)


static func _sound(id: StringName) -> AudioStreamWAV:
	_prepare()
	if _making >= 0:
		WorkerThreadPool.wait_for_task_completion(_making)
		_making = -1
	return _sounds.get(id)


static func _make_sounds() -> void:
	var chance := RandomNumberGenerator.new()
	chance.seed = 580
	_sounds[&"tick"] = _wave(0.12, func(t: float) -> float:
		return (0.5 * chance.randf_range(-1.0, 1.0) * exp(-420.0 * t) + 0.5 * sin(TAU * 1180.0 * t) * exp(-75.0 * t) + 0.3 * sin(TAU * 2930.0 * t) * exp(-130.0 * t)) * smoothstep(0.0, 0.0006, t))
	_sounds[&"clack"] = _wave(0.3, func(t: float) -> float:
		var second := maxf(t - 0.07, 0.0)
		return 0.6 * chance.randf_range(-1.0, 1.0) * (exp(-160.0 * t) + 0.5 * exp(-160.0 * second) * float(t > 0.07)) + 0.45 * sin(TAU * 540.0 * t) * exp(-28.0 * t))
	# A small bell, with what makes it a bell and no whistle: its overtones are out of tune.
	_sounds[&"bell"] = _wave(2.4, func(t: float) -> float:
		var sum := 0.0
		for one: Vector3 in [Vector3(1.0, 0.4, 1.9), Vector3(2.0, 0.22, 2.6), Vector3(2.41, 0.16, 3.4), Vector3(3.01, 0.14, 4.5), Vector3(4.17, 0.1, 7.0), Vector3(5.43, 0.07, 10.0)]:
			sum += one.y * sin(TAU * 784.0 * one.x * t) * exp(-one.z * t)
		return sum * smoothstep(0.0, 0.0015, t) * (1.0 - smoothstep(2.0, 2.4, t)))
	# A horn with a ball to squeeze: twice, and the second time it knows that it is of no use.
	_sounds[&"honk"] = _wave(1.15, func(t: float) -> float:
		var second := t > 0.36
		var since := t - 0.36 if second else t
		var long := 0.72 if second else 0.26
		var pitch := 233.0 - (60.0 * since if second else 12.0 * since)
		var tooth := fposmod(pitch * since - 9.0 * since * since * float(second), 1.0)
		var reed := (2.0 * tooth - 1.0) * 0.4 + sin(TAU * tooth) * 0.35 + sin(TAU * 3.0 * tooth) * 0.25
		return reed * 0.7 * smoothstep(0.0, 0.02, since) * (1.0 - smoothstep(long - 0.1, long, since)))


static func _wave(seconds: float, at: Callable) -> AudioStreamWAV:
	var count := roundi(seconds * RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		data.encode_s16(i * 2, int(clampf(at.call(float(i) / RATE), -1.0, 1.0) * 30000.0))
	var made := AudioStreamWAV.new()
	made.format = AudioStreamWAV.FORMAT_16_BITS
	made.mix_rate = RATE
	made.data = data
	return made
