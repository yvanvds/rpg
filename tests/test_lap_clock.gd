extends "res://tests/house_test.gd"
## The gnome's clock at its little track (#580; docs/design/plots.md, "The gnome's clock"): the real player runs a lap of it and then takes a short cut, and comes back to it with a saved game.

const TRACK := "lap_trial"
const ON := [Vector2(8.6, 8.5), Vector2(14.2, 5.2), Vector2(15.2, -1.6), Vector2(10.4, -7.1), Vector2(3.4, -5.3), Vector2(-2.2, -7.0), Vector2(-8.6, -9.6), Vector2(-14.5, -4.8), Vector2(-13.3, 2.4), Vector2(-7.3, 6.5)]
## In by the line, as far as the clock.
const OVER_IT := Vector2(3.8, 7.3)
## Across the middle, once one is past the first post.
const SHORT := [Vector2(8.6, 8.5), Vector2(14.2, 5.2), Vector2(15.2, -2.8), Vector2(5.0, -1.0), Vector2(-6.0, 1.0), Vector2(-7.3, 6.5)]
const TEST_ROOT := "user://test_saves/lap_clock"

var _lap_clock: LapClock
var _plot: Node3D


func after_each() -> void:
	Input.action_release(&"sprint")
	super()


func test_a_lap_counts_and_a_short_cut_does_not() -> void:
	await _open_track()
	assert_eq(_lap_clock.reads(), PackedStringArray(["----", "----"]), "nobody ran here yet")
	_go_fast(FAST)
	Input.action_press(&"sprint")
	await _run([Vector2(-1.0, 7.4), OVER_IT])
	assert_true(_lap_clock.is_timing(), "it starts by itself")
	await _run(ON)
	assert_eq(_lap_clock.run.passed, 3)
	assert_gt(_lap_clock._arms_at[2], 0.9, "its last arm is up")
	await _run([OVER_IT])
	var best := _player.lap_times.best(TRACK)
	assert_between(best, 9.0, 25.0)
	assert_false(_lap_clock.is_timing(), "and stops by itself")
	assert_eq(_lap_clock.reads(), PackedStringArray([LapClock.figures(best), LapClock.figures(best)]))
	await wait_seconds(1.0)
	assert_eq(_on_plates("Now") + _on_plates("Best"), LapClock.figures(best).repeat(2), "the plates have turned to it")

	# Who goes on runs the next lap, but by the grass.
	await _run(SHORT)
	assert_true(_lap_clock.is_timing(), "the next lap has begun at the line")
	await _run([OVER_IT])
	assert_eq(_lap_clock.reads()[0], LapClock.NO)
	assert_eq(_player.lap_times.best(TRACK), best)
	assert_eq(_player.lap_times.last(TRACK), best, "it isn't written down at all")
	await wait_seconds(LapClock.SAYS_NO + 0.5)
	assert_eq(_lap_clock.reads()[0], LapClock.figures(best), "then it has the last one again")


func test_a_slower_lap_is_the_last_one_and_not_the_best() -> void:
	await _open_track()
	_player.lap_times.add(TRACK, 3.2)
	_lap_clock.run.took = 31.0
	_lap_clock._take_note(LapRun.FINISHED)
	assert_eq(_lap_clock.reads(), PackedStringArray(["0310", "0032"]))
	assert_eq(_lap_clock._cheers, 0.0)
	_lap_clock.run.took = 2.9
	_lap_clock._take_note(LapRun.FINISHED)
	assert_eq(_lap_clock.reads(), PackedStringArray(["0029", "0029"]))
	assert_gt(_lap_clock._cheers, 0.0, "its hat goes up")


func test_the_best_time_is_still_there_after_saving_and_loading() -> void:
	var saves := get_node(^"/root/SaveSystem")
	var root: String = saves.root_dir
	saves.root_dir = TEST_ROOT
	saves.new_game()
	await _open_track()
	PlayerSave.register(_player)
	_player.lap_times.add(TRACK, 15.3)
	_player.lap_times.add(TRACK, 83.47)
	assert_eq(saves.save_game(), OK)
	PlayerSave.unregister(_look)
	_look.free()

	saves.new_game()
	await _open_track()
	PlayerSave.register(_player)
	assert_eq(_lap_clock.reads(), PackedStringArray(["----", "----"]), "a new game")
	assert_eq(saves.load_game(), OK)
	await wait_physics_frames(2)
	assert_eq(_lap_clock.reads(), PackedStringArray(["1234", "0153"]))
	PlayerSave.unregister(_look)
	saves.delete_slot()
	saves.new_game()
	saves.root_dir = root


func _open_track() -> void:
	await _open("--house %s --plot %s --hour 15 --at gate" % [TRACK, TRACK])
	_plot = _look.plots[_house]
	_lap_clock = _plot.find_children("*", "LapClock", true, false)[0]


func _run(path: Array) -> void:
	for at: Vector2 in path:
		assert_eq(await _walk_to(_plot.to_global(Vector3(at.x, 0.0, at.y)), 0.8, false), "")
	Input.action_release(&"move_forward")


func _on_plates(row: String) -> String:
	return "".join(_lap_clock._plates.filter(func(plate: Dictionary) -> bool: return plate.row == row).map(func(plate: Dictionary) -> String: return plate.label.text))
