extends GutTest
## What the owner writes down while playing (#534; docs/design/playtest-notes.md): with the keyboard alone, in the real scene of a house (scenes/debug/house_look.tscn), and the command of the note that leads
## back there. tools/playtest_notes.py then lists the notes and removes the named ones. The same on the continent is in tests/test_continent.gd, and in the walk in tests/assets/test_world_walk.gd.

const LOOK := "res://scenes/debug/house_look.tscn"
const FOLDER := "user://test_playtest_notes"
const UiKeys := preload("res://tests/ui_keys.gd")

var _clock: Node
var _saved := {}


func before_each() -> void:
	_clock = get_node(^"/root/GameClock")
	_saved = {"hour": _clock.hour, "paused": _clock.paused}
	_remove_folder()


func after_each() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_clock.hour = _saved.hour
	_clock.paused = _saved.paused
	_remove_folder()


func _remove_folder() -> void:
	for file in DirAccess.get_files_at(FOLDER) if DirAccess.dir_exists_absolute(FOLDER) else PackedStringArray():
		DirAccess.remove_absolute(FOLDER.path_join(file))
	DirAccess.remove_absolute(FOLDER)


func _open(arguments: String) -> Node3D:
	var look: Node3D = load(LOOK).instantiate()
	look.arguments = arguments.split(" ", false)
	look.get_node(^"Player").capture_mouse = false
	add_child_autofree(look)
	assert_eq(look.problem, "")
	look.notes.folder = FOLDER
	look.notes.picture_taker = func() -> Image:
		var picture := Image.create_empty(32, 18, false, Image.FORMAT_RGB8)
		picture.fill(Color.DARK_GREEN)
		return picture
	return look


func _type(text: String) -> void:
	for letter in text:
		var event := InputEventKey.new()
		event.unicode = letter.unicode_at(0)
		event.pressed = true
		get_viewport().push_input(event)


func _press(key: Key, shift := false) -> void:
	UiKeys.press(get_viewport(), key, shift)


func _write(words: String) -> void:
	_press(PlaytestNotes.KEY)
	_type(words)
	_press(KEY_ENTER)


## The camera follows the player by the time that goes by, and not by the frame: how many of those it takes depends on how busy the machine is.
func _wait_till_still(player: Player) -> void:
	var last := [Vector3.INF, Vector3.INF]
	for i in 60:
		await wait_physics_frames(10)
		var now := [player.global_position, get_viewport().get_camera_3d().global_position]
		if now[0].distance_to(last[0]) < 0.001 and now[1].distance_to(last[1]) < 0.001:
			return
		last = now
	fail_test("the player and the camera don't come to rest")


func _notes() -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string(FOLDER.path_join(PlaytestNotes.FILE))).notes


func _tool(arguments: Array) -> Array:
	var said := []
	var code := OS.execute("python3", [ProjectSettings.globalize_path("res://tools/playtest_notes.py"), "--folder", ProjectSettings.globalize_path(FOLDER)] + arguments, said, true)
	return [code, "".join(said)]


func test_one_writes_a_note_with_the_keyboard_and_plays_on() -> void:
	var look := _open("--at landing --hour 22 --plot none")
	var player: Player = look.get_node(^"Player")
	await wait_physics_frames(3)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var mouse := Input.mouse_mode
	_press(PlaytestNotes.KEY)
	assert_true(look.notes.is_open())
	assert_true(get_tree().paused, "the game stands still")
	assert_eq(Input.mouse_mode, Input.MOUSE_MODE_VISIBLE)
	assert_string_contains(look.notes.get_words().get_hint_label().text, "In hobday.landing")
	var window: BvWindow = look.notes.get_window_control()
	# While it slides open, its top and its bottom are each rounded, and its height is a hair off. GUT's wait_seconds() would wait for ever: the game stands still.
	await get_tree().create_timer(UiMotion.WINDOW_OPEN_SEC + 0.1).timeout
	assert_eq(window.modulate.a, 1.0, "it is open")
	assert_almost_eq(window.size.y, window.get_combined_minimum_size().y, 0.5, "no higher than what is in it")
	_press(KEY_ENTER)
	assert_true(look.notes.is_open(), "Without words there is nothing to save.")
	_type("a wall is missing, h")
	_press(KEY_ENTER, true)
	_type("and it is dark")
	_press(KEY_ENTER)
	assert_false(look.notes.is_open())
	assert_false(get_tree().paused)
	assert_eq(Input.mouse_mode, mouse)
	assert_eq(_clock.hour, 22.0, "What one types is not for the game: H goes on to the next hour there.")
	assert_true(player.controls_enabled)
	var toasts := player.hud.toasts.get_toasts()
	assert_eq((toasts[0].get_node(^"Row/Text/Eyebrow") as Label).text, "Note saved")

	# In the file already, while the game still runs.
	var note: Dictionary = _notes()[0]
	assert_eq(note.words, "a wall is missing, h\nand it is dark")
	assert_eq(note.id, 1.0)
	assert_eq(note.at.room, "hobday.landing")
	assert_eq(note.scene, LOOK)
	assert_eq(note.clock.hour, 22.0)
	assert_eq(note.player.race, "human")
	assert_almost_eq(Vector3(note.player.position[0], note.player.position[1], note.player.position[2]), player.global_position, Vector3.ONE * 0.02)
	assert_has(note.graphics.settings, "gi")
	assert_eq(note.errors, [])
	assert_false(note.commit.is_empty())
	assert_eq(Image.load_from_file(FOLDER.path_join(note.picture)).get_size(), Vector2i(32, 18))


func test_the_command_of_a_note_leads_back_there() -> void:
	var look := _open("--house brindle --hour 9 --hour 19.6 --body dwarf")
	var player: Player = look.get_node(^"Player")
	player.global_position += Vector3(0.4, 0.0, -0.7)
	player.rotate_camera(Vector2(300, 90))
	player.zoom(-1.0)
	await _wait_till_still(player)
	_press(KEY_H)
	_write("crooked")
	var at := player.global_position
	var view := [player.camera_yaw, player.camera_pitch, player.get_zoom()]
	var facing := player.get_facing()
	var eye := get_viewport().get_camera_3d().global_position
	var back: String = _notes()[0].back
	assert_true(back.begins_with("godot --path . scenes/debug/house_look.tscn -- --house brindle "), back)
	look.free()

	_clock.hour = 3.0
	var again := _open(back.get_slice(" -- ", 1))
	var there: Player = again.get_node(^"Player")
	await _wait_till_still(there)
	assert_almost_eq(there.global_position, at, Vector3.ONE * 0.02)
	assert_almost_eq(there.camera_yaw, view[0], 0.002)
	assert_almost_eq(there.camera_pitch, view[1], 0.002)
	assert_almost_eq(there.get_zoom(), view[2], 0.01)
	assert_almost_eq(there.get_facing(), facing, Vector3.ONE * 0.02)
	assert_almost_eq(get_viewport().get_camera_3d().global_position, eye, Vector3.ONE * 0.05)
	assert_eq(_clock.hour, 19.6)
	assert_eq(there.appearance.race, "dwarf")


func test_esc_throws_it_away_and_gives_the_focus_back() -> void:
	var look := _open("--plot none")
	var field := LineEdit.new()
	add_child_autofree(field)
	field.edit()
	_press(PlaytestNotes.KEY)
	_type("never mind")
	_press(KEY_ESCAPE)
	assert_false(look.notes.is_open())
	assert_false(get_tree().paused)
	assert_false(FileAccess.file_exists(FOLDER.path_join(PlaytestNotes.FILE)))
	assert_false((look.get_node(^"SettingsScreen") as SettingsScreen).is_open(), "Esc was for the note alone.")
	_type("x")
	assert_eq(field.text, "x", "and one types on where one was")
	_press(PlaytestNotes.KEY)
	assert_eq(look.notes.get_words().value, "", "the next one is empty")


func test_the_words_are_kept_without_a_picture() -> void:
	var look := _open("--plot none")
	look.notes.picture_taker = func() -> Image: return null
	push_error("Can't create buffer of size: 864 (VkResult error -2).")
	_write("half of the house is gone")
	assert_push_error("VkResult")
	var note: Dictionary = _notes()[0]
	assert_eq(note.words, "half of the house is gone")
	assert_eq(note.picture, "")
	assert_true(note.card_was_full)
	assert_eq(note.errors.size(), 1)
	_write("and now")
	assert_eq(_notes()[1].errors, [], "only those since the note before")


func test_what_cannot_be_written_stays_in_the_window() -> void:
	var look := _open("--plot none")
	FileAccess.open(FOLDER, FileAccess.WRITE).store_string("no folder")
	_write("a gap")
	assert_true(look.notes.is_open())
	assert_eq(look.notes.get_words().value, "a gap")
	assert_string_contains(look.notes.get_window_control().get_footer_note().text, "could not be saved")
	DirAccess.remove_absolute(FOLDER)
	_press(KEY_ENTER)
	assert_false(look.notes.is_open())
	assert_eq(_notes()[0].words, "a gap")


func test_a_damaged_file_is_put_aside() -> void:
	var look := _open("--plot none")
	DirAccess.make_dir_recursive_absolute(FOLDER)
	FileAccess.open(FOLDER.path_join(PlaytestNotes.FILE), FileAccess.WRITE).store_string("[1, 2")
	FileAccess.open(FOLDER.path_join("4.jpg"), FileAccess.WRITE).store_string("the picture of a note in it")
	_write("a gap")
	assert_eq(_notes().map(func(note: Dictionary) -> int: return int(note.id)), [5], "with a number that no picture has")
	assert_eq(FileAccess.get_file_as_string(FOLDER.path_join("4.jpg")), "the picture of a note in it")
	var aside := Array(DirAccess.get_files_at(FOLDER)).filter(func(file: String) -> bool: return file.begins_with("unreadable"))
	assert_eq(FileAccess.get_file_as_string(FOLDER.path_join(aside[0])), "[1, 2")


func test_the_tool_lists_the_notes_and_removes_the_named_ones() -> void:
	if OS.execute("sh", ["-c", "command -v python3"]) != 0:
		pending("python3 is not available")
		return
	assert_string_contains(_tool([])[1], "0 open")
	_open("--at landing --plot none")
	for words: String in ["grey clumps", "no wall", "too dark"]:
		_write(words)
	var listed := _tool([])
	assert_eq(listed[0], 0, listed[1])
	for part: String in ["3 open", "grey clumps", "no wall", "too dark", "hobday.landing", ProjectSettings.globalize_path(FOLDER.path_join("2.jpg")), "godot --path . scenes/debug/house_look.tscn -- "]:
		assert_string_contains(listed[1], part)
	assert_eq(JSON.parse_string(_tool(["--show", "2"])[1]).words, "no wall")

	assert_eq(_tool(["--done", "2", "9"])[0], 1, "there is no 9")
	assert_eq(_notes().size(), 3, "so nothing is removed")
	assert_eq(_tool(["--done", "1", "3"])[0], 0)
	assert_eq(_notes().map(func(note: Dictionary) -> String: return note.words), ["no wall"])
	assert_eq(DirAccess.get_files_at(FOLDER), PackedStringArray(["2.jpg", "notes.json"]))
	_write("one more")
	assert_eq(_notes().map(func(note: Dictionary) -> int: return int(note.id)), [2, 4], "a number is not used twice")
	assert_eq(_notes()[0].picture, "2.jpg")


func test_the_tool_looks_where_the_game_keeps_them() -> void:
	if OS.execute("sh", ["-c", "command -v python3"]) != 0:
		pending("python3 is not available")
		return
	var said := []
	OS.execute("python3", [ProjectSettings.globalize_path("res://tools/playtest_notes.py")], said, true)
	assert_string_contains("".join(said), ProjectSettings.globalize_path(PlaytestNotes.FOLDER))


func test_a_released_game_has_none() -> void:
	var scene: Node = autofree(Node.new())
	assert_null(PlaytestNotes.add_to(scene, false))
	assert_eq(scene.get_child_count(), 0)


func test_the_key_is_not_in_use() -> void:
	for action in InputMap.get_actions():
		if action.begins_with("ui_") or action.begins_with("spatial_editor"):
			continue
		for event in InputMap.action_get_events(action):
			if event is InputEventKey:
				assert_ne(event.physical_keycode, PlaytestNotes.KEY, action)
	var walk: GDScript = load("res://scripts/debug/world_walk.gd")
	assert_does_not_have(walk.KEYS.values(), PlaytestNotes.KEY)
	assert_does_not_have(Continent.SKY_KEYS.values(), PlaytestNotes.KEY)
