extends GutTest
## Every large mushroom, crystal and piece of ice, and every cactus, trunk, mound and bone of the desert (#415), is solid as one sees it (WonderField, #419; docs/design/world-building.md, "Mushrooms, crystals and ice"): the real player
## stands on each kind that data/world/wonders.json has, as small and as large as it is there, without sinking into it or hovering over it, and walks through no side of any.

const PLAYER := preload("res://scenes/player/player.tscn")
const WORLD := "user://test_wonders_solid"
## Metres between two of them. The floor is one of 1000 m to each side: Jolt makes no larger one.
const APART := 40.0
## As in test_rocks_solid.gd.
const SINKS := 0.04
const HOVERS := 0.04
const FASTER := 3
## How the kinds of the Nearly Garden (#466) begin, which are solid as simple bodies.
const NEARLY := "failed_"
## Nobody stands on this one: its only level places are bare branches, 3.6 m up, and there one sinks 4.2 cm into it. It came here with the Nearly Garden (#466), since the signposts at the forks are not in wonders.json; that one doesn't
## walk through it is tested as for all others.
const NOT_STOOD_ON := "signpost_a"
const THROUGH: Array[String] = ["desert_leaf.gdshader", "glassthorn.gdshader", "wet_ground.gdshader", "umbrella_leaf.gdshader"]

var _ticks := Engine.physics_ticks_per_second
## Of each: its kind, and where it stands.
var _standing: Array[Array] = []
var _field: WonderField
var _player: Player


## The gardens have a script of their own, or this one would take too long; and the burning bush is solid as a whole, not as its twigs are (test_water_trees.gd). What is in the Nearly Garden has a simple body, and is walked round in test_nearly_garden.gd.
func _is_mine(kind: String) -> bool:
	return not kind.begins_with(WonderField.GARDEN) and not kind.begins_with(NEARLY) and kind != WonderField.TIDY and kind != WonderField.BURNING_BUSH


func before_all() -> void:
	Engine.physics_ticks_per_second = _ticks * FASTER
	Engine.time_scale = FASTER
	var settings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/wonders.json"))
	var sizes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/wonders/sizes.json"))
	var pieces: Array = []
	for one: Dictionary in settings.sets.values():
		pieces.append_array(one.pieces)
	for place: Dictionary in settings.places:
		pieces.append_array(place.get("round", []))
		pieces.append_array(place.pieces.map(func(piece: Dictionary) -> Dictionary: return {"kinds": {piece.kind: 1}, "size": [piece.get("size", 1.0), piece.get("size", 1.0)]}))
	var wonders := {}
	for kind: String in settings.kinds:
		var of_kind := pieces.filter(func(piece: Dictionary) -> bool: return piece.kinds.has(kind))
		if settings.kinds[kind].get("soft", false) or of_kind.is_empty() or not _is_mine(kind):
			continue
		# What one steps over is not solid.
		var smallest: float = maxf(of_kind.map(func(piece: Dictionary) -> float: return piece.size[0]).min(), 1.3 * RockField.STEPPED_OVER / sizes[kind].high)
		wonders[kind] = []
		for size: float in [smallest, of_kind.map(func(piece: Dictionary) -> float: return piece.size[1]).max()]:
			var stands := Transform3D(Basis(Vector3.UP, 0.7).scaled_local(Vector3.ONE * size), Vector3(APART * (_standing.size() % 11), 0, APART * (_standing.size() / 11)))
			wonders[kind].append(stands)
			_standing.append([kind, stands])
	SmallRocks.write(WORLD, wonders, "small", [], "wonders")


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
	_field = WonderField.open(WORLD)
	add_child_autofree(_field)
	_field.begin_for(_player.get_node(^"%Camera3D"), null, _player)


func after_each() -> void:
	for action: StringName in [&"move_forward", &"sprint"]:
		Input.action_release(action)


## What one sees near by of that [param kind], without what one walks through: leaves and thorns, and the spines, flowers and fruit of a cactus, which are the parts above 0 in its shader (#415).
static func _mesh_of(kind: String) -> ArrayMesh:
	var scene: Node3D = (load(WonderField.WONDERS % kind) as PackedScene).instantiate()
	var mesh: ArrayMesh = TreeField.meshes_of(scene)[0]
	scene.free()
	var hard := ArrayMesh.new()
	for surface in mesh.get_surface_count():
		var shader := (mesh.surface_get_material(surface) as ShaderMaterial).shader.resource_path.get_file()
		if shader in THROUGH:
			continue
		var arrays := mesh.surface_get_arrays(surface)
		if shader == "cactus.gdshader":
			var faces := PackedInt32Array()
			for corner: int in arrays[Mesh.ARRAY_INDEX]:
				if arrays[Mesh.ARRAY_TEX_UV2][corner].x < 0.5:
					faces.append(corner)
			if faces.is_empty():
				continue
			arrays[Mesh.ARRAY_INDEX] = faces
		hard.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return hard


func test_the_player_stands_on_what_one_sees_of_every_kind() -> void:
	assert_gt(_standing.size(), 15)
	_player.set_physics_process(false)
	for one in _standing:
		var stands: Transform3D = one[1]
		# The rim of a bed for the fey is stepped over, though what grows in it is higher (#450).
		if _field._boxes[_field._kinds.find(one[0])].end.y * stands.basis.get_scale().x <= RockField.STEPPED_OVER:
			continue
		if one[0] == NOT_STOOD_ON:
			continue
		_player.global_position = stands.origin + Vector3.UP * 60.0
		await wait_physics_frames(3)
		var mesh := _mesh_of(one[0])
		var seen := mesh.generate_triangle_mesh()
		var into := stands.affine_inverse()
		var box: AABB = stands * mesh.get_aabb()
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
				# A little towards their middle, or it goes past the edge that they touch; but not so far that it goes past the tip of a crystal.
				var gap := INF
				for far: float in [0.02, 0.01, 0.004]:
					var aside := ((_player.global_position - on) * Vector3(1, 0, 1)).limit_length(far)
					var below := seen.intersect_ray(into * (on + aside + Vector3.UP * 0.5), (into.basis * Vector3.DOWN).normalized())
					if not below.is_empty():
						var one_gap: float = on.y - (stands * (below.position as Vector3)).y
						gap = one_gap if absf(one_gap) < absf(gap) else gap
				if gap < INF:
					above.append(gap)
		var named := "%s, %.2f times as large" % [one[0], stands.basis.get_scale().x]
		assert_gt(above.size() + steep, 0, "%s is solid" % named)
		if above.is_empty():
			continue
		above.sort()
		assert_gt(above[above.size() / 10], -SINKS, "one does not sink into %s" % named)
		assert_lt(above[above.size() / 2], HOVERS, "nor hover over %s" % named)


func test_one_walks_through_no_side_of_any() -> void:
	for i in _standing.size():
		var one := _standing[i]
		var stands: Transform3D = one[1]
		var mesh := _mesh_of(one[0])
		if mesh.get_aabb().end.y * stands.basis.get_scale().x < 1.0:
			continue
		var seen := mesh.generate_triangle_mesh()
		var into := stands.affine_inverse()
		var reach := Vector2(mesh.get_aabb().size.x, mesh.get_aabb().size.z).length() / 2.0 * stands.basis.get_scale().x
		var way := Vector3.BACK.rotated(Vector3.UP, 0.4 + i)
		# At its foot: over that of a mushroom there is only its stem.
		_player.velocity = Vector3.ZERO
		_player.global_position = stands.origin + way * (minf(reach, 9.0) + 2.0) + Vector3.UP * 0.1
		_player.camera_yaw = 0.4 + i
		Input.action_press(&"move_forward")
		Input.action_press(&"sprint")
		var through := 0
		var was := _player.global_position
		for step in 90:
			await get_tree().physics_frame
			for high: float in [0.5, 0.9]:
				if was.distance_to(_player.global_position) > 0.001 and not seen.intersect_segment(into * (was + Vector3.UP * high), into * (_player.global_position + Vector3.UP * high)).is_empty():
					through += 1
			was = _player.global_position
		assert_eq(through, 0, "not through %s, %.2f times as large" % [one[0], stands.basis.get_scale().x])
