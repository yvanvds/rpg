extends GutTest
## The guard trees in the game (#460; docs/design/trees-and-foliage.md, "The guard trees"): the real player walks up to one, which wakes, lifts a limb first and then strikes, beside where they stand, never
## twice alike and never whom it can't reach; the game hears of each blow, nobody is pushed or gets stuck, and it settles when they are gone.

const PLAYER := preload("res://scenes/player/player.tscn")
const WORLD := "user://test_guard_trees"
const STANDS := {"guard_tree_a": Vector3.ZERO, "guard_tree_b": Vector3(120, 0, 0), "guard_tree_c": Vector3(240, 0, 0)}
const TURNED := 0.7
const FASTER := 3

var _ticks := Engine.physics_ticks_per_second
var _field: WonderField
var _player: Player


func before_all() -> void:
	Engine.physics_ticks_per_second = _ticks * FASTER
	Engine.time_scale = FASTER
	var wonders := {}
	for kind: String in STANDS:
		wonders[kind] = [Transform3D(Basis(Vector3.UP, TURNED).scaled(Vector3.ONE * (1.1 if kind == "guard_tree_b" else 1.0)), STANDS[kind])]
	SmallRocks.write(WORLD, wonders, "small", [{"id": "doorman", "name": "The Doorman", "kind": "guard_tree_a", "at": [0.0, 0.0], "from": [0.0, 17.0], "look": 0.0, "guards": "a door", "strikes": 7.6}], "wonders")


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
	_player.global_position = Vector3(0, 0.1, 60)
	_field = WonderField.open(WORLD)
	add_child_autofree(_field)
	_field.begin_for(_player.get_node(^"%Camera3D"), null, _player)


func after_each() -> void:
	Input.action_release(&"move_forward")


## The player goes the way of [param yaw] for so many ticks.
func _walk(yaw: float, ticks: int) -> void:
	_player.camera_yaw = yaw
	Input.action_press(&"move_forward")
	await wait_physics_frames(ticks)
	Input.action_release(&"move_forward")


func _stand(at: Vector3) -> void:
	_player.global_position = at + Vector3.UP * 0.05
	_player.velocity = Vector3.ZERO


static func _flat(from: Vector3, to: Vector3) -> float:
	return Vector2(from.x - to.x, from.z - to.z).length()


func test_the_game_knows_each_and_how_far_it_reaches() -> void:
	var sizes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/wonders/sizes.json"))
	assert_eq(_field.guards.size(), 3)
	assert_eq(_field.guards.map(func(tree: GuardTree) -> String: return tree.title), ["doorman", "", ""])
	for i in 3:
		var kind: String = STANDS.keys()[i]
		var tree := _field.guards[i]
		assert_almost_eq(tree.reach, sizes[kind].strikes * (1.1 if kind == "guard_tree_b" else 1.0) as float, 0.01)
		assert_between(tree.limbs(), 3, 5)
		var area := Rect2(STANDS[kind].x + 4.0, STANDS[kind].z, 2.0, 2.0)
		assert_true(_field.trodden_in(area).any(func(line: PackedVector2Array) -> bool: return line[2].x > 6.0), "no grass grows in the ring of %s" % kind)
	var listed: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/guard_trees.json")).trees
	assert_between(listed.size(), 10, 15)
	for one: Dictionary in listed:
		assert_true(sizes[one.kind].has("strikes"), one.id)


## A limb is always as long as it is, ends where it has to, and begins at its shoulder: there it is in the trunk, so that nothing opens.
func test_a_limb_bends_and_keeps_its_length() -> void:
	var shoulder := Vector3(0.3, 4.0, 0.2)
	for at: Vector3 in [Vector3(0.4, 3.0, -1.5), Vector3(-2.0, 7.0, -3.9), Vector3(1.2, 2.2, 4.9), Vector3(3.0, -2.0, 4.0), Vector3(0.0, 2.2, 1.5)]:
		var parts := GuardTree.pose(shoulder, at, 8.4)
		assert_eq(parts.size(), GuardTree.PARTS)
		assert_eq(parts[0].origin, shoulder)
		for i in range(1, parts.size()):
			assert_almost_eq(parts[i].origin.distance_to(parts[i - 1].origin), 8.4 / GuardTree.PARTS, 0.001)
			assert_lt(parts[i].basis.y.angle_to(parts[i - 1].basis.y), 1.35, "it has no kink")
		var last := parts[-1]
		assert_lt((last.origin + last.basis.y * 8.4 / GuardTree.PARTS).distance_to(GuardTree.club_at(shoulder, at)), 0.05, "to %s" % at)
	for tree in _field.guards:
		var skin: MeshInstance3D = tree.find_children("*_LOD0", "MeshInstance3D", true, false)[0]
		assert_not_null(skin.get_node_or_null(skin.skeleton) as Skeleton3D)
		for limb in tree._limbs:
			assert_gt(limb.long, 6.0)
			assert_lt(Vector2(limb.shoulder.x, limb.shoulder.z).length(), 1.6, "in the trunk")


func test_it_warns_and_then_strikes_beside_the_player_who_is_not_moved() -> void:
	for i in 3:
		var tree := _field.guards[i]
		var middle: Vector3 = STANDS.values()[i]
		watch_signals(tree)
		_stand(middle + Vector3(tree.reach + 8.0, 0, 0))
		await wait_process_frames(4)
		assert_false(tree.awake, "from there it is a tree")
		assert_false(tree.threatens())
		await _walk(PI / 2.0, 260)
		assert_lt(_flat(_player.global_position, middle), tree.reach + GuardTree.WAKES)
		assert_signal_emit_count(tree, "woke", 1)
		_stand(middle + Vector3(4.6, 0, 1.0))
		var stood := _player.global_position
		var blows: Array[Array] = []
		var hear := func(which: GuardTree, place: Vector3) -> void: blows.append([which, place, which._last, which._last_blow])
		_field.struck.connect(hear)
		# How long each limb is held up before it falls, and how fast its club goes, from frame to frame.
		var up := {}
		var falling := {}
		var falls: Array[PackedFloat32Array] = []
		var was := {}
		var time := 0.0
		var enough := 5 if i == 0 else 3
		while blows.size() < enough and time < 45.0:
			await get_tree().process_frame
			var step := get_process_delta_time()
			time += step
			for number in tree.limbs():
				var limb := tree._limbs[number]
				var club := tree.club(number)
				if limb.does in [GuardTree.Limb.Does.LIFTED, GuardTree.Limb.Does.DRAWS_BACK]:
					up[number] = up.get(number, 0.0) + step
				if limb.does == GuardTree.Limb.Does.FALLS:
					if not falling.has(number):
						assert_gt(up.get(number, 0.0), 0.6, "one sees it coming")
						falling[number] = PackedFloat32Array()
						assert_gt(club.y, 4.5, "from high up")
					if was.has(number):
						falling[number].append(club.distance_to(was[number]) / step)
				elif falling.has(number):
					falls.append(falling[number])
					falling.erase(number)
					up.erase(number)
				was[number] = club
		_field.struck.disconnect(hear)
		assert_gte(blows.size(), enough, "it goes on for as long as one stays")
		for blow in blows:
			assert_eq(blow[0], tree)
			assert_almost_eq((blow[1] as Vector3).y, 0.0, 0.05, "on the ground")
			assert_lt(_flat(blow[1], middle), tree.reach + 0.05)
			assert_lt(_flat(blow[1], stood), 2.6, "on or beside whom it is for")
		var single := blows.filter(func(blow: Array) -> bool: return blow[3] != GuardTree.Blow.BOTH)
		for k in range(1, single.size()):
			assert_false(single[k][2] == single[k - 1][2] and single[k][3] == single[k - 1][3], "never the same twice")
		for fall in falls:
			if fall.size() > 8:
				assert_gt(fall[-2], 2.5 * fall[1], "it begins slowly and ends fast")
				assert_gt(fall[-2], 9.0)
		assert_lt(_player.global_position.distance_to(stood), 0.1, "nobody is pushed")
		assert_gt(tree._dust.count(), 0)
		_stand(middle + Vector3(0, 0, 60))
		await wait_physics_frames(2)


func test_who_stays_outside_its_reach_is_only_threatened_and_it_settles() -> void:
	var tree := _field.guards[0]
	watch_signals(tree)
	_stand(Vector3(0, 0, tree.reach + 1.0))
	var threatened := false
	var time := 0.0
	while time < 11.0:
		await get_tree().process_frame
		time += get_process_delta_time()
		threatened = threatened or tree.threatens()
	assert_true(tree.awake)
	assert_true(threatened)
	assert_signal_not_emitted(tree, "struck")
	_stand(Vector3(0, 0, tree.reach + 20.0))
	time = 0.0
	while time < 9.0:
		await get_tree().process_frame
		time += get_process_delta_time()
	assert_false(tree.awake)
	assert_signal_emit_count(tree, "settled", 1)
	for limb in tree._limbs:
		assert_lt(limb.at.distance_to(limb.rest), 1.0, "it hangs as it did")
	var hung := tree.club(0)
	await wait_process_frames(30)
	assert_ne(tree.club(0), hung, "and sways, as a tree does")
	_stand(Vector3(0, 0, 200))
	await wait_process_frames(3)
	hung = tree.club(0)
	await wait_process_frames(10)
	assert_eq(tree.club(0), hung, "but not for nobody")


func test_one_bumps_into_the_trunk_and_never_gets_caught() -> void:
	for i in 3:
		var middle: Vector3 = STANDS.values()[i]
		for side in 4:
			var yaw := TAU * (side + 0.3) / 4.0
			_stand(middle + Vector3.BACK.rotated(Vector3.UP, yaw) * 5.0)
			await _walk(yaw, 100)
			var away := _flat(_player.global_position, middle)
			assert_between(away, 0.8, 3.6, "it stops one, at %s from side %d" % [STANDS.keys()[i], side])
			await _walk(yaw + PI, 70)
			assert_gt(_flat(_player.global_position, middle), away + 1.2, "and lets one go")
