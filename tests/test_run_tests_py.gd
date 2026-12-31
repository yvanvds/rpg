extends GutTest
## Tests for tools/run_tests.py, gate 2 (CLAUDE.md "Gates"; #181): its shards
## together run exactly the scripts an unsharded GUT run does, each once; each
## has a user:// of its own; and the run fails when any shard fails, crashes,
## runs nothing or leaves a script out. A fake Godot stands in for the real
## one: it writes the JUnit results GUT would, and does what $FAKE_GUT says.
## The tests of an asset tool, in tests/assets/, run only when the change touches
## that tool, here and in CI, and a change to an asset runs none (#269).

const RUN_TESTS := "res://tools/run_tests.py"
const RUN_LLM_TESTS := "res://tools/run_llm_tests.sh"
const TIMES_HOOK := "res://tools/gut_script_times.gd"
## A script that spends its time in before_all() and after_all().
const SLOW_SETUP := "res://tests/fixtures/run_tests/slow_setup.gd"
const SCRATCH := "user://test_run_tests_py/"
const ASSETS := "res://tests/assets"
const CI := "res://.github/workflows/ci.yml"
## The scripts in tools/ that have nothing to do with assets: the gates, CI's
## cache, the notes of who plays, the weekly run, the UI theme and the graphics settings.
const NOT_ASSET_TOOLS: Array[String] = ["tools/build_ui_theme.gd", "tools/check_scripts.py", "tools/ci_import_cache.py",
	"tools/gut_script_times.gd", "tools/playtest_notes.py", "tools/review_graphics_settings.gd", "tools/run_llm_tests.sh", "tools/run_tests.py", "tools/systemd/install.sh"]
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
	return _run(["--tools", "none", "--shards", str(shards), "--godot", _scratch("fake_godot")],
			["FAKE_GUT=" + mode] + env)


## Puts the scratch `claude` first on PATH and lets the live-LLM tests run.
func _live_env() -> Array:
	return ["RPG_SKIP_LLM_TESTS=", "PATH=%s:%s" % [_scratch("bin"), OS.get_environment("PATH")]]


## --list's output for the game tests, or [param tools] (--tools), as {shard:
## its scripts}.
func _listed(args: Array, env: Array = [], wrapper: Array = [], tools := "none") -> Dictionary:
	var result := _run(["--list", "--tools", tools] + args, env, wrapper)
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


## The scripts GUT itself finds for -gdir=res://tests (the game tests), or for
## [param dir].
func _gut_scripts(dir := "res://tests") -> Array:
	var other: Node = autofree(GutMain.new())
	return other._get_files(dir, "test_", ".gd")


## What the Python expression [param code] is, with run_tests.py as rt. It may
## hold no double quote: OS.execute() passes it through a shell.
func _python(code: String) -> Variant:
	var output := []
	var exit := OS.execute("python3", PackedStringArray(["-B", "-c", "import json, sys\nsys.path.insert(0, sys.argv[1])\n"
			+ "import run_tests as rt\nprint(json.dumps(%s))" % code, ProjectSettings.globalize_path("res://tools")]),
			output, true)
	assert_eq(exit, 0, "".join(output))
	return JSON.parse_string("".join(output))


## run_tests.py's TOOLS: {tool: {tests, paths}}.
func _tools() -> Dictionary:
	return _python("rt.TOOLS")


## The scripts of [param names], tools in TOOLS, sorted, from the repo root.
func _tests_of(names: Array) -> Array:
	var tools := _tools()
	var scripts := []
	for name: String in names:
		for script: String in tools[name].tests:
			scripts.append("tests/assets/" + script)
	scripts.sort()
	return scripts


## The files of the repo, as git lists them: tracked or new, not ignored.
func _repo_files() -> PackedStringArray:
	var output := []
	assert_eq(OS.execute("git", PackedStringArray(["-C", ProjectSettings.globalize_path("res://"), "ls-files", "--cached",
			"--others", "--exclude-standard"]), output, true), 0, "git ls-files")
	var files := {}
	for path in "".join(output).split("\n", false):
		if FileAccess.file_exists("res://" + path):
			files[path] = true
	return PackedStringArray(files.keys())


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


## CI's jobs each run one part of the game tests (#452).
func test_the_parts_together_have_every_script_gut_finds_once() -> void:
	for count in [1, 3, 4]:
		var all := []
		for part in range(1, count + 1):
			var mine := _all_scripts(_listed(["--shards", "2", "--part", "%d/%d" % [part, count]]))
			assert_gt(mine.size(), 0, "part %d/%d" % [part, count])
			all.append_array(mine)
		assert_eq(_sorted(all), _gut_scripts(), "%d parts have exactly GUT's scripts" % count)
	assert_eq(_all_scripts(_listed(["--part", "2/3"], _live_env())), _all_scripts(_listed(["--part", "2/3"])),
			"a part is the same where the live-LLM tests run")
	for wrong: Array in [["--part", "0/3"], ["--part", "4/3"], ["--part", "2"], ["--part", "1/3", "--only-tools"],
			["--part", "9999/9999"]]:
		var refused := _run(["--list", "--tools", "none"] + wrong)
		assert_eq(refused[0], 2, "%s: %s" % [wrong, refused[1]])


func test_the_tool_tests_are_apart_from_the_game_tests() -> void:
	var tool_tests := _gut_scripts(ASSETS)
	assert_gt(tool_tests.size(), 15, "tests/assets/ has the tool tests")
	for path: String in tool_tests:
		assert_false(path in _gut_scripts(), "GUT's -gdir=res://tests leaves %s out" % path)
	for count: int in [1, 4]:
		var all := _listed(["--shards", str(count)], [], [], "all")
		assert_eq(all.size(), 2 * count, "each set has %d shards of its own" % count)
		assert_eq(_all_scripts(all), _sorted(_gut_scripts() + tool_tests), "every script of both sets, once")
	assert_eq(_all_scripts(_listed(["--only-tools"], [], [], "all")), _sorted(tool_tests))
	assert_eq(_all_scripts(_listed(["--only-tools"], [], [], "cull,queue")), _res(_tests_of(["cull", "queue"])))
	var unknown := _run(["--list", "--tools", "cull,anvil"])
	assert_eq(unknown[0], 2, unknown[1])
	assert_string_contains(unknown[1], "no tool anvil; --tools takes all, none, changed or any of asset_manifest, ")


## Without --shards, the game tests get one shard per 2 cores, at most 12, and
## the tool tests one per 6, at most 4 (#239): a shard of game tests keeps less
## than half a core busy, one that runs Blender about 4. Checked with
## run_tests.py on as many of the CPUs this process may use as there are.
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
		assert_eq(_listed(["--only-tools"], [], wrapper, "all").size(), clampi(floori(cores / 6.0), 1, 4),
				"the tool tests on %d cores" % cores)


func test_the_tool_tests_run_after_the_game_tests() -> void:
	var result := _run(["--tools", "cull,worldgen", "--shards", "2", "--godot", _scratch("fake_godot")])
	assert_eq(result[0], 0, result[1])
	var last_game := 0.0
	var first_tool := INF
	var ran := []
	for process: Dictionary in _processes():
		if process.scripts[0].begins_with("tests/assets/"):
			first_tool = minf(first_tool, process.started)
			ran.append_array(process.scripts)
		else:
			last_game = maxf(last_game, process.ended)
	assert_eq(_sorted(ran), _tests_of(["cull", "worldgen"]))
	assert_gt(first_tool, last_game, "Blender does not load the machine while the game tests run")
	var failed := _run(["--tools", "cull", "--only-tools", "--godot", _scratch("fake_godot")],
			["FAKE_GUT=fail=tests/assets/test_asset_cull.gd"])
	assert_eq(failed[0], 1, "a failing tool test fails the run: %s" % failed[1])
	var nothing := _run(["--tools", "none", "--only-tools", "--godot", _scratch("fake_godot")])
	assert_eq(nothing[0], 0, nothing[1])
	assert_string_contains(nothing[1], "nothing to run")


func _sorted(list: Array) -> Array:
	var copy := list.duplicate()
	copy.sort()
	return copy


## [param paths], from the repo root, as res:// ones.
func _res(paths: Array) -> Array:
	return paths.map(func(path: String) -> String: return "res://" + path)


## Runs git in the scratch checkout; returns its output.
func _git(args: Array) -> String:
	var argv := PackedStringArray(["-C", _scratch("checkout"), "-c", "user.name=test", "-c", "user.email=test@example.invalid",
			"-c", "commit.gpgsign=false", "-c", "init.defaultBranch=main", "-c", "core.hooksPath=/dev/null"])
	for arg: String in args:
		argv.append(arg)
	var output := []
	assert_eq(OS.execute("git", argv, output, true), 0, "git %s: %s" % [" ".join(args), "".join(output)])
	return "".join(output).strip_edges()


## Writes [param text] to [param path] in the scratch checkout.
func _edit(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(_scratch("checkout").path_join(path).get_base_dir())
	_write_program("checkout/" + path, text)


func _commit(message: String) -> String:
	_git(["add", "-A"])
	_git(["commit", "-q", "-m", message])
	return _git(["rev-parse", "HEAD"])


## A git checkout with the real run_tests.py, a game test, every tool test (each
## empty), three tools, an asset and the manifest, committed on main.
func _make_checkout() -> void:
	DirAccess.make_dir_recursive_absolute(_scratch("checkout"))
	_edit("tools/run_tests.py", FileAccess.get_file_as_string(RUN_TESTS))
	_edit("tests/test_game.gd", "extends GutTest\n")
	for path: String in _tests_of(_tools().keys()):
		_edit(path, "extends GutTest\n")
	for path: String in ["tools/asset_pipeline/cull.py", "tools/asset_pipeline/batch.py", "tools/worldgen/noise.py",
			"tools/asset_manifest.json", "assets/hair/crest.glb"]:
		_edit(path, "one\n")
	_git(["init", "-q"])
	_commit("main")


## The tool tests the scratch checkout's run_tests.py chooses.
func _chosen(args: Array = []) -> Array:
	var argv := PackedStringArray(["-B", _scratch("checkout/tools/run_tests.py"), "--list", "--only-tools", "--shards", "1"])
	for arg: String in args:
		argv.append(arg)
	var output := []
	assert_eq(OS.execute("python3", argv, output), 0, "".join(output))
	return _sorted(Array("".join(output).split("\n", false)).map(func(line: String) -> String:
			return line.get_slice("://", 1)))


func test_a_change_to_a_tool_runs_only_that_tools_tests() -> void:
	_make_checkout()
	var cull := _tests_of(["cull"])
	assert_eq(_chosen(), [], "nothing changed")
	_edit("tools/asset_pipeline/cull.py", "two\n")
	assert_eq(_chosen(), cull, "an edit that is not committed")
	_git(["checkout", "-q", "-b", "work"])
	_commit("cull")
	assert_eq(_chosen(), cull, "and one that is, on a branch")
	_edit("tools/worldgen/new_step.py", "new\n")
	assert_eq(_chosen(), _sorted(cull + _tests_of(["worldgen"])), "a new file of another tool too")
	_commit("worldgen")
	assert_eq(_chosen(["--base", "HEAD^"]), _tests_of(["worldgen"]), "against the commit before")
	assert_eq(_chosen(["--tools", "none"]), [])

	# What main has gained since is not this branch's change.
	_git(["checkout", "-q", "main"])
	_edit("tools/asset_pipeline/batch.py", "two\n")
	_commit("batch")
	_git(["checkout", "-q", "work"])
	assert_eq(_chosen(), _sorted(cull + _tests_of(["worldgen"])))
	_git(["checkout", "-q", "main"])
	_git(["mv", "tools/worldgen/noise.py", "tools/noise.py"])
	assert_eq(_chosen(), _tests_of(["worldgen"]), "a file moved out of a tool")
	_git(["branch", "-q", "-m", "main", "trunk"])
	assert_eq(_chosen(), _tests_of(_tools().keys()), "with no main to compare with, every tool's")


func test_a_change_to_an_asset_runs_no_tool_tests() -> void:
	_make_checkout()
	_edit("assets/hair/crest.glb", "rebuilt\n")
	_edit("assets/hair/mohawk.glb", "new\n")
	_edit("tools/asset_manifest.json", "with the new one\n")
	assert_eq(_chosen(), [], "an asset rebuilt, a new one and their manifest")
	for path: String in ["assets/hair/hair_crest/hair_crest.glb", "assets/generated/x_01/lamp_1.glb.import",
			"tools/asset_manifest.json", "tools/asset_reviews.json", "tools/blender/hair/hair_crest.json",
			"data/trees/oak.json", "data/world/layout.json", "asset_batches/queue.json", "asset_batches/lamps_01.json",
			"scripts/characters/hair_style.gd", "tests/test_items.gd", "docs/DESIGN.md"]:
		assert_eq(_python("rt.tests_of_change(['%s'])" % path), {}, "%s is part of no tool" % path)


func test_a_shared_helper_runs_the_tests_of_every_tool_that_uses_it() -> void:
	var users := {
		"tools/asset_pipeline/batch.py": ["cleanup", "cull", "pipeline", "queue", "triage"],
		"tools/blender/run.sh": ["blender", "build_base_body", "build_dryad", "build_hair", "build_skin", "build_underwear", "cleanup",
				"triage"],
		"tools/asset_manifest.gd": ["asset_manifest", "check_asset", "generate_houses", "generate_trees"],
		"tools/blender/asset_manifest.py": ["asset_manifest", "build_base_body", "build_dryad", "build_hair", "build_skin", "build_underwear",
				"cleanup", "pipeline", "queue", "triage"],
		"tools/gear_clipping.gd": ["check_asset"],
		"tools/generate_trees.gd": ["check_asset", "generate_trees"],
		"tools/gpu_time.gd": ["gpu_time", "world_walk"],
		"tests/assets/cleanup_test.gd": ["build_hair", "cleanup"],
	}
	for path: String in users:
		var chosen: Dictionary = _python("rt.tests_of_change(['%s'])" % path)
		assert_eq(_sorted(chosen.keys()), users[path], path)
		for tool: String in chosen:
			assert_eq(_sorted(chosen[tool][0]), _tests_of([tool]), "all the tests of %s" % tool)
	assert_eq(_python("rt.tests_of_change(['tests/assets/test_cleanup_props.gd'])"),
			{"cleanup": [["tests/assets/test_cleanup_props.gd"], "tests/assets/test_cleanup_props.gd"]},
			"a test script that changed runs alone")


## The regular expressions that find what a file of a tool uses: in Python the
## modules it imports, in GDScript what it loads and the classes it names.
func _uses(path: String, files: PackedStringArray, classes: Dictionary) -> Array:
	var source := FileAccess.get_file_as_string("res://" + path)
	var used := []
	if path.ends_with(".py"):
		for found in RegEx.create_from_string("(?m)^\\s*(?:import|from) (\\w+)").search_all(source):
			for folder: String in [path.get_base_dir(), "tools/blender", "tools/asset_pipeline"]:
				if folder.path_join(found.get_string(1) + ".py") in files:
					used.append(folder.path_join(found.get_string(1) + ".py"))
					break
	else:
		for found in RegEx.create_from_string("(?:load\\(|path=)\"res://((?:tools|tests|scripts/debug|scenes/debug)/[^\"]+)\"") \
				.search_all(source):
			used.append(found.get_string(1))
		for name: String in classes:
			if RegEx.create_from_string("(?m)^[^#]*\\b%s\\b" % name).search(source) != null and classes[name] != path:
				used.append(classes[name])
	return used


## Every tool is in run_tests.py's lists, with all that it uses, so a change to
## it is never missed.
func test_every_tool_and_what_it_uses_is_listed() -> void:
	var files := _repo_files()
	var tools := _tools()
	var untested: Array = _python("rt.WITHOUT_TESTS")
	# {path: the files it names}, for every path of a tool.
	var specs := {}
	for name: String in tools:
		for path: String in tools[name].paths:
			specs[path] = []
	for path: String in untested:
		specs[path] = []
	# As run_tests.py's matches() reads them.
	for spec: String in specs:
		var pattern := RegEx.create_from_string("^" + spec.replace(".", "\\.").replace("*", "[^/]*") + "(/.*)?$")
		for path in files:
			if pattern.search(path) != null:
				specs[spec].append(path)
		assert_gt(specs[spec].size(), 0, "%s names a file" % spec)

	var classes := {}
	for path in files:
		if path.ends_with(".gd") and (path.begins_with("tools/") or path.begins_with("tests/assets/")):
			var found := RegEx.create_from_string("(?m)^class_name (\\w+)").search(
					FileAccess.get_file_as_string("res://" + path))
			if found != null:
				classes[found.get_string(1)] = path
	assert_has(classes, "GearClipping")
	assert_has(classes, "CleanupTest")

	var listed := {}
	var owned := {}
	for name: String in tools:
		var mine := {}
		for spec: String in tools[name].paths:
			for path: String in specs[spec]:
				mine[path] = true
		for script: String in tools[name].tests:
			var path := "tests/assets/" + script
			assert_true(path in files, "%s exists" % path)
			assert_false(owned.has(path), "%s belongs to one tool" % path)
			owned[path] = true
			mine[path] = true
		for path: String in mine:
			listed[path] = true
			if path.get_extension() in ["py", "gd", "tscn"] and not path.begins_with("addons/"):
				for used: String in _uses(path, files, classes):
					assert_true(mine.has(used), "%s uses %s, so that is one of the paths of %s" % [path, used, name])
	assert_eq(_sorted(owned.keys()), _gut_scripts(ASSETS).map(func(path: String) -> String:
			return path.trim_prefix("res://")), "every script in tests/assets/ belongs to a tool")
	for spec: String in untested:
		for path: String in specs[spec]:
			assert_false(listed.has(path), "%s is without tests, so in no tool" % path)
			listed[path] = true
	for path in files:
		if path.begins_with("tools/") and path.get_extension() in ["py", "gd", "sh"]:
			assert_ne(listed.has(path), path in NOT_ASSET_TOOLS,
					"%s is in TOOLS or WITHOUT_TESTS (tools/run_tests.py)" % path)


## The shell script of ci.yml's step [param name].
func _ci_step(name: String) -> String:
	var script := ""
	var state := 0
	for line in FileAccess.get_file_as_string(CI).split("\n"):
		if state == 0 and line.strip_edges().replace("\"", "") == "- name: " + name:
			state = 1
		elif state == 1 and line.strip_edges() == "run: |":
			state = 2
		elif state == 2:
			if line != "" and not line.begins_with("          "):
				break
			script += line.substr(10) + "\n"
	return script


## The tool tests that CI runs for the event [param event] in the scratch
## checkout, by the options that its step which chooses them gives run_tests.py.
func _ci_tool_tests(event: String, before := "", asked := "") -> Array:
	var out := _scratch("github_output")
	DirAccess.remove_absolute(out)
	# In a file: OS.execute() with output goes through a shell, which would
	# read the script's quotes and variables itself.
	_write_program("step.sh", _ci_step("Which tests run"))
	var output := []
	var code := OS.execute("env", PackedStringArray(["-C", _scratch("checkout"), "GITHUB_EVENT_NAME=" + event,
			"GITHUB_OUTPUT=" + out, "BEFORE=" + before, "ASKED=" + asked, "bash", "-eo", "pipefail", _scratch("step.sh")]),
			output, true)
	assert_eq(code, 0, "".join(output))
	if not FileAccess.file_exists(out):
		assert_string_contains("".join(output), "The tool tests that run:\n(none)")
		return []
	var line := FileAccess.get_file_as_string(out).strip_edges()
	assert_true(line.begins_with("options="), line)
	var chosen := _chosen(line.trim_prefix("options=").split(" "))
	assert_gt(chosen.size(), 0, "with options, there is something to run")
	for script: String in chosen:
		assert_string_contains("".join(output), script)
	return chosen


## CI's own step, run as it is written: it asks run_tests.py, so it chooses as a
## local run does.
func test_ci_runs_the_tests_of_the_tools_that_changed() -> void:
	assert_string_contains(_ci_step("Which tests run"), "tools/run_tests.py --list")
	assert_string_contains(_ci_step("Gate 2: tool tests (GUT)"), "tools/run_tests.py --only-tools $OPTIONS")
	_make_checkout()
	var every := _tests_of(_tools().keys())
	assert_eq(_ci_tool_tests("workflow_dispatch", "", "true"), every, "all, when asked for")
	assert_eq(_ci_tool_tests("workflow_dispatch", "", "false"), [], "or none")
	assert_eq(_ci_tool_tests("push"), every, "a push of a new branch has no commit before it")

	# A pull request is tested as its merge into the base branch.
	_git(["checkout", "-q", "-b", "work"])
	_edit("tools/asset_pipeline/cull.py", "two\n")
	_commit("cull")
	_edit("assets/hair/crest.glb", "rebuilt\n")
	_commit("asset")
	_git(["checkout", "-q", "main"])
	_edit("tools/worldgen/noise.py", "two\n")
	var base := _commit("worldgen, on main")
	_git(["merge", "-q", "--no-ff", "-m", "merge", "work"])
	assert_eq(_ci_tool_tests("pull_request"), _tests_of(["cull"]), "only what the pull request changes")
	_git(["remote", "add", "origin", _scratch("checkout")])
	assert_eq(_ci_tool_tests("push", base), _tests_of(["cull"]), "a push against the commit before it")

	_edit("assets/hair/mohawk.glb", "new\n")
	_edit("tools/asset_manifest.json", "with the new one\n")
	_commit("an asset")
	assert_eq(_ci_tool_tests("pull_request"), [], "an asset runs no tool tests")


## CI's jobs for the game tests, each as it is written, with a fake Godot (#452):
## together they run every script GUT finds, each once, and a script that GUT
## leaves out fails the job that has it.
func test_ci_shares_every_game_test_out_over_its_jobs() -> void:
	_write_program("bin/godot", FAKE_GODOT)
	_write_program("step.sh", _ci_step("Gate 2: game tests (GUT)"))
	var ci := FileAccess.get_file_as_string(CI)
	var matrix := RegEx.create_from_string("(?m)^        part: \\[([\\d, ]+)\\]$").search(ci)
	assert_not_null(matrix, "the job's matrix")
	assert_eq(ci.count("matrix:"), 1)
	assert_string_contains(ci, "INDEX: ${{ strategy.job-index }}\n          JOBS: ${{ strategy.job-total }}\n")
	var jobs := matrix.get_string(1).split(",").size()
	var failed := 0
	for index in jobs:
		var output := []
		var code := OS.execute("env", PackedStringArray(["-C", ProjectSettings.globalize_path("res://"), "INDEX=%d" % index,
				"JOBS=%d" % jobs, "RPG_SKIP_LLM_TESTS=1", "FAKE_GUT=missing=" + VICTIM, "FAKE_LOG=" + _scratch("log"),
				"XDG_DATA_HOME=" + _scratch("data"), "PATH=%s:%s" % [_scratch("bin"), OS.get_environment("PATH")],
				"bash", "-eo", "pipefail", _scratch("step.sh")]), output, true)
		assert_string_contains(output[0], "\nfake output\n", "the job's log has GUT's own output")
		if code != 0:
			failed += 1
			assert_string_contains(output[0], VICTIM + ": did not run")
	assert_eq(failed, 1, "the job with the script that did not run fails, and no other")
	var ran := []
	for process: Dictionary in _processes():
		ran.append_array(_res(process.scripts))
	assert_eq(_processes().size(), jobs, "one process in each of the %d jobs" % jobs)
	assert_eq(_sorted(ran), _gut_scripts(), "every script, once")


## A test script that is in neither set, or in no tool, would never run: a copy
## of run_tests.py in a scratch checkout refuses to start.
func test_a_test_script_in_neither_set_stops_the_run() -> void:
	_make_checkout()
	var argv := PackedStringArray([_scratch("checkout/tools/run_tests.py"), "--list", "--tools", "cull", "--shards", "1"])
	var output := []
	assert_eq(OS.execute("python3", argv, output, true), 0, "".join(output))
	assert_eq("".join(output).split("\n", false), PackedStringArray(["shard-1 res://tests/test_game.gd",
			"tools-1 res://tests/assets/test_asset_cull.gd"]), "each set's script")
	for stray: String in ["tests/fixtures/test_stray.gd", "tests/assets/test_new_tool.gd"]:
		_edit(stray, "extends GutTest\n")
		output = []
		assert_eq(OS.execute("python3", argv, output, true), 2, "".join(output))
		assert_string_contains("".join(output), "so never run: " + stray)
		DirAccess.remove_absolute(_scratch("checkout").path_join(stray))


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
	_write_program("nested_godot", ("#!/bin/sh\nXDG_DATA_HOME='%s' '%s' --tools none --shards 1 --godot '%s' > '%s' 2>&1\n"
		+ "echo $? >> '%s'\nexit 1\n") % [_scratch("data"), ProjectSettings.globalize_path(RUN_TESTS),
		_scratch("fake_godot"), _scratch("second.txt"), _scratch("second.txt")])
	_run(["--tools", "none", "--shards", "1", "--godot", _scratch("nested_godot")])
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
