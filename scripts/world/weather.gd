class_name Weather
extends Node
## The ordinary weather of the open world (#387; docs/design/sky-and-weather.md, "The weather"): clear, wind, mist, rain, storm
## and snow, for the place where [member who] is. It differs by climate, which goes by the land and its height, and changes over hours.
##
## It follows from the save, the clock and the place, as the [Wind] and the [SkyWeather] do, so nothing of it is saved, and a
## loaded game has the same weather. How often each climate has what is in data/world/weather.json.
##
## It draws nothing itself. The clouds, the wind, the light, the haze ([LowClouds]), what falls ([FallingWeather]), the ground and
## the water, the wet on the player and what NPCs say of it all go by this one node:
##
## [codeblock]
## var weather: Weather = get_tree().get_first_node_in_group(Weather.GROUP)
## weather.kind()                    # "clear", "wind", "mist", "rain", "storm" or "snow"
## weather.now.rain                  # 0 to 1; so are mist, storm and snow
## weather.wet                       # how wet the ground is, 0 to 1
## weather.rain_on(place)            # 0 under a roof
## weather.fixed = "storm"           # has it so, whatever the clock says, until it is ""
## [/codeblock]

const GROUP := &"weather"
const FILE := "res://data/world/weather.json"
const LAYOUT := "res://data/world/layout.json"
## What comes down. Another kind needs a look in [constant FallingWeather.LOOKS] too.
const FALLS := ["rain", "snow"]
## What the weather is made of, each 0 to 1. "windy" is how much wind there is at least, "calm" how much of the wind is kept away, and
## "cover" how much cloud there is at least.
const FAIR := {"rain": 0.0, "snow": 0.0, "mist": 0.0, "storm": 0.0, "windy": 0.0, "calm": 0.0, "cover": 0.0}
## Each kind, to look at it: what differs from [constant FAIR].
const KINDS := {
	"clear": {},
	"wind": {"windy": 0.5, "cover": 0.3},
	"mist": {"mist": 1.0, "calm": 1.0},
	"rain": {"rain": 0.65, "windy": 0.25, "cover": 0.95},
	"storm": {"rain": 1.0, "storm": 1.0, "windy": 0.8, "cover": 1.0},
	"snow": {"snow": 0.7, "windy": 0.1, "cover": 0.95},
}
## The least wind there is in "wind", in rain and in a storm.
const WIND := 0.48
const WIND_IN_RAIN := 0.25
const WIND_IN_STORM := 0.8
## The most wind there is when it isn't windy, and in mist.
const MOST_WIND := 0.56
const MOST_IN_MIST := 0.12
## How much rain there is before it is a storm.
const RAIN := 0.75
## The least cloud under which it rains, and before how much of all time the clouds begin to close for it.
const RAIN_CLOUDS := 0.9
const CLOUDS_BEFORE := 0.1
## Nothing falls from fewer clouds than the first, and all of it from the second on.
const FALLS_FROM := Vector2(0.55, 0.8)
## How much of all time it takes at most until a kind is wholly there.
const COMES := 0.07
## How much each part changes in a second at most, by the clock and by hand.
const CHANGES := 0.03
const CHANGES_TO_FIXED := 0.07
## Hours after which it is another time, and not the one before that goes on: then it is all there at once.
const JUMP := 0.5
## Seconds between looks at the clock and at the place, and metres after which the climate is looked up again.
const LOOKS_EVERY := 0.25
const MOVED := 8.0
## Metres above someone where a roof may be.
const ROOF := 60.0
## The least of something that one speaks of.
const LEAST := 0.03

static var _data := {}
static var _areas: Array[Dictionary] = []

## What there is now: the parts of [constant FAIR].
var now := FAIR.duplicate()
## How wet the ground is from the rain, 0 to 1.
var wet := 0.0
## Has it so, a key of [constant KINDS], unless it is "".
var fixed := ""
## Whose weather it is.
var who: Node3D
## The ground, or null where there is none of Terrain3D.
var terrain: Terrain3D
## Its clouds: nothing falls from a clear sky. Without them it does.
var sky: SkyWeather
## The GameClock, or a stand-in with "day" and "hour".
var clock: Node
## Its chance: another for each game.
var random_seed := 0
## The climates where [member who] is -> how much of each there is.
var climates := {}

var _wanted := FAIR.duplicate()
var _due := 0.0
var _hours := NAN
var _place := Vector3.INF


func _init() -> void:
	name = "Weather"
	add_to_group(GROUP)
	# After the clock, and before the sky and the wind.
	process_priority = -2


func _ready() -> void:
	if clock == null:
		clock = get_node_or_null(^"/root/GameClock")
	var saves := get_node_or_null(^"/root/SaveSystem")
	if saves != null:
		random_seed = hash(saves.created)
	begin()


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"rain_state", Vector4.ZERO)


func _process(delta: float) -> void:
	update(delta)


## Has all of it be there at once, as the clock has it or as it is [member fixed]: at first, and when the time jumped.
func begin() -> void:
	_hours = _time()
	_look()
	now = _wanted.duplicate()
	wet = _wet_by_now()
	_tell()


## Goes on to what the clock says, or to what is fixed.
func update(delta := 0.0) -> void:
	var hours := _time()
	if absf(hours - _hours) > JUMP and fixed.is_empty():
		begin()
		return
	_hours = hours
	_due -= delta
	if _due <= 0.0:
		_due = LOOKS_EVERY
		_look()
	var most := (CHANGES if fixed.is_empty() else CHANGES_TO_FIXED) * delta
	var clouds := smoothstep(FALLS_FROM.x, FALLS_FROM.y, sky.cover) if is_instance_valid(sky) else 1.0
	for part: String in now:
		var falls := part in FALLS
		# It ends before the clouds are gone.
		now[part] = move_toward(now[part], _wanted[part] * (clouds if falls else 1.0), most * (1.5 if falls else 1.0))
	wet = _wet_after(wet, now.rain, delta / 60.0)
	_tell()


## What the weather is called, a key of [constant KINDS].
func kind() -> String:
	return kind_of(now)


## In a few words what the weather is at [param place], for who is there; "" for who is under a roof and can't tell.
func words(place: Vector3) -> String:
	if not is_open(place):
		return ""
	return words_for(now, sky.cover if is_instance_valid(sky) else 0.0)


## How hard it rains on [param place], 0 to 1: not at all under a roof.
func rain_on(place: Vector3) -> float:
	return now.rain if now.rain > 0.0 and is_open(place) else 0.0


## Whether nothing is over [param place] but the sky.
func is_open(place: Vector3) -> bool:
	if is_instance_valid(terrain) and GroundHeight.is_under(terrain, place):
		return false
	if not is_instance_valid(who) or not who.is_inside_tree():
		return true
	var up := PhysicsRayQueryParameters3D.create(place + Vector3.UP * 0.1, place + Vector3.UP * ROOF)
	# Nobody is their own roof.
	up.hit_from_inside = false
	if who is CollisionObject3D:
		up.exclude = [(who as CollisionObject3D).get_rid()]
	return who.get_world_3d().direct_space_state.intersect_ray(up).is_empty()


## How strong the one [Wind] is in this weather that would be [param strength] without it, 0 to 1.
func wind_in(strength: float) -> float:
	return wind_of(now, strength)


## The same for the [param cover] of the clouds.
func cover_in(cover: float) -> float:
	return maxf(cover, now.cover)


## The share of the sun's light that comes through it, beside what the clouds take of it, that of the light from all round, and that of the
## light in the clouds and the haze.
func light_left() -> Vector3:
	return Vector3(1.0 - 0.45 * now.mist - 0.2 * now.rain - 0.3 * now.storm - 0.2 * now.snow, 1.0 - 0.1 * now.rain - 0.22 * now.storm,
			1.0 - 0.3 * now.rain - 0.22 * now.storm - 0.15 * now.snow)


## How thick the haze is, as the density of the fog, where it is [param usual] without weather. Mist lies low: who is [param high] metres
## above the ground has less of it.
func haze(usual: float, high := 0.0) -> float:
	var low := 1.0 - smoothstep(30.0, 140.0, high)
	return usual + 0.02 * now.mist * now.mist * low + 0.0011 * now.rain + 0.0025 * now.storm + 0.005 * now.snow


## How much of the sky the haze hides, 0 to 1.
func hides_sky(high := 0.0) -> float:
	return clampf(0.9 * now.mist * (1.0 - smoothstep(30.0, 140.0, high)) + 0.65 * now.rain + 0.1 * now.storm + 0.75 * now.snow, 0.0, 0.9)


## Reads "--weather=KIND" from [param args]. Returns what is wrong with it, or "".
func apply_command_line(args: PackedStringArray) -> String:
	for arg in args:
		if arg.get_slice("=", 0) == "--weather":
			var value := arg.get_slice("=", 1)
			if not KINDS.has(value):
				return "--weather is one of %s" % ", ".join(KINDS.keys())
			fixed = value
	return ""


## The weather at [param hours] of the game in [param climate], an entry of the data: the parts of [constant FAIR].
static func in_climate(random_seed_: int, hours: float, climate: Dictionary, data := read()) -> Dictionary:
	var here := FAIR.duplicate()
	var foul := _foul_at(random_seed_, hours, climate.id, data)
	var shares: Dictionary = climate.shares
	# From fair to foul, up to which part of all time each kind goes.
	var mist: float = shares.get("mist", 0.0) * mist_by_hour(fposmod(hours, 24.0), data)
	var windy: float = shares.get("mist", 0.0) + shares.get("clear", 0.0)
	var falls: float = windy + shares.get("wind", 0.0)
	var storm: float = 1.0 - shares.get("storm", 0.0)
	here.mist = _comes(mist - foul, mist)
	here.calm = here.mist
	var wind := _comes(foul - windy, falls - windy)
	var much := _comes(foul - falls, storm - falls)
	here.storm = _comes(foul - storm, 1.0 - storm)
	here["snow" if shares.has("snow") else "rain"] = lerpf(RAIN * much, 1.0, here.storm)
	here.windy = lerpf(lerpf(WIND * wind, WIND_IN_RAIN, much), WIND_IN_STORM, here.storm)
	if falls < 1.0:
		here.cover = lerpf(RAIN_CLOUDS * smoothstep(falls - CLOUDS_BEFORE, falls, foul), 1.0, here.storm)
	return here


## The weather in several climates at once, [param climates_] being how much there is of each.
static func in_climates(random_seed_: int, hours: float, climates_: Dictionary, data := read()) -> Dictionary:
	var mixed := FAIR.duplicate()
	for climate: Dictionary in data.climates:
		var share: float = climates_.get(climate.id, 0.0)
		if share > 0.0:
			var there := in_climate(random_seed_, hours, climate, data)
			for part: String in mixed:
				mixed[part] += share * there[part]
	return mixed


## The climates at [param place], with the height of its ground over the sea in y -> how much of each there is; it adds up to 1.
static func climates_at(place: Vector3, data := read()) -> Dictionary:
	if _areas.is_empty():
		_areas = _read_areas(data)
	var found := {}
	var at := Vector2(place.x, place.z)
	for i in data.climates.size():
		var climate: Dictionary = data.climates[i]
		var share := 1.0 if i == 0 else 0.0
		if climate.has("height"):
			share = smoothstep(climate.height[0], climate.height[1], place.y)
		for area in _areas:
			if area.climate == climate.id and share < 1.0 and area.box.has_point(at):
				share = maxf(share, smoothstep(-data.edge, data.edge, _inside(at, area)))
		if share <= 0.0:
			continue
		for other: String in found:
			found[other] *= 1.0 - share
		found[climate.id] = share
	return found


static func kind_of(state: Dictionary) -> String:
	if state.storm > LEAST:
		return "storm"
	if maxf(state.rain, state.snow) > LEAST:
		return "snow" if state.snow > state.rain else "rain"
	if state.mist > LEAST:
		return "mist"
	return "wind" if state.windy > LEAST else "clear"


static func words_for(state: Dictionary, cover: float) -> String:
	var falls := ""
	if state.rain > LEAST and state.snow > LEAST and absf(state.rain - state.snow) < 0.3:
		falls = "sleet"
	elif state.snow > state.rain:
		falls = "light snow" if state.snow < 0.3 else "snow"
	elif state.rain > LEAST:
		falls = "a drizzle" if state.rain < 0.3 else "rain"
	match kind_of(state):
		"storm":
			return "a snowstorm" if state.snow > state.rain else "a storm, with hard rain"
		"rain", "snow":
			return falls
		"mist":
			return "mist" if state.mist < 0.6 else "thick mist"
		"wind":
			return "a hard wind, under a grey sky" if cover > 0.7 else "a hard wind"
	return "dry, with " + ("a clear sky" if cover < 0.35 else "some cloud" if cover < 0.7 else "a grey sky")


## How strong the wind is in [param state] that would be [param strength] without it.
static func wind_of(state: Dictionary, strength: float) -> float:
	var most := lerpf(lerpf(MOST_WIND, 1.0, minf(state.windy / WIND_IN_RAIN, 1.0)), MOST_IN_MIST, state.calm)
	return minf(lerpf(strength, 1.0, state.windy), most)


## How many times as much mist there is at [param hour] as over a whole day.
static func mist_by_hour(hour: float, data := read()) -> float:
	var from: float = data.mist_hours[0]
	var whole := fposmod(data.mist_hours[1] - from, 24.0)
	var less := fposmod(data.mist_hours[2] - from, 24.0)
	var gone := fposmod(data.mist_hours[3] - from, 24.0)
	var at := fposmod(hour - from, 24.0)
	return smoothstep(0.0, whole, at) * (1.0 - smoothstep(less, gone, at)) / ((0.5 * whole + less - whole + 0.5 * (gone - less)) / 24.0)


static func climate_named(id: String, data := read()) -> Dictionary:
	for climate: Dictionary in data.climates:
		if climate.id == id:
			return climate
	return {}


static func read() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	return _data


## How foul the weather of a climate is, as the share of all time that has it fairer, 0 to 1. The part that all have is that of the
## clouds, so rain comes when they have closed.
static func _foul_at(random_seed_: int, hours: float, climate: String, data: Dictionary) -> float:
	var by_clouds: Dictionary = SkyWeather.read().cover
	var together: float = data.together
	return Wind.share_below(sqrt(together) * Wind.wave_at(hash([random_seed_, "clouds"]), hours, by_clouds)
			+ sqrt(1.0 - together) * Wind.wave_at(hash([random_seed_, "weather", climate]), hours, by_clouds))


## How much there is of a kind, [param past] where it begins, when it has [param share] of all time.
static func _comes(past: float, share: float) -> float:
	return smoothstep(0.0, minf(COMES, 0.6 * share), past) if past > 0.0 and share > 0.0 else 0.0


## The features of the layout that have a climate of their own: "climate", their "outline" or "middle" and "reach", and a "box" round
## all that they matter to.
static func _read_areas(data: Dictionary) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT))
	for climate: Dictionary in data.climates:
		var where: Array = climate.get("where", [])
		for feature: Dictionary in layout.features:
			if feature.type not in where and feature.id not in where:
				continue
			var area := {"climate": climate.id}
			var box := Rect2()
			if feature.has("outline"):
				var outline := PackedVector2Array(feature.outline.map(func(point: Array) -> Vector2: return Vector2(point[0], point[1])))
				box = Rect2(outline[0], Vector2.ZERO)
				for point in outline:
					box = box.expand(point)
				area.outline = outline
			else:
				area.middle = Vector2(feature.center[0], feature.center[1])
				area.reach = feature.radius
				box = Rect2(area.middle, Vector2.ZERO).grow(feature.radius)
			area.box = box.grow(data.edge)
			found.append(area)
	return found


## Metres from the edge of [param area] to [param at]: below 0 outside it.
static func _inside(at: Vector2, area: Dictionary) -> float:
	if area.has("middle"):
		return area.reach - at.distance_to(area.middle)
	var outline: PackedVector2Array = area.outline
	var off := INF
	for i in outline.size():
		off = minf(off, at.distance_to(Geometry2D.get_closest_point_to_segment(at, outline[i - 1], outline[i])))
	return off if Geometry2D.is_point_in_polygon(at, outline) else -off


## How wet the ground is that was [param before], after [param hours] of this [param rain].
static func _wet_after(before: float, rain: float, hours: float) -> float:
	var data := read()
	# A drizzle wets it too, but never through and through.
	var up_to := smoothstep(0.0, 0.5, rain)
	return minf(up_to, before + hours * rain / data.soaks) if before < up_to else maxf(up_to, before - hours / data.dries)


func _wet_by_now() -> float:
	if not fixed.is_empty():
		return smoothstep(0.0, 0.5, now.rain)
	const STEP := 0.2
	var found := 0.0
	var data := read()
	for i in range(ceili((data.soaks + data.dries) / STEP), 0, -1):
		found = _wet_after(found, in_climates(random_seed, _hours - i * STEP, climates).rain, STEP)
	return found


func _time() -> float:
	return clock.day * 24.0 + clock.hour if clock != null else 0.0


## Looks at the place and the clock.
func _look() -> void:
	var at := who.global_position if is_instance_valid(who) and who.is_inside_tree() else Vector3.ZERO
	if _place.distance_to(at) > MOVED or climates.is_empty():
		_place = at
		climates = climates_at(Vector3(at.x, GroundHeight.at(terrain, at, 0.0) if is_instance_valid(terrain) else at.y, at.z))
	_wanted = in_climates(random_seed, _hours, climates) if fixed.is_empty() else FAIR.merged(KINDS[fixed], true)


## Tells the shaders of the ground, the water and what stands on them (scenes/shaders/rain.gdshaderinc).
func _tell() -> void:
	RenderingServer.global_shader_parameter_set(&"rain_state", Vector4(wet, now.rain, 0.0, 0.0))
