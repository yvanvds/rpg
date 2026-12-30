extends GutTest
## TalkFraming: the camera's place for showing heads in a part of the screen (#314).

const ASPECT := 16.0 / 9.0
const FREE := Rect2(-0.9, -0.5, 1.8, 1.4)
const SIDE := Vector3(1.0, 0.0, 0.2)

var _lens := TalkFraming.Lens.new(48.0, ASPECT)


## Two heads [param apart] metres from each other along z, at these heights.
func _heads(apart: float, one := 1.6, other := 1.6) -> Array[TalkFraming.Head]:
	return [TalkFraming.Head.new(Vector3(0.0, one, -apart * 0.5), 0.12),
			TalkFraming.Head.new(Vector3(0.0, other, apart * 0.5), 0.12)]


func test_both_heads_fit_as_large_as_they_can() -> void:
	for apart: float in [0.8, 1.4, 2.0]:
		for other: float in [1.0, 1.6, 2.1]:
			var heads := _heads(apart, 1.6, other)
			var shot := TalkFraming.fit(heads, SIDE, _lens, FREE, [0.25, 0.3])
			var name := "%.1f m apart, %.1f m high" % [apart, other]
			var seen := TalkFraming.bounds(heads, shot, _lens)
			assert_true(FREE.grow(0.001).encloses(seen), name)
			assert_false(TalkFraming.overlap(heads, shot, _lens), name)
			var sizes := [TalkFraming.size_of(heads[0], shot, _lens), TalkFraming.size_of(heads[1], shot, _lens)]
			assert_lt(sizes[0], 0.2501, name)
			assert_lt(sizes[1], 0.3001, name)
			assert_true(sizes[0] > 0.249 or sizes[1] > 0.299 or seen.size.x > FREE.size.x - 0.01
					or seen.size.y > FREE.size.y - 0.01, "%s: no nearer than it must" % name)


func test_the_picture_is_what_a_camera_there_shows() -> void:
	var heads := _heads(1.5, 1.6, 1.3)
	var shot := TalkFraming.fit(heads, SIDE, _lens, FREE, [0.25, 0.3])
	var camera := Camera3D.new()
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # As the game's: it is there at once.
	add_child_autofree(camera)
	camera.fov = shot.fov
	camera.global_transform = Transform3D(shot.get_basis(), shot.position)
	var screen := get_viewport().get_visible_rect().size
	var lens := TalkFraming.Lens.new(shot.fov, screen.x / screen.y)
	for head in heads:
		var place := camera.unproject_position(head.at) / screen * 2.0 - Vector2.ONE
		var middle := TalkFraming.on_screen(head, shot, lens).get_center()
		assert_almost_eq(place.x, middle.x, 0.001)
		assert_almost_eq(-place.y, middle.y, 0.05, "but for the hair")


func test_what_does_not_fit_is_refused() -> void:
	assert_null(TalkFraming.fit(_heads(30.0), SIDE, _lens, FREE, [0.25, 0.3]))


func test_it_zooms_in_on_a_head_from_where_it_is() -> void:
	var head := _heads(1.5)[0]
	var at := Vector3(0.4, 1.7, 1.6)
	var right := Rect2(-0.4, -0.5, 1.3, 1.4)
	var shot := TalkFraming.zoom([head], at, right, [0.25], ASPECT, Vector2(20.0, 75.0))
	var lens := TalkFraming.Lens.new(shot.fov, ASPECT)
	assert_eq(shot.position, at)
	assert_almost_eq(TalkFraming.size_of(head, shot, lens), 0.25, 0.002)
	assert_almost_eq(TalkFraming.on_screen(head, shot, lens).get_center().x, right.get_center().x, 0.001)


func test_a_head_before_another_overlaps_it() -> void:
	var heads := _heads(1.5)
	var behind := TalkFraming.aim([heads[0]], Vector3(0.0, 1.6, 3.0), _lens, FREE)
	assert_true(TalkFraming.overlap(heads, behind, _lens))
	var between := TalkFraming.aim([heads[0]], Vector3(0.0, 1.6, 0.0), _lens, FREE)
	assert_false(TalkFraming.overlap(heads, between, _lens), "the other is behind the camera")


func test_it_turns_aside_to_keep_a_head_clear_of_the_panel() -> void:
	var panel := Rect2(-0.5, -1.0, 1.0, 0.45)
	var free := Rect2(-0.93, -0.94, 1.86, 1.88)
	for lower: int in [0, 1]:
		for apart: float in [1.2, 1.4, 2.4]:
			var heads := _heads(apart, 1.0 if lower == 0 else 1.7, 1.7 if lower == 0 else 1.0)
			var shot := TalkFraming.fit(heads, SIDE, _lens, free, [0.25, 0.3])
			var turned := TalkFraming.clear_of(panel, lower, heads, shot, _lens, free, 0.05)
			var name := "head %d, %.1f m apart" % [lower, apart]
			assert_eq(turned.position, shot.position, name)
			assert_true(free.grow(0.005).encloses(TalkFraming.bounds(heads, turned, _lens)), "%s: both in the picture" % name)
			assert_false(TalkFraming.on_screen(heads[lower], turned, _lens, 0.045).intersects(panel), "%s: clear of the panel" % name)
			if not TalkFraming.on_screen(heads[lower], shot, _lens, 0.05).intersects(panel):
				assert_almost_eq(turned.yaw, shot.yaw, 0.0001, "%s: no further than it must" % name)


func test_it_turns_aside_only_as_far_as_the_other_head_stays_in_the_picture() -> void:
	var heads := _heads(1.4, 1.0, 1.7)
	var free := Rect2(-0.93, -0.94, 1.86, 1.88)
	var shot := TalkFraming.fit(heads, SIDE, _lens, free, [0.25, 0.3])
	var turned := TalkFraming.clear_of(Rect2(-0.9, -1.0, 1.8, 0.45), 0, heads, shot, _lens, free, 0.05)
	var seen := TalkFraming.bounds(heads, turned, _lens)
	assert_true(free.grow(0.005).encloses(seen))
	assert_true(seen.end.x > free.end.x - 0.01 or seen.position.x < free.position.x + 0.01, "as far as it can")
