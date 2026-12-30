extends GutTest
## scenes/debug/asset_look.tscn (#483; docs/design/trees-and-foliage.md, "To look at one by day and at night"): it shows trees, rocks, plants and what glows beside the player, without a built world,
## and says what it doesn't know.

const LOOK := "res://scenes/debug/asset_look.tscn"

var _hour := 0.0


func before_each() -> void:
	_hour = get_node(^"/root/GameClock").hour


func after_each() -> void:
	get_node(^"/root/GameClock").paused = false
	get_node(^"/root/GameClock").hour = _hour


func _open(arguments: String) -> Node3D:
	var look: Node3D = load(LOOK).instantiate()
	look.arguments = arguments.split(" ")
	add_child_autofree(look)
	return look


func test_things_stand_beside_each_other_before_the_player_by_day_and_at_night() -> void:
	var look := _open("--show dewlight --show glowcap_a --show boulder_a --show fern --palette elderwood --hour 23 --hour 13")
	assert_eq(look.problem, "")
	assert_eq(look.shown.keys(), ["dewlight", "glowcap_a", "boulder_a", "fern"])
	var up_to := -INF
	for id: String in look.shown:
		var thing: Node3D = look.shown[id]
		var box: AABB = thing.transform * look._box_of(thing)
		assert_gt(box.position.x, up_to, id + " stands clear of the one before")
		assert_lt(box.end.z, -1.0, "and before the player")
		up_to = box.end.x
	assert_eq(look.shown.dewlight.leaf_palette, &"elderwood")
	await wait_process_frames(2)
	var lights: Array = look.find_children("*", "OmniLight3D", true, false).filter(func(light: OmniLight3D) -> bool: return light.get_parent() in look.shown.values())
	assert_eq(lights.map(func(light: OmniLight3D) -> Node: return light.get_parent()), [look.shown.dewlight, look.shown.glowcap_a], "what glows lights the ground")
	assert_true(lights.all(func(light: OmniLight3D) -> bool: return light.light_energy > 0.5), "at night")
	var next := InputEventKey.new()
	next.keycode = KEY_H
	next.pressed = true
	look._unhandled_key_input(next)
	await wait_process_frames(2)
	assert_eq(get_node(^"/root/GameClock").hour, 13.0)
	assert_true(lights.all(func(light: OmniLight3D) -> bool: return light.light_energy < 0.01), "and not by day")


## A lamp tree (#458) has its light and its shine at its knot, as in the game.
func test_a_lamp_tree_burns_at_night() -> void:
	var look := _open("--show lamptree --hour 23 --hour 13")
	assert_eq(look.problem, "")
	await wait_process_frames(2)
	var tree: Node3D = look.shown.lamptree
	var light: OmniLight3D = tree.find_children("*", "OmniLight3D", true, false)[0]
	assert_gt(light.light_energy, 0.9 * EmberLights.OF_LAMPS.y)
	assert_gt(light.position.y, 3.0, "at its knot")
	assert_eq(tree.find_children("*", "MultiMeshInstance3D", true, false).size(), 1)
	var next := InputEventKey.new()
	next.keycode = KEY_H
	next.pressed = true
	look._unhandled_key_input(next)
	await wait_process_frames(2)
	assert_lt(light.light_energy, 0.01, "and not by day")


## The burning bush (#459) throws the light that it has in the game.
func test_the_burning_bush_has_its_own_light() -> void:
	var look := _open("--show burning_bush --show water_tree_a --hour 23")
	assert_eq(look.problem, "")
	await wait_process_frames(2)
	assert_eq(look.shown.burning_bush.find_children("*", "FireLight", true, false).size(), 1)
	assert_eq(look.shown.burning_bush.find_children("*", "OmniLight3D", true, false).size(), 1, "and no other")
	assert_eq(look.shown.water_tree_a.find_children("*", "OmniLight3D", true, false).size(), 0)


func test_what_it_does_not_know_is_said() -> void:
	for wrong: Array in [["--show oak_of_glass", "there is no oak_of_glass"], ["--show fern --ground lava", "there is no ground lava"], ["--hour 12", "nothing to --show"],
			["--show fern --wind jam", "there is no wind jam"], ["--show", "it does not know --show"], ["--show fern --hour noon", "it does not know --hour noon"]]:
		var look := _open(wrong[0])
		assert_string_contains(look.problem, wrong[1])


## A guard tree (#460) wakes there as it does in the game.
func test_a_guard_tree_wakes_for_the_player() -> void:
	var look := _open("--show guard_tree_b")
	assert_eq(look.problem, "")
	var tree := look.shown.guard_tree_b as GuardTree
	assert_not_null(tree)
	var player: Player = look.get_node(^"Player")
	player.global_position = tree.global_position + Vector3(0, 0, tree.reach + 3.0)
	await wait_process_frames(3)
	assert_true(tree.awake)


## A signpost tree has names there, and an umbrella tree opens with the key for the rain (#463).
func test_the_trees_by_the_roads_do_what_they_do_in_the_game() -> void:
	var look := _open("--show signpost_b --show umbrella_tree_c")
	assert_eq(look.problem, "")
	assert_gt((look.shown.signpost_b as SignTree).says.size(), 2)
	var tree := look.shown.umbrella_tree_c as UmbrellaTree
	await wait_process_frames(3)
	assert_eq(tree.open, 0.0)
	assert_eq(tree.rain(), 0.0)
	var rains := InputEventKey.new()
	rains.keycode = KEY_R
	rains.pressed = true
	look._unhandled_key_input(rains)
	assert_eq(tree.rain(), 1.0)
	look = _open("--show umbrella_tree_c --rain 1")
	await wait_process_frames(3)
	assert_eq((look.shown.umbrella_tree_c as UmbrellaTree).open, 1.0)


## At the resting places (#465) a thistle closes with that key too, a gourd has its light, and a bed bush closes round the player.
func test_what_stands_at_a_resting_place_does_what_it_does_in_the_game() -> void:
	var look := _open("--show wind_thistle_b --show kettle_gourd_a --show bed_bush_c --rain 1")
	assert_eq(look.problem, "")
	await wait_process_frames(3)
	assert_eq((look.shown.wind_thistle_b as WindThistle).closed, 1.0)
	assert_gt(look.shown.kettle_gourd_a.find_children("*", "OmniLight3D", true, false).size(), 0)
	var bed := look.shown.bed_bush_c as BedBush
	(look.get_node(^"Player") as Player).global_position = bed.global_position + Vector3.UP * 0.1
	await wait_physics_frames(3)
	assert_not_null(bed.guest)


## And what is in the Nearly Garden (#466): the lamp shines by day, one of the hedges cuts itself, and a label has something on it.
func test_what_failed_does_so_here_too() -> void:
	var look := _open("--show failed_lamp --show failed_hedge_a --show failed_label --hour 13")
	assert_eq(look.problem, "")
	await wait_process_frames(3)
	assert_gt((look.shown.failed_lamp as DayLamp).lit(), 0.9)
	assert_eq(look.shown.failed_lamp.find_children("*", "OmniLight3D", true, false).size(), 1)
	assert_true((look.shown.failed_hedge_a as WildHedge).cuts)
	assert_eq((look.shown.failed_label as BrassLabel).says[0], look.PLATES[0])
