extends SceneTree
## Pictures of people who come out of a lake and dry (#361; docs/design/player-character.md, "Wet and dry"): the
## real player in the walk on the continent (scenes/debug/world_walk.tscn), who swims, or wades to the waist,
## walks ashore, turns to the camera and stands there while hair, clothes and skin dry, each as long as it takes.
##
##     xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --fixed-fps 30 \
##         -s tools/render_wet_look_test.gd -- --out DIR
##     ... -- --out DIR --who light --story wade --time dusk --view bust --after 0 --after 45     # each repeatable
##     ... -- --out DIR --walk                        # and each sixth frame from the player's own camera on the way
##     ... -- --out DIR --world DIR                   # a built world that is not in world_build/
##     ... -- --out DIR --measure                     # instead: the graphics card's time for 20 people, dry and wet
##
## It writes <who>_<story>_<time>_<view>.png, the seconds of --after side by side, the first one "dry", before the
## water. It needs a built world and a real renderer.

const SCENE := "res://scenes/debug/world_walk.tscn"
const BODY := preload("res://scenes/characters/base_body.tscn")
## A sandy bank of a lake that gets deep within 20 m, and the way into it.
const AT := "2307,-1318"
const LOOK := 255.0
## All of them adults. "marks" are sliders of the skin, "sliders" those of the body.
const WHO := {
	"light": {"race": "human", "skin": "#f4dccb", "eyes": "#5d7f4a", "hair": "hair_wavy_long", "hair_color": "#d8c08e",
			"gear": ["leather_jerkin"], "sliders": {"masculinity": -0.5}},
	"dark": {"race": "human", "skin": "#524944", "eyes": "#3b2a1c", "hair": "hair_short_curls", "beard": "beard_boxed",
			"hair_color": "#1e1915", "gear": ["iron_breastplate"], "sliders": {"masculinity": 0.7, "muscle": 0.4}},
	"marked": {"race": "human", "skin": "#ffffff", "eyes": "#4f7a9a", "hair": "hair_tousled", "hair_color": "#7a3b22", "gear": [],
			"sliders": {"masculinity": 0.6, "muscle": 0.5, "weight": -0.3, "freckles_face": 0.8, "freckles_body": 0.8, "moles": 0.4,
			"scar_side": 0.8, "scar_shoulder": 0.7, "scar_cheek": 0.7, "scar_shin": 0.8, "body_hair_chest": 0.6, "body_hair_arms": 0.6,
			"body_hair_legs": 0.7, "age": 0.4}},
	"dwarf": {"race": "dwarf", "skin": "#e0b89c", "eyes": "#4a3a2a", "hair": "hair_receding_long", "beard": "beard_full",
			"hair_color": "#a8542c", "gear": ["leather_jerkin", "cap"], "sliders": {"masculinity": 0.8}},
}
const STORIES: Array[String] = ["swim", "wade"]
const TIMES := {"sun": 10.0, "dusk": 19.1}
## Metres from the camera, degrees it sees, and how high it looks, as a share of the body's height.
const VIEWS := {"body": [4.2, 28.0, 0.5], "bust": [1.6, 26.0, 0.86], "legs": [2.0, 30.0, 0.32]}
const TILE := Vector2i(560, 900)
const AFTER: Array[float] = [0.0, 30.0, 60.0, 120.0]
const ACTIONS: Array[StringName] = [&"move_forward", &"move_back", &"dive"]
## The water comes to this share of the body's height when they wade.
const WADES := 0.5
const CROWD := 20
const ROUNDS := 12

var _out := ""
var _world := ""
var _asked := {"--who": [], "--story": [], "--time": [], "--view": [], "--after": []}
var _walk_too := false
var _walk: Node3D
var _camera: Camera3D
var _cycle: SunCycle
var _clock: Node


class Clock:
	extends Node
	var hour := 12.0


func _init() -> void:
	# What it puts somewhere is there at once, and not a physics step later (#354).
	physics_interpolation = false
	_run.call_deferred()


func _run() -> void:
	var known := {"--who": WHO.keys(), "--story": STORIES, "--time": TIMES.keys(), "--view": VIEWS.keys()}
	var measure := false
	var args := Array(OS.get_cmdline_user_args())
	while not args.is_empty():
		var option: String = args.pop_front()
		if option in ["--walk", "--measure"]:
			_walk_too = _walk_too or option == "--walk"
			measure = measure or option == "--measure"
			continue
		var value: String = args.pop_front() if not args.is_empty() else ""
		if option == "--out" and value != "":
			_out = value
		elif option == "--world" and value != "":
			_world = value
		elif option == "--after" and value.is_valid_float():
			_asked[option].append(value.to_float())
		elif known.has(option) and value in known[option]:
			_asked[option].append(value)
		else:
			_fail("it does not know \"%s %s\"" % [option, value])
			return
	if _out.is_empty() or DisplayServer.get_name() == "headless":
		_fail("give a folder with --out, and run it under xvfb-run")
		return
	known["--after"] = AFTER
	for option: String in _asked:
		if _asked[option].is_empty():
			_asked[option] = known[option]
	DirAccess.make_dir_recursive_absolute(_out)
	if not _open():
		return
	if measure:
		await _measure()
	else:
		for who: String in _asked["--who"]:
			for story: String in _asked["--story"]:
				for time: String in _asked["--time"]:
					await _tell(who, story, time)
	quit()


func _open() -> bool:
	_walk = load(SCENE).instantiate()
	_walk.read_arguments = false
	# The same in every run.
	_walk.wind_strength = Wind.FAIR
	if _world != "":
		_walk.world = _world
	_walk.start = AT
	_walk.look = LOOK
	(_walk.get_node(^"%Player") as Player).capture_mouse = false
	root.add_child(_walk)
	if not _walk.problem.is_empty():
		_fail(_walk.problem)
		return false
	(_walk.get_node(^"Ui") as CanvasLayer).hide()
	_walk.player.hud.hide()
	_walk.player.hud.toasts.hide()
	_camera = Camera3D.new()
	_camera.near = 0.05
	_camera.far = 30000.0
	_walk.add_child(_camera)
	_clock = Clock.new()
	_walk.add_child(_clock)
	_cycle = SunCycle.new()
	_cycle.clock = _clock
	_cycle.world_environment = _walk.find_children("*", "WorldEnvironment", true, false)[0]
	_walk.add_child(_cycle)
	return true


static func looks_of(who: String) -> CharacterAppearance:
	var person: Dictionary = WHO[who]
	var looks := CharacterAppearance.preset(person.race)
	for slider: String in person.sliders:
		looks.set_value(slider, person.sliders[slider])
	looks.set_color("skin", Color.html(person.skin))
	looks.set_color("eye", Color.html(person.eyes))
	looks.set_color("hair", Color.html(person.hair_color))
	looks.hair = person.hair
	looks.beard = person.get("beard", "")
	return looks


## [param who] goes into the water, as [param story] says, and out of it, and dries.
func _tell(who: String, story: String, time: String) -> void:
	var player: Player = _walk.player
	root.size = TILE
	_clock.hour = TIMES[time]
	_cycle.update()
	player._wetness.dry()
	player.set_appearance(looks_of(who))
	CharacterGear.show_top(player.get_model(), CharacterBust.has_bust(player.appearance))
	for piece: String in WHO[who].gear:
		CharacterGear.wear(player.get_model(), GearPiece.find(piece))
	_walk.go_to(AT, LOOK)
	for frame in 20:
		await process_frame
	var tiles := {}
	for view: String in _asked["--view"]:
		tiles[view] = []
	await _stand(tiles)
	player.look_toward(Vector3.FORWARD.rotated(Vector3.UP, -deg_to_rad(LOOK)))
	if _walk_too:
		player.get_node(^"%Camera3D").make_current()
	var height := NpcBody.top(player.get_model())
	var folder := "%s_%s_%s_walk" % [who, story, time]
	await _go(&"move_forward", 60.0, func() -> bool:
		var here := player.water.at(player.global_position)
		return player.swimming if story == "swim" else here != null and here.level - player.global_position.y >= WADES * height, "")
	if story == "swim":
		await _go(&"move_forward", 2.5, func() -> bool: return false, "")
	await _go(&"move_back", 60.0, _is_ashore, folder)
	await _go(&"move_back", 0.8, func() -> bool: return false, folder)
	var dried := 0.0
	for after: float in _asked["--after"]:
		# Four times as fast, in steps as long as they always are.
		Engine.time_scale = 4.0
		while dried < after:
			await process_frame
			dried += 4.0 / 30.0
		Engine.time_scale = 1.0
		await _stand(tiles)
		dried += 0.4
	for view: String in tiles:
		var row: Array = tiles[view]
		var sheet := Image.create_empty(TILE.x * row.size(), TILE.y, false, Image.FORMAT_RGB8)
		for i in row.size():
			(row[i] as Image).convert(Image.FORMAT_RGB8)
			sheet.blit_rect(row[i], Rect2i(Vector2i.ZERO, TILE), Vector2i(TILE.x * i, 0))
		var file := _out.path_join("%s_%s_%s_%s.png" % [who, story, time, view])
		sheet.save_png(file)
		print("render_wet_look_test.gd: wrote ", file)


## Whether the player is out of the water. It looks beside the feet too: once somebody stopped while still in it up to
## the hips, which did not happen again, so why is not known.
func _is_ashore() -> bool:
	var at: Vector3 = _walk.player.global_position
	return [Vector3.ZERO, Vector3(0.3, 0.0, 0.2), Vector3(-0.2, 0.0, 0.3)].all(
			func(aside: Vector3) -> bool: return _walk.player.water.at(at + aside) == null)


## Holds [param action] for so many seconds at most, or until [param done]; the pictures of the way go in
## [param folder].
func _go(action: StringName, seconds: float, done: Callable, folder: String) -> void:
	Input.action_press(action)
	var frame := 0
	while frame < seconds * 30.0 and not done.call():
		await process_frame
		if _walk_too and folder != "" and frame % 6 == 0:
			await RenderingServer.frame_post_draw
			DirAccess.make_dir_recursive_absolute(_out.path_join(folder))
			var files := DirAccess.get_files_at(_out.path_join(folder)).size()
			root.get_texture().get_image().save_jpg(_out.path_join(folder).path_join("frame_%03d.jpg" % files), 0.9)
		frame += 1
	Input.action_release(action)


## Takes a picture of the player from each view, turned to the camera, which has the sun beside it.
func _stand(tiles: Dictionary) -> void:
	var player: Player = _walk.player
	var sun: Vector3 = _cycle.sun_direction(_clock.hour)
	var way := Vector3(sun.x, 0.0, sun.z).normalized().rotated(Vector3.UP, deg_to_rad(50.0))
	player.face(way.rotated(Vector3.UP, deg_to_rad(-14.0)))
	for frame in 10:
		await process_frame
	var height := NpcBody.top(player.get_model())
	_camera.make_current()
	_walk.terrain.set_camera(_camera)
	for view: String in tiles:
		var seen: Array = VIEWS[view]
		var middle: Vector3 = player.global_position + Vector3.UP * height * seen[2]
		_camera.fov = seen[1]
		_camera.look_at_from_position(middle + way * seen[0] * height / 1.8 + Vector3.UP * 0.4, middle)
		for frame in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		tiles[view].append(root.get_texture().get_image())


## Milliseconds of the graphics card for a picture of 1920 x 1080 with [constant CROWD] people in it, and nothing else: the least of
## [constant ROUNDS] rounds, by turns.
func _measure() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	root.size = Vector2i(1920, 1080)
	_clock.hour = TIMES.sun
	_cycle.update()
	# Nothing but them, the sun and the sky.
	for other: Node3D in [_walk.player, _walk.terrain, _walk.water, _walk.grass]:
		if other != null:
			other.hide()
	_walk.process_mode = Node.PROCESS_MODE_DISABLED
	var middle: Vector3 = _walk.player.global_position + Vector3(0.0, 0.0, -1.0)
	var crowd: Array[Node3D] = []
	for i in CROWD:
		var who: String = WHO.keys()[i % WHO.size()]
		var model: Node3D = BODY.instantiate()
		_walk.add_child(model)
		CharacterGear.wear_underwear(model, CharacterBust.has_bust(looks_of(who)))
		for piece: String in WHO[who].gear:
			CharacterGear.wear(model, GearPiece.find(piece))
		looks_of(who).bake(model)
		model.global_position = middle + Vector3(0.75 * (i % 7 - 3), 0.0, 0.8 - 0.9 * (i / 7))
		crowd.append(model)
	_camera.make_current()
	_walk.terrain.set_camera(_camera)
	_camera.fov = 65.0
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	for view: Array in [["from 4 m", 4.6], ["close by", 2.2], ["at 24 m", 24.0]]:
		_camera.look_at_from_position(middle + Vector3(0.0, 1.7, view[1]), middle + Vector3.UP * 0.9)
		for frame in 30:
			await process_frame
		var least := {}
		for round in ROUNDS:
			var states := _states()
			for i in states.size():
				var state := states[(i + round) % states.size()]
				_put_in_state(crowd, state)
				var spent := 0.0
				for frame in 90:
					RenderingServer.force_draw(false, 1.0 / 60.0)
					if frame >= 30:
						spent += RenderingServer.viewport_get_measured_render_time_gpu(viewport) / 60.0
				least[state] = minf(least.get(state, INF), spent)
		print("%d people %s: %s" % [CROWD, view[0], ", ".join(least.keys().map(
				func(state: String) -> String: return "%s %.2f ms" % [state, least[state]]))])


func _states() -> Array[String]:
	return ["dry", "wet", "waded"]


func _put_in_state(crowd: Array[Node3D], state: String) -> void:
	var wetness := CharacterWetness.new()
	for i in 60:
		wetness.step(1.0 / 30.0, {"wet": CharacterWetness.ALL_OVER, "waded": 0.8}.get(state, 0.0))
	for model in crowd:
		wetness.show_on(model)


func _fail(why: String) -> void:
	printerr("render_wet_look_test.gd: " + why)
	quit(1)
