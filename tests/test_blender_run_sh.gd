extends GutTest
## Tests for tools/blender/run.sh, the wrapper that runs build-time Blender
## scripts headless (docs/DESIGN.md, "Tech choices"). Real Blender is never
## started: each test points BLENDER at a fake that prints a version, so these
## run in CI, which has no Blender.

const RUN_SH := "res://tools/blender/run.sh"
const FAKE_DIR := "user://test_blender_run_sh/"

var _fake_dir: String


func before_all() -> void:
	_fake_dir = ProjectSettings.globalize_path(FAKE_DIR)
	DirAccess.make_dir_recursive_absolute(_fake_dir)


func after_all() -> void:
	for file in DirAccess.get_files_at(_fake_dir):
		DirAccess.remove_absolute(_fake_dir.path_join(file))
	DirAccess.remove_absolute(_fake_dir)


func before_each() -> void:
	if OS.get_name() == "Windows":
		pending("run.sh is a bash script")


## Writes an executable fake `blender` whose `--version` prints `version_line`
## and which otherwise prints the arguments it got.
func _fake_blender(file_name: String, version_line: String) -> String:
	var path := _fake_dir.path_join(file_name)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(
		"#!/bin/sh\n"
		+ "if [ \"$1\" = --version ]; then echo '%s'; echo '\tbuild date: x'; exit 0; fi\n" % version_line
		+ "echo \"ARGS: $*\"\n"
	)
	f.close()
	OS.execute("chmod", ["+x", path])
	return path


## Runs run.sh with BLENDER set; returns [exit code, combined output].
func _run(blender: String, args: PackedStringArray) -> Array:
	var output := []
	var cmd := PackedStringArray(["BLENDER=" + blender, ProjectSettings.globalize_path(RUN_SH)])
	cmd.append_array(args)
	var code := OS.execute("env", cmd, output, true)
	return [code, "".join(output)]


func _script() -> String:
	return ProjectSettings.globalize_path("res://tools/blender/smoke_mpfb.py")


func test_missing_blender_fails_with_a_clear_message() -> void:
	var result := _run(_fake_dir.path_join("no_such_blender"), [_script()])
	assert_ne(result[0], 0, "exits non-zero")
	assert_string_contains(result[1], "Blender not found")


func test_too_old_blender_fails_with_a_clear_message() -> void:
	var result := _run(_fake_blender("blender_4_1", "Blender 4.1.1"), [_script()])
	assert_ne(result[0], 0, "exits non-zero")
	assert_string_contains(result[1], "Blender 4.1.1 is too old")


func test_unreadable_version_fails() -> void:
	var result := _run(_fake_blender("blender_garbled", "not a blender"), [_script()])
	assert_ne(result[0], 0, "exits non-zero")
	assert_string_contains(result[1], "could not read the Blender version")


func test_missing_script_fails() -> void:
	var result := _run(_fake_blender("blender_ok", "Blender 5.2.4 LTS"), ["no_such_script.py"])
	assert_ne(result[0], 0, "exits non-zero")
	assert_string_contains(result[1], "no such script")


func test_no_arguments_prints_usage() -> void:
	var result := _run(_fake_blender("blender_ok", "Blender 5.2.4 LTS"), [])
	assert_ne(result[0], 0, "exits non-zero")
	assert_string_contains(result[1], "usage:")


func test_minimum_version_runs_the_script_headless_with_its_arguments() -> void:
	var result := _run(_fake_blender("blender_4_2", "Blender 4.2.0 LTS"), [_script(), "--keep", "out dir"])
	assert_eq(result[0], 0, "exits zero: %s" % result[1])
	assert_string_contains(
		result[1], "ARGS: --background --python-exit-code 1 --python %s -- --keep out dir" % _script()
	)


func test_newer_major_version_is_accepted() -> void:
	# Compared as versions, not strings: 10.0 is newer than 4.2.
	var result := _run(_fake_blender("blender_10", "Blender 10.0"), [_script()])
	assert_eq(result[0], 0, "exits zero: %s" % result[1])
	assert_string_contains(result[1], "ARGS: --background")
