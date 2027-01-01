extends GutTest
## Tests for ClaudeCliProvider that need no real `claude`: command-line
## construction, parsing of captured CLI output (tests/fixtures/claude_cli/),
## and the process plumbing, run against a stand-in `claude` shell script.
## stream_schema.jsonl is a captured stream-json run (Claude Code 2.1.346,
## with a speech/mood schema), trimmed to the fields the provider reads.

const FIXTURES := "res://tests/fixtures/claude_cli/"
const SCHEMA := {
	"type": "object",
	"properties": {"answer": {"type": "integer"}},
	"required": ["answer"],
}
const STREAM_SCHEMA := {
	"type": "object",
	"properties": {"speech": {"type": "string"}, "mood": {"type": "string"}},
	"required": ["speech", "mood"],
}
const OWNER_RWX := FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER \
		| FileAccess.UNIX_EXECUTE_OWNER

var _dir := ""


func before_each() -> void:
	_dir = OS.get_user_data_dir().path_join("test_claude_cli_%d" % Time.get_ticks_usec())
	for sub in ["bin", "work"]:
		DirAccess.make_dir_recursive_absolute(_dir.path_join(sub))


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
	provider.work_dir = _dir.path_join("work")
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


func test_cli_args_for_streaming() -> void:
	var args := ClaudeCliProvider.build_cli_args("sonnet", "s", "m", SCHEMA, true)
	assert_eq(args[args.find("--output-format") + 1], "stream-json")
	assert_has(args, "--verbose", "print mode needs --verbose for stream-json")
	assert_has(args, "--include-partial-messages")
	assert_has(args, "--json-schema")
	assert_has(args, "--setting-sources")
	assert_eq(args[args.size() - 1], "m")
	var plain := ClaudeCliProvider.build_cli_args("sonnet", "s", "m", SCHEMA)
	assert_does_not_have(plain, "--include-partial-messages")
	assert_does_not_have(plain, "--verbose")


func test_launch_args_set_working_dir_and_stdin() -> void:
	var cli_args := PackedStringArray(["-p", "x"])
	var args := ClaudeCliProvider.build_launch_args("/usr/bin/claude", "/data/work", cli_args)
	assert_eq(Array(args), ["-c", ClaudeCliProvider.LAUNCH_SCRIPT, "sh", "/data/work", "/usr/bin/claude", "-p", "x"])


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


func test_an_envelope_without_an_error_counts_whatever_the_exit_code() -> void:
	var result := ClaudeCliProvider.parse_output(_fixture("success_text.json"), 1, "oops")
	assert_true(result.ok, str(result))
	assert_eq(result.text, "Welcome, traveler. Rest your weary bones.")


# --- process plumbing, against a stand-in CLI --------------------------------

# --- parsing stream-json output -------------------------------------------

func test_parse_stream_fixture_grows_the_structured_output() -> void:
	var state := {}
	var partials: Array[String] = []
	for line in _fixture("stream_schema.jsonl").split("\n"):
		if ClaudeCliProvider.parse_stream_line(line, true, state):
			partials.append(state.partial)
	assert_gt(partials.size(), 20, "the reply came in many pieces")
	for i in range(1, partials.size()):
		assert_true(partials[i].begins_with(partials[i - 1]), "each partial extends the last")
	assert_true(partials[0].begins_with("{\"speech\""), partials[0])
	var final: Variant = JSON.parse_string(partials[-1])
	assert_true(final is Dictionary, "the last partial is the complete JSON")
	assert_ne(state.result, "", "the result envelope was found")
	var result := ClaudeCliProvider.parse_output(state.result, 0, "", STREAM_SCHEMA)
	assert_true(result.ok, str(result))
	assert_eq(result.json, final, "the streamed JSON is the final structured output")
	assert_string_contains(NpcBrain.partial_speech(partials[int(partials.size() / 2.0)]), "Welcome to the")


func test_parse_stream_text_without_schema() -> void:
	var state := {}
	var lines := [
		'{"type":"stream_event","event":{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"Hel"}}}',
		'{"type":"stream_event","event":{"type":"content_block_delta","index":0,"delta":{"type":"input_json_delta","partial_json":"{"}}}',
		'not json at all',
		'',
		'{"type":"stream_event","event":{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"lo"}}}',
	]
	var grew: Array = lines.map(func(line: String) -> bool:
		return ClaudeCliProvider.parse_stream_line(line, false, state))
	assert_eq(grew, [true, false, false, false, true])
	assert_eq(state.partial, "Hello")
	assert_eq(state.result, "")


func test_parse_stream_starts_over_on_a_second_structured_output_call() -> void:
	var state := {}
	var start := '{"type":"stream_event","event":{"type":"content_block_start","index":1,"content_block":{"type":"tool_use","name":"StructuredOutput","input":{}}}}'
	var delta := '{"type":"stream_event","event":{"type":"content_block_delta","index":1,"delta":{"type":"input_json_delta","partial_json":"{\\"speech\\": \\"Hi"}}}'
	for line in [start, delta, start, delta]:
		ClaudeCliProvider.parse_stream_line(line, true, state)
	assert_eq(state.partial, "{\"speech\": \"Hi")


func test_missing_cli_is_reported_clearly() -> void:
	var provider := ClaudeCliProvider.new()
	provider.path_env = _dir.path_join("empty")
	add_child_autofree(provider)
	var result: AiResult = await provider.request("s", "m")
	assert_false(result.ok)
	assert_string_contains(result.error, "not on PATH")
	var again: AiResult = await provider.request("s", "m")
	assert_string_contains(again.error, "not on PATH")


func test_runs_cli_in_work_dir_with_args_and_closed_stdin() -> void:
	var fixture := ProjectSettings.globalize_path(FIXTURES + "success_schema.json")
	var provider := _provider_with_fake_cli(
			"pwd > \"%s/cwd.txt\"\nprintf '%%s\\n' \"$@\" > \"%s/args.txt\"\ncat > \"%s/stdin.txt\"\ncat \"%s\""
			% [_dir, _dir, _dir, fixture])
	var result: AiResult = await provider.request("Sys", "2+3?", AiProvider.TIER_SMART, SCHEMA, 10.0)
	assert_true(result.ok, str(result))
	assert_eq(result.json, {"answer": 5.0})
	assert_eq(FileAccess.get_file_as_string(_dir.path_join("cwd.txt")).strip_edges(), _dir.path_join("work"))
	assert_eq(FileAccess.get_file_as_string(_dir.path_join("stdin.txt")), "", "stdin is /dev/null")
	var args := FileAccess.get_file_as_string(_dir.path_join("args.txt")).split("\n")
	assert_eq(args[args.find("--model") + 1], "sonnet")
	assert_eq(args[args.find("--") + 1], "2+3?")


func test_every_player_runs_the_cli_in_the_same_dir_without_auto_memory() -> void:
	# The CLI tells the model its working dir, so it must not depend on the
	# player, their home dir or user:// (#188).
	var provider := _provider_with_fake_cli(
			"printf '%%s\\n' \"$PWD\" \"$CLAUDE_CODE_DISABLE_AUTO_MEMORY\" > \"%s/env.txt\"\ncat \"%s\""
			% [_dir, ProjectSettings.globalize_path(FIXTURES + "success_text.json")])
	var untouched := ClaudeCliProvider.new()
	provider.work_dir = untouched.work_dir
	untouched.free()
	var result: AiResult = await provider.request("s", "m", AiProvider.TIER_FAST, {}, 10.0)
	assert_true(result.ok, str(result))
	assert_eq(FileAccess.get_file_as_string(_dir.path_join("env.txt")), "/usr\n1\n")


func test_missing_work_dir_is_a_readable_error() -> void:
	var provider := _provider_with_fake_cli("echo started > \"%s/started.txt\"" % _dir)
	provider.work_dir = _dir.path_join("nowhere")
	var result: AiResult = await provider.request("s", "m", AiProvider.TIER_FAST, {}, 10.0)
	assert_false(result.ok)
	assert_string_contains(result.error, "nowhere")
	assert_false(FileAccess.file_exists(_dir.path_join("started.txt")), "the CLI never runs in another dir")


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


func test_streaming_request_passes_partials_on_before_the_reply_is_done() -> void:
	var fixture := ProjectSettings.globalize_path(FIXTURES + "stream_schema.jsonl")
	var provider := _provider_with_fake_cli(
			"printf '%%s\\n' \"$@\" > \"%s/args.txt\"\nwhile IFS= read -r line; do printf '%%s\\n' \"$line\"; sleep 0.02; done < \"%s\""
			% [_dir, fixture])
	var partials: Array[String] = []
	var finished := [false]
	var partials_before_end := [0]
	var on_partial := func(text: String) -> void:
		partials.append(text)
		if not finished[0]:
			partials_before_end[0] = partials.size()
	var result: AiResult = await provider.request("s", "m", AiProvider.TIER_SMART, STREAM_SCHEMA, 10.0, on_partial)
	finished[0] = true
	assert_true(result.ok, str(result))
	var args := FileAccess.get_file_as_string(_dir.path_join("args.txt")).split("\n")
	assert_eq(args[args.find("--output-format") + 1], "stream-json")
	assert_gt(partials.size(), 5, "partials arrived as the CLI printed them")
	assert_eq(partials_before_end[0], partials.size(), "all of them before the result")
	assert_eq(JSON.parse_string(partials[-1]), result.json)
	assert_string_contains(result.json.speech, "Hearth & Hollow")


## The API sends its pieces in bursts (#558): the start of the speech must show
## after the first burst, however few updates there are.
func test_a_reply_that_comes_in_two_bursts_shows_its_start_after_the_first() -> void:
	var fixture := ProjectSettings.globalize_path(FIXTURES + "stream_schema.jsonl")
	# The second burst comes only once the test has seen the first.
	var provider := _provider_with_fake_cli(
			"head -n 30 \"%s\"\nwhile [ ! -e \"%s/go\" ]; do sleep 0.02; done\ntail -n +31 \"%s\"" % [fixture, _dir, fixture])
	var partials: Array[String] = []
	var box := {"result": null}
	var run := func() -> void:
		box.result = await provider.request("s", "m", AiProvider.TIER_SMART, STREAM_SCHEMA, 10.0,
				func(text: String) -> void: partials.append(text))
	run.call()
	await wait_until(func() -> bool:
		return not partials.is_empty() and NpcBrain.partial_speech(partials[-1]) != "", 5.0, "the first burst")
	assert_null(box.result, "the reply is not done")
	var start := NpcBrain.partial_speech(partials[-1]) if not partials.is_empty() else ""
	assert_ne(start, "", "its first words are there")
	FileAccess.open(_dir.path_join("go"), FileAccess.WRITE).close()
	await wait_until(func() -> bool: return box.result != null, 5.0, "the reply")
	assert_true(box.result != null and box.result.ok, str(box.result))
	if box.result != null and box.result.ok:
		assert_true(box.result.json.speech.begins_with(start) and box.result.json.speech != start, "a part of it: " + start)


# --- the process after its reply (#565) --------------------------------------

## A stand-in that prints [param fixture] and then runs [param after]. Its pid is in
## the name of a file, <pid>.pid; "exec" keeps the pid the script's own.
func _provider_that_stays(fixture: String, after: String) -> ClaudeCliProvider:
	return _provider_with_fake_cli("echo $$ > \"%s/$$.pid\"\ncat \"%s\"\n%s"
			% [_dir, ProjectSettings.globalize_path(FIXTURES + fixture), after])


## The pids of the stand-ins that have started, and of those still there. A
## process that has ended but was not reaped still counts.
func _pids(alive_only := false) -> Array:
	var pids := Array(DirAccess.get_files_at(_dir)).filter(func(file: String) -> bool:
		return file.ends_with(".pid")).map(func(file: String) -> int: return int(file))
	return pids.filter(func(pid: int) -> bool:
		return not alive_only or DirAccess.dir_exists_absolute("/proc/%d" % pid))


func _ask_streaming(provider: ClaudeCliProvider, timeout_sec := 10.0) -> AiResult:
	return await provider.request("s", "m", AiProvider.TIER_SMART, STREAM_SCHEMA, timeout_sec,
			func(_text: String) -> void: pass)


func test_the_reply_is_there_before_the_process_has_exited() -> void:
	# It stays until the test lets it go, so this can't pass by being quick.
	var wait := "while [ ! -e \"%s/go\" ]; do sleep 0.02; done" % _dir
	var provider := _provider_that_stays("stream_schema.jsonl", wait)
	var result := await _ask_streaming(provider)
	assert_true(result.ok, str(result))
	assert_string_contains(result.json.speech, "Hearth & Hollow")
	assert_eq(provider.pending_count(), 0)
	assert_eq(_pids(true).size(), 1, "the process is still there")
	FileAccess.open(_dir.path_join("go"), FileAccess.WRITE).close()
	assert_true(await wait_until(func() -> bool: return _pids(true).is_empty(), 5.0), "it ends by itself, and is reaped")
	assert_true(await wait_until(func() -> bool: return provider._ending.is_empty(), 5.0), "and so is its thread")


func test_a_reply_without_streaming_does_not_wait_for_the_exit_either() -> void:
	var provider := _provider_that_stays("success_schema.json", "exec sleep 30")
	var result: AiResult = await provider.request("s", "m", AiProvider.TIER_FAST, SCHEMA, 10.0)
	assert_true(result.ok, str(result))
	assert_eq(result.json, {"answer": 5.0})
	assert_eq(_pids(true).size(), 1, "the process is still there")


func test_a_bad_exit_after_the_reply_does_not_undo_it() -> void:
	var provider := _provider_that_stays("stream_schema.jsonl", "echo 'broke at the end' >&2\nexit 3")
	var result := await _ask_streaming(provider)
	assert_true(result.ok, str(result))
	assert_true(await wait_until(func() -> bool: return provider._ending.is_empty(), 5.0), "the process is cleared away")


func test_an_error_in_the_envelope_is_reported_before_the_exit() -> void:
	var provider := _provider_that_stays("error_unknown_model.json", "exec sleep 30")
	var result := await _ask_streaming(provider)
	assert_false(result.ok)
	assert_string_contains(result.error, "API status 404")
	assert_eq(_pids(true).size(), 1, "the process is still there")


func test_a_process_that_stays_after_its_reply_is_killed_at_the_timeout() -> void:
	var provider := _provider_that_stays("stream_schema.jsonl", "exec sleep 30")
	var start := Time.get_ticks_msec()
	var result := await _ask_streaming(provider, 1.5)
	assert_true(result.ok, str(result))
	assert_true(await wait_until(func() -> bool: return _pids(true).is_empty(), 10.0), "it was killed")
	assert_gt(Time.get_ticks_msec() - start, 1400, "not before the timeout")
	assert_true(await wait_until(func() -> bool: return provider._ending.is_empty(), 5.0), "its thread is joined")


func test_no_process_outlives_the_provider() -> void:
	var provider := _provider_that_stays("stream_schema.jsonl", "exec sleep 30")
	var result := await _ask_streaming(provider, 60.0)
	assert_true(result.ok, str(result))
	assert_eq(_pids(true).size(), 1, "the process is still there")
	remove_child(provider)  # As when the game quits.
	assert_eq(_pids(true), [], "killed at once")


func test_processes_that_are_ending_hold_up_no_request_and_do_not_pile_up() -> void:
	var provider := _provider_that_stays("stream_schema.jsonl", "exec sleep 30")
	provider.max_concurrent = 1
	for i in 3:
		var result := await _ask_streaming(provider, 20.0)
		assert_true(result.ok, "request %d: %s" % [i, result])
	assert_eq(_pids().size(), 3, "each request had its process")
	assert_true(await wait_until(func() -> bool: return _pids(true).size() == 1, 5.0), "only max_concurrent stay")


func test_no_streaming_without_a_partial_callback_or_when_turned_off() -> void:
	var fixture := ProjectSettings.globalize_path(FIXTURES + "success_schema.json")
	var provider := _provider_with_fake_cli(
			"printf '%%s\\n' \"$@\" > \"%s/args.txt\"\ncat \"%s\"" % [_dir, fixture])
	var result: AiResult = await provider.request("s", "m", AiProvider.TIER_SMART, SCHEMA, 10.0)
	assert_true(result.ok, str(result))
	var args := FileAccess.get_file_as_string(_dir.path_join("args.txt")).split("\n")
	assert_eq(args[args.find("--output-format") + 1], "json")
	provider.streaming = false
	result = await provider.request("s", "m", AiProvider.TIER_SMART, SCHEMA, 10.0, func(_t: String) -> void: pass)
	assert_true(result.ok, str(result))
	args = FileAccess.get_file_as_string(_dir.path_join("args.txt")).split("\n")
	assert_eq(args[args.find("--output-format") + 1], "json")
