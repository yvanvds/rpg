extends "res://tests/race_track_test.gd"
## The race track of Goldthorpe (#506), with the real player: they run a lap of it, which the clock counts.

const LINE := [Vector2(-16, 12), Vector2(-4, 15.5)]


func after_each() -> void:
	Input.action_release(&"sprint")
	super()


func test_one_runs_a_lap_and_the_clock_counts_it() -> void:
	await _open_track()
	var clock: LapClock = _plot.find_children("*", "LapClock", true, false)[0]
	assert_eq(clock.reads(), PackedStringArray(["----", "----"]), "nobody ran here yet")
	_go_fast(FAST)
	Input.action_press(&"sprint")
	assert_eq(await _run(_plot.global_transform, LINE), "")
	assert_true(clock.is_timing(), "it starts at the line")
	assert_eq(await _run(_plot.global_transform, COURSE), "")
	assert_true(clock.is_timing(), "one was never further from it than it looks")
	assert_eq(clock.run.passed, 7)
	assert_eq(await _run(_plot.global_transform, LINE), "")
	var best := _player.lap_times.best("goldthorpe")
	assert_between(best, 40.0, 110.0)
	assert_eq(clock.reads(), PackedStringArray([LapClock.figures(best), LapClock.figures(best)]))
