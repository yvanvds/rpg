extends GutTest
## What the GPU works out for a frame is asked for only when that frame is drawn (BeforeDraw, #449). The game goes on while
## its window is minimised and nothing is drawn, and what was asked for in every frame piled up until Godot aborted.
##
## The last test, which looks at what the renderer itself keeps, needs a display (xvfb-run, not --headless).

const FRAMES := 5

var _done: Array[int] = []


## The lists of the grass and the like, that only count how often they are filled: they need no GPU.
class Lists extends GpuLists:
	var filled: Array[int] = []

	func _set_up(_lists_made: Array[RID], _maps: Dictionary[int, RID], _kinds_given: PackedByteArray, _field_bytes: int, _code: RDShaderSPIRV) -> void:
		pass

	func _take_down() -> void:
		pass

	func _fill(_numbers: PackedByteArray, _grids: Array[PackedFloat32Array], random_seed: int) -> void:
		filled.append(random_seed)


## The same of the trees.
class Trees extends TreeLists:
	var filled: Array[int] = []

	func _take_down() -> void:
		pass

	func _fill(numbers: PackedByteArray, _of_kinds: Array[PackedByteArray], _counts: PackedInt32Array) -> void:
		filled.append(numbers[0])


func _do(number: int) -> void:
	_done.append(number)


func test_only_the_last_is_done_and_once() -> void:
	var before_draw := BeforeDraw.new()
	for i in FRAMES:
		before_draw.ask(_do.bind(i))
	assert_eq(_done, [] as Array[int], "nothing while no frame is drawn")
	RenderingServer.force_draw(false)
	assert_eq(_done, [FRAMES - 1] as Array[int], "the last for the frame that is")
	RenderingServer.force_draw(false)
	assert_eq(_done.size(), 1, "and not again for the next")
	before_draw.ask(_do.bind(7))
	before_draw.forget()
	RenderingServer.force_draw(false)
	assert_eq(_done.size(), 1, "nor what was taken back")


func test_the_lists_are_filled_only_for_a_frame_that_is_drawn() -> void:
	var scenario := get_tree().root.get_world_3d().scenario
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, BoxMesh.new().get_mesh_arrays())
	var lists := Lists.new([mesh] as Array[ArrayMesh])
	lists.make([4], scenario, [], {}, PackedByteArray(), 16, null)
	var trees := Trees.new()
	trees.add(mesh, 4, scenario, false)
	for i in FRAMES:
		lists.fill(PackedByteArray(), [], i)
		trees.fill([i], [], [])
	assert_eq(lists.filled, [] as Array[int], "nothing while no frame is drawn")
	assert_eq(trees.filled, [] as Array[int])
	RenderingServer.force_draw(false)
	assert_eq(lists.filled, [FRAMES - 1] as Array[int], "once for the frame that is, with what is there now")
	assert_eq(trees.filled, [FRAMES - 1] as Array[int])
	lists.fill(PackedByteArray(), [], 7)
	trees.fill([7], [], [])
	lists.free_all()
	trees.free_all()
	RenderingServer.force_draw(false)
	assert_eq(lists.filled.size(), 1, "and not when they are gone")
	assert_eq(trees.filled.size(), 1)


## With the real lists, which the GPU fills.
func test_the_renderer_keeps_nothing_while_no_frame_is_drawn() -> void:
	if RenderingServer.get_rendering_device() == null:
		pass_test("headless: trees are listed only with a display")
		return
	var world := "user://test_before_draw"
	SmallForest.write(world, {"oak_tall": [Vector3(400, 0, -10)], "hazel": [Vector3(404, 0, -10)]})
	var field := TreeField.open(world)
	add_child_autofree(field)
	var camera := Camera3D.new()
	add_child_autofree(camera)
	camera.look_at_from_position(Vector3(400, 1.5, 0), Vector3(400, 1.5, -10))
	field.begin(camera, null, null)
	await wait_process_frames(10)
	RenderingServer.render_loop_enabled = false
	await wait_process_frames(30)
	var before := OS.get_static_memory_usage()
	await wait_process_frames(1000)
	var more := OS.get_static_memory_usage() - before
	gut.p("%d bytes more after 1000 frames that were not drawn" % more)
	RenderingServer.render_loop_enabled = true
	assert_lt(more, 100_000, "nothing piles up")
	await wait_process_frames(3)
	assert_eq(field.drawn()[0], 2, "and both trees are there again")
