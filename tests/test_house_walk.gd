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
		await _open("--house %s --body tallest_elf --hour 15" % id)
		assert_eq(await _walk_through(), "", id)
		_go_fast(1)
		_look.free()
