extends "res://tests/towns_test.gd"
## What there is of the houses in the world from where one is (#493; docs/design/houses.md, "In the world"), on the small world of towns_test.gd: the rooms and the outside come and go with the distance, there is
## always one whole house to see, a door looks the same near by as from afar, and a crowded town doesn't ask more of Godot than it has.


func _build() -> void:
	super()
	_build_world("crowded")
	_build_town("crowded", 36)


## [what is to be seen of its walls, whether its rooms are shown, whether they are there].
func _shows(house: TownHouse) -> Array:
	var walls := int(house._walls.visible) + int(house._outside != null and house._outside.visible)
	var leaves := house._outside != null and house._outside.visible and (house._outside.get_node(^"Leaves") as Node3D).visible
	var rooms := house.house != null and house.house.visible
	assert_true(not rooms or not leaves, "each door is there once")
	assert_eq((house._afar.get_node(^"Dark") as Node3D).visible, not rooms, "and it is dark behind the windows while there are no rooms")
	return [walls, rooms, house.is_solid()]


func test_it_is_there_as_far_as_one_sees_it() -> void:
	await _start("with")
	var house := _house()
	var player := _continent.player
	var changes := [0]
	_continent.towns.changed.connect(func() -> void: changes[0] += 1)
	assert_gt(house.away(player.global_position), TownHouse.OUTSIDE_THERE * TownHouse.STAYS)
	assert_eq(_shows(house), [1, false, false], "from afar only its walls")
	assert_null(house._outside)

	_continent.fly()
	var way := (Vector3(FAR.x, 0, FAR.y) - Vector3(AT.x, 0, AT.y)).normalized()
	player.global_position = house.position + way * 75.0 + Vector3.UP
	await wait_until(func() -> bool: return house._outside != null and house._outside.visible, TIMEOUT)
	assert_eq(_shows(house), [1, false, house.is_solid()], "nearer its outside")
	player.global_position = house.position + way * 62.0 + Vector3.UP
	await wait_until(house.is_solid, TIMEOUT)
	await wait_process_frames(2)
	assert_eq(_shows(house), [1, false, true], "then it is solid, before one sees its rooms")
	assert_eq(changes[0], 1, "and who looked at the sky there is told")
	player.global_position = house.position + way * 30.0 + Vector3.UP
	await wait_process_frames(3)
	assert_eq(_shows(house), [1, true, true])

	# Through an open door one sees the rooms from farther.
	var front: HouseDoor = house.house.doors().filter(func(door: HouseDoor) -> bool: return door.called == "Front door")[0]
	front.swing(true)
	player.global_position = house.position + way * 58.0 + Vector3.UP
	await wait_process_frames(3)
	assert_eq(_shows(house), [1, true, true])
	front.swing(false)
	await wait_process_frames(3)
	assert_eq(_shows(house), [1, false, true])
	player.global_position = Vector3(FAR.x, 40.0, FAR.y)
	await wait_until(func() -> bool: return house._outside == null and not house.is_solid(), TIMEOUT)
	assert_eq(_shows(house), [1, false, false], "and from afar only its walls again")
	assert_eq(changes[0], 2)

	# Who is put down in it has a floor to stand on at once.
	assert_true(_continent.go_to("hobday.chamber"))
	assert_true(house.is_solid())
	await wait_seconds(0.5)
	assert_eq(_in_room(), "chamber")
	assert_eq(_continent.falls, 0)
	# Under a roof the light is less, and outside as before.
	assert_lt(_continent.sun_cycle.fill_share, 1.0)
	assert_true(_continent.go_to("hobday"))
	await wait_seconds(0.6)
	assert_eq(_continent.sun_cycle.fill_share, 1.0)


## Goldthorpe's Hall made the game stop for 0.1 s on the road there (#505): the physics built the shapes of all its walls in the frame in which its rooms came.
func test_its_walls_are_built_before_its_rooms_are_there() -> void:
	await _start("with")
	var house := _house()
	var towns := _continent.towns
	towns.set_process(false)
	var made := func() -> bool:
		house.go_by(50.0)
		return house._made != null and house._making < 0
	await wait_until(made, TIMEOUT)
	assert_false(house.is_solid(), "the frame that builds its first walls doesn't have its rooms too")
	while not house._unbuilt.is_empty():
		assert_true(house.go_by(50.0), "and nothing else should come in it")
		assert_false(house.is_solid())
	house.go_by(50.0)
	assert_true(house.is_solid())
	assert_null(house._made)
	var body := house.house.find_children("*", "StaticBody3D", true, false)
	assert_gt(body.size(), 0)
	assert_true(body.all(func(one: StaticBody3D) -> bool: return one.collision_layer > 0), "and they are as solid as they were")

	# Who is put down in it while they are being built has the same one, and only that one.
	while house.go_by(200.0):
		pass
	assert_false(house.is_solid())
	await wait_process_frames(2)
	await wait_until(made, TIMEOUT)
	house.solidify()
	assert_true(house.is_solid())
	assert_null(house._made)
	assert_eq(house._unbuilt.size(), 0)
	assert_eq(house.find_children("*", "", false, false).filter(func(one: Node) -> bool: return one is House).size(), 1)
	assert_eq(house.kind._users[TownHouse.ROOMS], 1)


## The owner saw the doors turn brighter at once, where the real ones came for those that one sees from afar.
func test_a_door_looks_from_outside_as_it_did_from_afar() -> void:
	await _start("with", "hobday")
	var house := _house()
	assert_true(_shows(house)[1])
	var materials := func(mesh: Mesh) -> Array: return range(mesh.get_surface_count()).map(func(i: int) -> String: return mesh.surface_get_material(i).resource_path)
	var far_ones: MeshInstance3D = house._outside.get_node(^"Leaves")
	var doors := house.house.doors().filter(func(door: HouseDoor) -> bool: return "" in door.leads)
	assert_eq(doors.size(), 2)
	for door: HouseDoor in doors:
		var outer: MeshInstance3D = door.get_node(^"Leaf/Outer")
		for material: String in materials.call(outer.mesh):
			assert_has(materials.call(far_ones.mesh), material, "of the same stuff")
			assert_false(material.get_file() in ["inside_boards.tres", "inside_paint.tres"], "lit as the outside is")
		assert_eq(outer.get_instance_shader_parameter(&"paint"), far_ones.get_instance_shader_parameter(&"paint"), "and in the same colour")
		for surface in outer.mesh.get_surface_count():
			for color: Color in outer.mesh.surface_get_arrays(surface)[Mesh.ARRAY_COLOR]:
				if absf(color.r - 0.8) > 0.01 or color.g > 0.0:
					fail_test("it is as open to the sky as from afar")
					return
		for probe: ReflectionProbe in house.house.find_children("*", "ReflectionProbe", true, false):
			assert_eq(probe.reflection_mask & outer.layers, 0, "and no light of the rooms changes it")


## The rooms light who stands in them, and nothing that is outside.
func test_the_rooms_light_the_player() -> void:
	await _start("with", "hobday.kitchen")
	var probes := _house().house.find_children("*", "ReflectionProbe", true, false).filter(func(probe: ReflectionProbe) -> bool: return probe.reflection_mask != House.RENDER_LAYER)
	assert_eq(probes.size(), _house().house.rooms.size())
	var body := _continent.player.find_children("Body", "MeshInstance3D", true, false)[0] as MeshInstance3D
	for probe: ReflectionProbe in probes:
		assert_eq(probe.reflection_mask & body.layers, body.layers)
		assert_eq(probe.reflection_mask & (_house()._afar.get_node(^"Panes") as MeshInstance3D).layers, 0)


## Godot crashes when more than 64 probes light a frame (#493): it happened with 13 houses side by side.
func test_a_crowded_town_has_few_probes() -> void:
	await _start("crowded", "hobday_14.kitchen")
	var towns := _continent.towns
	assert_eq(towns.houses.size(), 36)
	# Also those that are hidden: one that was drawn keeps its place until it is out of the world.
	var count := func() -> int: return _continent.find_children("*", "ReflectionProbe", true, false).size()
	# With all their doors open, their rooms are seen from farthest.
	for one in towns.houses:
		one.solidify()
		for door: HouseDoor in one.house.doors():
			door.swing(true, true)
	var rooms := towns.houses[0].house.rooms.size()
	assert_lt(Towns.MOST_SHOWN + 2 * rooms + 10, 64, "what there can be stays well below what Godot has")
	for place: String in ["hobday_14.kitchen", "hobday_14.landing", "hobday_15", "hobday_35"]:
		assert_true(_continent.go_to(place))
		await wait_process_frames(3)
		var shown := towns.houses.filter(func(one: TownHouse) -> bool: return one.house != null and one.house.visible)
		assert_between(shown.size(), 2, Towns.MOST_SHOWN, place)
		assert_between(count.call(), shown.size(), Towns.MOST_SHOWN + rooms + 1, place)
		var lighting := towns.houses.filter(func(one: TownHouse) -> bool: return one.house != null and one.house.lights_who_is_in)
		assert_eq(lighting.size(), 1, "only the rooms of one light who is in them: " + place)
		var nearest := towns.find(place.get_slice(".", 0))
		if "." in place:
			assert_eq(lighting, [nearest], "those that one is in")
			assert_true(nearest.house.visible)
