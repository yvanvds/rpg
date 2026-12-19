extends GutTest
## How well an NPC perceives someone (Witnesses.perceive): by distance, a free
## line of sight and daylight. What it makes of a theft in the village is in
## tests/test_theft_village.gd.


func test_perception_goes_by_distance_sight_and_light() -> void:
	var day := 1.0
	var night := 0.0
	for case: Array in [
		[3.0, true, day, Witnesses.CLEARLY, "close by, in daylight"],
		[WorldEvents.CLEAR_SIGHT, true, WorldEvents.MIN_LIGHT, Witnesses.CLEARLY, "just near and light enough"],
		[WorldEvents.CLEAR_SIGHT + 1.0, true, day, Witnesses.DIMLY, "from afar"],
		[WorldEvents.FAR_SIGHT + 1.0, true, day, Witnesses.NOT, "out of sight"],
		[3.0, true, night, Witnesses.DIMLY, "close by, in the dark"],
		[WorldEvents.DARK_SIGHT + 1.0, true, night, Witnesses.NOT, "from afar, in the dark"],
		[WorldEvents.EARSHOT, false, day, Witnesses.HEARS, "behind a wall"],
		[WorldEvents.EARSHOT + 1.0, false, day, Witnesses.NOT, "behind a wall, further off"],
	]:
		assert_eq(Witnesses.perceive(case[0], case[1], case[2]), case[3], case[4])
