extends Node
## The `SaveSystem` autoload: saves and loads the game as plain JSON files
## under user:// (docs/design/saves.md).
##
## A save slot is a folder, [code]user://saves/<slot>/[/code]:
## - [code]meta.json[/code]: the save version, when the slot was started and
##   last saved, and the play time;
## - [code]world.json[/code]: one key per registered section (the clock, the
##   player, the NPCs' positions and goals; later inventory and quests);
## - one folder per registered directory, one file per entry in it
##   (e.g. [code]npc_memory/<npc id>.json[/code]).
## Every file is pretty-printed, so it can be read and edited by hand.
##
## The save system does not know the game's systems: each one registers how
## it is saved and loaded.
## [codeblock]
## SaveSystem.register_section("clock", clock.save_state, clock.load_state)
## SaveSystem.register_directory("npc_memory", save_memories, load_memories)
## [/codeblock]
## A section's save callable returns a Dictionary, and its load callable
## takes that Dictionary back. A directory's save callable returns
## [code]{entry id: Dictionary}[/code] (each written as
## [code]<directory>/<entry id>.json[/code]), and its load callable takes the
## same back (only the entries in the save). A system that registers after a
## save was loaded (the world is built after Continue) gets its data at
## once.
##
## What a save holds for a system that isn't there (the village's NPCs and
## quests, on the continent) goes into the next save as it was; so does an entry
## of a directory that the system there now doesn't have (their memories, beside
## that of the burning bush).
##
## [b]Atomic saves.[/b] A save is written whole into
## [code]<slot>.tmp/[/code], then swapped in: the old slot is renamed to
## [code]<slot>.old/[/code], the new one renamed into place, and the old
## one deleted. A crash before the swap leaves the old save as it was; a
## crash halfway through it is undone the next time the slot is used.
##
## [b]Sessions.[/b] Saving only happens in a game session, started from the
## main menu (Continue or New game). In a session the game is saved on quit
## (closing the window) and with the save_game action (F5). Tests and scenes
## run on their own are not sessions, so they never touch the player's save.

## Emitted after a slot was written.
signal saved(slot: String)
## Emitted after a slot was loaded and handed to the registered systems.
signal loaded(slot: String)

## The format of the files. Bump it when the layout changes, and add a
## migration from the old version to [member migrations].
const SAVE_VERSION := 1
const DEFAULT_ROOT := "user://saves"
const DEFAULT_SLOT := "main"
const META_FILE := "meta.json"
const WORLD_FILE := "world.json"
const TMP_SUFFIX := ".tmp"
const OLD_SUFFIX := ".old"

## Where a save stops, to test what a crash would leave behind.
enum CrashPoint {
	## Save normally.
	NONE,
	## After the new save is written to <slot>.tmp, before any rename.
	BEFORE_RENAME,
	## After the old slot is renamed to <slot>.old, before the new one is
	## renamed into place.
	AFTER_BACKUP,
}

## The folder slots live in. Tests point this somewhere else.
var root_dir := DEFAULT_ROOT
## The slot Continue loads and saves go to.
var slot := DEFAULT_SLOT
## True in a game session (see the class description).
var session_active := false
## Seconds played in this game, over every session; saved in meta.json.
var play_time_sec := 0.0
## When this game was started (UTC, ISO 8601); saved in meta.json.
var created := ""
## Migrations from older save versions: [code]{from version: func(data: Dictionary) -> Dictionary}[/code],
## each taking the slot's data (see [method read_slot]) at that version and
## returning it at the next one.
var migrations := {}
## Called to quit after the save on quit; the scene tree's quit() when not
## valid. Tests replace it.
var quit_callback := Callable()
## Test only: makes the next saves stop at this point, as a crash would.
var crash_point := CrashPoint.NONE

## name -> {"save": Callable, "load": Callable}
var _sections := {}
var _directories := {}
## The last loaded slot's data ({} for a new game), handed to systems that
## register later.
var _loaded := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().set_auto_accept_quit(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_game()


func _process(delta: float) -> void:
	if session_active and not get_tree().paused:
		play_time_sec += delta


## Registers a section of world.json. See the class description.
func register_section(section: String, save_fn: Callable, load_fn: Callable) -> void:
	_sections[section] = {"save": save_fn, "load": load_fn}
	var world: Dictionary = _loaded.get("world", {})
	if world.get(section) is Dictionary:
		load_fn.call(world[section])


## Registers a directory of the slot. See the class description.
func register_directory(directory: String, save_fn: Callable, load_fn: Callable) -> void:
	assert(directory.is_valid_filename(), "bad save directory name \"%s\"" % directory)
	_directories[directory] = {"save": save_fn, "load": load_fn}
	var dirs: Dictionary = _loaded.get("directories", {})
	if dirs.has(directory):
		load_fn.call(dirs[directory])


func unregister_section(section: String) -> void:
	_sections.erase(section)


func unregister_directory(directory: String) -> void:
	_directories.erase(directory)


## Starts a game session: saves are allowed, and the game is saved on quit.
func begin_session() -> void:
	session_active = true


func end_session() -> void:
	session_active = false


## Forgets the loaded save, for a fresh game: systems registering from now
## on start from scratch, or from [param start]
## ([code]{section: Dictionary}[/code], as world.json holds them: the
## character creator's player and appearance). The slot on disk is
## overwritten by the next save.
func new_game(start := {}) -> void:
	_loaded = {} if start.is_empty() else {"world": start.duplicate(true), "directories": {}}
	play_time_sec = 0.0
	created = _now()


## Saves the game (if in a session) and quits. What closing the window does.
func quit_game() -> void:
	if session_active:
		save_game()
	if quit_callback.is_valid():
		quit_callback.call()
	else:
		get_tree().quit()


## The folder of [param the_slot].
func slot_path(the_slot := "") -> String:
	return root_dir.path_join(the_slot if the_slot != "" else slot)


## Whether [param the_slot] (the current slot by default) holds a save.
func has_save(the_slot := "") -> bool:
	var path := slot_path(the_slot)
	_recover(path)
	return FileAccess.file_exists(path.path_join(META_FILE))


## meta.json of [param the_slot], or {} when there is no save.
func read_meta(the_slot := "") -> Dictionary:
	var path := slot_path(the_slot)
	_recover(path)
	var meta: Variant = _read_json(path.path_join(META_FILE))
	return meta if meta is Dictionary else {}


## Saves every registered system to the current slot. Returns OK, or the
## error (the previous save is then left as it was).
func save_game() -> Error:
	return write_slot(collect())


## The data a save would write now, with what was loaded for systems that are not registered:
## [code]{"meta": {...}, "world": {section: {...}}, "directories": {name: {id: {...}}}}[/code].
func collect() -> Dictionary:
	if created == "":
		created = _now()
	var world: Dictionary = _loaded.get("world", {}).duplicate(true)
	for section in _sections:
		var fn: Callable = _sections[section].save
		if fn.is_valid():
			world[section] = fn.call()
	var dirs: Dictionary = _loaded.get("directories", {}).duplicate(true)
	for directory in _directories:
		var fn: Callable = _directories[directory].save
		if fn.is_valid():
			dirs[directory] = dirs.get(directory, {}).merged(fn.call(), true)
	return {
		"meta": {
			"save_version": SAVE_VERSION,
			"created": created,
			"saved": _now(),
			"play_time_sec": snappedf(play_time_sec, 0.1),
		},
		"world": world,
		"directories": dirs,
	}


## Writes [param data] (as [method collect] returns it) to [param the_slot],
## atomically. Returns OK or the error.
func write_slot(data: Dictionary, the_slot := "") -> Error:
	var final_path := slot_path(the_slot)
	var tmp_path := final_path + TMP_SUFFIX
	var old_path := final_path + OLD_SUFFIX
	var err := DirAccess.make_dir_recursive_absolute(root_dir)
	if err != OK:
		return _fail("cannot create %s" % root_dir, err)
	_recover(final_path)
	_remove_tree(tmp_path)

	err = DirAccess.make_dir_recursive_absolute(tmp_path)
	if err == OK:
		err = _write_json(tmp_path.path_join(META_FILE), data.get("meta", {}))
	if err == OK:
		err = _write_json(tmp_path.path_join(WORLD_FILE), data.get("world", {}))
	var dirs: Dictionary = data.get("directories", {})
	for directory in dirs:
		if err != OK:
			break
		err = DirAccess.make_dir_recursive_absolute(tmp_path.path_join(directory))
		for id in dirs[directory]:
			if err != OK:
				break
			if not str(id).is_valid_filename():
				push_error("SaveSystem: skipped %s entry \"%s\": not a valid file name" % [directory, id])
				continue
			err = _write_json(tmp_path.path_join(directory).path_join("%s.json" % id), dirs[directory][id])
	if err != OK:
		_remove_tree(tmp_path)
		return _fail("cannot write %s" % tmp_path, err)
	if crash_point == CrashPoint.BEFORE_RENAME:
		return ERR_UNAVAILABLE

	_remove_tree(old_path)
	if DirAccess.dir_exists_absolute(final_path):
		err = DirAccess.rename_absolute(final_path, old_path)
		if err != OK:
			return _fail("cannot move %s aside" % final_path, err)
	if crash_point == CrashPoint.AFTER_BACKUP:
		return ERR_UNAVAILABLE
	err = DirAccess.rename_absolute(tmp_path, final_path)
	if err != OK:
		_recover(final_path)
		return _fail("cannot move %s into place" % tmp_path, err)
	_remove_tree(old_path)
	saved.emit(the_slot if the_slot != "" else slot)
	return OK


## Loads [param the_slot] (the current slot by default) and hands it to
## every registered system; systems that register later get their part
## when they do. Returns OK, or the error (nothing is loaded then).
func load_game(the_slot := "") -> Error:
	var data := read_slot(the_slot)
	if data.is_empty():
		return ERR_FILE_NOT_FOUND
	var version := int(data.meta.get("save_version", 0))
	if version > SAVE_VERSION:
		return _fail("%s is from a newer version of the game (save version %d, this game reads up to %d)"
				% [slot_path(the_slot), version, SAVE_VERSION], ERR_INVALID_DATA)
	data = migrate(data)
	if data.is_empty():
		return _fail("cannot migrate %s" % slot_path(the_slot), ERR_INVALID_DATA)
	_loaded = data
	play_time_sec = float(data.meta.get("play_time_sec", 0.0))
	created = str(data.meta.get("created", ""))
	for section in _sections:
		if data.world.get(section) is Dictionary and _sections[section].load.is_valid():
			_sections[section].load.call(data.world[section])
	for directory in _directories:
		if data.directories.has(directory) and _directories[directory].load.is_valid():
			_directories[directory].load.call(data.directories[directory])
	loaded.emit(the_slot if the_slot != "" else slot)
	return OK


## Reads a slot from disk, without loading it:
## [code]{"meta": {...}, "world": {...}, "directories": {name: {id: {...}}}}[/code],
## or {} when there is no (readable) save.
func read_slot(the_slot := "") -> Dictionary:
	var path := slot_path(the_slot)
	_recover(path)
	var meta: Variant = _read_json(path.path_join(META_FILE))
	if not meta is Dictionary:
		return {}
	var world: Variant = _read_json(path.path_join(WORLD_FILE))
	var dirs := {}
	for directory in DirAccess.get_directories_at(path):
		var entries := {}
		for file in DirAccess.get_files_at(path.path_join(directory)):
			if file.get_extension() == "json":
				var entry: Variant = _read_json(path.path_join(directory).path_join(file))
				if entry is Dictionary:
					entries[file.get_basename()] = entry
		dirs[directory] = entries
	return {"meta": meta, "world": world if world is Dictionary else {}, "directories": dirs}


## Brings [param data] (from [method read_slot]) up to [constant SAVE_VERSION]
## through [member migrations]. Returns {} when a step is missing.
func migrate(data: Dictionary) -> Dictionary:
	var version := int(data.meta.get("save_version", 0))
	while version < SAVE_VERSION:
		if not migrations.has(version):
			push_error("SaveSystem: no migration from save version %d" % version)
			return {}
		data = migrations[version].call(data)
		version += 1
		data.meta.save_version = version
	return data


## Deletes [param the_slot] from disk.
func delete_slot(the_slot := "") -> void:
	var path := slot_path(the_slot)
	for p in [path, path + TMP_SUFFIX, path + OLD_SUFFIX]:
		_remove_tree(p)


## Puts a slot back after a crash in the middle of a save's renames: the
## slot is gone but its backup (<slot>.old) is there.
func _recover(path: String) -> void:
	var old_path := path + OLD_SUFFIX
	if not DirAccess.dir_exists_absolute(path) and DirAccess.dir_exists_absolute(old_path):
		DirAccess.rename_absolute(old_path, path)


func _write_json(path: String, value: Variant) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	# Full precision, so floats (the clock, positions) come back exactly.
	file.store_string(JSON.stringify(value, "\t", false, true) + "\n")
	var err := file.get_error()
	file.close()
	return OK if err == OK or err == ERR_FILE_EOF else err


static func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		push_error("SaveSystem: %s line %d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return null
	return json.data


## Deletes a folder and everything in it, if it exists.
static func _remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for dir in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(dir))
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)


func _fail(what: String, err: Error) -> Error:
	push_error("SaveSystem: %s (%s)" % [what, error_string(err)])
	return err


static func _now() -> String:
	return Time.get_datetime_string_from_system(true) + "Z"
