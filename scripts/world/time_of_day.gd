class_name TimeOfDay
extends RefCounted
## The four times of day that NPC schedules name (data/npcs/, WorldData),
## and the hours they span. Night runs past midnight: 22:00 to 06:00.

## The times of day in day order, as WorldData.TIMES_OF_DAY lists them.
const PERIODS: Array[String] = ["morning", "afternoon", "evening", "night"]
## Time of day -> the hour it starts at.
const STARTS := {"morning": 6.0, "afternoon": 12.0, "evening": 18.0, "night": 22.0}


## [param hour] wrapped into [0, 24): 25.5 is 1.5, -1 is 23.
static func wrap_hour(hour: float) -> float:
	return fposmod(hour, 24.0)


## The time of day at [param hour] (any number; it is wrapped first).
static func period_at(hour: float) -> String:
	var h := wrap_hour(hour)
	if h < STARTS.morning:
		return "night"
	if h < STARTS.afternoon:
		return "morning"
	if h < STARTS.evening:
		return "afternoon"
	if h < STARTS.night:
		return "evening"
	return "night"


## The place id an NPC [param schedule] (time of day -> place id) names at
## [param hour], or "" when it names none.
static func scheduled_place(schedule: Dictionary, hour: float) -> String:
	return str(schedule.get(period_at(hour), ""))


## [param hour] as "HH:MM".
static func format(hour: float) -> String:
	var minutes := floori(wrap_hour(hour) * 60.0)
	return "%02d:%02d" % [minutes / 60, minutes % 60]
