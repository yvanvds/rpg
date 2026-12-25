class_name FaceLife
extends RefCounted
## What moves a character's face over time (docs/design/player-character.md, "Faces that
## live"; #286): it blinks, its eyes move, it shows a mood and its mouth moves while it
## speaks. It drives a [CharacterFace], and takes no LLM call. All its chances come from
## one seed, so each character has moments of its own.
##
## [codeblock]
## var life := FaceLife.new(CharacterFace.of(model), hash(npc_id))
## life.set_rest("happy", 0.25)     # The face at rest; still fits a warm person.
## life.feel("angry")               # In a talk: a turn's mood.
## life.relax()                     # After it.
## life.step(delta, gaze.for_eyes(), gaze.is_looking(), is_speaking)   # Every frame.
## [/codeblock]
##
## A mood is strongest as it begins, and is then held lightly. Moods go over into each
## other by a spring, so none ever jumps.

# --- The numbers: tuned by eye -------------------------------------------------

## How near the camera a face must be to be moved, in metres, and how much further it
## then stays so. A head 12 m off is some 15 pixels high.
const SEEN_FROM := 12.0
const SEEN_MARGIN := 1.0

## Between two blinks, in seconds (min, max), and the chance of a second right after.
const BLINK_EVERY := Vector2(1.8, 6.5)
const BLINK_TWICE := 0.15
const TWICE_AFTER := Vector2(0.08, 0.2)
## How long the lids take to close, stay closed and take to open, in seconds.
const CLOSE_SEC := 0.07
const CLOSED_SEC := 0.04
const OPEN_SEC := 0.16
## Eyes that jump further than this, in radians, often blink on the way.
const JUMP := deg_to_rad(14.0)
const JUMP_BLINKS := 0.5
## No two blinks sooner than this after each other but the double ones.
const BLINK_REST := 1.0

## How strongly a mood shows as it begins and when it is held, how long it stays strong,
## and how quickly it then sinks (seconds to go most of two thirds of the way).
const PEAK := 1.0
const HELD := 0.6
const PEAK_SEC := 2.0
const SINK_SEC := 2.0
## The spring's rate, per second, as a mood comes and as it goes after the talk. It is
## most of the way there after about 4 / rate seconds.
const FEEL_RATE := 6.0
const RELAX_RATE := 1.8
## How far the head leans to one side in a mood, in radians.
const TILTS := {"curious": deg_to_rad(8.0), "sad": deg_to_rad(4.0)}

## How quickly the eyes get to where they look, per second.
const EYE_RATE := 35.0
## The furthest they turn to the side by themselves; the head has to do the rest.
const EYES_SIDE := deg_to_rad(27.0)
## Looking at someone: how long the eyes rest on one spot of the face, and how far apart
## those are (yaw, pitch).
const SPOT_SEC := Vector2(0.5, 2.0)
const SPOT := Vector2(deg_to_rad(1.8), deg_to_rad(1.5))
## They look away for a moment, so that nobody stares: how often, for how long, and how
## far (to the side, and down to up).
const AWAY_EVERY := Vector2(3.0, 8.0)
const AWAY_SEC := Vector2(0.4, 1.2)
const AWAY_SIDE := Vector2(deg_to_rad(9.0), deg_to_rad(19.0))
const AWAY_PITCH := Vector2(deg_to_rad(-12.0), deg_to_rad(4.0))
## The time between looks away, in some moods and while speaking, times this.
const AWAY_IN_MOOD := {"angry": 2.5, "sad": 0.6, "afraid": 0.6}
const AWAY_SPEAKING := 0.7
## Looking at nobody: how long at one spot, and how far from straight ahead it is.
const WANDER_SEC := Vector2(0.7, 3.5)
const WANDER := Vector2(deg_to_rad(15.0), deg_to_rad(5.0))

## Mouth poses for speech, roughly a, e, o, u, m and s. They needn't match the words.
const SOUNDS: Array[Dictionary] = [
	{&"mouth_open": 0.5, &"lips_part": 0.3},
	{&"mouth_open": 0.25, &"lips_wide": 0.35, &"lips_part": 0.4},
	{&"mouth_open": 0.35, &"lips_round": 0.55},
	{&"mouth_open": 0.15, &"lips_round": 0.75},
	{&"lips_press": 0.35},
	{&"mouth_open": 0.08, &"lips_wide": 0.25, &"lips_part": 0.5},
]
const SOUND_SEC := Vector2(0.1, 0.22)
const LOUDNESS := Vector2(0.55, 1.0)
## A phrase is so many sounds long, and the mouth then rests for a moment.
const PHRASE := Vector2i(6, 16)
const PHRASE_REST := Vector2(0.15, 0.4)
## How quickly the mouth goes to a sound's pose, per second, and closes at the end.
const MOUTH_RATE := 17.0
## How much of a mood's mouth is left while it speaks.
const MOOD_MOUTH_SPEAKING := 0.6
## The brows stress a phrase now and then: the chance, how far, and for how long.
const STRESS := 0.5
const STRESS_WEIGHT := 0.4
const STRESS_SEC := 0.6

# -------------------------------------------------------------------------------

## The mood it shows now, or "" for the face at rest.
var mood := ""

var _face: CharacterFace
## The blinks have chances of their own: they stay the same whatever else happens.
var _blinks := RandomNumberGenerator.new()
var _rng := RandomNumberGenerator.new()
var _awake := true
var _tilt_side := 1.0

var _rest_mood := ""
var _rest_strength := 0.0
var _mood_time := 0.0
## Mood -> how strongly it shows, and how fast that changes.
var _moods := {}
var _rate := FEEL_RATE

var _blink_in: float
## Seconds since the blink began, or since the last one ended (negative: none now).
var _blink_time := -1.0
var _since_blink := INF

var _eyes := Vector2.ZERO
var _eye_goal := Vector2.ZERO
var _eye_offset := Vector2.ZERO
var _eyes_stay := 0.0
var _away_in: float
var _was_looking := false

var _sound := {}
var _mouth := {}
var _sound_left := 0.0
var _sounds_left := 0
var _speaking := 0.0
var _stress_time := INF


## Moves [param face]; two lives with the same [param random_seed] do the same.
func _init(face: CharacterFace, random_seed: int) -> void:
	_face = face
	_blinks.seed = random_seed
	_rng.seed = hash(random_seed)
	_tilt_side = 1.0 if _rng.randf() < 0.5 else -1.0
	_blink_in = _blinks.randf_range(0.2, BLINK_EVERY.y)
	_away_in = _between(AWAY_EVERY)


## Whether the camera is near enough to see [param who]'s face; [param was_seen]: it was
## until now. Without a camera, it is.
static func is_seen(who: Node3D, was_seen: bool) -> bool:
	var camera := who.get_viewport().get_camera_3d()
	if camera == null:
		return true
	var reach := SEEN_FROM + (SEEN_MARGIN if was_seen else 0.0)
	return camera.global_position.distance_squared_to(who.global_position) < reach * reach


## The face at rest: [param rest_mood] (one of CharacterFace.MOODS), lightly.
func set_rest(rest_mood: String, strength: float) -> void:
	_rest_mood = rest_mood
	_rest_strength = strength


## Shows [param new_mood], strongly at first. A neutral or unknown one is the face at rest.
func feel(new_mood: String) -> void:
	mood = new_mood if not CharacterFace.MOODS.get(new_mood, {}).is_empty() else ""
	_mood_time = 0.0
	_rate = FEEL_RATE


## Lets the mood fade to the face at rest.
func relax() -> void:
	mood = ""
	_rate = RELAX_RATE


## How strongly [param of_mood] shows now, 0 to 1.
func strength_of(of_mood: String) -> float:
	return _moods.get(of_mood, Vector2.ZERO).x


## How far the head leans now in this mood, in radians, for Gaze.tilt.
func get_tilt() -> float:
	return TILTS.get(mood, 0.0) * _tilt_side


## Whether it is moved now ([method step]) or left at rest ([method sleep]).
func is_awake() -> bool:
	return _awake


## Puts the face at rest, for as long as nobody can see it.
func sleep() -> void:
	if not _awake:
		return
	_awake = false
	_moods.clear()
	_mouth.clear()
	_speaking = 0.0
	_blink_time = -1.0
	_eyes = Vector2.ZERO
	_face.set_face({}, Vector2.ZERO)


## Goes [param delta] seconds on. [param look] is where the eyes have to turn to, from the
## head's forward axis (Gaze.for_eyes), [param looking] whether that is something it looks
## at, and [param speaking] whether it speaks.
func step(delta: float, look: Vector2, looking: bool, speaking: bool) -> void:
	_awake = true
	_step_eyes(delta, look, looking, speaking)
	_step_moods(delta)
	_step_mouth(delta, speaking)
	var closed := _step_blink(delta)
	var weights := _mix()
	if closed > 0.0:
		weights[&"blink_l"] = closed
		weights[&"blink_r"] = closed
	_face.set_face(weights, _eyes)


func _step_blink(delta: float) -> float:
	if _blink_time < 0.0:
		_since_blink += delta
		_blink_in -= delta
		if _blink_in > 0.0:
			return 0.0
		_blink_time = 0.0
		_blink_in = _between(TWICE_AFTER if _blinks.randf() < BLINK_TWICE else BLINK_EVERY, _blinks)
	else:
		_blink_time += delta
	if _blink_time < CLOSE_SEC:
		return smoothstep(0.0, CLOSE_SEC, _blink_time)
	var opening := _blink_time - CLOSE_SEC - CLOSED_SEC
	if opening < OPEN_SEC:
		return 1.0 - smoothstep(0.0, OPEN_SEC, opening)
	_blink_time = -1.0
	_since_blink = 0.0
	return 0.0


func _step_eyes(delta: float, look: Vector2, looking: bool, speaking: bool) -> void:
	_eyes_stay -= delta
	_away_in -= delta / (AWAY_SPEAKING if speaking else 1.0) / AWAY_IN_MOOD.get(mood, 1.0)
	if looking != _was_looking:
		# At once to whom it looks at, and ahead again after.
		_was_looking = looking
		_eye_offset = Vector2.ZERO
		_eyes_stay = _between(SPOT_SEC)
		_away_in = _between(AWAY_EVERY)
	elif looking and _away_in <= 0.0:
		_away_in = _between(AWAY_EVERY)
		_eyes_stay = _between(AWAY_SEC)
		_eye_offset = Vector2(_between(AWAY_SIDE) * (1.0 if _rng.randf() < 0.5 else -1.0), _between(AWAY_PITCH))
	elif _eyes_stay <= 0.0:
		_eyes_stay = _between(SPOT_SEC if looking else WANDER_SEC)
		var spread := SPOT if looking else WANDER
		# Two throws: more often near the middle.
		_eye_offset = spread * Vector2(_rng.randf() - _rng.randf(), _rng.randf() - _rng.randf())
	var goal := look + _eye_offset
	goal = Vector2(clampf(goal.x, -EYES_SIDE, EYES_SIDE), clampf(goal.y, -CharacterFace.MAX_DOWN, CharacterFace.MAX_UP))
	if goal.distance_to(_eye_goal) > JUMP and _blink_time < 0.0 and _since_blink > BLINK_REST \
			and _rng.randf() < JUMP_BLINKS:
		_blink_in = 0.0
	_eye_goal = goal
	_eyes += (goal - _eyes) * (1.0 - exp(-EYE_RATE * delta))


func _step_moods(delta: float) -> void:
	_mood_time += delta
	var shown := mood if mood != "" else _rest_mood
	var strength := _rest_strength
	if mood != "":
		strength = HELD + (PEAK - HELD) * exp(-maxf(_mood_time - PEAK_SEC, 0.0) / SINK_SEC)
	if strength > 0.0 and not _moods.has(shown):
		_moods[shown] = Vector2.ZERO
	var decay := exp(-_rate * delta)
	for one: String in _moods.keys():
		var now: Vector2 = _moods[one]
		var wanted := strength if one == shown else 0.0
		# A critically damped spring, the same at any frame rate.
		var offset := now.x - wanted
		var push := (now.y + offset * _rate) * delta
		now = Vector2(wanted + (offset + push) * decay, (now.y - push * _rate) * decay)
		if wanted == 0.0 and absf(now.x) < 0.002 and absf(now.y) < 0.002:
			_moods.erase(one)
		else:
			_moods[one] = now


func _step_mouth(delta: float, speaking: bool) -> void:
	_speaking = move_toward(_speaking, 1.0 if speaking else 0.0, delta / 0.15)
	_stress_time += delta
	if speaking:
		_sound_left -= delta
		if _sound_left <= 0.0:
			_next_sound()
	else:
		_sound = {}
		_sound_left = 0.0
		_sounds_left = 0
	if _sound.is_empty() and _mouth.is_empty():
		return
	var share := 1.0 - exp(-MOUTH_RATE * delta)
	for shape: StringName in _sound:
		if not _mouth.has(shape):
			_mouth[shape] = 0.0
	for shape: StringName in _mouth.keys():
		var wanted: float = _sound.get(shape, 0.0)
		_mouth[shape] = lerpf(_mouth[shape], wanted, share)
		if wanted == 0.0 and _mouth[shape] < 0.01:
			_mouth.erase(shape)


func _next_sound() -> void:
	if _sounds_left < 0:
		# The phrase is over.
		_sounds_left = 0
		_sound = {}
		_sound_left = _between(PHRASE_REST)
		return
	if _sounds_left == 0:
		_sounds_left = _rng.randi_range(PHRASE.x, PHRASE.y)
		if _rng.randf() < STRESS:
			_stress_time = 0.0
	_sounds_left -= 1
	if _sounds_left == 0:
		_sounds_left = -1
	_sound_left = _between(SOUND_SEC)
	var before := _sound
	var loud := _between(LOUDNESS)
	var next := SOUNDS[_rng.randi_range(0, SOUNDS.size() - 1)]
	while next.keys() == before.keys():
		next = SOUNDS[_rng.randi_range(0, SOUNDS.size() - 1)]
	_sound = {}
	for shape: StringName in next:
		_sound[shape] = next[shape] * loud


## The shapes' weights for the moods, the speech and its stress together.
func _mix() -> Dictionary:
	var weights := {}
	for one: String in _moods:
		var strength: float = _moods[one].x
		var shapes: Dictionary = CharacterFace.MOODS.get(one, {})
		for shape: StringName in shapes:
			var weight: float = shapes[shape] * strength
			if _speaking > 0.0 and shape in CharacterFace.MOUTH_SHAPES:
				# Pressed lips can't speak.
				weight *= lerpf(1.0, 0.0 if shape == &"lips_press" else MOOD_MOUTH_SPEAKING, _speaking)
			weights[shape] = weights.get(shape, 0.0) + weight
	for shape: StringName in _mouth:
		weights[shape] = weights.get(shape, 0.0) + _mouth[shape]
	if _stress_time < STRESS_SEC:
		var stress := STRESS_WEIGHT * sin(PI * _stress_time / STRESS_SEC)
		for shape: StringName in [&"brow_down"] if mood in ["angry", "annoyed"] else [&"brow_up_l", &"brow_up_r"]:
			weights[shape] = weights.get(shape, 0.0) + stress
	for shape: StringName in weights:
		weights[shape] = clampf(weights[shape], 0.0, 1.0)
	return weights


func _between(span: Vector2, rng := _rng) -> float:
	return rng.randf_range(span.x, span.y)
