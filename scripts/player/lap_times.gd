class_name LapTimes
extends RefCounted
## The times of the laps that the player ran by a gnome's clock ([LapClock], #580; docs/design/plots.md, "The gnome's clock"): of each track the last one and the best, in seconds. It is a section of the save ("laps",
## [PlayerSave]), so a clock that one comes back to still knows them.

signal changed(track: String)

## By the id of a track: {"last", "best"}.
var _times: Dictionary[String, Dictionary] = {}


## Writes down a lap of [param seconds] on [param track], and says whether it is the best there so far.
func add(track: String, seconds: float) -> bool:
	var is_best := not _times.has(track) or seconds < best(track)
	_times[track] = {"last": seconds, "best": seconds if is_best else best(track)}
	changed.emit(track)
	return is_best


## Seconds, or NAN when none was run there.
func last(track: String) -> float:
	return _times[track].last if _times.has(track) else NAN


func best(track: String) -> float:
	return _times[track].best if _times.has(track) else NAN


func to_dict() -> Dictionary:
	return _times.duplicate(true)


## Takes back what [method to_dict] gave. What is no time is left out.
func load_dict(data: Dictionary) -> void:
	_times.clear()
	for track: String in data:
		var one: Variant = data[track]
		if one is Dictionary and _is_time(one.get("best")):
			_times[track] = {"last": float(one.last) if _is_time(one.get("last")) else float(one.best), "best": float(one.best)}
		changed.emit(track)


static func _is_time(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(value) and value > 0.0
