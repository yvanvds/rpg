extends GutTest
## The signpost trees and the umbrella trees in the game (#463; docs/design/trees-and-foliage.md, "The trees by the roads"): a signpost says what the built world has for it, on branches that point there, and an
## umbrella tree opens when the weather brings rain and folds some time after it. The real player walks round both, under the names and under the roof, stays dry there, and is never stuck.

const PLAYER := preload("res://scenes/player/player.tscn")
const WORLD := "user://test_roadside_trees"
const SIGN := Vector3(0, 0, 0)
const OLD := Vector3(20, 0, 0)
const UMBRELLAS := {"umbrella_tree_a": Vector3(0, 0, 40), "umbrella_tree_b": Vector3(20, 0, 40), "umbrella_tree_c": Vector3(40, 0, 40)}
## One that opens when it is dry.
const CONTRARY := Vector3(60, 0, 40)
const TURNED := 0.7
const FASTER := 3

var _ticks := Engine.physics_ticks_per_second
var _field: WonderField
var _player: Player
var _weather: Weather


func before_all() -> void:
	Engine.physics_ticks_per_second = _ticks * FASTER
	Engine.time_scale = FASTER
	var turn := Basis(Vector3.UP, TURNED)
	var wonders := {"signpost_a": [Transform3D(turn.scaled(Vector3.ONE * 1.05), SIGN)], "signpost_old": [Transform3D(turn, OLD)]}
	for kind: String in UMBRELLAS:
		wonders[kind] = [Transform3D(turn, UMBRELLAS[kind])]
	wonders.umbrella_tree_a.append(Transform3D(turn, CONTRARY))
	SmallRocks.write(WORLD, wonders, "small", [], "wonders")
	var path := WORLD.path_join("wonders/wonders.json")
	var facts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	facts["signs"] = [{"id": "signpost_fork_1", "at": [SIGN.x, SIGN.z], "arms": [{"says": "Mossbrook", "points": 0.0}, {"says": "Lapwing Green", "points": 90.0}, {"says": "Reedby", "points": 200.0}]},
			{"id": "stubborn", "at": [OLD.x, OLD.z], "arms": [{"says": "Applewick", "points": 270.0, "arm": "signpost_arm_old", "letters": 0.2}]}]
	facts["dry"] = [{"id": "contrary", "at": [CONTRARY.x, CONTRARY.z]}]
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(facts))


func after_all() -> void:
	Engine.physics_ticks_per_second = _ticks
	Engine.time_scale = 1.0


func before_each() -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	body.add_child(shape)
	add_child_autofree(body)
	_player = PLAYER.instantiate()
	_player.capture_mouse = false
	add_child_autofree(_player)
	_weather = Weather.new()
	_weather.who = _player
	_weather.fixed = "clear"
	add_child_autofree(_weather)
	_field = WonderField.open(WORLD)
	add_child_autofree(_field)
	_field.begin_for(_player.get_node(^"%Camera3D"), null, _player)


func after_each() -> void:
	Input.action_release(&"move_forward")


## The player goes from [param from] the way of [param yaw] for so many ticks.
func _walk(from: Vector3, yaw: float, ticks: int) -> Vector3:
	_player.global_position = from
	_player.velocity = Vector3.ZERO
	_player.camera_yaw = yaw
	Input.action_press(&"move_forward")
	await wait_physics_frames(ticks)
	Input.action_release(&"move_forward")
	return _player.global_position


func _at(place: Vector3) -> UmbrellaTree:
	return _field.umbrellas.filter(func(tree: UmbrellaTree) -> bool: return tree.global_position.distance_to(place) < 0.1)[0]


## Waits until [param done] says so, for at most so many seconds of the game; how many it took, or INF.
func _until(done: Callable, most: float) -> float:
	var waited := 0.0
	while not done.call() and waited < most:
		await get_tree().process_frame
		waited += get_process_delta_time()
	return waited if done.call() else INF


func test_a_signpost_says_where_each_road_goes() -> void:
	assert_eq(_field.signposts.size(), 2)
	var post: SignTree = _field.signposts.filter(func(one: SignTree) -> bool: return one.global_position.distance_to(SIGN) < 0.1)[0]
	assert_eq(post.says, PackedStringArray(["Mossbrook", "Lapwing Green", "Reedby"]))
	var names := post.find_children("Name?", "Label3D", true, false)
	assert_eq(names.size(), 6, "each on both sides")
	var ways := {"Mossbrook": Vector3.FORWARD, "Lapwing Green": Vector3.RIGHT, "Reedby": Vector3.FORWARD.rotated(Vector3.UP, -deg_to_rad(200.0))}
	var heights := {}
	for one: Label3D in names:
		var out := one.global_position - post.global_position
		heights[snappedf(out.y, 0.1)] = true
		assert_gt(out.y, 1.9, "over the heads of who passes")
		assert_gt((out * Vector3(1, 0, 1)).normalized().dot(ways[one.text]), 0.96, "%s, however the tree is turned" % one.text)
		assert_almost_eq(absf(one.global_basis.x.normalized().dot(ways[one.text])), 1.0, 0.01, "along its branch")
		assert_gt(one.global_basis.y.normalized().y, 0.99, "and upright")
		var arm: Node3D = one.get_parent()
		var board: Rect2 = arm.get_meta(SignTree.BOARD)
		assert_lt(one.get_aabb().size.x, board.size.x, "%s fits on its wood" % one.text)
		var high := one.pixel_size * one.font_size * SignTree.CAPITAL * one.global_basis.get_scale().y
		assert_gt(high, 0.1, "large enough to read from 5 m")
	assert_eq(heights.size(), 3, "one above the other")
	var old: SignTree = _field.signposts.filter(func(one: SignTree) -> bool: return one != post)[0]
	assert_eq(old.says, PackedStringArray(["Applewick"]))
	assert_eq(old.points, PackedFloat32Array([270.0]))


func test_nobody_gets_stuck_at_a_trunk() -> void:
	for place: Vector3 in [SIGN, OLD, UMBRELLAS.umbrella_tree_a, UMBRELLAS.umbrella_tree_c]:
		for side in 4:
			var yaw := TAU * (side + 0.3) / 4.0
			var out := Vector3.BACK.rotated(Vector3.UP, yaw)
			var came := await _walk(place + out * 2.5 + Vector3.UP * 0.1, yaw, 60)
			assert_gt((came - place).dot(out), 0.0, "it stops one, at %s from side %d" % [place, side])
			came = await _walk(came, yaw + PI, 50)
			assert_gt(Vector2(came.x - place.x, came.z - place.z).length(), 1.8, "and lets one go")


func test_an_umbrella_tree_opens_when_it_rains_and_folds_later() -> void:
	await wait_process_frames(3)
	for tree in _field.umbrellas:
		assert_eq(tree.open, 1.0 if tree.opens == UmbrellaTree.DRY else 0.0, "as it is in dry weather, from the first moment")
	assert_eq(_at(CONTRARY).opens, UmbrellaTree.DRY)
	var trees: Array = UMBRELLAS.values().map(_at)
	var began := {}
	for tree: UmbrellaTree in trees:
		tree.turned.connect(func(opening: bool) -> void: began[tree] = [opening, Time.get_ticks_msec()])
	_weather.fixed = "rain"
	assert_ne(await _until(func() -> bool: return _weather.now.rain > UmbrellaTree.FEELS, 40.0), INF, "it begins to rain")
	assert_true(trees.all(func(tree: UmbrellaTree) -> bool: return tree.open == 0.0))
	var took := await _until(func() -> bool: return trees.all(func(tree: UmbrellaTree) -> bool: return tree.open == 1.0), 25.0)
	assert_lt(took, 20.0)
	assert_gt(took, 6.0, "slowly")
	var moments: Array = trees.map(func(tree: UmbrellaTree) -> int: return began[tree][1])
	assert_ne(moments[0], moments[1], "not all at the same moment")
	assert_ne(moments[1], moments[2])
	assert_ne(await _until(func() -> bool: return _at(CONTRARY).open == 0.0, 15.0), INF, "but one of them minds the rain")
	_weather.fixed = "clear"
	assert_ne(await _until(func() -> bool: return _weather.now.rain == 0.0, 60.0), INF)
	await _until(func() -> bool: return false, 10.0)
	assert_true(trees.all(func(tree: UmbrellaTree) -> bool: return tree.open == 1.0), "they wait whether it is over")
	assert_lt(await _until(func() -> bool: return trees.all(func(tree: UmbrellaTree) -> bool: return tree.open == 0.0), 130.0), 120.0, "and fold again")


func test_under_an_open_one_no_rain_falls_and_one_can_walk_there() -> void:
	for tree in _field.umbrellas:
		tree.rains = 1.0
	var falling := FallingWeather.new()
	falling.weather = _weather
	add_child_autofree(falling)
	_weather.fixed = "rain"
	_weather.begin()
	falling.begin(null, null, _player)
	var tree := _at(UMBRELLAS.umbrella_tree_b)
	var under := tree.global_position + Vector3(1.8, 1.8, 1.0)
	_player.global_position = tree.global_position + Vector3(1.8, 0.1, 1.0)
	await wait_physics_frames(90)
	assert_eq(tree.open, 1.0, "it was open when one came")
	assert_gt(_weather.now.rain, 0.5)
	assert_eq(_weather.rain_on(under), 0.0, "who stands there stays dry")
	assert_gt(_weather.rain_on(tree.global_position + Vector3(6.0, 1.8, 0.0)), 0.5, "and not beside it")
	assert_gt(falling.open_sky.top_at(under), 3.5, "the drops end on the roof")
	assert_lt(falling.open_sky.top_at(tree.global_position + Vector3(6.5, 0.0, 0.5)), 1.0)
	assert_almost_eq(Vector2(UmbrellaTree.spots[0].x, UmbrellaTree.spots[0].y), Vector2(tree.roof.x, tree.roof.z), Vector2(0.01, 0.01), "the ground of the nearest is dry")
	assert_gt(UmbrellaTree.spots[0].w, 0.99)
	# The roof is there for the rain alone.
	var came := await _walk(tree.global_position + Vector3(1.8, 0.1, 6.0), 0.0, 380)
	assert_lt(came.z, tree.global_position.z - 3.0, "one walks under it")
	_player.global_position = tree.global_position + Vector3(1.8, 7.0, 0.0)
	_player.velocity = Vector3.ZERO
	await wait_physics_frames(120)
	assert_lt(_player.global_position.y, 0.2, "and falls through its leaves")
	tree.rains = 0.0
	tree._until = 0.0
	tree._wants = false
	await _until(func() -> bool: return tree.open < UmbrellaTree.COVERS, 20.0)
	await wait_physics_frames(3)
	assert_gt(_weather.rain_on(under), 0.5, "folded it keeps nothing off")


func test_no_grass_grows_where_one_waits() -> void:
	var place: Vector3 = UMBRELLAS.umbrella_tree_a
	var trodden := _field.trodden_in(Rect2(place.x - 4.0, place.z - 4.0, 8.0, 8.0))
	assert_eq(trodden.size(), 1)
	assert_almost_eq(trodden[0][0], Vector2(place.x, place.z), Vector2(0.01, 0.01))
	assert_eq(_field.trodden_in(Rect2(SIGN.x - 4.0, SIGN.z - 4.0, 8.0, 8.0)).size(), 0)
