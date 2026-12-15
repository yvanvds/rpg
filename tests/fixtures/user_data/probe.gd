extends SceneTree
## Helper for tests/test_user_data_isolation.gd, run as its own Godot process:
##
##     godot --headless --path <project> -s res://tests/fixtures/user_data/probe.gd -- LABEL FILE
##
## Prints where user:// is and what user://FILE held before (nothing if it
## didn't exist), then writes LABEL to user://FILE.


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		printerr("usage: probe.gd -- LABEL FILE")
		quit(2)
		return
	var path := "user://".path_join(args[1])
	var before := FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		printerr("cannot write %s" % path)
		quit(1)
		return
	file.store_string(args[0])
	file.close()
	print("USER_DIR=" + OS.get_user_data_dir())
	print("BEFORE=" + before)
	quit(0)
