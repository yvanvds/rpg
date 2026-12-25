extends GutTest
## Tests for tools/ci_import_cache.py (CLAUDE.md "CI"; #343): of the imported
## assets that CI keeps between runs, a run uses only those that an import of its
## own checkout would make again, so that a cache can't hide a broken, changed or
## removed asset. The real Godot imports a small project here, with a cache made
## from its first commit, as a runner does.

const TOOLS: Array[String] = ["tools/ci_import_cache.py", "tools/check_scripts.py"]
const CI := "res://.github/workflows/ci.yml"
const SCRATCH := "user://test_ci_import_cache_py/"
const STAMP := "ci_import_cache.json"
const SVG := "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"8\" height=\"8\"><rect width=\"8\" height=\"8\" fill=\"%s\"/></svg>\n"
const PROJECT := "config_version=5\n\n[application]\n\nconfig/name=\"ci_import_cache_test\"\n\n[input]\n\n%s\n\n[rendering]\n\n%s\n"
## Reads another file, so it never stays in the cache.
const SHADER := "#[compute]\n#version 450\n#include \"part.glslinc\"\nlayout(local_size_x = 1) in;\nvoid main() {}\n"
## The assets that can stay in the cache.
const ASSETS := ["blue.svg", "icons/green.svg", "red.svg"]


func before_all() -> void:
	if not _can_run():
		return
	_remove_scratch()
	for tool in TOOLS:
		_write(tool, FileAccess.get_file_as_string("res://" + tool))
	_write("project.godot", PROJECT % ["", ""])
	_write(".gitignore", ".godot/\n__pycache__/\n")
	_write("red.svg", SVG % "red")
	_write("blue.svg", SVG % "blue")
	_write("icons/green.svg", SVG % "green")
	_write("shader.glsl", SHADER)
	_write("part.glslinc", "// one\n")
	_write("game.gd", "extends Node\n")
	_write("addons/x/plugin.gd", "extends Node\n")
	_sh("git init -q -b main && git add -A && git commit -qm assets")
	_import()
	assert_string_contains(_tool("stamp"), "save=false", "the .import files are new, so it isn't the commit's import")
	_sh("git add *.import icons/*.import && git commit -qm imports")
	assert_string_contains(_sh("git status --porcelain"), "?? game.gd.uid", "which doesn't matter")
	assert_string_contains(_tool("stamp"), "save=true")
	# Old, so that what Godot writes later shows.
	_sh("cp -a .godot/imported ../cache && touch -d 2001-01-01 ../cache/*")


func before_each() -> void:
	if not _can_run():
		pending("ci_import_cache.py runs on Linux, with python3 and git")
		return
	_new_runner()


func after_all() -> void:
	_remove_scratch()


func _can_run() -> bool:
	return OS.get_name() == "Linux" and OS.execute("sh", ["-c", "command -v python3 && command -v git"]) == 0


func _remove_scratch() -> void:
	OS.execute("rm", PackedStringArray(["-rf", ProjectSettings.globalize_path(SCRATCH)]))


func _path(path: String) -> String:
	return ProjectSettings.globalize_path(SCRATCH).path_join("project").path_join(path)


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(_path(path).get_base_dir())
	var f := FileAccess.open(_path(path), FileAccess.WRITE)
	f.store_string(text)
	f.close()


## Runs [param command] in the project; returns what it printed.
func _sh(command: String, expected := 0) -> String:
	# In a file: OS.execute() with output goes through a shell of its own.
	var f := FileAccess.open(_path("../command.sh"), FileAccess.WRITE)
	f.store_string("cd '%s' && %s\n" % [_path(""), command])
	f.close()
	var output := []
	var code := OS.execute("env", PackedStringArray(["GIT_AUTHOR_NAME=t", "GIT_AUTHOR_EMAIL=t@t", "GIT_COMMITTER_NAME=t",
			"GIT_COMMITTER_EMAIL=t@t", "GIT_CONFIG_GLOBAL=/dev/null", "XDG_DATA_HOME=" + _path("../data"), "timeout", "120",
			"bash", _path("../command.sh")]), output, true)
	assert_eq(code, expected, "%s: %s" % [command, "".join(output)])
	return "".join(output)


func _tool(command: String) -> String:
	return _sh("python3 tools/ci_import_cache.py %s --godot '%s'" % [command, OS.get_executable_path()])


func _import() -> String:
	return _sh("env -u DISPLAY -u WAYLAND_DISPLAY '%s' --headless --import" % OS.get_executable_path())


func _gate_1(expected := 0) -> String:
	return _sh("python3 tools/check_scripts.py --godot '%s'" % OS.get_executable_path(), expected)


## The checkout of the last commit, with the cache restored.
func _new_runner() -> void:
	_sh("git reset -q --hard && git clean -qfdx && mkdir .godot && cp -a ../cache .godot/imported")


## The assets whose imported files are there.
func _imported() -> Array:
	var found := {}
	for file in DirAccess.get_files_at(_path(".godot/imported")):
		var name := file.left(file.rfind("-"))
		if file != STAMP:
			found["icons/" + name if name == "green.svg" else name] = true
	var sorted := found.keys()
	sorted.sort()
	return sorted


## The checksum of each imported file.
func _checksums() -> Dictionary:
	var found := {}
	for file in DirAccess.get_files_at(_path(".godot/imported")):
		if file != STAMP:
			found[file] = FileAccess.get_sha256(_path(".godot/imported").path_join(file))
	return found


func _key() -> String:
	return _tool("key").get_slice("key=", 1).strip_edges()


func _prefix() -> String:
	return _tool("key").get_slice("prefix=", 1).get_slice("\n", 0)


## The imported file of red.svg.
func _red() -> String:
	for file in DirAccess.get_files_at(_path(".godot/imported")):
		if file.begins_with("red.svg-") and file.ends_with(".ctex"):
			return ".godot/imported/" + file
	return ""


func test_an_unchanged_project_imports_only_what_reads_other_files() -> void:
	var cold := _checksums()
	assert_eq(_imported(), ASSETS + ["shader.glsl"], "the cache")
	assert_string_contains(_tool("keep"), "kept the import of 3 of 4 assets")
	assert_eq(_imported(), ASSETS)
	assert_string_contains(_gate_1(), "PASSED: 1 scripts")
	assert_eq(_checksums(), cold, "the same as without a cache")
	for file: String in cold:
		var written := FileAccess.get_modified_time(_path(".godot/imported").path_join(file))
		assert_eq(Time.get_date_string_from_unix_time(written) > "2001-01-02", file.begins_with("shader.glsl"), file)
	assert_string_contains(_tool("stamp"), "save=true")


func test_only_what_changed_is_imported_again() -> void:
	var from_red := FileAccess.get_file_as_bytes(_path(_red()))
	var red := _red()
	_write("red.svg", SVG % "yellow")
	_sh("sed -i 's|^svg/scale=1.0|svg/scale=2.0|' blue.svg.import && git diff --quiet blue.svg.import", 1)
	_tool("keep")
	assert_eq(_imported(), ["icons/green.svg"], "neither the changed asset nor the changed .import file")
	_import()
	var warm := _checksums()
	assert_ne(FileAccess.get_file_as_bytes(_path(red)), from_red)
	_sh("rm -rf .godot")
	_import()
	assert_eq(warm, _checksums(), "the same as without a cache")


## An asset's imported files would be loaded as long as its .import file is there.
func test_nothing_stays_of_an_asset_that_is_gone() -> void:
	_sh("rm red.svg blue.svg blue.svg.import && touch icons/.gdignore")
	assert_eq(_imported(), ASSETS + ["shader.glsl"])
	_tool("keep")
	assert_eq(_imported(), [])


func test_nothing_stays_of_a_damaged_cache() -> void:
	_sh("printf x >> '%s'" % _red())
	_tool("keep")
	assert_eq(_imported(), ["blue.svg", "icons/green.svg"], "one byte more")
	_new_runner()
	_sh("rm '%s'" % _red())
	_tool("keep")
	assert_eq(_imported(), ["blue.svg", "icons/green.svg"], "a file less")
	_new_runner()
	_write(".godot/imported/stray.svg-0.ctex", "not in the stamp")
	_tool("keep")
	assert_eq(_imported(), ASSETS, "a file more")
	for text: String in ["", "{", "[]", "{\"recipe\": 1}"]:
		_new_runner()
		_write(".godot/imported/" + STAMP, text)
		_tool("keep")
		assert_eq(_imported(), [], "the stamp is %s" % text)
	_sh("rm -r .godot")
	assert_string_contains(_tool("keep"), "there is no cache")


## What decides on every import, besides the asset.
func test_nothing_stays_when_godot_would_import_in_another_way() -> void:
	var prefix := _prefix()
	assert_string_contains(_key(), prefix)
	var changes := {
		"project.godot": PROJECT % ["", "textures/vram_compression/import_etc2_astc=true"],
		"addons/x/plugin.gd": "extends Node\n# another\n",
		"scripts/post.gd": "@tool\nclass_name Post extends EditorScenePostImport\n",
		"tools/ci_import_cache.py": FileAccess.get_file_as_string("res://" + TOOLS[0]) + "# another\n"}
	for path: String in changes:
		_new_runner()
		_write(path, changes[path])
		assert_ne(_prefix(), prefix, path)
		_tool("keep")
		assert_eq(_imported(), [], path)
	_new_runner()
	_write("project.godot", PROJECT % ["jump={\n}", ""])
	_write("scripts/game.gd", "extends Node\n")
	assert_eq(_prefix(), prefix, "the input map and the game's scripts have no part in it")
	_tool("keep")
	assert_eq(_imported(), ASSETS)


func test_the_key_names_the_assets() -> void:
	var key := _key()
	var prefix := _prefix()
	assert_eq(_key(), key, "the same every time")
	_write("red.svg", SVG % "yellow")
	assert_ne(_key(), key, "a changed asset")
	assert_eq(_prefix(), prefix, "for which the older cache is a start")
	_new_runner()
	_sh("rm red.svg red.svg.import")
	assert_ne(_key(), key, "an asset less")


## Both would pass if Godot could still load what is in the cache.
func test_gate_1_fails_on_a_broken_and_a_removed_asset_with_a_cache_too() -> void:
	_write("red.svg", "not an image")
	_sh("rm blue.svg")
	_tool("keep")
	var output := _gate_1(1)
	assert_string_contains(output, "red.svg: FAILED: Godot can't import it")
	assert_string_contains(output, "blue.svg: FAILED: the asset is gone")
	assert_string_contains(output, "FAILED: 2 of 4 assets are not imported; no script was checked: blue.svg, red.svg")


## The steps of ci.yml, in both jobs: nothing uses a restored cache before
## `keep` went through it, and only an import that passed gate 1 is saved.
func test_ci_checks_the_cache_before_it_uses_it() -> void:
	var ci := FileAccess.get_file_as_string(CI)
	var last := -1
	for step: String in ["ci_import_cache.py key", "actions/cache/restore@", "ci_import_cache.py keep", "godot --headless --import",
			"tools/check_scripts.py\n", "ci_import_cache.py stamp", "actions/cache/save@", "gut_cmdln.gd"]:
		assert_eq(ci.count(step), 1, step)
		assert_gt(ci.find(step), last, step + " comes after the step before it")
		last = ci.find(step)
	for forbidden: String in ["always()", "failure()", "cancelled()", "continue-on-error"]:
		assert_false(ci.contains(forbidden), "%s: a step runs only when the ones before it passed" % forbidden)
