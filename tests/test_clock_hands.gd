extends GutTest
## The hands of the clocks on Ten To go round as the time of the world does (#569; docs/design/plots.md, "The trades along a road").


class Tells:
	extends Node
	var hour := 0.0


func _clock(hour: float, ahead := 0.0, stopped := -1.0) -> ClockHands:
	var hands := ClockHands.new()
	for called: String in ["Hours", "Minutes"]:
		var hand := Node3D.new()
		hand.name = called
		hands.add_child(hand)
	hands.clock = autofree(Tells.new())
	hands.clock.hour = hour
	hands.ahead = ahead
	hands.stopped = stopped
	add_child_autofree(hands)
	return hands


## Where the hand points, as an hour on the face: 3 is to the right of who looks at it, who looks against its +Z.
func _points(hands: ClockHands, called: String) -> float:
	var way := (hands.get_node(called) as Node3D).basis.y
	return fposmod(atan2(way.x, way.y) / TAU * 12.0, 12.0)


func test_they_show_the_time_of_the_world_and_go_on_with_it() -> void:
	var hands := _clock(15.0)
	assert_almost_eq(_points(hands, "Hours"), 3.0, 0.001)
	assert_almost_eq(angle_difference(_points(hands, "Minutes") / 12.0 * TAU, 0.0), 0.0, 0.001)
	hands.clock.hour = 16.5
	hands._process(0.0)
	assert_almost_eq(_points(hands, "Hours"), 4.5, 0.001)
	assert_almost_eq(_points(hands, "Minutes"), 6.0, 0.001)


func test_a_clock_shows_the_time_of_another_place_and_one_has_stopped() -> void:
	var far := _clock(23.0, 4.0)
	assert_almost_eq(far.shows(), 3.0, 0.001)
	assert_almost_eq(_points(far, "Hours"), 3.0, 0.001)
	var still := _clock(15.0, 0.0, 9.25)
	assert_false(still.is_processing())
	assert_almost_eq(_points(still, "Hours"), 9.25, 0.001)
	assert_almost_eq(_points(still, "Minutes"), 3.0, 0.001)
