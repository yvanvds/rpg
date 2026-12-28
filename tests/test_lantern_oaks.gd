extends GutTest
## The lantern oaks of the Southwood (#413; docs/design/trees-and-foliage.md, "The trees of the Southwood"): their moss glows, near by, from afar and on the ground
## round their foot, each kind of tree in its own colour; and they are solid as they are drawn, for the real player.

const PLAYER := preload("res://scenes/player/player.tscn")
const WORLD := "user://test_lantern_oaks"
const FASTER := 3
const SIDES := 6
## Where one of each kind stands that is solid as it is drawn.
const STAND: Dictionary[String, Vector3] = {
	"lantern_oak": Vector3(0, 0, 0), "lantern_oak_low": Vector3(200, 0, 0), "oak_spreading": Vector3(400, 0, 0), "pine_windbent": Vector3(600, 0, 0), "lantern_oak_hollow": Vector3(800, 0, 0),
}

var _ticks := Engine.physics_ticks_per_second
var _field: TreeField
var _player: Player


func before_all() -> void:
	Engine.physics_ticks_per_second = _ticks * FASTER
	Engine.time_scale = FASTER
	var trees := {"emberroot": [Vector3(30, 0, 0)]}
	for kind in STAND:
		trees[kind] = [STAND[kind]]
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


func _mesh(kind: String) -> Mesh:
	var tree: Node3D = (load(TreeField.TREES % kind) as PackedScene).instantiate()
	var mesh := TreeField.meshes_of(tree)[0]
	tree.free()
	return mesh


## Has the player walk towards [param goal] for so many ticks.
func _walk_to(goal: Vector3, ticks: int) -> void:
	Input.action_press(&"move_forward")
	for i in ticks:
		var way := goal - _player.global_position
		_player.camera_yaw = atan2(-way.x, -way.z)
		await get_tree().physics_frame
	Input.action_release(&"move_forward")


func test_the_moss_of_a_lantern_oak_glows_green_and_shows_by_day() -> void:
	for kind: String in ["lantern_oak", "lantern_oak_low", "lantern_oak_hollow"]:
		var mesh := _mesh(kind)
		var light := TreeField.glow_of(mesh)
		assert_gt(light.y, 1.2 * light.x, "%s glows green" % kind)
		assert_gt(light.x, light.z, "and not blue")
		assert_true(TreeField.is_mossy(mesh), "from afar its bark is green by day")
	assert_false(TreeField.is_mossy(_mesh("emberroot")), "an ember is no moss")
	assert_eq(TreeField.glow_of(_mesh("oak_spreading")), Vector3.ZERO, "an ordinary oak doesn't glow")


func test_each_kind_lights_its_foot_in_its_own_colour() -> void:
	var camera := Camera3D.new()
	add_child_autofree(camera)
	camera.position = Vector3(10, 2, 0)
	_field.set_camera(camera)
	_field.embers._process(1.0)
	var lit := _field.embers.lit()
	assert_eq(lit.size(), 2, "the oak and the emberroot")
	assert_eq([lit[0].position.x, lit[1].position.x], [0.0, 30.0], "the nearest first")
	assert_gt(lit[0].light_color.g, 1.1 * lit[0].light_color.r, "green round the lantern oak")
	assert_gt(lit[1].light_color.r, 1.1 * lit[1].light_color.g, "and warm round the emberroot")
	assert_gt(lit[0].light_energy, 1.0, "at night")
	SunCycle.shown_twilight = 1.0
	_field.embers._process(0.1)
	SunCycle.shown_twilight = 0.0
	assert_almost_eq(lit[0].light_energy, 0.0, 0.001, "by day the light of the moss colours nobody")


func test_they_are_solid_as_they_are_drawn() -> void:
	for kind: String in ["lantern_oak", "lantern_oak_low", "oak_spreading", "pine_windbent"]:
		assert_true(TreeField.is_as_drawn(kind), kind)
		var seen := _mesh(kind).generate_triangle_mesh()
		for side in SIDES:
			var way := Vector3.BACK.rotated(Vector3.UP, TAU * side / SIDES)
			_player.velocity = Vector3.ZERO
			_player.global_position = STAND[kind] + way * 5.0 + Vector3.UP * 0.1
			await _walk_to(STAND[kind], 150)
			var stops := _player.global_position - STAND[kind]
			var toward := Vector3(-stops.x, 0, -stops.z).normalized()
			var nearest := INF
			for height: float in [0.1, 0.3, 0.6, 1.0, 1.5]:
				for aside: float in [-0.3, 0.0, 0.3]:
					var from := Vector3(stops.x, stops.y + height, stops.z) + toward.cross(Vector3.UP) * aside
					var hit := seen.intersect_ray(from - toward * 0.05, toward)
					if not hit.is_empty():
						nearest = minf(nearest, from.distance_to(hit.position))
			assert_lt(nearest, 0.75, "%s, side %d: up to the bark that one sees, at %.1f m" % [kind, side, Vector2(stops.x, stops.z).length()])
			assert_gt(Vector2(stops.x, stops.z).length(), 0.25, "%s, side %d: and not into it" % [kind, side])


## Its opening looks where the species says: to the south, at 0 degrees round the trunk.
func test_one_can_stand_in_the_hollow_one() -> void:
	var facing := deg_to_rad(float((JSON.parse_string(FileAccess.get_file_as_string(TreeField.SPECIES % "lantern_oak_hollow")) as Dictionary).hollow.facing))
	var out_ := Vector3.BACK.rotated(Vector3.UP, facing)
	var nearest := {}
	for turned: float in [0.0, PI]:
		_player.velocity = Vector3.ZERO
		_player.global_position = STAND.lantern_oak_hollow + out_.rotated(Vector3.UP, turned) * 4.5 + Vector3.UP * 0.1
		await _walk_to(STAND.lantern_oak_hollow, 180)
		nearest[turned] = Vector2(_player.global_position.x - STAND.lantern_oak_hollow.x, _player.global_position.z).length()
	assert_lt(nearest[0.0], 0.6, "one walks into it: %s" % nearest)
	assert_gt(nearest[PI], 1.0, "and not through its back: %s" % nearest)
