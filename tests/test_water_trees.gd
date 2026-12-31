extends GutTest
## The water trees and the burning bush in the game (#459; docs/design/trees-and-foliage.md, "The trees that mages made"): the real player comes up to a tap, which the game finds by where one stands,
## bumps into the bush and never gets caught in it, and its fire lights the ground round it, never twice alike, as high as it is told to burn.

const PLAYER := preload("res://scenes/player/player.tscn")
const WORLD := "user://test_water_trees"
const TREES := {"water_tree_a": Vector3.ZERO, "water_tree_b": Vector3(30, 0, 0), "water_tree_c": Vector3(60, 0, 0), "water_tree_wild": Vector3(90, 0, 0)}
const BUSH := Vector3(0, 0, 60)
const TURNED := 0.6
const FASTER := 3

var _ticks := Engine.physics_ticks_per_second
var _field: WonderField
var _player: Player


func before_all() -> void:
	Engine.physics_ticks_per_second = _ticks * FASTER
	Engine.time_scale = FASTER
	var wonders := {"burning_bush": [Transform3D(Basis.IDENTITY, BUSH)]}
	for kind: String in TREES:
		wonders[kind] = [Transform3D(Basis(Vector3.UP, TURNED), TREES[kind])]
	SmallRocks.write(WORLD, wonders, "small", [], "wonders")


func after_all() -> void:
	Engine.physics_ticks_per_second = _ticks
	Engine.time_scale = 1.0


func before_each() -> void:
	SunCycle.shown_twilight = 0.0
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	body.add_child(shape)
	add_child_autofree(body)
	_player = PLAYER.instantiate()
	_player.capture_mouse = false
	add_child_autofree(_player)
	_field = WonderField.open(WORLD)
	add_child_autofree(_field)
	_field.begin_for(_player.get_node(^"%Camera3D"), null, _player)


func after_each() -> void:
	SunCycle.shown_twilight = 0.0
	for action: StringName in [&"move_forward", &"jump"]:
		Input.action_release(action)


## The player goes from [param from] the way of [param yaw] for so many ticks.
func _walk(from: Vector3, yaw: float, ticks: int) -> Vector3:
	_player.global_position = from
	_player.velocity = Vector3.ZERO
	return await _walk_on(yaw, ticks)


func _walk_on(yaw: float, ticks: int) -> Vector3:
	_player.camera_yaw = yaw
	Input.action_press(&"move_forward")
	await wait_physics_frames(ticks)
	Input.action_release(&"move_forward")
	return _player.global_position


func test_one_comes_up_to_a_tap_and_the_game_knows_which() -> void:
	for kind: String in TREES:
		var stands := Transform3D(Basis(Vector3.UP, TURNED), TREES[kind])
		var came := await _walk(stands * Vector3(0.0, 0.1, 6.0), TURNED, 200)
		assert_gt((stands.affine_inverse() * came).z, 0.9, "not into %s" % kind)
		var taps := _field.taps_near(came, 2.5)
		if kind == WonderField.WITHOUT_TAP:
			assert_eq(taps.size(), 0, "it has no tap yet")
		else:
			assert_eq(Array(taps).map(_field.kind_of), [kind], "within reach from where one can stand, at %s" % (stands.affine_inverse() * came))
		assert_eq(_field.taps_near(stands * Vector3(0.0, 0.0, 9.0), 2.5).size(), 0, "and not from afar")


func test_nobody_gets_stuck_in_the_bush() -> void:
	for side in 6:
		var yaw := TAU * side / 6.0
		var out := Vector3.BACK.rotated(Vector3.UP, yaw)
		var came := await _walk(BUSH + out * 3.5 + Vector3.UP * 0.1, yaw, 90)
		assert_gt(Vector2(came.x - BUSH.x, came.z - BUSH.z).length(), 1.0, "it stops one, from side %d" % side)
		came = await _walk_on(yaw + PI, 60)
		assert_gt(Vector2(came.x - BUSH.x, came.z - BUSH.z).length(), 2.2, "and lets one go")
	# Nor on top of it.
	_player.global_position = BUSH + Vector3(0.1, 3.0, 0.1)
	_player.velocity = Vector3.ZERO
	var came := await _walk_on(0.0, 150)
	assert_lt(came.y, 0.1)
	assert_gt(Vector2(came.x - BUSH.x, came.z - BUSH.z).length(), 1.0)


func test_the_fire_lights_the_ground_at_night_and_is_never_still() -> void:
	assert_eq(Array(_field.of_kind(WonderField.BURNING_BUSH, BUSH + Vector3.RIGHT * 3.0, 5.0)).size(), 1, "to talk to")
	var fire := _field.fire
	assert_not_null(fire)
	assert_lt(fire.position.distance_to(BUSH + Vector3.UP * FireLight.HIGH), 0.5)
	assert_false(fire in _field._lights, "a light of its own")
	var seen: Array[float] = []
	for i in 60:
		await get_tree().process_frame
		seen.append(snappedf(fire.light_energy, 0.0001))
	assert_gt(seen.min(), 0.4 * FireLight.STRENGTH, "it never goes out")
	var several := {}
	for energy in seen:
		several[energy] = true
	assert_gt(several.size(), 30, "nor is it still")
	SunCycle.shown_twilight = 1.0
	await wait_process_frames(2)
	assert_lt(fire.light_energy, 0.5 * FireLight.STRENGTH, "by day the sun leaves little of it")


## They have what stands near drawn six times more, from however far (#522).
func test_its_shadows_are_gone_from_afar_and_its_light_is_not() -> void:
	var fire := _field.fire
	var camera := Camera3D.new()
	add_child_autofree(camera)
	camera.make_current()
	for at: Array in [[10.0, 1.0], [FireLight.SHADOWS.x - 2.0, 1.0], [lerpf(FireLight.SHADOWS.x, FireLight.SHADOWS.y, 0.5), 0.5], [FireLight.SHADOWS.y + 2.0, 0.0], [10.0, 1.0]]:
		camera.global_position = BUSH + Vector3(at[0], FireLight.HIGH, 0.0)
		await wait_process_frames(2)
		assert_almost_eq(fire.shadow_opacity, at[1] as float, 0.02, "from %.0f m" % at[0])
		assert_eq(fire.shadow_enabled, at[1] > 0.0, "and it draws none that one can't see, from %.0f m" % at[0])
		assert_true(fire.visible)
	assert_gt(fire.distance_fade_begin, 2.0 * FireLight.SHADOWS.y)


func test_the_flames_and_their_light_rise_and_sink_together() -> void:
	var fire := _field.fire
	var flames := fire._flames
	for water: String in ["sea", "water", "brook"]:
		assert_gt(flames.render_priority, (load("res://scenes/world/%s_material.tres" % water) as Material).render_priority, "the %s behind them hides nothing of them" % water)
	fire.burns = 0.0
	await wait_process_frames(2)
	assert_eq(fire.light_energy, 0.0)
	assert_eq(flames.get_shader_parameter(&"burns"), 0.0)
	fire.burns = 1.4
	await wait_process_frames(2)
	assert_gt(fire.light_energy, 0.5 * FireLight.STRENGTH)
	assert_almost_eq(flames.get_shader_parameter(&"burns") as float, 1.4, 0.001)
	_field.remove_child(fire)
	assert_eq(flames.get_shader_parameter(&"burns"), 1.0, "the next one burns as it does by itself")
	fire.free()
	_field.fire = null
