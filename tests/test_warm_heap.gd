extends GutTest
## A midden and a yard steam in the morning, and hardly at noon (#579; docs/design/plots.md, "The far end of the Row").


class Tells:
	extends Node
	var hour := 0.0


func _heap(hour: float, always := 0.0) -> WarmHeap:
	var heap := WarmHeap.new()
	heap.always = always
	heap.clock = autofree(Tells.new())
	heap.clock.hour = hour
	add_child_autofree(heap)
	return heap


func _seen(heap: WarmHeap) -> bool:
	heap._process(WarmHeap.LOOKS + 0.1)
	return (heap.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).visible


func test_most_of_it_rises_early_in_the_morning() -> void:
	var heap := _heap(6.5)
	assert_true(_seen(heap))
	assert_gt(heap.much_at(6.5), heap.much_at(8.5))
	assert_gt(heap.much_at(8.5), heap.much_at(12.0))
	assert_gt(heap.much_at(4.0), 0.0, "it begins before it is light")
	assert_almost_eq(heap.much_at(0.05), heap.much_at(23.95), 0.05, "midnight is an hour as any other")
	heap.clock.hour = 13.0
	assert_false(_seen(heap), "the yard has dried")


func test_a_midden_is_warm_all_day() -> void:
	assert_true(_seen(_heap(13.0, 0.3)))


func test_there_is_none_in_the_rain() -> void:
	var heap := _heap(6.5)
	var weather := Weather.new()
	add_child_autofree(weather)
	assert_eq(get_tree().get_first_node_in_group(Weather.GROUP), weather)
	weather.now["rain"] = 0.0
	var dry := heap.much()
	weather.now["rain"] = 1.0
	assert_gt(dry, 0.5)
	assert_eq(heap.much(), 0.0)
	assert_false(_seen(heap))
