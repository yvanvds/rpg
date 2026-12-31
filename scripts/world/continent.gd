class_name Continent
extends "res://scripts/debug/world_walk.gd"
## The continent (scenes/world/continent.tscn), where the game is played (#378;
## docs/design/world-building.md, "The game on the continent"). The main menu starts it.
##
## The world, and what one does in it, is that of the walk it extends: the built ground with its
## water and grass, and for now also flying, the list of places and hiding the grass. This adds what
## makes it a game: the character with its clothes, the pack, the recipe book and the settings, the
## clock with its sun and night, and saving and loading. There are no NPCs, quests or law here
## yet, but for the burning bush, which talks (TalkingBush, #462); what a save of the village holds of them stays in it (SaveSystem.collect).
##
## A new game starts at the layout's first fixed point, and so does a save made in the village, whose
## coordinates mean nothing here. A save made here goes on where the player was, also in the water or
## in flight.
##
## Everything loads behind the [LoadingCover], which lifts when the player stands and what is round
## them is there: [signal started]. Without a built world a window says how to build one, and leads
## back to the menu; the save is then left alone.

## Emitted when the cover has lifted. The player has the controls from when it began to.
signal started

## This map in a save ([member Player.map]).
const MAP := "continent"
## Where a save has what the burning bush knows, beside its memory, which is with those of the NPCs.
const VOICES_SECTION := "voices"
const MAIN_MENU_SCENE := "res://scenes/ui/main_menu.tscn"
## The frames drawn behind the cover at least, in which the near brooks and stones are read, the
## shaders are made and the light settles, and at most, however the player is.
const SETTLE_FRAMES := 45
const SETTLE_FRAMES_MAX := 240
## What the walk's keys do, and these: how much cloud there is, the sun's colour, what the sky seldom does, and the weather.
const SKY_KEYS := {&"continent_clouds": KEY_K, &"continent_sun": KEY_L, &"continent_sky": KEY_O, &"continent_weather": KEY_U}
## Hours in the game after which the sky that the water mirrors is drawn again.
const SKY_AGE := 0.02
## With so much of the light from above the water is as light with SDFGI as without, by day and at night.
const LIGHT_ON_WATER := 0.75

## Goes back to the menu; replaces the world with [constant MAIN_MENU_SCENE] when not valid. Tests
## replace it.
var menu_opener := Callable()
var sun_cycle: SunCycle
## The weather where the player is, and what falls of it.
var weather: Weather
var falling: FallingWeather
## The magic dust that one can gather, after a dust fall.
var dust: SettledDust
## What one can gather in the hollow trees, or null where there are no trees.
var finds: HollowFinds
## What the sky does, and its clouds that lie low.
var sky: SkyWeather
var low_clouds: LowClouds

## Whether the save says where on this map the player is, and that they fly there.
var _has_place := false
var _was_flying := false
## What the save has of the dust that was gathered.
var _saved_dust: Variant = null
## And of what was gathered in the hollow trees.
var _saved_finds: Variant = null
var _clock_was_paused := false
var _loading := false
## The hour of the sky that the water mirrors, counted from the first day on: far from any before the first.
var _sky_hour := -INF

@onready var inventory_screen: InventoryScreen = %InventoryScreen
@onready var recipe_book_screen: RecipeBookScreen = %RecipeBookScreen
@onready var cover: LoadingCover = %LoadingCover
@onready var _clock: Node = get_node(^"/root/GameClock")


func _ready() -> void:
	# Its command line is the clock's (--hour) and the weather's, not that of the walk.
	read_arguments = false
	apply_command_line(OS.get_cmdline_user_args())
	for action: StringName in SKY_KEYS:
		if not InputMap.has_action(action):
			var key := InputEventKey.new()
			key.physical_keycode = SKY_KEYS[action]
			InputMap.add_action(action)
			InputMap.action_add_event(action, key)
	player.map = MAP
	_loading = true
	_clock_was_paused = _clock.paused
	_clock.paused = true
	player.set_controls_enabled(false)
	_run(false)
	await cover.say("Opening the world")
	super()
	if problem.is_empty():
		_run(true)
		await _settle()
	_let_time_go()
	if not problem.is_empty():
		cover.stand_behind()
		return
	player.set_controls_enabled(true)
	await cover.lift()
	if notes != null:
		notes.begin(player)
	started.emit()


## Not behind the cover.
func _can_note_at_once() -> bool:
	return false


func _exit_tree() -> void:
	super()
	for action: StringName in SKY_KEYS:
		if InputMap.has_action(action):
			InputMap.erase_action(action)
	PlayerSave.unregister(self)
	var saves := get_node_or_null(^"/root/SaveSystem")
	if saves != null and talking_bush != null:
		saves.unregister_section(VOICES_SECTION)
		saves.unregister_directory(NpcSpawner.MEMORY_DIRECTORY)
	_let_time_go()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"save_game") and player != null and not _loading:
		save_game()
		get_viewport().set_input_as_handled()
	elif sky != null and player != null and player.controls_enabled and SKY_KEYS.keys().any(event.is_action_pressed):
		_change_sky(event)
		get_viewport().set_input_as_handled()
	else:
		super(event)


func _process(delta: float) -> void:
	super(delta)
	if player == null:
		return
	# On foot it is a game, and no tool.
	(_ui.get_node(^"Status") as Control).visible = flying
	_renew_sky_for_water()


## Saves the game (the save_game action); see [method PlayerSave.save_game].
func save_game() -> bool:
	return PlayerSave.save_game(player)


## Reads "--at=PLACE", "--at=X,Z" or "--at=X,Y,Z", "--look=DEGREES" from north over east, "--fly" and the flags of exact_view.gd, from [param args]: where a new game starts, to look at something in it (#463).
func apply_command_line(args: PackedStringArray) -> void:
	for arg in args:
		var value := arg.get_slice("=", 1)
		if arg.begins_with("--at=") and not value.is_empty():
			start = value
		elif arg.begins_with("--look=") and value.is_valid_float():
			look = value.to_float()
		elif arg == "--fly":
			in_flight = true
		elif arg.get_slice("=", 0) in ExactView.FLAGS and ExactView.is_valid(arg.get_slice("=", 0), value):
			view[arg.get_slice("=", 0)] = value


## Nothing in the world moves before it is there.
func _run(on: bool) -> void:
	set_process(on)
	set_physics_process(on)
	if not on:
		player.set_physics_process(false)


func _let_time_go() -> void:
	if _loading:
		_loading = false
		_clock.paused = _clock_was_paused


func _arrive() -> void:
	inventory_screen.setup(player)
	recipe_book_screen.setup(player)
	PlayerSave.register(player, _save_player, _load_player)
	var saves := get_node_or_null(^"/root/SaveSystem")
	if saves != null and talking_bush != null:
		saves.register_section(VOICES_SECTION, func() -> Dictionary: return {talking_bush.npc_id: talking_bush.save_state()},
				func(data: Dictionary) -> void: talking_bush.load_state(data.get(talking_bush.npc_id, {})))
		saves.register_directory(NpcSpawner.MEMORY_DIRECTORY, func() -> Dictionary: return {talking_bush.npc_id: talking_bush.memory.to_dict()},
				func(data: Dictionary) -> void: talking_bush.memory.from_dict(data.get(talking_bush.npc_id, {})))
	if _has_place:
		_go_on()
	else:
		super()
	# After the clock is as it was saved.
	weather = Weather.new()
	weather.who = player
	weather.terrain = terrain
	sky = SkyWeather.new()
	sky.wind = wind
	sky.weather = weather
	for wrong: String in [weather.apply_command_line(OS.get_cmdline_user_args()), sky.apply_command_line(OS.get_cmdline_user_args())]:
		if not wrong.is_empty():
			printerr("continent.gd: " + wrong)
	add_child(weather)
	wind.weather = weather
	wind.strength = weather.wind_in(wind.strength)
	add_child(sky)
	weather.sky = sky
	sky.dust_fell = weather.dust_fell
	sun_cycle = SunCycle.new()
	sun_cycle.name = "SunCycle"
	sun_cycle.world_environment = light
	sun_cycle.weather = sky
	sun_cycle.now = weather
	add_child(sun_cycle)
	caves.sun_cycle = sun_cycle
	if towns != null:
		towns.sun_cycle = sun_cycle
	low_clouds = LowClouds.new()
	low_clouds.weather = sky
	low_clouds.now = weather
	low_clouds.environment = light
	low_clouds.sun = light.get_node(^"Sun")
	add_child(low_clouds)
	low_clouds.begin(terrain, _sea_level, _settlement(SkyWeather.read().smog.at))
	falling = FallingWeather.new()
	falling.weather = weather
	falling.wind = wind
	falling.sun_cycle = sun_cycle
	add_child(falling)
	falling.begin(terrain, player.water, player)
	if towns != null:
		towns.changed.connect(falling.open_sky.forget)
	loose.weather = weather
	dust = SettledDust.new()
	dust.weather = weather
	dust.terrain = terrain
	dust.water = player.water
	dust.player = player
	dust.load_state(_saved_dust)
	add_child(dust)
	if trees != null:
		finds = HollowFinds.new()
		finds.hollows = trees.hollows
		finds.terrain = terrain
		finds.player = player
		finds.load_state(_saved_finds)
		add_child(finds)


func _note_clock() -> Dictionary:
	return {"day": _clock.day, "hour": snappedf(_clock.hour, 0.01), "time": _clock.format_time()}


func _note_weather() -> Dictionary:
	var found := super()
	found.merge({"kind": weather.kind(), "words": Weather.words_for(weather.now, sky.cover), "clouds": snappedf(sky.cover, 0.01), "wet": snappedf(weather.wet, 0.01), "settled": snappedf(weather.settled, 0.01), "sun": sky.sun})
	return found


## The weather is the one there was, for in another game the clock gives another.
func note_command() -> Array[String]:
	var words: Array[String] = []
	var there := ExactView.of(player)
	for flag in there:
		words.append("%s=%s" % [flag, there[flag]])
	if flying:
		words.append("--fly")
	words.append_array(["--day=%d" % _clock.day, "--hour=%.2f" % _clock.hour, "--weather=%s" % weather.kind(), "--clouds=%.2f" % sky.cover, "--wind=%.2f" % wind.strength,
			"--sun=%s" % (sky.sun if sky.sun_strength > 0.5 else SkyWeather.PLAIN),
			"--sky=%s" % (SkyWeather.REMEMBERS if sky.remembers > 0.5 else SkyWeather.VALLEYS if sky.valleys > 0.5 else SkyWeather.NOTHING)])
	return words


## The middle of a settlement of the layout, as x and z, or Vector2.INF.
func _settlement(id: String) -> Vector2:
	for place: Dictionary in BuiltRegions.read_json(layout).get("settlements", []):
		if place.id == id:
			return _point(place.at)
	return Vector2.INF


## Has the clouds, the sun, what the sky seldom does or the weather go on to the next that they can be, and after the last to what the clock says.
func _change_sky(event: InputEvent) -> void:
	if event.is_action_pressed(&"continent_clouds"):
		var next := SkyWeather.LEVELS.values().find(sky.fixed_cover) + 1
		var level: String = SkyWeather.LEVELS.keys()[next] if next < SkyWeather.LEVELS.size() else ""
		sky.fixed_cover = SkyWeather.LEVELS.get(level, NAN)
		_say_sky("Clouds", level)
	elif event.is_action_pressed(&"continent_sun"):
		sky.fixed_sun = _next_of([SkyWeather.PLAIN] + SkyWeather.SUN_COLORS.keys(), sky.fixed_sun)
		_say_sky("Sun", sky.fixed_sun)
	elif event.is_action_pressed(&"continent_weather"):
		weather.fixed = _next_of(Weather.KINDS.keys(), weather.fixed)
		_say_sky("Weather", weather.fixed)
	else:
		sky.fixed_event = _next_of(SkyWeather.EVENTS, sky.fixed_event)
		_say_sky("Sky", sky.fixed_event)


func _next_of(all: Array, now: String) -> String:
	var next := all.find(now) + 1
	return all[next] if next < all.size() else ""


func _say_sky(what: String, how: String) -> void:
	player.show_message(what, how.capitalize() if not how.is_empty() else "By the clock")


func _save_player() -> Dictionary:
	var state := player.save_state()
	if flying:
		state.flying = true
	var gathered := dust.save_state()
	if not gathered.is_empty():
		state.dust = gathered
	if finds != null and not finds.save_state().is_empty():
		state.hollow_trees = finds.save_state()
	return state


func _load_player(data: Dictionary) -> void:
	_has_place = player.load_state(data)
	_saved_dust = data.get("dust") if _has_place else null
	_saved_finds = data.get("hollow_trees") if _has_place else null
	_was_flying = _has_place and data.get("flying", false) == true


## Goes on where the save has the player: exactly there, unless the ground has changed.
func _go_on() -> void:
	stand_at(player.global_position, _was_flying)
	_show_round_player()


## Waits until what is round the player is there, and they stand, swim or fly.
func _settle() -> void:
	for frame in SETTLE_FRAMES_MAX:
		await get_tree().process_frame
		if frame >= SETTLE_FRAMES and (flying or player.swimming or player.is_on_floor()):
			return


## The sky that the water mirrors with SDFGI (BuiltWater._sky) is drawn once, as light or dark as it
## is then: so now and then it is drawn again, in one frame.
func _renew_sky_for_water() -> void:
	var sky := terrain.get_node_or_null(^"SkyOnWater") as ReflectionProbe
	if sky == null:
		return
	var hour: float = _clock.day * 24.0 + _clock.hour
	var due := absf(hour - _sky_hour) > SKY_AGE
	sky.update_mode = ReflectionProbe.UPDATE_ALWAYS if due else ReflectionProbe.UPDATE_ONCE
	if due:
		_sky_hour = hour
		# The probe knows only the sky, and at night most of the light is not from there.
		# The cycle comes after this node in a frame.
		sun_cycle.update()
		sky.ambient_mode = ReflectionProbe.AMBIENT_COLOR
		sky.ambient_color = sun_cycle.light_from_above()
		sky.ambient_color_energy = LIGHT_ON_WATER


## Without a world there is nothing to play, nor to save.
func _show_problem() -> void:
	get_node(^"/root/SaveSystem").end_session()
	super()
	var window: BvWindow = _ui.get_node(^"Problem")
	window.title = "No World Yet"
	var back := window.set_actions("Back to the menu")[0]
	back.grab_focus()
	window.primary_pressed.connect(_open_menu)


func _open_menu() -> void:
	if menu_opener.is_valid():
		menu_opener.call()
	else:
		get_tree().change_scene_to_file(MAIN_MENU_SCENE)
