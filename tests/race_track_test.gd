extends "res://tests/house_test.gd"
## What the tests of the race track of Goldthorpe share (#506; docs/design/plots.md, "The race track"): the real player on it, without the town. They are three scripts, so that none is long.

const OPEN := "--house goldthorpe_headland --plot goldthorpe_headland --hour 15 --slope 2.5 --at line"
## Along the middle of the sand, from the line and back to before it.
const COURSE := [
	Vector2(6.8, 21.5), Vector2(15.7, 24.2), Vector2(24.7, 26.3), Vector2(33.9, 28), Vector2(43.1, 29), Vector2(52.4, 29.2), Vector2(61.7, 28.6), Vector2(70.7, 26.4), Vector2(79, 22.2), Vector2(86, 16.2), Vector2(91, 8.4),
	Vector2(94, -0.4), Vector2(95.7, -9.6), Vector2(96.3, -18.8), Vector2(94.7, -28), Vector2(89.9, -35.9), Vector2(83.2, -42.3), Vector2(74.8, -46.1), Vector2(65.6, -47.9), Vector2(56.4, -49.2), Vector2(47.2, -49.2), Vector2(38, -47.8),
	Vector2(30.4, -42.7), Vector2(25.9, -34.6), Vector2(24.9, -25.4), Vector2(23.8, -16.2), Vector2(21.1, -7.4), Vector2(13.9, -1.8), Vector2(5.5, -4.7), Vector2(2.3, -13.1), Vector2(0.5, -22.1), Vector2(-3.6, -30.5), Vector2(-10.7, -36.3),
	Vector2(-19.6, -38.9), Vector2(-28.9, -39.1), Vector2(-38.1, -38), Vector2(-47.2, -36), Vector2(-56.3, -34), Vector2(-64.7, -30.2), Vector2(-71.4, -23.9), Vector2(-80.4, -22), Vector2(-89.1, -19.5), Vector2(-92.9, -11.5), Vector2(-87.3, -4.3),
	Vector2(-78.4, -2.5), Vector2(-69.5, -5.1), Vector2(-61.6, -10), Vector2(-53.7, -15), Vector2(-45, -17.7), Vector2(-36.4, -14.5), Vector2(-31.9, -6.5), Vector2(-27.1, 1.5), Vector2(-21.2, 8.6),
]
## How far ahead one sees what one has to jump over, in metres, and how high over the ground that begins: lower is a step.
const SEES := 1.5
const KNEE := 0.28

var _plot: Plot
## How the track is written down.
var _plan: Dictionary
## How often they jumped since [method _race] began.
var _jumps := 0
var _stand: Transform3D


func _open_track() -> void:
	await _open(OPEN)
	_plot = _look.plots[_house]
	_plan = JSON.parse_string(FileAccess.get_file_as_string("res://data/plots/goldthorpe_headland.json"))
	var line: Dictionary = _plan.things.filter(func(one: Dictionary) -> bool: return one.thing == "race_stand")[0]
	_stand = _plot.global_transform * Transform3D(Basis(Vector3.UP, deg_to_rad(line.faces)), Vector3(line.at[0], 0, line.at[1]))


func _run(from: Transform3D, path: Array) -> String:
	for at: Vector2 in path:
		var problem := await _walk_to(from * Vector3(at.x, 0, at.y), 0.45 if from == _stand else 1.2, false)
		if not problem.is_empty():
			return "to %s: %s" % [at, problem]
	Input.action_release(&"move_forward")
	return ""


## Runs along [param path], places of the plot, and jumps over what stands in the way when [param jumps], as a player does who looks where they go. Says where they got no further.
func _race(path: Array, jumps := true) -> String:
	_jumps = 0
	Input.action_press(&"sprint")
	Input.action_press(&"move_forward")
	var problem := ""
	for at: Vector2 in path:
		var to := _plot.to_global(Vector3(at.x, 0, at.y))
		var nearest := INF
		var stuck := 0
		# A jump begins a frame after one asks for it.
		var is_told := false
		while problem.is_empty():
			var way := to - _player.global_position
			way.y = 0.0
			if way.length() < 1.0:
				break
			# A second in which they get no nearer.
			stuck = 0 if way.length() < nearest - 0.02 else stuck + 1
			nearest = minf(nearest, way.length())
			if stuck > Engine.physics_ticks_per_second / Engine.time_scale:
				var here := _plot.to_local(_player.global_position)
				problem = "on the way to %s one gets no further than (%.1f, %.1f)" % [at, here.x, here.z]
			_player.camera_yaw = atan2(-way.x, -way.z)
			if jumps and _player.is_on_floor() and _is_in_the_way(way.normalized()):
				if not is_told:
					_jumps += 1
					_jump()
				is_told = true
			elif not _player.is_on_floor():
				is_told = false
			await get_tree().physics_frame
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	return problem


func _is_in_the_way(ahead: Vector3) -> bool:
	for high: float in [KNEE, KNEE + 0.2]:
		var from := _player.global_position + Vector3.UP * high
		var hit := _player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + ahead * SEES, 1, [_player.get_rid()]))
		# Up a slope one runs.
		if not hit.is_empty() and (hit.normal as Vector3).y < 0.6:
			return true
	return false


func _jump() -> void:
	for is_down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = &"jump"
		event.pressed = is_down
		Input.parse_input_event(event)
