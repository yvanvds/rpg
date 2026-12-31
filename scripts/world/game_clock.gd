extends Node
## The `GameClock` autoload: the in-game time of day.
##
## [codeblock]
## var clock := get_node("/root/GameClock")
## clock.hour                 # 8.5 is half past eight
## clock.get_time_of_day()    # "morning" (see TimeOfDay)
## clock.hour_changed.connect(func(h: int) -> void: print("it is now ", h, ":00"))
## [/codeblock]
##
## The clock runs with the game (it follows Engine.time_scale): by default one
## in-game day takes [constant DEFAULT_MINUTES_PER_DAY] real minutes. The
## speed and the hour the game starts at come from the project settings
## [constant SETTING_MINUTES_PER_DAY] and [constant SETTING_START_HOUR], and
## can be overridden on the command line after "--":
## [code]godot -- --day-minutes=2 --hour=17.5 --day=3[/code].

## Emitted for every whole hour the clock reaches, in order, with the hour
## (0 to 23).
signal hour_changed(hour: int)
## Emitted when the time of day changes (a TimeOfDay period name).
signal time_of_day_changed(time_of_day: String)
## Emitted at midnight, with the new day number.
signal day_changed(day: int)

const DEFAULT_MINUTES_PER_DAY := 24.0
const DEFAULT_START_HOUR := 8.0
const SETTING_MINUTES_PER_DAY := "rpg/clock/real_minutes_per_day"
const SETTING_START_HOUR := "rpg/clock/start_hour"

## How many real minutes one in-game day takes.
var real_minutes_per_day := DEFAULT_MINUTES_PER_DAY
## A paused clock does not advance by itself; set_time() still works.
var paused := false
## The time of day in hours, in [0, 24).
var hour := DEFAULT_START_HOUR
## The day number, from 1.
var day := 1

var _start_hour := DEFAULT_START_HOUR


func _ready() -> void:
	real_minutes_per_day = ProjectSettings.get_setting(SETTING_MINUTES_PER_DAY, DEFAULT_MINUTES_PER_DAY)
	hour = TimeOfDay.wrap_hour(ProjectSettings.get_setting(SETTING_START_HOUR, DEFAULT_START_HOUR))
	apply_command_line(OS.get_cmdline_user_args())
	_start_hour = hour


func _process(delta: float) -> void:
	if not paused:
		advance(delta)


## Applies "--day-minutes=<minutes>", "--hour=<hour>" and "--day=<number>" from [param args].
func apply_command_line(args: PackedStringArray) -> void:
	for arg in args:
		if arg.begins_with("--day-minutes=") and arg.get_slice("=", 1).is_valid_float():
			real_minutes_per_day = maxf(arg.get_slice("=", 1).to_float(), 0.01)
		elif arg.begins_with("--hour=") and arg.get_slice("=", 1).is_valid_float():
			hour = TimeOfDay.wrap_hour(arg.get_slice("=", 1).to_float())
		elif arg.begins_with("--day=") and arg.get_slice("=", 1).is_valid_int():
			day = maxi(arg.get_slice("=", 1).to_int(), 1)


## In-game hours that pass per real second.
func hours_per_second() -> float:
	return 24.0 / (real_minutes_per_day * 60.0) if real_minutes_per_day > 0.0 else 0.0


## The time of day now: "morning", "afternoon", "evening" or "night".
func get_time_of_day() -> String:
	return TimeOfDay.period_at(hour)


## Moves the clock on by [param real_seconds] of real time, emitting a signal
## for every hour, time of day and day it passes.
func advance(real_seconds: float) -> void:
	if real_seconds <= 0.0:
		return
	var target := hour + real_seconds * hours_per_second()
	var next := floorf(hour) + 1.0
	while next <= target:
		_reach_hour(int(next) % 24, next >= 24.0)
		target -= 24.0 if next >= 24.0 else 0.0
		next = floorf(hour) + 1.0
	hour = target


## Jumps to [param new_hour] (wrapped into [0, 24)). Emits hour_changed and
## time_of_day_changed when the hour or the time of day differs; does not
## change the day.
func set_time(new_hour: float) -> void:
	var old_hour := floori(hour)
	var old_period := get_time_of_day()
	hour = TimeOfDay.wrap_hour(new_hour)
	if floori(hour) != old_hour:
		hour_changed.emit(floori(hour))
	if get_time_of_day() != old_period:
		time_of_day_changed.emit(get_time_of_day())


## The time as "HH:MM".
func format_time() -> String:
	return TimeOfDay.format(hour)


## The clock for a save (SaveSystem): [code]{"day": int, "hour": float}[/code].
func save_state() -> Dictionary:
	return {"day": day, "hour": hour}


## The same for the first morning of a new game, however long the player was in the menus before it.
func start_state() -> Dictionary:
	return {"day": 1, "hour": _start_hour}


## Sets the clock from [method save_state]'s data, emitting hour_changed and
## time_of_day_changed as [method set_time] does.
func load_state(data: Dictionary) -> void:
	day = maxi(int(data.get("day", day)), 1)
	set_time(float(data.get("hour", hour)))


func _reach_hour(whole_hour: int, new_day: bool) -> void:
	var old_period := get_time_of_day()
	hour = whole_hour
	if new_day:
		day += 1
		day_changed.emit(day)
	hour_changed.emit(whole_hour)
	if get_time_of_day() != old_period:
		time_of_day_changed.emit(get_time_of_day())
