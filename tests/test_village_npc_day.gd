extends GutTest
## End-to-end: the village over part of a day, with the real clock running
## fast. The NPCs go where their schedules say as the hours pass (nobody sets
## the time); then the player, steered with the move and sprint actions,
## catches up with Marta as she walks home to the tavern for the evening,
## sees the talk prompt, and presses the interact action: the conversation
## opens, and she stops and faces the player. The player closes it with Esc
## and walks off, and she walks on.
##
## The GameClock autoload runs at one in-game day per minute and a half, and
## the game at twice its speed (Engine.time_scale).

const SCENE := preload("res://scenes/world/village.tscn")
const DAY_MINUTES := 1.5
const TIME_SCALE := 2.0
const START_HOUR := 10.0
const ARRIVAL_RADIUS := 3.0

var _village: Village
var _spawner: NpcSpawner
var _player: Player
var _clock: Node
var _saved_clock := {}


func before_all() -> void:
	_clock = get_tree().root.get_node("GameClock")
	_saved_clock = {"paused": _clock.paused, "hour": _clock.hour, "minutes": _clock.real_minutes_per_day}
	_clock.paused = true
	_clock.set_time(START_HOUR)
	_clock.real_minutes_per_day = DAY_MINUTES
	_village = SCENE.instantiate()
	_player = _village.get_node("%Player")
	_player.capture_mouse = false
	add_child(_village)
	_spawner = _village.get_node("Npcs")
	if not _village.is_navigation_ready():
		await wait_for_signal(_village.navigation_ready, 30.0, "navigation mesh baked")
	Engine.time_scale = TIME_SCALE
	_clock.paused = false


func after_all() -> void:
	Engine.time_scale = 1.0
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	_clock.paused = _saved_clock.paused
	_clock.set_time(_saved_clock.hour)
	_clock.real_minutes_per_day = _saved_clock.minutes
	_village.free()


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _at_place(npc: Npc, place_id: String) -> bool:
	return npc.state == Npc.State.AT_PLACE and npc.current_place == place_id \
			and _flat(npc.global_position - _village.get_place_position(place_id)).length() < ARRIVAL_RADIUS


func _send_action(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	await wait_process_frames(2)
	event = InputEventAction.new()
	event.action = action
	event.pressed = false
	Input.parse_input_event(event)
	await wait_process_frames(1)


func test_npcs_follow_the_clock_and_stop_to_talk() -> void:
	var marta := _spawner.get_npc("marta")
	var fizzwick := _spawner.get_npc("fizzwick")

	# Morning: Marta is in the tavern, Fizzwick at his workshop.
	assert_eq(_clock.get_time_of_day(), "morning")
	assert_true(await wait_until(func() -> bool: return _at_place(marta, "tavern") and _at_place(fizzwick, "workshop"),
			20.0, "morning places"), "in the morning Marta is at the tavern and Fizzwick at his workshop")

	# Noon comes by itself; they go to their afternoon places.
	assert_true(await wait_until(func() -> bool: return _at_place(marta, "well") and _at_place(fizzwick, "crafting_bench"),
			30.0, "afternoon places"), "in the afternoon Marta is at the well and Fizzwick at the bench")
	assert_eq(_clock.get_time_of_day(), "afternoon", "they got there in the afternoon")
	gut.p("Afternoon places reached at %s." % _clock.format_time())

	# The player waits by the well for the evening.
	var terrain: Terrain = _village.get_node("Mossbrook/Terrain")
	var well := _village.get_place_position("well")
	var wait_at := well + Vector3(7.0, 0.0, 2.0)
	_player.global_position = Vector3(wait_at.x, terrain.get_height(wait_at.x, wait_at.z) + 0.1, wait_at.z)
	_player.velocity = Vector3.ZERO
	_player.look_toward(_flat(marta.global_position - _player.global_position).normalized())
	assert_true(await wait_until(func() -> bool:
			return marta.state == Npc.State.WALKING and marta.current_place == "tavern" \
					and _flat(marta.velocity).length() > 1.0,
			40.0, "Marta sets off for the tavern"), "in the evening Marta walks home to the tavern")
	assert_eq(_clock.get_time_of_day(), "evening")

	# Catch up with her, steering with the camera and the move actions.
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	var frames_left := 600
	while _player.current_interactable != marta.interactable and frames_left > 0:
		_player.look_toward(_flat(marta.global_position - _player.global_position).normalized())
		await wait_physics_frames(1)
		frames_left -= 1
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	assert_eq(_player.current_interactable, marta.interactable, "Marta is offered")
	assert_eq(_player.get_prompt(), {"key": "E", "verb": "Talk", "name": "Marta Hollyhock"})
	assert_true(_player.hud.is_prompt_visible(), "the prompt is on screen")
	var to_tavern := _flat(marta.global_position - _village.get_place_position("tavern")).length()
	assert_gt(to_tavern, ARRIVAL_RADIUS, "caught her on the way")

	await _send_action(&"interact")
	assert_true(marta.is_talking(), "the interact action started a talk")
	assert_true(_village.conversation.is_open(), "and opened the conversation")
	assert_eq(_village.conversation.npc, marta)
	await wait_physics_frames(30)
	var stopped_at := marta.global_position
	await wait_physics_frames(90)
	assert_lt(_flat(marta.global_position - stopped_at).length(), 0.05, "she stopped")
	var to_player := _flat(_player.global_position - marta.global_position).normalized()
	assert_gt(marta.get_facing().dot(to_player), 0.95, "she faces the player")

	# The player leaves the conversation and walks off; she goes on to the tavern.
	await _send_action(&"ui_cancel")
	assert_false(_village.conversation.is_open(), "Esc closed the conversation")
	assert_false(marta.is_talking(), "closing the conversation ends the talk")
	_player.look_toward(to_player)
	Input.action_press(&"move_forward")
	await wait_physics_frames(30)
	Input.action_release(&"move_forward")
	assert_true(await wait_until(func() -> bool: return _at_place(marta, "tavern"), 30.0, "Marta reaches the tavern"),
			"she walks on to the tavern")
	gut.p("Marta reached the tavern at %s." % _clock.format_time())
