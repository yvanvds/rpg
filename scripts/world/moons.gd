class_name Moons
extends RefCounted
## The two moons (#379; docs/design/day-and-night.md): where each stands and how full it is, which
## follows from the day and the hour of the GameClock and from nothing else. So it is the same after
## loading a save, and anything can ask, without a sky or a scene:
##
## [codeblock]
## var clock := get_node("/root/GameClock")
## Moons.is_full(Moons.LARGE, clock.day, clock.hour)     # for one night in each cycle
## Moons.phase(Moons.SMALL, clock.day, clock.hour)       # 0 new, 0.25 waxing half, 0.5 full, 0.75 waning half
## Moons.both_full(clock.day, clock.hour)                # one night in 60
## [/codeblock]
##
## A moon's phase says how far it is behind the sun on its way over the sky, as with the real one:
## a full moon rises at dusk and sets at dawn, a waxing half moon is up in the evening, a new moon
## is up by day, with the sun.

## A large, pale silver one, and a smaller one whose phases go by faster.
enum { LARGE, SMALL }

const ALL := [LARGE, SMALL]

## The colours that the small moon can have, by name.
const SMALL_COLORS := {"amber": Color(1.0, 0.55, 0.17), "green": Color(0.36, 0.92, 0.5)}
const LARGE_COLOR := Color(0.86, 0.9, 1.0)
## Which of [constant SMALL_COLORS] the small moon has. This is the only place that says so.
static var small_color := "green"

## Days from one full moon to the next: together both are full once in 60 days.
const CYCLES := {LARGE: 12.0, SMALL: 5.0}
## The day that each is full for the first time, and the hour at which a full moon stands highest.
const FIRST_FULL := {LARGE: 3, SMALL: 4}
const FULL_HOUR := 1.0
## How high each rises, in degrees, and how far its way over the sky is turned, from east to south.
const HEIGHTS := {LARGE: 48.0, SMALL: 34.0}
const TURNS := {LARGE: 0.0, SMALL: 14.0}


## How far [param moon] is in its cycle, from 0 (new) over 0.5 (full) to 1.
static func phase(moon: int, day: int, hour: float) -> float:
	return fposmod(0.5 + _days_from_full(moon, day, hour) / CYCLES[moon], 1.0)


## The part of its face that is lit, from 0 to 1.
static func lit(moon: int, day: int, hour: float) -> float:
	return 0.5 - 0.5 * cos(phase(moon, day, hour) * TAU)


## Whether [param moon] is full: for one night in its cycle, from 13:00 to 13:00.
static func is_full(moon: int, day: int, hour: float) -> bool:
	var cycle: float = CYCLES[moon]
	return fposmod(_days_from_full(moon, day, hour) + 0.5, cycle) < 1.0


## Whether both are full in the same night.
static func both_full(day: int, hour: float) -> bool:
	return is_full(LARGE, day, hour) and is_full(SMALL, day, hour)


## Unit vector from the ground towards [param moon]; below the horizon (y < 0) while it is not up.
## It rises in the east and stands highest in the south, as the sun does.
static func direction(moon: int, day: int, hour: float) -> Vector3:
	var behind_noon := (hour - FULL_HOUR) / 24.0 + 0.5 - phase(moon, day, hour)
	# 0 as it rises, PI / 2 at its highest.
	var t := behind_noon * TAU + PI / 2.0
	var height := deg_to_rad(HEIGHTS[moon])
	return Vector3(cos(t), sin(t) * sin(height), sin(t) * cos(height)).rotated(Vector3.UP, -deg_to_rad(TURNS[moon]))


static func color(moon: int) -> Color:
	return LARGE_COLOR if moon == LARGE else SMALL_COLORS[small_color]


## Days since a full moon, which can be below 0.
static func _days_from_full(moon: int, day: int, hour: float) -> float:
	return float(day - FIRST_FULL[moon]) + (hour - FULL_HOUR) / 24.0
