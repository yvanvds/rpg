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


func _open(arguments: String) -> Node3D:
	var look: Node3D = load(LOOK).instantiate()
	look.arguments = arguments.split(" ", false)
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
	var look := _open("")
	assert_eq(look.house.views.map(func(view: Dictionary) -> String: return view.of), ["hives"])
	var hives: Array = look.house.get_node(^"Hives").get_children().filter(func(node: Node) -> bool: return node is MeshInstance3D)
	assert_eq(hives.size(), 30)
	var door: HouseDoor = look.house.doors()[0]
	assert_true(hives.all(func(hive: MeshInstance3D) -> bool: return hive.position.z > door.position.z + 5.0), "before the porch, with room to walk")


func test_all_houses_stand_along_a_lane() -> void:
	var look := _open("--house all --at sallow")
	assert_eq(look.problem, "")
	assert_gt(look.houses.size(), 12)
	var boxes: Array = look.houses.map(func(house: House) -> AABB: return house.transform * look._all_of(house))
	for i in boxes.size():
		assert_gt(absf((boxes[i] as AABB).get_center().z), 9.0, "the lane is free")
		for j in i:
			assert_false((boxes[i] as AABB).intersects(boxes[j]))
	var player: Player = look.get_node(^"Player")
	var sallow: House = look.houses.filter(func(house: House) -> bool: return house.name == "sallow")[0]
	assert_lt(absf(player.global_position.x - sallow.position.x), 12.0)


## Godot crashes with more than 64 of them in view.
func test_only_the_house_that_one_is_at_has_the_probes_of_its_rooms() -> void:
	var look := _open("--house all")
	var player: Player = look.get_node(^"Player")
	for one: House in look.houses:
		player.global_position = one.middle_of(one.rooms[0].id)
		look._process(0.0)
		var shown: Array = look.houses.map(func(house: House) -> int:
			return house.find_children("*", "ReflectionProbe", false, false).filter(func(probe: ReflectionProbe) -> bool: return probe.visible).size())
		assert_eq(shown[look.houses.find(one)], one.rooms.size() + 1, one.name)
		assert_lt(shown.reduce(func(sum: int, count: int) -> int: return sum + count, 0), 40, "in all, at %s" % one.name)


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
	for arguments: String in ["--house nobody", "--house all --at nobody", "--at attic", "--body giant", "--wind storm_of_the_century", "--hour noon", "--sing loud"]:
		var look := _open(arguments)
		assert_ne(look.problem, "", arguments)
