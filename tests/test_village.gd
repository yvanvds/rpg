extends GutTest
## Tests of the village map, scenes/world/village.tscn, loaded once with
## physics running: place markers match the world data, every place can be
## reached from every other on the navigation mesh, NPC spawns sit by their
## first scheduled place, the player spawns on the ground and stays there, and
## the crafting bench opens the crafting panel.

const SCENE := preload("res://scenes/world/village.tscn")
## How far, in metres, an NPC spawn may be from its first scheduled place.
const SPAWN_REACH := 6.0
## How long the navigation mesh may take to bake, in seconds.
const BAKE_TIMEOUT := 30.0

var _village: Village


func before_all() -> void:
	_village = SCENE.instantiate()
	_village.get_node("%Player").capture_mouse = false
	add_child(_village)
	if not _village.is_navigation_ready():
		await wait_for_signal(_village.navigation_ready, BAKE_TIMEOUT, "navigation mesh baked")
	await wait_physics_frames(2)


func after_all() -> void:
	_village.free()


func _world_data() -> Node:
	return get_tree().root.get_node("WorldData")


## Place ids in data/places/*.json, read independently of WorldData.
func _place_ids_in_data() -> PackedStringArray:
	var ids := PackedStringArray()
	for file in DirAccess.get_files_at("res://data/places"):
		if file.get_extension() != "json":
			continue
		var village: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/places/" + file))
		for place in village.places:
			ids.append(place.id)
	return ids


func test_the_main_menu_starts_the_village() -> void:
	assert_eq(ProjectSettings.get_setting("application/run/main_scene"), "res://scenes/ui/main_menu.tscn")
	assert_eq(MainMenu.GAME_SCENE, SCENE.resource_path)


func test_village_uses_the_shared_environment() -> void:
	var env: Node = _village.get_node("WorldEnvironment")
	assert_eq(env.scene_file_path, "res://scenes/env/world_environment.tscn")


func test_every_place_id_has_exactly_one_marker() -> void:
	var data_ids := _place_ids_in_data()
	assert_gt(data_ids.size(), 0, "the data has places")
	var marker_ids := _village.place_ids()
	for id in data_ids:
		assert_eq(marker_ids.count(id), 1, "one marker for place \"%s\"" % id)


func test_every_marker_names_a_place_in_the_data() -> void:
	var data_ids := _place_ids_in_data()
	for id in _village.place_ids():
		assert_has(data_ids, id, "marker \"%s\" is a place in data/places/" % id)
	assert_eq(_village.place_ids().size(), data_ids.size(), "no other markers")


func test_place_position_lookup() -> void:
	var smithy := _village.get_place("smithy")
	assert_not_null(smithy)
	assert_eq(_village.get_place_position("smithy"), smithy.global_position)
	assert_eq(_village.get_place_position("no_such_place"), Vector3.INF)
	assert_push_error("no place marker")


func test_place_markers_stand_on_the_ground() -> void:
	var terrain: Terrain = _village.get_node("Mossbrook/Terrain")
	for place in Place.all(_village):
		var at := place.global_position
		assert_almost_eq(at.y, terrain.get_height(at.x, at.z), 0.01, "%s is on the ground" % place.place_id)


func test_markers_are_at_their_places() -> void:
	# A sample of markers that must be by a particular building or prop.
	var expected := {
		"tavern": "Mossbrook/Buildings/Tavern",
		"smithy": "Mossbrook/Buildings/Smithy",
		"workshop": "Mossbrook/Buildings/Workshop",
		"well": "Mossbrook/Props/Well",
		"crafting_bench": "Mossbrook/Props/CraftingBench",
		"herb_garden": "Mossbrook/Ground/HerbGarden",
		"forest_edge": "Mossbrook/Ground/ForestClearing",
		"square": "Mossbrook/Ground/Square",
	}
	for id in expected:
		var thing: Node3D = _village.get_node(expected[id])
		var offset := _village.get_place_position(id) - thing.global_position
		offset.y = 0.0
		assert_lt(offset.length(), 8.0, "the %s marker is by %s" % [id, thing.name])


func test_every_pair_of_places_is_connected_on_the_navigation_mesh() -> void:
	var map := _village.get_navigation_map()
	var ids := _village.place_ids()
	assert_gt(NavigationServer3D.map_get_iteration_id(map), 0, "the map has synced")
	for id in ids:
		var at := _village.get_place_position(id)
		var on_mesh := NavigationServer3D.map_get_closest_point(map, at)
		assert_lt(on_mesh.distance_to(at), 0.75, "%s is on the navigation mesh" % id)
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var from := _village.get_place_position(ids[i])
			var to := _village.get_place_position(ids[j])
			var path := NavigationServer3D.map_get_path(map, from, to, true)
			assert_gt(path.size(), 1, "a path from %s to %s" % [ids[i], ids[j]])
			if path.size() > 1:
				assert_lt(path[path.size() - 1].distance_to(to), 0.75,
						"the path from %s reaches %s" % [ids[i], ids[j]])


## Model files that make up each node under Mossbrook/Props: the node's own
## scene, and the scene of its "Model" child for prop wrapper scenes.
func _prop_models() -> Dictionary:
	var models := {}
	for prop: Node in _village.get_node("Mossbrook/Props").get_children():
		var model := prop.get_node_or_null("Model")
		models[prop] = model.scene_file_path if model else prop.scene_file_path
	return models


func test_the_workshop_has_steampunk_accents() -> void:
	var workshop := _village.get_place_position("workshop")
	var terrain: Terrain = _village.get_node("Mossbrook/Terrain")
	var gears := 0
	var pipes := 0
	var boilers := 0
	var models := _prop_models()
	for prop: Node3D in models:
		var file: String = models[prop].get_file()
		if not models[prop].begins_with("res://assets/mossbrook_props/") or file.begins_with("bush"):
			continue
		var offset := prop.global_position - workshop
		offset.y = 0.0
		assert_lt(offset.length(), 18.0, "%s is by the workshop" % prop.name)
		assert_almost_eq(prop.global_position.y, terrain.get_height(prop.global_position.x, prop.global_position.z),
				0.01, "%s is on the ground" % prop.name)
		if file.begins_with("gear"):
			gears += 1
		elif file.begins_with("pipe"):
			pipes += 1
		elif file.begins_with("boiler"):
			boilers += 1
	assert_gte(gears, 2, "gears by the workshop")
	assert_gte(pipes, 2, "pipe pieces by the workshop")
	assert_eq(boilers, 1, "a boiler by the workshop")


func test_bushes_grow_in_the_village_off_the_paths() -> void:
	var terrain: Terrain = _village.get_node("Mossbrook/Terrain")
	var bushes: Scatter = _village.get_node("Mossbrook/Nature/Bushes")
	for model in bushes.models:
		assert_string_starts_with(model.resource_path, "res://assets/mossbrook_props/bush")
	assert_gt(bushes.transforms.size(), 100, "bushes were scattered")
	for t in bushes.transforms:
		assert_true(terrain.is_clear(t.origin.x, t.origin.z, 0.0, true), "the bush at %s is off paths and pads" % t.origin)
	var by_workshop := 0
	var models := _prop_models()
	for prop: Node3D in models:
		if models[prop].begins_with("res://assets/mossbrook_props/bush"):
			by_workshop += 1
	assert_gte(by_workshop, 2, "hand-placed bushes")


func test_every_npc_has_one_spawn_by_its_first_place() -> void:
	assert_gt(_world_data().npcs.size(), 0, "the data has NPCs")
	var spawns := NpcSpawn.all(_village)
	for id in _world_data().npcs:
		var mine := spawns.filter(func(s: NpcSpawn) -> bool: return s.npc_id == id)
		assert_eq(mine.size(), 1, "one spawn for %s" % id)
		if mine.size() != 1:
			continue
		var first_place: String = _world_data().npcs[id].schedule[_world_data().TIMES_OF_DAY[0]]
		var distance: float = mine[0].global_position.distance_to(_village.get_place_position(first_place))
		assert_lt(distance, SPAWN_REACH, "%s spawns by %s" % [id, first_place])
		assert_eq(_village.get_npc_spawn(id), mine[0])
	assert_eq(spawns.size(), _world_data().npcs.size(), "no spawns for unknown NPCs")


func test_player_spawns_on_the_ground_at_the_entrance_and_stays_there() -> void:
	var player: Player = _village.get_node("%Player")
	_village.spawn_player()
	await wait_physics_frames(120)
	var spawn: Vector3 = _village.get_node("%PlayerSpawn").global_position
	var terrain: Terrain = _village.get_node("Mossbrook/Terrain")
	assert_true(player.is_on_floor(), "standing on the ground")
	assert_almost_eq(player.global_position.y, terrain.get_height(spawn.x, spawn.z), 0.1, "not sunk in or floating")
	assert_lt(player.global_position.distance_to(spawn), 0.2, "still at the spawn")
	assert_gt(player.get_facing().dot(Vector3.FORWARD), 0.99, "facing north, into the village")


func test_the_crafting_bench_opens_the_crafting_panel() -> void:
	var bench: CraftingBench = _village.get_node("Mossbrook/Props/CraftingBench/Interactable")
	var marker := _village.get_place_position("crafting_bench")
	var offset := bench.global_position - marker
	offset.y = 0.0
	assert_lt(offset.length(), 1.5, "the bench is at the crafting_bench place")
	assert_eq([bench.get_prompt_verb(), bench.get_prompt_name()], ["Use", "Crafting bench"])
	var player: Player = _village.get_node("%Player")
	bench.interact(player)
	assert_true(_village.crafting_panel.is_open(), "the crafting panel opens")
	_village.crafting_panel.close()
	assert_true(player.controls_enabled)


func test_the_walkable_area_is_closed() -> void:
	# Bake the area again over the whole map, not just the walkable area, and
	# follow the navigation mesh out from the player spawn: everything it
	# reaches must be inside the walkable area, or in the south pass up to the
	# rockslide.
	var area: NavigationRegion3D = _village.get_node("Mossbrook")
	var terrain: Terrain = _village.get_node("Mossbrook/Terrain")
	var mesh: NavigationMesh = area.navigation_mesh.duplicate()
	var half := terrain.size * 0.5
	mesh.filter_baking_aabb = AABB(Vector3(-half.x, -10, -half.y), Vector3(terrain.size.x, 60, terrain.size.y))
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(mesh, source, area)
	NavigationServer3D.bake_from_source_geometry_data(mesh, source)
	var vertices := mesh.get_vertices()
	assert_gt(vertices.size(), 0, "baked")

	# Polygons that share a vertex are connected.
	var parent := range(vertices.size())
	var find := func(i: int) -> int:
		while parent[i] != i:
			parent[i] = parent[parent[i]]
			i = parent[i]
		return i
	for p in mesh.get_polygon_count():
		var polygon := mesh.get_polygon(p)
		for k in range(1, polygon.size()):
			parent[find.call(polygon[k])] = find.call(polygon[0])

	var spawn: Vector3 = _village.get_node("%PlayerSpawn").global_position
	var nearest := 0
	for i in vertices.size():
		if vertices[i].distance_to(spawn) < vertices[nearest].distance_to(spawn):
			nearest = i
	var reachable: int = find.call(nearest)
	var outside := PackedStringArray()
	var count := 0
	for i in vertices.size():
		if find.call(i) != reachable:
			continue
		count += 1
		var at := vertices[i]
		var in_pass := absf(at.x) < 10.0 and at.z < 180.0
		if terrain.playable_distance(at.x, at.z) > 1.5 and not in_pass:
			outside.append("(%.0f, %.0f)" % [at.x, at.z])
	assert_gt(count, 1000, "the walkable area is one connected mesh")
	assert_eq(outside, PackedStringArray(), "nothing outside the walkable area is reachable")
