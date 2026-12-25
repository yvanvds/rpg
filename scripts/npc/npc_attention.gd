class_name NpcAttention
extends RefCounted
## Whom an NPC looks at, and when (docs/design/npcs.md, "Looking at people"; #281).
## No LLM call: it goes by who is there, by what the NPC already holds of the
## player, and by a temperament and a chance of its own, both from one seed. The
## head is turned by the character's Gaze.
##
## [codeblock]
## var attention := NpcAttention.new(hash(npc_id))
## attention.step(0.2, [NpcAttention.Sight.new(player, 2.1, 0.4, true)], regard)
## if attention.subject != null: ...    # It looks at them now.
## [/codeblock]
##
## The player who comes by is looked at for a moment: nearly always from close by,
## and by some NPCs also from further off. Then the NPC leaves them be for a while.
## One that thinks well of them looks longer. One that is wary of them (it suspects
## or fears them, or holds something against them) looks from further away, for long,
## and soon again. Now and then it looks at another NPC who stands near, who may
## look back ([method meet]).

## One person the NPC can see now: how far off, in metres, and at which angle from
## the way its body faces, in radians.
class Sight:
	extends RefCounted
	var who: Node3D
	var distance: float
	var angle: float
	var is_player: bool

	func _init(someone: Node3D, metres: float, radians: float, the_player := false) -> void:
		who = someone
		distance = metres
		angle = absf(radians)
		is_player = the_player


# --- The numbers: first guesses, tuned by eye ----------------------------------

## How far off, in metres, the player is noticed: from close by, at most, and by an
## NPC that is wary of them.
const CLOSE := 3.5
const RANGE := 6.0
const WARY_RANGE := 9.0
## How near another NPC must be to be looked at.
const OTHERS_RANGE := 4.0
## The angle from straight ahead within which someone is noticed.
const FIELD := deg_to_rad(80.0)
## How long the NPC takes to look up, in seconds, and how long it looks (min, max).
const DELAY := Vector2(0.05, 0.5)
const LOOK := Vector2(1.6, 3.6)
const WARY_LOOK := Vector2(5.0, 12.0)
const OTHERS_LOOK := Vector2(1.2, 3.5)
## How long it then leaves them be.
const REST := Vector2(10.0, 28.0)
const WARY_REST := Vector2(1.5, 4.0)
## How long it doesn't care about someone further off whom it chose not to look at.
const PASSED_OVER := Vector2(4.0, 9.0)
## How long after a look someone who comes close counts as new again.
const NEW_AFTER := 90.0
## How long after one look at another NPC it thinks of the next.
const OTHERS_REST := Vector2(5.0, 16.0)
## The chance that someone who is looked at looks back.
const LOOK_BACK := 0.6
## How long someone must be out of sight before the NPC stops looking.
const LOST_SEC := 0.5
## How long it looks on after a talk.
const AFTER_TALK := Vector2(0.6, 1.8)

# -------------------------------------------------------------------------------

## Whom it looks at now, or null.
var subject: Node3D
## The rate its head turns at (Gaze.look_at_point): this look's.
var quickness := Gaze.QUICKNESS
## The NPC's temperament: how often it looks at someone it needn't look at (0 to 1),
## and how long its looks are (about 1).
var curiosity: float
var patience: float

var _rng := RandomNumberGenerator.new()
var _time := 0.0
var _until := 0.0
var _seen_at := 0.0
var _held := false
## Whom it is about to look at, from when, and for how long.
var _next: Node3D
var _next_at := 0.0
var _next_for := 0.0
## From when the player may be looked at again, and from when also far off; when the
## last look at them ended.
var _player_from := 0.0
var _far_from := 0.0
var _last_player_look := -INF
var _others_from := 0.0


func _init(random_seed: int) -> void:
	_rng.seed = random_seed
	curiosity = _rng.randf_range(0.25, 0.8)
	patience = _rng.randf_range(0.75, 1.3)
	_others_from = _between(OTHERS_REST)


## What the NPC [param npc_id] makes of the player, from what is recorded: x is how
## wary it is of them and y how fond, each from 0 to 1.
static func regard(npc_id: String, memory: NpcMemory, events: WorldEvents) -> Vector2:
	if memory != null and (memory.attitude <= -20 or memory.last_mood == "afraid"
			or not memory.worst_grievance().is_empty()):
		return Vector2(1.0, 0.0)
	if events != null and not NpcSuspicion.suspected(npc_id, events, NpcSuspicion.REFUSE_TRADE).is_empty():
		return Vector2(1.0, 0.0)
	return Vector2(0.0, clampf(memory.attitude / 60.0, 0.0, 1.0) if memory != null else 0.0)


## Whether it matters now which other NPCs are in sight.
func minds_others() -> bool:
	return not _held and (subject != null or _next != null or _time >= _others_from)


## Goes [param delta] seconds on, with everyone in [param sights] in view (the other
## NPCs only when [method minds_others]).
## [param regard_now] gives the [method regard]; it is only asked when it matters.
func step(delta: float, sights: Array[Sight], regard_now: Callable) -> void:
	var others_too := minds_others()  # Whether the caller put them in sights.
	_time += delta
	if not is_instance_valid(subject):
		subject = null
	if not is_instance_valid(_next):
		_next = null
	if _held:
		return
	if subject != null:
		if _find(subject, sights) != null:
			_seen_at = _time
		if _time >= _until or _time - _seen_at > LOST_SEC:
			_stop()
	elif _next != null:
		if _time >= _next_at:
			if _find(_next, sights) != null:
				_start()
			_next = null
	else:
		_choose(sights, regard_now, others_too)


## Looks at [param who] and at nobody else until [method release]: they talk.
func hold(who: Node3D) -> void:
	_held = true
	_next = null
	subject = who
	quickness = Gaze.QUICKNESS


## The talk is over: it looks after them for a moment, and lets them be.
func release() -> void:
	if not _held:
		return
	_held = false
	_until = _time + _between(AFTER_TALK)
	_seen_at = _time
	_last_player_look = _until
	_player_from = _until + _between(REST)


## [param other], an NPC, looks at this one: it may look back.
func meet(other: Node3D) -> void:
	if subject == null and _next == null and _rng.randf() < LOOK_BACK:
		_plan(other, _between(OTHERS_LOOK) * patience, 0.3)


## Looks at nobody, and is about to look at nobody.
func clear() -> void:
	if not _held:
		subject = null
		_next = null


func _choose(sights: Array[Sight], regard_now: Callable, others_too: bool) -> void:
	for sight in sights:
		if sight.is_player and sight.angle <= FIELD and _time >= _player_from and _choose_player(sight, regard_now):
			return
	if not others_too or _time < _others_from:
		return
	var others := sights.filter(func(sight: Sight) -> bool:
		return not sight.is_player and sight.angle <= FIELD and sight.distance <= OTHERS_RANGE)
	_others_from = _time + _between(OTHERS_REST)
	if not others.is_empty():
		_plan(others[_rng.randi_range(0, others.size() - 1)].who, _between(OTHERS_LOOK) * patience)


## Whether the NPC will look at the player at [param sight].
func _choose_player(sight: Sight, regard_now: Callable) -> bool:
	if sight.distance > WARY_RANGE or (sight.distance > CLOSE and _time < _far_from):
		return false
	var now: Vector2 = regard_now.call()
	var wary := now.x > 0.0
	if wary:
		_plan(sight.who, _between(WARY_LOOK))
		_player_from = _next_at + _next_for + _between(WARY_REST)
		return true
	if sight.distance > RANGE:
		return false
	var close := sight.distance <= CLOSE
	var is_new := _time - _last_player_look > NEW_AFTER
	if not (close and is_new) and _rng.randf() >= curiosity + 0.3 * now.y:
		if close:
			_player_from = _time + _between(PASSED_OVER)
		else:
			_far_from = _time + _between(PASSED_OVER)
		return false
	_plan(sight.who, _between(LOOK) * patience * (1.0 + now.y))
	_player_from = _next_at + _next_for + _between(REST) * (1.0 - 0.4 * now.y)
	_last_player_look = _next_at + _next_for
	return true


func _plan(who: Node3D, how_long: float, least_delay := 0.0) -> void:
	_next = who
	_next_at = _time + least_delay + _between(DELAY)
	_next_for = how_long


func _start() -> void:
	subject = _next
	_until = _time + _next_for
	_seen_at = _time
	quickness = Gaze.QUICKNESS * _rng.randf_range(0.75, 1.15)


func _stop() -> void:
	subject = null
	_others_from = maxf(_others_from, _time + OTHERS_REST.x * 0.4)


func _find(who: Node3D, sights: Array[Sight]) -> Sight:
	for sight in sights:
		if sight.who == who:
			return sight
	return null


func _between(range_sec: Vector2) -> float:
	return _rng.randf_range(range_sec.x, range_sec.y)
