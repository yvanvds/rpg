class_name Wind
extends Node
## The wind of the open world (#396; docs/design/wind.md): one for all that it moves, the grass ([GrassField]), the snow
## and the sand ([LooseGround]) and the leaves of the trees. It rises and falls at random, over hours and within minutes.
##
## How strong it is follows from the save and the clock ([method strength_at]), so nothing of it is saved, and a loaded
## game has the same wind. How often it is calm or strong, and how fast that changes, is in data/world/wind.json.
##
## [codeblock]
## var wind: Wind = get_tree().get_first_node_in_group(Wind.GROUP)
## wind.strength                       # 0 when nothing moves, to 1 in a storm
## Wind.level_of(wind.strength)        # "calm", "breeze", "fair", "strong" or "storm"
## Wind.WAY                            # x and z of the way it goes, of length 1
## [/codeblock]
##
## Its gusts go over the land by what has blown past ([member blown]), which is added up in every frame. Worked out from
## the time, they would all jump when the speed changes.

## The group of this node.
const GROUP := &"wind"
const FILE := "res://data/world/wind.json"
## The way it goes (x, z): always the same yet.
const WAY := Vector2(0.864, 0.503)
## Metres a second that the gusts of a fair and of a strong wind go.
const SPEED := 5.5
## The strengths at which things look as the owner approved them: the grass in a fair wind (#283), and what blows over
## snow and sand in a strong one (#336).
const FAIR := 0.45
const STRONG := 0.7
## A strength of each level, to look at it.
const LEVELS := {"calm": 0.05, "breeze": 0.25, "fair": FAIR, "strong": STRONG, "storm": 0.92}
## At strengths, in order: how fast the wind goes, as a share of [constant SPEED], ...
const PACE: Array[Vector2] = [Vector2(0.0, 0.25), Vector2(FAIR, 1.0), Vector2(STRONG, 1.0), Vector2(1.0, 1.5)]
## ... how far grass and leaves bend, as a share of what they do in a fair wind, ...
const BENDS: Array[Vector2] = [Vector2(0.0, 0.06), Vector2(0.12, 0.15), Vector2(FAIR, 1.0), Vector2(STRONG, 1.3), Vector2(1.0, 1.9)]
## ... how hard it blows on between its gusts, beyond what a strong one does, ...
const BLOWS_ON: Array[Vector2] = [Vector2(STRONG, 0.0), Vector2(1.0, 0.9)]
## ... how much snow and sand it drives along, as a share of what a strong one does: nothing up to a breeze, ...
const DRIVES: Array[Vector2] = [Vector2(0.38, 0.0), Vector2(STRONG, 1.0), Vector2(1.0, 1.5)]
## ... and from which gust on, of 0 to 1.
const DRIVES_FROM: Array[Vector2] = [Vector2(0.38, 0.66), Vector2(STRONG, 0.5), Vector2(1.0, -0.15)]
## How much [member strength] changes in a second at most, when the clock jumps, and when [member fixed] is set.
const CHANGES := 0.03
const CHANGES_TO_FIXED := 0.2

static var _climate := {}

## How strong it is now, 0 to 1.
var strength := FAIR
## Has it always this strong, unless it is NAN: to look at it. It is so at once from the start, and later within seconds.
var fixed := NAN
## Seconds that a fair wind takes for as far as this one has gone: the gusts are [constant SPEED] times this many metres on.
var blown := 0.0
## Whether it goes on. When not, the gusts stand still, for a picture.
var blows := true
## What the weather makes of it where the player is; without one it is the same everywhere.
var weather: Weather
## The GameClock, or a stand-in with "day" and "hour".
var clock: Node
## Its chance: another for each game.
var random_seed := 0

var _started := false


func _init() -> void:
	name = "Wind"
	add_to_group(GROUP)
	# Before all that it moves, and after the clock.
	process_priority = 900


func _ready() -> void:
	if clock == null:
		clock = get_node_or_null(^"/root/GameClock")
	var saves := get_node_or_null(^"/root/SaveSystem")
	if saves != null:
		# When this game was started, which every save keeps.
		random_seed = hash(saves.created)
	strength = _wanted()


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"wind_bends", 1.0)


func _process(delta: float) -> void:
	# At first at once: the clock may just have been set as it was saved.
	var most := (CHANGES if is_nan(fixed) else CHANGES_TO_FIXED) * delta if _started else 1.0
	_started = true
	strength = move_toward(strength, _wanted(), most)
	if blows:
		blown += delta * on(PACE, strength)
	RenderingServer.global_shader_parameter_set(&"wind_bends", on(BENDS, strength))


func _wanted() -> float:
	if not is_nan(fixed):
		return fixed
	var by_clock := strength_at(random_seed, clock.day, clock.hour) if clock != null else FAIR
	return weather.wind_in(by_clock) if is_instance_valid(weather) else by_clock


## How strong the wind is, 0 to 1, in the game with [param random_seed_], at [param hour] of [param day].
static func strength_at(random_seed_: int, day: int, hour: float, climate := read()) -> float:
	return chance_at(random_seed_, day * 24.0 + hour, climate)


## A number of chance, 0 to 1, that goes up and down over the hours and is within each level of [param climate] for the
## share of all time that this gives it; it has what data/world/wind.json has. For the wind, and for how much cloud there is
## ([SkyWeather]).
static func chance_at(random_seed_: int, hours: float, climate: Dictionary) -> float:
	# What share of all time it is weaker than now: so each level has the share that the data give it.
	var share := share_below(wave_at(random_seed_, hours, climate))
	var from := 0.0
	for level: Dictionary in climate.levels:
		if share < level.share:
			return lerpf(from, level.to, share / level.share)
		share -= level.share
		from = level.to
	return 1.0


## The wave that [method chance_at] goes by, normally distributed: a slow one and a quick one together.
static func wave_at(random_seed_: int, hours: float, climate: Dictionary) -> float:
	var quick: float = climate.quick
	return sqrt(1.0 - quick) * _wave(hash([random_seed_, 0]), hours / climate.slow_hours) \
			+ sqrt(quick) * _wave(hash([random_seed_, 1]), hours / climate.quick_hours)


## The name of a strength, as the data have it.
static func level_of(strength_: float, climate := read()) -> String:
	for level: Dictionary in climate.levels:
		if strength_ < level.to:
			return level.name
	return climate.levels[-1].name


static func read() -> Dictionary:
	if _climate.is_empty():
		_climate = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	return _climate


## What [param curve] has at [param strength_].
static func on(curve: Array[Vector2], strength_: float) -> float:
	for i in range(1, curve.size()):
		if strength_ < curve[i].x:
			return lerpf(curve[i - 1].y, curve[i].y, clampf(inverse_lerp(curve[i - 1].x, curve[i].x, strength_), 0.0, 1.0))
	return curve[-1].y


## A smooth wave of chance, normally distributed at every [param at]: a number of chance at each whole one, and between
## two the one goes over into the other so that it stays as wide.
static func _wave(random_seed_: int, at: float) -> float:
	var first := floori(at)
	var turn := smoothstep(0.0, 1.0, at - first) * PI / 2.0
	return cos(turn) * _chance(random_seed_, first) + sin(turn) * _chance(random_seed_, first + 1)


static func _chance(random_seed_: int, number: int) -> float:
	var random := RandomNumberGenerator.new()
	random.seed = hash([random_seed_, number])
	return random.randfn()


## The share of a normal distribution that is below [param wave], within 0.0005 (Abramowitz and Stegun, 26.2.18).
static func share_below(wave: float) -> float:
	var x := absf(wave)
	var above := 0.5 * pow(1.0 + x * (0.196854 + x * (0.115194 + x * (0.000344 + x * 0.019527))), -4.0)
	return above if wave < 0.0 else 1.0 - above
