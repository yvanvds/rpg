extends GutTest
## What a lamp or a fire has in its shadows of all that is drawn in lists for the whole world (ListShadows, #524; docs/design/world-building.md, "The shadows of lamps and fires").
##
## - Every light with shadows but the sun says whether it is out in the open: another one would have all that is near the camera (ListsNear, #527) drawn six times more.
## - One in a house or in a cave has none of the lists, and all else, such as furniture, walls and people.
## - One in the open has the kinds of which something is within its reach, also when it is carried along, goes out and comes on again.
##
## What is drawn for that is counted on the GPU: that test needs a display (xvfb-run, and not --headless).

const PLAYER := preload("res://scenes/player/player.tscn")
const WORLD := "user://test_list_shadows"
## A few kinds, each far from the others; the wide one is the only one of which the foot is out of reach of who stands beside its crown.
const OAK := Vector3(0, 0, -100)
const HAZEL := Vector3(100, 0, -100)
## Near who stands at the hazel, but not in a light there.
const ELDER := Vector3(100, 0, -122)
const BRAMBLE := Vector3(200, 0, -100)
const BOULDER := Vector3(0, 0, -108)
const BRANCH := Vector3(200, 0, -104)
const NOWHERE := Vector3(0, 1, 300)
## The layers that somebody's light goes by.
const LAYERS: Array[int] = [Lantern.RENDER_LAYER, House.OUTER_LAYER, Cave.RENDER_LAYER, WaterLevel.RENDER_LAYER, ListShadows.LAYER, ListShadows.NEAR_LAYER]
## Where a light can be made, and what the script or the scene of one with shadows has to say.
const SOURCES: Array[String] = ["res://scripts/", "res://scenes/"]
const SAYS: Array[String] = ["ListShadows.leave_out(", "ListShadows.have_near("]
## The scenes whose light is told so by the script that puts them there; and the sun, which has all shadows.
const TOLD: Array[String] = ["res://scenes/world/cave_lamp.tscn", "res://scenes/env/world_environment.tscn"]

var _field: TreeField


func before_all() -> void:
	SmallForest.write(WORLD, {"oak_tall": [OAK], "hazel": [HAZEL], "bramble": [BRAMBLE], "elder": [ELDER]}, "small", {
		"boulder_a": [Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.3), BOULDER)],
		"oak_branch": [Transform3D(Basis.IDENTITY, BRANCH)],
	})


func before_each() -> void:
	get_node(^"/root/GameSettings").reset()
	_field = TreeField.open(WORLD)
	add_child_autofree(_field)


func after_each() -> void:
	Input.action_release(&"move_forward")
	get_node(^"/root/GameSettings").reset()


func _light(at: Vector3, reach := 10.0) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.omni_range = reach
	light.shadow_enabled = true
	add_child_autofree(light)
	light.global_position = at
	return light


## What a light at [param at] has in its shadows, by the names of the kinds.
func _in_light(at: Vector3, reach := 10.0) -> Array[String]:
	var lights: Array[Vector4] = [Vector4(at.x, at.y, at.z, reach)]
	var found: Array[String] = []
	for kind in _field.kinds_in_light(lights):
		found.append(_field._kinds[kind])
	for kind in _field.fallen.kinds_in_light(lights):
		found.append(_field.fallen._kinds[kind])
	found.sort()
	return found


func test_no_two_use_a_layer_and_the_camera_sees_them_all() -> void:
	var all := 1
	for layer in LAYERS:
		assert_eq(all & layer, 0, "layer %d is free" % layer)
		all |= layer
	assert_eq(all & ~0xFFFFF, 0, "a camera sees twenty")


func test_each_light_with_shadows_says_where_it_is() -> void:
	var found := 0
	var folders: Array[String] = SOURCES.duplicate()
	while not folders.is_empty():
		var folder: String = folders.pop_back()
		for inner in DirAccess.get_directories_at(folder):
			folders.append(folder.path_join(inner))
		for file in DirAccess.get_files_at(folder):
			var path := folder.path_join(file)
			if file.get_extension() not in ["gd", "tscn"] or path in TOLD:
				continue
			var text := FileAccess.get_file_as_string(path)
			if "shadow_enabled = true" in text:
				found += 1
				assert_true(SAYS.any(func(says: String) -> bool: return says in text), "%s has a light with shadows, and has to say which of ListShadows it is" % path)
	assert_gt(found, 2, "it looks at the right files")


## The lamps of a cave are looked at in tests/test_caves.gd.
func test_in_a_house_they_have_all_but_the_lists() -> void:
	var fire := HearthFire.new()
	add_child_autofree(fire)
	var light: OmniLight3D = fire.get_node(^"Light")
	assert_true(light.shadow_enabled)
	assert_eq(light.shadow_caster_mask & (ListShadows.LAYER | ListShadows.NEAR_LAYER), 0, "no tree")
	assert_false(light.is_in_group(ListShadows.GROUP))
	for layer: int in [1, Lantern.RENDER_LAYER, House.OUTER_LAYER, House.RENDER_LAYER]:
		assert_ne(light.shadow_caster_mask & layer, 0, "but what is in there with it, on layer %d" % layer)
	assert_eq(light.light_cull_mask, 0xFFFFFFFF, "and it lights all that it did")


## To the renderer the walls of a plot are one thing, within reach of every fire in its house (#504).
func test_what_lies_round_a_house_is_in_no_shadow_of_its_fires() -> void:
	var plot := Plot.new()
	plot.plants = [{"plant": "leek", "places": PackedFloat32Array([1, 0, 2, 0, 1])}]
	var walls := MeshInstance3D.new()
	walls.mesh = BoxMesh.new()
	plot.add_child(walls)
	add_child_autofree(plot)
	var fire := HearthFire.new()
	add_child_autofree(fire)
	var lantern := Lantern.new()
	add_child_autofree(lantern)
	var all := plot.find_children("*", "GeometryInstance3D", true, false)
	assert_gt(all.size(), 1)
	for node: GeometryInstance3D in all:
		assert_eq(node.layers & (fire.get_node(^"Light") as Light3D).shadow_caster_mask, 0, "%s and a hearth" % node.name)
		assert_ne(node.layers & lantern.light.shadow_caster_mask, 0, "%s and who walks there with a lantern" % node.name)


func test_in_the_open_they_have_what_is_near() -> void:
	var lantern := Lantern.new()
	add_child_autofree(lantern)
	var fire := FireLight.new()
	fire._set_up()
	add_child_autofree(fire)
	for light: OmniLight3D in [lantern.light, fire]:
		assert_true(light.is_in_group(ListShadows.GROUP))
		assert_eq(light.shadow_caster_mask & ListShadows.LAYER, 0, "not all trees")
		assert_ne(light.shadow_caster_mask & ListShadows.NEAR_LAYER, 0, "those near by")
		assert_ne(light.shadow_caster_mask & 1, 0)
	assert_eq(lantern.light.shadow_caster_mask & Lantern.RENDER_LAYER, 0, "still none of who carries it")
	assert_ne(fire.shadow_caster_mask & Lantern.RENDER_LAYER, 0, "a fire has them of who stands there")


func test_it_knows_which_kinds_are_within_reach() -> void:
	_field.begin(null, null, null)
	assert_eq(_in_light(NOWHERE), [] as Array[String])
	assert_eq(_in_light(HAZEL + Vector3(3, 1, 0)), ["hazel"] as Array[String])
	assert_eq(_in_light(BRAMBLE + Vector3(0, 1, 2)), ["bramble", "oak_branch"] as Array[String])
	assert_eq(_in_light(OAK + Vector3(0, 1, 3)), ["boulder_a", "oak_tall"] as Array[String])
	# Out of reach of its trunk, but not of its crown.
	var crown := TreeField.width_of(_field._levels[_field._kinds.find("oak_tall")][0])
	assert_gt(crown, 3.0)
	assert_has(_in_light(OAK + Vector3(0, 1, 9.0 + crown)), "oak_tall")
	assert_does_not_have(_in_light(OAK + Vector3(0, 1, 11.0 + crown)), "oak_tall")
	# Over the edges of the squares of the file, and of more than one light.
	for turn in 8:
		assert_has(_in_light(HAZEL + 9.0 * Vector3.FORWARD.rotated(Vector3.UP, turn * TAU / 8.0)), "hazel")
	var both: Array[Vector4] = [Vector4(OAK.x, 1, OAK.z, 5), Vector4(HAZEL.x, 1, HAZEL.z, 5)]
	assert_eq(_field.kinds_in_light(both).size(), 2)


func test_it_looks_round_only_when_there_is_something_new() -> void:
	var shadows := ListShadows.new()
	assert_false(shadows.look(get_tree()), "there is no light")
	var light := _light(OAK)
	assert_false(shadows.look(get_tree()), "nor one that is out in the open")
	ListShadows.have_near(light)
	assert_true(shadows.look(get_tree()))
	assert_eq(shadows.lights.size(), 1)
	assert_gte(shadows.lights[0].w, light.omni_range + ListShadows.STEP, "as far as it can be before it looks again")
	assert_false(shadows.look(get_tree()))
	light.global_position.x += 0.4 * ListShadows.STEP
	assert_false(shadows.look(get_tree()), "a flame flickers")
	light.global_position.x += 0.8 * ListShadows.STEP
	assert_true(shadows.look(get_tree()), "and a lantern is carried along")
	light.omni_range *= 2.0
	assert_true(shadows.look(get_tree()))
	for property: StringName in [&"shadow_enabled", &"visible"]:
		light.set(property, false)
		assert_true(shadows.look(get_tree()), property)
		assert_eq(shadows.lights.size(), 0)
		light.set(property, true)
		assert_true(shadows.look(get_tree()))
		assert_eq(shadows.lights.size(), 1)
	shadows.forget()
	assert_true(shadows.look(get_tree()), "and anew for other lists")


# -- With a display ----------------------------------------------------------------

func _draw_calls() -> int:
	await wait_process_frames(6)
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)


func test_a_light_has_no_more_drawn_than_what_is_near() -> void:
	if RenderingServer.get_rendering_device() == null:
		pass_test("headless: trees are listed only with a display")
		return
	var camera := Camera3D.new()
	add_child_autofree(camera)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.rotation.x = -0.8
	add_child_autofree(sun)
	_field.begin(camera, sun, null)
	var light := _light(NOWHERE)
	light.shadow_enabled = false
	for at: Vector3 in [NOWHERE, HAZEL + Vector3(0, 1, 2)]:
		light.global_position = at
		camera.look_at_from_position(at + Vector3(0, 2, 8), at)
		light.remove_from_group(ListShadows.GROUP)
		light.shadow_enabled = false
		var without := await _draw_calls()
		light.shadow_enabled = true
		light.shadow_caster_mask = 0xFFFFFFFF
		var says_nothing := await _draw_calls() - without
		ListShadows.leave_out(light)
		assert_eq(await _draw_calls(), without, "one in a house has none")
		light.shadow_caster_mask = 0xFFFFFFFF
		ListShadows.have_near(light)
		var more := await _draw_calls() - without
		if at == NOWHERE:
			assert_eq(more, 0, "one in the open has none where nothing stands")
		else:
			# Its bark and its leaves, and the pictures.
			assert_between(more, 6, 6 * 3, "the hazel, and nothing else")
			assert_gte(says_nothing, more + 6, "one that does not say where it is has the elder too, six times")


func test_the_kinds_come_and_go_with_who_carries_a_lantern() -> void:
	if RenderingServer.get_rendering_device() == null:
		pass_test("headless: trees are listed only with a display")
		return
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	body.add_child(shape)
	add_child_autofree(body)
	var player: Player = PLAYER.instantiate()
	player.capture_mouse = false
	add_child_autofree(player)
	player.global_position = OAK + Vector3(4, 0.1, 40)
	player.inventory.add(Item.from_data(get_node(^"/root/WorldData"), "brass_lantern"), 1, false)
	player.equip("brass_lantern")
	_field.begin(player.get_node(^"%Camera3D"), null, player)
	var oak := _field._kinds.find("oak_tall")
	player.lantern_lit = true
	await wait_process_frames(5)
	assert_false(oak in _field._lists._in_light, "too far yet")
	player.camera_yaw = 0.0
	Input.action_press(&"move_forward")
	var reached: bool = await wait_until(func() -> bool: return oak in _field._lists._in_light, 15.0)
	Input.action_release(&"move_forward")
	assert_true(reached, "one comes to it")
	assert_gt(player.global_position.distance_to(OAK), Lantern.REACH, "before its trunk is in the light")
	_field.quality = "high"
	await wait_process_frames(3)
	assert_true(oak in _field._lists._in_light, "also in the lists of another setting")
	player.lantern_lit = false
	await wait_seconds(2.0 * Lantern.LIGHTS_IN)
	assert_false(oak in _field._lists._in_light, "and with the lantern out it is gone")
	player.lantern_lit = true
	await wait_process_frames(3)
	assert_true(oak in _field._lists._in_light)
