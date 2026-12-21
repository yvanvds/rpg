extends GutHookScript
## GUT pre-run hook for tools/run_tests.py (gate 2, #233): writes how long
## each test script took, from when GUT starts it to when it ends, to the file
## $RPG_GATE2_TIMES names, one "<seconds>\t<res:// path>" line per script (or
## per inner test class), as each one ends. It does nothing when that is unset.
##
## The JUnit results count only the time spent in the tests themselves, not in
## before_all() and after_all(), where a script may build every hairstyle in
## Blender or load the village once for all its tests. The times run_tests.py
## printed, and its SECONDS list taken from them, left that out: in #233,
## test_build_hair.gd took 196 s, 41 s of them in its tests.

const ENV := "RPG_GATE2_TIMES"

var _file: FileAccess
var _script := ""
var _started := 0


func run() -> void:
	var path := OS.get_environment(ENV)
	if path == "":
		return
	_file = FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		gut.logger.error("%s: cannot write %s (%s)" % [ENV, path, error_string(FileAccess.get_open_error())])
		return
	gut.start_script.connect(_start)
	# A script GUT skips (should_skip_script) ends without end_script: the
	# next start, or the end of the run, ends it.
	gut.end_script.connect(_end)
	gut.end_run.connect(_end)


func _start(collected: Object) -> void:
	_end()
	_script = collected.path
	_started = Time.get_ticks_usec()


func _end() -> void:
	if _script == "":
		return
	_file.store_line("%.3f\t%s" % [(Time.get_ticks_usec() - _started) / 1000000.0, _script])
	_file.flush()
	_script = ""
