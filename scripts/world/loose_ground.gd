class_name LooseGround
extends Node3D
## What lies loose on snow and dry sand (#336; docs/design/world-building.md, "Glints, and what the wind blows"): it
## glints in the sun, and the gusts of the [Wind], those that bend the grass, drive it along: in streaks over the ground and in
## low veils ([BlownVeils]), and off the ridges. Which ground has it is under "loose" in data/world/ground_mix.json.
##
## The glints and the streaks are drawn by the ground's shader (scenes/world/ground_loose.gdshaderinc); this node tells it
## where the light comes from and how the wind blows, and sends out the veils. Each is sent where a gust is strong enough,
## and goes along with it; not under a roof, and no farther than a wall. In a calm and in a breeze nothing blows; from a
## fair wind on it is more, and more often, the stronger the wind is.
##
## [method begin] once the terrain is in the tree. GraphicsApplier sets [member glints], [member quality] and
## [member still].

## The group of these nodes, for GraphicsApplier.
const GROUP := &"loose_ground"
const OFF := "off"
## The player's graphics setting "drift" -> for how many veils in a second it looks for a place, how far from the player,
## and how far there are streaks and plumes, all in metres.
const QUALITY := {
	"off": {"veils": 0.0, "reach": 0.0, "streaks": 0.0, "ridges": 0.0},
	"low": {"veils": 20.0, "reach": 25.0, "streaks": 40.0, "ridges": 0.0},
	"medium": {"veils": 50.0, "reach": 40.0, "streaks": 90.0, "ridges": 350.0},
	"high": {"veils": 75.0, "reach": 50.0, "streaks": 120.0, "ridges": 500.0},
	"ultra": {"veils": 100.0, "reach": 60.0, "streaks": 150.0, "ridges": 700.0},
}
## Metres from the eye where the last glints are.
const GLINTS_END := 14.0
## How much stronger than one that drives something along ([constant Wind.DRIVES_FROM]) is a gust that drives all it can:
## drives() in ground_loose.gdshaderinc.
const DRIVES_ALL := 0.35
## Seconds that a veil goes, and metres that it is long, wide and high.
const LIVES := Vector2(2.0, 3.2)
const LONG := Vector2(4.0, 7.0)
## One that would be gone sooner does not set out.
const SHORTEST := 0.8
const WIDE := 2.2
const HIGH := Vector2(0.4, 1.1)
## Metres round a place whose ground says how open it lies.
const OPEN_ROUND := 45.0
## Metres above the sea where it may be wet.
const WET := 1.0
## Metres above the ground at which a veil needs its way free, and up to which a roof keeps it out.
const FREE_AT := 0.5
const ROOF := 25.0
## Seconds between looking for a roof over the player and at how open it is there, and those in which the streaks follow.
const LOOKS := 0.5
const FOLLOWS := 2.0
## A ridge: metres before and behind it, and how much higher than the mean of those it is at least.
const RIDGE_SIDE := 18.0
const RIDGE_HIGH := 3.0
const MOST_RIDGES := 24
## Places looked at in a step for a ridge, and seconds from one plume of a ridge to the next.
const TRIES := 3
const PLUMES_EVERY := 0.8
## Metres above the ridge, and above where it ends, at which a plume needs its way free.
const PLUME_FREE_AT := 2.0


## A place where the ground falls away behind the wind.
class _Ridge:
	var place: Vector3
	var high: float
	var kind: Dictionary
	var next: float


## Whether snow and sand glint.
var glints := true
## A key of [constant QUALITY].
var quality := "medium":
	set(value):
		quality = value
		if quality == OFF:
			_calm()
## Whether the player asked for less motion: then nothing blows.
var still := false:
	set(value):
		still = value
		if still:
			_calm()
var veils: BlownVeils
## Whether there are streaks over the ground where it blows: false only to measure what they cost.
var streaks := true
## The wind; without one a strong one blows.
var wind: Wind
## The rain, which keeps down what it wets; without one it is always dry.
var weather: Weather
## As [member Wind.blown].
var wind_time := 0.0
## How strong the wind is, 0 to 1.
var strength := Wind.STRONG:
	get:
		return wind.strength if is_instance_valid(wind) else strength
## How much of what lies loose the wind can take along where the player is, 0 to 1: 0 under a roof.
var open := 0.0

var _terrain: Terrain3D
var _water: WaterLevel
var _player: CollisionObject3D
var _sun: DirectionalLight3D
var _sea_level := -INF
var _kinds: Array[Dictionary] = []
var _roads := PackedFloat32Array()
var _noise: Image
var _due := 0.0
var _looked := INF
var _opens := 0.0
var _ridges: Array[_Ridge] = []


func _init() -> void:
	name = "LooseGround"
	add_to_group(GROUP)
	# After the wind, and whatever moves the camera.
	process_priority = 1001
	veils = BlownVeils.new()
	add_child(veils)


func _exit_tree() -> void:
	if is_instance_valid(_terrain):
		_tell("glints", 0.0)
		_tell("drift_open", 0.0)


## Has snow and sand glint and blow on [param terrain], which is in the tree and has the grounds of [GroundMix] on it,
## round [param player], in the light of [param sun]. [param water] may be null where there is none.
func begin(terrain: Terrain3D, water: WaterLevel, player: CollisionObject3D, sun: DirectionalLight3D, mix := GroundMix.read()) -> void:
	_terrain = terrain
	_water = water
	_player = player
	_sun = sun
	_sea_level = water.sea_level if water != null else -INF
	_kinds = GroundMix.loose(mix)
	_roads = GroundMix.roads(mix)
	var variation: Texture2D = terrain.material.get(&"_shader_parameters").get(&"variation")
	_noise = variation.get_image() if variation != null else null
	if _noise != null and _noise.is_compressed():
		_noise.decompress()
	veils.look_like(variation)


## How strongly the wind blows at [param place] (x, z), 0 to 1: gust_at() in ground_loose.gdshaderinc.
func gust_at(place: Vector2) -> float:
	var blown := place - Wind.WAY * Wind.SPEED * wind_time
	return smoothstep(-0.6, 2.0, _noise_at(blown.rotated(0.5) * Vector2(1.0, 0.6) / 130.0).b + 0.45 * _noise_at(blown.rotated(1.1) / 47.0).r)


## What lies loose at [param place], as [constant GroundMix.LOOSE], or an empty dictionary where nothing does, or
## where it is wet.
func loose_at(place: Vector3) -> Dictionary:
	if place.y < _sea_level + WET or not _terrain.data.has_regionp(place):
		return {}
	# As tools/worldgen/paint.py writes it, and the ground's shader reads it.
	var control := _terrain.data.get_control(place)
	var base := control >> 27 & 31
	var upper := control >> 22 & 31
	var number := base if (control >> 14 & 255) < 128 else upper
	if _roads[base] != _roads[upper]:
		# What lies beside a road goes on up to its edge.
		if GroundMix.across_road(_terrain, place, _roads) < 1.0:
			return {}
		number = upper if _roads[base] > 0.0 else base
	return _kinds[number] if number < _kinds.size() else {}


## How open the ground lies at [param place], 0 to 1: less in a hollow, and more on a height.
func open_at(place: Vector3) -> float:
	var round_it := 0.0
	for way: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		round_it += GroundHeight.at(_terrain, place + way * OPEN_ROUND, place.y) / 4.0
	return lerpf(0.4, 1.0, smoothstep(-7.0, 1.0, place.y - round_it))


func _process(delta: float) -> void:
	if _terrain == null or not is_instance_valid(_terrain) or not is_instance_valid(_player):
		return
	wind_time = wind.blown if is_instance_valid(wind) else wind_time + delta
	veils.time = wind_time
	open = move_toward(open, _opens, delta / FOLLOWS)
	_tell("drift_open", open * _drives() if _blows() and streaks else 0.0)
	_tell("drift_from", Wind.on(Wind.DRIVES_FROM, strength))
	_tell("drift_end", QUALITY[quality].streaks)
	_tell("drift_wind", Vector4(Wind.WAY.x, Wind.WAY.y, Wind.SPEED, wind_time))
	var shines := glints and is_instance_valid(_sun) and _sun.is_visible_in_tree()
	_tell("glints", 1.0 if shines else 0.0)
	_tell("glints_end", GLINTS_END)
	if shines:
		_tell("to_light", _sun.global_basis.z)


func _physics_process(delta: float) -> void:
	if _terrain == null or not is_instance_valid(_terrain) or not is_instance_valid(_player) or not _blows():
		return
	_looked += delta
	var here := _player.global_position
	if _looked >= LOOKS:
		_looked = 0.0
		_opens = 0.0 if GroundHeight.is_under(_terrain, here) or _has_roof(here + Vector3.UP) else open_at(here)
	if _drives() == 0.0:
		return
	# In a storm more, for they are gone sooner.
	_due += QUALITY[quality].veils * delta * maxf(_drives(), 1.0) * Wind.on(Wind.PACE, strength)
	while _due >= 1.0:
		_due -= 1.0
		var aside: Vector2 = Vector2.from_angle(randf() * TAU) * sqrt(randf()) * float(QUALITY[quality].reach)
		send(here + Vector3(aside.x, 0.0, aside.y))
	if QUALITY[quality].ridges > 0.0:
		for i in TRIES:
			_look_for_a_ridge(here)
		_blow_off_ridges(here)


## Sends a veil over the ground, that is at [param place] (x, z) halfway, if the wind there drives anything along. Returns
## whether it went.
func send(place: Vector3) -> bool:
	var path := path_at(place)
	if path.is_empty():
		return false
	return veils.add(path.from, path.heights, path.length, path.aside, path.lives,
			Vector2(WIDE, randf_range(HIGH.x, HIGH.y) * lerpf(0.7, 1.2, path.much)), _colour_of(path.kind), path.much * path.kind.blows)


## The way that a veil takes that is at [param place] (x, z) halfway: where it sets out ("from"), "heights", "length", "aside"
## and "lives" as [method BlownVeils.add] has them, how "much" the wind takes along and the "kind" of what it takes
## ([constant GroundMix.LOOSE]). Empty when nothing sets out there now.
func path_at(place: Vector3) -> Dictionary:
	var way := Vector3(Wind.WAY.x, 0.0, Wind.WAY.y)
	var lives := randf_range(LIVES.x, LIVES.y)
	var length := Wind.SPEED * lives + randf_range(LONG.x, LONG.y)
	var from := place - way * length * 0.5
	from.y = GroundHeight.at(_terrain, from)
	if is_nan(from.y):
		return {}
	var much := _driven_at(from) * open_at(from)
	var kind := loose_at(from)
	if much < 0.05 or kind.get("blows", 0.0) <= 0.0 or _has_roof(from) or _water != null and _water.at(from) != null:
		return {}
	var heights := PackedFloat32Array()
	# The metres of it that are free.
	var free := length
	var last := from
	# Over a stone or two it goes on.
	var bare := false
	var part := length / (BlownVeils.HEIGHTS - 1)
	for i in BlownVeils.HEIGHTS:
		var at := from + way * part * i
		at.y = GroundHeight.at(_terrain, at, last.y)
		heights.append(at.y - from.y)
		if i > 0 and free == length:
			var hit := _in_the_way(last + Vector3.UP * FREE_AT, at + Vector3.UP * FREE_AT)
			var ends := loose_at(at).is_empty()
			if hit < 1.0:
				free = part * (i - 1 + hit)
			elif ends and bare:
				free = part * (i - 1)
			bare = ends
		last = at
	# It is gone before it comes to a wall, or to a ground where nothing lies loose.
	if free < length:
		lives -= (length - free) / Wind.SPEED
		if lives < SHORTEST:
			return {}
		heights = _again(heights, free / length)
		length = free
	var right := Vector3(-way.z, 0.0, way.x)
	var middle := from + way * length * 0.5
	var rises := (GroundHeight.at(_terrain, middle + right, 0.0) - GroundHeight.at(_terrain, middle - right, 0.0)) / 2.0
	return {"from": from, "heights": heights, "length": length, "aside": rises, "lives": lives, "much": much, "kind": kind}


## How many ridges it knows round the player.
func ridges() -> int:
	return _ridges.size()


func _blows() -> bool:
	return quality != OFF and not still


func _calm() -> void:
	veils.clear()
	_ridges.clear()


## How much snow and sand the wind drives along, as [constant Wind.DRIVES]: nothing that is wet.
func _drives() -> float:
	return Wind.on(Wind.DRIVES, strength) * (1.0 - smoothstep(0.1, 0.5, weather.wet) if is_instance_valid(weather) else 1.0)


## How much is driven along at [param place], 0 to 1, and more in a storm.
func _driven_at(place: Vector3) -> float:
	var from := Wind.on(Wind.DRIVES_FROM, strength)
	return _drives() * smoothstep(from, from + DRIVES_ALL, gust_at(Vector2(place.x, place.z)))


## [param heights] of a path that is only the first [param share] of what it was.
static func _again(heights: PackedFloat32Array, share: float) -> PackedFloat32Array:
	var found := PackedFloat32Array()
	for i in heights.size():
		var at := i * share
		var first := mini(int(at), heights.size() - 2)
		found.append(lerpf(heights[first], heights[first + 1], at - first))
	return found


func _look_for_a_ridge(here: Vector3) -> void:
	if _ridges.size() >= MOST_RIDGES:
		return
	var way := Vector3(Wind.WAY.x, 0.0, Wind.WAY.y)
	var aside: Vector2 = Vector2.from_angle(randf() * TAU) * randf_range(0.05, 1.0) * float(QUALITY[quality].ridges)
	var place := here + Vector3(aside.x, 0.0, aside.y)
	# The highest along the wind near there.
	var best := Vector3(0, -INF, 0)
	for i in range(-4, 5):
		var at := place + way * i * 6.0
		at.y = GroundHeight.at(_terrain, at, -INF)
		if at.y > best.y:
			best = at
	if not is_finite(best.y) or loose_at(best).get("blows", 0.0) <= 0.0:
		return
	var before := GroundHeight.at(_terrain, best - way * RIDGE_SIDE, best.y)
	var behind := GroundHeight.at(_terrain, best + way * RIDGE_SIDE, best.y)
	var high := best.y - (before + behind) / 2.0
	if high < RIDGE_HIGH or behind > best.y - RIDGE_HIGH or _ridges.any(func(ridge: _Ridge) -> bool: return ridge.place.distance_to(best) < 12.0):
		return
	var ridge := _Ridge.new()
	ridge.place = best
	ridge.high = high
	ridge.kind = loose_at(best)
	_ridges.append(ridge)


func _blow_off_ridges(here: Vector3) -> void:
	var way := Vector3(Wind.WAY.x, 0.0, Wind.WAY.y)
	_ridges = _ridges.filter(func(ridge: _Ridge) -> bool: return ridge.place.distance_to(here) < 1.1 * float(QUALITY[quality].ridges))
	for ridge in _ridges:
		if ridge.next > wind_time:
			continue
		ridge.next = wind_time + PLUMES_EVERY * randf_range(0.7, 1.3)
		var much := _driven_at(ridge.place)
		if much < 0.1:
			continue
		var large := clampf(ridge.high / 8.0, 0.4, 1.6)
		var lives := 4.5 * sqrt(large)
		var length := Wind.SPEED * lives + 9.0 * large
		var heights := PackedFloat32Array()
		for i in BlownVeils.HEIGHTS:
			var along := float(i) / (BlownVeils.HEIGHTS - 1)
			# It goes on where the ground falls away, and sinks slowly.
			var ground := GroundHeight.at(_terrain, ridge.place + way * length * along, ridge.place.y) - ridge.place.y
			heights.append(maxf(ground, -0.35 * ridge.high * along * along * 2.0))
		var end := ridge.place + way * length + Vector3.UP * heights[-1]
		if _in_the_way(ridge.place + Vector3.UP * PLUME_FREE_AT, end + Vector3.UP * PLUME_FREE_AT) < 1.0:
			continue
		veils.add(ridge.place, heights, length, 0.0, lives, Vector2(6.0, 3.2) * large, _colour_of(ridge.kind), 0.8 * much * ridge.kind.blows, 1.0)


func _colour_of(kind: Dictionary) -> Color:
	return Color(kind.colour[0], kind.colour[1], kind.colour[2])


func _has_roof(place: Vector3) -> bool:
	return _in_the_way(place + Vector3.UP * FREE_AT, place + Vector3.UP * ROOF) < 1.0


## How far one gets from [param from] on the way to [param to], as a share of it: 1 where nothing is in the way.
func _in_the_way(from: Vector3, to: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(from, to, 0xffffffff, [_player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return 1.0 if hit.is_empty() else from.distance_to(hit.position) / from.distance_to(to)


## noise_at() in ground_variation.gdshaderinc.
func _noise_at(at: Vector2) -> Color:
	if _noise == null:
		return Color(0, 0, 0, 0)
	var size := _noise.get_size()
	var on := at.posmod(1.0) * Vector2(size) - Vector2.ONE * 0.5
	var first := Vector2i(on.floor())
	var part := on - Vector2(first)
	var read := func(x: int, y: int) -> Color: return _noise.get_pixel(posmod(first.x + x, size.x), posmod(first.y + y, size.y))
	var mean: Color = read.call(0, 0).lerp(read.call(1, 0), part.x).lerp(read.call(0, 1).lerp(read.call(1, 1), part.x), part.y)
	return (mean - Color(0.5, 0.5, 0.5, 0.5)) * 5.0


## Straight to the renderer, for these change with every frame.
func _tell(what: String, value: Variant) -> void:
	RenderingServer.material_set_param(_terrain.material.get_material_rid(), what, value)
