extends Node3D
## A walk on the built continent (#268; docs/design/world-building.md, "A walk on the
## continent"): its ground, its lakes, rivers and sea, and the game's own player.
## Grass grows on it (#283, #330), and trees where data/world/forests.json has a forest (#408). The game is played on the same world, by a script that
## extends this one, without its arguments and with the player's clothes, clock and saves:
## scripts/world/continent.gd (#378).
##
##     godot scenes/debug/world_walk.tscn
##     godot scenes/debug/world_walk.tscn -- --at mirrormere             # an id of the layout
##     godot scenes/debug/world_walk.tscn -- --at old_grove              # so are the settlements
##     godot scenes/debug/world_walk.tscn -- --at 1200,-300 --look 90    # x,z, and degrees from north over east
##     godot scenes/debug/world_walk.tscn -- --at 1200,41.5,-300 --pitch -10 --zoom 3 --body gnome   # exactly there, and so (exact_view.gd); with --fly in flight
##     godot scenes/debug/world_walk.tscn -- --at ground_desert          # each ground, and where two meet (ground_places.gd)
##     godot scenes/debug/world_walk.tscn -- --world DIR
##     godot scenes/debug/world_walk.tscn -- --no-grass                  # the bare ground
##     godot scenes/debug/world_walk.tscn -- --no-trees                  # without the trees
##     godot scenes/debug/world_walk.tscn -- --no-rocks                  # without the rocks
##     godot scenes/debug/world_walk.tscn -- --no-wonders                # without the mushrooms, the crystals and the ice
##     godot scenes/debug/world_walk.tscn -- --no-meadows                # without the flowers and the bushes of the open land
##     godot scenes/debug/world_walk.tscn -- --no-fields                 # without what grows and stands on the fields
##     godot scenes/debug/world_walk.tscn -- --no-towns                  # without the houses of the towns
##     godot scenes/debug/world_walk.tscn -- --at hobday                 # before the front door of a house (#493), and with hobday.landing in one of its rooms
##     godot scenes/debug/world_walk.tscn -- --wind storm                # calm, breeze, fair, strong, storm, or 0 to 1
##     godot scenes/debug/world_walk.tscn -- --hour 23                   # by the sun and the moons at that hour, and it stays that hour
##
## F flies (sprint is faster, jump rises) and lands again; P opens the list of places, with a search bar.
## G takes the grass away and brings it back. V goes from the wind that the clock gives to a calm, a breeze and so on to
## a storm, and back. F2 writes down what is wrong there ([PlaytestNotes], #534).
## Without a built world it says how to build one.

const BuiltRegions := preload("res://tools/worldgen/built_regions.gd")
const BuiltWater := preload("res://tools/worldgen/built_water.gd")
const GroundPlaces := preload("res://scripts/debug/ground_places.gd")
const ExactView := preload("res://scripts/debug/exact_view.gd")
const USAGE := "-- [--at PLACE|X,Z|X,Y,Z] [--look DEGREES] [--pitch DEGREES] [--zoom METRES] [--facing DEGREES] [--body RACE[,HEIGHT]] [--fly] [--world DIR] [--no-grass] [--no-trees] [--no-rocks] [--no-wonders] [--no-meadows] [--no-fields] [--no-towns] [--wind LEVEL|0..1] [--hour HOUR]"
const FLY := &"world_walk_fly"
const PLACES := &"world_walk_places"
const GRASS := &"world_walk_grass"
const WIND := &"world_walk_wind"
## The scene's own actions, which it adds to the Input Map while it runs.
const KEYS := {FLY: KEY_F, PLACES: KEY_P, GRASS: KEY_G, WIND: KEY_V}
const CONVERSATION := "res://scenes/ui/conversation.tscn"
const BUILD_REGIONS := "tools/worldgen/build_regions.py"
const BUILD_COMMANDS := "tools/worldgen/build_ground.py\ntools/worldgen/build_trees.py\ntools/worldgen/build_groves.py\ntools/worldgen/build_rocks.py\ntools/worldgen/build_wonders.py\ntools/worldgen/build_fields.py\ntools/worldgen/build_towns.py\n" + BUILD_REGIONS \
		+ "\ntools/worldgen/build_water.py\ntools/worldgen/build_meadows.py"
## The rings of the ground's mesh, enough to see across the whole continent.
const GROUND_LODS := 7
const SEE := 30000.0
## Flying stays this far above the ground and the sea.
const ABOVE := 0.5
## A body this far under the ground has fallen through it.
const FALLEN := 2.0
## Metres that a place on foot may be under the ground, or above water, before the player is put down there anew: the ground is another one, from a later build.
const OFF_GROUND := 0.3
## Who is so much above something solid stands on it.
const STANDS_ON := 0.4
## The nearest places that a note names, and how far from a wall one is by a house.
const NOTED_PLACES := 3
const BY_WALL := 1.5
## Who is put down comes from so many metres above the ground: higher than any stone, and in a cave
## under its roof.
const PUT_FROM := 2.5
const PUT_FROM_IN_CAVE := 0.3
## A place on the ground, and not in what is under it.
const FROM_ABOVE := 10000.0
## In front of the mouth of a cave, in metres.
const BEFORE_CAVE := 8.0
## Deeper than this under the sea one does not start on foot.
const WADE := 1.2
const LIST_SIZE := Vector2(380, 460)
## What a settlement of the layout can be.
const SETTLEMENTS := ["city", "town", "camp", "grove"]
## From how many sides one can arrive at a settlement, and how far from its middle, as parts of the way to its edge.
const SIDES := 16
const INWARD := [1.0, 0.75, 0.5, 0.25]
## One arrives where the ground rises at most so many metres in a metre, with no trunk nearer than this.
const STEEPEST := 0.6
const CLEAR_OF_TRUNKS := 2.0

## Where the world is built, and the layout with its places.
@export var world := "res://world_build"
@export var layout := "res://data/world/layout.json"
@export var caves_file := Caves.FILE
## An id of the layout, or "x,z"; the first fixed point if empty.
@export var start := ""
## Degrees from north over east; as the place has it if not a number.
@export var look := NAN
## With grass on the ground.
@export var with_grass := true
## With the trees of the forests.
@export var with_trees := true
## With the rocks outside the forests (#417).
@export var with_rocks := true
## With the mushrooms, the crystals and the ice (#419).
@export var with_wonders := true
## With the flowers and the bushes of the open land (#416).
@export var with_meadows := true
## False for a walk without what grows and stands on the fields.
@export var with_fields := true
## With the houses of the towns (#493).
@export var with_towns := true
## How strong the wind is, 0 to 1; it goes by the clock if not a number.
@export var wind_strength := NAN
## The hour that it stays, 0 to 24; the light of a clear day if not a number.
@export var hour := NAN
## How the player stands and looks there, beside [member look]: the flags of exact_view.gd that were given, with their values.
@export var view := {}
## In flight, at a [member start] of "x,y,z".
@export var in_flight := false
## How fast flying is, in m/s, and how many times that with sprint.
@export var fly_speed := 60.0
@export var fly_sprint := 5.0

## False for a scene that another script runs, with arguments of its own.
var read_arguments := true
var terrain: Terrain3D
## The sky and the sun.
var light: WorldEnvironment
var caves: Caves
## The bridges of living roots.
var bridges: RootBridges
var water: Node3D
## The stones of the brooks, or null, and the boulders of the rapids.
var stones: BrookStones
var boulders: BrookStones
## The wind that all on it goes by.
var wind: Wind
## The grass, or null.
var grass: GrassField
## The trees of the forests, or null.
var trees: TreeField
## The rocks outside the forests, or null.
var rocks: RockField
## The mushrooms, the crystals and the ice, or null.
var wonders: WonderField
## The voice of the burning bush (#462), and the window in which one talks with it; or null where it doesn't stand.
var talking_bush: TalkingBush
var conversation: Conversation
## The bushes of the open land, or null.
var bushes: TreeField
## The fields round the towns, or null.
var farmland: Farmland
## And what stands on them, or null.
var farm_things: FarmThings
## The houses, or null where none stand.
var towns: Towns
## The tracks in snow and sand.
var tracks: GroundTracks
## The glints on snow and sand, and what the wind blows of them.
var loose: LooseGround
## What the owner writes down while playing (#534), or null in a release.
var notes: PlaytestNotes
var flying := false
## How many times the player was under the ground and was put back: never, if all is well.
var falls := 0
## What is wrong, as the window says it; "" when the world is there.
var problem := ""

var _sea_level := 0.0
var _layout := {}
## Id -> the level of a lake's water, and id -> a river's line.
var _lakes := {}
var _rivers := {}
var _place := ""
var _list: BvList
## The ids of the places in the list, one for each row.
var _found := []
var _search: BvField
var _nothing: Label
var _scroll: ScrollContainer
var _list_window: BvWindow
var _status: Label

@onready var player: Player = %Player
## The settings (Esc), as in the game (#520).
@onready var settings_screen: SettingsScreen = %SettingsScreen
@onready var _ui: Control = %Root


func _ready() -> void:
	for action: StringName in KEYS:
		if not InputMap.has_action(action):
			var key := InputEventKey.new()
			key.physical_keycode = KEYS[action]
			InputMap.add_action(action)
			InputMap.action_add_event(action, key)
	if read_arguments:
		_read_arguments(OS.get_cmdline_user_args())
	notes = PlaytestNotes.add_to(self)
	var facts := BuiltRegions.facts(world)
	if problem.is_empty() and facts.is_empty():
		problem = "There is no built continent in %s. Build it from the project's folder, which takes about ten minutes, and start again:\n\n%s" \
				% [ProjectSettings.globalize_path(world), BUILD_COMMANDS]
	elif problem.is_empty() and not BuiltRegions.problem_of(facts).is_empty():
		problem = "The regions of the continent in %s are of another version: %s. Paint them again from the project's folder, which takes half a minute, and start again:\n\n%s" \
				% [ProjectSettings.globalize_path(world), BuiltRegions.problem_of(facts), BUILD_REGIONS]
	if problem.is_empty():
		_read_places()
		if start.is_empty():
			start = place_ids()[0]
		elif _coordinates(start) == Vector2.INF and not start in place_ids() and _room_of(start) == Vector3.INF and ExactView.place_of(start) == Vector3.INF:
			problem = "There is no place \"%s\". The places are:\n\n%s" % [start, ", ".join(place_ids())]
	if not problem.is_empty():
		_show_problem()
		return
	_open_world(facts)
	_let_there_be_light()
	wind = Wind.new()
	wind.fixed = wind_strength
	add_child(wind)
	if with_grass:
		_open_grass()
	if with_trees:
		_open_trees(facts)
	if with_rocks:
		_open_rocks(facts)
	if with_wonders:
		_open_wonders(facts)
	if with_meadows:
		_open_meadows(facts)
	if with_fields:
		_open_fields(facts)
	if with_towns:
		_open_towns(facts)
	tracks = GroundTracks.new()
	add_child(tracks)
	tracks.begin(terrain, player.water, player)
	loose = LooseGround.new()
	loose.wind = wind
	add_child(loose)
	loose.begin(terrain, player.water, player, light.get_node(^"Sun"))
	_arrive()
	settings_screen.setup(player)
	if towns != null and with_towns:
		towns.warm_up(player.get_node(^"%Camera3D"))
	_build_ui()
	if notes != null and _can_note_at_once():
		notes.begin(player)


## Whether one plays as soon as the world is there.
func _can_note_at_once() -> bool:
	return true


## Puts the player in the world for the first time.
func _arrive() -> void:
	ExactView.set_body(player, view)
	go_to(start, look)
	ExactView.set_view(player, view)


func _exit_tree() -> void:
	SunCycle.show_twilight(0.0)
	for action: StringName in KEYS:
		if InputMap.has_action(action):
			InputMap.erase_action(action)


func _unhandled_input(event: InputEvent) -> void:
	if player == null or not player.controls_enabled:
		return
	if event.is_action_pressed(FLY):
		if flying:
			land()
		else:
			fly()
	elif event.is_action_pressed(PLACES):
		open_places()
	elif grass != null and event.is_action_pressed(GRASS):
		grass.visible = not grass.visible
	elif event.is_action_pressed(WIND):
		change_wind()
	else:
		return
	get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if player == null:
		return
	var at := player.global_position
	_status.text = "%s   x %.0f   z %.0f   %.0f m up   wind %.2f, %s   %d fps" % [_how_one_goes(), at.x, at.z, at.y - _sea_level,
			wind.strength, Wind.level_of(wind.strength), Engine.get_frames_per_second()]


func _how_one_goes() -> String:
	return "Flying" if flying else "Diving" if player.diving else "Swimming" if player.swimming else "Climbing" if player.climbing else "On foot"


func _physics_process(delta: float) -> void:
	if player == null:
		return
	if flying:
		_move_in_flight(delta)
		return
	var at := player.global_position
	if not terrain.data.has_regionp(at):
		fly()
		player.show_message("Edge of the world", "Deep sea", "There is no ground from here on.")
	elif at.y < GroundHeight.floor_under(terrain, at, -INF) - FALLEN:
		falls += 1
		_put_down(at)


## The ids of all places: the layout's fixed points, features and settlements, in its order, and then the brooks, caves and grounds.
func place_ids() -> Array:
	return _layout.keys()


## Puts the player at [param where], an id of the layout, "x,z", "x,y,z" for exactly there, or a room of a house ("hobday.landing"), looking
## [param heading] degrees from north over east, or as the place has it. Where there
## is no ground to stand on, they fly. Returns whether there is such a place.
func go_to(where: String, heading := NAN) -> bool:
	var exact := ExactView.place_of(where)
	if exact != Vector3.INF:
		_place = where
		player.look_toward(ExactView.way_of(heading if is_finite(heading) else 0.0))
		stand_at(exact, in_flight)
		_show_round_player()
		return true
	var at := _coordinates(where)
	var toward := at + Vector2(0, -1)
	var in_room := _room_of(where)
	if in_room != Vector3.INF:
		at = Vector2(in_room.x, in_room.z)
		toward = at + Vector2(0, -1)
	elif at == Vector2.INF:
		if not _layout.has(where):
			return false
		var view := _view_of(where)
		at = view[0]
		toward = view[1]
	_place = where
	var direction := Vector2.from_angle(deg_to_rad(heading - 90.0)) if is_finite(heading) else (toward - at).normalized()
	player.look_toward(Vector3(direction.x, 0, direction.y))
	var place := Vector3(at.x, _sea_level, at.y)
	if in_room != Vector3.INF:
		_put_down(in_room + Vector3.UP * 0.1)
	elif GroundHeight.at(terrain, place, -INF) < _sea_level - WADE:
		player.global_position = place + Vector3.UP * 5.0
		fly()
	else:
		_put_down(place + Vector3.UP * FROM_ABOVE)
	_show_round_player()
	return true


## Has the player be exactly at [param at], in flight if they [param flies], unless they can't be there on foot: the ground may have changed.
func stand_at(at: Vector3, flies: bool) -> void:
	player.global_position = at
	# In a cave that is its floor, and not the hill over it.
	var ground := GroundHeight.floor_under(terrain, at, -INF)
	var there := player.water.at(at)
	# Over the water one can be on a bridge, or on the planks of a town.
	var highest := there.surface + OFF_GROUND if there != null and there.surface > ground else ground + PUT_FROM
	if flies or ground == -INF:
		player.reset_physics_interpolation()
		fly()
		return
	_make_ground_solid()
	if at.y < ground - OFF_GROUND or at.y > highest and not player.test_move(player.global_transform, Vector3.DOWN * STANDS_ON):
		_put_down(at)
		return
	flying = false
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	player.set_physics_process(true)


## Has the ground and the grass round the player there at once.
func _show_round_player() -> void:
	terrain.snap()
	if grass != null:
		grass.snap()


## Lets the player fly, from where they are.
func fly() -> void:
	flying = true
	player.velocity = Vector3.ZERO
	player.leave_water()
	player.set_physics_process(false)
	# A standing body in the air is only in the way. On foot the player shows it again.
	(player.get_node(^"%Visual") as Node3D).hide()


## Puts the flying player on the ground below, or on the floor of the cave they are in, or in the water over it, if there is any.
func land() -> void:
	if is_finite(GroundHeight.floor_under(terrain, player.global_position)):
		_put_down(player.global_position)
	else:
		player.show_message("Cannot land", "Deep sea", "There is no ground here.", BvToasts.KIND_WARNING)


## Sets the wind to the next of its levels, and after the last to what the clock gives.
func change_wind() -> void:
	var next := Wind.LEVELS.values().find(wind.fixed) + 1
	if next < Wind.LEVELS.size():
		wind.fixed = Wind.LEVELS.values()[next]
		player.show_message("Wind", str(Wind.LEVELS.keys()[next]).capitalize())
	else:
		wind.fixed = NAN
		player.show_message("Wind", "By the clock")


## Opens the list of places, all of them, with the focus in the search bar; it takes the player's controls.
func open_places() -> void:
	player.set_controls_enabled(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_search.value = ""
	_list_window.open()
	(_search.control as LineEdit).edit()
	_show_places("")
	_choose(maxi(_found.find(_place), 0))


## The ids of the places whose name, id or kind has [param text] in it, whatever the case; all of them if it is empty.
func find_places(text: String) -> Array:
	text = text.strip_edges().to_lower()
	return place_ids().filter(func(id: String) -> bool:
		return text.is_empty() or [_layout[id].name, id, _kind_of(id)].any(func(of: String) -> bool: return text in of.to_lower()))


## Has the list show the places with [param text] in them, and the first of those chosen.
func _show_places(text: String) -> void:
	var found := find_places(text)
	if found != _found:
		_found = found
		_list.clear()
		for id: String in found:
			_list.add_row(_layout[id].name, _kind_of(id))
	_nothing.text = "No place has \"%s\" in its name, id or kind." % text.strip_edges()
	_nothing.visible = found.is_empty()
	_scroll.visible = not found.is_empty()
	_choose(0)


func _kind_of(id: String) -> String:
	return str(_layout[id].get("type", "place")).capitalize()


## Selects a row, and scrolls to it once it has its place. The focus stays where it is.
func _choose(index: int) -> void:
	_list.select(index)
	if not get_tree().process_frame.is_connected(_scroll_to_chosen):
		get_tree().process_frame.connect(_scroll_to_chosen, CONNECT_ONE_SHOT)


func _scroll_to_chosen() -> void:
	if _list.selected >= 0:
		_scroll.ensure_control_visible(_list.get_rows()[_list.selected])


## The keys that are the list's while one types in the search bar.
func _on_search_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_down", true):
		_choose(_list.selected + 1)
	elif event.is_action_pressed(&"ui_up", true):
		_choose(_list.selected - 1)
	elif event.is_action_pressed(&"ui_text_submit"):
		if _list.selected >= 0:
			_list.activated.emit(_list.selected)
	elif event.is_action_pressed(&"ui_cancel"):
		_list_window.close()
	else:
		return
	_search.control.accept_event()


func get_places_window() -> BvWindow:
	return _list_window


func get_places_list() -> BvList:
	return _list


func get_places_search() -> BvField:
	return _search


## For a note (#534): where [param at] is: "house", "town" and "room", and with [param whole] also "plot" and "cave", and the house whose wall it is at; what there is of these.
func note_place(at: Vector3, whole: bool) -> Dictionary:
	var found := {}
	var house := towns.house_at(at) if towns != null else null
	if house != null:
		found.room = "%s.%s" % [house.id, house.room_at(at)]
	elif towns != null and whole:
		for one in towns.near(Rect2(at.x, at.z, 0.01, 0.01), BY_WALL):
			if one.away_from(at.x, at.z) < BY_WALL:
				house = one
	if house != null:
		found.house = house.id
		found.town = house.town
	if not whole:
		return found
	for plot in towns.plots if towns != null else []:
		if plot.away(at) == 0.0:
			found.town = plot.town
			# The common land, which has no id, lies under the plots too.
			if not plot.id.is_empty():
				found.plot = plot.id
	if at.y < GroundHeight.at(terrain, at, INF) - GroundHeight.SUNK:
		for cave in caves.get_caves():
			if is_finite(cave.shape.floor_at(cave.to_local(at))):
				found.cave = str(cave.name)
	return found


func note_is_ground(at: Vector3) -> bool:
	return at.y < GroundHeight.at(terrain, at, -INF) and not GroundHeight.is_under(terrain, at)


## What else a note says of here.
func note_facts() -> Dictionary:
	var at := Vector2(player.global_position.x, player.global_position.z)
	var near: Array[Dictionary] = []
	for id: String in place_ids():
		near.append({"id": id, "name": _layout[id].get("name", id), "kind": _kind_of(id), "metres": roundi(at.distance_to(_middle_of(_layout[id])))})
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.metres < b.metres)
	return {
		"goes": _how_one_goes(),
		"near": near.slice(0, NOTED_PLACES),
		"clock": _note_clock(),
		"weather": _note_weather(),
		"grass_is_shown": grass != null and grass.visible,
	}


## Without an hour it is always the same clear day.
func _note_clock() -> Dictionary:
	return {"hour": hour} if is_finite(hour) else {}


func _note_weather() -> Dictionary:
	return {"wind": snappedf(wind.strength, 0.01), "wind_is": Wind.level_of(wind.strength)}


## The arguments that put one back here, as this scene reads them.
func note_command() -> Array[String]:
	var words: Array[String] = []
	var there := ExactView.of(player)
	for flag in there:
		words.append_array([flag, there[flag]])
	if flying:
		words.append("--fly")
	if is_finite(hour):
		words.append_array(["--hour", "%.2f" % hour])
	words.append_array(["--wind", "%.2f" % wind.strength])
	if world != "res://world_build":
		words.append_array(["--world", world])
	if grass == null or not grass.visible:
		words.append("--no-grass")
	var left_out := {"--no-trees": with_trees, "--no-rocks": with_rocks, "--no-wonders": with_wonders, "--no-meadows": with_meadows, "--no-fields": with_fields, "--no-towns": with_towns}
	for flag: String in left_out:
		if not left_out[flag]:
			words.append(flag)
	return words


func _put_down(at: Vector3) -> void:
	flying = false
	var put_from := PUT_FROM_IN_CAVE if GroundHeight.is_under(terrain, at) else PUT_FROM
	player.global_position = Vector3(at.x, GroundHeight.floor_under(terrain, at, at.y), at.z)
	_make_ground_solid()
	# From above, or they would be in a stone, or halfway in the ground of a steep slope, and not get out (#371).
	var above := player.global_transform.translated(Vector3.UP * put_from)
	var landing := KinematicCollision3D.new()
	if player.test_move(above, Vector3.DOWN * put_from, landing):
		player.global_position = above.origin + landing.get_travel()
	var there := player.water.at(player.global_position)
	if there != null:
		# In deep water they float, and do not start on the bed.
		player.global_position.y = maxf(player.global_position.y, there.level - player.get_float_depth())
	player.leave_water()
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	player.set_physics_process(true)
	# Forgets a jump asked for in the air.
	player.set_controls_enabled(player.controls_enabled)


## The collision is round the player: it has to be there before their next step.
func _make_ground_solid() -> void:
	terrain.collision.update()
	for solid: BrookStones in [stones, boulders]:
		if solid != null:
			solid.solidify_near(player.global_position)
	if trees != null:
		trees.solidify_near(player.global_position)
	if bushes != null:
		bushes.solidify_near(player.global_position)
	if rocks != null:
		rocks.solidify_near(player.global_position)
	if wonders != null:
		wonders.solidify_near(player.global_position)
	if towns != null:
		towns.solidify_near(player.global_position)


func _move_in_flight(delta: float) -> void:
	if not player.controls_enabled:
		return
	var input := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	var way := Basis.from_euler(Vector3(player.camera_pitch, player.camera_yaw, 0)) * Vector3(input.x, 0, input.y)
	if Input.is_action_pressed(&"jump"):
		way.y += 1.0
	var speed := fly_speed * (fly_sprint if Input.is_action_pressed(&"sprint") else 1.0)
	var at := player.global_position + way.limit_length() * speed * delta
	var lowest := GroundHeight.floor_under(terrain, at, _sea_level)
	if not GroundHeight.is_under(terrain, at):
		lowest = maxf(lowest, _sea_level)
	at.y = maxf(at.y, lowest + ABOVE)
	player.global_position = at


func _read_arguments(args: PackedStringArray) -> void:
	with_grass = not "--no-grass" in args
	with_trees = not "--no-trees" in args
	with_rocks = not "--no-rocks" in args
	with_wonders = not "--no-wonders" in args
	with_meadows = not "--no-meadows" in args
	with_fields = not "--no-fields" in args
	with_towns = not "--no-towns" in args
	in_flight = "--fly" in args
	args = PackedStringArray(Array(args).filter(func(arg: String) -> bool: return not arg in ["--fly", "--no-grass", "--no-trees", "--no-rocks", "--no-wonders", "--no-meadows", "--no-fields", "--no-towns"]))
	for i in range(0, args.size(), 2):
		var value := args[i + 1] if i + 1 < args.size() else ""
		if args[i] == "--at" and not value.is_empty():
			start = value
		elif args[i] == "--look" and value.is_valid_float():
			look = value.to_float()
		elif args[i] in ExactView.FLAGS and ExactView.is_valid(args[i], value):
			view[args[i]] = value
		elif args[i] == "--world" and not value.is_empty():
			world = value
		elif args[i] == "--wind" and Wind.LEVELS.has(value):
			wind_strength = Wind.LEVELS[value]
		elif args[i] == "--wind" and value.is_valid_float() and value.to_float() >= 0.0 and value.to_float() <= 1.0:
			wind_strength = value.to_float()
		elif args[i] == "--hour" and value.is_valid_float() and value.to_float() >= 0.0 and value.to_float() <= 24.0:
			hour = value.to_float()
		else:
			problem = "It does not know \"%s\". Start it with:\n\n%s" % [" ".join([args[i], value]).strip_edges(), USAGE]
			return


## "x,z" as a place, or Vector2.INF when it is something else.
static func _coordinates(text: String) -> Vector2:
	var parts := text.split(",")
	if parts.size() != 2 or not (parts[0].strip_edges().is_valid_float() and parts[1].strip_edges().is_valid_float()):
		return Vector2.INF
	return Vector2(parts[0].to_float(), parts[1].to_float())


## The light of [member hour], or that of the day: without a [SunCycle], what goes by it takes it for night, as what glows does. The game has a cycle of its own, which sets it anew.
func _let_there_be_light() -> void:
	if is_nan(hour):
		SunCycle.show_twilight(1.0)
		return
	var clock := get_node(^"/root/GameClock")
	clock.paused = true
	clock.hour = fposmod(hour, 24.0)
	var cycle := SunCycle.new()
	cycle.name = "SunCycle"
	cycle.world_environment = light
	add_child(cycle)
	caves.sun_cycle = cycle


func _open_world(facts: Dictionary) -> void:
	_sea_level = facts.sea_level
	light = BuiltRegions.light()
	add_child(light)
	terrain = BuiltRegions.open(world)
	add_child(terrain)
	caves = Caves.dig(terrain, light, player, caves_file)
	var camera: Camera3D = player.get_node(^"%Camera3D")
	camera.far = SEE
	terrain.set_camera(camera)
	terrain.set_collision_target(player)
	terrain.mesh_lods = GROUND_LODS
	player.water = BuiltWater.add_sea(terrain, _sea_level, light.get_node(^"Sun"))
	water = BuiltWater.open(world, player.water)
	add_child(water)
	stones = water.get_node_or_null(^"Stones")
	boulders = water.get_node_or_null(^"Boulders")
	for solid: BrookStones in [stones, boulders]:
		if solid != null:
			solid.make_solid(terrain, player)
	var water_facts := BuiltWater.facts(world)
	if water_facts.get("ground") != facts.ground:
		player.show_message("Lakes and rivers", "Not built" if water_facts.is_empty() else "Of an earlier ground",
				"Run tools/worldgen/build_water.py.", BvToasts.KIND_WARNING)
	caves.finish()
	bridges = RootBridges.build(terrain)
	for bridge in RootBridges.read():
		if not bridges.has_node(NodePath(String(bridge.id).to_pascal_case())) and bridge.id != start:
			_layout.erase(bridge.id)
	for cave in Caves.read(caves_file):
		if not caves.has_node(NodePath(cave.id)) and cave.id != start:
			_layout.erase(cave.id)  # There is no ground for it in this world.


func _open_grass() -> void:
	grass = GrassField.new()
	grass.wind = wind
	add_child(grass)
	grass.begin(terrain, player.water, player.get_node(^"%Camera3D"))
	grass.walker = player
	grass.grow_by_water(Shores.new(Shores.read(), Shores.read_features(layout), 1, BuiltWater.facts(world).get("small_lakes", [])), BuiltRegions.read_json(layout), Caves.read(caves_file))


func _open_trees(facts: Dictionary) -> void:
	trees = TreeField.open(world)
	if trees == null or trees.ground != facts.ground:
		player.show_message("Trees", "Not built" if trees == null else "Of an earlier ground", "Run tools/worldgen/build_trees.py.", BvToasts.KIND_WARNING)
	if trees != null:
		add_child(trees)
		trees.terrain = terrain
		trees.begin(player.get_node(^"%Camera3D"), light.get_node(^"Sun"), player)
		if grass != null:
			grass.grow_under(trees, BuiltRegions.read_json(layout), Caves.read(caves_file))


func _open_rocks(facts: Dictionary) -> void:
	if rocks == null or rocks.ground != facts.ground:
		player.show_message("Rocks", "Not built" if rocks == null else "Of an earlier ground", "Run tools/worldgen/build_rocks.py.", BvToasts.KIND_WARNING)
	if rocks != null:
		add_child(rocks)
		rocks.terrain = terrain
		rocks.begin_for(player.get_node(^"%Camera3D"), light.get_node(^"Sun"), player)
		if grass != null:
			grass.map.rocks = rocks


func _open_wonders(facts: Dictionary) -> void:
	if wonders == null or wonders.ground != facts.ground or wonders.trees != WonderField.trees_of(world):
		player.show_message("Mushrooms, crystals and ice", "Not built" if wonders == null else "Of an earlier ground, or of other trees", "Run tools/worldgen/build_wonders.py.",
				BvToasts.KIND_WARNING)
	if wonders != null:
		add_child(wonders)
		wonders.terrain = terrain
		wonders.begin_for(player.get_node(^"%Camera3D"), light.get_node(^"Sun"), player)
		if grass != null:
			grass.map.wonders = wonders
		talking_bush = TalkingBush.of(wonders, player)
		if talking_bush != null:
			add_child(talking_bush)
			conversation = (load(CONVERSATION) as PackedScene).instantiate()
			add_child(conversation)


func _open_meadows(facts: Dictionary) -> void:
	var meadows := Meadows.open(world)
	if meadows == null or meadows.ground != facts.ground:
		player.show_message("Meadows", "Not built" if meadows == null else "Of an earlier ground", "Run tools/worldgen/build_meadows.py.", BvToasts.KIND_WARNING)
	if meadows == null:
		return
	if grass != null:
		grass.bloom(meadows, trees, BuiltRegions.read_json(layout), Caves.read(caves_file))
	bushes = TreeField.open(world.path_join("meadows"), false)
	if bushes != null:
		bushes.name = "Bushes"
		add_child(bushes)
		bushes.terrain = terrain
		bushes.begin(player.get_node(^"%Camera3D"), light.get_node(^"Sun"), player)


func _open_fields(facts: Dictionary) -> void:
	farmland = Farmland.open(world)
	if farmland == null or farmland.ground != facts.ground:
		player.show_message("Fields", "Not built" if farmland == null else "Of an earlier ground", "Run tools/worldgen/build_fields.py.", BvToasts.KIND_WARNING)
	if farmland == null:
		return
	farm_things = FarmThings.on_fields(farmland)
	if farm_things != null:
		add_child(farm_things)
		farm_things.terrain = terrain
		farm_things.begin_for(player.get_node(^"%Camera3D"), light.get_node(^"Sun"), player)
		farm_things.bridge(terrain)
	if grass != null:
		grass.map.farm = farm_things
		grass.sow(farmland)


## The houses are opened with the places, for each is one.
func _open_towns(facts: Dictionary) -> void:
	if towns == null:
		return
	if towns.ground != facts.ground:
		player.show_message("Towns", "Of an earlier ground", "Run tools/worldgen/build_towns.py.", BvToasts.KIND_WARNING)
	towns.begin(player, light)
	towns.sun_cycle = get_node_or_null(^"SunCycle")
	terrain.add_child(towns)
	towns.bridge(terrain)
	if grass != null:
		grass.map.towns = towns


## Where one stands in the room of a house that is called that, or Vector3.INF.
func _room_of(where: String) -> Vector3:
	return towns.stand_in(where) if towns != null else Vector3.INF


func _read_places() -> void:
	var spec := BuiltRegions.read_json(layout)
	for place: Dictionary in spec.get("fixed_points", []) + spec.get("features", []):
		_layout[place.id] = place
	for place: Dictionary in spec.get("settlements", []):
		# One that is a fixed point too stays where that is, for there the game starts, and gets its kind.
		_layout[place.id] = _layout[place.id].merged({"type": place.kind}) if _layout.has(place.id) else place.merged({"type": place.kind})
	var waters := BuiltRegions.read_json(world.path_join("ground/water.json"))
	for lake: Dictionary in waters.get("lakes", []):
		_lakes[lake.id] = lake.level
	for river: Dictionary in waters.get("rivers", []):
		_rivers[river.id] = river.points
	# Of the brooks (#291) those with a name.
	for brook: Dictionary in waters.get("streams", []):
		if brook.name != "":
			_layout[brook.id] = brook.merged({"type": "brook", "at": brook.half})
	for cave in Caves.read(caves_file):
		var ahead := Vector2.from_angle(deg_to_rad(cave.heading - 90.0))
		var mouth := Vector2(cave.mouth[0], cave.mouth[1]) - ahead * BEFORE_CAVE
		_layout[cave.id] = {"id": cave.id, "name": cave.name, "type": "cave", "at": [mouth.x, mouth.y], "look": cave.heading}
	# The bridges of living roots (#464), from the path before them.
	for bridge in RootBridges.read():
		_layout[bridge.id] = {"id": bridge.id, "name": bridge.name, "type": "bridge", "at": bridge.start.slice(0, 2), "look": bridge.start[2]}
	# Of the trees (#410) too.
	for tree: Dictionary in BuiltRegions.read_json(world.path_join("trees/trees.json")).get("named", []):
		_layout[tree.id] = {"id": tree.id, "name": tree.name, "type": "tree", "at": [tree.x, tree.z], "from": tree.from}
	# The arches and the other rocks that one goes to see (#417).
	rocks = RockField.open(world) if with_rocks else null
	for rock: Dictionary in rocks.landmarks if rocks != null else []:
		_layout[rock.id] = {"id": rock.id, "name": rock.name, "type": "rock", "at": rock.from, "look": rock.look}
	# The large mushrooms, the crystals and the ice that one goes to see (#419).
	wonders = WonderField.open(world) if with_wonders else null
	for place: Dictionary in wonders.landmarks if wonders != null else []:
		_layout[place.id] = {"id": place.id, "name": place.name, "type": "wonder", "at": place.from, "look": place.look}
	# The houses (#493), from before their front doors, or from the gate of their plots (#497); and what else the file of a town names.
	towns = Towns.open(world) if with_towns else null
	for place: Dictionary in towns.places if towns != null else []:
		_layout[place.id] = {"id": place.id, "name": place.name, "type": "town_place", "at": place.at, "look": place.looks}
	for house: TownHouse in towns.houses if towns != null else []:
		var from := towns.before(house)
		_layout[house.id] = {"id": house.id, "name": "%s in %s" % [house.called, house.town.capitalize()], "type": "house", "at": [from[0].x, from[0].y], "look": rad_to_deg(from[1].angle()) + 90.0}
	# The passes, the summits and the fields in the snow (#441): they lie beside the layout that they fit.
	var climbs := layout.get_base_dir().path_join("climbs.json")
	for place: Dictionary in BuiltRegions.read_json(climbs).get("places", []) if FileAccess.file_exists(climbs) else []:
		_layout[place.id] = {"id": place.id, "name": place.name, "type": place.kind, "at": place.at, "look": place.look}
	# The small lakes with a name (#443), in the same way.
	var ponds := layout.get_base_dir().path_join("small_lakes.json")
	for lake: Dictionary in BuiltRegions.read_json(ponds).get("by_hand", []) if FileAccess.file_exists(ponds) else []:
		if lake.has("from"):
			_layout[lake.id] = {"id": lake.id, "name": lake.name, "type": "small_lake", "at": lake.from, "look": lake.look}
	if _layout.is_empty():
		_layout["middle"] = {"id": "middle", "name": "The Middle", "at": [0, 0]}
	for place: String in GroundPlaces.PLACES:
		_layout[GroundPlaces.PREFIX + place] = GroundPlaces.PLACES[place].merged({"type": "ground"})


## Where to stand to see the place [param id], and what to look at from there: the
## highest peak of a range, the shore of a lake or a coast, the bank of a river or a brook, the edge
## of a settlement, and else the middle.
func _view_of(id: String) -> Array[Vector2]:
	var place: Dictionary = _layout[id]
	var middle := _middle_of(place)
	match place.get("type", ""):
		"coast":
			return _walk_until(middle, Vector2(0, 8), func(height: float) -> bool: return height < _sea_level + 1.5)
		"lake" when _lakes.has(id):
			var shore := _walk_until(middle, Vector2(0, 4), func(height: float) -> bool: return height > _lakes[id] + 1.0)
			return [shore[1], middle]
		"river" when _rivers.has(id):
			var line: Array = _rivers[id]
			var half := line.size() / 2
			var here := Vector2(line[half][0], line[half][1])
			var on := Vector2(line[mini(half + 8, line.size() - 1)][0], line[mini(half + 8, line.size() - 1)][1])
			# The last of a point's numbers is how far from there the ground is dry.
			return [here + (on - here).normalized().orthogonal() * (line[half][-1] + 2.0), on]
		"brook":
			var halfway := Vector2(place.half[0], place.half[1])
			var down := (Vector2(place.end[0], place.end[1]) - halfway).normalized()
			return [halfway + down.orthogonal() * (place.width[1] / 2.0 + 2.5), halfway + down * 2.0]
		"tree":
			return [_point(place.from), middle]
		"mountains":
			return [_highest(place), Vector2.ZERO]
		"pass" when place.has("line"):
			return [middle, _point(place.line[-1])]
		var kind when kind in SETTLEMENTS and (place.has("radius") or place.has("outline")):
			return [_edge_of(place, middle), middle]
	return [middle, middle + Vector2.from_angle(deg_to_rad(place.get("look", 0.0) - 90.0))]


static func _point(numbers: Array) -> Vector2:
	return Vector2(numbers[0], numbers[1])


static func _middle_of(place: Dictionary) -> Vector2:
	if place.has("at") or place.has("center") or place.has("source"):
		return _point(place.get("at", place.get("center", place.get("source"))))
	if place.has("line"):
		return _point(place.line[place.line.size() / 2])
	var sum := Vector2.ZERO
	for corner: Array in place.outline:
		sum += _point(corner)
	return sum / place.outline.size()


## Where to arrive at the settlement [param place]: on its edge, in the south if one can stand there, else as near to that
## as one can, and else farther in.
func _edge_of(place: Dictionary, middle: Vector2) -> Vector2:
	for part: float in INWARD:
		for i in SIDES:
			# South, and then in turn a side more to the east and to the west.
			var side := (i + 1) / 2 * (1 if i % 2 == 0 else -1)
			var way := Vector2.DOWN.rotated(TAU * side / SIDES)
			var at := middle + way * _reach_of(place, middle, way) * part
			if _can_stand(at):
				return at
	return middle


## How far it is from the [param middle] of a settlement to its edge, going [param way].
static func _reach_of(place: Dictionary, middle: Vector2, way: Vector2) -> float:
	if place.has("radius"):
		return place.radius
	var reach := 0.0
	for i: int in place.outline.size():
		var crossing: Variant = Geometry2D.segment_intersects_segment(middle, middle + way * SEE, _point(place.outline[i - 1]), _point(place.outline[i]))
		if crossing != null:
			reach = maxf(reach, middle.distance_to(crossing))
	return reach


## Whether there is dry ground at [param at], not too steep, and no tree on it.
func _can_stand(at: Vector2) -> bool:
	var place := GroundHeight.on_ground(terrain, Vector3(at.x, NAN, at.y))
	if not is_finite(place.y) or place.y < _sea_level or player.water.at(place) != null:
		return false
	for step: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		if not absf(GroundHeight.at(terrain, place + step) - place.y) <= STEEPEST:
			return false
	if rocks != null and rocks.is_in_the_way(place, CLEAR_OF_TRUNKS) or wonders != null and wonders.is_in_the_way(place, CLEAR_OF_TRUNKS):
		return false
	if towns != null and towns.is_in_the_way(place, CLEAR_OF_TRUNKS):
		return false
	return not [trees, bushes].any(func(some: TreeField) -> bool: return some != null and Array(some.near(place, CLEAR_OF_TRUNKS)).any(some.is_solid))


## Goes from [param from] in steps until the ground is as [param found] wants it, or
## ends: [the last place before that, the first one there].
func _walk_until(from: Vector2, step: Vector2, found: Callable) -> Array[Vector2]:
	var at := from
	while true:
		var next := at + step
		var height := GroundHeight.at(terrain, Vector3(next.x, 0, next.y))
		if is_nan(height) or found.call(height):
			return [at, next]
		at = next
	return []


func _highest(range_of: Dictionary) -> Vector2:
	var reach: float = range_of.width / 2.0
	var box := Rect2(_point(range_of.line[0]), Vector2.ZERO)
	for point: Array in range_of.line:
		box = box.expand(_point(point))
	return _highest_in(_highest_in(box.grow(reach), 32.0).grow(32.0), 2.0).position


## The highest place on a grid over [param box], as a box of no size.
func _highest_in(box: Rect2, step: float) -> Rect2:
	var best := box.position
	var most := -INF
	for row in int(box.size.y / step) + 1:
		for column in int(box.size.x / step) + 1:
			var at := box.position + Vector2(column, row) * step
			var height := GroundHeight.at(terrain, Vector3(at.x, 0, at.y), -INF)
			if height > most:
				most = height
				best = at
	return Rect2(best, Vector2.ZERO)


func _show_problem() -> void:
	printerr("world_walk.gd: " + problem)
	if towns != null:
		towns.free()
	# There is nothing to stand on.
	player.free()
	player = null
	var window := BvWindow.create("World Walk")
	window.name = "Problem"
	window.get_close_button().hide()
	var text := Label.new()
	text.name = "Text"
	text.text = problem
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size.x = LIST_SIZE.x * 1.5
	window.body.add_child(text)
	_ui.add_child(window)
	window.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	window.grow_horizontal = Control.GROW_DIRECTION_BOTH
	window.grow_vertical = Control.GROW_DIRECTION_BOTH
	window.open()


func _build_ui() -> void:
	var panel := PanelContainer.new()
	panel.name = "Status"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.position = Vector2(UiTokens.SPACE_5, UiTokens.SPACE_5)
	_ui.add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	_status = Label.new()
	_status.theme_type_variation = UiTokens.TYPE_BODY_SM
	column.add_child(_status)
	var hints := HBoxContainer.new()
	column.add_child(hints)
	hints.add_child(BvKeyhint.create(Player.action_key_label(FLY), "Fly"))
	hints.add_child(BvKeyhint.create(Player.action_key_label(&"sprint"), "Faster"))
	hints.add_child(BvKeyhint.create(Player.action_key_label(PLACES), "Places"))
	hints.add_child(BvKeyhint.create(Player.action_key_label(&"dive"), "Dive"))
	if grass != null:
		hints.add_child(BvKeyhint.create(Player.action_key_label(GRASS), "Grass"))
	hints.add_child(BvKeyhint.create(Player.action_key_label(WIND), "Wind"))
	hints.add_child(BvKeyhint.create(Player.action_key_label(&"settings"), "Settings"))
	if notes != null:
		hints.add_child(BvKeyhint.create(Player.action_key_label(PlaytestNotes.ACTION), "Note"))

	_list_window = BvWindow.create("Places")
	_list_window.name = "Places"
	var column_of_list := VBoxContainer.new()
	column_of_list.custom_minimum_size = LIST_SIZE
	_list_window.body.add_child(column_of_list)
	_search = BvField.create_text("Search", "Name, id or kind")
	_search.name = "Search"
	_search.changed.connect(_show_places)
	_search.control.gui_input.connect(_on_search_input)
	column_of_list.add_child(_search)
	_nothing = Label.new()
	_nothing.name = "Nothing"
	_nothing.theme_type_variation = UiTokens.TYPE_BODY_MUTED
	_nothing.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_nothing.hide()
	column_of_list.add_child(_nothing)
	_list = BvList.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_scroll.add_child(_list)
	column_of_list.add_child(_scroll)
	_list_window.hide()
	_ui.add_child(_list_window)
	_list_window.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_list_window.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_list_window.grow_vertical = Control.GROW_DIRECTION_BOTH
	_list.activated.connect(func(index: int) -> void:
		go_to(_found[index])
		_list_window.close())
	_list_window.closed.connect(func() -> void:
		player.set_controls_enabled(true)
		if player.capture_mouse:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
