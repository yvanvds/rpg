class_name Npc
extends CharacterBody3D
## An NPC's body in the world (scenes/npc/npc.tscn): ordinary game AI, with
## no LLM in the loop ("Real-time world, slow brain", docs/design/npcs.md).
##
## The NPC goes where its schedule (data/npcs/, WorldData) names for the
## time of day on the GameClock, walking the navigation mesh, and stands
## about there: it waits a few seconds, then wanders to another spot near
## the place marker, and so on. A goal set with [method set_goal] (the
## walk_to action) overrides the schedule until it is reached; the NPC then
## stays at that place until the time of day changes. Talking ([method
## start_talk], from the "Talk to <name>" interactable and the Conversation)
## stops it and turns it to face the player until the talk ends or the
## player walks away.
##
## The NPC follows a path from the village's navigation map; its
## NavigationAgent3D is there for avoidance: NPCs avoid each other, and the
## player through the player's navigation obstacle. Nothing moves until the
## village's navigation mesh is baked.
##
## Its model is built when it enters the tree (NpcBody): the base body
## shaped to its sheet's "body" and wearing [member equipment], baked, or
## for an NPC without a body the KayKit stand-in its sheet's "model" names.
##
## Over whatever it does, it looks at the player who comes by and at other NPCs
## now and then, and at the player's face in a talk: its NpcAttention says whom,
## and its Gaze turns the head (#281). A KayKit stand-in doesn't.
##
## It gestures while it speaks (#310): the Conversation calls [method speak] for
## every bit of its speech that comes in and [method stop_speaking] when that is all,
## and [method is_speaking] tells whoever else goes by it.
## Its Gesture raises the hands, over the idle's legs (#312).
##
## Its face lives while the camera is near enough to see it (FaceLife, #286): it blinks, its
## eyes move, its mouth moves while it speaks, and it shows the mood the Conversation gives it
## ([method show_mood]), or else its face at rest.
##
## Set up with [method setup] before it enters the tree; NpcSpawner does it.

## Emitted when the NPC reaches the place of a goal set with set_goal().
signal goal_reached(goal: Dictionary)
## Emitted when the NPC arrives at a place, by schedule or goal.
signal arrived(place_id: String)

enum State {
	## Waiting for the navigation mesh, or for somewhere to go.
	WAITING,
	## Walking to its place.
	WALKING,
	## At its place, standing about.
	AT_PLACE,
	## At its place, wandering to another spot near the marker.
	WANDERING,
	## Stopped, facing the player.
	TALKING,
}

## The one goal type there is so far.
const GOAL_WALK_TO := "walk_to"
## How close, horizontally in metres, counts as at a path corner, and as at
## the end of the path.
const WAYPOINT_DISTANCE := 0.5
const ARRIVE_DISTANCE := 0.3
## How often, in seconds, the NPC takes in who is around it, and how far away the
## player may be for that, in metres: nobody sees it look from further.
const LOOK_ROUND_SEC := 0.2
const LOOK_ROUND_RANGE := 25.0
## How long, in seconds, the NPC counts as speaking after the last of its speech came
## in, when nobody says that was all: the rest of a reply (its actions) may take a while.
const SPEECH_PAUSE_SEC := 0.6
## How long one animation takes to go over into the next, in seconds.
const BLEND_SEC := 0.2
## A line of sight to a face that ends this close to it, in metres, is free.
const FACE_RADIUS := 0.15
## How strongly the face at rest shows what the NPC is like, or makes of the player; and how
## often, in seconds, it looks that up.
const REST_STRENGTH := 0.25
const WARY_STRENGTH := 0.4
const REST_CHECK_SEC := 3.0
## From how fond of the player on (NpcAttention.regard) that shows.
const FOND := 0.3

@export_group("Movement")
## The base body's speed walking to a place, in m/s. Another body walks at
## this times [method body_speed_scale] (#103), as the player does (#51).
@export var walk_speed := 2.0
## The base body's speed wandering about a place, in m/s. Another body
## wanders at this times [method body_speed_scale].
@export var wander_speed := 1.0
## How fast the NPC reaches its target speed, in m/s².
@export var acceleration := 8.0
## How quickly the model turns to face where it goes.
@export var turn_speed := 8.0

@export_group("At a place")
## How far from the place marker, in metres, the NPC stands and wanders.
@export var stand_radius := Vector2(0.8, 2.0)
## How long the NPC stands still between wanders, in seconds (min, max).
@export var wander_pause := Vector2(4.0, 10.0)

@export_group("Player")
## How far from the player, in metres, the nameplate shows.
@export var nameplate_range := 10.0
## How far over the top of a base-body NPC's head, in metres, the nameplate
## floats. A KayKit NPC's stays where the scene puts it.
@export var nameplate_above_head := 0.35
## How far the player can walk off, in metres, before a talk ends.
@export var talk_release_range := 4.0

## The NPC's id in WorldData.
var npc_id := ""
## The NPC's sheet (data/npcs/<id>.json).
var sheet: Dictionary = {}
## The map the NPC lives on: its places and navigation.
var village: Village
## The player, for talking, the nameplate and distance checks.
var player: Node3D
## The GameClock (or a stand-in with an "hour" property).
var clock: Node
## What the NPC is doing.
var state := State.WAITING
## The goal overriding the schedule, or {} when there is none.
var goal: Dictionary = {}
## The place the NPC is at or walking to, or "".
var current_place := ""
## The game animation (CharacterAnimations name) playing now.
var current_animation := &""
## What the NPC remembers of the player (saved by the NpcSpawner).
var memory: NpcMemory
## What the NPC carries: what it can give the player (give_item). The
## NpcSpawner fills it from the sheet's "inventory"; it is saved with the
## NPC's state.
var inventory := Inventory.new()
## What the NPC wears: the gear its sheet's "body" gives. The NpcSpawner
## fills it (NpcBody.equipment). Worn gear is not in the inventory, so the
## NPC cannot give it away.
var equipment := Equipment.new()
## How the NPC looks on the base body (its sheet's "body"), or null when it
## is a KayKit stand-in. Set when it enters the tree.
var appearance: CharacterAppearance = null
## Whom the NPC looks at, and what turns its head there; null for a KayKit stand-in.
var attention: NpcAttention
var gaze: Gaze
## What raises its hands as it speaks; null for a KayKit stand-in, who has a clip for it.
var gesture: Gesture
## What moves its face; null for a KayKit stand-in.
var face_life: FaceLife

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _rng := RandomNumberGenerator.new()
var _animation_player: AnimationPlayer
## The place a reached goal holds the NPC at, and the time of day it was
## reached in: the hold ends when the time of day changes.
var _held_place := ""
var _held_period := ""
var _state_before_talk := State.WAITING
var _talk_range := 0.0
var _pause_left := 0.0
var _speed := 0.0
var _body_speed_scale := 1.0
var _safe_velocity := Vector3.ZERO
var _stuck_timer := 0.0
var _stuck_from := Vector3.ZERO
var _stuck_count := 0
var _target := Vector3.ZERO
var _path := PackedVector3Array()
var _path_index := 0
var _skeleton: Skeleton3D
## Seconds the NPC still counts as speaking, and seconds its gesture still goes on
## when it doesn't.
var _speaking_left := 0.0
var _gesture_left := 0.0
## Seconds until the NPC looks round again.
var _look_round_in := 0.0
## Seconds until the NPC's face at rest is looked up again.
var _rest_check_in := 0.0

## Null for one that never walks (TalkingBush).
@onready var agent: NavigationAgent3D = get_node_or_null(^"NavigationAgent3D")
@onready var interactable: Interactable = $Interactable
## The name and role over the NPC's head.
@onready var nameplate: NpcNameplate = $Nameplate
@onready var _visual: Node3D = $Visual


## Gives the NPC its identity and world. Call before adding it to the tree.
func setup(id: String, npc_sheet: Dictionary, map: Village, the_player: Node3D, game_clock: Node) -> void:
	npc_id = id
	sheet = npc_sheet
	village = map
	player = the_player
	clock = game_clock
	memory = NpcMemory.new(id)
	memory.clock = game_clock
	name = id.capitalize().replace(" ", "")
	_rng.seed = hash(id)


func _ready() -> void:
	var model := NpcBody.build(sheet, equipment, _visual)
	if NpcBody.is_base_body(model):
		appearance = NpcBody.appearance(sheet)
		CharacterAppearance.fit_collision($CollisionShape3D, model)
		# Bodies differ in height, from a dwarf's to a tall elf's.
		nameplate.position.y = NpcBody.top(model) + nameplate_above_head
		gaze = Gaze.of(model)
		gesture = Gesture.of(model)
		attention = NpcAttention.new(hash(npc_id + " looks"))
		face_life = FaceLife.new(CharacterFace.of(model), hash(npc_id + " face"))
		# Not everyone at the same moment.
		_look_round_in = fposmod(hash(npc_id) * 0.001, LOOK_ROUND_SEC)
	FootGround.put_on(model, self)
	_skeleton = Gaze.skeleton_of(model)
	_animation_player = CharacterAnimations.find_player(model)
	_body_speed_scale = CharacterAppearance.speed_scale(model)
	nameplate.setup(display_name(), str(sheet.get("role", "")))
	agent.max_speed = body_walk_speed()
	agent.velocity_computed.connect(func(v: Vector3) -> void: _safe_velocity = v)
	add_to_group(Footfalls.GROUP)
	_play(&"idle")


## How fast this NPC's body moves next to the base body (#103): the square
## root of its leg length relative to the base body's
## (CharacterAppearance.speed_scale), the player's rule (#51). Short legs
## walk slower, and still step a little faster. 1.0 for a KayKit stand-in,
## or before the NPC enters the tree.
func body_speed_scale() -> float:
	return _body_speed_scale


## This NPC's speed walking to a place, in m/s: [member walk_speed] times
## [method body_speed_scale].
func body_walk_speed() -> float:
	return walk_speed * _body_speed_scale


## This NPC's speed wandering about a place, in m/s: [member wander_speed]
## times [method body_speed_scale].
func body_wander_speed() -> float:
	return wander_speed * _body_speed_scale


## The NPC's name, for prompts and labels.
func display_name() -> String:
	return NpcPromptBuilder.npc_display_name(sheet)


## Turns the model to face [param direction] at once.
func face(direction: Vector3) -> void:
	if Vector2(direction.x, direction.z).length_squared() > 1e-6:
		_visual.rotation.y = PlayerMovement.yaw_facing(direction)
		_visual.reset_physics_interpolation()


## The horizontal direction the model faces.
func get_facing() -> Vector3:
	var facing := _visual.global_basis.z
	facing.y = 0.0
	return facing.normalized()


## Where the NPC's eyes are, in the world.
func eye_position() -> Vector3:
	return Gaze.eyes_on(_skeleton)


## Half the height of the NPC's head, in metres (Gaze.head_radius_of).
func head_radius() -> float:
	return Gaze.head_radius_of(_visual.get_child(0))


## How near the player steps up to it to talk, in metres from middle to middle (TalkStep); 0
## for as near as people stand.
func get_talk_distance() -> float:
	return 0.0


## The colliders that are its own, which are not in the way of a look at it (TalkCamera).
func get_bodies() -> Array[CollisionObject3D]:
	return [self]


## What its actions are checked and applied through: those of the NpcSpawner, its parent
## (untyped: naming it would make a preload cycle through scenes/npc/npc.tscn), or null.
func get_world_hooks() -> NpcWorldHooks:
	return get_parent().get("world_hooks") as NpcWorldHooks


## What it had said to the player as a conversation opens, for the panel and its brain; "" for
## nothing. Mossbrook's people wait to be spoken to.
func get_opening_line() -> String:
	return ""


## The player closed the conversation, and not the NPC; with [param in_mid_speech] before its
## answer was all there. Called before [method end_talk].
func left_by_player(_in_mid_speech: bool) -> void:
	pass


## The distance to the player in metres, or INF when there is no player.
## Cheap; meant for deciding which NPCs are near enough to matter.
func distance_to_player() -> float:
	if player == null or not is_instance_valid(player) or not player.is_inside_tree():
		return INF
	return global_position.distance_to(player.global_position)


## The place the schedule names for the clock's time, or "".
func scheduled_place() -> String:
	if clock == null:
		return ""
	return TimeOfDay.scheduled_place(sheet.get("schedule", {}), clock.hour)


## The place the NPC means to be at now: its goal's, a held goal's, or the
## schedule's.
func wanted_place() -> String:
	if not goal.is_empty():
		return goal.place
	if _held_place != "":
		return _held_place
	return scheduled_place()


## "" when [param new_goal] can be set, otherwise why not. A goal is
## [code]{"type": "walk_to", "place": "<place id>"}[/code], the place one
## the village has a marker for.
func check_goal(new_goal: Dictionary) -> String:
	if new_goal.get("type") != GOAL_WALK_TO:
		return "unknown goal type %s (expected \"%s\")" % [JSON.stringify(new_goal.get("type")), GOAL_WALK_TO]
	var place: Variant = new_goal.get("place")
	if not place is String or place.strip_edges() == "":
		return "the goal has no \"place\""
	if village == null:
		return "%s is not on a map" % display_name()
	if village.get_place(place) == null:
		return "unknown place \"%s\" (known places: %s)" % [place, ", ".join(village.place_ids())]
	return ""


## Sets a goal that overrides the schedule until it is reached; see
## [method check_goal] for its form. Returns "" when it is set, otherwise
## why it is not (and nothing changes).
func set_goal(new_goal: Dictionary) -> String:
	var reason := check_goal(new_goal)
	if reason != "":
		return reason
	goal = {"type": GOAL_WALK_TO, "place": new_goal.place}
	_held_place = ""
	return ""


## Drops the goal; the schedule takes over again.
func clear_goal() -> void:
	goal = {}
	_held_place = ""


## Where the NPC is, what it is set on and what it carries, for a save
## (SaveSystem): [code]{"position": [x, y, z], "facing": radians, "goal": {...},
## "held_place": id, "held_period": name, "inventory": Inventory.to_dict()}[/code].
## The schedule and the clock decide the rest.
func save_state() -> Dictionary:
	return {
		"position": [global_position.x, global_position.y, global_position.z],
		"facing": _visual.rotation.y,
		"goal": goal.duplicate(),
		"held_place": _held_place,
		"held_period": _held_period,
		"inventory": inventory.to_dict(),
	}


## Puts the NPC back as [method save_state] found it. It then walks on to
## where its goal or schedule wants it, from where it stands.
func load_state(data: Dictionary) -> void:
	var at: Variant = data.get("position")
	if at is Array and at.size() == 3:
		global_position = Vector3(float(at[0]), float(at[1]), float(at[2]))
		velocity = Vector3.ZERO
		_target = global_position
		_path = PackedVector3Array()
		_path_index = 0
	if data.has("facing"):
		_visual.rotation.y = float(data.facing)
	reset_physics_interpolation()
	goal = {}
	var saved_goal: Variant = data.get("goal", {})
	if saved_goal is Dictionary and not saved_goal.is_empty() and check_goal(saved_goal) == "":
		goal = {"type": GOAL_WALK_TO, "place": str(saved_goal.place)}
	_held_place = str(data.get("held_place", ""))
	_held_period = str(data.get("held_period", ""))
	if data.get("inventory") is Dictionary:
		inventory.load_dict(data.inventory)
	current_place = ""
	state = State.WAITING


## Stops and faces [param talker] until it walks off further than
## [param release_range] metres (0: [member talk_release_range]), or
## [method end_talk].
func start_talk(talker: Node3D, release_range := 0.0) -> void:
	_talk_range = release_range if release_range > 0.0 else talk_release_range
	if state != State.TALKING:
		_state_before_talk = state
	state = State.TALKING
	player = talker
	if attention != null:
		attention.hold(talker)


## Ends a talk; the NPC goes back to what it was doing, and stops speaking and
## gesturing at once.
func end_talk() -> void:
	if state != State.TALKING:
		return
	_speaking_left = 0.0
	_gesture_left = 0.0
	if attention != null:
		attention.release()
	if face_life != null:
		face_life.relax()
		_rest_check_in = 0.0
	match _state_before_talk:
		State.WALKING:
			_walk_to_place(current_place)
		State.AT_PLACE, State.WANDERING:
			_stand_at_place()
		_:
			state = State.WAITING


func is_talking() -> bool:
	return state == State.TALKING


## The NPC speaks, in a talk: call it again for every bit of speech that comes in. It
## gestures for as long as it speaks, and at least once through.
func speak() -> void:
	if state != State.TALKING:
		return
	if not is_speaking():
		if gesture != null:
			gesture.start()
			_gesture_left = gesture.length()
		else:
			_play(&"talk", Gesture.BLEND_SEC)
			if current_animation == &"talk":
				_gesture_left = _animation_player.current_animation_length
	_speaking_left = SPEECH_PAUSE_SEC


## The NPC has said it all. A gesture it has only just begun it still finishes.
func stop_speaking() -> void:
	_speaking_left = 0.0


## Whether the NPC's speech is coming in now.
func is_speaking() -> bool:
	return _speaking_left > 0.0


## Shows [param mood] (NpcBrain.MOODS) on the NPC's face for the rest of the talk, or until
## the next one.
func show_mood(mood: String) -> void:
	if state == State.TALKING and face_life != null:
		face_life.feel(mood)


func _process(delta: float) -> void:
	if face_life == null:
		return
	if not FaceLife.is_seen(self, face_life.is_awake()):
		face_life.sleep()
		return
	_rest_check_in -= delta
	if _rest_check_in <= 0.0:
		_rest_check_in = REST_CHECK_SEC
		_set_resting_face()
	face_life.step(delta, gaze.for_eyes(), gaze.is_looking(), is_speaking())
	gaze.tilt = face_life.get_tilt()


## The face at rest goes by what the NPC makes of the player, or else by its sheet.
func _set_resting_face() -> void:
	var regard := NpcAttention.regard(npc_id, memory, village.events if village != null else null)
	if regard.x > 0.0:
		face_life.set_rest("afraid" if memory != null and memory.last_mood == "afraid" else "annoyed", WARY_STRENGTH)
	elif regard.y >= FOND:
		face_life.set_rest("happy", REST_STRENGTH * (1.0 + regard.y))
	else:
		face_life.set_rest(sheet.get("resting_mood", ""), REST_STRENGTH)


func _physics_process(delta: float) -> void:
	var desired := Vector3.ZERO
	if village != null and village.is_navigation_ready():
		desired = _think(delta)
	_move(desired, delta)
	_update_animation(delta)
	_look(delta)
	nameplate.visible = distance_to_player() <= nameplate_range and not _is_close_view()


## Whether the camera is near for a talk (TalkCamera): a nameplate would be larger than the
## heads, and the panel has the name.
func _is_close_view() -> bool:
	var talker := player as Player
	return talker != null and talker.talk_camera.is_active()


## Decides where to go this frame; returns the wanted horizontal velocity.
func _think(delta: float) -> Vector3:
	if state == State.TALKING:
		if distance_to_player() > _talk_range:
			end_talk()
		else:
			_turn_toward(player.global_position - global_position, delta)
			return Vector3.ZERO

	if _held_place != "" and goal.is_empty() and clock != null \
			and TimeOfDay.period_at(clock.hour) != _held_period:
		_held_place = ""
	var wanted := wanted_place()
	if wanted != current_place:
		_walk_to_place(wanted)
	elif not goal.is_empty() and (state == State.AT_PLACE or state == State.WANDERING):
		_complete_goal()  # Sent where it already was.

	match state:
		State.AT_PLACE:
			_pause_left -= delta
			if _pause_left <= 0.0:
				_wander()
		State.WALKING, State.WANDERING:
			var to_next := _next_path_offset()
			if to_next == Vector3.ZERO or _is_stuck(delta):
				if state == State.WALKING:
					_arrive()
				else:
					_stand_at_place()
			else:
				return to_next.normalized() * _speed
	return Vector3.ZERO


## The horizontal offset to the next point of the path, skipping the
## points already reached; zero at the end of the path.
## Distances are horizontal: the navigation mesh can lie a little above or
## below the ground the NPC stands on.
func _next_path_offset() -> Vector3:
	while _path_index < _path.size():
		var offset := _path[_path_index] - global_position
		offset.y = 0.0
		var reach := ARRIVE_DISTANCE if _path_index == _path.size() - 1 else WAYPOINT_DISTANCE
		if offset.length() > reach:
			return offset
		_path_index += 1
	return Vector3.ZERO


func _walk_to_place(place_id: String) -> void:
	current_place = place_id
	if place_id == "" or village.get_place(place_id) == null:
		state = State.WAITING
		return
	_set_target(_spot_near(place_id), body_walk_speed())
	state = State.WALKING


func _arrive() -> void:
	_stand_at_place()
	arrived.emit(current_place)
	if not goal.is_empty() and goal.place == current_place:
		_complete_goal()


## The goal's place is reached: hold the NPC there for the rest of the time
## of day.
func _complete_goal() -> void:
	var reached := goal
	goal = {}
	_held_place = current_place
	_held_period = TimeOfDay.period_at(clock.hour) if clock != null else ""
	goal_reached.emit(reached)


func _stand_at_place() -> void:
	state = State.AT_PLACE
	_pause_left = _rng.randf_range(wander_pause.x, wander_pause.y)


func _wander() -> void:
	_set_target(_spot_near(current_place), body_wander_speed())
	state = State.WANDERING


func _set_target(target: Vector3, speed: float) -> void:
	_speed = speed
	agent.max_speed = speed
	_target = target
	_find_path()
	_stuck_timer = 0.0
	_stuck_count = 0
	_stuck_from = global_position


func _find_path() -> void:
	_path = NavigationServer3D.map_get_path(village.get_navigation_map(), global_position, _target, true)
	_path_index = 1
	# The agent only passes velocities to avoidance while it has a target.
	agent.target_position = _target


## A random spot on the navigation mesh within stand_radius of the marker of
## [param place_id], or the marker itself.
func _spot_near(place_id: String) -> Vector3:
	var marker := village.get_place_position(place_id)
	var map := village.get_navigation_map()
	for attempt in 8:
		var offset := Vector3.FORWARD.rotated(Vector3.UP, _rng.randf() * TAU) \
				* _rng.randf_range(stand_radius.x, stand_radius.y)
		var wanted := marker + offset
		var on_mesh := NavigationServer3D.map_get_closest_point(map, wanted)
		if Vector2(on_mesh.x - wanted.x, on_mesh.z - wanted.z).length() < 0.3:
			return on_mesh
	return NavigationServer3D.map_get_closest_point(map, marker)


## True when the NPC has made no headway for a while: it then tries a new
## path, and after a few tries gives up where it is.
func _is_stuck(delta: float) -> bool:
	_stuck_timer += delta
	if _stuck_timer < 1.5:
		return false
	var moved := Vector2(global_position.x - _stuck_from.x, global_position.z - _stuck_from.z).length()
	_stuck_timer = 0.0
	_stuck_from = global_position
	if moved > _speed * 0.25:
		_stuck_count = 0
		return false
	_stuck_count += 1
	# Someone may be standing on the spot: near the place, that will do.
	var marker := village.get_place_position(current_place)
	var near := Vector2(global_position.x - marker.x, global_position.z - marker.z).length() \
			<= stand_radius.y + 1.0
	if _stuck_count >= 3 or near:
		return true
	_find_path()
	return false


func _move(desired: Vector3, delta: float) -> void:
	var horizontal := desired
	if desired != Vector3.ZERO and agent.avoidance_enabled and not agent.is_navigation_finished():
		# The avoidance answer for the velocity set last frame.
		agent.velocity = desired
		horizontal = _safe_velocity
	else:
		agent.velocity = Vector3.ZERO
	var flat := Vector2(velocity.x, velocity.z).move_toward(Vector2(horizontal.x, horizontal.z),
			acceleration * delta)
	velocity.x = flat.x
	velocity.z = flat.y
	if is_on_floor():
		velocity.y = minf(velocity.y, 0.0)
	else:
		velocity.y -= _gravity * delta
	move_and_slide()
	if desired != Vector3.ZERO:
		_turn_toward(Vector3(velocity.x, 0.0, velocity.z), delta)


func _turn_toward(direction: Vector3, delta: float) -> void:
	if Vector2(direction.x, direction.z).length_squared() < 1e-4:
		return
	_visual.rotation.y = lerp_angle(_visual.rotation.y, PlayerMovement.yaw_facing(direction),
			1.0 - exp(-turn_speed * delta))


func _update_animation(delta: float) -> void:
	var gestures := is_gesturing()
	_speaking_left = maxf(_speaking_left - delta, 0.0)
	_gesture_left = maxf(_gesture_left - delta, 0.0)
	var speed := Vector2(velocity.x, velocity.z).length()
	if speed >= PlayerMovement.IDLE_SPEED:
		_play(&"walk")
	elif gesture != null or not gestures:
		_play(&"idle", Gesture.BLEND_SEC if current_animation == &"talk" else BLEND_SEC)
	if gesture != null and not gestures:
		gesture.stop()
	if _animation_player != null:
		_animation_player.speed_scale = animation_speed_scale(current_animation, speed)


## Whether the NPC gestures as it speaks. On the base body its hands do, over the idle
## (or the last step of its walk), for as long as it takes; a KayKit stand-in plays a clip,
## once.
func is_gesturing() -> bool:
	if gesture == null and (current_animation != &"talk" or not _animation_player.is_playing()):
		return false
	return is_speaking() or _gesture_left > 0.0


## The playback speed for [param animation] at a ground speed of
## [param speed] m/s. On the base body, walking plays at the speed at
## which the clip's feet keep pace with the ground for the NPC's legs
## (CharacterAnimations.ground_speed_on), as the player's does; a KayKit
## walk keeps near its own pace. Anything else plays at 1.0.
func animation_speed_scale(animation: StringName, speed: float) -> float:
	if animation != &"walk":
		return 1.0
	var natural := 0.0
	if _animation_player != null:
		natural = CharacterAnimations.ground_speed_on(_animation_player,
				CharacterAnimations.clip_for(_animation_player, animation))
	if natural <= 0.0:
		return clampf(speed / body_walk_speed(), 0.6, 1.3)
	return clampf(speed / natural, 0.25, 4.0)


func _play(animation: StringName, blend := BLEND_SEC) -> void:
	if _animation_player == null or animation == current_animation:
		return
	if CharacterAnimations.play(_animation_player, animation, blend):
		current_animation = animation


## Looks at whom the attention is on now.
func _look(delta: float) -> void:
	if gaze == null:
		return
	_look_round_in -= delta
	if _look_round_in <= 0.0:
		_look_round_in += LOOK_ROUND_SEC
		_look_round()
	if is_instance_valid(attention.subject) and attention.subject.is_inside_tree():
		gaze.look_at_point(_eyes_of(attention.subject), attention.quickness)
	else:
		gaze.let_go()


func _look_round() -> void:
	if village == null or distance_to_player() > LOOK_ROUND_RANGE:
		attention.clear()
		return
	var before: Variant = attention.subject
	attention.step(LOOK_ROUND_SEC, _people_in_sight(), func() -> Vector2:
		return NpcAttention.regard(npc_id, memory, village.events))
	var other := attention.subject as Npc
	if other != null and other != before and other.attention != null:
		other.attention.meet(self)


## Everyone near whose face the NPC can see: the player, and the other NPCs when the
## attention minds them.
func _people_in_sight() -> Array[NpcAttention.Sight]:
	var result: Array[NpcAttention.Sight] = []
	_add_sight(result, player, NpcAttention.WARY_RANGE + 1.0)
	if attention.minds_others():
		for other: Npc in village.npc_spawner.get_npcs():
			if other != self:
				_add_sight(result, other, NpcAttention.OTHERS_RANGE + 1.0)
	return result


func _add_sight(sights: Array[NpcAttention.Sight], who: Node3D, sight_range: float) -> void:
	if not is_instance_valid(who) or not who.is_inside_tree():
		return
	var offset := who.global_position - global_position
	if offset.length_squared() > sight_range * sight_range:
		return
	offset.y = 0.0
	var angle := absf(get_facing().signed_angle_to(offset, Vector3.UP))
	if angle <= Gaze.LET_GO_YAW and village.witnesses.sees(self, _eyes_of(who), FACE_RADIUS):
		sights.append(NpcAttention.Sight.new(who, offset.length(), angle, who == player))


## Where the eyes of [param who] are: the player, another NPC, or a stand-in for one.
static func _eyes_of(who: Node3D) -> Vector3:
	return who.eye_position() if who.has_method(&"eye_position") \
			else who.global_position + Vector3.UP * Witnesses.EYE_HEIGHT
