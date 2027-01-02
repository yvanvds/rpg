extends Node3D
## A walk round and through a house, or through all of them (#494), on a bare piece of ground, by day and at night, with the game's own light, wind and player (#492; docs/design/houses.md, "To walk through one"). It needs no
## built world.
##
##     godot scenes/debug/house_look.tscn                                   # the Hobdays' house, from before its front door, in the afternoon
##     godot scenes/debug/house_look.tscn -- --at landing --hour 22         # in a room, by its id, at night
##     godot scenes/debug/house_look.tscn -- --body tallest_elf             # as another body: one of BODIES
##
##     godot scenes/debug/house_look.tscn -- --house brindle                # another house, by its household
##     godot scenes/debug/house_look.tscn -- --house brindle --at -4,9      # from there: metres from its middle to the right and to the front
##     godot scenes/debug/house_look.tscn -- --house all --at quillwort     # all that are built, side by side along a lane; from its head, or from before one of them
##     godot scenes/debug/house_look.tscn -- --town reedby                  # the same, with only the houses of that town (#523); also with --at
##
## Round it lies its plot (#495; docs/design/plots.md), and on that one can also stand at the places which it names:
##
##     godot scenes/debug/house_look.tscn -- --house brindle --at gate      # or yard, garden, back: what the plot has
##     godot scenes/debug/house_look.tscn -- --house brindle --slope 6      # on land that falls so many degrees towards the front and the right
##     godot scenes/debug/house_look.tscn -- --house brindle --plot none    # without it
##     godot scenes/debug/house_look.tscn -- --house beehive_museum --at 9 --look 90   # a plot that has no house (#498), from one of its places, looking east: 0 is north
##
##     godot scenes/debug/house_look.tscn -- --at 2.1,3.05,-1.4 --look 80 --pitch -10 --zoom 2 --body elf,1.02   # exactly there, and so (exact_view.gd)
##
## A house of a town on a lake (#500) has the lake round it, or at its back, as its plot says.
##
## H goes on to the next hour, B to the next body, V to the next wind, and F shows where the furniture has its place. The usual key opens a door, and Esc the settings (#520). F2 writes down what is wrong there ([PlaytestNotes], #534).

const BuiltRegions := preload("res://tools/worldgen/built_regions.gd")
const PlotBuilder := preload("res://tools/plots/plot_builder.gd")
const ExactView := preload("res://scripts/debug/exact_view.gd")
const USAGE := "-- [--house ID|all] [--town TOWN] [--at ROOM|PLACE|front|back|left|right|X,Z|X,Y,Z|HOUSE] [--hour HOUR]... [--body BODY|RACE[,HEIGHT]] [--pitch DEGREES] [--zoom METRES] [--facing DEGREES] [--wind LEVEL] [--slope DEGREES] [--plot ID|none] [--look DEGREES]"
const HOUSE := "res://assets/houses/%s.scn"
## What says of which town a house is.
const ABOUT := "res://data/houses/%s.json"
const FIRST := "hobday"
const ALL := "all"
## Of all houses along a lane: how far their fronts are from its middle, and metres between two of them.
const LANE := 9.0
const BETWEEN := 6.0
## The same of their plots.
const LANE_OF_PLOTS := 4.0
const BETWEEN_PLOTS := 3.0
const GROUND := "res://assets/ground/soil_turf_%s.webp"
const HOURS: Array[float] = [15.0, 19.6, 23.0, 8.0]
## A body: its race, and how high its height slider is, 0 to 1; or below 0 as the race has it.
const BODIES := {"human": ["human", -1.0], "tallest_elf": ["elf", 1.0], "gnome": ["gnome", -1.0], "dwarf": ["dwarf", -1.0]}
const NEXT_HOUR := KEY_H
const NEXT_BODY := KEY_B
const NEXT_WIND := KEY_V
const FURNITURE := KEY_F
## Metres from the house where one begins outside.
const BEFORE := 8.0
## How far the ground goes on round one that has a cellar.
const FAR := 500.0
const TILE := 3.0  # Metres that the texture of the ground is wide.
## A slope goes one way: towards the front and a little to the right. The house stands on the highest of the ground under it, which was filled up where it was lower by more than LEVELLED, so that its own steps reach the ground
## (in a town, tools/worldgen/ gives it more of them instead); round it that is done DUG_ROUND metres far, and over BANK metres it goes over into the land. The land goes on for SLOPE_FAR metres, and BEYOND metres past a plot that is larger.
const SLOPES := Vector2(0.35, 0.94)
const LEVELLED := 0.15
const DUG_ROUND := 1.6
const BANK := 5.0
const SLOPE_FAR := 90.0
const BEYOND := 20.0
const WATER := "res://assets/plots/water.tres"
## So deep one goes into a lake without a deck or steps.
const WADES := 0.3


## The water of a house in a lake.
class Lake:
	extends WaterLevel
	var level := 0.0
	var bed: Callable

	func at(where: Vector3) -> Water:
		var here := Water.new()
		here.kind = LAKE
		here.level = level
		here.surface = level
		here.ground = bed.call(Vector2(where.x, where.z))
		return here if here.ground < level else null


## What it is started with, as USAGE has it.
var arguments := OS.get_cmdline_user_args()
var house: House
## The same, or all of them.
var houses: Array[House] = []
## The plot of each of them that has one.
var plots: Dictionary[House, Plot] = {}
## What laid out the plot of the house that is there alone: it knows its decks ([method stands_at]).
var _builder: PlotBuilder
## What is wrong with the arguments, or "".
var problem := ""
## What the owner writes down while playing (#534), or null in a release.
var notes: PlaytestNotes

var _hours: Array[float] = []
var _body := "human"
var _wind: Wind
var _places: Node3D
var _slope := 0.0
## The lake, or {}: "level", "bed", and where there is a shore, "from", the place where the land begins to fall, and "to", where it is as deep as that.
var _lake := {}
var _stands_on := Rect2()

@onready var _player: Player = $Player


func _ready() -> void:
	notes = PlaytestNotes.add_to(self)
	var asked := {"--house": [""], "--town": [""], "--at": ["front"], "--hour": [], "--body": ["human"], "--wind": ["breeze"], "--slope": ["0"], "--plot": [""], "--look": [""], "--pitch": [], "--zoom": [], "--facing": []}
	for i in range(0, arguments.size(), 2):
		if i + 1 >= arguments.size() or not asked.has(arguments[i]) or arguments[i] in ["--hour", "--pitch", "--zoom", "--facing"] and not arguments[i + 1].is_valid_float():
			problem = "it does not know %s" % " ".join(arguments.slice(i, i + 2))
		elif arguments[i] == "--hour":
			asked["--hour"].append(arguments[i + 1])
		else:
			asked[arguments[i]] = [arguments[i + 1]]
	var id: String = asked["--house"][0]
	var town: String = asked["--town"][0]
	if id.is_empty():
		id = FIRST if town.is_empty() else ALL
	var is_all := id == ALL
	_slope = tan(deg_to_rad(clampf(asked["--slope"][0].to_float(), 0.0, 20.0))) if not is_all else 0.0
	if is_all:
		_build_lane(asked["--plot"][0] != "none", town)
	elif not town.is_empty():
		problem = "--town shows all houses of a town, not only %s" % id
	elif problem.is_empty() and not ResourceLoader.exists(HOUSE % id) and PlotBuilder.read(id).get("house", "") != "none":
		problem = "there is no house %s" % id
	if not BODIES.has(asked["--body"][0]) and ExactView.body_of(asked["--body"][0]) == null:
		problem = "there is no body %s" % asked["--body"][0]
	if not Wind.LEVELS.has(asked["--wind"][0]):
		problem = "there is no wind %s" % asked["--wind"][0]
	if problem.is_empty():
		if not is_all:
			houses = [(load(HOUSE % id) as PackedScene).instantiate() if ResourceLoader.exists(HOUSE % id) else _no_house()]
			var all := _all_of(houses[0])
			_stands_on = Rect2(all.position.x, all.position.z, all.size.x, all.size.z)
			_lay_plot(houses[0], asked["--plot"][0] if not asked["--plot"][0].is_empty() else id)
		house = houses[0]
		var place := _place_of(asked["--at"][0])
		if place.is_empty() and is_all:
			problem = "there is no house %s" % asked["--at"][0]
		elif place.is_empty():
			problem = "there is no room or place %s: %s" % [asked["--at"][0], ", ".join(house.rooms.map(func(room: Dictionary) -> String: return room.id) + (plots[house].stands.keys() if plots.has(house) else []))]
		else:
			_player.position = place[0]
			_player.look_toward(place[1] if asked["--look"][0].is_empty() else Vector3.FORWARD.rotated(Vector3.UP, -deg_to_rad(asked["--look"][0].to_float())))
	if not problem.is_empty():
		for one in houses:
			if plots.has(one):
				plots[one].free()
			one.free()
		printerr("house_look.gd: %s; usage: %s" % [problem, USAGE])
		if get_tree().current_scene == self:
			get_tree().quit(2)
		return
	($SettingsScreen as SettingsScreen).setup(_player)
	_lay_ground()
	_hours.assign(asked["--hour"].map(func(hour: String) -> float: return fposmod(hour.to_float(), 24.0)) if not asked["--hour"].is_empty() else HOURS)
	_wind = Wind.new()
	_wind.fixed = Wind.LEVELS[asked["--wind"][0]]
	add_child(_wind)
	var light := BuiltRegions.light()
	add_child(light)
	var clock := get_node(^"/root/GameClock")
	clock.paused = true
	clock.hour = _hours[0]
	var cycle := SunCycle.new()
	cycle.world_environment = light
	add_child(cycle)
	for one in houses:
		# Until _process() says which of them have probes.
		if houses.size() > 1:
			one.is_lit = false
			one.lights_who_is_in = false
		add_child(one)
		one.light_by(light, cycle, _player)
		if plots.has(one):
			one.add_child(plots[one])
	_sow()
	# Before anything is drawn.
	_process(0.0)
	if asked["--body"][0] != "human":
		be(asked["--body"][0])
	var view := {}
	for flag: String in ["--pitch", "--zoom", "--facing"]:
		if not asked[flag].is_empty():
			view[flag] = asked[flag][0]
	ExactView.set_view(_player, view)
	if notes != null:
		notes.begin(_player)


## Gives the player that [param body], one of [constant BODIES] or a race with a height (exact_view.gd).
func be(body: String) -> void:
	_body = body
	if not BODIES.has(body):
		_player.set_appearance(ExactView.body_of(body))
		return
	var race: String = BODIES[body][0]
	var look := CharacterAppearance.preset(race)
	if BODIES[body][1] >= 0.0:
		var span := CharacterRaces.get_default().slider_range(race, &"height")
		look.set_value(&"height", lerpf(span[0], span[1], BODIES[body][1]))
	_player.set_appearance(look)


## In the middle of a plot that has no house.
static func _no_house() -> House:
	var none := House.new()
	var doors := Node3D.new()
	doors.name = "Doors"
	none.add_child(doors)
	return none


## Puts all houses, or only those of [param town], on both sides of a lane along X, their fronts to it, each with room for how wide it is, or its plot.
func _build_lane(with_plots: bool, town: String) -> void:
	var ids: Array[String] = []
	for file in ResourceLoader.list_directory("res://assets/houses"):
		if file.ends_with(".scn") and (town.is_empty() or _town_of(file.get_basename()) == town):
			ids.append(file.get_basename())
	if ids.is_empty():
		problem = "there is no town %s with houses" % town
		return
	ids.sort()
	for id in ids:
		var one: House = (load(HOUSE % id) as PackedScene).instantiate()
		one.name = id
		houses.append(one)
	if with_plots:
		_lay_plots(ids)
	var gone := [0.0, 0.0]
	for one in houses:
		var side := 0 if gone[0] <= gone[1] else 1
		var all := _all_of(one)
		var box := Rect2(all.position.x, all.position.z, all.size.x, all.size.z)
		if plots.has(one):
			box = box.merge(plots[one].reaches)
		var way := 1.0 if side == 0 else -1.0
		one.rotation.y = 0.0 if side == 0 else PI
		var low := box.position.x if side == 0 else -box.end.x
		one.position = Vector3(gone[side] - low, 0.0, -way * ((LANE_OF_PLOTS if plots.has(one) else LANE) + box.end.y))
		gone[side] += box.size.x + (BETWEEN_PLOTS if plots.has(one) else BETWEEN)


## The id of the town that the house [param id] is of, or "".
static func _town_of(id: String) -> String:
	var about: Variant = JSON.parse_string(FileAccess.get_file_as_string(ABOUT % id)) if FileAccess.file_exists(ABOUT % id) else null
	return about.get("town", "") if about is Dictionary else ""


## Lays out the plot [param id] round [param one], if there is one.
func _lay_plot(one: House, id: String) -> void:
	var how := PlotBuilder.read(id)
	_lake = how.get("lake", {})
	if not _lake.is_empty():
		how.water = _lake.level
	if how.is_empty():
		if id != "none" and id != one.name and id in arguments:
			problem = "there is no plot %s" % id
		return
	var builder := PlotBuilder.new()
	var plot := builder.build(how, one if not one.rooms.is_empty() else null, ground_at)
	if plot == null:
		problem = "the plot %s is wrong: %s" % [id, "; ".join(builder.problems)]
		return
	plots[one] = plot
	_builder = builder


## All at the same time, or one waits half a minute for them.
func _lay_plots(ids: Array[String]) -> void:
	var builders: Array[PlotBuilder] = []
	var of: Array[House] = []
	for i in ids.size():
		var how := PlotBuilder.read(ids[i])
		if how.is_empty():
			continue
		var builder := PlotBuilder.new()
		if builder.begin(how, houses[i], ground_at):
			builders.append(builder)
			of.append(houses[i])
		else:
			problem = "the plot %s is wrong: %s" % [ids[i], "; ".join(builder.problems)]
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(func(i: int) -> void: builders[i].work(), builders.size()))
	for i in builders.size():
		plots[of[i]] = builders[i].finish()


## How high the ground is at [param at], x and z seen from the house, against where that stands.
func ground_at(at: Vector2) -> float:
	if not _lake.is_empty():
		var deep: float = _lake.bed + 0.12 * sin(at.x * 0.4 + 1.0) * sin(at.y * 0.33)
		if not _lake.has("from"):
			return deep
		var from := Vector2(_lake.from[0], _lake.from[1])
		var falls := Vector2(_lake.to[0], _lake.to[1]) - from
		var share := (at - from).dot(falls) / falls.length_squared() + 0.05 * sin((at - from).dot(falls.orthogonal().normalized()) * 0.45)
		return lerpf(0.0, deep, smoothstep(0.0, 1.0, share))
	if _slope == 0.0:
		return 0.0
	var box := _stands_on
	if not box.has_area():
		return -SLOPES.dot(at) * _slope + 0.25 * sin(at.x * 0.31 + 1.0) * sin(at.y * 0.27)
	var highest := maxf(-SLOPES.dot(box.position), maxf(-SLOPES.dot(box.end), maxf(-SLOPES.dot(Vector2(box.position.x, box.end.y)), -SLOPES.dot(Vector2(box.end.x, box.position.y))))) * _slope
	var land := -SLOPES.dot(at) * _slope - highest + 0.25 * sin(at.x * 0.31 + 1.0) * sin(at.y * 0.27)
	var away := at.distance_to(at.clamp(box.position, box.end))
	return lerpf(clampf(land, -LEVELLED, 0.0), land, smoothstep(DUG_ROUND, DUG_ROUND + BANK, away))


## How high what one stands on is at [param at]: the planks of a deck of its plot, at least [param inside] metres from their edge, or else the ground. NAN where that is a lake too deep to wade in.
func stands_at(at: Vector2, inside := 0.0) -> float:
	var high := _builder.floor_at(at, -inside) if _builder != null else ground_at(at)
	return NAN if has_lake() and high < float(_lake.level) - WADES else high


## Whether its plot lies in or at a lake.
func has_lake() -> bool:
	return not _lake.is_empty()


## The box round all rooms of [param one].
static func _all_of(one: House) -> AABB:
	return one.rooms.map(func(room: Dictionary) -> AABB: return room.box).reduce(func(sum: AABB, box: AABB) -> AABB: return sum.merge(box)) if not one.rooms.is_empty() else AABB()


## Leaves the probes to as many houses as in the world, so that there are never more of them with more houses: Godot has room for 64, and stops with a crash past that ([member House.is_lit]).
## The [constant Towns.MOST_SHOWN] nearest each have the one that lights their rooms as one sees them through the windows, and those farther away have panes that are dark by then. Only the house that the player is in or
## nearest to has those of its rooms too, which are for who stands in them.
func _process(_delta: float) -> void:
	if houses.size() < 2:
		return
	# The nearest first: [metres, house].
	var by_distance: Array[Array] = []
	for one in houses:
		var here := one.to_local(_player.global_position)
		var box := _all_of(one)
		by_distance.append([here.distance_to(here.clamp(box.position, box.end)), one])
	by_distance.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	# From the farthest, so that what goes makes room before anything comes.
	for i in range(by_distance.size() - 1, -1, -1):
		var one: House = by_distance[i][1]
		if one.is_lit != (i < Towns.MOST_SHOWN):
			one.is_lit = i < Towns.MOST_SHOWN
		if one.lights_who_is_in != (i == 0):
			one.lights_who_is_in = i == 0


## [where one stands, and the way one looks] for the [param place], a room or a side of the house; [] when there is none.
func _place_of(place: String) -> Array:
	var exact := ExactView.place_of(place)
	if exact != Vector3.INF:
		return [exact, Vector3.FORWARD]
	if houses.size() == 1 and plots.has(house) and plots[house].stands.has(place):
		var there := plots[house].stands[place]
		var from := _all_of(house)
		var looks := there.clamp(from.position, from.end) - there
		return [there + Vector3.UP * 0.05, Vector3(looks.x, 0.0, looks.z).normalized() if Vector2(looks.x, looks.z).length() > 0.01 else Vector3.FORWARD]
	if houses.size() > 1:
		if place == "front":
			return [Vector3(-BEFORE, 0.0, 0.0), Vector3.RIGHT]
		for one in houses:
			if one.name == place:
				var before := one.transform * (_all_of(one).get_center() * Vector3(1, 0, 1))
				return [Vector3(before.x, 0.0, 0.0), -one.basis.z]
		return []
	const SIDES := {"front": Vector3.BACK, "back": Vector3.FORWARD, "left": Vector3.LEFT, "right": Vector3.RIGHT}
	if SIDES.has(place):
		var all := _all_of(house)
		var way: Vector3 = SIDES[place]
		var middle := all.get_center() * Vector3(1, 0, 1)
		var before := middle + way * (absf(way.dot(all.size)) / 2.0 + BEFORE)
		return [before + Vector3.UP * (ground_at(Vector2(before.x, before.z)) + 0.05), -way]
	var where := place.split_floats(",")
	if place.count(",") == 1 and place.replace(",", "").replace("-", "").replace(".", "").is_valid_int():
		var all := _all_of(house)
		var at := Vector3(where[0], ground_at(Vector2(where[0], where[1])) + 0.05, where[1])
		var to := at.clamp(all.position, all.end) - at
		return [at, Vector3(to.x, 0.0, to.z).normalized() if to.length() > 0.01 else Vector3.FORWARD]
	for room in house.rooms:
		if room.id == place:
			var box: AABB = room.box
			var stands: Vector3 = room.stands
			return [stands + Vector3.UP * 0.05, Vector3.LEFT if box.size.x > box.size.z else Vector3.FORWARD]
	return []


## For a note (#534): where [param at] is: "house" and "room", and with [param whole] also "plot", and the house that it is at most a metre from.
func note_place(at: Vector3, whole: bool) -> Dictionary:
	var found := {}
	for one in houses:
		var id := _id_of(one)
		var room := one.room_at(at)
		if room >= 0:
			found.house = id
			found.room = "%s.%s" % [id, one.rooms[room].id]
		elif whole and not one.rooms.is_empty() and not found.has("house") and _all_of(one).grow(1.0).has_point(one.to_local(at)):
			found.house = id
		var here := one.to_local(at)
		if whole and plots.has(one) and plots[one].reaches.has_point(Vector2(here.x, here.z)):
			found.plot = id
	return found


func note_is_ground(at: Vector3) -> bool:
	return at.y < (ground_at(Vector2(at.x, at.z)) if houses.size() == 1 else 0.0) and not houses.any(func(one: House) -> bool: return one.room_at(at) >= 0)


## What else a note says of here.
func note_facts() -> Dictionary:
	var clock := get_node(^"/root/GameClock")
	return {
		"goes": "Diving" if _player.diving else "Swimming" if _player.swimming else "Climbing" if _player.climbing else "On foot",
		"clock": {"hour": clock.hour, "time": clock.format_time()},
		"weather": {"wind": snappedf(_wind.strength, 0.01), "wind_is": Wind.level_of(_wind.strength)},
		"body": _body,
	}


## The arguments that put one back here: those that it was started with, but for where and when.
func note_command() -> Array[String]:
	var there := ExactView.of(_player)
	there["--body"] = _body
	there["--hour"] = "%.2f" % get_node(^"/root/GameClock").hour
	there["--wind"] = Wind.LEVELS.find_key(_wind.fixed)
	var words: Array[String] = []
	for i in range(0, arguments.size(), 2):
		if not there.has(arguments[i]):
			words.append_array([arguments[i], arguments[i + 1]])
	for flag in there:
		words.append_array([flag, there[flag]])
	return words


## The house that [param one] is, by its household.
func _id_of(one: House) -> String:
	if houses.size() > 1:
		return one.name
	var at := arguments.find("--house")
	return arguments[at + 1] if at >= 0 else FIRST


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if event.keycode == NEXT_HOUR:
		var clock := get_node(^"/root/GameClock")
		clock.hour = _hours[(_hours.find(clock.hour) + 1) % _hours.size()]
	elif event.keycode == NEXT_BODY:
		be(BODIES.keys()[(BODIES.keys().find(_body) + 1) % BODIES.size()])
	elif event.keycode == NEXT_WIND:
		_wind.fixed = Wind.LEVELS.values()[(Wind.LEVELS.values().find(_wind.fixed) + 1) % Wind.LEVELS.size()]
	elif event.keycode == FURNITURE:
		_show_furniture()


## Shows, or hides, a block with its name where each piece of furniture has its place.
func _show_furniture() -> void:
	if _places != null:
		_places.queue_free()
		_places = null
		return
	_places = Node3D.new()
	add_child(_places)
	for one in houses:
		var there := Node3D.new()
		there.transform = one.transform
		_places.add_child(there)
		for room in one.rooms:
			for thing: Dictionary in room.furniture:
				var box: AABB = thing.box
				var block := MeshInstance3D.new()
				var mesh := BoxMesh.new()
				mesh.size = box.size - Vector3.ONE * 0.04
				block.mesh = mesh
				block.position = box.get_center()
				block.transparency = 0.35
				there.add_child(block)
				var label := Label3D.new()
				label.text = "%s: %s" % [room.name, thing.for]
				label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				label.pixel_size = 0.003
				label.position = box.get_center() + Vector3.UP * (box.size.y / 2.0 + 0.2)
				there.add_child(label)


## Grass everywhere but where somebody took it away.
func _sow() -> void:
	var grass := LookGrass.new()
	grass.player = _player
	grass.wind = _wind
	var holes: Array[Rect2] = []
	for one in houses:
		for cellar in one.cellars():
			var box := one.transform * cellar
			holes.append(Rect2(box.position.x, box.position.z, box.size.x, box.size.z).grow(House.INTO_CELLAR_WALLS))
	grass.height = func(at: Vector2) -> float: return NAN if holes.any(func(hole: Rect2) -> bool: return hole.has_point(at)) or not _lake.is_empty() and ground_at(at) < float(_lake.level) else ground_at(at)
	grass.grows = func(at: Vector2) -> float:
		for one in houses:
			var here := one.transform.affine_inverse() * Vector3(at.x, 0.0, at.y)
			var flat := Vector2(here.x, here.z)
			if plots.has(one):
				if plots[one].reaches.has_point(flat):
					return plots[one].grass_at(flat)
			elif one.rooms.any(func(room: Dictionary) -> bool: return (room.box as AABB).grow(0.25).has_point(Vector3(flat.x, 0.5, flat.y))):
				return 0.0
		return 1.0
	add_child(grass)


func _lay_ground() -> void:
	var material := StandardMaterial3D.new()
	material.albedo_texture = load(GROUND % "albedo")
	material.normal_enabled = true
	material.normal_texture = load(GROUND % "normal")
	material.roughness = 1.0
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE / TILE
	($Ground/Mesh as MeshInstance3D).material_override = material
	var holes: Array[Rect2] = []
	for one in houses:
		for cellar in one.cellars():
			var box := one.transform * cellar
			holes.append(Rect2(box.position.x, box.position.z, box.size.x, box.size.z).grow(House.INTO_CELLAR_WALLS))
	if not _lake.is_empty():
		_lay_slope(material, holes)
		_fill_lake()
		return
	if _slope > 0.0:
		_lay_slope(material, holes)
		return
	if holes.is_empty():
		return
	# Of pieces, with nothing where a cellar is.
	var xs := [-FAR, FAR]
	var zs := [-FAR, FAR]
	for hole in holes:
		xs.append_array([hole.position.x, hole.end.x])
		zs.append_array([hole.position.y, hole.end.y])
	xs.sort()
	zs.sort()
	$Ground/Shape.queue_free()
	$Ground/Mesh.queue_free()
	for i in xs.size() - 1:
		for j in zs.size() - 1:
			var middle := Vector2(xs[i] + xs[i + 1], zs[j] + zs[j + 1]) / 2.0
			if holes.any(func(hole: Rect2) -> bool: return hole.has_point(middle)):
				continue
			var size := Vector3(xs[i + 1] - xs[i], 1.0, zs[j + 1] - zs[j])
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = size
			shape.shape = box
			shape.position = Vector3(middle.x, -0.5, middle.y)
			$Ground.add_child(shape)
			var piece := MeshInstance3D.new()
			var mesh := PlaneMesh.new()
			mesh.size = Vector2(size.x, size.z)
			piece.mesh = mesh
			piece.material_override = material
			piece.position = Vector3(middle.x, 0.0, middle.y)
			$Ground.add_child(piece)


## Still water, in which one swims.
func _fill_lake() -> void:
	var water := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2.ONE * 2.0 * SLOPE_FAR
	water.mesh = mesh
	water.material_override = load(WATER)
	water.position.y = _lake.level
	add_child(water)
	var lake := Lake.new()
	lake.level = _lake.level
	lake.bed = ground_at
	add_child(lake)
	_player.water = lake


## The same as a slope, with a height for each metre and a half; and nothing where a cellar is.
func _lay_slope(material: Material, holes: Array[Rect2]) -> void:
	const STEP := 0.5
	var far := SLOPE_FAR
	for one: House in plots:
		var box: Rect2 = plots[one].reaches
		for edge: float in [-box.position.x, -box.position.y, box.end.x, box.end.y]:
			far = maxf(far, ceilf((edge + BEYOND) / 10.0) * 10.0)
	var wide := roundi(2.0 * far / STEP) + 1
	var heights := PackedFloat32Array()
	var solid := PackedFloat32Array()
	for z in wide:
		for x in wide:
			var at := Vector2(x, z) * STEP - Vector2.ONE * far
			var high := ground_at(at)
			heights.append(high)
			solid.append(NAN if holes.any(func(hole: Rect2) -> bool: return hole.has_point(at)) else high)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in wide:
		for x in wide:
			surface.add_vertex(Vector3(x * STEP - far, heights[z * wide + x], z * STEP - far))
	for z in wide - 1:
		for x in wide - 1:
			var a := z * wide + x
			if not [a, a + 1, a + wide, a + wide + 1].any(func(i: int) -> bool: return is_nan(solid[i])):
				for i: int in [a, a + 1, a + wide, a + 1, a + wide + 1, a + wide]:
					surface.add_index(i)
	surface.generate_normals()
	var piece := $Ground/Mesh as MeshInstance3D
	piece.mesh = surface.commit()
	piece.material_override = material
	var shape := HeightMapShape3D.new()
	shape.map_width = wide
	shape.map_depth = wide
	shape.map_data = solid
	($Ground/Shape as CollisionShape3D).shape = shape
	($Ground/Shape as CollisionShape3D).scale = Vector3(STEP, 1.0, STEP)
