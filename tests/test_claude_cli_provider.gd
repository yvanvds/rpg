extends GutTest
## Tests for ClaudeCliProvider that need no real `claude`: command-line
## construction, parsing of captured CLI output (tests/fixtures/claude_cli/),
## and the process plumbing, run against a stand-in `claude` shell script.

const FIXTURES := "res://tests/fixtures/claude_cli/"
const SCHEMA := {
	"type": "object",
	"properties": {"answer": {"type": "integer"}},
	"required": ["answer"],
}
const OWNER_RWX := FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER \
		| FileAccess.UNIX_EXECUTE_OWNER

var _dir := ""


func before_each() -> void:
	_dir = OS.get_user_data_dir().path_join("test_claude_cli_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(_dir.path_join("bin"))


func after_each() -> void:
	_remove_tree(_dir)


func _remove_tree(path: String) -> void:
	for sub in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(sub))
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)


func _fixture(name: String) -> String:
	return FileAccess.get_file_as_string(FIXTURES + name)


## Writes a stand-in `claude` with the given shell body and returns a provider
## that finds it on its PATH.
func _provider_with_fake_cli(body: String) -> ClaudeCliProvider:
	var path := _dir.path_join("bin/claude")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("#!/bin/sh\n" + body + "\n")
	f.close()
	FileAccess.set_unix_permissions(path, OWNER_RWX)
	var provider := ClaudeCliProvider.new()
	provider.path_env = "/nonexistent:" + _dir.path_join("bin")
	provider.sandbox_dir = _dir.path_join("sandbox")
	add_child_autofree(provider)
	return provider


# --- command line ------------------------------------------------------------

func test_cli_args_have_the_required_flags() -> void:
	var args := ClaudeCliProvider.build_cli_args("haiku", "You are Bob.", "Hello")
	assert_eq(args[0], "-p")
	for pair in [["--output-format", "json"], ["--model", "haiku"], ["--system-prompt", "You are Bob."],
			["--tools", ""], ["--setting-sources", ""]]:
		var i := args.find(pair[0])
		assert_gt(i, -1, "%s present" % pair[0])
		assert_eq(args[i + 1], pair[1], "%s value" % pair[0])
	assert_has(args, "--no-session-persistence")
	assert_has(args, "--strict-mcp-config")
	assert_does_not_have(args, "--mcp-config")
	assert_does_not_have(args, "--bare", "--bare disables the owner's OAuth login")
	assert_does_not_have(args, "--json-schema", "no schema given")


func test_message_comes_last_after_double_dash() -> void:
	var args := ClaudeCliProvider.build_cli_args("haiku", "s", "-looks like a flag")
	assert_eq(args[args.size() - 2], "--")
	assert_eq(args[args.size() - 1], "-looks like a flag")


func test_cli_args_with_schema() -> void:
	var args := ClaudeCliProvider.build_cli_args("sonnet", "s", "m", SCHEMA)
	var i := args.find("--json-schema")
	assert_gt(i, -1)
	assert_eq(JSON.parse_string(args[i + 1]), SCHEMA)
	assert_lt(i, args.find("--"), "schema flag comes before the message")


func test_launch_args_set_working_dir_and_stdin() -> void:
	var cli_args := PackedStringArray(["-p", "x"])
	var args := ClaudeCliProvider.build_launch_args("/usr/bin/claude", "/data/sandbox", cli_args)
	assert_eq(Array(args), ["-c", "cd \"$1\" && shift && exec \"$@\" </dev/null", "sh",
			"/data/sandbox", "/usr/bin/claude", "-p", "x"])


func test_settings_set_tier_models() -> void:
	var provider := ClaudeCliProvider.new()
	provider.load_settings()
	assert_eq(provider.models[AiProvider.TIER_FAST], ProjectSettings.get_setting("rpg/ai/models/fast"))
	assert_eq(provider.models[AiProvider.TIER_SMART], ProjectSettings.get_setting("rpg/ai/models/smart"))
	provider.free()


# --- parsing captured CLI output --------------------------------------------

func test_parse_structured_output_fixture() -> void:
	var result := ClaudeCliProvider.parse_output(_fixture("success_schema.json"), 0, "", SCHEMA)
	assert_true(result.ok, str(result))
	assert_eq(result.json, {"answer": 5.0})
	assert_eq(result.text, "{\"answer\":5}")


func test_parse_text_fixture() -> void:
	var result := ClaudeCliProvider.parse_output(_fixture("success_text.json"), 0, "")
	assert_true(result.ok, str(result))
	assert_eq(result.text, "Welcome, traveler. Rest your weary bones.")
	assert_null(result.json)


func test_parse_error_fixture() -> void:
	var result := ClaudeCliProvider.parse_output(_fixture("error_unknown_model.json"), 1,
			"[claude-code:unrecognized_model] {\"model\":\"nonexistent-model-xyz\"}")
	assert_false(result.ok)
	assert_string_contains(result.error, "API status 404")
	assert_string_contains(result.error, "issue with the selected model")


func test_parse_schema_mismatch() -> void:
	var other_schema := {"type": "object", "required": ["speech"]}
	var result := ClaudeCliProvider.parse_output(_fixture("success_schema.json"), 0, "", other_schema)
	assert_false(result.ok)
	assert_string_contains(result.error, "missing required property \"speech\"")


func test_parse_garbage_with_nonzero_exit() -> void:
	var result := ClaudeCliProvider.parse_output("", 2, "error: unknown option '--frobnicate'\nmore")
	assert_false(result.ok)
	assert_eq(result.error, "claude exited with code 2: error: unknown option '--frobnicate'")


func test_parse_non_json_with_zero_exit() -> void:
	var result := ClaudeCliProvider.parse_output("hello", 0, "")
	assert_false(result.ok)
	assert_string_contains(result.error, "no JSON result")


func test_parse_nonzero_exit_with_success_envelope() -> void:
	var result := ClaudeCliProvider.parse_output(_fixture("success_text.json"), 1, "oops")
	assert_false(result.ok)
	assert_string_contains(result.error, "code 1")


# --- process plumbing, against a stand-in CLI --------------------------------

func test_missing_cli_is_reported_clearly() -> void:
	var provider := ClaudeCliProvider.new()
	provider.path_env = _dir.path_join("empty")
	add_child_autofree(provider)
	var result: AiResult = await provider.request("s", "m")
	assert_false(result.ok)
	assert_string_contains(result.error, "not on PATH")
	var again: AiResult = await provider.request("s", "m")
	assert_string_contains(again.error, "not on PATH")


func test_runs_cli_in_sandbox_with_args_and_closed_stdin() -> void:
	var fixture := ProjectSettings.globalize_path(FIXTURES + "success_schema.json")
	var provider := _provider_with_fake_cli(
			"pwd > \"%s/cwd.txt\"\nprintf '%%s\\n' \"$@\" > \"%s/args.txt\"\ncat > \"%s/stdin.txt\"\ncat \"%s\""
			% [_dir, _dir, _dir, fixture])
	var result: AiResult = await provider.request("Sys", "2+3?", AiProvider.TIER_SMART, SCHEMA, 10.0)
	assert_true(result.ok, str(result))
	assert_eq(result.json, {"answer": 5.0})
	assert_eq(FileAccess.get_file_as_string(_dir.path_join("cwd.txt")).strip_edges(), _dir.path_join("sandbox"))
	assert_eq(FileAccess.get_file_as_string(_dir.path_join("stdin.txt")), "", "stdin is /dev/null")
	var args := FileAccess.get_file_as_string(_dir.path_join("args.txt")).split("\n")
	assert_eq(args[args.find("--model") + 1], "sonnet")
	assert_eq(args[args.find("--") + 1], "2+3?")


func test_nonzero_exit_is_a_readable_error() -> void:
	var provider := _provider_with_fake_cli("echo 'something broke' >&2\nexit 3")
	var result: AiResult = await provider.request("s", "m", AiProvider.TIER_FAST, {}, 10.0)
	assert_false(result.ok)
	assert_eq(result.error, "claude exited with code 3: something broke")


func test_timeout_kills_the_process() -> void:
	var provider := _provider_with_fake_cli("echo $$ > \"%s/pid.txt\"\nexec sleep 30" % _dir)
	var result: AiResult = await provider.request("s", "m", AiProvider.TIER_FAST, {}, 0.5)
	assert_false(result.ok)
	assert_string_contains(result.error, "timed out")
	var pid := int(FileAccess.get_file_as_string(_dir.path_join("pid.txt")))
	assert_gt(pid, 0)
	# OS.kill also reaps the process, so check /proc rather than
	# OS.is_process_running (which errors on an already-reaped pid).
	assert_false(DirAccess.dir_exists_absolute("/proc/%d" % pid), "the CLI process was killed")


func test_two_concurrent_processes_both_complete() -> void:
	var fixture := ProjectSettings.globalize_path(FIXTURES + "success_text.json")
	var provider := _provider_with_fake_cli("sleep 0.5\ncat \"%s\"" % fixture)
	var boxes := [{"result": null}, {"result": null}]
	var start := Time.get_ticks_msec()
	for box in boxes:
		var run := func() -> void:
			box.result = await provider.request("s", "m", AiProvider.TIER_FAST, {}, 10.0)
		run.call()
	await wait_until(func() -> bool: return boxes.all(func(b: Dictionary) -> bool: return b.result != null), 5.0)
	assert_true(boxes.all(func(b: Dictionary) -> bool: return b.result != null and b.result.ok))
	assert_lt((Time.get_ticks_msec() - start) / 1000.0, 0.95, "processes ran side by side")
