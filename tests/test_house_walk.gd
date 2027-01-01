extends "res://tests/house_test.gd"
## End-to-end: the real player walks through a house of the family of #494 (docs/design/houses.md), with what the Hobdays' (tests/test_house.gd) doesn't have: a stair on the outside, a gallery, a door
## of two leaves and one to a home upstairs. That is the Tunstalls' cooperage.
##
## After a change to the houses, all of them are walked through by hand, in a few minutes, with RPG_WALK_HOUSES=all, or some by their ids with a comma between.

const HOUSES := "tunstall"


func test_one_walks_through_every_room_by_every_kind_of_door_and_stair() -> void:
	var asked := OS.get_environment("RPG_WALK_HOUSES")
	var ids := (asked if not asked.is_empty() else HOUSES).split(",")
	if asked == "all":
		ids = PackedStringArray(Array(ResourceLoader.list_directory("res://assets/houses")).filter(func(file: String) -> bool: return file.ends_with(".scn")).map(func(file: String) -> String: return file.get_basename()))
	for id in ids:
		# As the tallest there is; where all of it is for gnomes, as one of those.
		var described: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/houses/%s.json" % id))
		# Its ceilings are as high as a table on a table: the eye is nearer to them than in any other house, and still sees nothing of what is behind.
		_eye = 0.01 if described.has("scale") else 0.06
		_tall = 1.25 if described.has("scale") else WayRound.TALLEST
		# What stands on a leg has its floor and its ladder high over the ground (#552): one comes to it over its plot, from the foot of that ladder.
		var on_leg: bool = described.built.get("house", {}).has("leg")
		await _open("--house %s --body %s --hour 15%s" % [id, "gnome" if described.has("scale") else "tallest_elf", " --plot %s --at door" % id if on_leg else ""])
		var foot := _player.global_position
		if on_leg:
			assert_lt(foot.y, _front_door().threshold().y - 1.0, "%s: one begins under its ladder" % id)
		var problem := await _climb(foot, true) if on_leg else ""
		if problem.is_empty():
			problem = await _walk_through()
		if problem.is_empty() and on_leg:
			problem = await _climb(foot, false)
		assert_eq(problem, "", id)
		_go_fast(1)
		_look.free()


## Up the ladder from its [param foot] to the floor before the front door, or down it: straight, as it goes.
func _climb(foot: Vector3, is_up: bool) -> String:
	_go_fast(FAST)
	var door := _front_door()
	var way := _house.global_basis * door.way * (-1.0 if door.leads[1] == "" else 1.0)
	# In line with the ladder, as far from the house as one stands before the door.
	var top := foot + way * ((door.threshold() - foot).dot(way) - BEFORE)
	top.y = door.threshold().y
	for at: Vector3 in [top] if is_up else [top, foot]:
		var problem := await _walk_to(at, AT_STAIR, false)
		if not problem.is_empty():
			return problem + ", on the ladder"
	var end := top if is_up else foot
	return "" if absf(_player.global_position.y - end.y) < 0.2 else "at %s, and not at the %s of the ladder, %s" % [_player.global_position, "top" if is_up else "foot", end]
