class_name SkyWeather
extends Node
## What the sky of the open world does (#386; docs/design/sky-and-weather.md): how much cloud there is and how far the wind
## has taken it, the days on which the sun has another colour, the evenings on which the clouds remember a forest, and the
## mornings with low cloud in the valleys. [SunCycle] paints the sky and lights the land by it, and [LowClouds] draws what
## lies low.
##
## All of it follows from the save and the clock, as the [Wind] does, so nothing of it is saved, and a loaded game has the
## same sky. How often what comes on is in data/world/sky.json.
##
## [codeblock]
## var sky: SkyWeather = get_tree().get_first_node_in_group(SkyWeather.GROUP)
## sky.cover                            # 0 for a clear sky, to 1 for a closed one
## SkyWeather.level_of(sky.cover)       # "clear", "few", "half", "much" or "overcast"
## sky.sun, sky.sun_strength            # "copper" or "green", or "" for the sun as it always is; 0 to 1
## sky.fixed_cover = 0.8                # has it so, whatever the clock says, until it is NAN
## [/codeblock]

const GROUP := &"sky_weather"
const FILE := "res://data/world/sky.json"
## A cover of each level, to look at it.
const LEVELS := {"clear": 0.0, "few": 0.25, "half": 0.5, "much": 0.75, "overcast": 1.0}
## The sun as it always is, for [member fixed_sun].
const PLAIN := "plain"
## What the sun's light turns to.
const SUN_COLORS := {"copper": Color(1.0, 0.47, 0.2), "green": Color(0.76, 1.0, 0.66)}
## What comes on now and then, for [member fixed_event], beside [constant NOTHING].
const REMEMBERS := "forest"
const VALLEYS := "valleys"
const NOTHING := "nothing"
const EVENTS := [REMEMBERS, VALLEYS, NOTHING]
## The wind in which low cloud begins to thin out, and in which there is none.
const VALLEY_WIND := Vector2(0.2, 0.42)
## The cover in which the clouds no longer show a forest: there is no room for it.
const TOO_CLOUDY := Vector2(0.6, 0.85)
## Metres that the clouds go in an hour on the clock, which is a minute of play, in a fair wind; at other strengths as
## [constant Wind.PACE] says.
const DRIFT := 900.0
## Metres after which the clouds are the same again.
const TILE := 12000.0
## How much something changes in a second at most, for each hour that the clock goes on, and when it is set by hand.
const CHANGES := 0.02
const CHANGES_IN_HOUR := 1.5
const CHANGES_TO_FIXED := 0.25

## The picture of the cleared land: pixels to a side, and metres round it over which its clouds end.
const LAND_PIXELS := 48
const EDGE_OF_LAND := 200.0

static var _data := {}

## How much cloud there is now, 0 to 1.
var cover := 0.0
## The colour that the sun has now, a key of [constant SUN_COLORS], or "", and how much of it, 0 to 1.
var sun := ""
var sun_strength := 0.0
## How much the clouds over the cleared land look like a forest, how much low cloud there is in the valleys, and how thick
## the smog is, 0 to 1.
var remembers := 0.0
var valleys := 0.0
var smog := 0.0
## Metres that the wind has taken the clouds (x, z), within [constant TILE].
var drifted := Vector2.ZERO
## Has it so, to look at it or for a weather of its own: a cover unless it is NAN, and a key of [constant SUN_COLORS] or
## [constant PLAIN], and one of [constant EVENTS], unless they are "".
var fixed_cover := NAN
var fixed_sun := ""
var fixed_event := ""
## Whether magic dust fell on a day: (int) -> bool. The magical weather (#388) sets it; without it the sun is never green by
## itself.
var dust_fell := Callable()
## The wind that takes the clouds along; without one they go by [method Wind.strength_at].
var wind: Wind
## The weather where the player is, which closes the clouds for rain and snow; without one there is only what the clock says.
var weather: Weather
## The GameClock, or a stand-in with "day" and "hour".
var clock: Node
## Its chance: another for each game.
var random_seed := 0:
	set(value):
		random_seed = value
		_gone.clear()

## At each whole hour of the game, metres that the clouds have gone.
var _gone := PackedFloat64Array()
## Metres that they went farther than by the clock's wind, when that is set by hand.
var _more := 0.0
var _hours := NAN


func _init() -> void:
	name = "SkyWeather"
	add_to_group(GROUP)
	# After the clock and the wind, and before what lights the world.
	process_priority = -1


func _ready() -> void:
	if clock == null:
		clock = get_node_or_null(^"/root/GameClock")
	var saves := get_node_or_null(^"/root/SaveSystem")
	if saves != null:
		random_seed = hash(saves.created)
	update()


func _process(delta: float) -> void:
	update(delta)


## Goes on to what the clock says, or to what is fixed: gradually, but for the first time and when the clock was set.
func update(delta := 0.0) -> void:
	if clock == null:
		return
	var hours: float = clock.day * 24.0 + clock.hour
	var passed := hours - _hours
	var at_once := is_nan(passed)
	_hours = hours
	if at_once:
		passed = 0.0
	# When the clock jumps, the sky takes its time all the same.
	var on := passed if passed > 0.0 and passed <= 0.25 else 0.0
	var most := 1.0 if at_once else CHANGES * delta + CHANGES_IN_HOUR * on
	var most_fixed := 1.0 if at_once else maxf(most, CHANGES_TO_FIXED * delta)
	var day: int = clock.day
	var hour: float = clock.hour

	var closed := cover_at(random_seed, day, hour)
	var by_weather := false
	if is_instance_valid(weather):
		closed = weather.cover_in(closed)
		by_weather = not weather.fixed.is_empty()
	cover = move_toward(cover, closed, maxf(most, Weather.CHANGES_TO_FIXED * delta) if by_weather else most) if is_nan(fixed_cover) \
			else move_toward(cover, fixed_cover, most_fixed)
	var wanted := sun_at(random_seed, day, hour, dust_fell)
	if not fixed_sun.is_empty():
		wanted = ["" if fixed_sun == PLAIN else fixed_sun, 0.0 if fixed_sun == PLAIN else 1.0]
	# One colour goes before another comes.
	var same: bool = wanted[0] == sun or sun_strength <= 0.0
	if same:
		sun = wanted[0]
	sun_strength = move_toward(sun_strength, wanted[1] if same else 0.0, most if fixed_sun.is_empty() else most_fixed)
	var blows := wind.strength if is_instance_valid(wind) else Wind.strength_at(random_seed, day, hour)
	var by_hand := not fixed_event.is_empty()
	remembers = move_toward(remembers, float(fixed_event == REMEMBERS) if by_hand
			else remembers_at(random_seed, day, hour) * (1.0 - smoothstep(TOO_CLOUDY.x, TOO_CLOUDY.y, cover)), most_fixed if by_hand else most)
	valleys = move_toward(valleys, float(fixed_event == VALLEYS) if by_hand
			else valleys_at(random_seed, day, hour) * (1.0 - smoothstep(VALLEY_WIND.x, VALLEY_WIND.y, blows)), most_fixed if by_hand else most)
	smog = lerpf(read().smog.most_days, 1.0, sun_strength if sun == "copper" else 0.0)

	if is_instance_valid(wind) and not is_nan(wind.fixed):
		_more += on * (_pace(wind.strength) - _pace(Wind.strength_at(random_seed, day, hour)))
	var gone := _gone_at(hours) + _more
	drifted = Vector2(fposmod(gone * Wind.WAY.x, TILE), fposmod(gone * Wind.WAY.y, TILE))


## What the sun's light is turned to, and how much of it: white and 0 for the sun as it always is.
func sun_color() -> Color:
	return SUN_COLORS.get(sun, Color.WHITE)


## A picture of the land that was cleared, 1 where that is and going to 0 over some hundred metres round it, and where in the world it
## lies (x, z).
static func cleared_land(data := read()) -> Array:
	var outlines: Array[PackedVector2Array] = []
	for area: Dictionary in data.remembers.cleared:
		outlines.append(PackedVector2Array(area.outline.map(func(point: Array) -> Vector2: return Vector2(point[0], point[1]))))
	var box := Rect2(outlines[0][0], Vector2.ZERO)
	for outline in outlines:
		for point in outline:
			box = box.expand(point)
	box = box.grow(EDGE_OF_LAND)
	var land := Image.create_empty(LAND_PIXELS, LAND_PIXELS, false, Image.FORMAT_L8)
	for y in LAND_PIXELS:
		for x in LAND_PIXELS:
			var at := box.position + (Vector2(x, y) + Vector2(0.5, 0.5)) / LAND_PIXELS * box.size
			var most := 0.0
			for outline in outlines:
				var off := INF
				for i in outline.size():
					off = minf(off, at.distance_to(Geometry2D.get_closest_point_to_segment(at, outline[i - 1], outline[i])))
				most = maxf(most, smoothstep(-EDGE_OF_LAND, 0.0, off if Geometry2D.is_point_in_polygon(at, outline) else -off))
			land.set_pixel(x, y, Color(most, most, most))
	return [land, box]


## Reads "--clouds=LEVEL|0..1", "--sun=copper|green|plain", "--sky=forest|valleys|nothing" and "--wind=LEVEL|0..1" from
## [param args]. Returns what is wrong with them, or "".
func apply_command_line(args: PackedStringArray) -> String:
	for arg in args:
		var value := arg.get_slice("=", 1)
		var number := value.to_float() if value.is_valid_float() else NAN
		match arg.get_slice("=", 0):
			"--clouds":
				fixed_cover = LEVELS.get(value, clampf(number, 0.0, 1.0) if is_finite(number) else NAN)
				if is_nan(fixed_cover):
					return "--clouds is one of %s, or 0 to 1" % ", ".join(LEVELS.keys())
			"--sun":
				if value != PLAIN and not SUN_COLORS.has(value):
					return "--sun is one of %s, %s" % [", ".join(SUN_COLORS.keys()), PLAIN]
				fixed_sun = value
			"--sky":
				if value not in EVENTS:
					return "--sky is one of %s" % ", ".join(EVENTS)
				fixed_event = value
			"--wind":
				if is_instance_valid(wind):
					wind.fixed = Wind.LEVELS.get(value, clampf(number, 0.0, 1.0) if is_finite(number) else NAN)
					if is_nan(wind.fixed):
						return "--wind is one of %s, or 0 to 1" % ", ".join(Wind.LEVELS.keys())
	return ""


## How much cloud there is, 0 to 1, in the game with [param random_seed_], at [param hour] of [param day].
static func cover_at(random_seed_: int, day: int, hour: float, data := read()) -> float:
	return Wind.chance_at(hash([random_seed_, "clouds"]), day * 24.0 + hour, data.cover)


## The colour that the sun has then, or "", and how much of it. [param dust_fell_on] is as [member dust_fell].
static func sun_at(random_seed_: int, day: int, hour: float, dust_fell_on := Callable(), data := read()) -> Array:
	var kind := ""
	if dust_fell_on.is_valid() and dust_fell_on.call(day - 1) and _comes(random_seed_, "green", day, data.suns.green):
		kind = "green"
	elif _comes(random_seed_, "copper", day, data.suns.copper):
		kind = "copper"
	return [kind, _much(hour, data.suns[kind].hours) if not kind.is_empty() else 0.0]


## How much the clouds over the cleared land look like a forest then, with room for it.
static func remembers_at(random_seed_: int, day: int, hour: float, data := read()) -> float:
	return _much(hour, data.remembers.hours) if _comes(random_seed_, "remembers", day, data.remembers) else 0.0


## How much low cloud there is in the valleys then, in a calm.
static func valleys_at(random_seed_: int, day: int, hour: float, data := read()) -> float:
	return _much(hour, data.valleys.hours) if _comes(random_seed_, "valleys", day, data.valleys) else 0.0


## The name of a cover, as the data have it.
static func level_of(cover_: float) -> String:
	return Wind.level_of(cover_, read().cover)


static func read() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	return _data


## Whether [param event] comes on [param day]: on the share of all days that it has.
static func _comes(random_seed_: int, event: String, day: int, about: Dictionary) -> bool:
	var random := RandomNumberGenerator.new()
	random.seed = hash([random_seed_, event, day])
	return random.randf() < about.share


## How much there is of something at [param hour], which begins, is whole, begins to go and is gone at [param hours].
static func _much(hour: float, hours: Array) -> float:
	return smoothstep(hours[0], hours[1], hour) * (1.0 - smoothstep(hours[2], hours[3], hour))


static func _pace(strength: float) -> float:
	return DRIFT * Wind.on(Wind.PACE, strength)


## Metres that the clouds have gone at [param hours], in the wind of the clock: its speed goes evenly from hour to hour.
func _gone_at(hours: float) -> float:
	var whole := maxi(floori(hours), 0)
	if _gone.is_empty():
		_gone.append(0.0)
	var pace := _pace_at(_gone.size() - 1)
	while _gone.size() <= whole:
		var next := _pace_at(_gone.size())
		_gone.append(_gone[-1] + 0.5 * (pace + next))
		pace = next
	var part := hours - whole
	var here := _pace_at(whole)
	return _gone[whole] + part * here + 0.5 * part * part * (_pace_at(whole + 1) - here)


func _pace_at(hour: int) -> float:
	return _pace(Wind.strength_at(random_seed, 0, hour))
