extends GutTest
## The hollow trees of the forests (#426; docs/design/world-building.md, "Hollow trees"), on a flat floor with one of each shape: the player walks into each that
## has room for them and out again, and the camera stays out of the wood; the game knows which are near and what they have room for; and in a few of them lies
## something to gather, the same in every game.

const PLAYER := preload("res://scenes/player/player.tscn")
const WORLD := "user://test_hollow_trees"
## Shape -> where it stands, with its opening to the south; one goes into all but the last.
const SHAPES := {"oak_hollow": Vector3(0, 0, 0), "beech_hollow": Vector3(60, 0, 0), "oak_hollow_split": Vector3(120, 0, 0), "oak_hollow_broken": Vector3(180, 0, 0),
		"oak_hollow_low": Vector3(240, 0, 0)}
## Too tight for the player's body: the low one is meant to be, and the approved hollow oak at this size is not (#428).
const NOT_ENTERED := ["oak_hollow_low", "oak_hollow"]

var _field: TreeField
var _player: Player
var _finds: HollowFinds


func before_all() -> void:
	var trees := {}
	for shape: String in SHAPES:
		trees[shape] = [SHAPES[shape]]
	SmallForest.write(WORLD, trees, "small", {}, SHAPES.keys().map(func(shape: String) -> Dictionary:
		return SmallForest.hollow(shape, SHAPES[shape], shape, "small" if shape == "oak_hollow_low" else "person")))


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
	Input.action_release(&"move_back")


## Walks for so many steps. Returns how many times the camera was in the wood, or had wood between it and the player.
func _walk(action: StringName, ticks: int) -> int:
	var hidden := 0
	Input.action_press(action)
	for i in ticks:
		await wait_physics_frames(1)
		var camera: Camera3D = _player.get_node(^"%Camera3D")
		var query := PhysicsRayQueryParameters3D.create(_player.global_position + Vector3.UP * 1.5, camera.global_position, 0xffffffff, [_player.get_rid()])
		hidden += int(not _player.get_world_3d().direct_space_state.intersect_ray(query).is_empty())
	Input.action_release(action)
	return hidden


func _put(at: Vector3) -> void:
	_player.global_position = at
	_player.velocity = Vector3.ZERO
	_player.camera_yaw = 0.0
	await wait_physics_frames(3)


func test_one_walks_into_each_and_out_again_with_the_camera_behaving() -> void:
	for shape: String in SHAPES:
		if shape in NOT_ENTERED:
			continue
		var middle: Vector3 = SHAPES[shape]
		await _put(middle + Vector3(0, 0.05, 4))
		var hidden := await _walk(&"move_forward", 105)
		var came := _player.global_position - middle
		if shape == "oak_hollow_split":
			assert_lt(came.z, -1.5, "right through %s" % shape)
		else:
			assert_between(came.z, -1.3, 0.35, "into %s, up to its back" % shape)
		assert_lt(absf(came.x), 0.8, shape)
		assert_lt(came.y, 0.2, "and not up its wall")
		hidden += await _walk(&"move_back", 90)
		assert_gt(_player.global_position.z - middle.z, 2.0, "and out of %s again" % shape)
		assert_eq(hidden, 0, "%s: no wood between the camera and the player" % shape)


func test_one_does_not_get_into_a_low_one() -> void:
	await _put(SHAPES.oak_hollow_low + Vector3(0, 0.05, 4))
	await _walk(&"move_forward", 105)
	assert_between(_player.global_position.z, 0.8, 2.0, "up to its opening")
	assert_lt(_player.global_position.y, 0.2)


func test_the_game_knows_which_are_near() -> void:
	var hollows := _field.hollows
	assert_eq(hollows.all.size(), SHAPES.size())
	var ids := func(found: Array) -> Array: return found.map(func(hollow: HollowTrees.Hollow) -> String: return hollow.id)
	assert_eq(ids.call(hollows.near(Vector3(50, 9, 0), 75.0)), ["beech_hollow", "oak_hollow", "oak_hollow_split"], "the nearest first")
	assert_eq(ids.call(hollows.near(Vector3(200, 0, 0), 75.0, HollowTrees.SMALL)), ["oak_hollow_low"])
	assert_null(hollows.named("no_such_tree"))
	var one := hollows.named("beech_hollow")
	assert_eq([one.kind, one.part, one.holds, one.place], ["beech_hollow", "ancient_heart", HollowTrees.PERSON, SHAPES.beech_hollow])
	assert_almost_eq(one.looks[0], Vector3.BACK, Vector3.ONE * 0.001)
	assert_true(one.is_open_to(one.place + Vector3(0.1, 0, -0.2)), "in it")
	assert_true(one.is_open_to(one.place + Vector3(0.4, 0, 1.7)), "before it")
	assert_false(one.is_open_to(one.place + Vector3(0, 0, -1.7)), "not behind it")


func _begin_finds() -> void:
	_finds = HollowFinds.new()
	_finds.hollows = _field.hollows
	_finds.player = _player
	add_child_autofree(_finds)
	_finds.settings = {"elderwood": {"share": 1.0, "person": {"owl_feather": 1.0}, "small": {"glowcap": 1.0}}}


func test_what_lies_in_one_is_gathered_through_its_opening_only() -> void:
	_begin_finds()
	for shape: String in SHAPES:
		var small: bool = shape == "oak_hollow_low"
		await _put(SHAPES[shape] + Vector3(0, 0.05, 4))
		await _walk(&"move_forward", 75 if shape in NOT_ENTERED else 55)
		_finds.look()
		var find := _finds.finds()[shape]
		assert_eq(find.material_id, "glowcap" if small else "owl_feather")
		await wait_physics_frames(15)
		assert_eq(_player.current_interactable, find, shape)
	var find := _finds.finds()["oak_hollow_low"]
	_player.interact()
	assert_eq(_player.inventory.count_of("glowcap"), 1)
	assert_false(find.visible)
	# From behind it is out of reach.
	await _put(SHAPES.oak_hollow_broken + Vector3(0, 0.05, -1.75))
	_player.look_toward(Vector3.BACK)
	_finds.look()
	assert_false(_finds.finds()["oak_hollow_broken"].enabled, "not through the wood")

	var saved: Dictionary = JSON.parse_string(JSON.stringify(_finds.save_state()))
	assert_eq(saved.keys(), ["oak_hollow_low"])
	_finds.free()
	_begin_finds()
	_finds.load_state(saved)
	await _put(SHAPES.oak_hollow_low + Vector3(0, 0.05, 3))
	_finds.look()
	assert_false(_finds.finds()["oak_hollow_low"].is_available(), "it is still gone after loading")
	_finds.load_state({"oak_hollow_low": "yes", "other": -1})
	assert_eq(_finds.save_state().size(), 0, "what is wrong in a save is left out")


func test_most_are_empty_and_which_are_not_is_always_the_same() -> void:
	_finds = autofree(HollowFinds.new())
	var counts := {"": 0}
	for i in 1000:
		var hollow := HollowTrees.Hollow.new()
		hollow.id = "elderwood_%d_%d" % [i * 7, -i]
		hollow.forest = "elderwood"
		hollow.holds = HollowTrees.SMALL if i % 3 == 0 else HollowTrees.PERSON
		var has := _finds.material_in(hollow)
		assert_eq(_finds.material_in(hollow), has)
		counts[has] = counts.get(has, 0) + 1
	assert_between(counts[""], 700, 850, "%s" % counts)
	for id: String in counts:
		assert_true(id.is_empty() or not get_node(^"/root/WorldData").get_material(id).is_empty(), "there is a material %s" % id)
	var elsewhere := HollowTrees.Hollow.new()
	elsewhere.forest = "nowhere"
	assert_eq(_finds.material_in(elsewhere), "")
