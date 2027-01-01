extends GutTest
## scenes/debug/house_look.tscn (#492; docs/design/houses.md, "To walk through one"): it stands the player before a house, or in a room of it, goes on to the next hour and body, shows where the
## furniture has its place and what the porch looks at, and says what it doesn't know. The walk through the house itself is a game test, tests/test_house.gd.

const LOOK := "res://scenes/debug/house_look.tscn"

var _clock: Node
var _saved := {}


func before_each() -> void:
	_clock = get_node(^"/root/GameClock")
	_saved = {"hour": _clock.hour, "paused": _clock.paused}


func after_each() -> void:
	_clock.hour = _saved.hour
	_clock.paused = _saved.paused


## Most of this is about the houses, and quicker without their plots.
func _open(arguments: String, with_plot := false) -> Node3D:
	var look: Node3D = load(LOOK).instantiate()
	look.arguments = (arguments if with_plot or "--plot" in arguments else arguments + " --plot none").split(" ", false)
	look.get_node(^"Player").capture_mouse = false
	add_child_autofree(look)
	return look


func _press(look: Node3D, code: Key) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.pressed = true
	look._unhandled_key_input(key)


func test_one_begins_before_the_front_door_or_in_a_room() -> void:
	var look := _open("")
	assert_eq(look.problem, "")
	assert_eq(_clock.hour, 15.0)
	var player: Player = look.get_node(^"Player")
	assert_eq(look.house.room_at(player.global_position), -1, "outside")
	assert_gt(player.global_position.z, 5.0, "at the front")
	for room: Dictionary in look.house.rooms:
		var other := _open("--at %s --hour 22" % room.id)
		assert_eq(other.problem, "")
		assert_eq(other.house.rooms[other.house.room_at(other.get_node(^"Player").global_position)].id, room.id)
	assert_eq(_clock.hour, 22.0)


func test_one_can_begin_at_any_place_round_it() -> void:
	var look := _open("--at -3.5,11")
	assert_eq(look.problem, "")
	var player: Player = look.get_node(^"Player")
	assert_almost_eq(player.global_position.x, -3.5, 0.01)
	assert_almost_eq(player.global_position.z, 11.0, 0.01)


func test_its_keys() -> void:
	var look := _open("--hour 9 --hour 21")
	_press(look, KEY_H)
	assert_eq(_clock.hour, 21.0)
	_press(look, KEY_H)
	assert_eq(_clock.hour, 9.0)
	var player: Player = look.get_node(^"Player")
	_press(look, KEY_B)
	assert_eq(player.appearance.race, "elf")
	_press(look, KEY_F)
	var things := 0
	for room: Dictionary in look.house.rooms:
		things += room.furniture.size()
	assert_gt(things, 5)
	assert_eq(look._places.find_children("*", "MeshInstance3D", true, false).size(), things)
	_press(look, KEY_F)
	assert_null(look._places)


func test_the_porch_looks_out_on_what_it_was_built_for() -> void:
	var look := _open("", true)
	assert_eq(look.house.views.map(func(view: Dictionary) -> String: return view.of), ["hives"])
	# They are of its plot (#495), in groups on both sides of the path.
	var plot: Plot = look.plots[look.house]
	var door: HouseDoor = look.house.doors()[0]
	assert_gt(plot.stands.gate.z, door.position.z + 10.0, "behind the hives")


func test_one_can_stand_at_the_places_of_a_plot_on_a_slope_or_have_none() -> void:
	var look := _open("--house sallow --at garden --slope 5", true)
	assert_eq(look.problem, "")
	var player: Player = look.get_node(^"Player")
	var garden: Vector3 = look.plots[look.house].stands.garden
	assert_lt(player.global_position.distance_to(look.house.to_global(garden)), 0.3)
	assert_lt(look.ground_at(Vector2(0, 15)), look.ground_at(Vector2(0, 8)), "it falls to the front")
	var without := _open("--house sallow --plot none")
	assert_eq(without.problem, "")
	assert_eq(without.plots.size(), 0)
	assert_string_contains(_open("--house sallow --plot nowhere").problem, "nowhere")


func test_all_houses_stand_along_a_lane() -> void:
	var look := _open("--house all --at sallow", true)
	assert_eq(look.problem, "")
	assert_gt(look.houses.size(), 12)
	var boxes: Array = look.houses.map(func(house: House) -> AABB: return house.transform * look._all_of(house))
	for i in boxes.size():
		assert_gt(absf((boxes[i] as AABB).get_center().z), 9.0, "the lane is free")
		var own: Rect2 = look.plots[look.houses[i]].reaches
		var turned: AABB = look.houses[i].transform * AABB(Vector3(own.position.x, 0, own.position.y), Vector3(own.size.x, 1, own.size.y))
		assert_gt(minf(absf(turned.position.z), absf(turned.end.z)), 3.0, "and no plot lies on it")
		for j in i:
			assert_false((boxes[i] as AABB).intersects(boxes[j]))
	var player: Player = look.get_node(^"Player")
	var sallow: House = look.houses.filter(func(house: House) -> bool: return house.name == "sallow")[0]
	assert_lt(absf(player.global_position.x - sallow.position.x), 12.0)


func test_a_town_has_its_own_houses_along_the_lane() -> void:
	var of := {}
	for town: String in ["honeywell", "reedby"]:
		var look := _open("--town %s" % town)
		assert_eq(look.problem, "", town)
		of[town] = look.houses.map(func(house: House) -> String: return house.name)
	assert_has(of.honeywell, "hobday")
	assert_does_not_have(of.honeywell, "plum")
	assert_has(of.reedby, "plum")
	assert_does_not_have(of.reedby, "hobday")
	assert_eq(_open("--house all --town reedby --at plum").problem, "", "with the rest of what one can ask")
	assert_ne(_open("--town reedby --at hobday").problem, "", "who is not of that town")


## Godot crashes with more than 64 of them, also when they are hidden. With twice as many houses as there are, there are no more of them.
func test_the_probes_do_not_grow_with_the_number_of_houses() -> void:
	var look := _open("--house all")
	var player: Player = look.get_node(^"Player")
	var built: Array[House] = look.houses.duplicate()
	for one in built:
		var more: House = (load("res://assets/houses/%s.scn" % one.name) as PackedScene).instantiate()
		more.transform = one.transform.translated(Vector3(0.0, 0.0, 80.0))
		look.add_child(more)
		look.houses.append(more)
	assert_gt(look.houses.size(), 64)
	for one in built:
		player.global_position = one.middle_of(one.rooms[0].id)
		look._process(0.0)
		var there: Array = look.houses.map(func(house: House) -> int: return house.find_children("*", "ReflectionProbe", true, false).size())
		assert_eq(there[look.houses.find(one)], mini(one.rooms.size(), House.MOST_LIT) + 1, "the rooms light who is in them: %s" % one.name)
		assert_eq(there.count(0), look.houses.size() - Towns.MOST_SHOWN, "only the nearest have any")
		assert_lt(there.reduce(func(sum: int, count: int) -> int: return sum + count, 0), 40, "in all, at %s: Godot has room for 64" % one.name)


## Of a house with more rooms than that, such as the mansion with its 36 (#504), those near whoever walks through it.
func test_of_a_large_house_the_nearest_rooms_light_who_is_in_them() -> void:
	var look := _open("--house gildersleeve")
	var player: Player = look.get_node(^"Player")
	var one: House = look.houses[0]
	assert_gt(one.rooms.size(), House.MOST_LIT)
	for room in one.rooms:
		player.global_position = one.middle_of(room.id)
		one._process(0.0)
		var probes := one.find_children("*", "ReflectionProbe", true, false)
		assert_eq(probes.size(), House.MOST_LIT + 1, room.id)
		var middle := (room.box as AABB).get_center()
		assert_true(probes.any(func(probe: ReflectionProbe) -> bool: return probe.reflection_mask != House.RENDER_LAYER and probe.position.distance_to(middle) < 0.01), "its own: %s" % room.id)


func test_no_more_probes_come_before_the_first_frame() -> void:
	var look := _open("--house all")
	assert_lt(look.find_children("*", "ReflectionProbe", true, false).size(), 40)


func test_the_ground_is_dug_out_for_a_cellar() -> void:
	var look := _open("--house merrydew --at long_cellar")
	assert_eq(look.problem, "")
	await wait_physics_frames(30)
	var player: Player = look.get_node(^"Player")
	assert_lt(player.global_position.y, -2.0, "one stands in it")
	assert_true(player.is_on_floor())
	var space := player.get_world_3d().direct_space_state
	assert_false(space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(40, 1, 40), Vector3(40, -1, 40))).is_empty(), "and round the house there is ground")


func test_it_says_what_it_does_not_know() -> void:
	for arguments: String in ["--house nobody", "--house all --at nobody", "--town nowhere", "--house brindle --town honeywell", "--at attic", "--body giant", "--wind storm_of_the_century", "--hour noon", "--sing loud"]:
		var look := _open(arguments)
		assert_ne(look.problem, "", arguments)
