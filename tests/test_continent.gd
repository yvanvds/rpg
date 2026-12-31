extends GutTest
## End-to-end: the game on the continent (scenes/world/continent.tscn, #378;
## docs/design/world-building.md, "The game on the continent"), through the main menu, the character
## creator and the SaveSystem, on a small world that this test makes itself. Saves go to a test-only
## folder.
##
## - New game, creator, continent; walk, change clothes, save by closing the window, Continue: the
##   same character at the same place, at the same hour; but the tracks in the snow are gone (#335).
## - A save made in the village opens at the start with its character, clothes, pack and clock, and
##   what it knows of NPCs, quests, events and law is still there after saving again.
## - The sky goes on as it was too, and its keys set the clouds, the sun and what it seldom does (#386).
## - What lies in a hollow tree is gathered, and stays gone (#426).
## - The lantern of a new game is equipped and lit after a load too, and an older save gets one, once (#507).
## - One goes on in flight, and is put on the ground when the save has them under it.
## - Without a built world it says how to build one and leads back to the menu, and the save stays
##   as it was.
##
## What one does in the world is tested with the walk that it extends
## (tests/assets/test_world_walk.gd).

const SCENE := preload("res://scenes/world/continent.tscn")
const MENU_SCENE := preload("res://scenes/ui/main_menu.tscn")
const CREATOR_SCENE := preload("res://scenes/ui/character_creator.tscn")
const UiKeys := preload("res://tests/ui_keys.gd")
const TEST_ROOT := "user://test_saves/continent"
const SCRATCH := "user://test_continent"
const TIMEOUT := 30.0
const SPACING := 2.0
const SIZE := 64
const START := Vector2(-20, 30)
const HOLLOW := Vector2(-10, 10)

var _saves: Node
var _clock: Node
var _saved := {}
var _menu: MainMenu
var _creator: CharacterCreator
var _continent: Continent
var _world := SCRATCH.path_join("world")
var _has_started := false
var _with_trees := false


func before_all() -> void:
	_saves = get_tree().root.get_node("SaveSystem")
	_clock = get_tree().root.get_node("GameClock")
	_saved = {"root": _saves.root_dir, "paused": _clock.paused, "hour": _clock.hour, "day": _clock.day}
	_saves.root_dir = TEST_ROOT
	_build_world()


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
	_world = SCRATCH.path_join("world")
	_saves.delete_slot()
	_restart()


func after_each() -> void:
	Input.action_release(&"move_forward")
	_free_game()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Ground that rises to the east, under snow.
func _ground(x: float) -> float:
	return 20.0 + x * 0.05


## 256 x 256 m of ground, and a layout with one place.
func _build_world() -> void:
	DirAccess.make_dir_recursive_absolute(_world.path_join("terrain"))
	for z in [-1, 0]:
		for x in [-1, 0]:
			var heights := PackedFloat32Array()
			var control := PackedInt32Array()
			for i in SIZE * SIZE:
				heights.append(_ground((x * SIZE + i % SIZE) * SPACING))
				control.append(Terrain3DUtil.enc_base(GroundMix.grounds().find("snow")))
			var region := Terrain3DRegion.new()
			region.location = Vector2i(x, z)
			region.region_size = SIZE
			region.vertex_spacing = SPACING
			region.height_map = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RF, heights.to_byte_array())
			region.control_map = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RF, control.to_byte_array())
			region.calc_height_range()
			region.modified = true
			region.save(_world.path_join("terrain").path_join(Terrain3DUtil.location_to_filename(region.location)))
	_write(_world.path_join("terrain/terrain.json"), {"spacing": SPACING, "region_size": SIZE, "regions": 4, "sea_level": 0.0,
			"ground": "small", "grounds": GroundMix.grounds()})
	_write(SCRATCH.path_join("layout.json"), {"fixed_points": [{"id": "home", "name": "Home", "at": [START.x, START.y]}],
			"settlements": [{"id": SkyWeather.read().smog.at, "name": "Smoke", "kind": "city", "at": [60, -40]}]})


func _write(path: String, data: Dictionary) -> void:
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(data))


func _read(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(_saves.slot_path().path_join(path)))


## As when the game was just started: nothing in memory.
func _restart() -> void:
	_free_game()
	_with_trees = false
	_saves.end_session()
	_saves.new_game()
	_clock.paused = false
	_clock.day = 1
	_clock.set_time(13.0)


func _free_game() -> void:
	for node: Variant in [_continent, _menu, _creator]:
		if is_instance_valid(node):
			node.free()


func _open_menu() -> void:
	_menu = MENU_SCENE.instantiate()
	_menu.game_starter = _start_continent
	_menu.creator_opener = func() -> void:
		_creator = CREATOR_SCENE.instantiate()
		_creator.game_starter = _start_continent
		add_child(_creator)
	add_child(_menu)


func _start_continent() -> void:
	for screen: Variant in [_menu, _creator]:
		if is_instance_valid(screen):
			screen.queue_free()
	_has_started = false
	_continent = SCENE.instantiate()
	_continent.get_node("%Player").capture_mouse = false
	_continent.world = _world
	_continent.layout = SCRATCH.path_join("layout.json")
	_continent.with_grass = false
	_continent.with_trees = _with_trees
	_continent.started.connect(func() -> void: _has_started = true)
	add_child(_continent)


func _wait_for_start() -> void:
	assert_true(_continent.cover.visible, "something is to be seen while it loads")
	assert_false(_continent.player.controls_enabled)
	await wait_until(func() -> bool: return _has_started, TIMEOUT)
	assert_true(_has_started, "the game started")
	assert_false(_continent.cover.visible)
	assert_true(_continent.player.controls_enabled)


## Continue, from a fresh menu.
func _continue() -> void:
	_open_menu()
	assert_false(_menu.continue_button.disabled)
	_menu.continue_button.pressed.emit()
	await _wait_for_start()


func _close_window() -> void:
	_saves.quit_callback = func() -> void: pass
	_saves.notification(NOTIFICATION_WM_CLOSE_REQUEST)


## What a save made in the village holds.
func _village_save() -> Dictionary:
	var pack := Inventory.new()
	pack.add(_world_item("iron_breastplate"))
	var worn := Equipment.new(get_tree().root.get_node("WorldData"))
	var bag := Inventory.new()
	bag.add(_world_item("leather_jerkin"))
	worn.equip(bag, "leather_jerkin")
	return {
		"meta": {"save_version": 1, "created": "2026-12-20T10:00:00Z", "saved": "2026-12-20T11:00:00Z", "play_time_sec": 60.0},
		"world": {
			"clock": {"day": 3, "hour": 17.25},
			"player": {"position": [12.0, 2.0, 100.0], "facing": 1.0, "camera_yaw": 1.0, "camera_pitch": -0.2, "name": "Tamsin"},
			"appearance": CharacterAppearance.preset("dwarf").to_dict(),
			"inventory": pack.to_dict(),
			"equipment": worn.to_dict(),
			"recipes": {"recipes": []},
			"pickups": {"Mossbrook/Pickup": 2},
			"npcs": {"marta": {"goal": {"type": "walk_to", "place": "well"}}},
			"quests": {"next": 4, "quests": [{"id": "quest_3"}]},
			"events": {"next": 2, "events": [{"id": "event_1"}]},
			"law": {"next": 1, "cases": []},
		},
		"directories": {"npc_memory": {"marta": {"npc_id": "marta", "summary": "I have met Tamsin."}}},
	}


func _world_item(id: String) -> Item:
	return Item.from_data(get_tree().root.get_node("WorldData"), id)


func test_the_main_menu_starts_the_continent() -> void:
	assert_eq(ProjectSettings.get_setting("application/run/main_scene"), "res://scenes/ui/main_menu.tscn")
	assert_eq(MainMenu.GAME_SCENE, SCENE.resource_path)


## #534: a note, and the command in it, which starts the game at the same place, at the same hour and in the same weather.
func test_a_note_written_while_playing_leads_back_there() -> void:
	_saves.write_slot(_village_save())
	await _continue()
	var player := _continent.player
	var notes := _continent.notes
	notes.folder = SCRATCH.path_join("notes")
	_continent.weather.fixed = "snow"
	_continent.sky.fixed_cover = 0.75
	_continent.go_to("30,-20", 100.0)
	player.rotate_camera(Vector2(80, 40))
	_clock.day = 4
	_clock.set_time(20.5)
	await wait_seconds(3.0)
	UiKeys.press(get_viewport(), PlaytestNotes.KEY)
	assert_true(notes.is_open())
	var hour: float = _clock.hour
	await wait_process_frames(5)
	assert_eq(_clock.hour, hour, "the game stands still")
	notes.get_words().value = "the snow is grey"
	UiKeys.press(get_viewport(), KEY_ENTER)
	assert_false(notes.is_open())
	var at := player.global_position
	var angles := [player.camera_yaw, player.camera_pitch]
	var note: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(notes.folder.path_join(PlaytestNotes.FILE))).notes[0]
	assert_eq(note.near[0].id, SkyWeather.read().smog.at, "the nearest place")
	assert_eq(note.weather.kind, "snow")
	assert_true(note.back.begins_with("godot --path . scenes/world/continent.tscn -- "), note.back)

	_restart()
	var words: PackedStringArray = note.back.get_slice(" -- ", 1).split(" ")
	_clock.apply_command_line(words)
	assert_eq(_clock.day, 4)
	assert_almost_eq(_clock.hour, hour, 0.01)
	var weather: Weather = autofree(Weather.new())
	var sky: SkyWeather = autofree(SkyWeather.new())
	sky.wind = autofree(Wind.new())
	assert_eq([weather.apply_command_line(words), weather.fixed, sky.apply_command_line(words)], ["", "snow", ""])
	assert_almost_eq(sky.fixed_cover, 0.75, 0.01)
	_start_continent()
	_continent.apply_command_line(words)
	await _wait_for_start()
	assert_almost_eq(_continent.player.global_position, at, Vector3.ONE * 0.03)
	assert_almost_eq(_continent.player.camera_yaw, angles[0], 0.002)
	assert_almost_eq(_continent.player.camera_pitch, angles[1], 0.002)
	_continent.notes.get_window_control().close()


## #384: the smallest race and the greenest one, played on the continent, saved and loaded.
## "--at" and "--look", to look at something in the game (#463).
func test_the_command_line_says_where_a_new_game_starts() -> void:
	var game: Continent = autofree(SCENE.instantiate())
	game.apply_command_line(["--at=-120.5,88", "--hour=14", "--look=203"])
	assert_eq(game.start, "-120.5,88")
	assert_eq(game.look, 203.0)
	game.apply_command_line(["--at=dry_company", "--look=west", "--at="])
	assert_eq(game.start, "dry_company")
	assert_eq(game.look, 203.0, "what is no number is not read")


func test_a_gnome_and_a_goblin_are_played_saved_and_loaded() -> void:
	for race: String in ["gnome", "goblin"]:
		_restart()
		_open_menu()
		_menu.new_game_button.pressed.emit()
		(_creator.race_buttons[race] as Button).pressed.emit()
		assert_eq(_creator.appearance.race, race)
		_creator.name_edit.text = "Pip"
		assert_true(_creator.confirm())
		var looks := _creator.appearance.to_dict()
		await _wait_for_start()
		var player := _continent.player
		var from := player.global_position
		Input.action_press(&"move_forward")
		await wait_seconds(1.0)
		Input.action_release(&"move_forward")
		await wait_seconds(0.5)
		assert_gt(player.global_position.distance_to(from), 0.5, "a %s walks" % race)
		assert_true(player.is_on_floor())
		assert_eq(_continent.falls, 0)
		_close_window()
		_restart()
		await _continue()
		player = _continent.player
		assert_eq(player.appearance.to_dict(), looks, "the same %s" % race)
		assert_almost_eq(CharacterAppearance.crown_of(player.get_model()), 0.9 if race == "gnome" else 1.2, 0.03, race)


func test_a_new_game_goes_on_where_it_was_left() -> void:
	_open_menu()
	_menu.new_game_button.pressed.emit()
	_creator.set_race("elf")
	_creator.name_edit.text = "Wren"
	assert_true(_creator.confirm())
	var looks := _creator.appearance.to_dict()
	await _wait_for_start()
	var player := _continent.player
	assert_almost_eq(player.global_position, Vector3(START.x, _ground(START.x), START.y), Vector3(0.1, 0.1, 0.1), "at the first fixed point")
	assert_eq(player.character_name, "Wren")
	assert_almost_eq(float(_clock.hour), 8.0, 0.1, "in the morning, whatever the hour was in the menu")
	assert_almost_eq(_continent.sun_cycle.clock.hour, float(_clock.hour), 0.001)
	assert_false(_continent.get_node("Ui/Root/Status").visible, "on foot nothing of a tool is to be seen")
	assert_eq(_continent.falls, 0)

	Input.action_press(&"move_forward")
	await wait_seconds(1.0)
	Input.action_release(&"move_forward")
	await wait_seconds(0.5)
	assert_gt(player.global_position.distance_to(Vector3(START.x, _ground(START.x), START.y)), 0.8, "one walks")
	var tracks := _continent.tracks.prints.size()
	assert_gt(tracks, 2, "and leaves tracks")
	assert_gt(_continent.loose.wind_time, 0.2, "the wind blows")
	assert_eq(_continent.loose.wind, _continent.wind, "and takes the snow along")
	assert_true(is_nan(_continent.wind.fixed), "by the clock")
	assert_eq(_continent.loose._sun, _continent.sun_cycle._sun, "and what glints with the sun")
	player.inventory.add(_world_item("leather_jerkin"))
	assert_true(player.equip("leather_jerkin"))
	assert_true(_continent.inventory_screen.open(), "the pack opens")
	_continent.inventory_screen.close()

	_clock.set_time(21.5)
	var chance := _continent.wind.random_seed
	_close_window()
	var place := player.global_position
	var hour: float = _clock.hour
	var worn := player.equipment.to_dict()
	_restart()
	await _continue()
	player = _continent.player
	assert_almost_eq(player.global_position, place, Vector3.ONE * 0.02, "at the same place")
	assert_almost_eq(float(_clock.hour), hour, 0.1, "at the same hour")
	assert_lt(_continent.sun_cycle.daylight(_clock.hour), 0.01, "and it is night")
	var sky: ShaderMaterial = _continent.light.environment.sky.sky_material
	assert_eq(sky.get_shader_parameter(&"night"), 1.0, "with a dark sky")
	assert_almost_eq(sky.get_shader_parameter(&"to_moon")[Moons.LARGE], Moons.direction(Moons.LARGE, 1, hour), Vector3.ONE * 0.03, "and the moon where it was")
	assert_eq(_continent.wind.random_seed, chance, "the wind is that of the same game")
	assert_almost_eq(_continent.wind.strength, _continent.weather.wind_in(Wind.strength_at(chance, 1, _clock.hour)), 0.03, "as strong as it is at that hour")
	assert_lt(_continent.tracks.prints.size(), tracks, "none but where the player stands")
	for print in _continent.tracks.prints:
		assert_lt(print.place.distance_to(Vector2(place.x, place.z)), 0.4)
	assert_eq(player.character_name, "Wren")
	assert_eq(player.appearance.to_dict(), looks, "looking the same")
	assert_eq(player.equipment.to_dict(), worn, "in the same clothes")
	assert_eq(_continent.falls, 0)


func test_the_sky_goes_on_as_it_was_and_can_be_set() -> void:
	var data := _village_save()
	data.world.clock = {"day": 6, "hour": 9.5}
	assert_eq(_saves.write_slot(data), OK)
	await _continue()
	var sky := _continent.sky
	var chance := sky.random_seed
	assert_eq(sky.wind, _continent.wind, "the one wind takes the clouds along")
	assert_eq(_continent.sun_cycle.weather, sky)
	assert_almost_eq(sky.cover, _continent.weather.cover_in(SkyWeather.cover_at(chance, 6, _clock.hour)), 0.02)
	var before := [sky.cover, sky.sun, sky.sun_strength, sky.remembers, sky.valleys, sky.drifted]
	var painted: ShaderMaterial = _continent.light.environment.sky.sky_material
	assert_not_null(painted.get_shader_parameter(&"billows"), "the sky has clouds")
	assert_eq(_continent.low_clouds.get_child_count(), 2, "and there are low clouds and smog")
	_clock.set_time(9.5)
	_close_window()
	_restart()
	await _continue()
	sky = _continent.sky
	assert_eq(sky.random_seed, chance)
	var after := [sky.cover, sky.sun, sky.sun_strength, sky.remembers, sky.valleys, sky.drifted]
	assert_eq(after[1], before[1])
	for i: int in [0, 2, 3, 4]:
		assert_almost_eq(after[i], before[i], 0.05, "the same sky")
	assert_lt(after[5].distance_to(before[5]), 0.2 * SkyWeather.DRIFT, "with the clouds where they were")

	_clock.paused = true
	for i in 5:
		_press(KEY_K)
	assert_eq(sky.fixed_cover, SkyWeather.LEVELS.overcast)
	_press(KEY_L)
	_press(KEY_L)
	assert_eq(sky.fixed_sun, "copper")
	_press(KEY_O)
	assert_eq(sky.fixed_event, SkyWeather.REMEMBERS)
	await wait_until(func() -> bool: return sky.cover == 1.0 and sky.sun == "copper" and sky.sun_strength == 1.0, TIMEOUT)
	await wait_process_frames(2)
	assert_eq([sky.cover, sky.sun, sky.sun_strength], [1.0, "copper", 1.0])
	assert_lt(_continent.sun_cycle._sun.light_energy, _continent.sun_cycle.day_energy * 0.7, "it is darker under the clouds")
	_press(KEY_K)
	_press(KEY_L)
	_press(KEY_L)
	assert_true(is_nan(sky.fixed_cover), "and by the clock again")
	assert_eq(sky.fixed_sun, "")


## The weather is that of the save, the clock and the place, and rain wets who is out in it (#387).
func test_the_weather_goes_on_as_it_was_and_rain_wets_the_player() -> void:
	var data := _village_save()
	# An hour at which it rains in this game.
	var chance := hash(data.meta.created)
	var climates := Weather.climates_at(Vector3(START.x, _ground(START.x), START.y))
	var hours := 48.0
	while Weather.in_climates(chance, hours, climates).rain < 0.4 or Weather.in_climates(chance, hours - 1.0, climates).rain < 0.4:
		hours += 0.25
	data.world.clock = {"day": int(hours / 24.0), "hour": fposmod(hours, 24.0)}
	assert_eq(_saves.write_slot(data), OK)
	await _continue()
	var weather := _continent.weather
	assert_eq(weather.random_seed, chance)
	assert_almost_eq(weather.climates.meadows, climates.meadows, 0.01)
	assert_eq([_continent.wind.weather, _continent.sky.weather, _continent.sun_cycle.now, _continent.low_clouds.now, _continent.falling.weather],
			[weather, weather, weather, weather, weather], "all go by the one weather")
	assert_gt(weather.now.rain, 0.3, "it rains at once")
	assert_gt(_continent.sky.cover, 0.8, "from clouds")
	var before := weather.now.duplicate()
	_close_window()
	_restart()
	await _continue()
	weather = _continent.weather
	for part: String in before:
		assert_almost_eq(weather.now[part], before[part], 0.05, part)
	_clock.paused = true

	var player := _continent.player
	var falling := _continent.falling
	assert_true(falling.parts_of("rain").near.visible)
	assert_false(falling.parts_of("snow").near.visible)
	await wait_physics_frames(60)
	assert_gt(player._wetness.amount(&"wool", 1.0), 0.0, "the player gets wet")
	assert_almost_eq(falling.open_sky.top_at(player.global_position), _ground(player.global_position.x), 0.3, "the rain comes down to the ground")
	assert_gt(weather.wet, 0.2, "and that is wet")

	# A roof over them.
	var roof := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(6, 0.2, 6)
	roof.add_child(shape)
	_continent.add_child(roof)
	roof.global_position = player.global_position + Vector3.UP * 4.0
	await wait_physics_frames(2)
	falling.open_sky.forget()
	await wait_physics_frames(30)
	assert_almost_eq(falling.open_sky.top_at(player.global_position), roof.global_position.y + 0.1, 0.02, "nothing falls below the roof")
	assert_eq(player._rained_on, 0.0)
	assert_eq(weather.words(player.global_position + Vector3.UP), "")

	for i in 6:
		_press(KEY_U)
	assert_eq(weather.fixed, "snow", "by hand each in turn")
	await wait_until(func() -> bool: return weather.now.snow > 0.3 and weather.now.rain == 0.0, TIMEOUT)
	assert_true(falling.parts_of("snow").near.visible)
	for kind: String in Weather.MAGIC:
		_press(KEY_U)
		assert_eq(weather.fixed, kind)
	_press(KEY_U)
	assert_eq(weather.fixed, "", "and by the clock again")


## During a dust fall the player gathers dust with the interact key; it goes into the pack as a material, what was gathered stays gone after
## loading, and with the dust the rest goes too (#388).
func test_dust_is_gathered_while_it_lies() -> void:
	var data := _village_save()
	var chance := hash(data.meta.created)
	var day := 2
	while Weather.magic_on(chance, day).get("id", "") != "dust":
		day += 1
	var magic := Weather.magic_on(chance, day)
	var hour: float = magic.from + magic.comes + 0.8 * magic.lasts
	data.world.clock = {"day": day, "hour": hour}
	assert_eq(_saves.write_slot(data), OK)
	await _continue()
	_clock.paused = true
	_clock.set_time(hour)
	var weather := _continent.weather
	assert_eq(weather.settled, 0.0, "there is no forest here")
	assert_eq(_continent.dust.heaps(), [])
	assert_true(_continent.sky.dust_fell.call(day), "the sun knows of it")
	# As if there were one.
	weather.magic_here = {"dust": 1.0}
	weather.begin()
	assert_gt(weather.settled, 0.9)
	var player := _continent.player
	await wait_until(func() -> bool: return not _continent.dust.heaps().is_empty(), TIMEOUT)
	var count := _continent.dust.heaps().size()
	assert_gt(count, 3)
	var heap := _continent.dust.heaps()[0]
	var at := heap.global_position
	assert_almost_eq(at.y, _ground(at.x), 0.05, "it lies on the ground")
	_beside(player, heap)
	await wait_until(func() -> bool: return player.current_interactable == heap, TIMEOUT)
	assert_eq([player.get_prompt().verb, player.get_prompt().name], ["Gather", "Glimmerdust"])
	assert_true(player.interact())
	assert_eq(player.inventory.count_of("glimmerdust"), 1)
	var dust := _world_item("glimmerdust")
	assert_eq([dust.kind, dust.tier, dust.properties], [Item.KIND_MATERIAL, 3, ["arcane", "luminous", "light"]])
	assert_false(_continent.dust.heaps().has(heap))

	_close_window()
	_restart()
	await _continue()
	_clock.paused = true
	_clock.set_time(hour)
	assert_eq(_continent.player.inventory.count_of("glimmerdust"), 1, "it is saved")
	weather = _continent.weather
	weather.magic_here = {"dust": 1.0}
	weather.begin()
	_continent.dust.look()
	assert_false(_continent.dust.heaps().is_empty())
	for other in _continent.dust.heaps():
		assert_gt(other.global_position.distance_to(at), 1.0, "what was gathered does not come back")

	weather.fixed = "clear"
	await wait_until(func() -> bool: return weather.settled == 0.0, TIMEOUT)
	_continent.dust.look()
	assert_eq(_continent.dust.heaps(), [], "when the dust is gone there is nothing to gather")


## In a hollow tree near by lies something; the player gathers it, and after loading it is still gone (#426).
func test_what_lies_in_a_hollow_tree_is_gathered_and_stays_gone() -> void:
	assert_eq(_saves.write_slot(_village_save()), OK)
	SmallForest.write(_world, {"oak_hollow_broken": [Vector3(HOLLOW.x, _ground(HOLLOW.x), HOLLOW.y)]}, "small", {},
			[SmallForest.hollow("elderwood_1_2", Vector3(HOLLOW.x, _ground(HOLLOW.x), HOLLOW.y), "oak_hollow_broken")])
	_with_trees = true
	await _continue()
	_clock.paused = true
	var lies := {"elderwood": {"share": 1.0, "person": {"owl_feather": 1.0}}}
	_continent.finds.settings = lies
	_continent.finds.look()
	var find: MaterialPickup = _continent.finds.finds()["elderwood_1_2"]
	var player := _continent.player
	assert_almost_eq(find.global_position.y, _ground(find.global_position.x), 0.05, "it lies on the ground")
	_beside(player, find)
	await wait_until(func() -> bool: return player.current_interactable == find, TIMEOUT)
	assert_true(player.interact())
	assert_eq(player.inventory.count_of("owl_feather"), 1)
	_close_window()
	_restart()
	_with_trees = true
	await _continue()
	_continent.finds.settings = lies
	_continent.finds.look()
	assert_eq(_continent.player.inventory.count_of("owl_feather"), 1, "it is saved")
	assert_false(_continent.finds.finds()["elderwood_1_2"].is_available(), "and it does not lie there again on the same day")


## Puts [param player] in front of [param heap], and has them face it.
func _beside(player: Player, heap: Node3D) -> void:
	player.global_position = heap.global_position + Vector3(0.0, 0.1, 0.4)
	player.velocity = Vector3.ZERO
	player.look_toward(Vector3.FORWARD)


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	_continent._unhandled_input(event)


func test_a_save_from_the_village_opens_at_the_start_and_keeps_what_it_knows() -> void:
	var before := _village_save()
	assert_eq(_saves.write_slot(before), OK)
	await _continue()
	var player := _continent.player
	assert_almost_eq(player.global_position, Vector3(START.x, _ground(START.x), START.y), Vector3(0.1, 0.1, 0.1), "not at the village's coordinates")
	assert_eq(player.character_name, "Tamsin")
	assert_eq(player.appearance.race, "dwarf")
	assert_eq(player.equipment.get_item("chest").id, "leather_jerkin")
	assert_eq(player.inventory.count_of("iron_breastplate"), 1)
	assert_eq(_clock.day, 3)
	assert_almost_eq(float(_clock.hour), 17.25, 0.1)

	assert_true(_continent.save_game())
	var world: Dictionary = _read("world.json")
	for section: String in ["pickups", "npcs", "quests", "events", "law"]:
		assert_eq(world[section], JSON.parse_string(JSON.stringify(before.world[section])), "%s is still in it" % section)
	assert_eq(_read("npc_memory/marta.json"), before.directories.npc_memory.marta)
	assert_eq(world.player.map, Continent.MAP, "and it is at home here now")


## #507: equipped and lit it is there again after a load, and it hardly shows by day.
func test_the_lantern_of_a_new_game_goes_on_burning() -> void:
	_open_menu()
	_menu.new_game_button.pressed.emit()
	_creator.name_edit.text = "Lumen"
	assert_true(_creator.confirm())
	await _wait_for_start()
	var player := _continent.player
	assert_eq(player.inventory.count_of("brass_lantern"), 1, "in the pack of a new game")
	_clock.paused = true
	_clock.set_time(23.0)
	assert_true(player.equip("brass_lantern"))
	assert_true(player.switch_lantern())
	await wait_seconds(0.6)
	var by_night := CharacterGear.lantern_of(player.get_model()).light.light_energy
	assert_almost_eq(by_night, Lantern.STRENGTH, 0.01)
	_clock.set_time(13.0)
	await wait_seconds(0.2)
	assert_almost_eq(CharacterGear.lantern_of(player.get_model()).light.light_energy, by_night * Lantern.BY_DAY, 0.01)
	_close_window()
	_restart()
	await _continue()
	player = _continent.player
	assert_eq(player.equipment.get_item("off_hand").id, "brass_lantern", "in the hand")
	assert_eq(player.inventory.count_of("brass_lantern"), 0, "and no second one")
	assert_true(player.lantern_lit)
	await wait_seconds(0.6)
	assert_eq(CharacterGear.lantern_of(player.get_model()).get_lit(), 1.0, "burning")


## #507: who began before there were lanterns has one too, and one only, however often that game is saved.
func test_a_save_from_before_there_were_lanterns_gets_one() -> void:
	assert_eq(_saves.write_slot(_village_save()), OK)
	for time in 3:
		await _continue()
		assert_eq(_continent.player.inventory.count_of("brass_lantern"), 1, "opened %d times" % (time + 1))
		assert_null(_continent.player.equipment.get_item("off_hand"))
		assert_eq(_continent.player.inventory.count_of("iron_breastplate"), 1, "with what there was")
		assert_true(_continent.save_game())
		assert_eq(_saves.load_game(), OK, "also when it is loaded while one plays")
		assert_eq(_continent.player.inventory.count_of("brass_lantern"), 1)
		_restart()


func test_one_goes_on_in_flight_and_never_under_the_ground() -> void:
	var data := _village_save()
	data.world.player = {"position": [40.0, 80.0, 10.0], "facing": 1.0, "camera_yaw": 1.0, "camera_pitch": -0.2, "name": "Tamsin",
			"map": Continent.MAP, "flying": true}
	assert_eq(_saves.write_slot(data), OK)
	await _continue()
	assert_true(_continent.flying)
	assert_almost_eq(_continent.player.global_position, Vector3(40, 80, 10), Vector3.ONE * 0.01)
	assert_true(_continent.get_node("Ui/Root/Status").visible, "which says how to land")

	data.world.player.position = [40.0, 5.0, 10.0]
	data.world.player.flying = false
	_saves.write_slot(data)
	_restart()
	await _continue()
	assert_false(_continent.flying)
	assert_almost_eq(_continent.player.global_position, Vector3(40, _ground(40), 10), Vector3.ONE * 0.1, "on the ground")


func test_without_a_built_world_it_says_so_and_leads_back() -> void:
	_saves.write_slot(_village_save())
	var before := FileAccess.get_file_as_string(_saves.slot_path().path_join("world.json"))
	_world = SCRATCH.path_join("nothing")
	_open_menu()
	_menu.continue_button.pressed.emit()
	await wait_until(func() -> bool: return _continent.problem != "", TIMEOUT)
	await wait_process_frames(2)
	assert_string_contains(_continent.problem, "tools/worldgen/build_ground.py")
	var window: BvWindow = _continent.get_node("Ui/Root/Problem")
	assert_true(window.is_visible_in_tree())
	assert_lt(_continent.cover.layer, (_continent.get_node("Ui") as CanvasLayer).layer, "nothing covers it")
	_close_window()
	assert_eq(FileAccess.get_file_as_string(_saves.slot_path().path_join("world.json")), before, "the save is as it was")
	var backs := [0]
	_continent.menu_opener = func() -> void: backs[0] += 1
	window.primary_pressed.emit()
	assert_eq(backs[0], 1, "and one can go back")
