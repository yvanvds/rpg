class_name VillageWalk
extends GutTest
## Base class of the end-to-end walks through the village, as a player would:
## the player is steered (camera yaw and the move_forward and sprint actions,
## with real physics) along navigation paths to every place of a tour in
## turn, and uses the crafting bench with the interact action when the tour
## passes it.
##
## The whole tour, from the entrance to every named place, is split in two
## scripts (#242), so that neither takes longer than a shard's share of
## gate 2: tests/test_village_walk.gd walks from the entrance to SPLIT, and
## tests/test_village_walk_from_workshop.gd starts at SPLIT and walks on to
## the end of TOUR, using the bench on the way. Together they reach every
## place of TOUR.
##
## Runs at twice the game speed (Engine.time_scale), to keep the walk short.
## The GameClock is held at 08:00, so the NPCs stay at their morning places,
## none of them at the crafting bench.
##
## The file name has no "test_" prefix, so GUT does not run it as a test.

const SCENE := preload("res://scenes/world/village.tscn")
## The order the places are visited in, from the entrance.
const TOUR: Array[String] = ["square", "well", "tavern", "smithy", "workshop", "crafting_bench",
		"herb_garden", "forest_edge"]
## The place the first script's walk ends at, and the second one's starts at
## (#242: the split that gives the two about the same time). At 08:00 an NPC
## stands about 1.5 m from its marker, not on it.
const SPLIT := "workshop"
## A waypoint counts as reached within this many metres.
const WAYPOINT_REACH := 0.8
## A place counts as reached within this many metres of its marker.
const PLACE_REACH := 1.5
const TIME_SCALE := 2.0
const CLOCK_HOUR := 8.0

var _village: Village
var _player: Player
var _walked := 0.0
var _clock: Node
var _saved_clock := {}


## The places up to SPLIT, from the entrance.
static func first_half() -> Array[String]:
	return TOUR.slice(0, TOUR.find(SPLIT) + 1)


## The places after SPLIT.
static func second_half() -> Array[String]:
	return TOUR.slice(TOUR.find(SPLIT) + 1)


func before_all() -> void:
	_clock = get_tree().root.get_node("GameClock")
	_saved_clock = {"paused": _clock.paused, "hour": _clock.hour}
	_clock.paused = true
	_clock.set_time(CLOCK_HOUR)
	_village = SCENE.instantiate()
	_player = _village.get_node("%Player")
	_player.capture_mouse = false
	add_child(_village)
	await UnwatchedWaits.navigation(self, _village, 30.0)
	Engine.time_scale = TIME_SCALE


func after_all() -> void:
	Engine.time_scale = 1.0
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	_clock.set_time(_saved_clock.hour)
	_clock.paused = _saved_clock.paused
	_village.free()


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _send_action(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	await wait_process_frames(2)
	event = InputEventAction.new()
	event.action = action
	event.pressed = false
	Input.parse_input_event(event)
	await wait_process_frames(1)


## Puts the player on the ground at the marker of [param place_id], as if a
## walk had just got there.
func _stand_at(place_id: String) -> void:
	_player.global_position = _village.get_place_position(place_id) + Vector3(0.0, 0.5, 0.0)
	_player.velocity = Vector3.ZERO
	await wait_physics_frames(20)


## Walks the player along a navigation path to [param target], steering with
## the camera and holding forward and sprint. Returns whether it got there.
func _walk_to(target: Vector3) -> bool:
	var map := _village.get_navigation_map()
	var path := NavigationServer3D.map_get_path(map, _player.global_position, target, true)
	if path.is_empty():
		return false
	var leg := 0.0
	for i in range(1, path.size()):
		leg += path[i - 1].distance_to(path[i])
	# Sprint speed, with time to spare for corners.
	var frames_left := int((leg / _player.sprint_speed + 5.0) * Engine.physics_ticks_per_second / TIME_SCALE)
	var index := 1
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	var last := _player.global_position
	while index < path.size() and frames_left > 0:
		var to_point := _flat(path[index] - _player.global_position)
		if to_point.length() < WAYPOINT_REACH:
			index += 1
			continue
		_player.look_toward(to_point.normalized())
		await wait_physics_frames(1)
		_walked += _flat(_player.global_position - last).length()
		last = _player.global_position
		frames_left -= 1
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	await wait_physics_frames(20)
	return _flat(_player.global_position - target).length() < PLACE_REACH


## Uses the crafting bench the player stands at with the interact action,
## and closes the panel again.
func _use_the_bench() -> void:
	var bench: Interactable = _village.get_node("Mossbrook/Props/CraftingBench/Interactable")
	_player.look_toward(_flat(bench.global_position - _player.global_position).normalized())
	await wait_physics_frames(3)
	assert_eq(_player.current_interactable, bench, "the bench is offered")
	assert_eq(_player.get_prompt(), {"key": "E", "verb": "Use", "name": "Crafting bench"})
	await _send_action(&"interact")
	assert_true(_village.crafting_panel.is_open(), "the crafting panel opens")
	assert_false(_player.controls_enabled, "and has the controls")
	await _send_action(&"ui_cancel")
	assert_false(_village.crafting_panel.is_open(), "Esc closes it")
	assert_true(_player.controls_enabled, "the walk goes on")


## Walks to every place of [param tour] in turn, from where the player
## stands, and uses the bench when the tour reaches it.
func _walk_tour(tour: Array[String]) -> void:
	var start := Time.get_ticks_msec()
	for id in tour:
		var leg_start := Time.get_ticks_msec()
		var target := _village.get_place_position(id)
		var reached: bool = await _walk_to(target)
		assert_true(reached, "walked to %s (%.1f m away)" % [id, _flat(_player.global_position - target).length()])
		assert_true(_player.is_on_floor(), "on the ground at %s" % id)
		gut.p("%s in %.1f s" % [id, (Time.get_ticks_msec() - leg_start) / 1000.0])
		if id == "crafting_bench" and reached:
			await _use_the_bench()
	gut.p("Walked %.0f m through %d places in %.1f s (at %.0fx speed)." % [
			_walked, tour.size(), (Time.get_ticks_msec() - start) / 1000.0, TIME_SCALE])
