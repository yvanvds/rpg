extends GutTest
## Which interactable the player is offered: the nearest enabled one within
## reach and in front of them.

const RANGE := 2.0
const ANGLE := deg_to_rad(70.0)


func _make(position: Vector3, verb := "Use", target := "") -> Interactable:
	var interactable := Interactable.new()
	interactable.prompt_verb = verb
	interactable.prompt_name = target
	add_child_autofree(interactable)
	interactable.global_position = position
	return interactable


func test_joins_the_interactable_group() -> void:
	var interactable := _make(Vector3.ZERO)
	assert_true(interactable.is_in_group(Interactable.GROUP))


func test_prompt_verb_name_and_signal() -> void:
	var interactable := _make(Vector3.ZERO, "Use", "Workbench")
	assert_eq(interactable.get_prompt_verb(), "Use")
	assert_eq(interactable.get_prompt_name(), "Workbench")
	watch_signals(interactable)
	var player := Node.new()
	autofree(player)
	interactable.interact(player)
	assert_signal_emitted_with_parameters(interactable, "interacted", [player])


func test_picks_the_nearest_in_front() -> void:
	var far := _make(Vector3(0, 0, -1.8))
	var near := _make(Vector3(0.3, 0, -1.0))
	assert_eq(Interactable.pick(Vector3.ZERO, Vector3.FORWARD, [far, near], RANGE, ANGLE), near)


func test_ignores_out_of_range() -> void:
	var far := _make(Vector3(0, 0, -2.5))
	assert_null(Interactable.pick(Vector3.ZERO, Vector3.FORWARD, [far], RANGE, ANGLE))


func test_range_is_horizontal() -> void:
	var above := _make(Vector3(0, 1.4, -1))
	assert_eq(Interactable.pick(Vector3.ZERO, Vector3.FORWARD, [above], RANGE, ANGLE), above)


func test_not_through_a_floor() -> void:
	var upstairs := _make(Vector3(0, 3.1, -1))
	var downstairs := _make(Vector3(0, -3.1, -1))
	assert_null(Interactable.pick(Vector3.ZERO, Vector3.FORWARD, [upstairs, downstairs], RANGE, ANGLE))


func test_ignores_what_is_behind() -> void:
	var behind := _make(Vector3(0, 0, 1))
	var beside := _make(Vector3(1.5, 0, 0.2))
	assert_null(Interactable.pick(Vector3.ZERO, Vector3.FORWARD, [behind, beside], RANGE, ANGLE))
	assert_eq(Interactable.pick(Vector3.ZERO, Vector3.BACK, [behind, beside], RANGE, ANGLE), behind)


func test_ignores_disabled_ones() -> void:
	var interactable := _make(Vector3(0, 0, -1))
	interactable.enabled = false
	assert_null(Interactable.pick(Vector3.ZERO, Vector3.FORWARD, [interactable], RANGE, ANGLE))


func test_ignores_other_nodes() -> void:
	var node := Node3D.new()
	add_child_autofree(node)
	assert_null(Interactable.pick(Vector3.ZERO, Vector3.FORWARD, [node], RANGE, ANGLE))


class Picky:
	extends Interactable
	func is_offered_to(origin: Vector3) -> bool:
		return origin.y > 1.0


func test_one_that_is_not_offered_there_is_not_picked() -> void:
	var picky := Picky.new()
	add_child_autofree(picky)
	picky.global_position = Vector3(0, 0, -0.5)
	var other := _make(Vector3(0, 0, -1.0))
	assert_eq(Interactable.pick(Vector3.ZERO, Vector3.FORWARD, [picky, other], RANGE, ANGLE), other)
	assert_eq(Interactable.pick(Vector3(0, 1.1, 0), Vector3.FORWARD, [picky, other], RANGE, ANGLE), picky)
