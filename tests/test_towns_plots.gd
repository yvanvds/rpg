extends "res://tests/towns_test.gd"
## What lies round the houses in the world (#497; docs/design/plots.md, "In the world"; docs/design/towns.md, "How a town is laid out"): [TownPlot] and [TownGrass], in the game on a small world, with the Hobdays'
## house in a fence of its own and a street that leads to it.
##
## - One walks along the street, opens the gate with the key, and stands before the front door.
## - The plot comes and goes with the player, and what is written on it is made by no other thread (#526).
## - The town's places are in the list, and a house is seen from before its gate.
## - Grass grows by the map of the town.
## - A note that the owner writes while playing names the room, the house and the plot, and leads back upstairs (#534).

## The street, seen from the house: it passes the gate.
const STREET := [Vector2(-17, 21), Vector2(-8, 19.5), Vector2(1, 18.6)]
const PLOT := {
	"household": "hobday", "town": "honeywell",
	"edge": [{"kind": "rails", "closed": true, "line": [[0.6, 15.0], [11.8, 13.6], [14.0, 1.0], [12.6, -12.4], [-3.0, -14.6], [-14.0, -11.0], [-13.0, 9.2]], "gates": [{"at": [0.6, 15.0], "kind": "bars", "wide": 1.6}]}],
	"things": [{"thing": "label", "at": [9.0, -6.0], "how": {"text": "LEEKS"}}, {"thing": "hive", "at": [6.0, 11.0], "faces": 20}, {"thing": "hive", "at": [8.0, 10.0], "how": {"bees": false}}, {"thing": "well", "at": [-9.0, 3.0], "how": {"bees": true}}],
	"stands": {"gate": [0.6, 16.6], "door": [1.0, 7.0]},
}
const GRASS := 0.5


func _build() -> void:
	super()
	var folder := SCRATCH.path_join("with/towns")
	var town: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("honeywell.json")))
	var turn: float = town.houses[0].turn
	var heights := []
	for i in 100 * 100:
		var there := Vector3(-25.0 + i % 100 * 0.5, 0.0, -25.0 + i / 100 * 0.5).rotated(Vector3.UP, turn)
		heights.append(_ground(AT.x + there.x) - _level)
	assert_eq(Finish.lay_plots([{"name": "hobday_plot", "house": "hobday", "plot": PLOT, "ground": {"x": -25.0, "z": -25.0, "cell": 0.5, "count": 100, "heights": heights}}], folder), "")
	var made: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("hobday_plot.json")))
	town.plots = [{"name": "hobday_plot", "house": "hobday", "at": town.houses[0].at, "turn": turn, "reaches": made.reaches, "stands": made.stands}]
	town.places = [{"id": "honeywell_green", "name": "The green", "at": [AT.x + 34.0, AT.y], "looks": 270}]
	# Half of the map is trodden.
	var high := PackedByteArray()
	for i in 40 * 40:
		high.append(0 if i % 40 < 20 else 255)
	town.grass = {"x": AT.x + 20.0, "z": AT.y - 10.0, "cell": GRASS, "count": 40}
	_write(folder.path_join("honeywell.json"), town)
	FileAccess.open(folder.path_join("honeywell_grass.bin"), FileAccess.WRITE).store_buffer(high)


func _walk_to(point: Vector3, frames := 900) -> String:
	var player := _continent.player
	Input.action_press(&"move_forward")
	for frame in frames:
		var to := point - player.global_position
		to.y = 0.0
		if to.length() < 0.25:
			Input.action_release(&"move_forward")
			return ""
		player.camera_yaw = atan2(-to.x, -to.z)
		await get_tree().physics_frame
	Input.action_release(&"move_forward")
	return "stuck at %s on the way to %s" % [player.global_position, point]


func test_one_comes_along_the_street_and_in_by_the_gate() -> void:
	var from := Vector3(STREET[0].x, 0.0, STREET[0].y).rotated(Vector3.UP, PI - deg_to_rad(FACES))
	await _start("with", "%f,%f" % [AT.x + from.x, AT.y + from.z])
	var house := _house()
	var plot := _continent.towns.plot_of("hobday")
	assert_not_null(plot.plot, "the plot is there, and solid")
	for at: Vector2 in STREET.slice(1):
		assert_eq(await _walk_to(house.transform * Vector3(at.x, 0.0, at.y)), "")
	assert_eq(await _walk_to(plot.stands.gate), "")
	var gate: PlotGate = plot.plot.find_children("*", "HouseDoor", true, false)[0]
	assert_ne(await _walk_to(plot.stands.door, 150), "", "shut, it holds")
	assert_eq(await _walk_to(plot.stands.gate), "")
	var player := _continent.player
	player.look_toward(gate.threshold() - player.global_position)
	await wait_physics_frames(8)
	var key := InputEventAction.new()
	key.action = &"interact"
	key.pressed = true
	Input.parse_input_event(key)
	await wait_seconds(HouseDoor.SECONDS + 0.2)
	assert_true(gate.is_open, "the key opens it")
	assert_eq(await _walk_to(plot.stands.door), "", "and one stands before the front door")
	assert_lt(house.away_from(player.global_position.x, player.global_position.z, 8.0), 4.0)


## A Label3D that is set outside the tree has the main thread draw it, also while another thread is still making it. Both then wrote in it, and now and then that gave an error or a crash.
func test_what_is_written_on_it_is_made_when_it_comes_into_the_world() -> void:
	await _start("with", "honeywell_green")
	var plot := _continent.towns.plot_of("hobday")
	await wait_until(func() -> bool: return plot._made != null or plot.plot != null, 10.0)
	var by_a_thread: Plot = autofree((load(plot._path) as PackedScene).instantiate())
	assert_eq(by_a_thread.find_children("*", "Label3D", true, false) + by_a_thread.find_children("*", "HandWords", true, false), [], "a thread makes no words")
	await wait_until(func() -> bool: return plot.plot != null, 10.0)
	var written := plot.plot.find_children("*", "HandWords", true, false)
	assert_eq(written.map(func(words: HandWords) -> String: return words.text), ["LEEKS"])
	assert_gt(written[0].get_aabb().size.x, 0.01, "and one can read them")

	var with_words := Node3D.new()
	with_words.add_child(Label3D.new())
	assert_string_contains(Finish.problem_of(with_words), "Label3D")
	with_words.free()
	assert_eq(Finish.problem_of(by_a_thread), "")


func test_the_letters_are_drawn_before_one_comes_to_a_plot() -> void:
	await _start("with", "honeywell_green")
	_continent.towns.warm_up(_continent.player.get_node(^"%Camera3D"))
	var warms: Node = _continent.towns.get_children().back()
	var words := warms.find_children("*", "CutWords", true, false)
	assert_eq(words.size(), 1, "the engraved ones")
	var hands := {}
	for one: HandWords in warms.find_children("*", "HandWords", true, false):
		hands[one.hand + one.stuff] = true
		words.append(one)
	assert_eq(hands.size(), HandWords.HANDS.size() * HandWords.STUFFS.size(), "and each hand, with all that it writes with")
	for one in words:
		for letter in "LEEKS":
			assert_string_contains(one.text, letter)
	assert_not_null((_continent.towns.get_children().back() as Node).get_node_or_null(^"All"), "and so are the bees")
	await wait_process_frames(Towns.WARM_FRAMES + 2)
	assert_eq(_continent.towns.find_children("WarmsUp*", "", false, false), [], "and then they are gone")


## It takes 0.1 s, so nobody may have to wait for it when the first hive comes into the world (#529).
func test_the_hum_of_the_bees_is_worked_out_before_one_comes_to_a_hive() -> void:
	Bees.sound()
	var was := Bees._sound.data
	Bees._sound = null
	assert_false(Bees.is_prepared())
	await _start("with", "%f,%f" % [FAR.x, FAR.y])
	await wait_until(Bees.is_prepared, 10.0)
	assert_true(Bees.is_prepared(), "without any hive")
	assert_eq(_continent.find_children("*", "Bees", true, false), [])
	assert_eq(Bees.sound().data, was)
	assert_same(Bees.sound(), Bees.sound())


## As those of the museum: by day, near by, when it doesn't rain, and only at the hive that somebody lives in (#531).
func test_bees_fly_at_the_hives_of_a_plot_and_one_hears_them_when_near() -> void:
	await _start("with", "honeywell_green")
	# Each game has weather of its own, so at one o'clock it can rain (#536).
	_continent.weather.fixed = "clear"
	_continent.weather.begin()
	var plot := _continent.towns.plot_of("hobday")
	await wait_until(func() -> bool: return plot.plot != null, 10.0)
	var all := plot.plot.find_children("*", "Bees", true, false)
	assert_eq(all.size(), 2, "a hive that is empty stays empty, and some live in the roof of the well (#535)")
	var bees: Bees = all[0]
	_continent.player.global_position = bees.global_position + bees.global_basis.z * (Bees.SEEN + 20.0)
	await wait_seconds(0.6)
	assert_false(bees.is_awake)
	_continent.player.global_position = bees.global_position + bees.global_basis.z * 3.0 + Vector3.UP * 0.3
	await wait_seconds(0.6)
	assert_true(bees.is_awake)
	assert_true(bees.get_node(^"All").visible, "it is one o'clock")
	assert_true(bees.get_node(^"Hum").playing)
	assert_true(all[1].get_node(^"All").visible, "and at the well too")
	var all_home := Bees.TURNS * (1.0 + Bees.SLOWER)
	_continent.weather.fixed = "rain"
	_continent.weather.begin()
	Bees.go_round(bees.global_position, all_home)
	assert_false(bees.get_node(^"All").visible, "they stay in when it rains")
	assert_false(bees.get_node(^"Hum").playing)
	_continent.weather.fixed = "clear"
	_continent.weather.begin()
	Bees.go_round(bees.global_position, all_home)
	assert_true(bees.get_node(^"All").visible, "and come out after it")
	_clock.set_time(1.0)
	await wait_seconds(0.6)
	assert_lt(bees.wish(), 0.01, "at night they want to be in")
	Bees.go_round(bees.global_position, all_home)
	assert_false(bees.get_node(^"All").visible)
	assert_false(bees.get_node(^"Hum").playing)


func test_it_comes_and_goes_with_the_player() -> void:
	await _start("with", "honeywell_green")
	assert_almost_eq(_continent.player.global_position.x, AT.x + 34.0, 0.1, "a place of the town is in the list")
	var plot := _continent.towns.plot_of("hobday")
	await wait_until(func() -> bool: return plot.plot != null, 10.0)
	assert_not_null(plot.plot)
	assert_eq(plot.away(plot.stands.door), 0.0)
	assert_false(plot.go_by(TownPlot.THERE + 5.0), "a little farther than where it came it stays")
	assert_false(plot.go_by(TownPlot.THERE * 2.0, true), "and when something else came")
	assert_true(plot.go_by(TownPlot.THERE * 2.0))
	assert_null(plot.plot)
	plot.solidify()
	assert_not_null(plot.plot)

	assert_true(_continent.go_to("hobday"))
	var gate := plot.stands.gate
	assert_almost_eq(Vector2(_continent.player.global_position.x, _continent.player.global_position.z), Vector2(gate.x, gate.z), Vector2.ONE * 0.1, "one arrives before its gate")


## One that is as high as a house and stands by a lake is there from farther (#501).
func test_one_that_says_how_far_comes_from_there() -> void:
	var standing := {"name": "boat_plot", "house": "", "at": [0, 0, 0], "turn": 0.0, "reaches": [-1, -1, 2, 2], "stands": {}}
	var plot: TownPlot = autofree(TownPlot.new(standing.merged({"far": 480}), "user://nowhere"))
	plot.plot = Plot.new()
	plot.add_child(plot.plot)
	assert_false(plot.go_by(480.0))
	assert_not_null(plot.plot)
	assert_true(plot.go_by(480.0 * TownPlot.STAYS + 1.0))
	var other: TownPlot = autofree(TownPlot.new(standing, "user://nowhere"))
	other.plot = Plot.new()
	other.add_child(other.plot)
	assert_true(other.go_by(480.0), "any other is gone by then")


func test_grass_grows_by_the_map_of_the_town() -> void:
	await _start("with", "honeywell_green")
	var towns := _continent.towns
	assert_eq(towns.grass_at(AT.x + 25.0, AT.y), 0.0, "none where it is trodden")
	assert_eq(towns.grass_at(AT.x + 35.0, AT.y), 1.0)
	assert_eq(towns.grass_at(AT.x + 5.0, AT.y), 1.0, "outside it as ever")

	var code := FileAccess.get_file_as_string("res://scenes/world/grass_tufts.glsl")
	var numbers := 0
	for found in RegEx.create_from_string("vec4 \\w+(?:\\[(\\d+)\\])?;").search_all(code.get_slice("uniform Field {", 1).get_slice("} field;", 0)):
		numbers += maxi(found.get_string(1).to_int(), 1)
	assert_eq(numbers * 16, GrassField.FIELD_BYTES, "the shader reads as many numbers as it is told")
	var grass: GrassField = autofree(GrassField.new())
	grass.map = GrassMap.new(_continent.terrain, null)
	grass.map.towns = towns
	assert_true(grass._go_by_town(Vector3(AT.x, 20.0, AT.y)), "the first time the shader gets a texture")
	assert_eq(grass._town_grass.get_size(), Vector2(40, 40))
	assert_eq(grass._town, towns.grass[0], "near the town that is its map")
	assert_false(grass._go_by_town(Vector3(AT.x + 900.0, 20.0, AT.y)), "and then never another: that would take a moment")
	assert_null(grass._town, "far from it all may grow")
	assert_eq(GrassField._map_of(null, 40).get_pixel(5, 20).r, 1.0)
	var wider := GrassField._map_of(towns.grass[0], 60)
	assert_eq([wider.get_pixel(5, 20).r, wider.get_pixel(30, 20).r, wider.get_pixel(50, 20).r], [0.0, 1.0, 1.0], "beyond a town that is smaller than the largest too")


func test_a_note_knows_the_room_and_leads_back_upstairs() -> void:
	# As the common land, over the same ground.
	var path := SCRATCH.path_join("with/towns/honeywell.json")
	var before := FileAccess.get_file_as_string(path)
	var town: Dictionary = JSON.parse_string(before)
	town.plots.append(town.plots[0].merged({"name": "hobday_plot", "house": ""}, true))
	_write(path, town)
	await _start("with", "hobday.landing")
	FileAccess.open(path, FileAccess.WRITE).store_string(before)
	var player := _continent.player
	player.rotate_camera(Vector2(400, -30))
	await wait_physics_frames(20)
	assert_eq(_continent.note_place(player.global_position, true), {"room": "hobday.landing", "house": "hobday", "town": "honeywell", "plot": "hobday"})
	var door := _house().before_door(1.0)[0]
	assert_eq(_continent.note_place(Vector3(door.x, _level, door.y), true), {"house": "hobday", "town": "honeywell", "plot": "hobday"}, "by its wall")
	assert_eq(_continent.note_place(Vector3(AT.x + 60.0, _level, AT.y), true), {})
	var at := player.global_position
	var yaw := player.camera_yaw
	var words := PackedStringArray(_continent.note_command())
	_restart()
	_has_started = false
	_continent = SCENE.instantiate()
	_continent.apply_command_line(words)
	assert_eq(_continent.start.count(","), 2)
	var start: String = _continent.start
	var look: float = _continent.look
	_continent.free()
	await _start("with", start)
	assert_eq(_in_room(), "landing")
	assert_almost_eq(_continent.player.global_position, at, Vector3.ONE * 0.03)
	assert_almost_eq(wrapf(deg_to_rad(-look), -PI, PI), yaw, 0.002)
