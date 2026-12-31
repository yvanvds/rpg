extends Logger
## Hears every error of the engine and of the scripts while a tool walks through the world, so that the walk fails on it (#530; docs/design/world-building.md, "The towns"):
## the player gets everywhere in a house whose walls are not drawn too. Warnings don't count.
##
##     var errors := EngineErrors.listen()
##     ...
##     var problem := errors.problem()    # "" when there was none

## How the engine says that the memory of the graphics card is full: VK_ERROR_OUT_OF_DEVICE_MEMORY. What it can't make then is missing for good, and gives errors as if the model were broken: a number of
## corners that is no multiple of 3, a vertex_array that is null.
const FULL_CARD := "VkResult error -2)"
## Of the errors from so many places [method problem] says what they are.
const NAMED := 5

## By the place in the engine where they come from, in the order in which they first came: what the first one said, for others from there differ only in their numbers, and how many there were.
var _said: Dictionary[String, String] = {}
var _times: Dictionary[String, int] = {}
var _is_full := false
## Errors come from any thread.
var _lock := Mutex.new()


static func listen() -> RefCounted:
	var errors := new()
	OS.add_logger(errors)
	return errors


# Nothing here may print: that would come back here.
func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
	if error_type == ERROR_TYPE_WARNING:
		return
	var said := rationale if not rationale.is_empty() else code
	var place := "%s (%s:%d)" % [function, file, line]
	_lock.lock()
	_said.get_or_add(place, said)
	_times[place] = _times.get(place, 0) + 1
	_is_full = _is_full or said.contains(FULL_CARD)
	_lock.unlock()


## Each place that errors came from since [method forget], in the order in which they first came: {"times", "said", "at"}.
func heard() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	_lock.lock()
	for place: String in _times:
		found.append({"times": _times[place], "said": _said[place], "at": place})
	_lock.unlock()
	return found


## Whether one of them said that the memory of the graphics card was full.
func was_card_full() -> bool:
	_lock.lock()
	var is_full := _is_full
	_lock.unlock()
	return is_full


## Begins anew, as if there had been none.
func forget() -> void:
	_lock.lock()
	_said.clear()
	_times.clear()
	_is_full = false
	_lock.unlock()


## What went wrong, in some lines, or "".
func problem() -> String:
	_lock.lock()
	var texts := _said.duplicate()
	var times := _times.duplicate()
	var is_full := _is_full
	_lock.unlock()
	if times.is_empty():
		return ""
	var many := 0
	for place: String in times:
		many += times[place]
	var lines := PackedStringArray()
	if is_full:
		lines.append("the memory of the graphics card was full (VkResult error -2), so this says nothing about the models: draw one world at a time (nvidia-smi shows what else is on the card), and walk again")
	lines.append("the engine gave %d errors, the first of them:" % many)
	for place: String in times.keys().slice(0, NAMED):
		lines.append("    %d times: %s, at %s" % [times[place], texts[place], place])
	return "\n".join(lines)
