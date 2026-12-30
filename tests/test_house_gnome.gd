extends "res://tests/house_test.gd"
## End-to-end: a gnome walks through the Hobdays' house at night, as the tallest elf does by day in tests/test_house.gd (#492). A script of its own, because each walk takes 20 s.


func test_a_gnome_walks_through_every_room_and_out_again() -> void:
	await _open("--body gnome --hour 22")
	assert_eq(await _walk_through(), "")
