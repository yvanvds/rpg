class_name LlmTest
extends GutTest
## Base class for tests that need the real `claude` CLI (the runtime AI).
##
## Extend this instead of GutTest. The whole script is skipped when `claude` is
## not on PATH, or when the RPG_SKIP_LLM_TESTS environment variable is set to
## anything other than "" or "0" (CI sets it to "1").
##
## The file name has no "test_" prefix, so GUT does not run it as a test.

const SKIP_ENV_VAR := "RPG_SKIP_LLM_TESTS"
const CLI_NAME := "claude"


## GUT hook: return a reason string to skip the script, or false to run it.
func should_skip_script():
	var reason := skip_reason(OS.get_environment(SKIP_ENV_VAR), OS.get_environment("PATH"))
	return reason if reason != "" else false


## Why LLM tests should be skipped, or "" if they should run.
static func skip_reason(skip_env: String, path_env: String) -> String:
	if skip_env != "" and skip_env != "0":
		return "%s=%s" % [SKIP_ENV_VAR, skip_env]
	if not is_on_path(CLI_NAME, path_env):
		return "`%s` is not on PATH" % CLI_NAME
	return ""


## True if an executable file called [param name] is in one of the
## ':'-separated directories of [param path_env].
static func is_on_path(name: String, path_env: String) -> bool:
	for dir in path_env.split(":", false):
		var candidate := dir.path_join(name)
		if FileAccess.file_exists(candidate) and _is_executable(candidate):
			return true
	return false


static func _is_executable(file: String) -> bool:
	var perms := FileAccess.get_unix_permissions(file)
	return perms & (FileAccess.UNIX_EXECUTE_OWNER | FileAccess.UNIX_EXECUTE_GROUP | FileAccess.UNIX_EXECUTE_OTHER) != 0
