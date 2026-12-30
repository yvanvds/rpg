extends GutTest
## Tests for the SaveSystem (scripts/save/save_system.gd) on its own, with
## a fresh instance writing under a test-only folder (never the player's
## user://saves): the slot layout, readable JSON, registered sections and
## directories, atomic saves and crash recovery, versions and migrations,
## and saving on quit only in a session.

const SaveSystemScript := preload("res://scripts/save/save_system.gd")
const TEST_ROOT := "user://test_saves/save_system"

var _saves: Node
## What the registered test systems hold.
var _clock := {}
var _memories := {}


func before_each() -> void:
	_saves = SaveSystemScript.new()
	add_child_autofree(_saves)
	_saves.root_dir = TEST_ROOT
	_saves.delete_slot()
	_clock = {"day": 2, "hour": 13.123456789012345}
	_memories = {"ada": {"facts": [{"fact": "Likes tea."}]}, "bo": {"facts": []}}
	_saves.register_section("clock", func() -> Dictionary: return _clock.duplicate(true),
			func(data: Dictionary) -> void: _clock = data)
	_saves.register_directory("npc_memory", func() -> Dictionary: return _memories.duplicate(true),
			func(data: Dictionary) -> void: _memories = data)


func after_each() -> void:
	_saves.delete_slot()


func _slot() -> String:
	return _saves.slot_path()


func test_a_save_has_the_documented_layout() -> void:
	assert_false(_saves.has_save())
	assert_eq(_saves.save_game(), OK)
	assert_true(_saves.has_save())
	assert_eq(_slot(), TEST_ROOT + "/main")
	assert_eq(Array(DirAccess.get_files_at(_slot())), ["meta.json", "world.json"])
	assert_eq(Array(DirAccess.get_directories_at(_slot())), ["npc_memory"])
	assert_eq(Array(DirAccess.get_files_at(_slot() + "/npc_memory")), ["ada.json", "bo.json"])
	assert_false(DirAccess.dir_exists_absolute(_slot() + ".tmp"), "no temp copy is left")
	assert_false(DirAccess.dir_exists_absolute(_slot() + ".old"), "no backup is left")


func test_the_files_are_readable_pretty_printed_json() -> void:
	_saves.play_time_sec = 125.04
	_saves.save_game()
	var meta_text := FileAccess.get_file_as_string(_slot() + "/meta.json")
	assert_string_contains(meta_text, "\n\t\"save_version\": 1,\n", "one key per line, indented")
	var meta: Dictionary = JSON.parse_string(meta_text)
	assert_eq(meta.save_version, 1.0)
	assert_eq(meta.play_time_sec, 125.0)
	assert_true(str(meta.created).ends_with("Z") and str(meta.saved).ends_with("Z"), "UTC timestamps")
	var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_slot() + "/world.json"))
	assert_eq(world, {"clock": {"day": 2.0, "hour": 13.123456789012345}}, "floats are saved exactly")
	var ada: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_slot() + "/npc_memory/ada.json"))
	assert_eq(ada, {"facts": [{"fact": "Likes tea."}]})


func test_save_then_load_round_trips_sections_and_directories() -> void:
	_saves.save_game()
	var saved_clock := _clock.duplicate(true)
	var saved_memories := _memories.duplicate(true)
	_clock = {}
	_memories = {}
	assert_eq(_saves.load_game(), OK)
	assert_eq(_clock.hour, saved_clock.hour)
	assert_eq(int(_clock.day), 2)
	assert_eq(_memories, saved_memories)


func test_a_system_registering_after_the_load_gets_its_data() -> void:
	_saves.save_game()
	_saves.unregister_section("clock")
	_clock = {}
	_saves.load_game()
	assert_eq(_clock, {}, "not registered: not loaded")
	var got := {}
	_saves.register_section("clock", func() -> Dictionary: return {}, func(data: Dictionary) -> void: got.merge(data))
	assert_eq(got.hour, 13.123456789012345, "given on registering")

	_saves.new_game()
	var fresh := {}
	_saves.register_section("clock", func() -> Dictionary: return {}, func(data: Dictionary) -> void: fresh.merge(data))
	assert_eq(fresh, {}, "after New game nothing is handed out")


func test_what_nobody_registered_for_stays_in_the_save() -> void:
	var data: Dictionary = _saves.collect()
	data.world.quests = {"next": 3}
	data.directories.npc_memory = {"bo": {"summary": "I know them."}}
	assert_eq(_saves.write_slot(data), OK)
	assert_eq(_saves.load_game(), OK)
	_saves.unregister_directory("npc_memory")
	_clock.day = 9
	assert_eq(_saves.save_game(), OK)
	var saved: Dictionary = _saves.read_slot()
	assert_eq(saved.world.quests, {"next": 3.0})
	assert_eq(saved.directories.npc_memory, {"bo": {"summary": "I know them."}})
	assert_eq(int(saved.world.clock.day), 9, "and the rest is new")
	_saves.new_game()
	assert_does_not_have(_saves.collect().world, "quests", "a new game knows nothing of it")


func test_an_entry_that_nobody_there_has_stays_beside_those_they_have() -> void:
	var data: Dictionary = _saves.collect()
	data.directories.npc_memory = {"bo": {"summary": "I know them."}, "bush": {"summary": "Old."}}
	assert_eq(_saves.write_slot(data), OK)
	assert_eq(_saves.load_game(), OK)
	_saves.unregister_directory("npc_memory")
	_saves.register_directory("npc_memory", func() -> Dictionary: return {"bush": {"summary": "New."}}, func(_data: Dictionary) -> void: pass)
	assert_eq(_saves.collect().directories.npc_memory, {"bo": {"summary": "I know them."}, "bush": {"summary": "New."}})


func test_a_new_game_can_start_from_given_sections() -> void:
	assert_eq(_saves.save_game(), OK)
	var before := FileAccess.get_file_as_string(_slot().path_join(_saves.WORLD_FILE))
	var start := {"player": {"name": "Wren"}, "appearance": {"race": "elf"}}
	_saves.new_game(start)
	start.player.name = "changed later"
	var got := {}
	_saves.register_section("player", func() -> Dictionary: return {}, func(data: Dictionary) -> void: got.merge(data))
	assert_eq(got, {"name": "Wren"}, "a system registering after the new game gets its start")
	var clock := {}
	_saves.register_section("clock", func() -> Dictionary: return {}, func(data: Dictionary) -> void: clock.merge(data))
	assert_eq(clock, {}, "a section the start does not hold starts from scratch")
	assert_eq(FileAccess.get_file_as_string(_slot().path_join(_saves.WORLD_FILE)), before,
			"the save on disk is left until the next save")


func test_a_crash_before_the_rename_leaves_the_previous_save_intact() -> void:
	_saves.save_game()
	var before: Dictionary = _saves.read_slot()
	_clock.hour = 20.0
	_memories.ada.facts.append({"fact": "Broke a cup."})
	_saves.crash_point = SaveSystemScript.CrashPoint.BEFORE_RENAME
	assert_ne(_saves.save_game(), OK, "the save stopped")
	assert_true(DirAccess.dir_exists_absolute(_slot() + ".tmp"), "the new save was written to the temp copy")
	assert_eq(_saves.read_slot(), before, "the slot is as it was")

	_clock = {}
	_saves.crash_point = SaveSystemScript.CrashPoint.NONE
	assert_eq(_saves.load_game(), OK)
	assert_eq(_clock.hour, 13.123456789012345, "the previous save loads")
	assert_eq(_saves.save_game(), OK, "the next save goes through")
	assert_false(DirAccess.dir_exists_absolute(_slot() + ".tmp"), "and clears the leftover")


func test_a_crash_between_the_renames_is_recovered() -> void:
	_saves.save_game()
	var before: Dictionary = _saves.read_slot()
	_clock.hour = 20.0
	_saves.crash_point = SaveSystemScript.CrashPoint.AFTER_BACKUP
	assert_ne(_saves.save_game(), OK)
	assert_false(DirAccess.dir_exists_absolute(_slot()), "the slot was moved aside")
	assert_true(_saves.has_save(), "the backup is put back")
	assert_eq(_saves.read_slot(), before)


func test_a_save_from_a_newer_version_is_refused() -> void:
	_saves.save_game()
	var meta: Dictionary = _saves.read_meta()
	meta.save_version = SaveSystemScript.SAVE_VERSION + 1
	var file := FileAccess.open(_slot() + "/meta.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(meta))
	file.close()
	_clock = {}
	assert_eq(_saves.load_game(), ERR_INVALID_DATA)
	assert_push_error("from a newer version of the game")
	assert_eq(_clock, {}, "nothing was loaded")


func test_migrations_bring_an_old_save_up_to_date() -> void:
	var data: Dictionary = _saves.collect()
	data.meta.save_version = 0
	data.world.clock = {"day": 2, "time_hours": 7.5}  # The "old" layout.
	_saves.write_slot(data)
	assert_eq(_saves.load_game(), ERR_INVALID_DATA, "no migration from version 0")
	assert_push_error("no migration from save version 0")
	assert_push_error("cannot migrate")
	_saves.migrations[0] = func(old: Dictionary) -> Dictionary:
		old.world.clock.hour = old.world.clock.time_hours
		old.world.clock.erase("time_hours")
		return old
	assert_eq(_saves.load_game(), OK)
	assert_eq(_clock.hour, 7.5)


func test_entries_with_bad_file_names_are_skipped() -> void:
	_memories["../escape"] = {"x": 1}
	assert_eq(_saves.save_game(), OK)
	assert_eq(Array(DirAccess.get_files_at(_slot() + "/npc_memory")), ["ada.json", "bo.json"])
	assert_push_error("not a valid file name")


func test_quitting_saves_only_in_a_session() -> void:
	var quits := [0]
	_saves.quit_callback = func() -> void: quits[0] += 1
	_saves.quit_game()
	assert_eq(quits[0], 1)
	assert_false(_saves.has_save(), "no session: nothing saved")
	_saves.begin_session()
	_saves.quit_game()
	assert_eq(quits[0], 2)
	assert_true(_saves.has_save(), "in a session, quitting saves")


func test_the_real_saves_live_in_user_data_and_are_ignored_by_git() -> void:
	assert_true(SaveSystemScript.DEFAULT_ROOT.begins_with("user://"), "outside the repo")
	assert_eq(get_node("/root/SaveSystem").root_dir, SaveSystemScript.DEFAULT_ROOT)
	var ignore := FileAccess.get_file_as_string("res://.gitignore").split("\n")
	assert_has(ignore, "saves/", "a local saves/ folder is ignored too")
