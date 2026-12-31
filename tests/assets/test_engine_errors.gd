extends GutTest
## The walks through the world fail on what the engine reports on the way (#530): tools/worldgen/engine_errors.gd.

const EngineErrors := preload("res://tools/worldgen/engine_errors.gd")

var _errors: EngineErrors


func before_each() -> void:
	_errors = EngineErrors.new()


func _comes(said: String, function := "draw_list_draw", line := 6283, kind := Logger.ERROR_TYPE_ERROR) -> void:
	_errors._log_error(function, "servers/rendering/rendering_device.cpp", line, "Condition is true.", said, false, kind, [])


func test_it_hears_the_engine_and_not_the_warnings() -> void:
	var errors: EngineErrors = EngineErrors.listen()
	push_warning("The grass is wet.")
	assert_eq(errors.problem(), "", "A warning is no fault.")
	var node := Node.new()
	node.get_node(^"Nobody")
	node.free()
	OS.remove_logger(errors)
	assert_string_contains(errors.problem(), "the engine gave 1 errors")
	assert_string_contains(errors.problem(), "Nobody")
	assert_engine_error("Nobody")


func test_errors_from_one_place_are_one_line() -> void:
	for corners: int in [1115, 2453, 95]:
		_comes("Vertex amount (%d) must be a multiple of the amount of vertices required by the render primitive (3)." % corners)
	_comes("Parameter \"vertex_array\" is null.", "draw_list_bind_vertex_array", 5954)
	var problem := _errors.problem()
	assert_string_contains(problem, "the engine gave 4 errors")
	assert_string_contains(problem, "3 times: Vertex amount (1115)")
	assert_string_contains(problem, "1 times: Parameter \"vertex_array\" is null., at draw_list_bind_vertex_array")
	assert_eq(problem.count("\n"), 2, "One line for each place, below the number of all.")
	assert_false(problem.contains("graphics card"), "Nothing said that the card was full.")


func test_a_full_card_is_named_before_what_follows_from_it() -> void:
	_comes("Vertex amount (1115) must be a multiple of the amount of vertices required by the render primitive (3).")
	_comes("Can't create buffer of size: 864 (VkResult error -2).", "buffer_create", 2089)
	assert_true(_errors.problem().begins_with("the memory of the graphics card was full"), _errors.problem())
