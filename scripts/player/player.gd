class_name Player
extends CharacterBody3D
## The third-person player (docs/design/player-character.md, "Camera and
## controls").
##
## Moves relative to the camera, turns the model to face where it goes, and
## plays idle, walk or run by speed. The camera sits over the shoulder on a
## SpringArm3D, so walls pull it in instead of being clipped. The player
## offers the nearest Interactable in front of them and uses it on interact.
##
## The player moves in the physics steps, and a frame shows them between two of those
## ([method get_drawn_place]); the camera is put in its place in every frame (#354).
##
## Every input comes from the Input Map (project.godot): move_forward,
## move_back, move_left, move_right, sprint, jump, interact, camera_zoom_in,
## camera_zoom_out, dive, lantern, capture_cursor and release_cursor. Mouse motion turns the
## camera while the cursor is captured.
##
## Where a scene gives them [member water], the player wades, swims and dives in it
## ([PlayerSwimming] has the numbers). Without it there is none to swim in.
##
## The player's [Hud] (scenes/ui/hud.tscn) shows the world prompt for the
## offered interactable and the toasts: what goes into the pack, and the
## messages from [method show_message].
##
## The player carries an [Inventory] (the pack), with
## [member inventory_slots] slots, and a [RecipeBook] of their inventions,
## and wears [Equipment] (chest, head, weapon and a lantern in the left hand): [method equip] and
## [method unequip] move gear between the pack and the slots, and the
## model shows what is worn (CharacterGear), in its colours. The Village
## saves all three.
##
## The player's name and look come from the character creator
## (CharacterCreator): [member character_name] is saved with the player
## ([method save_state]), and [method set_appearance] shows the
## [CharacterAppearance] baked on a fresh base body; the Village saves it in
## the "appearance" section ([method appearance_state]).

## Emitted when the interactable the player is offered changes (null: none).
signal interactable_changed(interactable: Interactable)

## The player is in this, for what stands in the world and waits for them.
const GROUP := &"player"

## The height of the base body's neck, in metres, and its skeleton's motion scale.
const BASE_NECK_HEIGHT := 1.54
const BASE_MOTION_SCALE := 0.9676
## Seconds that the model takes from standing to swimming and back, and from treading water
## to swimming: as long as their clips take.
const AFLOAT_SEC := 0.4
## The camera stays this far from the water's surface, above it or below, in metres. It
## changes sides once the player is so far under it, or so near to it again, in
## CAMERA_DIVE_SEC.
const CAMERA_CLEARANCE := 0.3
const CAMERA_DIVES_AT := 0.6
const CAMERA_RISES_AT := 0.3
const CAMERA_DIVE_SEC := 0.6
## How fast the camera goes back when what held it is gone: in a second to all but e^-this of it.
const CAMERA_GOES_BACK := 2.5
## When the player has been behind something narrow for so long, the camera's eye comes from over the shoulder to where it sees them. Not at once: one passes many trees.
const CAMERA_LOSES_SEC := 0.15
## What hides them from there and also from this far to the side, in metres, is no tree but a wall: the eye keeps clear of its edge before that hides them (#514).
const CAMERA_WALL: Array[float] = [1.3, 2.0]
## How fast the eye comes from over the shoulder, and how fast it goes back there, as CAMERA_GOES_BACK. The edge of a wall comes nearer evenly, and at a walk the eye stays ahead of it.
const CAMERA_COMES_ASIDE := 12.0
const CAMERA_GOES_ASIDE := 6.0
## On its way through it skips this much on either side of the surface, in metres. Nearer, the
## surface would cut through the near plane, and one would see half of each side (#296).
const CAMERA_CUT := 0.07
## The room that the camera's eye needs beside it, in metres: more than its near plane's corners are away.
const CAMERA_EYE := 0.15
## How thick the camera's arm is, in metres, and how thick right under a ceiling, such as in a gnome's room (#500): there the thick one would be in it from the start, and then nothing holds it. It is right under
## one that is no more than CAMERA_UNDER over the arm, for the arm goes up behind the player.
const CAMERA_ARM := 0.3
const CAMERA_THIN_ARMS: Array[float] = [0.15, 0.09, 0.04]
const CAMERA_UNDER := 0.2
## Metres that the player goes onto a step at once, at least: the rim of their shape is a bit round for Jolt, and
## on less of it the step's edge would seem too steep to stand on.
const STEP_ONTO := 0.06
## How high a doorstep is at most, as a part of [member max_step_height].
const DOORSTEP := 0.3
## How many of the things that the player touches at once are looked at to find a step among them: as many as
## [method CharacterBody3D.move_and_slide] looks at.
const TOUCHES := 6
## How squarely the player wants to go at a step to be helped onto it, along a wall or a few centimetres farther than
## they walk: the cosine of 60 degrees. Whoever goes more along it than at it, goes along it.
const STEP_AT := 0.5
## And how squarely they may go into the wall beside it: within 30 degrees of straight they walk at the wall.
const WALL_AT := 0.87
## How far from the wall beside a step the player is lifted, in metres, the least that will do: the walls of a house lean
## and have beams, and right along them there is no room to go up.
const STEP_ASIDE: Array[float] = [0.01, 0.03, 0.06, 0.1]
## And how steep the top of such a step may be: one does not go up between two boulders from one slant to the next.
const STEP_SLANT := deg_to_rad(20.0)
## How fast the player turns to whom they talk with, next to turn_speed.
const TALK_TURN := 0.5
## How far the point it turns round is above the surface at a swimmer's place.
const SWIM_PIVOT := 0.45
## On foot that point is where the scene has it, for every body with its neck higher than this much (metres) below
## it. A smaller one has it this much above its neck: a little over its head, to see past it and over the grass.
const PIVOT_OVER_NECK := 0.45
## What everybody has: a new game starts with it, and a save from before there was any gets it ([method receive_kit]).
const KIT: Array[String] = ["brass_lantern"]
## How far the flame of the lantern is under the hand, about, in metres.
const LANTERN_HANGS := 0.2
## Who lets go of a ladder goes so fast away from it, in m/s, and who is moved so far in a step while they climb is put somewhere else.
const LADDER_PUSH := 0.5
const LADDER_MOVED := 0.05
## How fast the camera comes round behind who gets on a ladder, a second, unless they turn it themselves.
const LADDER_VIEW := 3.5
## How near the camera comes on a ladder before the model is hidden: through the hole in a floor it is near for a moment.
const LADDER_HIDES := 0.35
## Where the camera looks at who goes through a floor on a ladder: it waits so far under that floor, is through it while they climb this middle share of the way
## ([method _pass_the_floor]), and waits for them so far over it. Meanwhile it is so near. And how fast it takes that up, a second.
const LADDER_CAMERA_UNDER := 0.5
const LADDER_CAMERA_OVER := 0.4
const LADDER_CAMERA_PASSES := 0.24
const LADDER_CAMERA_NEAR := 0.12
const LADDER_CAMERA_PACE := 14.0
## So far behind them it has to be that floor that is in its way.
const LADDER_CAMERA_BACK := 1.2
## Seconds between looks at whether it rains on the player.
const LOOK_AT_RAIN := 0.25

@export_group("Movement")
## The base body's walking speed, in m/s: a brisk walk for its walk clip.
## Another body walks at this times [method body_speed_scale] (#51).
@export var walk_speed := 1.6
## The base body's speed while sprint is held, in m/s. Another body
## sprints at this times [method body_speed_scale].
@export var sprint_speed := 6.5
## How fast the player reaches the target speed on the ground, in m/s².
@export var acceleration := 25.0
## How much the player can steer in the air, in m/s².
@export var air_acceleration := 6.0
## Upward speed of a jump, in m/s.
@export var jump_velocity := 5.0
## How quickly the model turns to face the movement direction.
@export var turn_speed := 12.0
## The tallest step, in metres, the player walks up without jumping.
@export var max_step_height := 0.35

@export_group("Swimming")
## The base body's speed in the water, in m/s, and with sprint. Another body swims at this
## times [method body_speed_scale], as it walks.
@export var swim_speed := 1.4
@export var swim_sprint_speed := 2.8
## How fast the player floats up from a dive when they do nothing, in m/s.
@export var float_up_speed := 0.35
## How fast a swimmer reaches the target speed, in m/s².
@export var swim_acceleration := 5.0
## The swimmer's speed through the water at which the swimming clip plays as it was made.
@export var stroke_speed := 1.5

@export_group("Camera")
## Radians the camera turns per pixel of mouse motion.
@export var mouse_sensitivity := 0.003
## How far the camera may look down, in degrees (negative is down).
@export_range(-89.0, 0.0) var min_pitch_deg := -70.0
## How far the camera may look up, in degrees.
@export_range(0.0, 89.0) var max_pitch_deg := 30.0
## Closest and farthest camera distance, in metres.
@export var min_zoom := 1.5
@export var max_zoom := 7.0
## Metres one scroll wheel notch zooms.
@export var zoom_step := 0.5
## Capture the mouse cursor when the player enters the scene.
@export var capture_mouse := true
## Hide the model when a wall pulls the camera closer than this, in metres,
## so the camera does not show the inside of the character's head.
@export var hide_model_within := 0.6

@export_group("Interaction")
## How far away, horizontally, an interactable can be offered, in metres.
@export var interact_range := 2.0
## How far off the way the player faces an interactable can be, in degrees.
@export var interact_max_angle_deg := 70.0

@export_group("Inventory")
## How many slots the pack has.
@export var inventory_slots := 24

## Camera yaw and pitch, in radians. Yaw 0 looks along -Z.
var camera_yaw := 0.0
var camera_pitch := deg_to_rad(-15.0)
## The interactable the prompt is showing, or null.
var current_interactable: Interactable = null
## The game animation (CharacterAnimations name) playing now.
var current_animation := &""
## Where the water is, or null in a world without any to swim in.
var water: WaterLevel = null
## Whether the player swims, and does not walk; and whether they do so under water, and not
## at the surface.
var swimming := false
var diving := false
## Whether the player is on a [Ladder] ([method climb]).
var climbing: bool:
	get:
		return _climb != null and _climb.is_on()
## False while something else has the controls (a conversation): the player
## stands still, ignores its actions and offers no interactable.
var controls_enabled := true
## What the player carries: the pack, [member inventory_slots] slots.
var inventory := Inventory.new()
## The inventions the player has made at the crafting bench.
var recipe_book := RecipeBook.new()
## How long their laps took, by the gnomes' clocks (#580).
var lap_times := LapTimes.new()
## What the player wears: one item in each slot.
var equipment := Equipment.new()
## Whether the lantern in the left hand burns ([method switch_lantern]), but for the time that it is in the water.
var lantern_lit := false
## What of [constant KIT] the player was given.
var kit_given: Array[String] = []
## The name chosen in the character creator; "" for none.
var character_name := ""
## Which map the player's place is on, for a save: "" is the village, whose saves never said it.
var map := ""
## How the player looks ([method set_appearance]), or null for the plain
## base body.
var appearance: CharacterAppearance = null

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _jump_requested := false
var _animation_player: AnimationPlayer
## The height of the model's neck, and its size next to the base body's.
var _neck_height := BASE_NECK_HEIGHT
## The model's skeleton, and what turns its head.
var _skeleton: Skeleton3D
var _gaze: Gaze
## What moves its face: blinks and the eyes (#286).
var _face_life: FaceLife
## Whom the player looks at ([method watch]), or null.
var _watched: Node3D
## Which way the player turns by themselves ([method turn_toward]), or zero.
var _turns_to := Vector3.ZERO
## The step up to the NPC as a talk opens ([method step_up_to]), or null.
var _talk_step: TalkStep
## Their way to a ladder and on it, or null; what puts the body there; where they were at the last step, in the world; what is left of how far from their place on it they began, and
## whether the camera still comes round.
var _climb: PlayerClimbing
var _ladder_hold: LadderHold
var _climbed_to := Vector3.ZERO
var _ladder_gap := Vector3.ZERO
var _ladder_view := false
## How much higher the camera's pivot is than it would be as they go through a floor, and how near the camera is then, from 0 to 1, now and at the step before.
var _ladder_lift := 0.0
var _ladder_near := 0.0
var _ladder_near_before := 0.0
var _body_size := 1.0
## 0 on foot to 1 in the water, and 0 treading water to 1 swimming: the model goes over as
## its clips do.
var _afloat := 0.0
var _stroke := 0.0
var _dive_angle := 0.0
## How wet skin, hair and gear are (#361).
var _wetness := CharacterWetness.new()
## How hard it rains on them, 0 to 1, and the seconds until it looks again.
var _rained_on := 0.0
var _look_at_rain := 0.0
## The water's surface and level at the last step, NAN when there was none.
var _last_surface := NAN
var _last_level := NAN
## The camera distance the player asked for.
var _zoom := 0.0
var _pivot_height := 0.0
var _highest_pivot := 0.0
## 0 for a camera above the water to 1 for one below, how far that keeps it from looking
## down, and the height that it is held above, which sinks slowly where the water ends.
var _camera_under := 0.0
var _camera_goes_under := false
## Which side of the surface it is on now: it changes only once for each time that turns.
var _camera_is_under := false
var _steepest_view := -PI
var _camera_floor := -INF
## How far the last physics step lifted the camera.
var _camera_lift := 0.0
## What that step made of the camera, and the one before it: the height of the pivot, the length
## of the arm, the steepest view, and how far it is under.
var _step := Vector4.ZERO
var _step_before := Vector4.ZERO
## The frame in which the player was last put somewhere else.
var _put_in_frame := -1

@onready var _visual: Node3D = %Visual
@onready var _camera_pivot: Node3D = %CameraPivot
@onready var _spring_arm: SpringArm3D = %SpringArm3D
@onready var _camera: Camera3D = %Camera3D
## How far to the side the camera's eye is, over the shoulder.
@onready var _shoulder := _camera.h_offset
## How much nearer the camera is than it would be in the open, for what is behind the player; and how far away it is then.
var _held_back := 0.0
## For how long something is between them and where the camera's eye is over the shoulder.
var _hidden_for := 0.0
@onready var _drawn_reach := _spring_arm.spring_length
@onready var _eye_shape := SphereShape3D.new()
## The camera of a talk, which takes over from [member _camera] for as long as it lasts.
@onready var talk_camera: TalkCamera = %TalkCamera
## The world prompt and the toasts.
@onready var hud: Hud = %Hud


func _ready() -> void:
	add_to_group(GROUP)
	inventory.max_slots = inventory_slots
	if equipment.world == null:
		equipment.world = get_node_or_null("/root/WorldData")
	equipment.wear_underwear(CharacterBust.has_bust(appearance))
	equipment.changed.connect(_show_gear)
	_show_gear()
	hud.watch_inventory(inventory)
	_spring_arm.add_excluded_object(get_rid())
	# It changes, and not for every other player.
	_spring_arm.shape = _spring_arm.shape.duplicate()
	_zoom = clampf(_spring_arm.spring_length, min_zoom, max_zoom)
	_spring_arm.spring_length = _zoom
	_highest_pivot = _camera_pivot.position.y
	_pivot_height = _highest_pivot
	_eye_shape.radius = CAMERA_EYE
	_measure_body()
	_animation_player = CharacterAnimations.find_player(_visual)
	_apply_camera_rotation()
	_forget_steps()
	_play(&"idle")
	if capture_mouse:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _exit_tree() -> void:
	if capture_mouse:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _unhandled_input(event: InputEvent) -> void:
	if not controls_enabled:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_camera(event.relative)
	elif event.is_action_pressed(&"interact"):
		interact()
	elif event.is_action_pressed(&"jump"):
		_jump_requested = true
	elif event.is_action_pressed(&"lantern"):
		switch_lantern()
	elif event.is_action_pressed(&"camera_zoom_in"):
		zoom(-zoom_step)
	elif event.is_action_pressed(&"camera_zoom_out"):
		zoom(zoom_step)
	elif event.is_action_pressed(&"release_cursor"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event.is_action_pressed(&"capture_cursor"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		return
	get_viewport().set_input_as_handled()


## Who puts the player somewhere else at once calls [method Node.reset_physics_interpolation]
## when they stand there, and nothing slides: the camera goes along.
func _notification(what: int) -> void:
	if what == NOTIFICATION_RESET_PHYSICS_INTERPOLATION and is_node_ready():
		_forget_steps()


func _process(delta: float) -> void:
	_bring_camera_round(delta)
	_place_camera(delta)
	if _face_life == null:
		return
	if _visual.visible and FaceLife.is_seen(self, _face_life.is_awake()):
		_face_life.step(delta, _gaze.for_eyes(), _gaze.is_looking(), false)
	else:
		_face_life.sleep()


func _physics_process(delta: float) -> void:
	var input := Vector2.ZERO
	if controls_enabled:
		input = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	var here := water.at(global_position) if water != null else null
	_start_or_stop_swimming(here)
	_look_after_ladder()
	var direction: Vector3
	if swimming:
		direction = _swim(here, input, delta)
	elif _climb != null and _climb.phase != PlayerClimbing.COMES:
		direction = _go_on_ladder(input, delta)
	else:
		direction = _walk(here, input, delta)
	_jump_requested = false

	if Vector2(direction.x, direction.z).length_squared() > 0.01:
		_visual.rotation.y = lerp_angle(_visual.rotation.y,
				PlayerMovement.yaw_facing(direction), 1.0 - exp(-turn_speed * delta))
	elif _turns_to != Vector3.ZERO and not controls_enabled and _climb == null:
		_visual.rotation.y = lerp_angle(_visual.rotation.y,
				PlayerMovement.yaw_facing(_turns_to), 1.0 - exp(-turn_speed * TALK_TURN * delta))
	_update_animation(here)
	_pass_the_floor(delta)
	_fit_camera_arm()
	if water != null:
		here = water.at(global_position)
		_pose_in_water(here, delta)
		_keep_camera_off_the_surface(here, delta)
	_step_before = _step
	_step = _camera_step()
	_soak_or_dry(here, delta)
	_light_lantern(here)
	_update_interactable()
	_visual.visible = not talk_camera.is_in_player(hide_model_within) if talk_camera.is_active() \
			else _drawn_reach >= (LADDER_HIDES if climbing else hide_model_within)
	_look()


## One step on foot, on the ground or in the air, slower in the water of [param here].
## Returns the way the player wants to go.
func _walk(here: WaterLevel.Water, input: Vector2, delta: float) -> Vector3:
	var direction := PlayerMovement.camera_relative_direction(input, camera_yaw)
	var speed := body_sprint_speed() if controls_enabled and Input.is_action_pressed(&"sprint") \
			else body_walk_speed()
	var on_floor := is_on_floor()
	if here != null and on_floor:
		speed *= PlayerSwimming.wade_factor(here.level - global_position.y, get_float_depth())
	speed *= BedBush.pace_at(get_tree(), global_position)

	var wanted := direction * speed
	var change := acceleration if on_floor else air_acceleration
	if _talk_step != null:
		wanted = _talk_step.advance(delta)
		_turns_to = _talk_step.get_direction()
		if on_floor and Vector2(velocity.x, velocity.z).length() < wanted.length():
			change = TalkStep.START
		if _talk_step.is_over:
			_talk_step = null
	if _climb != null:
		wanted = _climb.come(global_position, body_walk_speed(), delta)
		direction = wanted.normalized()
	var horizontal := Vector2(velocity.x, velocity.z).move_toward(Vector2(wanted.x, wanted.z), change * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.y
	if on_floor and _jump_requested and _climb == null:
		velocity.y = jump_velocity
	elif not on_floor:
		velocity.y -= _gravity * delta

	if on_floor and velocity.y <= 0.0:
		_step_up(delta, wanted)
	move_and_slide()
	return direction


## Gets on [param ladder], at its foot or [param at_top]: they step to it by themselves, turn round when that is needed, and take hold.
func climb(ladder: Ladder, at_top: bool) -> void:
	if swimming or _climb != null or not is_on_floor() or _ladder_hold == null:
		return
	_climb = PlayerClimbing.new(ladder, PlayerClimbing.Body.of(_skeleton), at_top, body_speed_scale())
	_talk_step = null
	_update_interactable()


## They leave the ladder where they are. With [param falls] they push themselves off and fall; otherwise they stand, or something else has put them where they are.
func leave_ladder(falls := false) -> void:
	if _climb == null:
		return
	var was_on := climbing
	var ladder_ahead := _climb.get_facing() if _climb.is_sound() else get_facing()
	_climb = null
	if not was_on:
		return
	_ladder_hold.let_go(not falls)
	_put_weapon_away()
	velocity = -ladder_ahead * LADDER_PUSH if falls else Vector3.DOWN * 0.1
	if falls:
		# It tells whether they are on a floor, which nobody asked as they climbed.
		move_and_slide()


## Ends the climbing when it is over: they gave it up, somebody has put them elsewhere or taken the ladder away, or they swim.
func _look_after_ladder() -> void:
	if _climb == null:
		return
	if not _climb.is_sound() or swimming:
		leave_ladder(true)
	elif _climb.phase == PlayerClimbing.OVER or (_climb.phase == PlayerClimbing.COMES and not controls_enabled):
		leave_ladder()
	elif climbing and global_position.distance_to(_climbed_to) > LADDER_MOVED:
		leave_ladder()


## One step of turning to the ladder, or on it: no physics hold them there, but what [PlayerClimbing] says. Forward is up, whichever way they look. Returns nothing, for
## they keep their face to it.
func _go_on_ladder(input: Vector2, delta: float) -> Vector3:
	var facing := PlayerMovement.yaw_facing(_climb.get_facing())
	_visual.rotation.y = rotate_toward(_visual.rotation.y, facing, PlayerClimbing.TURN * delta)
	if _climb.phase == PlayerClimbing.TURNS:
		velocity = Vector3.DOWN * 0.1
		move_and_slide()
		if absf(angle_difference(_visual.rotation.y, facing)) > PlayerClimbing.FACES:
			_ladder_view = _ladder_view or _climb.lasted == 0.0
			_climb.lasted += delta
			return Vector3.ZERO
		_take_hold()
	if controls_enabled and _jump_requested and _climb.can_let_go():
		leave_ladder(true)
		return Vector3.ZERO
	_climb.climb(0 if absf(input.y) < 0.3 else int(signf(-input.y)), controls_enabled and Input.is_action_pressed(&"sprint"), delta)
	_ladder_gap *= exp(-PlayerClimbing.SETTLES * delta)
	global_position = _climb.ladder.to_global(_climb.place(_climb.way)) + _ladder_gap
	_climbed_to = global_position
	velocity = Vector3.ZERO
	if _climb.phase == PlayerClimbing.OVER:
		_climb.phase = PlayerClimbing.CLIMBS
		leave_ladder()
		move_and_slide()
	return Vector3.ZERO


## Brings the camera behind who gets on a ladder, for in a hole there is no room elsewhere.
func _bring_camera_round(delta: float) -> void:
	if not _ladder_view:
		return
	if _climb == null or not _climb.is_sound():
		_ladder_view = false
		return
	var behind := PlayerMovement.yaw_facing(_climb.get_facing()) + PI
	camera_yaw = wrapf(lerp_angle(camera_yaw, behind, 1.0 - exp(-LADDER_VIEW * delta)), -PI, PI)
	_ladder_view = absf(angle_difference(camera_yaw, behind)) > 0.02
	_apply_camera_rotation()


## Has the camera pass the floor that they climb through. In the hole there is no room behind them, so there it is where their eyes are, and if it only went along with them
## that would take a small body seconds. So it waits under the floor, comes near, is through it quickly, and waits above. All of it follows from how high they are, and so it
## is the same on the way down.
func _pass_the_floor(delta: float) -> void:
	var lift := 0.0
	_ladder_near_before = _ladder_near
	_ladder_near = 0.0
	if climbing:
		var ladder := _climb.ladder
		var top := ladder.to_global(Vector3(0.0, ladder.height, -ladder.lean))
		var behind := top - _climb.get_facing() * PlayerClimbing.AWAY + Vector3(sin(camera_yaw), 0.0, cos(camera_yaw)) * LADDER_CAMERA_BACK
		var query := PhysicsRayQueryParameters3D.create(behind + Vector3.DOWN, behind, _spring_arm.collision_mask, [get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			var lowest: float = hit.position.y - LADDER_CAMERA_UNDER
			var highest := top.y + LADDER_CAMERA_OVER
			var eyes := global_position.y + _pivot_height
			var part := clampf((eyes - lowest) / (highest - lowest), 0.0, 1.0)
			var from := 0.5 - LADDER_CAMERA_PASSES * 0.5
			lift = lerpf(lowest, highest, smoothstep(from, 1.0 - from, part)) - clampf(eyes, lowest, highest)
			_ladder_near = smoothstep(0.1, from, part) * (1.0 - smoothstep(1.0 - from, 0.9, part))
	_ladder_lift = lerpf(_ladder_lift, lift, 1.0 - exp(-LADDER_CAMERA_PACE * delta))
	if not climbing and absf(_ladder_lift) < 0.001:
		_ladder_lift = 0.0
	_camera_pivot.position.y = _pivot_height + _ladder_lift


func _take_hold() -> void:
	_climb.phase = PlayerClimbing.CLIMBS
	_ladder_view = _ladder_view or _climb.lasted == 0.0
	_ladder_gap = global_position - _climb.ladder.to_global(_climb.place(_climb.way))
	_ladder_hold.hold(_climb)
	_put_weapon_away()


## One step of swimming in [param here], which carries the player along. At the surface they
## go up and down with it; a dive leaves it, and ends when they are back.
func _swim(here: WaterLevel.Water, input: Vector2, delta: float) -> Vector3:
	var rise := 0.0
	var speed := swim_speed
	if controls_enabled:
		rise = Input.get_axis(&"dive", &"jump")
		if Input.is_action_pressed(&"sprint"):
			speed = swim_sprint_speed
	speed *= body_speed_scale()
	var floating := maxf(here.surface - get_float_depth(), here.ground)
	if not diving and here.ground < floating - 0.2:
		diving = rise < 0.0 or (input.y < -0.1 and camera_pitch < PlayerSwimming.LOOK_TO_DIVE and _look_to_dive())
	var direction := PlayerSwimming.direction(input, rise, camera_yaw, camera_pitch) if diving \
			else PlayerMovement.camera_relative_direction(input, camera_yaw)

	var along := Vector2(velocity.x, velocity.z).move_toward(
			Vector2(direction.x, direction.z) * speed + Vector2(here.current.x, here.current.z), swim_acceleration * delta)
	velocity.x = along.x
	velocity.z = along.y
	# What the water does itself: a river goes down, and a wave up and down.
	var last := _last_level if diving else _last_surface
	var now := here.level if diving else here.surface
	var lifted := clampf((now - last) / delta, -8.0, 8.0) if is_finite(last) else 0.0
	var climb: float
	if not diving:
		climb = clampf((floating - global_position.y) * 5.0, -2.5, 2.5)
		# Steps or a slip that somebody built carry a swimmer up, until they can stand (#500): the water doesn't pull them down through it.
		if climb < -0.05 and _has_footing():
			climb = 0.0
	elif direction.is_zero_approx():
		climb = float_up_speed
	else:
		climb = direction.y * speed
	# Water stops a fall soon.
	if absf(velocity.y - lifted) > 3.0:
		velocity.y = lerpf(lifted, velocity.y, exp(-4.0 * delta))
	velocity.y = move_toward(velocity.y, climb + lifted, 12.0 * delta)
	_last_surface = here.surface
	_last_level = here.level
	move_and_slide()
	if diving and climb >= 0.0 and global_position.y >= floating - 0.03:
		diving = false
	return direction


func _start_or_stop_swimming(here: WaterLevel.Water) -> void:
	# Without the waves, which would make a swimmer near the beach stand up and lie down.
	var deep := here.level - global_position.y if here != null else -INF
	if not swimming:
		if deep >= get_float_depth():
			_set_swimming(true)
	elif here == null or (deep < _neck_height * PlayerSwimming.STAND_SHARE and _has_footing()):
		_set_swimming(false)


func _set_swimming(on: bool) -> void:
	swimming = on
	diving = false
	_last_surface = NAN
	_last_level = NAN
	motion_mode = MOTION_MODE_FLOATING if on else MOTION_MODE_GROUNDED
	_put_weapon_away()


## Whether there is something under the player's feet that they can stand on.
func _has_footing() -> bool:
	var hit := KinematicCollision3D.new()
	return test_move(global_transform, Vector3.DOWN * 0.1, hit) and hit.get_normal().angle_to(Vector3.UP) <= floor_max_angle


## Puts the player on their feet at once, off a ladder too, with the camera as it is on land. For whoever moves
## them somewhere else: in water they swim again at the next step.
func leave_water() -> void:
	leave_ladder()
	_ladder_view = false
	_ladder_lift = 0.0
	_ladder_near = 0.0
	_ladder_near_before = 0.0
	_set_swimming(false)
	_afloat = 0.0
	_stroke = 0.0
	_dive_angle = 0.0
	_visual.position.y = 0.0
	_visual.rotation.x = 0.0
	_camera_pivot.position.y = _pivot_height
	_camera_goes_under = false
	_camera_is_under = false
	_camera_under = 0.0
	_camera_floor = -INF
	_steepest_view = -PI
	_spring_arm.spring_length = _zoom
	_spring_arm.position = Vector3.ZERO
	_camera_lift = 0.0
	_apply_camera_rotation()
	reset_physics_interpolation()
	# Which tells nobody where a tool has turned the interpolation off.
	_forget_steps()


## How deep the player's origin is below the surface while they float there: the water comes
## to the chest. In deeper water than this they swim.
func get_float_depth() -> float:
	return _neck_height * PlayerSwimming.FLOAT_SHARE


## The swimmer's velocity through the water, in m/s: what the current does is left out.
func _through_water(here: WaterLevel.Water) -> Vector3:
	var through := velocity - (here.current if here != null else Vector3.ZERO)
	if not diving:
		through.y = 0.0
	return through


## Lays the model in the water of [param here], or lets it stand.
func _pose_in_water(here: WaterLevel.Water, delta: float) -> void:
	_afloat = move_toward(_afloat, 1.0 if swimming else 0.0, delta / AFLOAT_SEC)
	_stroke = move_toward(_stroke, 1.0 if current_animation == &"swim" else 0.0, delta / AFLOAT_SEC)
	if _afloat == 0.0 or here == null:
		_visual.position.y = 0.0
		_visual.rotation.x = 0.0
		return
	var through := _through_water(here)
	var angle := -asin(clampf(through.y / maxf(through.length(), 0.7 * swim_speed), -0.9, 0.9)) if diving else 0.0
	_dive_angle = lerpf(_dive_angle, angle, 1.0 - exp(-6.0 * delta))
	var at := global_position
	var ahead := get_facing() * _body_size
	var lies := PlayerSwimming.pose(here.surface - at.y, at.y - here.ground, get_float_depth(), _body_size, _stroke,
			_dive_angle, water.ground_at(at + ahead * PlayerSwimming.HANDS_AHEAD) - at.y,
			water.ground_at(at - ahead * PlayerSwimming.FEET_BEHIND) - at.y,
			water.ground_at(at - ahead * PlayerSwimming.TREAD_BEHIND) - at.y, CharacterAppearance.size_of(_skeleton))
	# Evenly, as the AnimationPlayer goes from one clip to the next.
	_visual.position.y = lies.x * _afloat
	_visual.rotation.x = lies.y * _afloat


## A swimmer gets wet all over, and who wades up to where the water of [param here] comes, and rain wets who is out in it; it dries on land.
func _soak_or_dry(here: WaterLevel.Water, delta: float) -> void:
	var depth := CharacterWetness.ALL_OVER if swimming else here.surface - global_position.y if here != null else 0.0
	_look_at_rain -= delta
	if _look_at_rain <= 0.0:
		_look_at_rain = LOOK_AT_RAIN
		var weather: Weather = get_tree().get_first_node_in_group(Weather.GROUP)
		_rained_on = weather.rain_on(global_position + Vector3.UP * _body_size) if weather != null else 0.0
	_wetness.step(delta, depth, _rained_on)
	_wetness.show_on(get_model())


## Holds the camera above the water, or, once the player has dived, below it, whichever way
## it looks: it never lies in the surface, and goes through it once.
func _keep_camera_off_the_surface(here: WaterLevel.Water, delta: float) -> void:
	var at := global_position
	var under := here.surface - get_float_depth() - at.y if here != null and swimming else 0.0
	_camera_goes_under = diving and under > (CAMERA_RISES_AT if _camera_goes_under else CAMERA_DIVES_AT)
	_camera_under = move_toward(_camera_under, 1.0 if _camera_goes_under else 0.0, delta / CAMERA_DIVE_SEC)
	var share := smoothstep(0.0, 1.0, _camera_under)

	# What it turns round: the head on foot, and in the water a little above the back.
	var height := _pivot_height
	if here != null:
		var back := lerpf(here.surface - at.y, PlayerSwimming.STROKE_LIFT * _body_size,
				smoothstep(0.0, 1.0, under / (PlayerSwimming.UNDER_AT * _body_size)))
		height = lerpf(height, back + SWIM_PIVOT, smoothstep(0.0, 1.0, _afloat))
	_camera_pivot.position.y = height + _ladder_lift
	height += at.y + _ladder_lift

	var there := water.at(_eye_at(_camera_pivot.global_position, _camera_pivot.basis, _spring_arm.get_hit_length()))
	var surface := there.surface if there != null else -INF
	_steepest_view = -PI
	# The arm takes its new length after this step.
	var blocked := _spring_arm.get_hit_length() < _spring_arm.spring_length - 0.01
	_spring_arm.spring_length = _zoom
	if share > 0.0 and here != null:
		# Nearer to the player, and then less steep.
		var room := maxf(surface, here.surface if there == null else -INF) - CAMERA_CLEARANCE - height
		var down := sin(-camera_pitch)
		var length := clampf(room / down, min_zoom, _zoom) if down > 0.0 and room > 0.0 else (min_zoom if down > 0.0 else _zoom)
		_spring_arm.spring_length = lerpf(_zoom, length, share)
		_steepest_view = lerpf(minf(camera_pitch, 0.0), -asin(clampf(room / length, -0.9, 1.0)), share)
	_apply_camera_rotation()
	var reach := minf(_spring_arm.get_hit_length(), _spring_arm.spring_length) if blocked else _spring_arm.spring_length
	_camera_lift = _lift_over(there, height, _camera_pivot.rotation.x, reach, _camera_under, 0.0)
	_spring_arm.position = _camera_pivot.basis.inverse() * Vector3.UP * _camera_lift


## How far the camera has to be lifted to be held above the water of [param there], and out of
## the surface, when it looks up by [param pitch] on an arm of [param reach] metres round a pivot
## at [param height], and is [param under] on its way under water. Each step asks it, and each
## frame before it is drawn.
func _lift_over(there: WaterLevel.Water, height: float, pitch: float, reach: float, under: float, delta: float) -> float:
	var surface := there.surface if there != null else -INF
	var share := smoothstep(0.0, 1.0, under)
	# Where it would be by itself. What it is held above changes slowly, and not how far it is
	# lifted: a lift that lags behind throws the camera up when one looks down fast (#296).
	var by_itself := height + sin(-pitch) * reach
	var hold := surface + CAMERA_CLEARANCE
	if hold < _camera_floor and by_itself < _camera_floor:
		hold = lerpf(_camera_floor, maxf(hold, by_itself), 1.0 - exp(-8.0 * delta))
	_camera_floor = hold
	var lift := maxf(hold - by_itself, 0.0) * (1.0 - share)
	var above := by_itself + lift - surface
	# Once through it stays on that side, however fast one looks up and down meanwhile. Not by
	# the water below a fall, when the player is in that above it.
	if _camera_is_under != _camera_goes_under or global_position.y > surface:
		_camera_is_under = above < 0.0
	lift += (minf(above, -CAMERA_CUT) if _camera_is_under else maxf(above, CAMERA_CUT)) - above if there != null else 0.0
	return lift


## Where this frame shows the player: between the last two physics steps (#354). What goes with
## them on the screen goes by this, and the rules of the game by [member global_position].
func get_drawn_place() -> Vector3:
	# The engine works it out as a frame begins: it doesn't know yet of a jump since then.
	return global_position if _put_in_frame == Engine.get_process_frames() else get_global_transform_interpolated().origin


## Puts the camera where this frame shows it (#354): round the player as they are shown, between
## the last two physics steps, or it would move by one step in one frame, and by none or two in
## the next. What the mouse and the sea did since the last step it follows at once (#322), so it
## looks again how far its arm reaches.
func _place_camera(delta: float) -> void:
	# In flight (the walk on the continent) there are no steps, and nothing holds the camera.
	var walks := is_physics_processing()
	var now := _camera_step()
	var near := 0.0
	if walks:
		var part := Engine.get_physics_interpolation_fraction() if is_physics_interpolated_and_enabled() else 1.0
		now = _step_before.lerp(_step, part)
		near = lerpf(_ladder_near_before, _ladder_near, part)
	var pivot := get_drawn_place() + Vector3.UP * now.x
	var angles := _camera_angles(now.z)
	var turned := Basis.from_euler(angles)
	var lift := _camera_lift
	# In at once, or it would be in a wall; but out again slowly. In a narrow room it would jump to and fro all the time, at each post and each door (#492).
	var held := now.y - _free_reach(pivot + Vector3.UP * lift, turned, now.y)
	_held_back = maxf(held, lerpf(_held_back, held, 1.0 - exp(-CAMERA_GOES_BACK * delta))) if delta > 0.0 else held
	var reach := maxf(now.y - _held_back, 0.0)
	if near > 0.0:
		reach = minf(reach, lerpf(now.y, LADDER_CAMERA_NEAR, near))
	_drawn_reach = reach
	if water != null and walks:
		lift = _lift_over(water.at(_eye_at(pivot, turned, reach)), pivot.y, angles.x, reach, now.w, delta)
	_camera.global_transform = Transform3D(turned, pivot + Vector3.UP * lift + turned.z * reach)
	# Over the shoulder, but not in the wall beside them (#383). Away from it, it goes back slowly.
	var aside := _free_aside(_camera.global_position, turned) if walks else _shoulder
	var wanted := _seen_aside(pivot + Vector3.UP * lift, delta) if walks else _shoulder
	var pace := CAMERA_COMES_ASIDE if wanted < _camera.h_offset else CAMERA_GOES_ASIDE
	_camera.h_offset = minf(aside, lerpf(_camera.h_offset, wanted, 1.0 - exp(-pace * delta)) if delta > 0.0 else wanted)


func _camera_step() -> Vector4:
	return Vector4(_camera_pivot.position.y, _spring_arm.spring_length, _steepest_view, _camera_under)


## Has the camera where the player stands now, whatever was before.
func _forget_steps() -> void:
	_put_in_frame = Engine.get_process_frames()
	_step = _camera_step()
	_step_before = _step
	# As thick as it was out in the open it would be in a low ceiling here from the start, and nothing would hold it in this frame (#559).
	_fit_camera_arm()
	_place_camera(0.0)


## Where the camera's eye is, over the shoulder, when it looks as [param turned] from
## [param reach] metres behind [param pivot].
func _eye_at(pivot: Vector3, turned: Basis, reach: float) -> Vector3:
	return pivot + turned * Vector3(_camera.h_offset, _camera.v_offset, reach)


## Makes the camera's arm thinner where there is little room over the player's head.
func _fit_camera_arm() -> void:
	var arm := _spring_arm.shape as SphereShape3D
	arm.radius = CAMERA_ARM
	_eye_shape.radius = CAMERA_EYE
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = arm
	query.transform.origin = global_position + Vector3.UP * (_camera_pivot.position.y + _camera_lift + CAMERA_UNDER)
	query.collision_mask = _spring_arm.collision_mask
	query.exclude = [get_rid()]
	var space := get_world_3d().direct_space_state
	if space.intersect_shape(query, 1).is_empty():
		return
	query.transform.origin.y -= CAMERA_UNDER
	for thin in CAMERA_THIN_ARMS:
		arm.radius = thin
		_eye_shape.radius = minf(CAMERA_EYE, thin)
		if space.intersect_shape(query, 1).is_empty():
			return


## How far the camera can go back from [param from], up to [param length] metres, before
## something is in its way: what the arm finds in each physics step.
func _free_reach(from: Vector3, turned: Basis, length: float) -> float:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _spring_arm.shape
	query.transform = Transform3D(turned, from)
	query.motion = turned.z * length
	query.collision_mask = _spring_arm.collision_mask
	query.exclude = [get_rid()]
	var space := get_world_3d().direct_space_state
	var found := space.cast_motion(query)[0]
	if found >= 1.0:
		return length
	# The engine looks in 256 pieces, of more than a centimetre, and in some frames it is two or
	# three of them off: along a wall the camera would tremble. So see where the shape touches.
	var free := maxf(found - 4.0 / 256.0, 0.0)
	var blocked := minf(found + 4.0 / 256.0, 1.0)
	var touches := func(share: float) -> bool:
		query.transform.origin = from + turned.z * length * share
		return not space.intersect_shape(query, 1).is_empty()
	if touches.call(free):
		return length * found  # Something that it is in from the start, which doesn't count.
	for i in 12:
		var middle := (free + blocked) * 0.5
		if touches.call(middle):
			blocked = middle
		else:
			free = middle
	return length * free


## How far the camera's eye can go to the side of [param from], up to [member _shoulder], and stay clear of what is there.
func _free_aside(from: Vector3, turned: Basis) -> float:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _eye_shape
	query.transform = Transform3D(turned, from)
	query.motion = turned.x * _shoulder
	query.collision_mask = _spring_arm.collision_mask
	query.exclude = [get_rid()]
	return _shoulder * get_world_3d().direct_space_state.cast_motion(query)[0]


## How far to the side the camera's eye should be, up to [member _shoulder], to see the player's head at [param head]. The edge of a wall it keeps [constant CAMERA_EYE] clear of, always, so it comes in evenly
## as they walk past a corner (#514); something narrow only counts when it has hidden them for a while.
## Of who climbs, the rail round the hole counts too (#585): it does not stop the camera, and right behind them it shows more of them than past the post at its corner.
func _seen_aside(head: Vector3, delta: float) -> float:
	var space := get_world_3d().direct_space_state
	var mask := _spring_arm.collision_mask | (Ladder.LAYER if climbing else 0)
	var sees := func(aside: float) -> bool:
		var eye := _camera.global_position + _camera.global_basis.x * aside
		return space.intersect_ray(PhysicsRayQueryParameters3D.create(head, eye, mask, [get_rid()])).is_empty()
	var is_hidden: bool = not sees.call(_shoulder)
	var clear := _shoulder + CAMERA_EYE
	var is_wall: bool = not sees.call(clear) and not CAMERA_WALL.any(sees)
	_hidden_for = _hidden_for + delta if is_hidden else 0.0
	if not is_wall and _hidden_for < CAMERA_LOSES_SEC:
		return _shoulder
	if not sees.call(0.0):
		return 0.0
	# Where its edge is, to a few millimetres.
	var free := 0.0
	var blocked := _shoulder if is_hidden else clear
	for i in 8:
		var middle := (free + blocked) * 0.5
		if sees.call(middle):
			free = middle
		else:
			blocked = middle
	return clampf(free - CAMERA_EYE, 0.0, _shoulder)


## Gives the controls to the player ([param enabled] true) or takes them
## away (false: see [member controls_enabled]).
func set_controls_enabled(enabled: bool) -> void:
	controls_enabled = enabled
	_turns_to = Vector3.ZERO
	_talk_step = null
	_jump_requested = false
	_update_interactable()


## Turns the camera by a mouse motion of [param relative] pixels.
func rotate_camera(relative: Vector2) -> void:
	_ladder_view = false
	camera_yaw = wrapf(camera_yaw - relative.x * mouse_sensitivity, -PI, PI)
	camera_pitch = clampf(camera_pitch - relative.y * mouse_sensitivity,
			deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
	_apply_camera_rotation()


## Moves the camera [param amount] metres farther away (negative: closer),
## within min_zoom and max_zoom.
func zoom(amount: float) -> void:
	_zoom = clampf(_zoom + amount, min_zoom, max_zoom)
	_spring_arm.spring_length = _zoom


## The camera distance the player asked for; walls, and water overhead, may pull it closer.
func get_zoom() -> float:
	return _zoom


## Turns the model to face [param direction] at once.
func face(direction: Vector3) -> void:
	_visual.rotation.y = PlayerMovement.yaw_facing(direction)
	_visual.reset_physics_interpolation()


## Turns the model round to [param direction], as the player does by themselves, while
## something else has the controls.
func turn_toward(direction: Vector3) -> void:
	_turns_to = direction


## Walks up to [param npc], as near as one stands to talk ([TalkStep]), while something else
## has the controls; whoever gives them back ends it. Who stands near already stays.
func step_up_to(npc: Node3D) -> void:
	_talk_step = TalkStep.new(self, npc)
	if _talk_step.is_over:
		_talk_step = null


## Where the player is shown, or will stand at the end of [method step_up_to].
func get_talk_place() -> Vector3:
	return _talk_step.get_end() if _talk_step != null else get_drawn_place()


## Turns the model to face [param direction] and puts the camera behind it.
func look_toward(direction: Vector3) -> void:
	face(direction)
	camera_yaw = wrapf(PlayerMovement.yaw_facing(direction) + PI, -PI, PI)
	_apply_camera_rotation()
	_place_camera(0.0)


## Where the player is and looks, for a save (SaveSystem).
func save_state() -> Dictionary:
	# Who is on a ladder is found at its nearer end, standing.
	var at := _climb.get_nearer_end() if climbing and _climb.is_sound() else global_position
	var state := {
		"position": [at.x, at.y, at.z],
		"facing": _visual.rotation.y,
		"camera_yaw": camera_yaw,
		"camera_pitch": camera_pitch,
		"name": character_name,
		"kit": kit_given,
		"lantern_lit": lantern_lit,
	}
	if map != "":
		state.map = map
	return state


## Puts the player back as [method save_state] found it; with only the name when that was on another
## [member map], or nowhere yet. Returns whether they were put somewhere.
func load_state(data: Dictionary) -> bool:
	var saved_name: Variant = data.get("name")
	if saved_name is String:
		character_name = saved_name
	kit_given.assign(data.get("kit", []))
	lantern_lit = data.get("lantern_lit", false) == true
	if data.get("map", "") != map:
		return false
	var at: Variant = data.get("position")
	var placed: bool = at is Array and at.size() == 3
	if placed:
		global_position = Vector3(float(at[0]), float(at[1]), float(at[2]))
		velocity = Vector3.ZERO
		leave_water()
		_wetness.dry()
	_visual.rotation.y = float(data.get("facing", _visual.rotation.y))
	camera_yaw = float(data.get("camera_yaw", camera_yaw))
	camera_pitch = float(data.get("camera_pitch", camera_pitch))
	_apply_camera_rotation()
	reset_physics_interpolation()
	return placed


## How fast this body moves next to the base body (#51): the square root
## of its leg length relative to the base body's
## (CharacterAppearance.speed_scale), so shorter legs walk and sprint
## slower, and still step a little faster. 1.0 with no model.
func body_speed_scale() -> float:
	var model := get_model() if _visual != null and _visual.get_child_count() > 0 else null
	return CharacterAppearance.speed_scale(model)


## This body's walking speed, in m/s: [member walk_speed] times
## [method body_speed_scale].
func body_walk_speed() -> float:
	return walk_speed * body_speed_scale()


## This body's sprinting speed, in m/s: [member sprint_speed] times
## [method body_speed_scale].
func body_sprint_speed() -> float:
	return sprint_speed * body_speed_scale()


## The model: a base body instance, the first child of the visual.
func get_model() -> Node3D:
	return _visual.get_child(0) as Node3D


## Shows [param looks]: a fresh base body, shaped to it and baked
## (CharacterAppearance.bake), takes the model's place and goes on with the
## animation. Returns false (and keeps the model) if it could not be baked.
func set_appearance(looks: CharacterAppearance) -> bool:
	leave_ladder(true)
	var old := get_model()
	var model: Node3D = load(CharacterAnimations.BASE_BODY_SCENE).instantiate()
	model.name = "Shaped"
	_visual.add_child(model)
	if not looks.bake(model):
		model.free()
		return false
	if old != null:
		_visual.remove_child(old)
		old.queue_free()
	model.name = "Model"
	_visual.move_child(model, 0)
	appearance = looks
	_measure_body()
	_show_gear()
	_put_weapon_away()
	_animation_player = CharacterAnimations.find_player(model)
	var playing := current_animation
	current_animation = &""
	_play(playing if playing != &"" else &"idle")
	return true


## The appearance, for a save (SaveSystem): CharacterAppearance.to_dict, or
## {} for the plain base body.
func appearance_state() -> Dictionary:
	return appearance.to_dict() if appearance != null else {}


## Shows the appearance [method appearance_state] saved; {} leaves the
## model as it is. An appearance that is not valid is refused with an
## error, and the model stays.
func load_appearance(data: Dictionary) -> void:
	if data.is_empty():
		return
	var looks := CharacterAppearance.from_dict(data)
	if looks != null:
		set_appearance(looks)


## Wears one [param item_id] of [param owner]'s (Item.owner) from the pack
## (Equipment.equip): what its
## slot held goes back in the pack. When it cannot, a toast says why and
## nothing changes. Returns whether it did.
func equip(item_id: String, owner := Inventory.ANY_OWNER) -> bool:
	var item := inventory.get_item(item_id, owner)
	var problem := equipment.equip(inventory, item_id, owner)
	if problem != "":
		show_message(_refusal_eyebrow(problem, "Cannot wear"),
				item.display_name if item != null else "", problem, BvToasts.KIND_WARNING)
	return problem == ""


## Takes off what [param slot] holds, into the pack (Equipment.unequip).
## When the pack is full, a toast says so and it stays on. Returns whether
## it did.
func unequip(slot: String) -> bool:
	var item := equipment.get_item(slot)
	var problem := equipment.unequip(inventory, slot)
	if problem != "":
		show_message(_refusal_eyebrow(problem, "Cannot take off"),
				item.display_name if item != null else "", problem, BvToasts.KIND_WARNING)
	elif slot == "off_hand":
		lantern_lit = false
	return problem == ""


## Lights the lantern in the left hand, or puts it out. Without one it does nothing. Returns whether there is one.
func switch_lantern() -> bool:
	if equipment.get_item("off_hand") == null:
		return false
	lantern_lit = not lantern_lit
	return true


## Puts in the pack what everybody has and the player was not given yet, once. In a full pack there is no room, but then
## nothing is in the left hand either: it goes there.
func receive_kit() -> void:
	for id in KIT:
		var item := Item.from_data(equipment.world, id) if equipment.world != null and not id in kit_given else null
		if item != null and (inventory.add(item, 1, false) or equipment.take(item)):
			kit_given.append(id)


## Tells the player what happened, in a toast (Hud.toast): [param eyebrow]
## says what happened ("Pack full"), [param title] what it happened to,
## [param body] what to do. [param kind] is BvToasts.KIND_WARNING or
## BvToasts.KIND_DANGER, or none.
func show_message(eyebrow: String, title := "", body := "", kind: StringName = &"") -> void:
	hud.toast(eyebrow, title, body, kind)


## The horizontal direction the model faces.
func get_facing() -> Vector3:
	var facing := _visual.global_basis.z
	facing.y = 0.0
	return facing.normalized()


## Where the player's eyes are, in the world.
func eye_position() -> Vector3:
	return Gaze.eyes_on(_skeleton)


## Half the height of the player's head, in metres (Gaze.head_radius_of).
func head_radius() -> float:
	return Gaze.head_radius_of(get_model())


## Has the camera show the faces of [param npcs] and the player, close, above
## [param panel], until [method end_talk_view] (TalkCamera).
func begin_talk_view(npcs: Array[Npc], panel: Control) -> void:
	talk_camera.begin(self, _camera, npcs, panel)


## Gives the view back to the player's own camera.
func end_talk_view() -> void:
	talk_camera.end()


## Looks at the face of [param who] (the NPC the player talks with, #281) until it is
## told otherwise; null: at nobody.
func watch(who: Node3D) -> void:
	_watched = who


## Uses the current interactable, if there is one. On a ladder they let go. Returns whether they did something.
func interact() -> bool:
	if climbing and _climb.can_let_go():
		leave_ladder(true)
		return true
	if current_interactable == null:
		return false
	current_interactable.interact(self)
	return true


## The world prompt for the current interactable,
## [code]{"key": "E", "verb": "Talk", "name": "Marta Hollyhock"}[/code], or
## {} when there is none.
func get_prompt() -> Dictionary:
	if current_interactable == null:
		return {}
	return {
		"key": action_key_label(&"interact"),
		"verb": current_interactable.get_prompt_verb(),
		"name": current_interactable.get_prompt_name(),
	}


## The key bound to [param action] in the Input Map, as the player's keyboard
## layout labels it, or the action name when no key is bound.
static func action_key_label(action: StringName) -> String:
	for event in InputMap.action_get_events(action):
		var key := event as InputEventKey
		if key == null:
			continue
		var keycode := key.keycode
		if key.physical_keycode != KEY_NONE:
			keycode = key.physical_keycode
			# The headless display server has no keyboard layout to ask.
			if DisplayServer.get_name() != "headless":
				keycode = DisplayServer.keyboard_get_keycode_from_physical(keycode)
		return OS.get_keycode_string(keycode)
	return String(action)


## Shows what [member equipment] holds on the model: each slot's gear
## piece, in the item's colours; an empty slot shows nothing.
func _show_gear() -> void:
	var model := get_model() if _visual != null and _visual.get_child_count() > 0 else null
	if model == null or equipment.world == null:
		return
	var shown := CharacterGear.worn(model)
	for slot in Equipment.SLOTS:
		var item := equipment.get_item(slot)
		var piece := ItemVisuals.gear_piece(item, equipment.world) if item != null else null
		if piece == null:
			if shown.has(slot):
				CharacterGear.take_off(model, slot)
			continue
		var colours := piece.tints_from(item.gear_tints())
		if shown.get(slot) == piece:
			if CharacterGear.get_tints(model, slot) != colours:
				CharacterGear.set_tints(model, slot, colours)
		else:
			CharacterGear.wear(model, piece, colours)
	var lantern := CharacterGear.lantern_of(model)
	if lantern != null and lantern.light.get_parent() == lantern:
		# The model hides when the camera is too near, and the light is still there.
		lantern.house_light(self)
	Lantern.spare(model)
	_wetness.show_on(model, true)
	_put_weapon_away()


## The lantern burns while the player has it on and it is out of the water. A swimmer has no hand for it, nor has who climbs.
func _light_lantern(here: WaterLevel.Water) -> void:
	var lantern := CharacterGear.lantern_of(get_model())
	if lantern != null:
		lantern.burning = lantern_lit and not swimming and not climbing and (here == null or lantern.global_position.y - LANTERN_HANGS > here.surface)


## A swimmer has no weapon in the hand, which would be in the way of every stroke, and no
## ground to keep the toes out of. Nor has who is on a ladder.
func _put_weapon_away() -> void:
	var model := get_model() if _visual != null and _visual.get_child_count() > 0 else null
	if model == null:
		return
	var is_away := swimming or climbing
	CharacterGear.put_weapon_away(model, is_away)
	CharacterGear.put_weapon_away(model, is_away, "off_hand")
	var toes := model.find_children(ToeGround.NODE, "ToeGround", true, false)
	if not toes.is_empty():
		(toes[0] as ToeGround).active = not is_away


func _look() -> void:
	if _gaze == null:
		return
	if is_instance_valid(_watched) and _watched.is_inside_tree() and not swimming and not climbing:
		_gaze.look_at_point(_watched.eye_position())
	else:
		_gaze.let_go()


func _measure_body() -> void:
	var model := get_model() if _visual.get_child_count() > 0 else null
	_skeleton = Gaze.skeleton_of(model)
	_gaze = Gaze.of(model)
	FootGround.put_on(model, self)
	# After it, for on a ladder it is this that has the feet.
	_ladder_hold = LadderHold.put_on(model)
	var moving_face := CharacterFace.of(model)
	_face_life = FaceLife.new(moving_face, hash("player")) if moving_face != null else null
	if _skeleton == null:
		return
	_neck_height = _skeleton.get_bone_global_rest(_skeleton.find_bone(&"Neck")).origin.y
	_body_size = _skeleton.motion_scale / BASE_MOTION_SCALE
	_pivot_height = minf(_highest_pivot, _neck_height + PIVOT_OVER_NECK)
	if _afloat == 0.0:
		_camera_pivot.position.y = _pivot_height
	CharacterAppearance.fit_collision($CollisionShape3D, model)


## Whether swimming on while looking down dives: the player's setting.
func _look_to_dive() -> bool:
	var settings := get_node_or_null(^"/root/GameSettings")
	return settings == null or settings.get_value("look_to_dive")


static func _refusal_eyebrow(problem: String, otherwise: String) -> String:
	return "Pack full" if problem.begins_with(Equipment.PACK_FULL_PREFIX) else otherwise


func _apply_camera_rotation() -> void:
	_camera_pivot.rotation = _camera_angles(_steepest_view)


func _camera_angles(steepest: float) -> Vector3:
	return Vector3(maxf(camera_pitch, steepest), camera_yaw, 0.0)


## Lifts the player onto a step in the way, when the step is low enough to walk
## up and there is room to stand on it. CharacterBody3D does not do this
## itself: it would treat the step's edge as a wall. [param wanted] is where the player wants to go.
func _step_up(delta: float, wanted: Vector3) -> void:
	var motion := Vector3(velocity.x, 0.0, velocity.z) * delta
	if motion.length_squared() < 1e-8:
		return
	var walked := motion.length()
	motion = motion.normalized() * maxf(walked, STEP_ONTO)
	var walls := _in_the_way(global_transform, motion)
	if walls.is_empty():
		return  # Nothing, or a slope: move_and_slide() walks up it.
	if _step_onto(global_transform, motion, floor_max_angle, walls):
		return
	# From aside they may come only just over its edge, or go into a wall beside it as well (#554).
	var onto := _far_onto(global_transform, motion, Vector3.ZERO, walked, wanted)
	if onto != Vector3.ZERO and _step_onto(global_transform, onto, STEP_SLANT):
		return
	for wall in walls:
		if -motion.dot(wall) > motion.length() * WALL_AT:
			continue
		for aside in STEP_ASIDE:
			var from := global_transform.translated(wall * aside)
			onto = _far_onto(from, motion, wall, walked + aside, wanted)
			# Not into the wall across; the step itself is seldom quite square.
			if onto == Vector3.ZERO or _in_the_way(global_transform, wall * aside).any(func(face: Vector3) -> bool: return face.dot(wall) < -STEP_AT):
				break
			if _step_onto(from, onto, STEP_SLANT):
				return


## The faces, level, of what [param motion] from [param from] goes into that is too steep to walk up. Before a step at the end of a
## slope the player touches the slope as well, and either can come first: by the first alone they stood still there (#553).
## What they only go along, such as a wall beside them, is not in the way.
func _in_the_way(from: Transform3D, motion: Vector3, hit := KinematicCollision3D.new(), found: Array[Vector3] = []) -> Array[Vector3]:
	if test_move(from, motion, hit, safe_margin, false, TOUCHES):
		_add_faces(found, hit, motion)
	return found


## Each only once: the timbers of a wall face almost the same way.
func _add_faces(found: Array[Vector3], hit: KinematicCollision3D, motion: Vector3) -> void:
	for i in hit.get_collision_count():
		var normal := hit.get_normal(i)
		var face := Vector3(normal.x, 0.0, normal.z)
		if normal.angle_to(Vector3.UP) > floor_max_angle and normal.dot(motion) < -safe_margin and face.length() > safe_margin:
			face = face.normalized()
			if not found.any(func(other: Vector3) -> bool: return other.dot(face) > 0.99):
				found.append(face)


## The way from [param from] along [param wall], if that is not zero, onto the step that [param motion] goes at, and [constant STEP_ONTO] over its edge. Zero if there is no
## step, as beside a slope, which they would go up twice as fast (#553), if they walk no farther than up to it, or if they go more along it than at it.
func _far_onto(from: Transform3D, motion: Vector3, wall: Vector3, walked: float, wanted: Vector3) -> Vector3:
	var along := motion - wall * motion.dot(wall)
	if along.length() < safe_margin:
		return Vector3.ZERO
	along = along.normalized() * maxf(along.length(), STEP_ONTO)
	var hit := KinematicCollision3D.new()
	var step := Vector3.ZERO
	for face in _in_the_way(from, along, hit):
		if face.dot(along) < step.dot(along):
			step = face
	if step == Vector3.ZERO or hit.get_travel().length() > walked or wanted.dot(-step) <= wanted.length() * STEP_AT:
		return Vector3.ZERO
	along -= step * maxf(0.0, STEP_ONTO - (hit.get_travel() - along).dot(step))
	return along - wall * minf(0.0, along.dot(wall))


## Lifts the player from [param from] onto a step and lets them down [param motion] farther, if there is something to stand on that is no steeper than [param slant].
## Returns whether there was.
## If not, [param walls] gets what was in the way on the way there too: of a wall that leans they may touch only what is higher.
func _step_onto(from: Transform3D, motion: Vector3, slant: float, walls: Array[Vector3] = []) -> bool:
	# And then no higher than a doorstep: under a lintel that is not much over the head one goes only so high (#500).
	return _step_as_high(from, motion, max_step_height, slant, walls) or _step_as_high(from, motion, max_step_height * DOORSTEP, slant, walls)


func _step_as_high(from: Transform3D, motion: Vector3, high: float, slant: float, walls: Array[Vector3]) -> bool:
	var lift := Vector3.UP * high
	var hit := KinematicCollision3D.new()
	if test_move(from, lift, hit, safe_margin, false, TOUCHES):
		# As high as there is room for: up a gnome's stair (#500).
		lift = hit.get_travel()
		_add_faces(walls, hit, Vector3.UP)
	var raised := from.translated(lift)
	if test_move(raised, motion, hit, safe_margin, false, TOUCHES):
		_add_faces(walls, hit, motion)
		return false  # Still blocked when raised: a wall, not a step.
	var ahead := raised.translated(motion)
	if not test_move(ahead, -lift, hit, safe_margin, false, TOUCHES):
		return false  # Nothing to stand on.
	# A wall beside them can be the first that they touch (#554).
	for i in hit.get_collision_count():
		if hit.get_normal(i).angle_to(Vector3.UP) <= slant:
			global_position = ahead.origin + hit.get_travel()
			return true
	_add_faces(walls, hit, Vector3.DOWN)
	return false


func _update_animation(here: WaterLevel.Water) -> void:
	if swimming:
		var through := _through_water(here).length()
		# Who falls in goes down feet first.
		var plunges := not diving and velocity.y < -1.5
		var swims := through > (0.35 if current_animation == &"swim" else 0.6) and not plunges
		_play(&"swim" if swims else &"swim_idle", AFLOAT_SEC)
		if _animation_player != null:
			_animation_player.speed_scale = clampf(through / (stroke_speed * body_speed_scale()), 0.6, 1.8) if swims else 1.0
		return
	var speed := Vector2(velocity.x, velocity.z).length()
	if _climb != null and _climb.phase == PlayerClimbing.TURNS:
		speed = walk_speed * body_speed_scale() * 0.5  # They step round.
	var body_scale := body_speed_scale()
	var animation := PlayerMovement.animation_for_speed(speed, walk_speed * body_scale, sprint_speed * body_scale)
	_play(animation, AFLOAT_SEC if _afloat > 0.0 else 0.2)
	if _animation_player == null:
		return
	_animation_player.speed_scale = animation_speed_scale(animation, speed)


## The playback speed for [param animation] at a ground speed of
## [param speed] m/s: for walk and run, the speed at which the clip's feet
## keep pace with the ground (CharacterAnimations.ground_speed_on, which
## follows the model's leg length), so they do not slide; 1.0 for anything
## else.
func animation_speed_scale(animation: StringName, speed: float) -> float:
	if animation != &"walk" and animation != &"run":
		return 1.0
	var natural := 0.0
	if _animation_player != null:
		natural = CharacterAnimations.ground_speed_on(_animation_player,
				CharacterAnimations.clip_for(_animation_player, animation))
	if natural <= 0.0:
		# A clip with no measured speed: assume it was made for this speed.
		natural = body_walk_speed() if animation == &"walk" else body_sprint_speed()
	# The shortest legs the sliders make take about a third of the base
	# body's walking stride, so their walking pace plays them at about 2x.
	return clampf(speed / natural, 0.25, 4.0)


func _play(animation: StringName, blend := 0.2) -> void:
	if animation == current_animation or _animation_player == null:
		return
	if CharacterAnimations.play(_animation_player, animation, blend):
		current_animation = animation


func _update_interactable() -> void:
	var nearest: Interactable = null
	if controls_enabled and is_inside_tree() and _climb == null:
		var candidates := get_tree().get_nodes_in_group(Interactable.GROUP)
		nearest = Interactable.pick(global_position, get_facing(), candidates,
				interact_range, deg_to_rad(interact_max_angle_deg))
	if nearest != current_interactable:
		current_interactable = nearest
		interactable_changed.emit(nearest)
	var prompt := get_prompt()
	if prompt.is_empty():
		hud.hide_prompt()
	else:
		hud.show_prompt(prompt.key, prompt.verb, prompt.name)
