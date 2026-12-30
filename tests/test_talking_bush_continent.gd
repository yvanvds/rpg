extends GutTest
## End-to-end: the burning bush talks in the game on the continent (scenes/world/continent.tscn, #462; docs/design/npcs.md, "The burning bush"), on a
## small world that this test makes itself, with a FakeAiProvider. The real player walks up, is spoken to, talks through the window, walks off,
## and finds it again after saving and loading. A save of the village keeps what its NPCs remember.

const SCENE := preload("res://scenes/world/continent.tscn")
const TEST_ROOT := "user://test_saves/talking_bush"
const SCRATCH := "user://test_talking_bush"
const TIMEOUT := 30.0
const SPACING := 2.0
const SIZE := 64
const HEIGHT := 20.0
const START := Vector2(-20, 30)
## North of the start, the way one looks at first.
const BUSH := Vector2(-20, 14)

var _saves: Node
var _clock: Node
var _saved := {}
var _continent: Continent
var _provider: FakeAiProvider
var _has_started := false


func before_all() -> void:
	_saves = get_tree().root.get_node("SaveSystem")
	_clock = get_tree().root.get_node("GameClock")
	_saved = {"root": _saves.root_dir, "paused": _clock.paused, "hour": _clock.hour, "day": _clock.day}
	_saves.root_dir = TEST_ROOT
	_saves.delete_slot()
	_saves.end_session()
	_saves.new_game()
	_provider = FakeAiProvider.new()
	add_child(_provider)
	_build_world()


func after_all() -> void:
	_leave()
	_provider.free()
	_saves.delete_slot()
	_saves.end_session()
	_saves.new_game()
	_saves.root_dir = _saved.root
	_clock.day = _saved.day
	_clock.set_time(_saved.hour)
	_clock.paused = _saved.paused
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func after_each() -> void:
	Input.action_release(&"move_forward")


## Level sand, with the bush on it.
func _build_world() -> void:
	var world := SCRATCH.path_join("world")
	DirAccess.make_dir_recursive_absolute(world.path_join("terrain"))
	var heights := PackedFloat32Array()
	var control := PackedInt32Array()
	heights.resize(SIZE * SIZE)
	heights.fill(HEIGHT)
	control.resize(SIZE * SIZE)
	control.fill(Terrain3DUtil.enc_base(GroundMix.grounds().find("sand")))
	for z in [-1, 0]:
		for x in [-1, 0]:
			var region := Terrain3DRegion.new()
			region.location = Vector2i(x, z)
			region.region_size = SIZE
			region.vertex_spacing = SPACING
			region.height_map = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RF, heights.to_byte_array())
			region.control_map = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RF, control.to_byte_array())
			region.calc_height_range()
			region.modified = true
			region.save(world.path_join("terrain").path_join(Terrain3DUtil.location_to_filename(region.location)))
	_write(world.path_join("terrain/terrain.json"), {"spacing": SPACING, "region_size": SIZE, "regions": 4, "sea_level": 0.0,
			"ground": "small", "grounds": GroundMix.grounds()})
	_write(SCRATCH.path_join("layout.json"), {"fixed_points": [{"id": "home", "name": "Home", "at": [START.x, START.y]}],
			"settlements": [{"id": SkyWeather.read().smog.at, "name": "Smoke", "kind": "city", "at": [60, -40]}]})
	SmallRocks.write(world, {"burning_bush": [Transform3D(Basis.IDENTITY, Vector3(BUSH.x, HEIGHT, BUSH.y))]}, "small", [], "wonders")


func _write(path: String, data: Dictionary) -> void:
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(data))


func _enter() -> void:
	_has_started = false
	_continent = SCENE.instantiate()
	_continent.get_node("%Player").capture_mouse = false
	_continent.world = SCRATCH.path_join("world")
	_continent.layout = SCRATCH.path_join("layout.json")
	_continent.with_grass = false
	_continent.with_trees = false
	_continent.started.connect(func() -> void: _has_started = true)
	add_child(_continent)
	await wait_until(func() -> bool: return _has_started, TIMEOUT)
	assert_true(_has_started, "the game started")
	_continent.conversation.provider = _provider


func _leave() -> void:
	if is_instance_valid(_continent):
		_continent.free()


func _away() -> float:
	return _continent.talking_bush.distance_to_player()


## The player walks to the bush, or away from it, until [param there] holds.
func _walk(to_it: bool, there: Callable) -> void:
	var player := _continent.player
	var way := _continent.talking_bush.global_position - player.global_position
	player.camera_yaw = atan2(-way.x, -way.z) + (0.0 if to_it else PI)
	Input.action_press(&"move_forward")
	await wait_until(there, TIMEOUT)
	Input.action_release(&"move_forward")
	await wait_physics_frames(3)


func _is_from(line: String, list: String) -> bool:
	return line in _continent.talking_bush.sheet.calls[list]


func test_the_bush_is_met_left_and_found_again() -> void:
	assert_eq(_saves.write_slot({"meta": {"save_version": 1, "created": "2026-12-20T10:00:00Z", "saved": "2026-12-20T11:00:00Z", "play_time_sec": 60.0},
			"world": {}, "directories": {"npc_memory": {"marta": {"npc_id": "marta", "summary": "I have met Tamsin."}}}}), OK)
	assert_eq(_saves.load_game(), OK)
	await _enter()
	var bush := _continent.talking_bush
	var player := _continent.player
	var hud := player.hud
	var talk := _continent.conversation
	assert_not_null(bush)
	assert_false(hud.caption.visible, "nothing from afar")

	await _walk(true, func() -> bool: return hud.caption.visible)
	assert_between(_away(), TalkingBush.NEAR - 1.5, TalkingBush.NEAR)
	assert_eq(hud.caption_text.text, "What are you looking at? Never seen a talking bush before?")
	assert_eq(hud.caption_name.text, "The Burning Bush")
	var screen := player.get_viewport().get_visible_rect()
	assert_true(screen.encloses(hud.caption.get_global_rect()), "all of it is to be seen: %s in %s" % [hud.caption.get_global_rect(), screen])
	assert_eq(_provider.received.size(), 0, "no model is asked for that")

	await _walk(true, func() -> bool: return hud.world_prompt.visible)
	assert_gt(_away(), 1.6, "from outside the flames")
	var press := InputEventAction.new()
	press.action = &"interact"
	press.pressed = true
	Input.parse_input_event(press)
	await wait_until(talk.is_open, 5.0)
	assert_true(talk.is_open())
	assert_false(hud.caption.visible, "what it said is in the window now")
	assert_eq(talk.brain.history.size(), 1, "and it knows that it did")
	assert_false((talk.get_node("%GiveButton") as Control).visible, "there is nothing to give it")

	_provider.replies.append({"text": JSON.stringify({"speech": "Go? I am not stuck. I am situated.", "mood": "angry", "attitude_delta": -2,
			"actions": [{"type": "walk_to", "target": "well"}, {"type": "give_item", "item_id": "glowcap", "count": 1}]})})
	var stood := bush.global_position
	talk.send_message("You can't go anywhere, can you?")
	await wait_until(func() -> bool: return not talk.busy, 10.0)
	assert_eq(_provider.received.size(), 1)
	assert_eq(bush.memory.recent.size(), 2)
	await wait_seconds(1.5)
	assert_gt(_continent.wonders.fire.burns, 1.2, "its flames rise")
	assert_eq(bush.global_position, stood, "and it goes nowhere")
	assert_false(player.inventory.has("glowcap"), "nor gives anything")
	assert_gt(_away(), 1.9, "nobody is made to stand in the fire")

	# The player leaves in the middle of the answer.
	_provider.replies.append({"text": JSON.stringify({"speech": "It began nine nights before...", "mood": "happy", "actions": []}), "delay_sec": 60.0})
	talk.send_message("How did you come here?")
	await wait_seconds(0.3)
	assert_true(talk.busy)
	talk.close()
	await _walk(false, func() -> bool: return hud.caption.visible)
	assert_true(_is_from(hud.caption_text.text, "cut"), hud.caption_text.text)
	await _walk(false, func() -> bool: return bush.left_alone)
	assert_true(_is_from(hud.caption_text.text, "gone"), hud.caption_text.text)
	await wait_seconds(3.0)
	assert_lt(_continent.wonders.fire.burns, 0.7, "it sulks")

	var remembered := bush.memory.to_dict()
	assert_eq(_saves.save_game(), OK)
	_leave()
	_saves.end_session()
	assert_eq(_saves.load_game(), OK)
	await _enter()
	bush = _continent.talking_bush
	assert_eq(bush.memory.recent.size(), remembered.recent.size(), "it remembers the player")
	assert_eq(_saves.collect().directories.npc_memory.marta.summary, "I have met Tamsin.", "and Marta still does")
	hud = _continent.player.hud
	await _walk(true, func() -> bool: return hud.caption.visible)
	assert_true(_is_from(hud.caption_text.text, "back"), hud.caption_text.text)
