extends RefCounted
## How a walk through a house (tests/house_test.gd, tools/worldgen/walk_towns.gd) goes up or down a ladder in it that one climbs (#585): with the usual keys, as a player does.

## Seconds to get on, and for a ladder from one floor to the next.
const GETS_ON := 4.0
const CLIMBS := 25.0


## Has [param player], who stands at one end of [param stair], an entry of [member House.stairs] of [param house] that has "climbs", turn to its ladder, take hold of it and go to its other end.
## Calls [param each] after each step of the physics: it returns what is wrong then, or "". Returns what went wrong.
static func go(player: Player, house: House, stair: Dictionary, is_up: bool, each: Callable) -> String:
	var tree := player.get_tree()
	var per_second := Engine.physics_ticks_per_second / Engine.time_scale
	var from: Vector3 = stair.foot if is_up else stair.top
	var to: Vector3 = stair.top if is_up else stair.foot
	var way := house.global_basis * (to - from)
	player.look_toward(Vector3(way.x, 0.0, way.z).normalized())
	for step in 8:
		await tree.physics_frame
	if player.get_prompt().get("verb", "") != "Climb":
		return "the ladder from %s to %s is not offered at %s" % [stair.from, stair.to, player.global_position]
	var key := InputEventAction.new()
	key.action = &"interact"
	key.pressed = true
	Input.parse_input_event(key)
	var problem := ""
	var left := int(GETS_ON * per_second)
	while not player.climbing and problem.is_empty():
		await tree.physics_frame
		left -= 1
		if left <= 0:
			problem = "one does not get on the ladder from %s to %s at %s" % [stair.from, stair.to, player.global_position]
	key = InputEventAction.new()
	key.action = &"interact"
	Input.parse_input_event(key)
	var keeps: StringName = &"move_forward" if is_up else &"move_back"
	left = int(CLIMBS * per_second)
	Input.action_press(keeps)
	while player.climbing and problem.is_empty():
		await tree.physics_frame
		left -= 1
		problem = each.call()
		if left <= 0:
			problem = "stuck on the ladder from %s to %s at %s" % [stair.from, stair.to, player.global_position]
	Input.action_release(keeps)
	for step in 8:
		await tree.physics_frame
	var is_there := absf(player.global_position.y - house.to_global(to).y) < 0.2
	return problem if not problem.is_empty() or is_there else "off the ladder from %s to %s at %s" % [stair.from, stair.to, player.global_position]
