extends GutTest
## The trees of the forests in the game (TreeField, #408; docs/design/world-building.md, "The trees"), on a flat floor with a few
## trees on it: one can't walk through a trunk and doesn't get stuck between two, only those round about are solid, the graphics settings
## set how far away they have their detail, and without built trees there are none.
##
## Which are drawn, and how, is worked out on the GPU by scenes/world/trees.glsl: that test needs a display (xvfb-run, and not
## --headless).

const PLAYER := preload("res://scenes/player/player.tscn")
const WORLD := "user://test_tree_field"
## One right ahead, a pair as near each other as two hazels may stand, a pair too near to get through, one with a hollow, and
## one far off.
const AHEAD := Vector3(0, 0, -8)
const PAIR: Array[Vector3] = [Vector3(18, 0, -8), Vector3(21.2, 0, -8)]
const NARROW: Array[Vector3] = [Vector3(-20, 0, -8), Vector3(-18.7, 0, -8.3)]
## Two brambles as near each other as they may stand, and one with a large one: their canes touch.
const BRIARS: Array[Vector3] = [Vector3(60, 0, -8), Vector3(62.5, 0, -8)]
const LARGE_BRIARS: Array[Vector3] = [Vector3(80, 0, -8), Vector3(83.5, 0, -8)]
const HOLLOW := Vector3(-40, 0, -8)
const FAR_OFF := Vector3(0, 0, -150)
## How wide the player is, from its middle.
const BODY := 0.3

var _field: TreeField
var _player: Player


func before_all() -> void:
	SmallForest.write(WORLD, {"oak_tall": [AHEAD, FAR_OFF, NARROW[0], NARROW[1]], "hazel": PAIR, "oak_hollow": [HOLLOW],
			"bramble": BRIARS + [LARGE_BRIARS[0]], "bramble_large": [LARGE_BRIARS[1]]})


func before_each() -> void:
	get_node(^"/root/GameSettings").reset()
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	body.add_child(shape)
	add_child_autofree(body)
	_player = PLAYER.instantiate()
	_player.capture_mouse = false
	add_child_autofree(_player)
	_field = TreeField.open(WORLD)
	add_child_autofree(_field)
	_field.begin(_player.get_node(^"%Camera3D"), null, _player)


func after_each() -> void:
	for action: StringName in [&"move_forward", &"sprint"]:
		Input.action_release(action)
	get_node(^"/root/GameSettings").reset()


## Runs north for so many steps, from [param from]. Returns where the player is then.
func _run_north(from: Vector3, ticks: int, yaw := 0.0) -> Vector3:
	_player.global_position = from
	_player.velocity = Vector3.ZERO
	_player.camera_yaw = yaw
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	await wait_physics_frames(ticks)
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	return _player.global_position


func _solid() -> Array[Node]:
	return _field.find_children("*", "StaticBody3D", true, false).filter(func(body: Node) -> bool: return not body.is_queued_for_deletion())


func test_one_cannot_walk_through_a_trunk() -> void:
	# From where it is not solid yet, faster than a player is, and right at its middle.
	_player.sprint_speed = 20.0
	var came := await _run_north(Vector3(0, 0.1, 30), 150)
	assert_between(came.z - AHEAD.z, BODY + 0.2, BODY + 1.5, "up to the trunk")
	assert_lt(came.y, 0.3, "and not onto it")
	_player.sprint_speed = 6.0
	came = await _run_north(Vector3(2.2, 0.1, 0), 120)
	assert_lt(came.z, AHEAD.z - 1.0, "but right past it")


func test_one_does_not_get_stuck_between_trunks() -> void:
	var came := await _run_north((PAIR[0] + PAIR[1]) / 2.0 + Vector3(0, 0.1, 5), 120)
	assert_lt(came.z, PAIR[0].z - 1.5, "through between two that stand as near each other as they may")
	came = await _run_north((NARROW[0] + NARROW[1]) / 2.0 + Vector3(0, 0.1, 5), 120)
	assert_gt(came.z, NARROW[0].z, "not through a gap that is too narrow")
	assert_lt(came.y, 0.3)
	var back := await _run_north(came, 60, PI)
	assert_gt(back.z, came.z + 2.0, "and back out of it")


func test_one_gets_through_the_brambles() -> void:
	for pair: Array[Vector3] in [BRIARS, LARGE_BRIARS]:
		# Off its middle, as one would come: one slides along it.
		for aside: float in [-0.3, 0.0, 0.3]:
			var came := await _run_north((pair[0] + pair[1]) / 2.0 + Vector3(aside, 0.1, 5), 150)
			assert_lt(came.z, pair[0].z - 1.5, "through between %s, %.1f aside" % [pair, aside])
			assert_lt(came.y, 0.3, "and not over them")
	var against := await _run_north(BRIARS[0] + Vector3(0, 0.1, 5), 90)
	assert_gt(against.z, BRIARS[0].z + 0.5, "but not right through one")


func test_only_the_trunks_round_about_are_solid() -> void:
	_player.set_physics_process(false)
	_player.global_position = Vector3(0, 0, 500)
	await wait_physics_frames(3)
	assert_eq(_solid().size(), 0)
	_player.global_position = AHEAD + Vector3(0, 0, 4)
	await wait_physics_frames(1)
	assert_gte(_solid().size(), 1, "one that is near is there at once")
	await wait_physics_frames(20)
	assert_eq(_solid().size(), 5, "and the others soon")
	_field.solidify_near(FAR_OFF)
	assert_eq(_solid().size(), 1, "where one is put down it is all there")
	_field.solidify_near(HOLLOW)
	var hollow: StaticBody3D = _solid().filter(func(body: StaticBody3D) -> bool: return body.position.is_equal_approx(HOLLOW))[0]
	assert_is(hollow.shape_owner_get_shape(hollow.get_shape_owners()[0], 0), ConcavePolygonShape3D, "one can go into this one")


func test_it_knows_which_trees_are_near() -> void:
	assert_eq(_field.count(), 11)
	assert_eq(_field.ground, "small")
	var found := _field.near(AHEAD, 3.0)
	assert_eq(found.size(), 1)
	assert_eq(_field.kind_of(found[0]), "oak_tall")
	assert_eq(_field.transform_of(found[0]).origin, AHEAD)
	assert_eq(_field.near(AHEAD, 25.0).size(), 5, "over the edges of the squares of the file")
	assert_eq(_field.near(AHEAD, 25.0, "hazel").size(), 2)
	assert_eq(_field.near(AHEAD, 25.0, "beech").size(), 0)


func test_the_settings_set_how_far_away_they_have_their_detail() -> void:
	var settings := get_node(^"/root/GameSettings")
	var last := Vector4.ZERO
	for choice: String in SettingsCatalog.PRESETS:
		settings.set_values(SettingsCatalog.PRESETS[choice])
		var level: String = SettingsCatalog.PRESETS[choice].lod
		assert_eq(_field.quality, level)
		var ends: Vector4 = TreeField.QUALITY[level].ends
		assert_true(ends.x > last.x and ends.y > last.y and ends.z > last.z and ends.w > last.w, "farther with %s than with the one before" % choice)
		assert_true(ends.x < ends.y and ends.y < ends.z)
		last = ends
	settings.set_values({"lod": "low"})
	var later := TreeField.open(WORLD)
	add_child_autofree(later)
	assert_eq(later.quality, "low", "also of one that comes later")


func test_without_whole_built_trees_there_are_none() -> void:
	assert_null(TreeField.open("user://test_tree_field_none"))
	var broken := "user://test_tree_field_broken"
	SmallForest.write(broken, {"hazel": PAIR})
	assert_not_null(autofree(TreeField.open(broken)))
	var file := FileAccess.open(broken.path_join("trees/trees.bin"), FileAccess.READ_WRITE)
	file.resize(file.get_length() - 4)
	file.close()
	assert_null(TreeField.open(broken), "a file that is not whole")


## A lamp tree (#458) lights the road from its knot, once it is dark; all of them have their shine, near and far, but not a dead one.
func test_lamp_trees_are_lit_at_dusk() -> void:
	var world := "user://test_tree_field_lamps"
	var near: Array[Vector3] = [Vector3(3, 0, -10), Vector3(-3, 0, -40), Vector3(3, 0, -70)]
	SmallForest.write(world, {"lamptree": near + [Vector3(0, 0, -900)] as Array[Vector3], "lamptree_dead": [Vector3(3, 0, 5)]})
	var field := TreeField.open(world)
	add_child_autofree(field)
	var camera := Camera3D.new()
	add_child_autofree(camera)
	field.begin(camera, null, null)
	assert_eq(field.lamps.multimesh.instance_count, 4, "a shine for each that gives light, also far off")
	var day := SunCycle.shown_twilight
	SunCycle.shown_twilight = 0.0
	field.embers._process(0.1)
	var lights := field.embers.lit()
	assert_eq(lights.size(), 3, "the near ones have a real light, and the dead one has none")
	for i in 3:
		assert_between(lights[i].position.y, 3.0, 5.5, "at its knot")
		assert_almost_eq(Vector2(lights[i].position.x, lights[i].position.z), Vector2(near[i].x, near[i].z), Vector2.ONE * 0.5)
	assert_gt(lights[0].light_energy, 0.9 * EmberLights.OF_LAMPS.y)
	assert_lt(lights[2].light_energy, lights[0].light_energy, "one farther off comes over the last metres")
	field.quality = "low"
	field.embers._process(1.0)
	assert_eq(field.embers.lit().size(), EmberLights.LIGHTS.low, "fewer on the lowest setting")
	SunCycle.shown_twilight = 1.0
	field.embers._process(1.0)
	assert_eq(field.embers.lit()[0].light_energy, 0.0, "and none by day")
	SunCycle.shown_twilight = day
	# Not all in the same moment, and each only once.
	var half := range(20).map(func(i: int) -> float: return LampGlow.lit(Vector3(i * 9.0, 0, 0), 0.8))
	assert_true(half.min() < 0.2 and half.max() > 0.8, "at dusk some are lit and some are not yet: %s" % [half])


## They stand right beside the roads: one runs into a trunk, but not through it, and past it when one doesn't run straight at it.
func test_one_does_not_get_stuck_at_a_lamp_tree() -> void:
	var world := "user://test_tree_field_lamps_walk"
	var shapes := ["lamptree", "lamptree_tall", "lamptree_leaning", "lamptree_wild", "lamptree_dead"]
	var trees := {}
	for i in shapes.size():
		trees[shapes[i]] = [Vector3(200.0 + 12.0 * i, 0, -8)]
	SmallForest.write(world, trees)
	var field := TreeField.open(world)
	add_child_autofree(field)
	field.begin(_player.get_node(^"%Camera3D"), null, _player)
	for shape: String in shapes:
		var foot: Vector3 = trees[shape][0]
		await _run_north(foot + Vector3(0, 0, 3.0), 30)
		assert_gt(Vector2(_player.global_position.x - foot.x, _player.global_position.z - foot.z).length(), BODY, "%s is solid" % shape)
		var ends := await _run_north(foot + Vector3(0.25, 0, 3.0), 65)
		assert_lt(ends.z, foot.z - 1.0, "%s: one slides past it" % shape)


## Worked out on the GPU, so only with a display.
func test_near_ones_are_drawn_whole_and_far_ones_as_pictures() -> void:
	if RenderingServer.get_rendering_device() == null:
		pass_test("headless: trees are listed only with a display")
		return
	var camera := Camera3D.new()
	add_child_autofree(camera)
	camera.look_at_from_position(AHEAD + Vector3(0, 2, 12), AHEAD + Vector3(0, 2, 0))
	_field.set_camera(camera)
	# One right ahead, and the one far off; the others stand beside or behind.
	camera.fov = 20.0
	await wait_process_frames(3)
	var drawn := _field.drawn()
	assert_eq([drawn[0], drawn[1], drawn[2], drawn[4]], [1, 0, 0, 1], "%s" % drawn)
	# Away from it, or its crown would reach over the camera.
	camera.position.z += 25.0
	camera.rotate_y(PI)
	await wait_process_frames(3)
	drawn = _field.drawn()
	assert_eq([drawn[0], drawn[1], drawn[2], drawn[4]], [0, 0, 0, 0], "none behind the camera")
	_field.hide()
	await wait_process_frames(2)
	_field.show()
	camera.position.z -= 25.0
	camera.rotate_y(PI)
	await wait_process_frames(3)
	assert_eq(_field.drawn()[0], 1, "and there again")


## Bushes and saplings (#409).
func test_one_walks_through_a_sapling_but_not_through_a_bush() -> void:
	var world := "user://test_tree_field_bushes"
	SmallForest.write(world, {"bramble_large": [Vector3(60, 0, -8)], "beech_sapling": [Vector3(70, 0, -8)]})
	var field := TreeField.open(world)
	add_child_autofree(field)
	field.begin(_player.get_node(^"%Camera3D"), null, _player)
	var came := await _run_north(Vector3(60, 0.1, 0), 120)
	assert_gt(came.z, -7.0, "up to the bramble")
	assert_lt(came.y, 0.3, "and not onto it")
	came = await _run_north(Vector3(70, 0.1, 0), 120)
	assert_lt(came.z, -9.0, "right through the sapling")


func test_a_tree_with_ivy_has_the_pictures_of_the_tree() -> void:
	assert_eq(TreeField.pictured("oak_tall"), "oak_tall")
	assert_eq(TreeField.pictured("oak_tall_ivy"), "oak_tall")


## An emberroot (#410) glows from afar too, and a tree with ordinary bark does not.
func test_only_bark_that_glows_gives_light() -> void:
	var glow := ShaderMaterial.new()
	glow.shader = preload("res://scenes/world/glowing_bark.gdshader")
	glow.set_shader_parameter(&"glow_color", Color(1.0, 0.5, 0.0))
	glow.set_shader_parameter(&"glow_deep", Color(1.0, 0.7, 0.0))
	glow.set_shader_parameter(&"glow_strength", 1.0)
	glow.set_shader_parameter(&"glow_sinks", 0.5)
	var box := BoxMesh.new()
	box.material = glow
	var light := TreeField.glow_of(box)
	assert_gt(light.x, light.y, "in its colour")
	assert_gt(light.y, 0.0)
	assert_eq(light.z, 0.0)
	box.material = StandardMaterial3D.new()
	assert_eq(TreeField.glow_of(box), Vector3.ZERO)


func test_the_nearest_emberroots_light_their_foot() -> void:
	var world := "user://test_tree_field_embers"
	SmallForest.write(world, {"emberroot": [Vector3(0, 0, -10), Vector3(20, 0, 0), Vector3(-15, 0, 0), Vector3(0, 0, 30), Vector3(0, 0, 40), Vector3(-25, 0, 0), Vector3(0, 0, 35), Vector3(0, 0, 300)],
			"palewood_low": [Vector3(5, 0, 5)]})
	var field := TreeField.open(world)
	add_child_autofree(field)
	var camera := Camera3D.new()
	add_child_autofree(camera)
	field.begin(camera, null, null)
	field.embers._process(0.1)
	var feet := field.embers.lit().map(func(light: OmniLight3D) -> Vector2: return Vector2(light.position.x, light.position.z))
	assert_eq(feet, [Vector2(0, -10), Vector2(-15, 0), Vector2(20, 0), Vector2(-25, 0), Vector2(0, 30), Vector2(0, 35)], "the six nearest first, and not the palewood")
	var light: OmniLight3D = field.embers.lit()[0]
	assert_gt(light.light_energy, 0.5)
	assert_gt(light.light_color.r, 1.4 * light.light_color.b, "a warm light")
	assert_lt(field.embers.lit()[5].light_energy, 0.6 * EmberLights.STRENGTH, "the last one is dim, so that one doesn't see it go to another tree")
	field.quality = "low"
	field.embers._process(1.0)
	assert_eq(field.embers.lit().size(), EmberLights.LIGHTS.low, "fewer on the lowest setting")
	camera.position = Vector3(0, 0, 1000)
	field.embers._process(1.0)
	assert_eq(field.embers.lit().size(), 0, "and none where there are none")


## Worked out on the GPU, so only with a display.
func test_what_is_low_is_gone_far_away_and_a_hazel_is_not() -> void:
	if RenderingServer.get_rendering_device() == null:
		pass_test("headless: trees are listed only with a display")
		return
	var world := "user://test_tree_field_low"
	SmallForest.write(world, {"beech_sapling": [Vector3(400, 0, -10), Vector3(400, 0, -60), Vector3(400, 0, -250)], "hazel_young": [Vector3(400, 0, -251)]})
	var field := TreeField.open(world)
	add_child_autofree(field)
	var camera := Camera3D.new()
	add_child_autofree(camera)
	camera.look_at_from_position(Vector3(400, 1.5, 0), Vector3(400, 1.5, -10))
	field.begin(camera, null, null)
	await wait_process_frames(3)
	var drawn := field.drawn()
	assert_eq(drawn[0], 1, "near by whole: %s" % drawn)
	assert_eq(drawn[4], 2, "farther away the picture of the second and the hazel, but not of the last sapling")
