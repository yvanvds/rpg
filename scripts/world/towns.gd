class_name Towns
extends Node3D
## The houses that stand in the world (#493; docs/design/world-building.md, "The towns"): which one stands where is in data/world/towns/, and tools/worldgen/build_towns.py put them on the ground that is
## there. It hangs under the terrain, as the caves do ([Caves]), so that who asks for the floor under somebody ([method GroundHeight.floor_under]) also gets that of a room.
##
## Each is a [TownHouse], and gets its rooms when the player comes near. [signal changed] says when something solid came or went.

signal changed

## The name that they have under a terrain.
const NAME := ^"Towns"
## Within so many metres of who is put down, a house is solid at once.
const SOLID_NOW := 12.0
## Where a house is drawn before one sees any, from the camera: under the ground, for so many frames.
const WARMS_UP := Vector3(0.0, -34.0, -75.0)
const WARM_FRAMES := 4
## What may stand on the plots, of which the letters are drawn then.
const WARM_LETTERS := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789.,:;!?'\"()&+-–—’‘“”…"
## Of so many houses the rooms are shown at once, those of the nearest. Each lights them by a probe, and the rooms of the nearest one have one each for who is in them. Godot has room for 64 in a frame, of which
## caves and the water take some, and it crashes past that.
const MOST_SHOWN := 20
## Metres on a side of the squares in which the houses are looked up.
const SQUARE := 32.0

## The ground that they were built on.
var ground := ""
var houses: Array[TownHouse] = []
## What lies round them, and the common land.
var plots: Array[TownPlot] = []
## Of each town the map of how high its grass may be.
var grass: Array[TownGrass] = []
## Where one can start in them, for the walk: each with its "id", its "name", where it is ("at", x and z) and which way one "looks", in degrees from north over east.
var places: Array[Dictionary] = []
## Who comes and goes.
var walker: Node3D
var environment: WorldEnvironment
var sun_cycle: SunCycle:
	set(value):
		sun_cycle = value
		for one in houses:
			if one.house != null:
				one.house.sun_cycle = value
## The GameClock (or a stand-in with an "hour").
var clock: Node

var _undimmed := {}
var _kinds: Array[TownHouse.Kind] = []
## The square -> the numbers in [member houses] of those that reach into it.
var _in_square: Dictionary[Vector2i, PackedInt32Array] = {}


## Those of [param terrain], or null.
static func of(terrain: Terrain3D) -> Towns:
	return terrain.get_node_or_null(NAME) as Towns


## The houses that are built in the folder [param world], or null when none stand anywhere.
static func open(world: String) -> Towns:
	var folder := world.path_join("towns")
	var facts := _json(folder.path_join("towns.json"))
	if facts.is_empty():
		return null
	var towns := Towns.new()
	towns.name = String(NAME)
	towns.ground = facts.ground
	var kinds: Dictionary[String, TownHouse.Kind] = {}
	for id: String in facts.houses:
		kinds[id] = TownHouse.Kind.new(folder, id, _json(folder.path_join(id + ".json")))
	towns._kinds.assign(kinds.values())
	for town: String in facts.towns:
		var about := _json(folder.path_join(town + ".json"))
		for standing: Dictionary in about.get("plots", []):
			var plot := TownPlot.new(standing, folder, town)
			towns.plots.append(plot)
			towns.add_child(plot)
		towns.places.assign(towns.places + about.get("places", []))
		if about.has("grass"):
			towns.grass.append(TownGrass.new(about.grass, FileAccess.get_file_as_bytes(folder.path_join(town + "_grass.bin"))))
		for standing: Dictionary in about.houses:
			var one := TownHouse.new(standing, town, kinds[standing.house], folder)
			one.towns = towns
			towns.houses.append(one)
			towns.add_child(one)
	if not towns.plots.is_empty():
		Bees.prepare()
	return towns


static func _json(path: String) -> Dictionary:
	var found: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	return found if found is Dictionary else {}


## Has them go by where [param who] is, and be lit by [param light]. Before this the light must be as it is outside.
func begin(who: Node3D, light_: WorldEnvironment) -> void:
	walker = who
	environment = light_
	_undimmed = House.undimmed(light_)


## Draws one house for some frames where [param camera] can't see it, so that what the graphics card has to be made ready for is done before anybody comes to the first. That took a quarter of a second. And so
## did the letters and the shader of what is written on the plots, when one came to the first plot with many words (#526). The bees have a shader of their own too (#529).
func warm_up(camera: Camera3D) -> void:
	if _kinds.is_empty():
		return
	var there := Node3D.new()
	there.name = "WarmsUp"
	add_child(there)
	there.global_position = camera.global_transform * WARMS_UP
	there.add_child(_kinds[0].scene(TownHouse.OUTER, true).instantiate())
	var house: House = _kinds[0].scene(TownHouse.ROOMS, true).instantiate()
	var body := house.get_node(^"Body")
	house.remove_child(body)
	body.free()
	there.add_child(house)
	for node in house.get_node(^"Fires").get_children() if house.has_node(^"Fires") else []:
		node.set_process(true)
		(node as HearthFire).burns = 1.0
	house.set_process(false)
	if not plots.is_empty():
		var written := Plot.new()
		written.words.append({"text": WARM_LETTERS, "at": Transform3D.IDENTITY, "high": 0.05, "color": Color.BLACK, "cut": true})
		for hand: String in HandWords.HANDS:
			for stuff in HandWords.STUFFS:
				written.words.append({"text": WARM_LETTERS, "at": Transform3D.IDENTITY, "high": 0.05, "color": Color.BLACK, "hand": hand, "stuff": stuff})
		there.add_child(written)
		var bees := Bees.new()
		there.add_child(bees.swarm())
		bees.free()
	for frame in WARM_FRAMES:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	there.queue_free()
	for part: int in [TownHouse.OUTER, TownHouse.ROOMS]:
		_kinds[0].take(part)
		_kinds[0].leave(part)


func _ready() -> void:
	if clock == null:
		clock = get_node_or_null(^"/root/GameClock")
	var terrain := get_parent() as Terrain3D
	if terrain != null:
		var cellars: Array[PackedVector2Array] = []
		for one in houses:
			cellars.append_array(one.cellars())
		if not cellars.is_empty():
			add_child(CellarGround.new(terrain, cellars))
	for i in houses.size():
		var round_ := houses[i].transform * houses[i]._box
		for x in range(floori((round_.position.x - 1.0) / SQUARE), floori((round_.end.x + 1.0) / SQUARE) + 1):
			for z in range(floori((round_.position.z - 1.0) / SQUARE), floori((round_.end.z + 1.0) / SQUARE) + 1):
				var square := Vector2i(x, z)
				_in_square[square] = _in_square.get(square, PackedInt32Array()) + PackedInt32Array([i])


## Has the planks over the water be what is under somebody on them ([method GroundHeight.floor_under]), on [param terrain] (#500).
func bridge(terrain: Terrain3D) -> void:
	var others := RootBridges.of(terrain)
	for plot in plots:
		for i in plot.decks.size() if others != null else 0:
			var floor_ := Node3D.new()
			floor_.set_meta(RootBridges.FLOOR, plot.decks[i])
			floor_.set_meta(RootBridges.HALF, plot.halves[i])
			others.put(floor_, Transform3D.IDENTITY)


## Gives [param house] the light that is there.
func light(house: House) -> void:
	house.clock = clock
	if environment != null:
		house.light_by(environment, sun_cycle, walker, _undimmed)


## The house with that [param id], or null.
func find(id: String) -> TownHouse:
	for one in houses:
		if one.id == id:
			return one
	return null


## The house in one of whose rooms [param at] is, or null.
func house_at(at: Vector3) -> TownHouse:
	for i in _in_square.get(_square_of(at), PackedInt32Array()):
		if is_finite(houses[i].floor_at(at)):
			return houses[i]
	return null


## The height of the floor of a room under [param at], NAN when that is in none.
func floor_at(at: Vector3) -> float:
	for i in _in_square.get(_square_of(at), PackedInt32Array()):
		var height := houses[i].floor_at(at)
		if is_finite(height):
			return height
	return NAN


## Where one stands in the room of a house that is called [param place], as "hobday.kitchen", or Vector3.INF.
func stand_in(place: String) -> Vector3:
	var one := find(place.get_slice(".", 0)) if place.count(".") == 1 else null
	return one.stand_in(place.get_slice(".", 1)) if one != null else Vector3.INF


## The plot round the house with that [param id], or the one without a house that is called so, or null.
func plot_of(id: String) -> TownPlot:
	for one in plots:
		if one.id == id:
			return one
	return null


## Where somebody stands who comes to [param house], and which way they look then, both as x and z: before the gate of its plot, or else before its front door.
func before(house: TownHouse) -> Array[Vector2]:
	var plot := plot_of(house.id)
	if plot == null or not plot.stands.has("gate"):
		return house.before_door()
	var from := Vector2(plot.stands.gate.x, plot.stands.gate.z)
	var door := house.before_door(0.0)[0]
	return [from, from.direction_to(door)]


## How high the grass may be at a place, against what it is outside the towns.
func grass_at(x: float, z: float) -> float:
	var found := 1.0
	for one in grass:
		found = minf(found, one.at(x, z))
	return found


## Those that are at most [param far] metres from somewhere in [param area], of x and z.
func near(area: Rect2, far := 4.0) -> Array[TownHouse]:
	var found: Array[TownHouse] = []
	for one in houses:
		var box := one.transform * one._box
		if Rect2(box.position.x, box.position.z, box.size.x, box.size.z).grow(far).intersects(area, true):
			found.append(one)
	return found


## Whether a wall is at most [param far] metres from [param at], or that is in a house.
func is_in_the_way(at: Vector3, far: float) -> bool:
	return near(Rect2(at.x, at.z, 0.01, 0.01), far).any(func(one: TownHouse) -> bool: return one.away_from(at.x, at.z, far) < far)


## Has what is near [param at] be solid now, for who is put there.
func solidify_near(at: Vector3) -> void:
	for one in plots:
		if one.away(at) < SOLID_NOW:
			one.solidify()
	for one in houses:
		var away := one.away(at)
		if away < SOLID_NOW:
			one.solidify()
			one.go_by(away)


func _process(_delta: float) -> void:
	if walker == null:
		return
	var at := walker.global_position
	# The nearest first: [metres, house].
	var by_distance: Array[Array] = []
	for one in houses:
		by_distance.append([one.away(at), one])
		if clock != null:
			one.burn(clock.hour)
	by_distance.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var did := false
	for one in plots:
		did = one.go_by(one.away(at), did) or did
	for i in by_distance.size():
		did = by_distance[i][1].go_by(by_distance[i][0], did, i == 0, i < MOST_SHOWN) or did


func _exit_tree() -> void:
	for kind in _kinds:
		kind.stop()


static func _square_of(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / SQUARE), floori(at.z / SQUARE))
