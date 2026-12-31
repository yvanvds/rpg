class_name PlaytestNotes
extends CanvasLayer
## Writes down what is wrong while one plays (#534; docs/design/playtest-notes.md): a key takes a picture, stops the game and opens a small window for the words, and the note gets the place, the hour and all
## else that is lost when one tells it afterwards, with the command that leads back there. tools/playtest_notes.py lists the notes and removes those that are dealt with.
##
## A scene that one plays in has one, only in a debug build: a player of a released game has no such key.
##
##     notes = PlaytestNotes.add_to(self)    # as early as it can, for it listens to the engine's errors; null in a release
##     notes.begin(player)                   # when one can play
##
## The scene tells about itself:
##
##     note_place(at: Vector3, whole: bool) -> Dictionary    # the house, the room and with whole the plot, the cave… that at is in
##     note_is_ground(at: Vector3) -> bool                   # whether at is in the ground, where no eye goes through
##     note_facts() -> Dictionary                            # its hour, its weather, what is near
##     note_command() -> Array[String]                       # its arguments that put one back here
##
## A note is in the file before its window closes, so it is there whatever the game does next.

const EngineErrors := preload("res://tools/worldgen/engine_errors.gd")
const ExactView := preload("res://scripts/debug/exact_view.gd")
const ACTION := &"playtest_note"
const KEY := KEY_F2
const FOLDER := "user://playtest_notes"
const FILE := "notes.json"
const PICTURE := "%d.jpg"
const QUALITY := 0.9
## The HUD's toasts are above it, and only the loading cover and what is wrong with the world too.
const LAYER := 15
const WORDS_SIZE := Vector2(460, 120)
## Metres that one looks for what is in the middle of the view, in steps of so many.
const FAR := 300.0
const STEP := 0.5
## The frames whose times count.
const FRAMES := 60
## The words that the toast repeats.
const REPEATS := 48

## Where the notes are. Tests have their own.
var folder := FOLDER
## The picture of what is on the screen, an [Image] or null. Tests, which have no screen, replace it.
var picture_taker := _take_picture

var _scene: Node
var _player: Player
var _errors: EngineErrors
var _commit := ""
var _window: BvWindow
var _words: BvField
## The note that is being written, but for its words, and its picture.
var _draft := {}
var _picture: Image
var _was_paused := false
var _mouse_mode := Input.MOUSE_MODE_VISIBLE
var _focused: Control
var _was_edited := false
## Milliseconds of the last frames, and when the last one was.
var _frames := PackedFloat32Array()
var _last_frame := 0
## Asks the driver how full the card is, which takes a moment; or -1.
var _asking := -1
var _card_memory := {}


## Gives [param scene] its notes, or null when this isn't a debug build.
static func add_to(scene: Node, is_debug := OS.is_debug_build()) -> PlaytestNotes:
	if not is_debug:
		return null
	var notes := PlaytestNotes.new()
	notes.name = "PlaytestNotes"
	notes._scene = scene
	scene.add_child(notes)
	return notes


func _init() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_errors = EngineErrors.listen()
	_commit = _find_commit()
	if not InputMap.has_action(ACTION):
		var key := InputEventKey.new()
		key.physical_keycode = KEY
		InputMap.add_action(ACTION)
		InputMap.action_add_event(ACTION, key)
	_build_window()


func _exit_tree() -> void:
	OS.remove_logger(_errors)
	_wait_for_card()
	if is_open():
		get_tree().paused = _was_paused
	if InputMap.has_action(ACTION):
		InputMap.erase_action(ACTION)


## From now on the key works, for who plays [param player].
func begin(player: Player) -> void:
	_player = player


func is_open() -> bool:
	return _window != null and _window.is_open()


func get_window_control() -> BvWindow:
	return _window


func get_words() -> BvField:
	return _words


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _last_frame > 0 and not is_open():
		_frames.append((now - _last_frame) / 1000.0)
		if _frames.size() > FRAMES:
			_frames.remove_at(0)
	_last_frame = now


## Before the windows of the game: something can be wrong with one of those too.
func _input(event: InputEvent) -> void:
	if event.is_action_pressed(ACTION) and open():
		get_viewport().set_input_as_handled()


## Takes the picture, stops the game and asks what is wrong. Returns whether it did.
func open() -> bool:
	if is_open() or not is_instance_valid(_player):
		return false
	_picture = picture_taker.call()
	_draft = _describe()
	_ask_card()
	_was_paused = get_tree().paused
	get_tree().paused = true
	_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_focused = get_viewport().gui_get_focus_owner()
	_was_edited = _focused is LineEdit and (_focused as LineEdit).is_editing()
	# The last of the scene hears a key first: Esc is this window's then, and not that of one below it.
	get_parent().move_child(self, -1)
	_words.value = ""
	_words.get_hint_label().text = _say_where()
	_words.get_hint_label().show()
	_window.set_footer_note("Enter saves, Esc throws it away")
	_window.open()
	return true


## Writes the note down, and closes the window. Without words nothing happens, and what can't be written stays in the window.
func save() -> void:
	var words: String = _words.value.strip_edges()
	if words.is_empty():
		return
	_wait_for_card()
	var all := read_all()
	var id: int = all.next
	var note := {"id": id, "words": words}
	note.merge(_draft)
	note.graphics.card_memory_mb = _card_memory
	note.errors = _errors.heard()
	note.card_was_full = _errors.was_card_full()
	note.picture = PICTURE % id if _picture != null else ""
	if _picture == null:
		note.picture_problem = "the screen could not be read"
	all.next = id + 1
	all.notes.append(note)
	# The words first: the picture is what can go wrong when the card is full.
	var error := _write(all)
	if error != OK:
		_window.set_footer_note("It could not be saved: %s" % error_string(error))
		return
	if _picture != null:
		error = _picture.save_jpg(folder.path_join(note.picture), QUALITY)
		if error != OK:
			note.picture = ""
			note.picture_problem = error_string(error)
			_write(all)
	_errors.forget()
	_window.close()
	var is_whole: bool = note.picture != ""
	_player.show_message("Note saved" if is_whole else "Note saved without its picture", "Note %d" % id, words.left(REPEATS).replace("\n", " "), &"" if is_whole else BvToasts.KIND_WARNING)


## All notes that are open, as {"next": the id of the next one, "notes": [...]}. A file that can't be read is put aside, never written over.
func read_all() -> Dictionary:
	var path := folder.path_join(FILE)
	var all := {"next": 1, "notes": []}
	if FileAccess.file_exists(path):
		# Not parse_string(): that gives an error of the engine, which would be in the note.
		var json := JSON.new()
		var found: Variant = json.data if json.parse(FileAccess.get_file_as_string(path)) == OK else null
		if found is Dictionary and found.get("notes") is Array:
			all.notes = _whole_numbers(found.notes)
			all.next = int(found.get("next", 1))
		else:
			DirAccess.rename_absolute(path, folder.path_join("unreadable-%d.json" % Time.get_unix_time_from_system()))
	# Never the number of a picture that is there.
	for file in DirAccess.get_files_at(folder) if DirAccess.dir_exists_absolute(folder) else PackedStringArray():
		if file.get_extension() == PICTURE.get_extension():
			all.next = maxi(all.next, file.get_basename().to_int() + 1)
	return all


## The file is the old one or the new one, never half of it.
func _write(all: Dictionary) -> Error:
	var error := DirAccess.make_dir_recursive_absolute(folder)
	if error != OK:
		return error
	var path := folder.path_join(FILE)
	var file := FileAccess.open(path + ".new", FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var is_written := file.store_string(JSON.stringify(all, "  ", false) + "\n")
	file.close()
	return DirAccess.rename_absolute(path + ".new", path) if is_written else ERR_FILE_CANT_WRITE


## JSON knows only one kind of number, and 7 would come back as 7.0.
static func _whole_numbers(data: Variant) -> Variant:
	if data is float and data == roundf(data) and absf(data) < 1e15:
		return int(data)
	if data is Array:
		return data.map(_whole_numbers)
	if data is Dictionary:
		var found := {}
		for key: Variant in data:
			found[key] = _whole_numbers(data[key])
		return found
	return data


## The last frame that was drawn: what one saw as one pressed the key.
func _take_picture() -> Image:
	if DisplayServer.get_name() == "headless":
		return null
	var picture := get_viewport().get_texture().get_image()
	if picture == null or picture.is_empty():
		return null
	picture.convert(Image.FORMAT_RGB8)
	return picture


## All that a note says but its words.
func _describe() -> Dictionary:
	var camera := get_viewport().get_camera_3d()
	var view := ExactView.of(_player)
	var note := {
		"time": Time.get_datetime_string_from_system(false, true),
		"back": _command(),
		"at": _scene.note_place(_player.global_position, true),
		"looks_at": _find_looked_at(camera) if camera != null else {},
		"scene": _scene.scene_file_path,
		"arguments": Array(OS.get_cmdline_user_args()),
		"commit": _commit,
		"player": {
			"position": _numbers(_player.global_position),
			"faces": view["--facing"].to_float(),
			"race": _player.appearance.race if _player.appearance != null else CharacterRaces.DEFAULT_RACE,
			"appearance": _player.appearance_state(),
			"wears": _player.equipment.to_dict().slots,
			"lantern_lit": _player.lantern_lit,
		},
		"camera": {
			"position": _numbers(camera.global_position) if camera != null else [],
			"looks": view["--look"].to_float(),
			"pitch": view["--pitch"].to_float(),
			"zoom": view["--zoom"].to_float(),
		},
	}
	note.merge(_scene.note_facts())
	note.graphics = _describe_graphics()
	return note


func _describe_graphics() -> Dictionary:
	var sum := 0.0
	var worst := 0.0
	for frame in _frames:
		sum += frame
		worst = maxf(worst, frame)
	var settings := get_node_or_null(^"/root/GameSettings")
	return {
		"card": RenderingServer.get_video_adapter_name(),
		"window": [get_window().size.x, get_window().size.y],
		"frame_ms": snappedf(sum / maxi(_frames.size(), 1), 0.1),
		"worst_frame_ms": snappedf(worst, 0.1),
		"game_memory_mb": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576,
		"preset": settings.current_preset() if settings != null else "",
		"settings": settings.get_values() if settings != null else {},
	}


static func _numbers(at: Vector3) -> Array:
	return [snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01)]


## What leads back here, to paste in a terminal in the project's folder.
func _command() -> String:
	var words: Array[String] = ["godot", "--path", ".", _scene.scene_file_path.trim_prefix("res://"), "--"]
	words.append_array(_scene.note_command())
	var plain := RegEx.create_from_string("^[\\w@%+=:,./-]+$")
	return " ".join(words.map(func(word: String) -> String: return word if plain.search(word) != null else "'%s'" % word.replace("'", "'\\''")))


## What is in the middle of the view: how far away, what the scene knows of that place, and the solid thing there. From farther than a ray finds something solid, for houses and the ground are not solid there.
func _find_looked_at(camera: Camera3D) -> Dictionary:
	var middle := get_viewport().get_visible_rect().get_center()
	var eye := camera.project_ray_origin(middle)
	var way := camera.project_ray_normal(middle)
	var ray := PhysicsRayQueryParameters3D.create(eye, eye + way * FAR, 0xFFFFFFFF, [_player.get_rid()])
	var hit := camera.get_world_3d().direct_space_state.intersect_ray(ray)
	var reach := eye.distance_to(hit.position) if not hit.is_empty() else FAR
	var own: String = _scene.note_place(_player.global_position, false).get("house", "")
	var is_something := not hit.is_empty()
	var metres := STEP
	while metres < reach:
		var there := eye + way * metres
		if _scene.note_is_ground(there) or _scene.note_place(there, false).get("house", own) != own:
			is_something = true
			reach = metres + 0.01
			hit = {}
			break
		metres += STEP
	if not is_something:
		return {}
	var at := eye + way * (reach - 0.01)
	var found := {"position": _numbers(at), "metres": snappedf(_player.global_position.distance_to(at), 0.1)}
	found.merge(_scene.note_place(at, true))
	if not hit.is_empty() and hit.collider is Node:
		found.solid = str(_scene.get_path_to(hit.collider))
	return found


## For who writes: "In hobday.kitchen, looking at the house brindle".
func _say_where() -> String:
	const HOW := {"room": "In %s", "cave": "In %s", "house": "By the house %s", "plot": "On the plot %s"}
	const WHAT := {"room": "%s", "cave": "%s", "house": "the house %s", "plot": "the plot %s"}
	var at := _name_of(_draft.at, HOW)
	var looks := _name_of(_draft.looks_at, WHAT)
	var place: Array = _draft.player.position
	return (at if not at.is_empty() else "At %.0f, %.0f" % [place[0], place[2]]) + (", looking at %s" % looks if not looks.is_empty() and looks != _name_of(_draft.at, WHAT) else "")


static func _name_of(place: Dictionary, words: Dictionary) -> String:
	for what: String in words:
		if place.has(what):
			return words[what] % place[what]
	return ""


## The commit that the game was started from, with "-dirty" when something was changed since; "" without git.
static func _find_commit() -> String:
	var said := []
	if OS.execute("git", ["-C", ProjectSettings.globalize_path("res://"), "describe", "--always", "--dirty", "--exclude=*"], said) != 0:
		return ""
	return "".join(said).strip_edges()


## The game knows only what it uses of the card itself, and another program can have filled it.
func _ask_card() -> void:
	_card_memory = {}
	if RenderingServer.get_video_adapter_vendor() == "NVIDIA":
		_asking = WorkerThreadPool.add_task(func() -> void:
			var said := []
			if OS.execute("nvidia-smi", ["--query-gpu=memory.used,memory.total", "--format=csv,noheader,nounits"], said) == 0:
				var numbers := "".join(said).get_slice("\n", 0).split_floats(",")
				if numbers.size() == 2:
					_card_memory = {"used": int(numbers[0]), "all": int(numbers[1])})


func _wait_for_card() -> void:
	if _asking >= 0:
		WorkerThreadPool.wait_for_task_completion(_asking)
		_asking = -1


func _build_window() -> void:
	_window = BvWindow.create("What Is Wrong", true)
	_window.name = "Window"
	_words = BvField.create_area("Note", "A wall is missing at the back of this house", WORDS_SIZE.y, " ")
	_words.custom_minimum_size.x = WORDS_SIZE.x
	_words.control.gui_input.connect(_on_words_input)
	# One line: what wraps makes the window too high before it has its width.
	_words.get_hint_label().autowrap_mode = TextServer.AUTOWRAP_OFF
	_words.get_hint_label().text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_window.body.add_child(_words)
	_window.set_actions("Save", "Throw away")
	_window.primary_pressed.connect(save)
	_window.safe_pressed.connect(_window.close)
	_window.closed.connect(_go_on)
	_window.hide()
	add_child(_window)


## Enter saves; with Shift it begins a new line.
func _on_words_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or not key.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		return
	_words.control.accept_event()
	if key.shift_pressed:
		(_words.control as TextEdit).insert_text_at_caret("\n")
	elif not key.echo:
		save()


## The game goes on as it was.
func _go_on() -> void:
	_picture = null
	_wait_for_card()
	get_tree().paused = _was_paused
	Input.mouse_mode = _mouse_mode
	if is_instance_valid(_focused) and _focused.is_visible_in_tree():
		_focused.grab_focus()
		if _was_edited:
			(_focused as LineEdit).edit()
	_focused = null
