extends GutTest
## The game clock (scripts/world/game_clock.gd) and the time-of-day and
## schedule lookups (TimeOfDay). Uses its own clock, not the GameClock
## autoload, so nothing else is affected.

const GameClockScript := preload("res://scripts/world/game_clock.gd")
const WorldDataScript := preload("res://scripts/world/world_data.gd")
const SCHEDULE := {"morning": "smithy", "afternoon": "forest_edge", "evening": "tavern", "night": "workshop"}

var _clock: Node


func before_each() -> void:
	_clock = GameClockScript.new()
	_clock.paused = true  # Only advance() moves it.
	add_child_autofree(_clock)
	_clock.real_minutes_per_day = 24.0
	_clock.set_time(8.0)
	_clock.day = 1
	clear_signal_watcher()
	watch_signals(_clock)


func test_defaults_come_from_the_project_settings() -> void:
	assert_eq(ProjectSettings.get_setting(GameClockScript.SETTING_MINUTES_PER_DAY), 24.0,
			"one in-game day is 24 real minutes")
	var fresh: Node = autofree(GameClockScript.new())
	add_child(fresh)
	assert_eq(fresh.real_minutes_per_day, 24.0)
	assert_eq(fresh.hour, ProjectSettings.get_setting(GameClockScript.SETTING_START_HOUR))
	assert_eq(fresh.day, 1)


func test_advances_at_the_configured_rate() -> void:
	# 24 real minutes a day: one in-game hour per real minute.
	assert_almost_eq(_clock.hours_per_second(), 1.0 / 60.0, 1e-9)
	_clock.advance(30.0)
	assert_almost_eq(_clock.hour, 8.5, 1e-6)
	_clock.advance(90.0)
	assert_almost_eq(_clock.hour, 10.0, 1e-6)
	# Faster: one day in two real minutes, so an hour every 5 s.
	_clock.real_minutes_per_day = 2.0
	_clock.advance(5.0)
	assert_almost_eq(_clock.hour, 11.0, 1e-6)


func test_runs_with_the_frame_time_unless_paused() -> void:
	_clock.paused = false
	_clock._process(60.0)
	assert_almost_eq(_clock.hour, 9.0, 1e-6)
	_clock.paused = true
	_clock._process(60.0)
	assert_almost_eq(_clock.hour, 9.0, 1e-6, "a paused clock stands still")


func test_emits_each_hour_it_passes() -> void:
	_clock.advance(60.0 * 2.5)  # 08:00 -> 10:30
	assert_signal_emit_count(_clock, "hour_changed", 2)
	assert_eq(get_signal_parameters(_clock, "hour_changed", 0), [9])
	assert_eq(get_signal_parameters(_clock, "hour_changed", 1), [10])
	_clock.advance(10.0)  # 10:40: no new hour
	assert_signal_emit_count(_clock, "hour_changed", 2)


func test_time_of_day_signal_at_the_boundary() -> void:
	_clock.set_time(11.5)
	clear_signal_watcher()
	watch_signals(_clock)
	_clock.advance(20.0)  # 11:50
	assert_signal_not_emitted(_clock, "time_of_day_changed")
	_clock.advance(20.0)  # 12:10
	assert_signal_emitted_with_parameters(_clock, "time_of_day_changed", ["afternoon"])
	assert_eq(_clock.get_time_of_day(), "afternoon")


func test_wraps_past_midnight_into_a_new_day() -> void:
	_clock.set_time(22.5)
	clear_signal_watcher()
	watch_signals(_clock)
	_clock.advance(60.0 * 3.0)  # 01:30, day 2
	assert_almost_eq(_clock.hour, 1.5, 1e-6)
	assert_eq(_clock.day, 2)
	assert_signal_emitted_with_parameters(_clock, "day_changed", [2])
	assert_signal_emit_count(_clock, "hour_changed", 3)
	assert_eq(get_signal_parameters(_clock, "hour_changed", 0), [23])
	assert_eq(get_signal_parameters(_clock, "hour_changed", 1), [0])
	assert_eq(get_signal_parameters(_clock, "hour_changed", 2), [1])
	assert_signal_not_emitted(_clock, "time_of_day_changed", "still night")


func test_a_long_step_passes_every_hour_in_order() -> void:
	_clock.real_minutes_per_day = 1.0  # A day a minute.
	_clock.advance(60.0)  # A whole day: 08:00 to 08:00.
	assert_almost_eq(_clock.hour, 8.0, 1e-6)
	assert_eq(_clock.day, 2)
	assert_signal_emit_count(_clock, "hour_changed", 24)
	assert_signal_emit_count(_clock, "time_of_day_changed", 4)
	assert_eq(get_signal_parameters(_clock, "time_of_day_changed", 0), ["afternoon"])
	assert_eq(get_signal_parameters(_clock, "time_of_day_changed", 3), ["morning"])


func test_set_time_jumps_and_signals_changes() -> void:
	_clock.set_time(19.25)
	assert_eq(_clock.format_time(), "19:15")
	assert_signal_emitted_with_parameters(_clock, "hour_changed", [19])
	assert_signal_emitted_with_parameters(_clock, "time_of_day_changed", ["evening"])
	_clock.set_time(26.0)
	assert_almost_eq(_clock.hour, 2.0, 1e-6, "wrapped")
	assert_eq(_clock.day, 1, "set_time keeps the day")


func test_command_line_overrides() -> void:
	_clock.apply_command_line(PackedStringArray(["--day-minutes=2", "--hour=17.5", "--day=3", "--other"]))
	assert_eq(_clock.day, 3)
	assert_eq(_clock.real_minutes_per_day, 2.0)
	assert_eq(_clock.hour, 17.5)
	_clock.apply_command_line(PackedStringArray(["--day-minutes=abc", "--hour=", "--day=x"]))
	assert_eq(_clock.day, 3)
	assert_eq(_clock.real_minutes_per_day, 2.0, "bad values are ignored")
	assert_eq(_clock.hour, 17.5)


func test_periods_match_the_world_data_schedule_keys() -> void:
	assert_eq(TimeOfDay.PERIODS, WorldDataScript.TIMES_OF_DAY)


func test_period_boundaries() -> void:
	var expected := {
		0.0: "night", 3.0: "night", 5.99: "night",
		6.0: "morning", 11.99: "morning",
		12.0: "afternoon", 17.99: "afternoon",
		18.0: "evening", 21.99: "evening",
		22.0: "night", 23.99: "night",
	}
	for hour in expected:
		assert_eq(TimeOfDay.period_at(hour), expected[hour], "at %s" % hour)


func test_schedule_lookup() -> void:
	assert_eq(TimeOfDay.scheduled_place(SCHEDULE, 8.0), "smithy")
	assert_eq(TimeOfDay.scheduled_place(SCHEDULE, 12.0), "forest_edge")
	assert_eq(TimeOfDay.scheduled_place(SCHEDULE, 20.5), "tavern")
	assert_eq(TimeOfDay.scheduled_place(SCHEDULE, 22.0), "workshop")
	assert_eq(TimeOfDay.scheduled_place({}, 8.0), "", "no schedule, no place")


func test_schedule_lookup_wraps_past_midnight() -> void:
	# Night runs from 22:00 over midnight to 06:00.
	for hour in [23.5, 0.0, 2.0, 5.99, 24.0, 26.0, -1.0, -20.0]:
		assert_eq(TimeOfDay.scheduled_place(SCHEDULE, hour), "workshop", "night at %s" % hour)
	assert_eq(TimeOfDay.scheduled_place(SCHEDULE, 30.0), "smithy", "30:00 is 06:00, morning")
	assert_eq(TimeOfDay.scheduled_place(SCHEDULE, -12.0), "forest_edge", "-12:00 is noon")
