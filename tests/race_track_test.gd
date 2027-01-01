extends "res://tests/house_test.gd"
## What the tests of the race track of Goldthorpe share (#506; docs/design/plots.md, "The race track"): the real player on it, without the town. They are two scripts, so that neither is long.

const OPEN := "--house goldthorpe_headland --plot goldthorpe_headland --hour 15 --slope 2.5 --at line"
## Along the middle of the sand, from the line and back to before it.
const COURSE := [
	Vector2(15, 22.5), Vector2(43, 27), Vector2(67, 25), Vector2(85, 14), Vector2(93, -5), Vector2(93, -26), Vector2(83, -42), Vector2(65, -48), Vector2(27, -44), Vector2(-10, -37), Vector2(-47, -34), Vector2(-62, -30),
	Vector2(-73, -21.5), Vector2(-86, -19), Vector2(-91, -12), Vector2(-85, -5), Vector2(-69, -4), Vector2(-35, 4),
]

var _plot: Plot
var _stand: Transform3D


func _open_track() -> void:
	await _open(OPEN)
	_plot = _look.plots[_house]
	var lines: Array = (JSON.parse_string(FileAccess.get_file_as_string("res://data/plots/goldthorpe_headland.json")) as Dictionary).things
	var line: Dictionary = lines.filter(func(one: Dictionary) -> bool: return one.thing == "race_stand")[0]
	_stand = _plot.global_transform * Transform3D(Basis(Vector3.UP, deg_to_rad(line.faces)), Vector3(line.at[0], 0, line.at[1]))


func _run(from: Transform3D, path: Array) -> String:
	for at: Vector2 in path:
		var problem := await _walk_to(from * Vector3(at.x, 0, at.y), 0.45 if from == _stand else 1.2, false)
		if not problem.is_empty():
			return "to %s: %s" % [at, problem]
	Input.action_release(&"move_forward")
	return ""
