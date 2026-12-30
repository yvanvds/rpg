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
	assert_eq(look._places.get_children().filter(func(node: Node) -> bool: return node is MeshInstance3D).size(), things)
	_press(look, KEY_F)
	assert_null(look._places)


func test_the_porch_looks_out_on_what_it_was_built_for() -> void:
	var look := _open("")
	assert_eq(look.house.views.map(func(view: Dictionary) -> String: return view.of), ["hives"])
	var hives: Array = look.house.get_node(^"Hives").get_children().filter(func(node: Node) -> bool: return node is MeshInstance3D)
	assert_eq(hives.size(), 30)
	var door: HouseDoor = look.house.doors()[0]
	assert_true(hives.all(func(hive: MeshInstance3D) -> bool: return hive.position.z > door.position.z + 5.0), "before the porch, with room to walk")


func test_it_says_what_it_does_not_know() -> void:
	for arguments: String in ["--house nobody", "--at attic", "--body giant", "--wind storm_of_the_century", "--hour noon", "--sing loud"]:
		var look := _open(arguments)
		assert_ne(look.problem, "", arguments)
