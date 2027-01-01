extends GutTest
## The sails of a windmill go round as hard as the wind blows (#505; docs/design/plots.md, "A town of wheat and horses").


class Blows:
	extends Node
	var strength := 1.0


func _mill(strength: float, at := Vector3.ZERO) -> MillSails:
	var mill := MillSails.new()
	var sails := Node3D.new()
	sails.name = "Sails"
	mill.add_child(sails)
	mill.wind = autofree(Blows.new())
	mill.wind.strength = strength
	mill.position = at
	add_child_autofree(mill)
	mill.set_process(false)
	return mill


## How far the sails went round in so many seconds.
func _goes(mill: MillSails, seconds: float) -> float:
	var sails: Node3D = mill.get_node(^"Sails")
	var turned := 0.0
	for i in int(seconds * 20.0):
		var before := sails.rotation.z
		mill._process(0.05)
		turned += fposmod(sails.rotation.z - before, TAU)
	return turned


func test_they_go_round_as_hard_as_the_wind_blows() -> void:
	assert_eq(_goes(_mill(0.0), 5.0), 0.0, "in a calm they stand")
	var breeze := _goes(_mill(0.4), 5.0)
	assert_gt(breeze, 0.3, "one sees from afar that it works")
	assert_gt(_goes(_mill(1.0), 5.0), breeze * 1.5)
	assert_lt(_goes(_mill(3.0), 5.0), TAU * MillSails.FAST * 1.2 * 5.0, "and a storm doesn't make it a propeller")


func test_what_is_so_heavy_gets_going_and_stops_slowly() -> void:
	var mill := _mill(0.0)
	mill.wind.strength = 1.0
	assert_between(_goes(mill, 1.0), 0.001, TAU * MillSails.FAST * 0.3)
	_goes(mill, 30.0)
	assert_almost_eq(mill.speed, mill.wants(), 0.005)
	mill.wind.strength = 0.0
	assert_gt(_goes(mill, 1.0), 0.5, "it goes on for a while")


func test_two_mills_do_not_stand_alike() -> void:
	var one: Node3D = _mill(0.0).get_node(^"Sails")
	var other: Node3D = _mill(0.0, Vector3(40, 0, -25)).get_node(^"Sails")
	assert_gt(absf(angle_difference(one.rotation.z, other.rotation.z)), 0.1)
