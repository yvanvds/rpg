extends GutTest
## What is solid of the dead wood and the boulders is what one sees of them (FallenField, #400; docs/design/world-building.md, "Dead wood and
## boulders"): the real player stands on each kind that data/world/fallen.json lays, as small and as large as it is laid, and does not sink into it. And they
## get away again from beside a boulder as large as a house.

const PLAYER := preload("res://scenes/player/player.tscn")
const WORLD := "user://test_fallen_solid"
## Metres between two pieces.
const APART := 48.0
## Metres that what one sees may be above what is solid: a boulder is solid as it is seen, and the bark of a trunk has ridges.
const SINKS := {"scan": 0.04, "bark": 0.1}
## Metres that one may be above what one sees, in the middle of all places.
const HOVERS := 0.04
## A stub of a branch that is higher than this over a trunk is not what one stands on.
const STUB := 0.18
## The game runs so many times as fast, in steps as long as they always are.
const FASTER := 3

var _ticks := Engine.physics_ticks_per_second
## Of each piece: its kind, and where it lies.
var _lying: Array[Array] = []
var _field: TreeField
var _player: Player


func before_all() -> void:
	Engine.physics_ticks_per_second = _ticks * FASTER
	Engine.time_scale = FASTER
	var settings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/fallen.json"))
	var pieces := {}
	for kind: String in settings.kinds:
		# What one steps over is not solid, and a stump of a trunk is too high to stand on.
		if settings.kinds[kind].get("loose", false) or settings.kinds[kind].get("stands", false):
			continue
		var smallest := INF
		var largest := 0.0
		for one: Dictionary in settings.sets.values():
			for piece: Dictionary in one.pieces:
				if piece.kinds.has(kind):
					smallest = minf(smallest, piece.size[0])
					largest = maxf(largest, piece.size[1])
		pieces[kind] = []
		for size: float in [smallest, largest]:
			var lies := Transform3D(Basis(Vector3(0.1, 1.0, 0.05).normalized(), 0.7).scaled_local(Vector3.ONE * size), Vector3(APART * (_lying.size() % 7), 0, APART * (_lying.size() / 7)))
			pieces[kind].append(lies)
			_lying.append([kind, lies])
	SmallForest.write(WORLD, {"oak_tall": [Vector3(0, 0, 500)]}, "small", pieces)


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
	_field = TreeField.open(WORLD)
	add_child_autofree(_field)
	_field.begin(_player.get_node(^"%Camera3D"), null, _player)


func after_each() -> void:
	for action: StringName in [&"move_forward", &"sprint"]:
		Input.action_release(action)


## What one sees near by of a piece of that [param kind].
func _seen(kind: String) -> TriangleMesh:
	var piece: Node3D = (load(FallenField.PIECES % kind) as PackedScene).instantiate()
	var mesh: ArrayMesh = TreeField.meshes_of(piece)[0]
	piece.free()
	return mesh.generate_triangle_mesh()


## How high the first is that one sees of [param seen], which lies at [param lies], straight down from [param from]; NAN for nothing.
func _height_of(seen: TriangleMesh, lies: Transform3D, from: Vector3) -> float:
	var into := lies.affine_inverse()
	var hit := seen.intersect_ray(into * from, (into.basis * Vector3.DOWN).normalized())
	return NAN if hit.is_empty() else (lies * (hit.position as Vector3)).y


func test_the_player_stands_on_what_one_sees_of_every_kind() -> void:
	_player.set_physics_process(false)
	for piece in _lying:
		var kind: String = piece[0]
		var lies: Transform3D = piece[1]
		var scan := kind.get_slice("_", 0) in ["boulder", "crag", "stump", "old"]
		var how := "scan" if scan else "bark"
		_player.global_position = lies.origin + Vector3.UP * 20.0
		await wait_physics_frames(3)
		var seen := _seen(kind)
		var box: AABB = lies * _box_of(kind)
		var above: Array[float] = []
		for i in 9:
			for k in 9:
				_player.global_position = Vector3(box.position.x + box.size.x * (i + 0.5) / 9.0, box.end.y + 1.0, box.position.z + box.size.z * (k + 0.5) / 9.0)
				var hit := _player.move_and_collide(Vector3.DOWN * (box.size.y + 2.0))
				if hit == null or hit.get_collider().get_parent() != _field.fallen or hit.get_normal().angle_to(Vector3.UP) > _player.floor_max_angle:
					continue
				var on := hit.get_position()
				# A little towards their middle, or it goes past the edge that they touch.
				var aside := (_player.global_position - on) * Vector3(1, 0, 1)
				var height := _height_of(seen, lies, on + aside.limit_length(0.02) + Vector3.UP * (3.0 if scan else STUB))
				if is_nan(height):
					continue
				above.append(on.y - height)
		var named := "%s, %.2f times as large" % [kind, lies.basis.get_scale().x]
		assert_gt(above.size(), 0, "one can stand on %s" % named)
		if above.is_empty():
			continue
		above.sort()
		assert_gt(above[0], -SINKS[how], "one does not sink into %s" % named)
		assert_lt(above[above.size() / 2], HOVERS, "nor hover over %s" % named)


func _box_of(kind: String) -> AABB:
	var piece: Node3D = (load(FallenField.PIECES % kind) as PackedScene).instantiate()
	var box: AABB = TreeField.meshes_of(piece)[0].get_aabb()
	piece.free()
	return box


func test_the_feet_are_on_a_mossy_boulder() -> void:
	var fit: FootGround = _player.find_children(FootGround.NODE, "FootGround", true, false)[0]
	var drawn := {}
	fit.modification_processed.connect(func() -> void:
		var skeleton := fit.get_skeleton()
		for bone: StringName in [&"LeftToes", &"RightToes"]:
			var ball := skeleton.find_bone(bone)
			var at := skeleton.get_global_transform_interpolated() * skeleton.get_bone_global_pose(ball).origin
			drawn[bone] = at - Vector3.UP * skeleton.get_bone_global_rest(ball).origin.y)
	for kind: String in ["boulder_b", "boulder_c", "boulder_d"]:
		var lies: Transform3D = _lying.filter(func(piece: Array) -> bool: return piece[0] == kind)[-1][1]
		var seen := _seen(kind)
		var box: AABB = lies * _box_of(kind)
		_player.velocity = Vector3.ZERO
		_player.global_position = Vector3(lies.origin.x, box.end.y + 0.1, lies.origin.z)
		await wait_physics_frames(90)
		assert_true(_player.is_on_floor(), kind)
		assert_eq(drawn.size(), 2)
		for bone: StringName in drawn:
			var foot: Vector3 = drawn[bone]
			# Where it is steep, a leg does not reach all the way down.
			assert_between(foot.y - _height_of(seen, lies, foot + Vector3.UP * 0.6), -0.04, 0.16, "the %s on %s" % [bone, kind])


func test_one_gets_away_from_beside_a_huge_boulder() -> void:
	for piece in _lying.filter(func(one: Array) -> bool: return (one[0] as String).begins_with("crag") and one[1].basis.get_scale().x > 1.0):
		var lies: Transform3D = piece[1]
		for from in 5:
			var way := Vector3.BACK.rotated(Vector3.UP, TAU * from / 5.0)
			var named := "%s from the side %d" % [piece[0], from]
			_player.velocity = Vector3.ZERO
			_player.global_position = lies.origin + way * 9.0 + Vector3.UP * 0.1
			# To where it stands, against it for a while, and back.
			_player.camera_yaw = TAU * from / 5.0
			Input.action_press(&"move_forward")
			Input.action_press(&"sprint")
			var nearest := INF
			for i in 90:
				await get_tree().physics_frame
				nearest = minf(nearest, Vector2(_player.global_position.x - lies.origin.x, _player.global_position.z - lies.origin.z).length())
			assert_gt(nearest, 1.0, "not into %s" % named)
			var beside := _player.global_position
			_player.camera_yaw += PI
			for i in 45:
				await get_tree().physics_frame
			assert_gt((_player.global_position - beside).dot(way), 2.0, "away from %s" % named)
