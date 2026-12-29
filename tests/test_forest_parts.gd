extends GutTest
## Which part of a forest is where (ForestParts, #424; docs/design/world-building.md, "The parts of a forest"), by two small maps.


## A wood of 3 x 3 places, 4 m apart from (100, -50) on, and one of 2 x 2 beside it.
func _facts() -> Dictionary:
	return {"parts": [{"forest": "elderwood", "id": "beech_halls"}, {"forest": "elderwood", "id": "wet_hollows"}, {"forest": "southwood", "id": "pines"}],
			"part_maps": [{"x": 100.0, "z": -50.0, "cell": 4.0, "count": 3.0}, {"x": 108.0, "z": -50.0, "cell": 4.0, "count": 2.0}]}


func _numbers() -> PackedByteArray:
	return PackedByteArray([1, 1, 0, 1, 2, 0, 2, 2, 2] + [3, 3, 0, 3])


func test_it_knows_which_part_is_at_a_place() -> void:
	var parts := ForestParts.of(_facts(), _numbers())
	assert_eq(parts.count(), 3)
	assert_eq(parts.at(Vector3(100, 7, -50)), "beech_halls")
	assert_eq(parts.at(Vector3(105.5, 0, -45.9)), "wet_hollows", "of the nearest place of the map")
	assert_eq(parts.at(Vector3(108, 0, -50)), "pines", "of the other forest, where this one has none")
	assert_eq(parts.at(Vector3(108, 0, -42)), "wet_hollows")
	for outside: Vector3 in [Vector3(97, 0, -50), Vector3(100, 0, -53), Vector3(100, 0, -39), Vector3(120, 0, -50), Vector3(108, 0, -46)]:
		assert_eq(parts.at(outside), "", "%s" % outside)
	assert_eq(parts.forest_of(2), "elderwood")
	assert_eq(parts.forest_of(3), "southwood")
	assert_eq(parts.id_of(0) + parts.forest_of(0), "")


func test_it_finds_what_the_data_says_of_a_part() -> void:
	var parts := ForestParts.of(_facts(), _numbers())
	assert_false(parts.settings_of(1).get("plants", {}).is_empty(), "the halls of the Elderwood")
	assert_eq(parts.settings_of(3, {"forests": {}}), {}, "one that is no longer there")
	assert_eq(parts.settings_of(0), {})


## The glades (#423) lie in the parts, and plants go by them.
func test_it_knows_which_glade_is_at_a_place() -> void:
	var facts := _facts()
	facts["glade_kinds"] = [{"forest": "elderwood", "id": "meadow"}, {"forest": "southwood", "id": "dell"}]
	facts["glades"] = [{"forest": "elderwood", "kind": "meadow", "x": 104.0, "z": -50.0, "size": 3.0}]
	assert_null(ForestParts.of(facts, _numbers()), "without the map of them it is not whole")
	var parts := ForestParts.of(facts, _numbers(), PackedByteArray([0, 4, 0, 0, 0, 0, 0, 0, 0] + [0, 0, 0, 5]))
	assert_eq(parts.count(), 3, "a kind of glade is no part")
	assert_eq(parts.count_all(), 5)
	assert_eq(parts.glades[0].kind, "meadow")
	var glade := Vector3(104, 0, -50)
	assert_eq([parts.at(glade), parts.glade_at(glade), parts.grows_by(104, -50)], ["beech_halls", "meadow", 4])
	assert_eq([parts.at(Vector3(100, 0, -50)), parts.glade_at(Vector3(100, 0, -50)), parts.grows_by(100, -50)], ["beech_halls", "", 1])
	assert_eq(parts.glade_at(Vector3(112, 0, -46)), "dell", "of the other forest")
	assert_eq(parts.forest_of(5), "southwood")
	# Where the wood thins out at its edge (#440) grows what does in the open land, in the same part.
	var at_edge := ForestParts.of(facts, _numbers(), PackedByteArray([0, 4, 0, ForestParts.OPEN, 0, 0, 0, 0, 0] + [0, 0, 0, 5]))
	assert_eq([at_edge.at(Vector3(100, 0, -46)), at_edge.glade_at(Vector3(100, 0, -46)), at_edge.grows_by(100, -46)], ["beech_halls", "", 0])
	assert_false(parts.settings_of(4).get("plants", {}).is_empty(), "the meadows of the Elderwood")


## A settlement in a forest has land of its own (#442), and the grass on its common is short.
func test_it_knows_the_common_of_a_settlement() -> void:
	var facts := _facts()
	facts.parts[1].id = "common"
	var parts := ForestParts.of(facts, _numbers())
	assert_true(parts.is_made(104, -46), "the common of the Elderwood")
	assert_false(parts.is_made(100, -50), "the wood round it")
	assert_false(parts.is_made(0, 0), "no part at all")
	assert_eq(parts.grazed(), PackedByteArray([0, 0, 1, 0]))


func test_a_map_that_is_not_whole_is_refused() -> void:
	assert_null(ForestParts.of(_facts(), PackedByteArray([1, 1])))
	var none := ForestParts.of({}, PackedByteArray())
	assert_eq(none.count(), 0, "trees that were built before there were parts have none")
	assert_eq(none.at(Vector3.ZERO), "")
