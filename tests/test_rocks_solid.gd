extends GutTest
## Every rock is solid as one sees it (RockField, #417; docs/design/world-building.md, "The rocks"): the real player stands on each kind that data/world/rocks.json
## lays, as small and as large as it is laid, without sinking into it or hovering over it, and can't walk into any.

const PLAYER := preload("res://scenes/player/player.tscn")
const WORLD := "user://test_rocks_solid"
## Metres between two rocks. The floor is one of 1000 m to each side: Jolt makes no larger one.
const APART := 85.0
## Metres that what one sees may be above what is solid, and that one may be above what one sees, in the middle of all places.
const SINKS := 0.04
const HOVERS := 0.04
## The game runs so many times as fast, in steps as long as they always are.
const FASTER := 3

var _ticks := Engine.physics_ticks_per_second
## Of each rock: its kind, and where it lies.
var _lying: Array[Array] = []
var _field: RockField
var _player: Player


func before_all() -> void:
	Engine.physics_ticks_per_second = _ticks * FASTER
	Engine.time_scale = FASTER
	var settings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/rocks.json"))
	var sizes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/rocks/sizes.json"))
	var rocks := {}
	for kind: String in settings.kinds:
		var smallest := INF
		var largest := 0.0
		for one: Dictionary in settings.sets.values():
			for piece: Dictionary in one.pieces:
				if piece.kinds.has(kind):
					smallest = minf(smallest, piece.size[0])
					largest = maxf(largest, piece.size[1])
		for one: Dictionary in settings.landmarks:
			if one.kind == kind:
				smallest = minf(smallest, one.size)
				largest = maxf(largest, one.size)
		# What one steps over is not solid.
		smallest = maxf(smallest, 1.3 * RockField.STEPPED_OVER / sizes[kind].high)
		rocks[kind] = []
		for size: float in [smallest, largest]:
			var lies := Transform3D(Basis(Vector3(0.1, 1.0, 0.05).normalized(), 0.7).scaled_local(Vector3.ONE * size), Vector3(APART * (_lying.size() % 11), 0, APART * (_lying.size() / 11)))
			rocks[kind].append(lies)
			_lying.append([kind, lies])
	SmallRocks.write(WORLD, rocks)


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
	_field = RockField.open(WORLD)
	add_child_autofree(_field)
	_field.begin_for(_player.get_node(^"%Camera3D"), null, _player)


func after_each() -> void:
	for action: StringName in [&"move_forward", &"sprint"]:
		Input.action_release(action)


## What one sees near by of a rock of that [param kind].
static func _mesh_of(kind: String) -> ArrayMesh:
	var rock: Node3D = (load(RockField.scene_of(kind)) as PackedScene).instantiate()
	var mesh: ArrayMesh = TreeField.meshes_of(rock)[0]
	rock.free()
	return mesh


func test_the_player_stands_on_what_one_sees_of_every_kind() -> void:
	_player.set_physics_process(false)
	for rock in _lying:
		var kind: String = rock[0]
		var lies: Transform3D = rock[1]
		_player.global_position = lies.origin + Vector3.UP * 60.0
		await wait_physics_frames(3)
		var mesh := _mesh_of(kind)
		var seen := mesh.generate_triangle_mesh()
		var into := lies.affine_inverse()
		var box: AABB = lies * mesh.get_aabb()
		var above: Array[float] = []
		var steep := 0
		for i in 9:
			for k in 9:
				_player.global_position = Vector3(box.position.x + box.size.x * (i + 0.5) / 9.0, box.end.y + 1.0, box.position.z + box.size.z * (k + 0.5) / 9.0)
				var hit := _player.move_and_collide(Vector3.DOWN * (box.end.y + 2.0))
				if hit == null or hit.get_collider().get_parent() != _field:
					continue
				if hit.get_normal().angle_to(Vector3.UP) > _player.floor_max_angle:
					steep += 1
					continue
				var on := hit.get_position()
				# A little towards their middle, or it goes past the edge that they touch.
				var aside := ((_player.global_position - on) * Vector3(1, 0, 1)).limit_length(0.02)
				var below := seen.intersect_ray(into * (on + aside + Vector3.UP * 0.5), (into.basis * Vector3.DOWN).normalized())
				if not below.is_empty():
					above.append(on.y - (lies * (below.position as Vector3)).y)
		var named := "%s, %.2f times as large" % [kind, lies.basis.get_scale().x]
		assert_gt(above.size() + steep, 0, "%s is solid" % named)
		if above.is_empty():
			continue
		above.sort()
		assert_gt(above[above.size() / 10], -SINKS, "one does not sink into %s" % named)
		assert_lt(above[above.size() / 2], HOVERS, "nor hover over %s" % named)


func test_one_can_walk_into_none_that_is_large_and_gets_away_again() -> void:
	# The larger one of each kind that is higher than a person can step up.
	for i in range(1, _lying.size(), 2):
		var rock := _lying[i]
		if _mesh_of(rock[0]).get_aabb().end.y * (rock[1] as Transform3D).basis.get_scale().x < 1.5:
			continue
		var lies: Transform3D = rock[1]
		var mesh := _mesh_of(rock[0])
		var reach := Vector2(mesh.get_aabb().size.x, mesh.get_aabb().size.z).length() / 2.0 * lies.basis.get_scale().x
		var middle := lies * Vector3(mesh.get_aabb().get_center().x, 0.0, mesh.get_aabb().get_center().z)
		var solid := mesh.generate_triangle_mesh()
		var way := Vector3.BACK.rotated(Vector3.UP, 0.4 + i)
		var named := "%s, %.2f times as large" % [rock[0], lies.basis.get_scale().x]
		_player.velocity = Vector3.ZERO
		_player.global_position = middle * Vector3(1, 0, 1) + way * (reach + 2.5) + Vector3.UP * 0.1
		_player.camera_yaw = 0.4 + i
		Input.action_press(&"move_forward")
		Input.action_press(&"sprint")
		for step in 80:
			await get_tree().physics_frame
		# Up from the middle of the player: an odd number of faces is inside.
		var at := _player.global_position + Vector3.UP * 0.9
		assert_false(_is_inside(solid, lies.affine_inverse() * at), "not into %s" % named)
		var beside := _player.global_position
		_player.camera_yaw += PI
		for step in 45:
			await get_tree().physics_frame
		assert_gt((_player.global_position - beside).dot(way), 1.5, "away from %s" % named)


static func _is_inside(solid: TriangleMesh, at: Vector3) -> bool:
	var crossed := 0
	var from := at
	for i in 64:
		var hit := solid.intersect_ray(from, Vector3.UP)
		if hit.is_empty():
			break
		crossed += 1
		from = (hit.position as Vector3) + Vector3.UP * 0.001
	return crossed % 2 == 1
