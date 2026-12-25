extends GutTest
## Tests for tools/check_scripts.py, gate 1 (CLAUDE.md "Gates"; #184): it
## checks every project script, several at the same time, but only after a
## successful import, and one bad script fails it, with its errors readable.
## Each test runs a copy of the tool in a small project of its own. In most, a
## fake Godot stands in for the real one and does what $FAKE_CHECK says.

const CHECK_SCRIPTS := "res://tools/check_scripts.py"
const SCRATCH := "user://test_check_scripts_py/"
const SCRIPTS := ["a.gd", "scripts/b.gd", "scripts/deep/c.gd", "scripts/deep/d.gd", "tests/e.gd", "tests/f.gd"]
## Not project scripts, so never checked.
const OTHERS := ["addons/x/addon.gd", ".godot/cached.gd", "scripts/notes.txt", "scripts/b.gd.uid",
	"tools/trial/.gdignore", "tools/trial/g.gd", "tools/trial/deep/h.gd"]

## $FAKE_CHECK is mode=script[,script]: fail (Godot exits 1 after two lines of
## errors), warn (the same lines, exit 0) or crash (it is killed); the script
## "import" is the import. A victim ends well before the other checks started
## with it. Each process leaves a file in $FAKE_LOG with its arguments, its
## user data directory, the displays it was given, and when it started and ended.
const FAKE_GODOT := """#!/usr/bin/env python3
import json, os, signal, sys, time
started = time.time()
what = "import" if "--import" in sys.argv else sys.argv[sys.argv.index("-s") + 1]
mode, victims = (os.environ.get("FAKE_CHECK") or "ok=").split("=")
victim = what in victims.split(",")
print("Godot Engine v0.fake", flush=True)
if victim:
    print("SCRIPT ERROR: faked in " + what, flush=True)
    time.sleep(0.1)
    print("   at: " + what + ":7", flush=True)
else:
    time.sleep(0.4)
with open(os.path.join(os.environ["FAKE_LOG"], "%d.json" % os.getpid()), "w") as f:
    json.dump({"what": what, "args": sys.argv[1:], "data": os.environ.get("XDG_DATA_HOME"),
               "displays": [name for name in ("DISPLAY", "WAYLAND_DISPLAY") if name in os.environ],
               "started": started, "ended": time.time()}, f)
if victim and mode == "crash":
    os.kill(os.getpid(), signal.SIGKILL)
sys.exit(1 if victim and mode == "fail" else 0)
"""


func before_each() -> void:
	if OS.get_name() != "Linux":
		pending("check_scripts.py is only run on Linux")
	if OS.execute("sh", PackedStringArray(["-c", "command -v python3"])) != 0:
		pending("python3 is not available")
	_remove_scratch()
	DirAccess.make_dir_recursive_absolute(_scratch("log"))
	_write("fake_godot", FAKE_GODOT)
	OS.execute("chmod", PackedStringArray(["+x", _scratch("fake_godot")]))
	_write("project/tools/check_scripts.py", FileAccess.get_file_as_string(CHECK_SCRIPTS))
	_write("project/project.godot", "config_version=5\n\n[application]\n\nconfig/name=\"check_scripts_test\"\n")


func after_all() -> void:
	_remove_scratch()


func _remove_scratch() -> void:
	OS.execute("rm", PackedStringArray(["-rf", ProjectSettings.globalize_path(SCRATCH)]))


func _scratch(path: String) -> String:
	return ProjectSettings.globalize_path(SCRATCH).path_join(path)


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(_scratch(path).get_base_dir())
	var f := FileAccess.open(_scratch(path), FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _write_scripts(paths: Array) -> void:
	for path: String in paths:
		_write("project".path_join(path), "extends Node\n")


## Runs the scratch project's check_scripts.py; returns [exit code, combined output].
func _run(args: Array, fake_check: String = "") -> Array:
	var argv := PackedStringArray(["FAKE_CHECK=" + fake_check, "FAKE_LOG=" + _scratch("log"),
		"XDG_DATA_HOME=" + _scratch("data"), "DISPLAY=:fake", "WAYLAND_DISPLAY=fake",
		"timeout", "120", "python3", _scratch("project/tools/check_scripts.py")])
	for item: String in args:
		argv.append(item)
	var output := []
	var code := OS.execute("env", argv, output, true)
	return [code, "".join(output)]


## The same with the fake Godot and SCRIPTS, and with nothing in the log yet.
func _fake_run(fake_check: String = "", jobs: int = 3) -> Array:
	for file in DirAccess.get_files_at(_scratch("log")):
		DirAccess.remove_absolute(_scratch("log").path_join(file))
	_write_scripts(SCRIPTS + OTHERS)
	return _run(["--jobs", str(jobs), "--godot", _scratch("fake_godot")], fake_check)


## What the fake Godot processes left in the log: {script or "import": entry}.
func _processes() -> Dictionary:
	var found := {}
	for file in DirAccess.get_files_at(_scratch("log")):
		var entry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_scratch("log").path_join(file)))
		assert_false(found.has(entry.what), "%s ran once" % entry.what)
		found[entry.what] = entry
	return found


func _checked(processes: Dictionary) -> Array:
	var scripts := processes.keys()
	scripts.erase("import")
	scripts.sort()
	return scripts


func test_it_lists_exactly_the_scripts_find_does() -> void:
	# The gate's command until #184, which checked them one after another, and
	# without the folders Godot ignores (#247).
	var root := ProjectSettings.globalize_path("res://")
	var output := []
	OS.execute("find", PackedStringArray([root, "-type", "d", "-exec", "test", "-e", "{}/.gdignore", ";", "-prune",
		"-o", "-name", "*.gd", "-not", "-path", root + "addons/*", "-not", "-path", root + ".godot/*", "-print"]), output)
	var expected: PackedStringArray = output[0].replace(root, "").split("\n", false)
	expected.sort()
	assert_gt(expected.size(), 200)
	output = []
	var code := OS.execute("python3", PackedStringArray([root.path_join("tools/check_scripts.py"), "--list"]), output)
	assert_eq(code, 0)
	assert_eq(output[0].split("\n", false), expected)


func test_it_checks_every_script_once_after_the_import() -> void:
	var result := _fake_run()
	assert_eq(result[0], 0, result[1])
	assert_string_contains(result[1], "PASSED: 6 scripts")
	var processes := _processes()
	assert_eq(_checked(processes), SCRIPTS, "every project script, and no other")
	assert_eq(processes.import.args, ["--headless", "--import"])
	assert_eq(processes.import.data, _scratch("data"), "the import keeps the caller's user://")
	assert_eq(processes.import.displays, [], "and has no display to wait for an answer on")
	var homes := {}
	for script: String in SCRIPTS:
		var process: Dictionary = processes[script]
		assert_eq(process.args, ["--headless", "--check-only", "-s", script])
		assert_gt(process.started, processes.import.ended, "%s was checked after the import ended" % script)
		homes[process.data] = true
		assert_false(DirAccess.dir_exists_absolute(process.data), "its data directory is gone")
	assert_eq(homes.size(), SCRIPTS.size(), "each check has a user:// of its own")
	assert_false(homes.has(_scratch("data")), "which isn't the caller's")


func test_it_checks_as_many_at_a_time_as_jobs_says() -> void:
	for jobs: int in [1, 3]:
		_fake_run("", jobs)
		var processes := _processes()
		var most := 0
		for script in _checked(processes):
			var active := 0
			for other in _checked(processes):
				if (processes[other].started <= processes[script].started
						and processes[other].ended > processes[script].started):
					active += 1
			most = maxi(most, active)
		assert_eq(most, jobs, "--jobs %d" % jobs)


func test_a_failed_import_fails_the_gate_before_any_check() -> void:
	for mode: String in ["fail", "crash"]:
		var result := _fake_run(mode + "=import")
		assert_eq(result[0], 1, result[1])
		assert_string_contains(result[1], "SCRIPT ERROR: faked in import")
		assert_string_contains(result[1], "FAILED: the import failed")
		assert_eq(_processes().keys(), ["import"], "%s: no script was checked" % mode)


func test_one_bad_script_fails_the_gate_whenever_it_ends() -> void:
	for script: String in [SCRIPTS[0], SCRIPTS[3], SCRIPTS[-1]]:
		for mode: String in ["fail", "crash"]:
			var result := _fake_run("%s=%s" % [mode, script])
			assert_eq(result[0], 1, "%s=%s: %s" % [mode, script, result[1]])
			assert_string_contains(result[1], "SCRIPT ERROR: faked in " + script)
			assert_string_contains(result[1], "FAILED: 1 of 6 scripts failed")
			assert_true(result[1].strip_edges().ends_with(": " + script), "the last line names it")
			var processes := _processes()
			assert_eq(_checked(processes), SCRIPTS, "the other scripts are still checked")
			if script == SCRIPTS[0]:
				assert_lt(processes[script].ended, processes[SCRIPTS[-1]].started, "it ended long before the last one")


func test_errors_of_checks_that_run_together_do_not_mix() -> void:
	var victims := SCRIPTS.slice(0, 3)
	var result := _fake_run("fail=" + ",".join(victims))
	assert_eq(result[0], 1, result[1])
	for script: String in victims:
		assert_string_contains(result[1], ("%s: FAILED (Godot exited with 1):\n  SCRIPT ERROR: faked in %s\n"
			+ "     at: %s:7\n") % [script, script, script])
	assert_string_contains(result[1], "FAILED: 3 of 6 scripts failed")
	assert_eq(result[1].count("Godot Engine v"), 1, "only the import's banner is printed")


func test_what_a_passing_check_prints_is_shown() -> void:
	var result := _fake_run("warn=" + SCRIPTS[1])
	assert_eq(result[0], 0, result[1])
	assert_string_contains(result[1], SCRIPTS[1] + ": passed, but Godot printed:\n  SCRIPT ERROR: faked in " + SCRIPTS[1])


func test_it_cannot_pass_without_scripts_or_godot() -> void:
	var result := _run(["--godot", _scratch("fake_godot")])
	assert_eq(result[0], 2, "no scripts: " + result[1])
	_write_scripts(SCRIPTS)
	result = _run(["--godot", _scratch("no_such_godot")])
	assert_eq(result[0], 2, "no Godot: " + result[1])


## Godot exits 0 on each of these (#343).
func test_an_asset_that_is_not_imported_fails_the_gate() -> void:
	var settings := "[remap]\n\nimporter=\"texture\"\n%s\n[deps]\n\ndest_files=[\"res://.godot/imported/%s.ctex\"]\n"
	_write("project/fine.png", "")
	_write("project/fine.png.import", settings % ["", "fine"])
	_write("project/.godot/imported/fine.ctex", "")
	_write("project/kept.txt", "")
	_write("project/kept.txt.import", "[remap]\n\nimporter=\"keep\"\n")
	_write("project/unseen/.gdignore", "")
	_write("project/unseen/a.png.import", settings % ["valid=false\n", "a"])
	var result := _fake_run()
	assert_eq(result[0], 0, result[1])
	for victim: Array in [["broken.png", "valid=false\n", "fine", "Godot can't import it"],
			["none.png", "", "none", "the import didn't make .godot/imported/none.ctex"],
			["gone.png", "", "fine", "the asset is gone"]]:
		_write("project/%s.import" % victim[0], settings % [victim[1], victim[2]])
		if victim[0] != "gone.png":
			_write("project/" + victim[0], "")
		result = _fake_run()
		assert_eq(result[0], 1, result[1])
		assert_string_contains(result[1], "%s: FAILED: %s" % [victim[0], victim[3]])
		assert_string_contains(result[1], "FAILED: 1 of 3 assets are not imported; no script was checked: " + victim[0])
		assert_eq(_processes().keys(), ["import"], victim[0])
		DirAccess.remove_absolute(_scratch("project/%s.import" % victim[0]))


func test_the_real_godot_fails_on_a_parse_error_and_a_broken_project() -> void:
	_write("project/good.gd", "class_name CheckScriptsGood\nextends Node\n")
	_write("project/uses_good.gd", "extends CheckScriptsGood\n")
	_write("project/addons/x/broken_addon.gd", "func (\n")
	var args := ["--godot", OS.get_executable_path()]
	var result := _run(args)
	assert_eq(result[0], 0, result[1])
	assert_string_contains(result[1], "PASSED: 2 scripts")

	_write("project/broken.gd", "extends Node\n\nvar x: int = \"text\"\n")
	result = _run(args)
	assert_eq(result[0], 1, result[1])
	assert_string_contains(result[1], "broken.gd: FAILED")
	assert_string_contains(result[1], "Parse Error")
	assert_string_contains(result[1], "res://broken.gd:3")
	assert_string_contains(result[1], "FAILED: 1 of 3 scripts failed")

	_write("project/broken.gd", "extends Node\n")
	_write("project/image.png", "not an image")
	result = _run(args)
	assert_eq(result[0], 1, result[1])
	assert_string_contains(result[1], "FAILED: 1 of 1 assets are not imported; no script was checked: image.png")

	_write("project/project.godot", "config_version=5\n[application\n")
	result = _run(args)
	assert_eq(result[0], 1, result[1])
	assert_string_contains(result[1], "FAILED: the import failed (Godot exited with 1)")
