extends GutTest
## Tests for the LLM-test skip convention in tests/llm_test.gd.

const OWNER_RWX := FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER \
		| FileAccess.UNIX_EXECUTE_OWNER

var _dir := ""


func before_each() -> void:
	_dir = OS.get_user_data_dir().path_join("test_llm_test_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(_dir)


func after_each() -> void:
	for file in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(file))
	DirAccess.remove_absolute(_dir)


func _make_file(name: String, executable: bool) -> void:
	var path := _dir.path_join(name)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("#!/bin/sh\n")
	f.close()
	if executable:
		FileAccess.set_unix_permissions(path, OWNER_RWX)


func test_skip_env_set_skips_even_with_claude_on_path() -> void:
	_make_file("claude", true)
	assert_eq(LlmTest.skip_reason("1", _dir), "RPG_SKIP_LLM_TESTS=1")


func test_skip_env_zero_or_empty_does_not_skip_when_claude_found() -> void:
	_make_file("claude", true)
	assert_eq(LlmTest.skip_reason("0", _dir), "")
	assert_eq(LlmTest.skip_reason("", _dir), "")


func test_missing_claude_skips() -> void:
	assert_eq(LlmTest.skip_reason("", _dir), "`claude` is not on PATH")
	assert_eq(LlmTest.skip_reason("", ""), "`claude` is not on PATH")


func test_is_on_path_finds_executable_in_any_path_dir() -> void:
	_make_file("claude", true)
	assert_true(LlmTest.is_on_path("claude", "/nonexistent-dir:" + _dir))


func test_is_on_path_ignores_non_executable_file() -> void:
	_make_file("claude", false)
	assert_false(LlmTest.is_on_path("claude", _dir))


func test_should_skip_script_honours_env_var() -> void:
	var old := OS.get_environment(LlmTest.SKIP_ENV_VAR)
	OS.set_environment(LlmTest.SKIP_ENV_VAR, "1")
	var llm_test := LlmTest.new()
	var result: Variant = llm_test.should_skip_script()
	llm_test.free()
	if old == "":
		OS.unset_environment(LlmTest.SKIP_ENV_VAR)
	else:
		OS.set_environment(LlmTest.SKIP_ENV_VAR, old)
	assert_eq(result, "RPG_SKIP_LLM_TESTS=1")
