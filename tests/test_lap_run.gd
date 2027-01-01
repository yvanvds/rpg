extends GutTest
## The rules by which a lap counts (#580): LapRun.

const START := [Vector2(0, 5), Vector2(0, 9)]
const GATES := [[Vector2(8, 0), Vector2(12, 0)], [Vector2(0, -5), Vector2(0, -9)]]


func test_a_lap_past_every_gate_counts() -> void:
	var run := _round()
	assert_eq(_goes(run, [Vector2(-2, 7), Vector2(2, 7)]), [LapRun.STARTED])
	assert_true(run.is_running)
	assert_eq(_goes(run, [Vector2(2, 7), Vector2(10, 4), Vector2(10, -4), Vector2(2, -7), Vector2(-4, -7)]), [LapRun.PASSED, LapRun.PASSED])
	assert_eq(_goes(run, [Vector2(-4, -7), Vector2(-9, 0), Vector2(-4, 7), Vector2(1, 7)]), [LapRun.FINISHED])


func test_the_time_is_that_between_the_two_moments_that_one_is_on_the_line() -> void:
	var run := _round()
	# Half of the first step, and a quarter of the last one, count.
	run.step(Vector2(-1, 7), Vector2(1, 7), 0.1)
	run.step(Vector2(10, 1), Vector2(10, -1), 1.0)
	run.step(Vector2(1, -7), Vector2(-1, -7), 1.0)
	var happened := run.step(Vector2(-1, 7), Vector2(3, 7), 0.1)
	assert_eq(Array(happened), [LapRun.FINISHED])
	assert_almost_eq(run.took, 0.05 + 2.0 + 0.025, 0.0001)


func test_a_short_cut_does_not_count() -> void:
	var run := _round()
	_goes(run, [Vector2(-2, 7), Vector2(2, 7)])
	assert_eq(_goes(run, [Vector2(2, 7), Vector2(10, 2), Vector2(10, -2), Vector2(-4, 0), Vector2(-4, 7), Vector2(2, 7)]), [LapRun.PASSED, LapRun.MISSED])
	assert_eq(run.had, 1)


func test_nor_does_one_past_no_gate_at_all() -> void:
	var run := _round()
	_goes(run, [Vector2(-2, 7), Vector2(2, 7)])
	assert_eq(_goes(run, [Vector2(2, 7), Vector2(2, -4), Vector2(-4, 0), Vector2(-4, 7), Vector2(2, 7)]), [LapRun.MISSED])


func test_who_steps_back_only_starts_again() -> void:
	var run := _round()
	_goes(run, [Vector2(-2, 7), Vector2(2, 7)])
	assert_eq(_goes(run, [Vector2(2, 7), Vector2(-2, 7), Vector2(2, 7)]), [LapRun.STARTED])
	assert_lt(run.time, 0.3)


func test_the_gates_count_only_in_their_order() -> void:
	var run := _round()
	_goes(run, [Vector2(-2, 7), Vector2(2, 7)])
	assert_eq(_goes(run, [Vector2(2, 7), Vector2(2, -7), Vector2(-2, -7)]), [], "the second one before the first")
	assert_eq(run.passed, 0)


func test_over_the_line_the_wrong_way_nothing_starts() -> void:
	var run := _round()
	assert_eq(_goes(run, [Vector2(2, 7), Vector2(-2, 7)]), [])
	assert_false(run.is_running)


func test_beside_the_line_nothing_starts() -> void:
	assert_eq(_goes(_round(), [Vector2(-2, 11), Vector2(2, 11)]), [])


func test_who_goes_on_runs_the_next_lap_which_stays_unseen_until_its_first_gate() -> void:
	var run := _round()
	_lap(run)
	assert_true(run.is_running and run.is_quiet)
	_goes(run, [Vector2(1, 7), Vector2(10, 4)])
	assert_true(run.is_quiet)
	assert_eq(_goes(run, [Vector2(10, 4), Vector2(10, -4)]), [LapRun.PASSED])
	assert_false(run.is_quiet)
	assert_gt(run.time, 0.15, "from the line, not from the gate")


func test_who_walks_off_after_a_lap_is_not_told_that_it_gave_up() -> void:
	var run := _round()
	_lap(run)
	assert_eq(_goes(run, [Vector2(1, 7), Vector2(1, 200)], 2000), [])
	assert_false(run.is_running)


func test_it_gives_up_on_who_goes_away_or_is_somewhere_else_at_once() -> void:
	var run := _round()
	_goes(run, [Vector2(-2, 7), Vector2(2, 7)])
	assert_eq(_goes(run, [Vector2(2, 7), Vector2(2, 200)], 2000), [LapRun.GAVE_UP])
	_goes(run, [Vector2(-2, 7), Vector2(2, 7)])
	assert_eq(Array(run.step(Vector2(2, 7), Vector2(30, 7), 0.02)), [LapRun.GAVE_UP])
	_goes(run, [Vector2(-2, 7), Vector2(2, 7)])
	assert_eq(Array(run.step(Vector2(2, 7), Vector2(2, 7), LapRun.LONGEST + 1.0)), [LapRun.GAVE_UP])


func test_a_track_that_ends_somewhere_else() -> void:
	var run := LapRun.new(PackedVector2Array(START), PackedVector2Array([Vector2(30, 5), Vector2(30, 9)]), [])
	assert_eq(_goes(run, [Vector2(-2, 7), Vector2(32, 7)], 100), [LapRun.STARTED, LapRun.FINISHED])
	assert_false(run.is_running, "there is no next lap")


func test_it_says_what_is_wrong_with_a_track() -> void:
	var line := PackedVector2Array(START)
	assert_eq(LapRun.problem_of(line, PackedVector2Array(), [PackedVector2Array(GATES[0]), PackedVector2Array(GATES[1])]), "")
	assert_ne(LapRun.problem_of(PackedVector2Array([Vector2.ZERO]), PackedVector2Array(), []), "", "a line has two ends")
	assert_ne(LapRun.problem_of(line, PackedVector2Array(), []), "", "round, and nothing to pass")


func test_times_are_kept_by_track() -> void:
	var times := LapTimes.new()
	assert_true(is_nan(times.best("a")))
	assert_true(times.add("a", 30.5))
	assert_false(times.add("a", 31.0))
	assert_true(times.add("b", 50.0))
	assert_eq([times.last("a"), times.best("a"), times.best("b")], [31.0, 30.5, 50.0])
	var again := LapTimes.new()
	again.load_dict(JSON.parse_string(JSON.stringify(times.to_dict())))
	assert_eq([again.last("a"), again.best("a"), again.best("b")], [31.0, 30.5, 50.0])


func test_what_is_no_time_is_not_loaded() -> void:
	var times := LapTimes.new()
	times.load_dict({"a": {"best": "fast", "last": -3}, "b": 4, "c": {"best": 20.0, "last": 25.0}})
	assert_true(is_nan(times.best("a")) and is_nan(times.last("a")) and is_nan(times.best("b")))
	assert_eq(times.best("c"), 20.0)


func test_the_figures_give_nothing_away() -> void:
	assert_eq(LapClock.figures(83.47), "1234")
	assert_eq(LapClock.figures(0.0), "0000")
	assert_eq(LapClock.figures(599.95), "9599")
	assert_eq(LapClock.figures(NAN), "----")


func _round() -> LapRun:
	var gates: Array[PackedVector2Array] = []
	for one: Array in GATES:
		gates.append(PackedVector2Array(one))
	return LapRun.new(PackedVector2Array(START), PackedVector2Array(), gates)


func _lap(run: LapRun) -> void:
	assert_has(_goes(run, [Vector2(-2, 7), Vector2(2, 7), Vector2(10, 4), Vector2(10, -4), Vector2(2, -7), Vector2(-4, -7), Vector2(-9, 0), Vector2(-4, 7), Vector2(1, 7)]), LapRun.FINISHED)


## What happens on the way along [param path], each piece of it in so many steps of a sixtieth of a second.
func _goes(run: LapRun, path: Array, steps := 30) -> Array:
	var happened := []
	for i in path.size() - 1:
		for k in steps:
			happened.append_array(run.step(path[i].lerp(path[i + 1], float(k) / steps), path[i].lerp(path[i + 1], float(k + 1) / steps), 1.0 / 60.0))
	return happened
