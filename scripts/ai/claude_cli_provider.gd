class_name ClaudeCliProvider
extends AiProvider
## Runtime AI provider that drives the local Claude Code CLI (`claude -p`).
##
## Each request spawns one `claude -p` process with OS.execute_with_pipe, so
## spawning returns at once; a worker Thread per process reads its output, and
## [method _poll_job] collects the result on the main thread. The game loop
## never waits on the CLI.
##
## [b]Flags[/b] (checked against Claude Code 2.1.x):
## - [code]-p --output-format json[/code]: one JSON envelope on stdout.
## - [code]--model <alias>[/code]: from the tier (see [member models]).
## - [code]--system-prompt <text>[/code]: replaces Claude Code's own prompt.
## - [code]--tools ""[/code]: no tools, so the model can only answer.
## - [code]--json-schema <schema>[/code]: structured output, when a schema is given.
## - [code]--no-session-persistence[/code]: nothing saved to ~/.claude.
## - [code]--strict-mcp-config[/code] with no [code]--mcp-config[/code]: no MCP servers.
## - [code]--setting-sources ""[/code]: no user, project or local settings.
## - [code]--[/code] before the message, so a message starting with "-" is not
##   read as a flag. (It also stops the variadic [code]--tools[/code] from
##   swallowing it.)
## Never [code]--bare[/code]: it turns off OAuth, and the owner logs in with a
## Claude subscription, not an API key.
##
## [b]Working dir.[/b] The CLI names its working dir in every request, and that
## can change what the model answers (#185). So it is [constant WORK_DIR], the
## same path for every player, which tells the model nothing about them (#188).
## It exists on every Linux system, and only root can put a file in it or in /,
## its only parent. Not / itself: there the smart tier named an unknown item in
## nearly twice as many quest offers (docs/design/runtime-ai.md, "Runtime AI
## providers"). The process is launched through [constant LAUNCH_SCRIPT]:
## OS.execute has no working-dir or environment argument, and [code]exec[/code]
## keeps the pid the CLI's own, so a timeout can kill it. Without stdin from
## /dev/null `claude -p` waits 3 s for stdin data on every call.
##
## [b]Isolation.[/b] The runtime AI must not see this repo's CLAUDE.md, or any
## other instructions, settings or memory of the player's own Claude Code. What
## the CLI sends was recorded with a local server in place of the API (Claude
## Code 2.1.353, #188); tests/test_claude_cli_live.gd repeats it on every local
## run:
## - By default it loads a CLAUDE.md in the working dir or a parent, the user's
##   ~/.claude/CLAUDE.md, and the hooks in user and project settings, even with
##   [code]--system-prompt[/code]. [code]--setting-sources ""[/code] stops all
##   of these.
## - It does not stop the CLI's auto memory for the working dir
##   (~/.claude/projects/<dir>/memory/MEMORY.md): a player who has used Claude
##   Code in the same dir has one. CLAUDE_CODE_DISABLE_AUTO_MEMORY=1 does.
## - CLAUDE.md files under /tmp are never loaded, whatever the flags, so an
##   isolation test placed there would pass vacuously. The live test uses
##   user:// (under $HOME) instead. One in / itself isn't loaded either.
##
## [b]Limits.[/b] The message and system prompt go on the command line, so
## each must stay under Linux's 128 KiB per-argument limit. stdout is read to
## the end before stderr, so a CLI writing over ~64 KiB to stderr would stall
## until the timeout kills it.
##
## [b]Streaming.[/b] When a request passes an [code]on_partial[/code] callable
## (see AiProvider.request) and [member streaming] is on, the CLI runs with
## [code]--output-format stream-json --verbose --include-partial-messages[/code]
## instead: one JSON event per line. The reader thread hands the bytes over as
## they arrive, and [method _poll_job] turns the lines into partial replies
## ([method parse_stream_line]). With a schema, the CLI delivers the reply as
## a [code]StructuredOutput[/code] tool call, so the partials are the tool
## input's JSON as it grows ([code]input_json_delta[/code] events); without
## one, the reply text ([code]text_delta[/code]). The last line is a
## [code]"type": "result"[/code] envelope, the same as the one
## [code]--output-format json[/code] prints, and it makes the final result.
## [code]--verbose[/code] is required with stream-json in print mode.
##
## [b]The end of a request.[/b] The CLI stays alive for about 0.7 s after it has
## printed its envelope, so a request is done when that line is there, not when
## the process has exited (#565). The process ends by itself ([member _ending])
## and doesn't count against [member AiProvider.max_concurrent], or the next
## turn of a talk could have to wait for it. It is killed when it is still there
## at the request's timeout, when more than [member AiProvider.max_concurrent]
## of them are still ending (the oldest goes), and when the provider leaves the
## tree, so none outlives the game. An envelope without an error is the whole
## reply, so it counts whatever the exit code is; a bad one gives a warning.
##
## Future optimisation: one long-lived `claude` process per tier with
## [code]--input-format stream-json[/code] would skip the per-call start-up
## cost. Not done yet: more complex than one process per call.

const SETTING_MODEL_PREFIX := "rpg/ai/models/"
const SETTING_STREAM := "rpg/ai/stream"
const DEFAULT_MODELS := {TIER_FAST: "haiku", TIER_SMART: "sonnet"}
## Where the CLI runs; see "Working dir" above before changing it.
const WORK_DIR := "/usr"
const SHELL := "/bin/sh"
const EXECUTE_ANY := FileAccess.UNIX_EXECUTE_OWNER | FileAccess.UNIX_EXECUTE_GROUP \
		| FileAccess.UNIX_EXECUTE_OTHER
const LAUNCH_SCRIPT := "cd \"$1\" && shift && export CLAUDE_CODE_DISABLE_AUTO_MEMORY=1 && exec \"$@\" </dev/null"

## CLI model alias per tier.
var models := DEFAULT_MODELS.duplicate()
## Working dir for the CLI: an absolute path to an existing dir. Only tests
## change it.
var work_dir := WORK_DIR
## Name of the CLI executable, looked up on [member path_env].
var cli_name := "claude"
## The PATH to search; defaults to the game's own PATH.
var path_env := OS.get_environment("PATH")
## Stream replies to requests that ask for partials (see the class description).
var streaming := true

var _cli_path := ""
var _reported_missing := false
## Processes whose request is over, oldest first: {pid, thread, output, until,
## replied}. "pid" is 0 once it was killed, "until" is when it will be, in
## Time.get_ticks_msec(), and "replied" is whether its envelope had no error.
## The threads are joined once they finish.
var _ending: Array[Dictionary] = []


## Reads the tier-to-model mapping ("rpg/ai/models/fast",
## "rpg/ai/models/smart") and whether to stream ("rpg/ai/stream") from
## ProjectSettings.
func load_settings() -> void:
	for tier in TIERS:
		models[tier] = str(ProjectSettings.get_setting(SETTING_MODEL_PREFIX + tier, DEFAULT_MODELS[tier]))
	streaming = bool(ProjectSettings.get_setting(SETTING_STREAM, true))


## The CLI's arguments for one request (without the launcher). With
## [param stream], the output is a stream of JSON events (stream-json).
static func build_cli_args(model: String, system_prompt: String, user_message: String,
		schema := {}, stream := false) -> PackedStringArray:
	var args := PackedStringArray(["-p"])
	if stream:
		args.append_array(["--output-format", "stream-json", "--verbose", "--include-partial-messages"])
	else:
		args.append_array(["--output-format", "json"])
	args.append_array([
		"--model", model,
		"--system-prompt", system_prompt,
		"--tools", "",
		"--no-session-persistence",
		"--strict-mcp-config",
		"--setting-sources", "",
	])
	if not schema.is_empty():
		args.append_array(["--json-schema", JSON.stringify(schema)])
	args.append_array(["--", user_message])
	return args


## The argument list for [constant SHELL] that runs [param cli_path] with
## [param cli_args] inside [param dir], with stdin from /dev/null.
static func build_launch_args(cli_path: String, dir: String,
		cli_args: PackedStringArray) -> PackedStringArray:
	var args := PackedStringArray(["-c", LAUNCH_SCRIPT, "sh", dir, cli_path])
	args.append_array(cli_args)
	return args


## The full path of executable [param name] in the ':'-separated
## [param path] list, or "" if it is not there.
static func find_executable(name: String, path: String) -> String:
	for dir in path.split(":", false):
		var candidate := dir.path_join(name)
		if FileAccess.file_exists(candidate) \
				and FileAccess.get_unix_permissions(candidate) & EXECUTE_ANY != 0:
			return candidate
	return ""


## Turns the CLI's stdout, exit code and stderr into an AiResult. The exit code
## and stderr only matter when stdout is not an envelope: one without an error is
## the whole reply, however the process ended after it. Pure: no process or file
## access.
static func parse_output(stdout: String, exit_code: int, stderr: String,
		schema := {}) -> AiResult:
	var stderr_line := stderr.strip_edges().get_slice("\n", 0)
	var json := JSON.new()
	if stdout.strip_edges() == "" or json.parse(stdout) != OK or not json.data is Dictionary:
		var why := "claude exited with code %d" % exit_code if exit_code != 0 \
				else "claude printed no JSON result"
		if stderr_line != "":
			why += ": " + stderr_line
		return AiResult.failure(why)

	var envelope: Dictionary = json.data
	var reply := str(envelope.get("result", ""))
	if envelope.get("is_error", false) or envelope.get("subtype", "success") != "success":
		var why := "claude reported an error"
		if envelope.get("api_error_status") != null:
			why += " (API status %s)" % str(envelope.api_error_status)
		if reply != "":
			why += ": " + reply
		return AiResult.failure(why)

	var structured: Variant = envelope.get("structured_output")
	return _result_from_reply(reply, schema, structured)


## Reads one line of stream-json output into [param state], a Dictionary the
## caller keeps per request (start it empty). Afterwards
## [code]state.partial[/code] is the reply so far (with [param has_schema]
## the structured output's JSON text, otherwise the reply text) and
## [code]state.result[/code] the line of the final "result" envelope, once
## it has come. Returns true when [code]state.partial[/code] grew. Pure.
static func parse_stream_line(line: String, has_schema: bool, state: Dictionary) -> bool:
	if not state.has("partial"):
		state.partial = ""
		state.result = ""
	var json := JSON.new()
	if line.strip_edges() == "" or json.parse(line) != OK or not json.data is Dictionary:
		return false
	var data: Dictionary = json.data
	if data.get("type") == "result":
		state.result = line
		return false
	if data.get("type") != "stream_event" or not data.get("event") is Dictionary:
		return false
	var event: Dictionary = data.event
	match event.get("type"):
		"content_block_start":
			# A second structured-output call (after a rejected first one)
			# starts the reply over.
			var block: Variant = event.get("content_block")
			if has_schema and block is Dictionary and block.get("type") == "tool_use" and state.partial != "":
				state.partial = ""
		"content_block_delta":
			var delta: Variant = event.get("delta")
			if not delta is Dictionary:
				return false
			var piece := ""
			if has_schema and delta.get("type") == "input_json_delta":
				piece = str(delta.get("partial_json", ""))
			elif not has_schema and delta.get("type") == "text_delta":
				piece = str(delta.get("text", ""))
			if piece != "":
				state.partial += piece
				return true
	return false


func _start_job(job: AiJob) -> AiResult:
	if _cli_path == "":
		_cli_path = find_executable(cli_name, path_env)
	if _cli_path == "":
		var message := "the `%s` CLI is not on PATH; install Claude Code to use the runtime AI" % cli_name
		if not _reported_missing:
			_reported_missing = true
			push_warning(message)
		return AiResult.failure(message)

	var stream := streaming and job.on_partial.is_valid()
	var cli_args := build_cli_args(models.get(job.tier, ""), job.system_prompt,
			job.user_message, job.schema, stream)
	var proc := OS.execute_with_pipe(SHELL, build_launch_args(_cli_path, work_dir, cli_args), true)
	if proc.is_empty():
		return AiResult.failure("could not start %s" % _cli_path)

	var output := {"stdout": PackedByteArray(), "stderr": PackedByteArray(), "mutex": Mutex.new()}
	var thread := Thread.new()
	thread.start(_read_pipes.bind(proc.stdio, proc.stderr, output))
	job.data = {"pid": proc.pid, "thread": thread, "output": output, "stream": stream,
			"read": 0, "line": PackedByteArray(), "state": {}}
	return null


func _poll_job(job: AiJob) -> AiResult:
	_read_stream(job)
	var envelope: String = job.data["state"].get("result", "")
	if envelope != "":
		_ending.append(_end_of(job, not JSON.parse_string(envelope).get("is_error", false)))
		return parse_output(envelope, 0, "", job.schema)
	var thread: Thread = job.data["thread"]
	if thread.is_alive():
		return null
	var pid: int = job.data["pid"]
	if OS.is_process_running(pid):
		return null  # pipes closed, process not reaped yet
	thread.wait_to_finish()
	var output: Dictionary = job.data["output"]
	var stdout: String = output.stdout.get_string_from_utf8()
	if job.data["stream"]:
		_read_stream(job, true)
		stdout = job.data["state"].get("result", "")
	return parse_output(stdout, OS.get_process_exit_code(pid),
			output.stderr.get_string_from_utf8(), job.schema)


## Parses the lines that have arrived since the last call and passes the reply so
## far on. Without streaming there is only one line, the envelope.
## [param flush]: the output is complete, so a last line without a newline counts
## too.
func _read_stream(job: AiJob, flush := false) -> void:
	var output: Dictionary = job.data["output"]
	var mutex: Mutex = output.mutex
	mutex.lock()
	var stdout: PackedByteArray = output.stdout
	var fresh := stdout.slice(job.data["read"])
	job.data["read"] = stdout.size()
	mutex.unlock()
	var pending: PackedByteArray = job.data["line"]
	pending.append_array(fresh)
	var state: Dictionary = job.data["state"]
	var grew := false
	var start := 0
	while true:
		var end := pending.find(10, start)  # '\n'
		if end == -1:
			break
		grew = parse_stream_line(pending.slice(start, end).get_string_from_utf8(),
				not job.schema.is_empty(), state) or grew
		start = end + 1
	pending = pending.slice(start)
	if flush and not pending.is_empty():
		grew = parse_stream_line(pending.get_string_from_utf8(), not job.schema.is_empty(), state) or grew
		pending = PackedByteArray()
	job.data["line"] = pending
	if grew:
		_emit_partial(job, state.partial)


func _cancel_job(job: AiJob) -> void:
	var ending := _end_of(job, false)
	_kill(ending)
	_ending.append(ending)


## The entry for [member _ending] of a job that is over while its process may
## still be there.
func _end_of(job: AiJob, replied: bool) -> Dictionary:
	return {"pid": job.data["pid"], "thread": job.data["thread"], "output": job.data["output"],
			"until": job.started_msec + int(job.timeout_sec * 1000.0), "replied": replied}


func _kill(ending: Dictionary) -> void:
	if ending.pid > 0 and OS.is_process_running(ending.pid):
		OS.kill(ending.pid)
	ending.pid = 0


func _process(delta: float) -> void:
	super(delta)
	var still_running := 0
	for i in range(_ending.size() - 1, -1, -1):  # The newest first: when there are too many, the oldest go.
		var ending := _ending[i]
		if ending.pid > 0 and OS.is_process_running(ending.pid):
			still_running += 1
			if still_running > max_concurrent or Time.get_ticks_msec() > ending.until:
				_kill(ending)
			continue
		if ending.thread.is_alive():
			continue
		ending.thread.wait_to_finish()
		_ending.remove_at(i)
		var code := OS.get_process_exit_code(ending.pid) if ending.pid > 0 else 0
		if code != 0 and ending.replied:
			push_warning("claude exited with code %d after its reply: %s" % [code,
					ending.output.stderr.get_string_from_utf8().strip_edges().get_slice("\n", 0)])


func _exit_tree() -> void:
	super()
	# Killed processes close their pipes, so these joins return quickly.
	for ending in _ending:
		_kill(ending)
	for ending in _ending:
		ending.thread.wait_to_finish()
	_ending.clear()


## Worker thread: reads both pipes to the end, then closes them. stdout is
## handed over as it arrives (under [code]output.mutex[/code]), for streaming.
static func _read_pipes(stdio: FileAccess, stderr: FileAccess, output: Dictionary) -> void:
	var mutex: Mutex = output.mutex
	while true:
		var chunk := stdio.get_buffer(65536)  # Returns what is there, or waits.
		if chunk.is_empty():
			break
		mutex.lock()
		var stdout: PackedByteArray = output.stdout
		stdout.append_array(chunk)
		output.stdout = stdout
		mutex.unlock()
	var err := PackedByteArray()
	while true:
		var chunk := stderr.get_buffer(65536)
		if chunk.is_empty():
			break
		err.append_array(chunk)
	stdio.close()
	stderr.close()
	mutex.lock()
	output.stderr = err
	mutex.unlock()
