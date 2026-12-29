extends GutTest
## The magical trees of the Elderwood (#455; docs/design/trees-and-foliage.md, "The trees that aren't of this earth"), on a flat floor with one of each shape: the player walks
## under a striderwood between any two of its roots and out again, and through a gatetree from both sides, with the camera behaving; the trunks are solid; and at night
## the drops of a dewlight light the ground.

const PLAYER := preload("res://scenes/player/player.tscn")
const WORLD := "user://test_magical_trees"
const STRIDERS := {"striderwood": Vector3(0, 0, 0), "striderwood_long": Vector3(60, 0, 0), "striderwood_low": Vector3(120, 0, 0)}
const GATES := {"gatetree": Vector3(0, 0, 90), "gatetree_high": Vector3(60, 0, 90), "gatetree_low": Vector3(120, 0, 90)}
const DEWLIGHTS := {"dewlight": Vector3(240, 0, 0), "dewlight_twin": Vector3(248, 0, 0)}
## The game runs so many times faster than the clock.
const FASTER := 4

var _ticks := Engine.physics_ticks_per_second
var _field: TreeField
var _player: Player


func before_all() -> void:
	Engine.physics_ticks_per_second = _ticks * FASTER
	Engine.time_scale = FASTER
	var trees := {}
	for some: Dictionary in [STRIDERS, GATES, DEWLIGHTS]:
		for shape: String in some:
			trees[shape] = [some[shape]]
	SmallForest.write(WORLD, trees)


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
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")


## Runs from [param from] towards [param to] until the player is there, or for so many steps more than that takes. Returns how far from there the player then is, and how often there was wood
## between the player and the camera.
func _walk(from: Vector3, to: Vector3) -> Vector2:
	_player.global_position = from + Vector3.UP * 0.05
	_player.velocity = Vector3.ZERO
	var way := to - from
	_player.camera_yaw = atan2(-way.x, -way.z)
	await wait_physics_frames(3)
	var hidden := 0
	var nearest := INF
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	for i in ceili(way.length() / 5.0 * 60.0) + 30:
		await wait_physics_frames(1)
		var camera: Camera3D = _player.get_node(^"%Camera3D")
		var query := PhysicsRayQueryParameters3D.create(_player.global_position + Vector3.UP * 1.5, camera.global_position, 0xffffffff, [_player.get_rid()])
		hidden += int(not _player.get_world_3d().direct_space_state.intersect_ray(query).is_empty())
		nearest = minf(nearest, _player.global_position.distance_to(to))
		if nearest < 0.4:
			break
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	return Vector2(nearest, hidden)


func _legs(shape: String) -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/trees/%s.json" % shape)).legs.each


func test_one_walks_under_a_striderwood_between_any_two_of_its_roots() -> void:
	for shape: String in STRIDERS:
		var middle: Vector3 = STRIDERS[shape]
		var legs := _legs(shape)
		for i in legs.size():
			var turn: float = (legs[i].turn + legs[(i + 1) % legs.size()].turn + (360.0 if i == legs.size() - 1 else 0.0)) / 2.0
			var out := middle + Vector3.BACK.rotated(Vector3.UP, deg_to_rad(turn)) * 7.5
			for ends: Array in [[out, middle], [middle, out]]:
				var got: Vector2 = await _walk(ends[0], ends[1])
				assert_lt(got.x, 0.4, "%s, at %d degrees, from %s" % [shape, turn, ends[0]])
				assert_eq(got.y, 0.0, "%s, at %d degrees: no wood between the camera and the player" % [shape, turn])
		assert_lt(_player.global_position.y, 0.2, "and not up its roots")


func test_one_walks_through_a_gatetree_from_both_sides() -> void:
	for shape: String in GATES:
		var middle: Vector3 = GATES[shape]
		# Also for one who doesn't aim well.
		for aside: float in [0.0, -0.8, 0.8]:
			for from: float in [6.0, -6.0]:
				var got: Vector2 = await _walk(middle + Vector3(aside, 0, from), middle + Vector3(aside, 0, -from))
				assert_lt(got.x, 0.8, "%s, %s m aside, from %s" % [shape, aside, from])
				assert_eq(got.y, 0.0, "%s: no wood between the camera and the player" % shape)


func test_what_looks_solid_is() -> void:
	var all := STRIDERS.merged(GATES)
	for shape: String in all:
		var middle: Vector3 = all[shape]
		_player.global_position = middle + Vector3.UP * 0.05
		_field.solidify_near(middle)
		await wait_physics_frames(4)
		for leg: Dictionary in _legs(shape):
			var out := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(leg.turn))
			var ray := PhysicsRayQueryParameters3D.create(middle + Vector3.UP * 0.4, middle + Vector3.UP * 0.4 + out * leg.reach * 1.2, 0xffffffff, [_player.get_rid()])
			var hit := _field.get_world_3d().direct_space_state.intersect_ray(ray)
			assert_false(hit.is_empty(), "%s has a solid root at %d degrees" % [shape, leg.turn])
		# Two metres of room, and more, over the middle.
		var up := PhysicsRayQueryParameters3D.create(middle + Vector3.UP * 0.1, middle + Vector3.UP * 2.3, 0xffffffff, [_player.get_rid()])
		assert_true(_field.get_world_3d().direct_space_state.intersect_ray(up).is_empty(), shape)


func test_the_drops_of_a_dewlight_light_the_ground_at_night() -> void:
	_player.global_position = Vector3(243, 0, 6)
	await wait_physics_frames(3)
	var was := SunCycle.shown_twilight
	SunCycle.shown_twilight = 0.0
	_field.embers._process(1.0)
	var lit := _field.embers.lit()
	assert_eq(lit.size(), DEWLIGHTS.size(), "each has a light")
	for light in lit:
		assert_between(light.light_energy, 0.3, 2.0, "a little")
		assert_gt(light.light_color.b, 1.2 * light.light_color.r, "cool")
		assert_lt(light.position.y, 3.0)
	SunCycle.shown_twilight = 1.0
	_field.embers._process(1.0)
	assert_true(_field.embers.lit().all(func(light: OmniLight3D) -> bool: return light.light_energy < 0.01), "not by day")
	SunCycle.shown_twilight = was


## What glows from afar too: the drops, but not the bark of the other two.
func test_only_the_dewlight_glows() -> void:
	for shape: String in ["striderwood", "gatetree", "dewlight"]:
		var tree := (load("res://assets/trees/%s.scn" % shape) as PackedScene).instantiate()
		autofree(tree)
		var mesh := (tree.find_child("*_LOD2", true, false) as MeshInstance3D).mesh
		assert_eq(TreeField.has_drops(mesh), shape == "dewlight", shape)
		assert_eq(TreeField.glow_of(mesh) != Vector3.ZERO, shape == "dewlight", shape)
