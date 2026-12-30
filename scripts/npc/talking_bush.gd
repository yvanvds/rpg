class_name TalkingBush
extends Npc
## The burning bush, which talks (#462; docs/design/npcs.md, "The burning bush"). The player talks with it as with any NPC: the same
## [Conversation], brain and memory, with its sheet in data/voices/. But it stands where it stands. It is the bush that [WonderField] draws
## and makes solid: this is only its voice, and has no body, no gaze and no schedule.
##
## [b]By itself[/b] it says lines that are written in its sheet ("calls"), picked by plain rules, with no LLM: when the player comes near, by
## what it remembers of them; when they walk off after a talk; and once more when they are gone. Each list is gone through in a random
## order before a line comes again.
##
## [b]Its flames answer[/b] ([member FireLight.burns]): they rise when it is proud or angry, flicker while it listens, beat along as it speaks,
## and sink when it sulks, for some minutes after somebody left it standing.

const SCENE := "res://scenes/npc/talking_bush.tscn"
const ID := "burning_bush"

## Metres from its middle from where on it speaks to who comes, and beyond which they are away and it may speak again.
const NEAR := 9.0
const AWAY := 30.0
## So many metres farther than where the talk ended the player is walking off, and from so far from the bush they are gone; or, when they come
## back to within so many metres of where it ended, they have thought better of it.
const WALKS_OFF := 2.5
const GONE := 14.0
const COMES_BACK := 0.8
## How far it can be heard.
const HEARD := 45.0
## Seconds for which what it called out is still what the talk opens with.
const JUST_SAID := 30.0
## How near one steps up to it, in metres from its middle; where its fire ends to who wants to talk; and from how far off they do.
const TALKS_FROM := 2.7
const EDGE := 1.6
const RELEASES := 6.5
## The middle of its flames, which one looks at in a talk, and how much of them the camera shows as if it were a head, in metres.
const MIDDLE := 1.15
const FACE := 0.55
const NAMEPLATE := 3.15

## How high it burns in each mood; by itself, 1.
const BURNS_IN := {"neutral": 1.05, "happy": 1.35, "annoyed": 1.4, "angry": 1.75, "sad": 0.5, "afraid": 0.4, "curious": 1.15}
## And while it calls out, by the list; the others as when somebody is near.
const BURNS_CALLING := {"first": 1.45, "back": 1.4, "leaving": 1.75, "cut": 1.8, "gone": 0.5, "wary": 1.25, "fond": 1.3}
const BURNS_WITH_COMPANY := 1.12
## How low it is when it sulks, and for how many seconds.
const SULKS := 0.42
const SULKS_FOR := 240.0
## How fast the flames follow, per second; how much they flicker as it listens and beat as it speaks, and how fast.
const FOLLOWS := 2.6
const LISTENS := 0.2
const LISTENS_RATE := 3.2
const SPEAKS := 0.45
const SPEAKS_RATE := 4.0

## What the player did, as it remembers it.
const WALKED_OFF := "(walks off)"
const WALKED_OFF_CUT := "(walks off while you are still speaking)"

## Its fire, which it has rise and sink.
var fire: FireLight
## Whether it has seen the player before, and whether they left it standing the last time.
var met := false
var left_alone := false

var _field: WonderField
var _piece := -1
var _hooks: RootedWorldHooks
## The lines of each list that it has not said since it last went through it, and the last one that it said of it.
var _lines_left := {}
var _last_said := {}
## What it called out last, how many seconds ago, and for how many more that is shown.
var _said := ""
var _said_ago := INF
var _calling := ""
var _calling_left := 0.0
var _is_near := false
## After a talk: whether it still has to see the player walk off, and then to see them gone; where that ended, and whether in its speech.
var _may_walk_off := false
var _may_be_gone := false
var _ended_at := 0.0
var _was_cut := false
## Whether anything was said in that talk, and how many lines its memory had before.
var _had_words := false
var _lines_before := 0
## Whether its memory has it that they walked off from that one.
var _is_noted := false
var _sulks_left := 0.0
var _mood := "neutral"
var _burns := 1.0
var _time := 0.0
var _noise := FastNoiseLite.new()


## The voice of the bush that [param field] has, for [param the_player]; null where there is none. It must be put in the tree.
static func of(field: WonderField, the_player: Player) -> TalkingBush:
	var piece := field.burning_bush() if field != null else -1
	if piece < 0 or field.fire == null:
		return null
	var tree := field.get_tree()
	var bush: TalkingBush = (load(SCENE) as PackedScene).instantiate()
	bush.setup(ID, tree.root.get_node(^"WorldData").get_npc(ID), null, the_player, tree.root.get_node_or_null(^"GameClock"))
	bush.fire = field.fire
	bush.position = field.transform_of(piece).origin
	bush._field = field
	bush._piece = piece
	return bush


func _init() -> void:
	_hooks = RootedWorldHooks.new(self)
	_noise.fractal_octaves = 2
	_noise.frequency = 1.0


## Nothing of what an NPC has on its body.
func _ready() -> void:
	_rng.randomize()
	nameplate.position.y = NAMEPLATE
	nameplate.setup(display_name(), str(sheet.get("role", "")))


func get_world_hooks() -> NpcWorldHooks:
	return _hooks


func eye_position() -> Vector3:
	return global_position + Vector3.UP * MIDDLE


func head_radius() -> float:
	return FACE


## It has no front: whoever talks with it has that before them.
func get_facing() -> Vector3:
	var way := player.global_position - global_position if is_instance_valid(player) else Vector3.BACK
	way.y = 0.0
	return way.normalized() if way.length() > 0.01 else Vector3.BACK


func get_talk_distance() -> float:
	return TALKS_FROM


func get_bodies() -> Array[CollisionObject3D]:
	var bodies: Array[CollisionObject3D] = [self]
	var solid := _field.body_of(_piece) if is_instance_valid(_field) else null
	if solid != null:
		bodies.append(solid)
	return bodies


func get_opening_line() -> String:
	return _said if _said_ago < JUST_SAID else ""


func start_talk(talker: Node3D, release_range := 0.0) -> void:
	super(talker, release_range if release_range > 0.0 else RELEASES)
	_stop_calling()
	_mood = "neutral"
	_may_walk_off = false
	_may_be_gone = false
	_was_cut = false
	_had_words = false
	_is_noted = false
	_lines_before = memory.recent.size()
	left_alone = false
	met = true
	_is_near = true
	_sulks_left = 0.0


func left_by_player(in_mid_speech: bool) -> void:
	_may_walk_off = true
	_was_cut = in_mid_speech


func end_talk() -> void:
	if state != State.TALKING:
		return
	super()
	state = State.WAITING
	_ended_at = distance_to_player()
	_had_words = _was_cut or memory.recent.size() > _lines_before
	# Also when it sent them away itself.
	_may_be_gone = true


func show_mood(mood: String) -> void:
	if state == State.TALKING:
		_mood = mood


## What a save has of it, beside its memory.
func save_state() -> Dictionary:
	return {"met": met, "left_alone": left_alone}


func load_state(data: Dictionary) -> void:
	met = data.get("met", false) == true
	left_alone = data.get("left_alone", false) == true


## Whether it sulks, because somebody left it standing.
func is_sulking() -> bool:
	return _sulks_left > 0.0


func _physics_process(delta: float) -> void:
	_speaking_left = maxf(_speaking_left - delta, 0.0)
	_said_ago += delta
	_calling_left = maxf(_calling_left - delta, 0.0)
	_sulks_left = maxf(_sulks_left - delta, 0.0)
	var away := distance_to_player()
	nameplate.visible = away <= nameplate_range and not _is_close_view()
	# One talks to it from the edge of its fire.
	interactable.position = get_facing() * minf(EDGE, away) if is_finite(away) else Vector3.ZERO
	if state == State.TALKING:
		if away > _talk_range:
			end_talk()
	elif is_finite(away):
		_notice(away)


## Says what it has to say to the player, who is so far [param away].
func _notice(away: float) -> void:
	if _may_walk_off:
		if away > _ended_at + WALKS_OFF:
			_may_walk_off = false
			_call_out("cut" if _was_cut else "leaving")
			_remember_that_they_left(true)
	elif _may_be_gone:
		if away > GONE and _calling_left <= 0.0:
			_may_be_gone = false
			_is_near = false
			left_alone = true
			_sulks_left = SULKS_FOR
			if away < HEARD:
				_call_out("gone")
			_remember_that_they_left(away < HEARD)
		elif away < _ended_at + COMES_BACK and _said_ago < INF and _calling in ["leaving", "cut"] and _calling_left <= 0.0:
			_may_be_gone = false
			_call_out("back")
	elif not _is_near:
		if away < NEAR and _can_be_spoken_to():
			_is_near = true
			_sulks_left = 0.0
			_call_out(_greeting())
			met = true
			left_alone = false
	elif away > AWAY:
		_is_near = false


## Not who flies over it, nor before the game shows (Continent).
func _can_be_spoken_to() -> bool:
	return player.is_physics_processing() and (not player is Player or (player as Player).controls_enabled)


## The list from which it speaks to who comes near.
func _greeting() -> String:
	if left_alone:
		return "back"
	if not met and memory.is_empty():
		return "first"
	if memory.attitude <= -20:
		return "wary"
	if memory.attitude >= 20:
		return "fond"
	return "near" if memory.is_empty() else "known"


func _call_out(list: String) -> void:
	_said = _next_line(list)
	_said_ago = 0.0
	_calling = list
	_calling_left = (player as Player).hud.say(display_name(), _said) if player is Player else 3.0


func _stop_calling() -> void:
	_calling = ""
	_calling_left = 0.0
	if player is Player:
		(player as Player).hud.hush()


func _next_line(list: String) -> String:
	var left: Array = _lines_left.get(list, [])
	if left.is_empty():
		left = (sheet.calls[list] as Array).duplicate()
		for i in range(left.size() - 1, 0, -1):
			var other := _rng.randi_range(0, i)
			var line: String = left[i]
			left[i] = left[other]
			left[other] = line
		if left.size() > 1 and left[-1] == _last_said.get(list):
			left.push_front(left.pop_back())
		_lines_left[list] = left
	_last_said[list] = left.pop_back()
	return _last_said[list]


## Only when there was a talk to walk off from; with [param called], also what it has just called after them.
func _remember_that_they_left(called: bool) -> void:
	if not _had_words:
		return
	if not _is_noted:
		_is_noted = true
		memory.add_line("player", WALKED_OFF_CUT if _was_cut else WALKED_OFF)
	if called:
		memory.add_line("npc", _said)


func _process(delta: float) -> void:
	if not is_instance_valid(fire):
		return
	_time += delta
	_burns = lerpf(_burns, _wanted_burns(), 1.0 - exp(-FOLLOWS * delta))
	var beats := 0.0
	if is_speaking() or _calling_left > 0.0:
		beats = SPEAKS * _noise.get_noise_1d(_time * SPEAKS_RATE)
	elif state == State.TALKING:
		beats = LISTENS * _noise.get_noise_1d(300.0 + _time * LISTENS_RATE)
	fire.burns = clampf(_burns * (1.0 + beats), 0.0, 2.0)


func _wanted_burns() -> float:
	if state == State.TALKING:
		return BURNS_IN.get(_mood, 1.0)
	if _calling_left > 0.0:
		return BURNS_CALLING.get(_calling, BURNS_WITH_COMPANY)
	if _sulks_left > 0.0:
		# It comes round by itself in the end.
		return lerpf(1.0, SULKS, minf(4.0 * _sulks_left / SULKS_FOR, 1.0))
	return BURNS_WITH_COMPANY if _is_near else 1.0
