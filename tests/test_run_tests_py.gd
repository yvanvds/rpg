extends GutTest
## Tests for tools/run_tests.py, gate 2 (CLAUDE.md "Gates"; #181): its shards
## together run exactly the scripts an unsharded GUT run does, each once; each
## has a user:// of its own; and the run fails when any shard fails, crashes,
## runs nothing or leaves a script out. A fake Godot stands in for the real
## one: it writes the JUnit results GUT would, and does what $FAKE_GUT says.
## The asset tests in tests/assets/ run only with --assets, and its asset
## paths, which decide when CI runs them, hold every asset tool and asset
## (#237).

const RUN_TESTS := "res://tools/run_tests.py"
const RUN_LLM_TESTS := "res://tools/run_llm_tests.sh"
const TIMES_HOOK := "res://tools/gut_script_times.gd"
## A script that spends its time in before_all() and after_all().
const SLOW_SETUP := "res://tests/fixtures/run_tests/slow_setup.gd"
const SCRATCH := "user://test_run_tests_py/"
const ASSETS := "res://tests/assets"
const MANIFEST := "res://tools/asset_manifest.json"
## Scripts that $FAKE_GUT names in these tests.
const VICTIM := "tests/test_run_tests_py.gd"

## $FAKE_GUT is mode=script: fail (a test fails), empty (it runs no tests),
## missing (GUT left it out, as it does a script that doesn't parse), slow (it
## passes, and the timing hook writes 1000 s for it in two parts, as for an
## inner test class, where JUnit has 0.5 s) and, for the whole process that
## runs the script, nothing (no results, exit 0, as without an import cache),
## crash (no results) and exit (results, exit 1). Each process leaves a file in
## $FAKE_LOG with its user data directory, when it started and ended, its
## scripts and its pre-run hook.
const FAKE_GODOT := """#!/usr/bin/env python3
import json, os, sys, time
started = time.time()
args = dict(arg.split("=", 1) for arg in sys.argv if arg.startswith("-g") and "=" in arg)
scripts = [path.replace("res://", "") for path in args["-gtest"].split(",")]
mode, victim = (os.environ.get("FAKE_GUT") or "ok=").split("=")
mine = victim in scripts
live = any(name.endswith("_live.gd") for name in scripts) and os.environ.get("RPG_SKIP_LLM_TESTS") == "1"
if not (mine and mode in ("nothing", "crash")):
    with open(args["-gjunit_xml_file"], "w") as f:
        f.write('<?xml version="1.0" encoding="UTF-8"?>\\n<testsuites name="GutTests">\\n')
        for name in scripts:
            if name == victim and mode == "missing":
                continue
            skipped = (live and name.endswith("_live.gd")) or (name == victim and mode == "empty")
            f.write('<testsuite name="%s" tests="%d">\\n' % (name, 0 if skipped else 1))
            if not skipped and name == victim and mode == "fail":
                f.write('<testcase name="test_fake" status="fail" time="0.5"><failure message="failed">'
                        '<![CDATA[faked failure]]></failure></testcase>')
            elif not skipped:
                f.write('<testcase name="test_fake" status="pass" time="0.5"></testcase>')
            f.write('</testsuite>\\n')
        f.write('</testsuites>')
if mine and mode == "slow":
    with open(os.environ["RPG_GATE2_TIMES"], "w") as f:
        f.write("600.000\\tres://%s\\n400.000\\tres://%s\\n" % (victim, victim))
print("fake output")
time.sleep(0.2)
with open(os.path.join(os.environ["FAKE_LOG"], "%d.json" % os.getpid()), "w") as f:
    json.dump({"data": os.environ["XDG_DATA_HOME"], "started": started, "ended": time.time(), "scripts": scripts,
               "hook": args.get("-gpre_run_script", "")}, f)
sys.exit(1 if mine and mode in ("crash", "exit", "fail") else 0)
"""


func before_each() -> void:
	if OS.get_name() != "Linux":
		pending("run_tests.py runs on Linux")
	if OS.execute("sh", PackedStringArray(["-c", "command -v python3"])) != 0:
		pending("python3 is not available")
	_remove_scratch()
	DirAccess.make_dir_recursive_absolute(_scratch("log"))
	DirAccess.make_dir_recursive_absolute(_scratch("bin"))
	_write_program("fake_godot", FAKE_GODOT)
	# The live-LLM tests' `claude`: never called, it only has to be on PATH.
	_write_program("bin/claude", "#!/bin/sh\nexit 1\n")


func after_all() -> void:
	_remove_scratch()


func _remove_scratch() -> void:
	OS.execute("rm", PackedStringArray(["-rf", ProjectSettings.globalize_path(SCRATCH)]))


func _scratch(path: String) -> String:
	return ProjectSettings.globalize_path(SCRATCH).path_join(path)


func _write_program(path: String, text: String) -> void:
	var f := FileAccess.open(_scratch(path), FileAccess.WRITE)
	f.store_string(text)
	f.close()
	OS.execute("chmod", PackedStringArray(["+x", _scratch(path)]))


## Runs run_tests.py under env with [param env] on top of a data directory of
## its own and RPG_SKIP_LLM_TESTS=1, through the command [param wrapper] when
## given; returns [exit code, combined output].
func _run(args: Array, env: Array = [], wrapper: Array = []) -> Array:
	var argv := PackedStringArray(["RPG_SKIP_LLM_TESTS=1", "FAKE_GUT=", "XDG_DATA_HOME=" + _scratch("data"),
		"FAKE_LOG=" + _scratch("log")])
	for item: String in env + wrapper:
		argv.append(item)
	argv.append(ProjectSettings.globalize_path(RUN_TESTS))
	for item: String in args:
		argv.append(item)
	var output := []
	var code := OS.execute("env", argv, output, true)
	return [code, "".join(output)]


func _fake_run(mode: String, shards: int = 3, env: Array = []) -> Array:
	return _run(["--shards", str(shards), "--godot", _scratch("fake_godot")], ["FAKE_GUT=" + mode] + env)


## Puts the scratch `claude` first on PATH and lets the live-LLM tests run.
func _live_env() -> Array:
	return ["RPG_SKIP_LLM_TESTS=", "PATH=%s:%s" % [_scratch("bin"), OS.get_environment("PATH")]]


## --list's output as {shard: its scripts}.
func _listed(args: Array, env: Array = [], wrapper: Array = []) -> Dictionary:
	var result := _run(["--list"] + args, env, wrapper)
	assert_eq(result[0], 0, result[1])
	var shards := {}
	for line: String in result[1].split("\n", false):
		var parts := line.split(" ")
		if not shards.has(parts[0]):
			shards[parts[0]] = []
		shards[parts[0]].append(parts[1])
	return shards


func _all_scripts(shards: Dictionary) -> Array:
	var all := []
	for shard: String in shards:
		all.append_array(shards[shard])
	all.sort()
	return all


## What each fake Godot process of the last run left in the log.
func _processes() -> Array:
	var found := []
	for file in DirAccess.get_files_at(_scratch("log")):
		found.append(JSON.parse_string(FileAccess.get_file_as_string(_scratch("log").path_join(file))))
	return found


## The scripts GUT itself finds for -gdir=res://tests (the game tests), or
## with [param assets] for -gdir=res://tests/assets too.
func _gut_scripts(assets := false) -> Array:
	var other: Node = autofree(GutMain.new())
	var found: Array = other._get_files("res://tests", "test_", ".gd")
	if assets:
		found.append_array(other._get_files(ASSETS, "test_", ".gd"))
		found.sort()
	return found


## The files git tracks that [param specs] (pathspecs) match, from the repo
## root.
func _tracked(specs: Array) -> PackedStringArray:
	var argv := PackedStringArray(["-C", ProjectSettings.globalize_path("res://"), "ls-files", "--"])
	for spec: String in specs:
		argv.append(spec)
	var output := []
	assert_eq(OS.execute("git", argv, output, true), 0, "git ls-files: %s" % "".join(output))
	return PackedStringArray("".join(output).split("\n", false))


func _live_scripts() -> Array:
	var output := []
	OS.execute(ProjectSettings.globalize_path(RUN_LLM_TESTS), PackedStringArray(["--list"]), output)
	return Array("".join(output).strip_edges().split("\n", false))


func test_the_shards_together_have_every_script_gut_finds_once() -> void:
	var expected := _gut_scripts()
	assert_gt(expected.size(), 100)
	for count in [1, 2, 4, 7]:
		var shards := _listed(["--shards", str(count)])
		assert_eq(shards.size(), count, "%d shards" % count)
		assert_eq(_all_scripts(shards), expected, "%d shards have exactly GUT's scripts" % count)
	assert_eq(_listed(["--shards", "4"]), _listed(["--shards", "4"]), "they are dealt out the same way every time")


func test_the_asset_tests_run_only_with_assets() -> void:
	var assets := _gut_scripts(true).filter(func(path: String) -> bool: return path.begins_with(ASSETS + "/"))
	assert_gt(assets.size(), 20, "tests/assets/ has the asset tests")
	for path: String in assets:
		assert_false(path in _gut_scripts(), "GUT's -gdir=res://tests leaves %s out" % path)
	var listed := _all_scripts(_listed(["--shards", "4"]))
	assert_eq(listed.filter(func(path: String) -> bool: return path in assets), [], "the game tests have none of them")
	for count in [1, 4]:
		assert_eq(_all_scripts(_listed(["--shards", str(count), "--assets"])), _gut_scripts(true),
				"with --assets, %d shards have both sets, each script once" % count)


## Without --shards, the game tests get one shard per 2 cores, at most 12, and
## a run with --assets one per 6, at most 4 (#239): a shard of game tests
## keeps less than half a core busy, one that runs Blender about 4. Checked
## with run_tests.py on as many of the CPUs this process may use as there are.
func test_the_default_shards_follow_the_cores_and_the_set() -> void:
	if OS.execute("sh", PackedStringArray(["-c", "command -v taskset"])) != 0:
		pending("taskset is not available")
		return
	var output := []
	OS.execute("python3", PackedStringArray(["-c", "import os; print(*sorted(os.sched_getaffinity(0)))"]), output)
	var cpus := "".join(output).strip_edges().split(" ", false)
	assert_gt(cpus.size(), 0, "the CPUs this process may use")
	for cores: int in [1, 2, 6, 12, 24, 30]:
		if cores > cpus.size():
			continue
		var wrapper := ["taskset", "-c", ",".join(cpus.slice(0, cores))]
		assert_eq(_listed([], [], wrapper).size(), clampi(floori(cores / 2.0), 1, 12),
				"the game tests on %d cores" % cores)
		assert_eq(_listed(["--assets"], [], wrapper).size(), clampi(floori(cores / 6.0), 1, 4),
				"--assets on %d cores" % cores)


## A copy of run_tests.py in a scratch checkout with a test script in each
## set and one in neither (tests/fixtures/): it refuses to start.
func test_a_test_script_in_neither_set_stops_the_run() -> void:
	var root := _scratch("checkout")
	for folder in ["tools", "tests/assets", "tests/fixtures"]:
		DirAccess.make_dir_recursive_absolute(root.path_join(folder))
	var source := FileAccess.get_file_as_string(RUN_TESTS)
	_write_program("checkout/tools/run_tests.py", source)
	for path in ["tests/test_game.gd", "tests/assets/test_asset.gd"]:
		_write_program("checkout/" + path, "extends GutTest\n")
	var argv := PackedStringArray([root.path_join("tools/run_tests.py"), "--list", "--assets", "--shards", "1"])
	var output := []
	assert_eq(OS.execute("python3", argv, output, true), 0, "".join(output))
	assert_eq("".join(output).split("\n", false), PackedStringArray(["shard-1 res://tests/assets/test_asset.gd",
			"shard-1 res://tests/test_game.gd"]), "each set's script")
	_write_program("checkout/tests/fixtures/test_stray.gd", "extends GutTest\n")
	output = []
	assert_eq(OS.execute("python3", argv, output, true), 2, "".join(output))
	assert_string_contains("".join(output), "in neither the game tests (tests/) nor the asset tests (tests/assets/): "
			+ "tests/fixtures/test_stray.gd")


## The paths CI runs the asset tests for (#237): each names a file, and
## together they hold every tool and every file of the asset manifest, and
## every tool and debug scene an asset test names.
func test_the_asset_paths_hold_every_asset_tool_and_asset() -> void:
	var result := _run(["--asset-paths"])
	assert_eq(result[0], 0, result[1])
	var specs := Array(result[1].strip_edges().split("\n", false))
	assert_has(specs, "tests/assets", "the asset tests themselves")
	for spec: String in specs:
		assert_gt(_tracked([spec]).size(), 0, "%s names a file git tracks" % spec)
	var covered := {}
	for path in _tracked(specs):
		covered[path] = true
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	var named := {}
	for path: String in manifest.assets:
		named[path] = true
		named[manifest.assets[path].tool] = true
	for path: String in manifest.hand_made:
		named[path] = true
	var tool_path := RegEx.create_from_string("res://((?:tools|scenes/debug|scripts/debug)/[\\w/.-]+\\.\\w+)")
	for file in DirAccess.get_files_at(ASSETS):
		if file.ends_with(".gd"):
			for found in tool_path.search_all(FileAccess.get_file_as_string(ASSETS.path_join(file))):
				named["res://" + found.get_string(1)] = true
	var tracked := {}
	for path in _tracked(["."]):
		tracked[path] = true
	assert_gt(named.size(), 200, "the manifest's files and tools, and what the asset tests name")
	for path: String in named:
		var file := path.trim_prefix("res://")
		if tracked.has(file):
			assert_true(covered.has(file), "%s is an asset path" % file)


func test_live_llm_tests_run_on_their_own_after_the_shards() -> void:
	var shards := _listed(["--shards", "3"], _live_env())
	assert_eq(shards.get("live"), _live_scripts(), "the live process has the scripts run_llm_tests.sh finds")
	assert_eq(_all_scripts(shards), _gut_scripts(), "and the shards have the others")

	var result := _fake_run("", 3, _live_env())
	assert_eq(result[0], 0, result[1])
	var live := {}
	var last_end := 0.0
	for process: Dictionary in _processes():
		if process.scripts.size() == _live_scripts().size() and process.scripts[0].ends_with("_live.gd"):
			live = process
		else:
			last_end = maxf(last_end, process.ended)
	assert_false(live.is_empty(), "one process ran the live-LLM tests")
	if not live.is_empty():
		assert_gt(live.started, last_end, "it started when every shard had ended")
		assert_eq(live.data, _scratch("data"), "with the caller's user://, whose path the CLI tells the model")


func test_a_live_llm_test_that_should_run_may_not_skip_itself() -> void:
	var script: String = _live_scripts()[0].trim_prefix("res://")
	var result := _fake_run("empty=" + script, 2, _live_env())
	assert_eq(result[0], 1, result[1])
	assert_string_contains(result[1], script + ": ran no tests")


func test_a_passing_run_exits_0_and_each_shard_has_its_own_user_dir() -> void:
	var result := _fake_run("")
	assert_eq(result[0], 0, result[1])
	var scripts := _gut_scripts().size()
	assert_string_contains(result[1], "PASSED: %d tests in %d scripts" % [scripts - _live_scripts().size(), scripts])
	var processes := _processes()
	assert_eq(processes.size(), 3, "one process per shard")
	var homes := {}
	for process: Dictionary in processes:
		homes[process.data] = true
		assert_true(process.data.begins_with(_scratch("data") + "/"), "%s is under XDG_DATA_HOME" % process.data)
	assert_eq(homes.size(), 3, "each with its own XDG_DATA_HOME")


func test_one_bad_shard_fails_the_run() -> void:
	var failures := {
		"fail": VICTIM + ": test_fake: FAILED\n    faked failure",
		"empty": VICTIM + ": ran no tests",
		"missing": VICTIM + ": did not run",
		"nothing": "no results",
		"crash": "Godot exited with 1 after 0 tests",
		"exit": "Godot exited with 1",
	}
	for mode: String in failures:
		var result := _fake_run("%s=%s" % [mode, VICTIM])
		assert_eq(result[0], 1, "%s fails the run: %s" % [mode, result[1]])
		assert_string_contains(result[1], failures[mode])
		assert_eq(result[1].count(": passed: "), 2, "%s: the other two shards pass" % mode)
		assert_string_contains(result[1], "run_tests.py: FAILED")


func test_it_refuses_user_data_in_the_checkout_or_under_tmp() -> void:
	for base: String in [ProjectSettings.globalize_path("res://"), "/tmp"]:
		var result := _fake_run("", 1, ["XDG_DATA_HOME=" + base])
		assert_eq(result[0], 2, result[1])
		assert_string_contains(result[1], "set XDG_DATA_HOME elsewhere")
	assert_eq(_processes(), [], "no test ran")


func test_it_refuses_a_second_run_in_the_same_checkout() -> void:
	# The first run's fake Godot holds the lock while it starts the second,
	# with the first one's XDG_DATA_HOME, not its own shard's.
	_write_program("nested_godot", ("#!/bin/sh\nXDG_DATA_HOME='%s' '%s' --shards 1 --godot '%s' > '%s' 2>&1\n"
		+ "echo $? >> '%s'\nexit 1\n") % [_scratch("data"), ProjectSettings.globalize_path(RUN_TESTS),
		_scratch("fake_godot"), _scratch("second.txt"), _scratch("second.txt")])
	_run(["--shards", "1", "--godot", _scratch("nested_godot")])
	var second := FileAccess.get_file_as_string(_scratch("second.txt"))
	assert_string_contains(second, "another run is active in this checkout")
	assert_eq(second.strip_edges().get_slice("\n", 1), "2", "and it exits 2")


func test_the_slow_scripts_it_knows_exist() -> void:
	var source := FileAccess.get_file_as_string(RUN_TESTS)
	var known := RegEx.create_from_string("\"(tests/(?:assets/)?test_\\w+\\.gd)\": \\d+").search_all(source)
	assert_gt(known.size(), 10)
	for entry in known:
		assert_true(FileAccess.file_exists("res://" + entry.get_string(1)), "%s exists" % entry.get_string(1))


## The script times it prints are the timing hook's, not the JUnit ones
## (#233), and it names the scripts whose time is far off from SECONDS.
func test_it_times_each_script_whole_and_names_those_far_off_from_seconds() -> void:
	var result := _fake_run("slow=" + VICTIM)
	assert_eq(result[0], 0, result[1])
	for process: Dictionary in _processes():
		assert_eq(process.hook, TIMES_HOOK, "each process runs GUT with the timing hook")
	var slowest := ""
	var off := ""
	for line: String in result[1].split("\n"):
		if line.begins_with("slowest: "):
			slowest = line
		elif line.begins_with("off from SECONDS"):
			off = line
	assert_true(slowest.begins_with("slowest: %s 1000 s," % VICTIM),
		"the hook's time, its parts added up, comes first: " + slowest)
	assert_string_contains(off, "%s 1000 s (SECONDS: " % VICTIM, "and is far off from SECONDS")
	assert_false(off.contains("tests/test_items.gd"), "a quick script that SECONDS leaves out is not: " + off)


## The timing hook in a real GUT run counts before_all() and after_all(),
## which GUT's JUnit results leave out (#233).
func test_the_timing_hook_counts_before_all_and_after_all() -> void:
	var times := _scratch("hook.times")
	var xml := _scratch("hook.xml")
	var output := []
	var code := OS.execute("env", PackedStringArray(["XDG_DATA_HOME=" + _scratch("hook_data"),
		"RPG_GATE2_TIMES=" + times, OS.get_executable_path(), "--headless",
		"--path", ProjectSettings.globalize_path("res://"), "-s", "res://addons/gut/gut_cmdln.gd", "-gconfig=",
		"-gdisable_colors", "-gexit", "-gtest=" + SLOW_SETUP, "-gjunit_xml_file=" + xml,
		"-gpre_run_script=" + TIMES_HOOK]), output, true)
	assert_eq(code, 0, "".join(output))
	var lines := FileAccess.get_file_as_string(times).strip_edges().split("\n", false)
	assert_eq(lines.size(), 1, "one line for the one script: %s" % [lines])
	var parts := lines[0].split("\t") if lines.size() == 1 else PackedStringArray(["0", ""])
	assert_eq(parts[1], SLOW_SETUP, "it names the script")
	var constants := (load(SLOW_SETUP) as GDScript).get_script_constant_map()
	var setup: float = (constants.BEFORE_ALL_MSEC + constants.AFTER_ALL_MSEC) / 1000.0
	assert_between(float(parts[0]), setup, setup + 5.0, "its time includes before_all() and after_all()")
	var junit := RegEx.create_from_string("<testsuite name=\"[^\"]*slow_setup\\.gd\"[^>]* time=\"([\\d.]+)\"") \
		.search(FileAccess.get_file_as_string(xml))
	assert_not_null(junit, "the JUnit results have the script")
	if junit != null:
		assert_lt(float(junit.get_string(1)), 0.5, "and leave that time out")
