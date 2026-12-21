extends VillageWalk
## The first half of the village walk (tests/village_walk.gd): from the
## entrance to every place up to the workshop.


func test_walk_from_the_entrance_to_the_workshop() -> void:
	assert_lt(_flat(_player.global_position - _village.get_node("%PlayerSpawn").global_position).length(), 0.5,
			"the walk starts at the entrance")
	assert_eq(first_half().back(), SPLIT, "and ends where the second half starts")
	await _walk_tour(first_half())
