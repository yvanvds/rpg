extends GutTest
## The bridges of living roots (#464; docs/design/trees-and-foliage.md, "The bridges of roots"), on two flat banks: the player walks over a straight one and over the one with the kink, in both
## directions, in the middle and pressed against either rail; its rails are solid; who is on one is on its floor and not on the ground under it; and their trees lean the way that
## root_bridges.json says. tools/worldgen/walk_bridges.gd tries all of them in the built world.

const PLAYER := preload("res://scenes/player/player.tscn")
const SHOWN: Array[String] = ["hoarhaven_roots", "lid_rock_roots"]
## Metres of a bridge at each end that go into the bank.
const PAST := 1.1
const FASTER := 4

var _ticks := Engine.physics_ticks_per_second
var _bridges: RootBridges
var _player: Player


func before_all() -> void:
	Engine.physics_ticks_per_second = _ticks * FASTER
	Engine.time_scale = FASTER


func after_all() -> void:
	Engine.physics_ticks_per_second = _ticks
	Engine.time_scale = 1.0


func before_each() -> void:
	_bridges = RootBridges.new()
	add_child_autofree(_bridges)
	_player = PLAYER.instantiate()
	_player.capture_mouse = false
	add_child_autofree(_player)


func after_each() -> void:
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")


## Puts the bridge [param id] over nothing, between two banks as high as its ends. Returns the middle of its floor.
func _put(id: String) -> PackedVector3Array:
	var bridge := (load(RootBridges.SCENE % id) as PackedScene).instantiate() as Node3D
	_bridges.put(bridge, Transform3D(Basis(Vector3.UP, 0.7), Vector3(40.0 + 60.0 * SHOWN.find(id), 5, -30)))
	var middle: PackedVector3Array = bridge.get_meta(RootBridges.FLOOR)
	for end in 2:
		var line := middle.duplicate()
		if end == 1:
			line.reverse()
		var out := signf(line[0].z)
		var high := NAN
		for place in line:
			if is_nan(high) and absf(place.z - line[0].z) > PAST:
				high = place.y
		var bank := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(20, 2, 20)
		bank.shape = box
		bank.position = Vector3(0, high - 1.05, line[0].z + out * (10.0 - PAST))
		var body := StaticBody3D.new()
		body.add_child(bank)
		bridge.add_child(body)
	return bridge.global_transform * middle


## Runs along the [param line], as far to the side of it as [param aside]. Returns how far they got from its end, and the least that they were above its floor.
func _cross(line: PackedVector3Array, aside: float) -> Vector2:
	var first := (line[0] - line[4]) * Vector3(1, 0, 1)
	var last := (line[-1] - line[-5]) * Vector3(1, 0, 1)
	var way: Array[Vector3] = [line[0] + first.normalized() * 2.0]
	way.append_array(line)
	way.append(line[-1] + last.normalized() * 2.0)
	_player.global_position = Vector3(way[0].x, line[4].y + 0.2, way[0].z)
	_player.velocity = Vector3.ZERO
	await wait_physics_frames(4)
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	var next := 1
	var lowest := INF
	for step in 60 * 12:
		var here := _player.global_position * Vector3(1, 0, 1)
		while next < way.size() - 1 and here.distance_to(way[next] * Vector3(1, 0, 1)) < 1.4:
			next += 1
		var to := way[next] * Vector3(1, 0, 1)
		if next > 6 and next < way.size() - 4:
			var ahead := (way[next + 1] - way[next - 1]) * Vector3(1, 0, 1)
			to += ahead.normalized().cross(Vector3.UP) * aside
			lowest = minf(lowest, _player.global_position.y - _bridges.floor_at(_player.global_position + Vector3.UP))
		elif next == way.size() - 1 and here.distance_to(to) < 0.6:
			break
		_player.camera_yaw = atan2(here.x - to.x, here.z - to.z)
		await wait_physics_frames(1)
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	return Vector2((_player.global_position * Vector3(1, 0, 1)).distance_to(way[-1] * Vector3(1, 0, 1)), lowest)


func test_one_walks_over_it_both_ways_in_the_middle_and_along_both_rails() -> void:
	for id in SHOWN:
		var line := _put(id)
		for back in 2:
			for aside: float in [0.0, -1.5, 1.5]:
				var got: Vector2 = await _cross(line, aside)
				var how := "%s, %s, %.1f m aside" % [id, "back" if back == 1 else "over it", aside]
				assert_lt(got.x, 0.8, how + ": to the other side")
				assert_gt(got.y, -0.15, how + ": on its floor")
			line.reverse()


func test_its_rails_are_solid() -> void:
	for id in SHOWN:
		var line := _put(id)
		await wait_physics_frames(2)
		for i in range(5, line.size() - 5, 3):
			var ahead := (line[i + 1] - line[i - 1]).normalized()
			for side: float in [-1.0, 1.0]:
				var from := line[i] + Vector3.UP * 0.6
				var ray := PhysicsRayQueryParameters3D.create(from, from + ahead.cross(Vector3.UP) * side * 1.6, 0xffffffff, [_player.get_rid()])
				assert_false(_bridges.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(), "%s, piece %d, side %d" % [id, i, side])


func test_who_is_on_it_is_on_its_floor() -> void:
	for id in SHOWN:
		var line := _put(id)
		for i in range(3, line.size() - 3):
			var ahead := (line[i + 1] - line[i - 1]).normalized()
			# Also at the side of it where it bends.
			for aside: float in [-0.65, 0.0, 0.65]:
				var place := line[i] + ahead.cross(Vector3.UP) * aside
				assert_almost_eq(_bridges.floor_at(place + Vector3.UP * 0.2), line[i].y, 0.12, "%s, piece %d, %.2f m aside" % [id, i, aside])
		var middle := line[line.size() / 2]
		assert_true(is_nan(_bridges.floor_at(middle + Vector3.DOWN)), "not who wades under it")
		assert_true(is_nan(_bridges.floor_at(middle + (line[-1] - line[0]).normalized().cross(Vector3.UP) * 2.5)), "nor who swims beside it")


## So a game that was saved on a bridge goes on there ([Continent] asks GroundHeight what is under the player).
func test_the_ground_under_who_is_on_it_is_its_floor() -> void:
	var terrain := Terrain3D.new()
	terrain.free_editor_textures = false
	add_child_autofree(terrain)
	terrain.set_clipmap_target(terrain)
	terrain.change_region_size(64)
	var region := Terrain3DRegion.new()
	region.location = Vector2i.ZERO
	region.region_size = 64
	region.height_map = Image.create_empty(64, 64, false, Image.FORMAT_RF)
	terrain.data.add_region(region)
	assert_almost_eq(GroundHeight.floor_under(terrain, Vector3(30, 3, 30)), 0.0, 0.01, "without bridges")
	var bridges := RootBridges.new()
	bridges.name = String(RootBridges.NAME)
	terrain.add_child(bridges)
	var bridge := (load(RootBridges.SCENE % SHOWN[0]) as PackedScene).instantiate() as Node3D
	bridges.put(bridge, Transform3D(Basis(), Vector3(30, 1, 30)))
	var middle: PackedVector3Array = bridge.get_meta(RootBridges.FLOOR)
	var on := bridge.transform * middle[middle.size() / 2]
	assert_gt(on.y, 1.5)
	assert_almost_eq(GroundHeight.floor_under(terrain, on + Vector3.UP * 0.1), on.y, 0.03, "on it")
	assert_almost_eq(GroundHeight.floor_under(terrain, Vector3(on.x, 0.1, on.z)), 0.0, 0.01, "in the water under it")
	assert_almost_eq(GroundHeight.floor_under(terrain, on + Vector3.RIGHT * 4.0), 0.0, 0.01, "beside it")


func test_its_trees_lean_over_the_water() -> void:
	var settings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RootBridges.FILE))
	for kind: String in settings.leans:
		var tree := (load("res://assets/trees/%s.scn" % kind) as PackedScene).instantiate()
		autofree(tree)
		var middle := Vector3.ZERO
		var count := 0
		var mesh := (tree.find_child("*_LOD2", true, false) as MeshInstance3D).mesh
		for surface in mesh.get_surface_count():
			for corner: Vector3 in mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
				middle += corner if corner.y > 5.0 else Vector3.ZERO
				count += int(corner.y > 5.0)
		middle /= count
		assert_gt(Vector2(middle.x, middle.z).length(), 0.8, "%s leans" % kind)
		assert_lt(absf(angle_difference(Vector2(middle.x, middle.z).angle(), deg_to_rad(settings.leans[kind]))), deg_to_rad(35), "%s leans to where the placing has it" % kind)


func test_each_of_them_is_there() -> void:
	for bridge in RootBridges.read():
		assert_true(ResourceLoader.exists(RootBridges.SCENE % bridge.id), bridge.id)
		assert_eq(bridge.trees.size(), 2, bridge.id)
		assert_eq(bridge.start.size(), 3, "%s: where the walk begins" % bridge.id)
