extends VillageWalk
## The second half of the village walk (tests/village_walk.gd): from the
## workshop, where the first half ends, to every place after it, using the
## crafting bench on the way.


func test_walk_from_the_workshop_to_the_forest_edge_and_use_the_bench() -> void:
	await _stand_at(SPLIT)
	assert_true(_player.is_on_floor(), "the walk starts on the ground at %s" % SPLIT)
	assert_has(second_half(), "crafting_bench", "and passes the bench")
	assert_eq(first_half() + second_half(), TOUR, "the two halves walk the whole tour")
	await _walk_tour(second_half())
