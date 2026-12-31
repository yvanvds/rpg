extends GutTest
## End-to-end: how loud the game is (#520; docs/design/settings.md, "Sound"). The player stands before a hive of the museum (scenes/debug/house_look.tscn), opens the settings with Esc and moves the slider, while the bees go
## on. What is measured is what comes out of the Master bus, so what one hears.

const LOOK := preload("res://scenes/debug/house_look.tscn")
const Keys := preload("res://tests/ui_keys.gd")

var _settings: Node
var _clock: Node
var _saved := {}


func before_each() -> void:
	_settings = get_node(^"/root/GameSettings")
	_clock = get_node(^"/root/GameClock")
	_saved = {"hour": _clock.hour, "paused": _clock.paused}


func after_each() -> void:
	_settings.reset()
	_clock.hour = _saved.hour
	_clock.paused = _saved.paused


## The loudest that comes out during a second, in dB.
func _heard() -> float:
	# What was mixed before the slider moved is still on its way.
	await wait_seconds(0.3)
	var most := -INF
	var until := Time.get_ticks_msec() + 1000
	while Time.get_ticks_msec() < until:
		for channel in AudioServer.get_bus_channels(0):
			most = maxf(most, maxf(AudioServer.get_bus_peak_volume_left_db(0, channel), AudioServer.get_bus_peak_volume_right_db(0, channel)))
		await get_tree().process_frame
	return most


func test_the_bees_get_softer_with_the_slider_and_are_silent_at_0() -> void:
	var look := LOOK.instantiate()
	look.arguments = PackedStringArray(["--house", "beehive_museum", "--at", "9", "--hour", "12"])
	look.get_node(^"Player").capture_mouse = false
	add_child_autofree(look)
	assert_eq(look.problem, "")
	var full := await _heard()
	assert_gt(full, -60.0, "one hears the bees")
	Keys.press(get_viewport(), KEY_ESCAPE)
	var screen: SettingsScreen = look.get_node(^"SettingsScreen")
	assert_true(screen.is_open())
	screen.get_tabs().select(1)
	var field: BvField = screen.fields.volume
	assert_true(field.is_visible_in_tree())
	assert_eq(field.get_value_text(), "100%")
	var slider: HSlider = field.control
	slider.value = 0.5
	assert_eq(field.get_value_text(), "50%")
	var half := await _heard()
	assert_between(full - half, 6.0, 18.0, "softer, but not gone")
	slider.value = 0.0
	assert_eq(field.get_value_text(), "Off")
	assert_lt(await _heard(), -150.0, "silent")
	slider.value = 1.0
	assert_almost_eq(await _heard(), full, 6.0, "and back")
	Keys.press(get_viewport(), KEY_ESCAPE)
	assert_false(screen.is_open())
	assert_true((look.get_node(^"Player") as Player).controls_enabled)


## So that voices can have one of their own beside it.
func test_the_sounds_of_the_world_have_their_own_bus() -> void:
	var world := AudioServer.get_bus_index(Bees.BUS)
	assert_gt(world, 0)
	assert_eq(AudioServer.get_bus_send(world), &"Master")
	var bees := Bees.new()
	add_child_autofree(bees)
	var was := SunCycle.shown_twilight
	SunCycle.shown_twilight = 1.0
	Bees.go_round(bees.position, 1.0)
	SunCycle.shown_twilight = was
	var guest := HiveGuest.new()
	for i in 2:
		var feeler := Node3D.new()
		feeler.name = "Feeler%d" % i
		guest.add_child(feeler)
	add_child_autofree(guest)
	for one: Node in [bees, guest]:
		assert_eq((one.get_node(^"Hum") as AudioStreamPlayer3D).bus, Bees.BUS)
