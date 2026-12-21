extends GutTest
## Tests for ./triage, the repo-root launcher of the asset triage app (#138).

const TRIAGE := "res://triage"


func before_each() -> void:
	if OS.get_name() == "Windows":
		pending("triage is a bash script")


func test_triage_exists_and_is_executable() -> void:
	var path := ProjectSettings.globalize_path(TRIAGE)
	assert_true(FileAccess.file_exists(TRIAGE), "triage is at the repo root")
	var output := []
	var code := OS.execute("/usr/bin/test", ["-x", path], output, true)
	assert_eq(code, 0, "triage is executable")


func test_triage_names_a_scene_that_exists() -> void:
	var text := FileAccess.get_file_as_string(TRIAGE)
	var regex := RegEx.create_from_string("res://[\\w/]+\\.tscn")
	var found := regex.search(text)
	assert_not_null(found, "triage names a scene")
	if found != null:
		assert_true(ResourceLoader.exists(found.get_string()), "%s exists" % found.get_string())


func test_triage_without_godot_on_path_fails_with_a_message() -> void:
	var scratch := OS.get_user_data_dir().path_join("triage_empty_path")
	DirAccess.make_dir_recursive_absolute(scratch)
	var output := []
	var code := OS.execute("/usr/bin/env",
			["PATH=" + scratch, "/bin/bash", ProjectSettings.globalize_path(TRIAGE)], output, true)
	assert_ne(code, 0, "exits non-zero")
	assert_string_contains("".join(output), "godot is not on PATH")
