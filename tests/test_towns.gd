extends "res://tests/towns_test.gd"
## The houses that stand in the world (#493; docs/design/world-building.md, "The towns"; docs/design/houses.md, "In the world"): [Towns] and [TownHouse], in the game on a small world.
##
## - A game saved upstairs goes on upstairs, and one saved in the kitchen in the kitchen.
## - Who asks for the ground knows each floor, also those over each other, and the stair.
## - No rain falls and no grass grows in it; outside they do.
## - Without a town the world is as it was.


func _build() -> void:
	super()
	_build_world("without")


func test_a_game_saved_upstairs_goes_on_upstairs() -> void:
	for room: String in ["landing", "kitchen"]:
		_restart()
		await _start("with", "hobday." + room)
		var player := _continent.player
		assert_eq(_in_room(), room)
		assert_true(player.is_on_floor())
		var place := player.global_position
		await _close_and_go_on()
		player = _continent.player
		assert_almost_eq(player.global_position, place, Vector3.ONE * 0.03, "at the same place in the " + room)
		await wait_seconds(0.5)
		assert_eq(_in_room(), room, "and there one stays")
		assert_true(player.is_on_floor())
		assert_eq(_continent.falls, 0)


func test_who_asks_for_the_ground_knows_the_floors() -> void:
	await _start("with", "hobday")
	var house := _house()
	var terrain := _continent.terrain
	assert_eq(_in_room(), "", "one arrives before its door")
	var on_ground := _continent.player.global_position
	assert_almost_eq(GroundHeight.floor_under(terrain, on_ground), GroundHeight.at(terrain, on_ground), 0.001, "where the ground is the ground")
	assert_false(GroundHeight.is_under(terrain, on_ground + Vector3.UP * 0.1))
	for room: Dictionary in house.kind.facts.rooms:
		var on := house.stand_in(room.id)
		assert_almost_eq(on.y, _level + float(room.floor), 0.001)
		assert_almost_eq(GroundHeight.floor_under(terrain, on + Vector3.UP * 0.1), on.y, 0.001, "in " + room.name)
		assert_almost_eq(GroundHeight.floor_under(terrain, on + Vector3.UP * 1.8), on.y, 0.001, "and in a jump there")
		assert_true(GroundHeight.is_under(terrain, on + Vector3.UP * 0.1))
	var landing := house.stand_in("landing")
	var under := Vector3(landing.x, house.stand_in("kitchen").y + 0.05, landing.z)
	assert_almost_eq(GroundHeight.floor_under(terrain, under), house.stand_in("kitchen").y, 0.001, "under the landing is the kitchen")
	var stair: Dictionary = house.kind.facts.stairs[0]
	var halfway := house.transform * ((Vector3(stair.foot[0], stair.foot[1], stair.foot[2]) + Vector3(stair.top[0], stair.top[1], stair.top[2])) / 2.0)
	assert_almost_eq(GroundHeight.floor_under(terrain, halfway + Vector3.UP * 0.05), halfway.y, 0.05, "and halfway up the stair that is the floor")
	assert_almost_eq(GroundHeight.floor_under(terrain, landing + Vector3.UP * 40.0), GroundHeight.at(terrain, landing), 0.001, "but who flies over the house is over the ground")
	assert_eq(house.stand_in("dungeon"), Vector3.INF)
	assert_has(_continent.place_ids(), "hobday", "and it is a place in the list")
	assert_false(_continent.towns.has_node(^"BesideCellars"), "it has no cellar, so the ground is whole")
	assert_true(is_finite(terrain.data.get_surface_height(house.position)), "under it too")


func test_no_rain_falls_in_it() -> void:
	await _start("with", "hobday.landing")
	var house := _house()
	var weather := _continent.weather
	weather.set_process(false)
	weather.now = Weather.FAIR.merged({"rain": 1.0}, true)
	var sky := _continent.falling.open_sky
	for step in 60:
		sky.look(_continent.get_world_3d().direct_space_state, _continent.player.global_position)
	for room: Dictionary in house.kind.facts.rooms:
		var on := house.stand_in(room.id)
		assert_gt(sky.top_at(on), on.y + 2.0, "it falls on the roof over " + room.name)
		assert_false(weather.is_open(on + Vector3.UP * 0.2), "and nothing lies down in " + room.name)
		assert_eq(weather.rain_on(on), 0.0)
	var before := house.before_door(9.0)[0]
	var outside := GroundHeight.on_ground(_continent.terrain, Vector3(before.x, 0.0, before.y))
	assert_almost_eq(sky.top_at(outside), outside.y, 0.1, "before the house it falls on the ground")
	assert_eq(weather.rain_on(outside + Vector3.UP * 0.2), 1.0)


## The shaders mix what the map says at the four vertices round a place.
func _grass_at(map: GrassMap, values: Variant, at: Vector3, which: int) -> float:
	var on := Vector2(at.x, at.z) / SPACING
	var corner := Vector2i(on.floor())
	var part := on - Vector2(corner)
	var rows: Array = range(2).map(func(z: int) -> float: return lerpf(values[GrassMap.texel(corner + Vector2i(0, z)) + which], values[GrassMap.texel(corner + Vector2i(1, z)) + which], part.x))
	return lerpf(rows[0], rows[1], part.y)


func test_no_grass_grows_in_it() -> void:
	await _start("with", "hobday")
	var house := _house()
	var maps: Array[GrassMap] = []
	for towns: Towns in [null, _continent.towns]:
		var map := GrassMap.new(_continent.terrain, null)
		map.towns = towns
		map.move_to(house.position)
		map.work()
		maps.append(map)
	var inside := 0
	var wrong := []
	var beside := 0
	var grows := 0
	for x in range(-9, 15):
		for z in range(-11, 9):
			var at := house.transform * Vector3(x, 0.0, z)
			var away := house.away_from(at.x, at.z, 8.0)
			var much := _grass_at(maps[1], maps[1].land, at, 3)
			var strewn := _grass_at(maps[1], maps[1].gathers, at, 0) / 255.0
			var plants := _grass_at(maps[1], maps[1].gathers, at, 2) / 255.0
			if away < -0.3:
				inside += 1
				if much > 0.0 or strewn > 0.55 or plants > 0.55:
					wrong.append([x, z, much, strewn, plants])
			elif away > 1.5 and away < 4.0:
				beside += 1
				grows += int(much > 0.4 and strewn > 0.55)
	assert_gt(inside, 100)
	assert_eq(wrong, [], "nothing grows or lies in it")
	assert_gt(_grass_at(maps[0], maps[0].land, house.position, 3), 0.9, "there is grass without it")
	assert_gt(grows, 0.85 * beside, "and right beside its walls")


func test_its_walls_go_down_to_the_ground() -> void:
	await _start("with", "hobday")
	var house := _house()
	var foot := house.get_node(^"Foot")
	var stones := (foot.get_node(^"Stones") as MeshInstance3D).mesh.get_aabb()
	# The ground falls away to the west, which is behind this house.
	var lowest := INF
	for line in house._outline:
		for at in line:
			lowest = minf(lowest, _ground((house.transform * Vector3(at.x, 0, at.y)).x) - _level)
	assert_lt(lowest, -0.5)
	assert_lt(stones.position.y, lowest, "stones go on into the ground where that is lowest")
	assert_gt(foot.get_children().filter(func(node: Node) -> bool: return node is StaticBody3D).size(), 0, "and there are steps to a door")


func test_without_a_town_the_world_is_as_it_was() -> void:
	await _start("without")
	assert_null(_continent.towns)
	assert_null(Towns.of(_continent.terrain))
	var there := Vector3(AT.x, _ground(AT.x), AT.y)
	assert_almost_eq(GroundHeight.floor_under(_continent.terrain, there), _ground(AT.x), 0.02)
	assert_false(GroundHeight.is_under(_continent.terrain, there))
	assert_does_not_have(_continent.place_ids(), "hobday")
