extends GutTest
## End-to-end: an NPC's face in the village (scenes/world/village.tscn), with a
## FakeAiProvider (#286; docs/design/npcs.md, "Moods and speech"): in a talk it shows the
## reply's mood and speaks while the reply streams in, another mood takes its place without
## a jump, and after it the face is at rest again. (test_face_life.gd steps it by hand.)

const SCENE := preload("res://scenes/world/village.tscn")
## Real seconds to allow for a turn.
const TIMEOUT := 30.0

var _village: Village
var _spawner: NpcSpawner
var _player: Player
var _conversation: Conversation
var _fake: FakeAiProvider
var _marta: Npc
var _clock: Node
var _saved_clock := {}


func before_all() -> void:
	_clock = get_tree().root.get_node("GameClock")
	_saved_clock = {"paused": _clock.paused, "hour": _clock.hour}
	_clock.paused = true
	_clock.set_time(8.0)
	_village = SCENE.instantiate()
	_player = _village.get_node("%Player")
	_player.capture_mouse = false
	add_child(_village)
	_spawner = _village.npc_spawner
	_conversation = _village.conversation
	_fake = FakeAiProvider.new()
	add_child(_fake)
	_conversation.provider = _fake
	_marta = _spawner.get_npc("marta")
	await UnwatchedWaits.navigation(self, _village, 30.0)


func after_all() -> void:
	_conversation.close()
	_clock.set_time(_saved_clock.hour)
	_clock.paused = _saved_clock.paused
	_village.free()
	_fake.free()


func before_each() -> void:
	_conversation.close()
	_fake.replies.clear()
	_marta.memory.clear()
	# She stays where she is.
	_marta.current_place = _marta.wanted_place()
	_marta.state = Npc.State.AT_PLACE
	_marta._pause_left = INF


## Puts the player 1.5 m in front of [param npc], facing it.
func _stand_before(npc: Npc) -> void:
	_player.global_position = npc.global_position + Vector3(0.0, 0.5, 1.5)
	_player.velocity = Vector3.ZERO
	_player.look_toward(Vector3.FORWARD)
	await wait_physics_frames(3)


func _open_with(npc: Npc) -> void:
	await _stand_before(npc)
	assert_true(_conversation.open(npc, _player), "the conversation opens")


func _reply(speech: String, mood: String, actions: Array, delay_sec: float, stream: bool) -> void:
	_fake.replies.append({
		"text": JSON.stringify({"mood": mood, "speech": speech, "actions": actions}, "", false),  # In this order.
		"delay_sec": delay_sec,
		"stream": stream,
	})


## How far Marta's face shows [param shape]: the skin's own blend shape.
func _shown(shape: StringName) -> float:
	var skin: MeshInstance3D = Gaze.skeleton_of(_marta).get_node(ExpressionBake.FACE_MESH)
	return skin.get_blend_shape_value(skin.find_blend_shape_by_name(ExpressionBake.SHAPE_PREFIX + shape))


func test_the_npc_s_face_shows_the_mood_and_speaks_while_the_reply_comes_in() -> void:
	await _open_with(_marta)
	await wait_seconds(1.0)
	assert_almost_eq(_shown(&"brow_anger"), 0.0, 0.01)
	assert_eq(_shown(&"mouth_open"), 0.0, "nobody speaks yet")

	_reply("You took it from her shelf? Get out of my sight before I call the council!", "angry", [], 3.0, true)
	_conversation.send_message("I took the bread.")
	assert_true(await wait_until(_marta.is_speaking, TIMEOUT))
	assert_eq(_conversation.get_node("%MoodLabel").text, "angry", "before the speech is all there")
	assert_true(await wait_until(func() -> bool: return _shown(&"mouth_open") > 0.1, 2.0), "her mouth moves")
	assert_true(await wait_until(func() -> bool: return _shown(&"brow_anger") > 0.8, 2.0), "she looks angry")
	assert_true(_marta.is_speaking(), "while she speaks")
	assert_true(await wait_until(func() -> bool: return not _conversation.busy, TIMEOUT))
	await wait_seconds(0.5)
	assert_almost_eq(_shown(&"mouth_open"), 0.0, 0.01, "and stops with the words")
	assert_gt(_shown(&"brow_anger"), 0.5, "but stays angry")

	# The next mood takes its place without a jump. Some frames take long, as on a busy machine,
	# and the one after such a frame is short (#395): each movement goes by the time of its own
	# frame, and with one physics step in a frame at most no jump is lost in a long one.
	var steps := Engine.max_physics_steps_per_frame
	Engine.max_physics_steps_per_frame = 1
	_reply("Oh, you paid for it. Then sit down, love.", "happy", [], 1.0, true)
	_conversation.send_message("I paid.")
	var before := _shown(&"brow_anger")
	var worst := 0.0
	var waited := 0
	while (_shown(&"cheeks_up") < 0.8 or _shown(&"brow_anger") > 0.05) and waited < 600:
		waited += 1
		if waited % 5 == 0:
			OS.delay_msec(80)
		# As much as a spring of that rate moves in the frame that has begun, and a little more.
		var most := FaceLife.FEEL_RATE * get_process_delta_time() * 0.5 + 0.02
		await get_tree().process_frame  # The next one begins.
		worst = maxf(worst, absf(_shown(&"brow_anger") - before) / most)
		before = _shown(&"brow_anger")
	Engine.max_physics_steps_per_frame = steps
	assert_lt(waited, 600, "she looks happy now")
	assert_lt(worst, 1.0, "no jump")

	_conversation.close()
	assert_true(await wait_until(func() -> bool: return _shown(&"cheeks_up") < 0.3, 6.0), "after the talk it fades")
	assert_gt(_shown(&"cheeks_up"), 0.1, "to her own face at rest")


func test_a_face_far_from_the_camera_is_at_rest() -> void:
	await _stand_before(_marta)
	await wait_process_frames(3)
	assert_true(_marta.face_life.is_awake())
	_player.global_position = _marta.global_position + Vector3(0.0, 0.5, 30.0)
	await wait_physics_frames(5)
	await wait_process_frames(2)
	assert_false(_marta.face_life.is_awake())
	assert_eq(_shown(&"cheeks_up"), 0.0)
	assert_null(_spawner.get_npc("fizzwick").face_life, "a KayKit stand-in has none")


func test_what_an_npc_makes_of_the_player_shows_at_rest() -> void:
	await _stand_before(_marta)
	for case: Array in [[-40, "neutral", "annoyed"], [-40, "afraid", "afraid"], [40, "neutral", "happy"], [0, "neutral", "happy"]]:
		_marta.memory.attitude = case[0]
		_marta.memory.last_mood = case[1]
		_marta._set_resting_face()
		assert_true(await wait_until(func() -> bool: return _marta.face_life.strength_of(case[2]) > 0.15, 6.0), "%s" % [case])
