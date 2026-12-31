extends GutTest
## What the tests of the houses in the world share (#493; docs/design/world-building.md, "The towns"): the game on a small world that this makes, with the Hobdays' house on its slope, or another.

const Finish := preload("res://tools/worldgen/finish_towns.gd")
const SCENE := preload("res://scenes/world/continent.tscn")
const TEST_ROOT := "user://test_saves/towns"
const SCRATCH := "user://test_towns"
const TIMEOUT := 30.0
const SPACING := 2.0
const SIZE := 64
const AT := Vector2(-50, 20)
const FACES := 70.0
## Far from the house.
const FAR := Vector2(110, -90)

var _saves: Node
var _clock: Node
var _saved := {}
var _continent: Continent
var _has_started := false
var _level := 0.0
## Which house stands there.
var _kind := "hobday"


func before_all() -> void:
	_saves = get_tree().root.get_node("SaveSystem")
	_clock = get_tree().root.get_node("GameClock")
	_saved = {"root": _saves.root_dir, "paused": _clock.paused, "hour": _clock.hour, "day": _clock.day}
	_saves.root_dir = TEST_ROOT
	_build()


## The worlds that a script needs.
func _build() -> void:
	_build_world("with")
	_build_town("with")


func after_all() -> void:
	_saves.delete_slot()
	_saves.end_session()
	_saves.new_game()
	_saves.quit_callback = Callable()
	_saves.root_dir = _saved.root
	_clock.day = _saved.day
	_clock.set_time(_saved.hour)
	_clock.paused = _saved.paused


func before_each() -> void:
	_saves.delete_slot()
	_restart()


func after_each() -> void:
	_free_game()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _ground(x: float) -> float:
	return 20.0 + x * 0.04


## 256 x 256 m of grassland that rises to the east.
func _build_world(name_: String) -> void:
	var world := SCRATCH.path_join(name_)
	DirAccess.make_dir_recursive_absolute(world.path_join("terrain"))
	for z in [-1, 0]:
		for x in [-1, 0]:
			var heights := PackedFloat32Array()
			var control := PackedInt32Array()
			for i in SIZE * SIZE:
				heights.append(_ground((x * SIZE + i % SIZE) * SPACING))
				control.append(Terrain3DUtil.enc_base(GroundMix.grounds().find("grassland")))
			var region := Terrain3DRegion.new()
			region.location = Vector2i(x, z)
			region.region_size = SIZE
			region.vertex_spacing = SPACING
			region.height_map = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RF, heights.to_byte_array())
			region.control_map = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RF, control.to_byte_array())
			region.calc_height_range()
			region.modified = true
			region.save(world.path_join("terrain").path_join(Terrain3DUtil.location_to_filename(region.location)))
	_write(world.path_join("terrain/terrain.json"), {"spacing": SPACING, "region_size": SIZE, "regions": 4, "sea_level": 0.0, "ground": "small", "grounds": GroundMix.grounds()})
	_write(SCRATCH.path_join("layout.json"), {"fixed_points": [{"id": "home", "name": "Home", "at": [FAR.x, FAR.y]}],
			"settlements": [{"id": SkyWeather.read().smog.at, "name": "Smoke", "kind": "city", "at": [60, -40]}]})


## As tools/worldgen/build_towns.py does it, which needs its own Python (tests/assets/test_worldgen_towns.gd).
## With [param many] there are so many of the same house, wall to wall.
func _build_town(name_: String, many := 1) -> void:
	var folder := SCRATCH.path_join(name_).path_join("towns")
	DirAccess.make_dir_recursive_absolute(folder)
	assert_eq(Finish.cut(_kind, folder), "")
	_level = _ground(AT.x) + 0.3
	var turn := PI - deg_to_rad(FACES)
	var heights := []
	for i in 80 * 80:
		var there := Vector3(-20.0 + i % 80 * 0.5, 0.0, -20.0 + i / 80 * 0.5).rotated(Vector3.UP, turn)
		heights.append(_ground(AT.x + there.x) - _level)
	assert_eq(Finish.put_feet([{"name": _kind, "house": _kind, "seed": 1, "ground": {"x": -20.0, "z": -20.0, "cell": 0.5, "count": 80, "heights": heights}}], folder), "")
	var standing := range(many).map(func(i: int) -> Dictionary: return {"id": _kind if i == 0 else "%s_%d" % [_kind, i], "house": _kind, "at": [AT.x + i % 6 * 17.0, _level + i % 6 * 0.7, AT.y - i / 6 * 17.0], "turn": turn})
	_write(folder.path_join("honeywell.json"), {"id": "honeywell", "houses": standing})
	_write(folder.path_join("towns.json"), {"ground": "small", "towns": ["honeywell"], "houses": {_kind: "of this test"}})


func _write(path: String, data: Dictionary) -> void:
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(data))


func _restart() -> void:
	_free_game()
	_saves.end_session()
	_saves.new_game()
	# As the main menu does for a new game and for one that goes on.
	_saves.begin_session()
	_clock.paused = false
	_clock.day = 1
	_clock.set_time(13.0)


func _free_game() -> void:
	if is_instance_valid(_continent):
		_continent.free()


func _start(world: String, at := "") -> void:
	_has_started = false
	_continent = SCENE.instantiate()
	_continent.get_node("%Player").capture_mouse = false
	_continent.world = SCRATCH.path_join(world)
	_continent.layout = SCRATCH.path_join("layout.json")
	_continent.with_grass = false
	_continent.with_trees = false
	_continent.start = at
	_continent.started.connect(func() -> void: _has_started = true)
	add_child(_continent)
	await wait_until(func() -> bool: return _has_started, TIMEOUT)
	assert_true(_has_started, "the game started")
	assert_eq(_continent.problem, "")


## Saves as the closed window does, forgets all, and goes on.
func _close_and_go_on() -> void:
	_saves.quit_callback = func() -> void: pass
	_saves.notification(NOTIFICATION_WM_CLOSE_REQUEST)
	_restart()
	assert_eq(_saves.load_game(), OK)
	await _start("with")


func _house() -> TownHouse:
	return _continent.towns.find(_kind)


func _in_room() -> String:
	var house := _house().house
	var room := house.room_at(_continent.player.global_position) if house != null else -1
	return house.rooms[room].id if room >= 0 else ""

