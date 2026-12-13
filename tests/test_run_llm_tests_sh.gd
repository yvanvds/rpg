extends GutTest
## Tests for tools/run_llm_tests.sh, the weekly live-LLM test run (CLAUDE.md
## "Tests that need the runtime AI"). Only its offline parts run here: CI has
## no `claude`, and a real run fetches, files issues and takes many minutes.

const RUN_SH := "res://tools/run_llm_tests.sh"
const LLM_TEST := "res://tests/llm_test.gd"
const TESTS_DIR := "res://tests"


func before_each() -> void:
	if OS.get_name() == "Windows":
		pending("run_llm_tests.sh is a bash script")


## Runs run_llm_tests.sh; returns [exit code, combined output].
func _run(args: PackedStringArray) -> Array:
	var output := []
	var code := OS.execute(ProjectSettings.globalize_path(RUN_SH), args, output, true)
	return [code, "".join(output)]


## Every test_*.gd under tests/ whose script inherits LlmTest, directly or not.
func _llm_test_scripts() -> PackedStringArray:
	var base: Script = load(LLM_TEST)
	var found := PackedStringArray()
	for file in DirAccess.get_files_at(TESTS_DIR):
		if not (file.begins_with("test_") and file.ends_with(".gd")):
			continue
		var path := TESTS_DIR.path_join(file)
		var script: Script = load(path)
		while script != null:
			if script == base:
				found.append(path)
				break
			script = script.get_base_script()
	found.sort()
	return found


func test_list_finds_every_script_that_inherits_llm_test() -> void:
	var expected := _llm_test_scripts()
	assert_gt(expected.size(), 0, "the project has live-LLM tests")
	var result := _run(["--list"])
	assert_eq(result[0], 0, "exits 0")
	var listed := PackedStringArray(result[1].strip_edges().split("\n", false))
	assert_eq(listed, expected, "--list (a grep for 'extends LlmTest') finds what Godot's inheritance finds")


func test_unknown_option_fails_with_usage() -> void:
	var result := _run(["--bogus"])
	assert_eq(result[0], 2, "exits 2")
	assert_string_contains(result[1], "usage:")
