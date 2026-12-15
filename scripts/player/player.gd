class_name Player
extends CharacterBody3D
## The third-person player (docs/DESIGN.md, "Camera and controls").
##
## Moves relative to the camera, turns the model to face where it goes, and
## plays idle, walk or run by speed. The camera sits over the shoulder on a
## SpringArm3D, so walls pull it in instead of being clipped. The player
## offers the nearest Interactable in front of them and uses it on interact.
##
## Every input comes from the Input Map (project.godot): move_forward,
## move_back, move_left, move_right, sprint, jump, interact, camera_zoom_in,
## camera_zoom_out, capture_cursor and release_cursor. Mouse motion turns the
## camera while the cursor is captured.
##
## The player's [Hud] (scenes/ui/hud.tscn) shows the world prompt for the
## offered interactable and the toasts: what goes into the pack, and the
## messages from [method show_message].
##
## The player carries an [Inventory] (the pack), with
## [member inventory_slots] slots, and a [RecipeBook] of their inventions,
## and wears [Equipment] (chest, head and weapon): [method equip] and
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
## False while something else has the controls (a conversation): the player
## stands still, ignores its actions and offers no interactable.
var controls_enabled := true
## What the player carries: the pack, [member inventory_slots] slots.
var inventory := Inventory.new()
## The inventions the player has made at the crafting bench.
var recipe_book := RecipeBook.new()
## What the player wears: one item each in chest, head and weapon.
var equipment := Equipment.new()
## The name chosen in the character creator; "" for none.
var character_name := ""
## How the player looks ([method set_appearance]), or null for the plain
## base body.
var appearance: CharacterAppearance = null

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _jump_requested := false
var _animation_player: AnimationPlayer

@onready var _visual: Node3D = %Visual
@onready var _camera_pivot: Node3D = %CameraPivot
@onready var _spring_arm: SpringArm3D = %SpringArm3D
## The world prompt and the toasts.
@onready var hud: Hud = %Hud


func _ready() -> void:
	inventory.max_slots = inventory_slots
	if equipment.world == null:
		equipment.world = get_node_or_null("/root/WorldData")
	equipment.changed.connect(_show_gear)
	_show_gear()
	hud.watch_inventory(inventory)
	_spring_arm.add_excluded_object(get_rid())
	_spring_arm.spring_length = clampf(_spring_arm.spring_length, min_zoom, max_zoom)
	_animation_player = CharacterAnimations.find_player(_visual)
	_apply_camera_rotation()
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


func _physics_process(delta: float) -> void:
	var input := Vector2.ZERO
	if controls_enabled:
		input = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	var direction := PlayerMovement.camera_relative_direction(input, camera_yaw)
	var speed := body_sprint_speed() if controls_enabled and Input.is_action_pressed(&"sprint") \
			else body_walk_speed()
	var on_floor := is_on_floor()

	var horizontal := Vector2(velocity.x, velocity.z).move_toward(
			Vector2(direction.x, direction.z) * speed,
			(acceleration if on_floor else air_acceleration) * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.y
	if on_floor and _jump_requested:
		velocity.y = jump_velocity
	elif not on_floor:
		velocity.y -= _gravity * delta
	_jump_requested = false

	if on_floor and velocity.y <= 0.0:
		_step_up(delta)
	move_and_slide()

	if direction.length_squared() > 0.01:
		_visual.rotation.y = lerp_angle(_visual.rotation.y,
				PlayerMovement.yaw_facing(direction), 1.0 - exp(-turn_speed * delta))
	_update_animation()
	_update_interactable()
	_visual.visible = _spring_arm.get_hit_length() >= hide_model_within


## Gives the controls to the player ([param enabled] true) or takes them
## away (false: see [member controls_enabled]).
func set_controls_enabled(enabled: bool) -> void:
	controls_enabled = enabled
	_jump_requested = false
	_update_interactable()


## Turns the camera by a mouse motion of [param relative] pixels.
func rotate_camera(relative: Vector2) -> void:
	camera_yaw = wrapf(camera_yaw - relative.x * mouse_sensitivity, -PI, PI)
	camera_pitch = clampf(camera_pitch - relative.y * mouse_sensitivity,
			deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
	_apply_camera_rotation()


## Moves the camera [param amount] metres farther away (negative: closer),
## within min_zoom and max_zoom.
func zoom(amount: float) -> void:
	_spring_arm.spring_length = clampf(_spring_arm.spring_length + amount, min_zoom, max_zoom)


## The camera distance the player asked for; walls may pull it closer.
func get_zoom() -> float:
	return _spring_arm.spring_length


## Turns the model to face [param direction] at once.
func face(direction: Vector3) -> void:
	_visual.rotation.y = PlayerMovement.yaw_facing(direction)


## Turns the model to face [param direction] and puts the camera behind it.
func look_toward(direction: Vector3) -> void:
	face(direction)
	camera_yaw = wrapf(PlayerMovement.yaw_facing(direction) + PI, -PI, PI)
	_apply_camera_rotation()


## Where the player is and looks, for a save (SaveSystem).
func save_state() -> Dictionary:
	return {
		"position": [global_position.x, global_position.y, global_position.z],
		"facing": _visual.rotation.y,
		"camera_yaw": camera_yaw,
		"camera_pitch": camera_pitch,
		"name": character_name,
	}


## Puts the player back as [method save_state] found it.
func load_state(data: Dictionary) -> void:
	var at: Variant = data.get("position")
	if at is Array and at.size() == 3:
		global_position = Vector3(float(at[0]), float(at[1]), float(at[2]))
		velocity = Vector3.ZERO
	_visual.rotation.y = float(data.get("facing", _visual.rotation.y))
	camera_yaw = float(data.get("camera_yaw", camera_yaw))
	camera_pitch = float(data.get("camera_pitch", camera_pitch))
	_apply_camera_rotation()
	var saved_name: Variant = data.get("name")
	if saved_name is String:
		character_name = saved_name


## How fast this body moves next to the base body (#51): the square root
## of its leg length relative to the base body's
## (CharacterAppearance.leg_length_scale). Bodies of one build but another
## size then move with gaits that look alike (the Froude rule), so shorter
## legs walk and sprint slower, and still step a little faster. 1.0 with
## no model.
func body_speed_scale() -> float:
	var model := get_model() if _visual != null and _visual.get_child_count() > 0 else null
	return sqrt(CharacterAppearance.leg_length_scale(model))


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
	_show_gear()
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


## Wears one [param item_id] from the pack (Equipment.equip): what its
## slot held goes back in the pack. When it cannot, a toast says why and
## nothing changes. Returns whether it did.
func equip(item_id: String) -> bool:
	var item := inventory.get_item(item_id)
	var problem := equipment.equip(inventory, item_id)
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
	return problem == ""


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


## Uses the current interactable, if there is one. Returns whether it did.
func interact() -> bool:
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


static func _refusal_eyebrow(problem: String, otherwise: String) -> String:
	return "Pack full" if problem.begins_with(Equipment.PACK_FULL_PREFIX) else otherwise


func _apply_camera_rotation() -> void:
	_camera_pivot.rotation = Vector3(camera_pitch, camera_yaw, 0.0)


## Lifts the player onto a step in the way, when the step is low enough to walk
## up and there is room to stand on it. CharacterBody3D does not do this
## itself: it would treat the step's edge as a wall.
func _step_up(delta: float) -> void:
	var motion := Vector3(velocity.x, 0.0, velocity.z) * delta
	if motion.length_squared() < 1e-8:
		return
	var hit := KinematicCollision3D.new()
	if not test_move(global_transform, motion, hit):
		return
	if hit.get_normal().angle_to(Vector3.UP) <= floor_max_angle:
		return  # A slope: move_and_slide() walks up it.
	var lift := Vector3.UP * max_step_height
	if test_move(global_transform, lift):
		return  # No headroom.
	var raised := global_transform.translated(lift)
	if test_move(raised, motion):
		return  # Still blocked when raised: a wall, not a step.
	var ahead := raised.translated(motion)
	var landing := KinematicCollision3D.new()
	if not test_move(ahead, -lift, landing):
		return  # Nothing to stand on.
	if landing.get_normal().angle_to(Vector3.UP) > floor_max_angle:
		return
	global_position = ahead.origin + landing.get_travel()


func _update_animation() -> void:
	var speed := Vector2(velocity.x, velocity.z).length()
	var body_scale := body_speed_scale()
	var animation := PlayerMovement.animation_for_speed(speed, walk_speed * body_scale, sprint_speed * body_scale)
	_play(animation)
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


func _play(animation: StringName) -> void:
	if animation == current_animation or _animation_player == null:
		return
	if CharacterAnimations.play(_animation_player, animation, 0.2):
		current_animation = animation


func _update_interactable() -> void:
	var nearest: Interactable = null
	if controls_enabled and is_inside_tree():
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
