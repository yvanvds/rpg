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
## [b]Isolation.[/b] The runtime AI must not see this repo's CLAUDE.md or
## settings. The process runs in a neutral working dir ([member sandbox_dir],
## user://ai_sandbox/ by default) with stdin from /dev/null, launched through
## [code]/bin/sh -c 'cd "$1" && shift && exec "$@" </dev/null'[/code]
## (OS.execute has no working-dir argument; [code]exec[/code] keeps the pid the
## CLI's own, so a timeout can kill it). Without the /dev/null redirect
## `claude -p` waits 3 s for stdin data on every call.
##
## What was found empirically (Claude Code 2.1.346, Dec 2026):
## - A CLAUDE.md in the working dir or any parent IS loaded by default, even
##   with [code]--system-prompt[/code]. [code]--setting-sources ""[/code] stops
##   it (so does [code]user[/code]; [code]project[/code] lets it through).
##   tests/test_claude_cli_live.gd checks this on every local run.
## - CLAUDE.md files under /tmp are never loaded, whatever the flags, so an
##   isolation test placed there would pass vacuously. The live test uses
##   user:// (under $HOME) instead.
## - User-level ~/.claude/CLAUDE.md: NOT verified. The owner's machine has no
##   such file, and testing it would mean writing the owner's global Claude
##   config or copying their login, neither of which an unattended run should
##   do. By the CLI's own semantics it belongs to the "user" setting source,
##   which [code]--setting-sources ""[/code] excludes. Tracked in issue #19;
##   see docs/DESIGN.md, "Runtime AI providers".
##
## [b]Limits.[/b] The message and system prompt go on the command line, so
## each must stay under Linux's 128 KiB per-argument limit. stdout is read to
## the end before stderr, so a CLI writing over ~64 KiB to stderr would stall
## until the timeout kills it.
##
## Future optimisation: one long-lived `claude` process per tier with
## [code]--input-format stream-json[/code] would skip the per-call start-up
## cost, and [code]--output-format stream-json --include-partial-messages[/code]
## would feed [signal AiProvider.partial_text] for streamed dialogue. Not done
## yet: more complex than one process per call.

const SETTING_MODEL_PREFIX := "rpg/ai/models/"
const DEFAULT_MODELS := {TIER_FAST: "haiku", TIER_SMART: "sonnet"}
const DEFAULT_SANDBOX_DIR := "user://ai_sandbox"
const SHELL := "/bin/sh"
const EXECUTE_ANY := FileAccess.UNIX_EXECUTE_OWNER | FileAccess.UNIX_EXECUTE_GROUP \
		| FileAccess.UNIX_EXECUTE_OTHER
const LAUNCH_SCRIPT := "cd \"$1\" && shift && exec \"$@\" </dev/null"

## CLI model alias per tier.
var models := DEFAULT_MODELS.duplicate()
## Working dir for the CLI; a user:// path or an absolute path.
var sandbox_dir := DEFAULT_SANDBOX_DIR
## Name of the CLI executable, looked up on [member path_env].
var cli_name := "claude"
## The PATH to search; defaults to the game's own PATH.
var path_env := OS.get_environment("PATH")

var _cli_path := ""
var _reported_missing := false
## Threads of killed processes, joined once they finish.
var _reaping: Array[Thread] = []


## Reads the tier-to-model mapping from ProjectSettings
## ("rpg/ai/models/fast", "rpg/ai/models/smart").
func load_settings() -> void:
	for tier in TIERS:
		models[tier] = str(ProjectSettings.get_setting(SETTING_MODEL_PREFIX + tier, DEFAULT_MODELS[tier]))


## The CLI's arguments for one request (without the launcher).
static func build_cli_args(model: String, system_prompt: String, user_message: String,
		schema := {}) -> PackedStringArray:
	var args := PackedStringArray([
		"-p",
		"--output-format", "json",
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
## [param cli_args] inside [param work_dir], with stdin from /dev/null.
static func build_launch_args(cli_path: String, work_dir: String,
		cli_args: PackedStringArray) -> PackedStringArray:
	var args := PackedStringArray(["-c", LAUNCH_SCRIPT, "sh", work_dir, cli_path])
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


## Turns the CLI's stdout, exit code and stderr into an AiResult. Pure: no
## process or file access.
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
	if exit_code != 0:
		return AiResult.failure("claude exited with code %d: %s" % [exit_code, stderr_line], reply)

	var structured: Variant = envelope.get("structured_output")
	return _result_from_reply(reply, schema, structured)


func _start_job(job: AiJob) -> AiResult:
	if _cli_path == "":
		_cli_path = find_executable(cli_name, path_env)
	if _cli_path == "":
		var message := "the `%s` CLI is not on PATH; install Claude Code to use the runtime AI" % cli_name
		if not _reported_missing:
			_reported_missing = true
			push_warning(message)
		return AiResult.failure(message)

	var work_dir := ProjectSettings.globalize_path(sandbox_dir)
	if DirAccess.make_dir_recursive_absolute(work_dir) != OK:
		return AiResult.failure("cannot create the AI sandbox dir %s" % work_dir)

	var cli_args := build_cli_args(models.get(job.tier, ""), job.system_prompt,
			job.user_message, job.schema)
	var proc := OS.execute_with_pipe(SHELL, build_launch_args(_cli_path, work_dir, cli_args), true)
	if proc.is_empty():
		return AiResult.failure("could not start %s" % _cli_path)

	var output := {"stdout": PackedByteArray(), "stderr": PackedByteArray()}
	var thread := Thread.new()
	thread.start(_read_pipes.bind(proc.stdio, proc.stderr, output))
	job.data = {"pid": proc.pid, "thread": thread, "output": output}
	return null


func _poll_job(job: AiJob) -> AiResult:
	var thread: Thread = job.data["thread"]
	if thread.is_alive():
		return null
	var pid: int = job.data["pid"]
	if OS.is_process_running(pid):
		return null  # pipes closed, process not reaped yet
	thread.wait_to_finish()
	var output: Dictionary = job.data["output"]
	return parse_output(output.stdout.get_string_from_utf8(), OS.get_process_exit_code(pid),
			output.stderr.get_string_from_utf8(), job.schema)


func _cancel_job(job: AiJob) -> void:
	var pid: int = job.data.get("pid", 0)
	if pid > 0 and OS.is_process_running(pid):
		OS.kill(pid)
	var thread: Thread = job.data.get("thread")
	if thread != null:
		_reaping.append(thread)


func _process(delta: float) -> void:
	super(delta)
	for thread in _reaping.duplicate():
		if not thread.is_alive():
			thread.wait_to_finish()
			_reaping.erase(thread)


func _exit_tree() -> void:
	super()
	# Killed processes close their pipes, so these joins return quickly.
	for thread in _reaping:
		thread.wait_to_finish()
	_reaping.clear()


## Worker thread: reads both pipes to the end, then closes them.
static func _read_pipes(stdio: FileAccess, stderr: FileAccess, output: Dictionary) -> void:
	output.stdout = _read_all(stdio)
	output.stderr = _read_all(stderr)
	stdio.close()
	stderr.close()


static func _read_all(pipe: FileAccess) -> PackedByteArray:
	var data := PackedByteArray()
	while true:
		var chunk := pipe.get_buffer(65536)
		if chunk.is_empty():
			break
		data.append_array(chunk)
	return data
