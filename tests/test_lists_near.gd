extends GutTest
## Only the kinds of trees, rocks and the like that stand near enough to be drawn are drawn (ListsNear, #527; docs/design/world-building.md, "What is nowhere near").
##
## - A list in which something can be is never hidden: for every tree and every piece by itself, on each graphics setting, wherever the camera comes from, step by step or all at once.
## - One is hidden soon after nothing can be in it.
## - The distances are those by which scenes/world/trees.glsl fills the lists.
##
## What the GPU puts in the lists, and what is drawn of them, needs a display (xvfb-run, and not --headless).

const WORLD := "user://test_lists_near"
const SHADER := "res://scenes/world/trees.glsl"
## Of these there are some within a kilometre and a half, of all sizes: saplings, a tall one, a giant; and what lies there, from a branch to an arch that is seen from kilometres away.
const TREES: Array[String] = ["beech_sapling", "hazel", "oak_tall", "giant", "heather"]
const LYING: Array[String] = ["oak_branch", "boulder_a", "oak_roots"]
const ROCKS: Array[String] = ["slate_plate_a", "granite_house", "sand_arch"]
const OF_EACH := 12
const FAR := 1500.0
## How far the sun's shadows go.
const SHADOWS := 400.0
## The most that a list can be shown for nothing: the way across a square of the finest of its squares in which its reach is at most so many of them, and twice how far one goes before it looks anew.
const SLACK := sqrt(2.0) + 2.0 * ListsNear.STEP

var _rng := RandomNumberGenerator.new()
var _field: TreeField
var _rocks: RockField


## Lists that only know which of them are shown: they need no GPU.
class Shown extends TreeLists:
	var hidden: Dictionary[int, bool] = {}
	var asked := 0

	func let_camera_have(list: int, has: bool) -> void:
		asked += 1
		if has:
			hidden.erase(list)
		else:
			hidden[list] = true


func before_all() -> void:
	_rng.seed = 527
	var trees := {}
	for kind in TREES:
		trees[kind] = range(OF_EACH).map(func(_i: int) -> Vector3: return _anywhere())
	var lying := {}
	for kind in LYING:
		lying[kind] = range(OF_EACH).map(func(_i: int) -> Transform3D: return _lies())
	SmallForest.write(WORLD, trees, "small", lying)
	var rocks := {}
	for kind in ROCKS:
		rocks[kind] = range(OF_EACH).map(func(_i: int) -> Transform3D: return _lies())
	SmallRocks.write(WORLD, rocks)


func before_each() -> void:
	get_node(^"/root/GameSettings").reset()
	_rng.seed = 528
	_field = TreeField.open(WORLD)
	# Trees of all sizes.
	for tree in _field.count():
		_field._trees[tree * TreeField.NUMBERS + 4] = _rng.randf_range(0.6, 1.5)
		_field._trees[tree * TreeField.NUMBERS + 5] = _rng.randf_range(0.6, 1.5)
	add_child_autofree(_field)
	_rocks = RockField.open(WORLD)
	add_child_autofree(_rocks)


func after_each() -> void:
	get_node(^"/root/GameSettings").reset()


func _anywhere() -> Vector3:
	return Vector3(_rng.randf_range(-FAR, FAR), _rng.randf_range(0.0, 20.0), _rng.randf_range(-FAR, FAR))


func _lies() -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(_rng.randf(), _rng.randf() * TAU, _rng.randf())).scaled(Vector3.ONE * _rng.randf_range(0.3, 2.0)), _anywhere())


## The levels in which trees.glsl puts a tree of [param kind] that stands like that, for an eye at [param eye] and with the sun up; 3 is its shadow.
func _levels_of_tree(kind: int, stands: Transform3D, eye: Vector3) -> Array[int]:
	var found: Array[int] = []
	var ends: Vector4 = TreeField.QUALITY[_field.quality].ends * 1.07
	var whole: float = _field._levels[kind][0].get_aabb().end.y
	var high := whole * stands.basis.get_scale().y
	if whole < TreeField.LOW and stands.origin.distance_to(eye) > TreeField.GONE * whole * TreeField.QUALITY[_field.quality].ends.z / TreeField.QUALITY.medium.ends.z:
		return found
	var away := (stands.origin + Vector3.UP * high / 2.0).distance_to(eye)
	var as_tall := away / (clampf(high / 22.0, 0.42, 1.0) * maxf(high / 36.0, 1.0))
	for level in 4:
		if as_tall < ends[level] and (level < 3 or away < SHADOWS):
			found.append(level)
	return found


## The same for a piece that lies like that.
func _levels_of_piece(field: FallenField, kind: int, lies: Transform3D, eye: Vector3) -> Array[int]:
	var how: Dictionary = TreeField.QUALITY[field.quality]
	var size := lies.basis.x.length()
	var away := (lies * field._middles[kind]).distance_to(eye)
	if away > field._gone(kind) * size * how.ends.z / TreeField.QUALITY.medium.ends.z:
		return []
	var found: Array[int] = [2]
	var as_large := away / clampf(2.0 * field._reaches[kind] * size / 22.0 * maxf(field._large, 1.0), 0.42, maxf(1.5 * field._large, 1.0))
	for level in 2:
		if as_large < how.ends[level] * 1.07:
			found.append(level)
	if away < SHADOWS:
		found.append(3)
	return found


func _levels_of(field: Node, kind: int, stands: Transform3D, eye: Vector3) -> Array[int]:
	return _levels_of_tree(kind, stands, eye) if field is TreeField else _levels_of_piece(field, kind, stands, eye)


## How far something in the list with that number stands from [param eye], on the map, and how far it can be.
func _nearest(field: Node, list: int, eye: Vector3) -> float:
	var nearest := INF
	var some: Vector2i = field._ranges[list / TreeLists.OF_KIND]
	for one in range(some.x, some.x + some.y):
		var stands: Vector3 = field.transform_of(one).origin
		nearest = minf(nearest, Vector2(stands.x - eye.x, stands.z - eye.z).length())
	return nearest


## Looks from [param eye]; returns how many of the lists are hidden.
func _look_from(eye: Vector3, near: Array[ListsNear], shown: Array[Shown], how: String) -> int:
	var hidden := 0
	var fields: Array[Node] = [_field, _field.fallen, _rocks]
	for i in fields.size():
		near[i].look(eye, shown[i])
		for one: int in fields[i].count():
			var kind: int = fields[i]._number_of_kind(one)
			for level in _levels_of(fields[i], kind, fields[i].transform_of(one), eye):
				if TreeLists.OF_KIND * kind + level in shown[i].hidden:
					fail_test("%s: %s hides the list %d of %s, in which there is one, at %s" % [how, fields[i].name, level, fields[i]._kinds[kind], eye])
		for list: int in fields[i]._kinds.size() * TreeLists.OF_KIND:
			if list in shown[i].hidden:
				hidden += 1
				continue
			var side: float = fields[i]._cell
			while near[i]._reaches[list] > ListsNear.REACHES * side:
				side *= 2.0
			var away := _nearest(fields[i], list, eye)
			if away > near[i]._reaches[list] + SLACK * side:
				fail_test("%s: %s shows the list %d for something %.0f m away, that can be in it up to %.0f m" % [how, fields[i].name, list, away, near[i]._reaches[list]])
	return hidden


## The worst that can be: the largest of its kind stands at the near side of its square, with its middle on this side of its place, and one comes straight to it.
func test_one_comes_to_it_and_it_is_there() -> void:
	_field.begin(null, null, null)
	_rocks.begin_for(null, null, null)
	for quality: String in ["low", "ultra"]:
		_field.quality = quality
		_rocks.quality = quality
		for field: Node in [_field, _field.fallen, _rocks]:
			for kind: int in field._kinds.size():
				var reaches: PackedFloat32Array = field.reaches(kind, SHADOWS)
				var stands := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * field._largest[kind].y), Vector3.ZERO) if field is TreeField \
						else Transform3D(Basis(Quaternion(field._middles[kind].normalized(), Vector3.LEFT)).scaled(Vector3.ONE * field._largest[kind]), Vector3.ZERO)
				# In each square of the widest ones in which something is looked for.
				for square: int in 16:
					stands.origin.x = field._cell * square
					var squares: Dictionary[Vector2i, PackedInt32Array] = {Vector2i(square, 0): PackedInt32Array([kind, 0, 1])}
					for level in 4:
						var near := ListsNear.new()
						near.lay_out(squares, field._cell, field._kinds.size(), field.reaches.bind(SHADOWS))
						var shown := Shown.new()
						var list := TreeLists.OF_KIND * kind + level
						var step: float = ListsNear.STEP * near._grids.filter(func(grid: ListsNear.Grid) -> bool: return list in grid.lists)[0].side
						var came := false
						for i in range(30, -8, -1):
							var eye: Vector3 = stands * (Vector3.ZERO if field is TreeField else field._middles[kind])
							eye.y += stands.basis.get_scale().y * field._levels[kind][0].get_aabb().end.y / 2.0 if field is TreeField else 0.0
							eye.x = stands.origin.x - reaches[level] - step * i / 13.0
							near.look(eye, shown)
							var is_in: bool = level in _levels_of(field, kind, stands, eye)
							came = came or is_in
							if is_in and list in shown.hidden:
								fail_test("%s: one comes to a %s in square %d, and its list %d is still hidden, %.2f m past where it is needed" % [quality, field._kinds[kind], square, level, -step * i / 13.0])
								return
						if not came:
							fail_test("%s: %s never got into its list %d" % [quality, field._kinds[kind], level])
	pass_test("each is there in time")


## The three that a field each has, laid out for the setting that it is on.
func _laid_out() -> Array[ListsNear]:
	var near: Array[ListsNear] = []
	for field: Node in [_field, _field.fallen, _rocks]:
		near.append(ListsNear.new())
		near[-1].lay_out(field._squares, field._cell, field._kinds.size(), field.reaches.bind(SHADOWS))
	return near


func test_nothing_comes_too_late_and_what_is_nowhere_near_is_hidden() -> void:
	_field.begin(null, null, null)
	_rocks.begin_for(null, null, null)
	var lists := TreeLists.OF_KIND * (TREES.size() + LYING.size() + ROCKS.size())
	for quality: String in TreeField.QUALITY:
		_field.quality = quality
		_rocks.quality = quality
		var near := _laid_out()
		var shown: Array[Shown] = [Shown.new(), Shown.new(), Shown.new()]
		var hidden := 0
		var most := 0
		var looked := 0
		for tour in 12:
			# Put down somewhere, and on from there: on foot, and flying faster than a square a frame.
			var eye: Vector3 = _anywhere() + Vector3.UP * [2.0, 60.0][tour % 2]
			var step: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, _rng.randf() * TAU) * [0.1, 1.3, 7.9, 50.0][tour % 4]
			for i in 12:
				var now := _look_from(eye, near, shown, quality)
				hidden += now
				most = maxi(most, now)
				looked += 1
				eye += step
		assert_gt(float(hidden) / looked, lists * 0.25, "%s: many of the %d are hidden" % [quality, lists])
		assert_lt(hidden, lists * looked, "but not all")
		if quality == "low":
			for i in 3:
				near[i].look(Vector3(9000, 0, 9000), shown[i])
				assert_eq(shown[i].hidden.size(), TreeLists.OF_KIND * [TREES, LYING, ROCKS][i].size(), "and all where nothing is")


func test_it_looks_round_only_when_the_camera_has_gone_some_way() -> void:
	_field.begin(null, null, null)
	_rocks.begin_for(null, null, null)
	var near := _laid_out()[0]
	var shown := Shown.new()
	near.look(Vector3.ZERO, shown)
	var once := shown.asked
	assert_eq(once, TreeLists.OF_KIND * TREES.size())
	var step := ListsNear.STEP * _field._cell
	near.look(Vector3(0.9 * step, 50.0, 0), shown)
	assert_eq(shown.asked, once, "not yet, and not for going up")
	near.look(Vector3(1.1 * step, 0, 0), shown)
	assert_gt(shown.asked, once)


## Those that draw themselves are not listed.
func test_a_kind_of_which_there_is_none_is_hidden() -> void:
	var world := WORLD + "_wonders"
	SmallRocks.write(world, {"burning_bush": [Transform3D.IDENTITY], "signpost_a": [Transform3D.IDENTITY]}, "small", [], "wonders")
	var wonders := WonderField.open(world)
	add_child_autofree(wonders)
	wonders.begin_for(null, null, null)
	var near := ListsNear.new()
	near.lay_out(wonders._squares, wonders._cell, 2, wonders.reaches.bind(SHADOWS))
	var shown := Shown.new()
	near.look(Vector3(0, 2, 4), shown)
	assert_eq(shown.hidden.keys(), range(TreeLists.OF_KIND, 2 * TreeLists.OF_KIND), "the signpost draws itself")


func test_the_distances_are_those_of_the_shader() -> void:
	var code := FileAccess.get_file_as_string(SHADER)
	var numbers := {"OVER": TreeField.OVER, "HIGH": TreeField.HIGH, "LEAST": TreeField.LEAST, "TALL": TreeField.TALL}
	for named: String in numbers:
		var found := RegEx.create_from_string("const float %s = ([0-9.]+);" % named).search(code)
		assert_not_null(found, named)
		assert_almost_eq(found.get_string(1).to_float(), numbers[named], 0.0001, "%s in trees.glsl" % named)


# -- With a display ----------------------------------------------------------------

## The lists of [param field] in which the GPU put something for the last frame, and that are hidden all the same.
func _hidden_with_something(field: Node) -> Array:
	var counts: PackedInt32Array = field._lists.count()
	return range(counts.size()).filter(func(list: int) -> bool: return counts[list] > 0 and list in field._lists._hidden)


func _draw_calls() -> int:
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)


func test_what_the_gpu_lists_is_never_hidden_and_the_rest_costs_nothing() -> void:
	if RenderingServer.get_rendering_device() == null:
		pass_test("headless: trees are listed only with a display")
		return
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = SHADOWS
	add_child_autofree(sun)
	# It sees all round.
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 8000.0
	camera.near = 0.1
	camera.far = 3.0
	add_child_autofree(camera)
	camera.make_current()
	_field.begin(camera, sun, null)
	_rocks.begin_for(camera, sun, null)
	var fields: Array[Node] = [_field, _field.fallen, _rocks]
	var filled := 0
	for quality: String in TreeField.QUALITY:
		_field.quality = quality
		_rocks.quality = quality
		for high: float in [-1.2, -0.05]:
			sun.rotation.x = high
			for tour in 4:
				camera.position = _anywhere() + Vector3.UP * 2.0
				for i in 4:
					# The first frame is of the place where it is all at once.
					await wait_process_frames(1)
					await RenderingServer.frame_post_draw
					for field in fields:
						assert_eq(_hidden_with_something(field), [], "%s in %s at %s, with the sun %.2f high" % [quality, field.name, camera.position, -high])
						filled += Array(field._lists.count()).filter(func(count: int) -> bool: return count > 0).size()
					camera.position += Vector3(23.0, 0, 11.0)
	assert_gt(filled, 500, "and there was something in them")
	# Where nothing is, no kind costs anything, for the camera or for the sun.
	camera.position = Vector3(9000, 2, 9000)
	await wait_process_frames(3)
	var there := _draw_calls()
	_field.hide()
	_rocks.hide()
	await wait_process_frames(3)
	assert_lte(there - _draw_calls(), 1 + 4 * 2, "only the pictures of all trees, and what throws their shadows")
	_field.show()
	_rocks.show()
	camera.position = _field.transform_of(_field._ranges[TREES.find("oak_tall")].x).origin + Vector3(0, 2, 6)
	await wait_process_frames(2)
	assert_does_not_have(_field._lists._hidden, TreeLists.OF_KIND * TREES.find("oak_tall"), "also in the lists that are made anew")
	assert_gt(_field.drawn()[0], 0)


func test_the_shadows_go_by_how_far_the_sun_throws_them() -> void:
	if RenderingServer.get_rendering_device() == null:
		pass_test("headless: rocks are listed only with a display")
		return
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 200.0
	sun.rotation.x = -0.8
	add_child_autofree(sun)
	var camera := Camera3D.new()
	add_child_autofree(camera)
	var world := WORLD + "_arch"
	SmallRocks.write(world, {"sand_arch": [Transform3D.IDENTITY]})
	var rocks := RockField.open(world)
	add_child_autofree(rocks)
	rocks.begin_for(camera, sun, null)
	camera.look_at_from_position(Vector3(0, 2, 500), Vector3.ZERO)
	await wait_process_frames(2)
	assert_eq(rocks._lists._hidden.keys(), [0, 1, 3], "it is seen from here, but throws no shadow")
	sun.directional_shadow_max_distance = 800.0
	await wait_process_frames(2)
	assert_does_not_have(rocks._lists._hidden, 3, "with another setting it does")
	assert_eq(rocks.drawn(), PackedInt32Array([0, 0, 1, 1]))
	sun.hide()
	await wait_process_frames(2)
	sun.show()
	await wait_process_frames(1)
	await RenderingServer.frame_post_draw
	assert_eq(rocks.drawn(), PackedInt32Array([0, 0, 1, 1]), "and in the frame in which the sun is there again")
	assert_does_not_have(rocks._lists._hidden, 3)
