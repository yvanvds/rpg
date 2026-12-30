extends GutTest
## The Nearly Garden (#466; docs/design/trees-and-foliage.md, "The Nearly Garden") as data/world/wonders.json lays it out, on flat ground, with the real player: each thing in it does the opposite of what it was grown for,
## the shears still cut, the labels say what they say, and one gets in, round, and out again everywhere.

const PLAYER := preload("res://scenes/player/player.tscn")
const WORLD := "user://test_nearly_garden"
const PLACE := "nearly_garden"
const FASTER := 8
## The inside of its walls, to the right and ahead.
const INSIDE := Rect2(-11.5, -8.5, 23.0, 16.5)

var _ticks := Engine.physics_ticks_per_second
var _place: Dictionary
var _field: WonderField
var _player: Player


func before_all() -> void:
	Engine.physics_ticks_per_second = _ticks * FASTER
	Engine.time_scale = FASTER
	var settings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/wonders.json"))
	_place = settings.places.filter(func(place: Dictionary) -> bool: return place.id == PLACE)[0]
	var wonders := {}
	var alive: Array = []
	var signs: Array = []
	var dry: Array = []
	for piece: Dictionary in _place.pieces:
		var stands := _stands(piece)
		wonders.get_or_add(piece.kind, []).append(stands)
		var known := piece.duplicate()
		known.at = [stands.origin.x, stands.origin.z]
		alive.append(known)
		if piece.has("signs"):
			signs.append({"id": PLACE, "at": known.at, "arms": piece.signs.arms})
		if piece.get("opens", "") == "dry":
			dry.append({"id": PLACE, "at": known.at})
	SmallRocks.write(WORLD, wonders, "small", [], "wonders")
	var path := WORLD.path_join("wonders/wonders.json")
	var facts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	facts["signs"] = signs
	facts["dry"] = dry
	facts["rests"] = [{"id": PLACE, "at": [0.0, 0.0], "ring": 0.0, "pieces": alive}]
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
	_field = WonderField.open(WORLD)
	add_child_autofree(_field)
	_field.begin_for(_player.get_node(^"%Camera3D"), null, _player)


func after_each() -> void:
	Input.action_release(&"move_forward")
	SunCycle.shown_twilight = 0.0


## As tools/worldgen/wonders.py puts it down where one looks north: ahead is -z.
static func _stands(piece: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, -deg_to_rad(piece.get("way", 0.0))).scaled(Vector3.ONE * piece.get("size", 1.0)), Vector3(piece.at[0], 0.0, -piece.at[1]))


func _of(kind: String) -> Array[RestPlant]:
	return _field.rest_plants.filter(func(plant: RestPlant) -> bool: return plant.kind == kind)


## Seconds of the game that the player walks that way.
func _walk(yaw: float, seconds: float) -> void:
	_player.camera_yaw = yaw
	Input.action_press(&"move_forward")
	await wait_physics_frames(roundi(seconds * _ticks))
	Input.action_release(&"move_forward")


func test_it_has_one_of_each_that_failed() -> void:
	assert_eq(_of("failed_lamp").size(), 1)
	assert_eq((_field.rest_plants.filter(func(plant: RestPlant) -> bool: return plant is KettleGourd)[0] as KettleGourd).boils, KettleGourd.OVER)
	assert_eq(_field.umbrellas.map(func(tree: UmbrellaTree) -> String: return tree.opens), [UmbrellaTree.DRY])
	assert_eq(_field.taps_near(Vector3.ZERO, 30.0).size(), 0, "nobody drinks bubbles")
	assert_true(_place.pieces.any(func(piece: Dictionary) -> bool: return piece.kind == "failed_water_tree"))
	assert_eq(_place.pieces.filter(func(piece: Dictionary) -> bool: return piece.kind == "unnoticed_bed").size(), 1, "and one that did not")


func test_the_lamp_shines_by_day_and_not_at_night() -> void:
	var lamp := _of("failed_lamp")[0] as DayLamp
	var light: OmniLight3D = lamp.find_children("*", "OmniLight3D", true, false)[0]
	SunCycle.shown_twilight = 1.0
	await wait_process_frames(2)
	assert_eq(lamp.lit(), 1.0)
	assert_true(light.visible)
	SunCycle.shown_twilight = 0.0
	await wait_process_frames(2)
	assert_eq(lamp.lit(), 0.0)
	assert_false(light.visible)


## Every branch points at the gate or, by its form, at the tree itself.
func test_the_signpost_knows_nothing_but_the_gate_and_itself() -> void:
	var sign_tree := _field.signposts[0]
	var gate := _of("failed_gate")[0].position - sign_tree.position
	var to_gate := rad_to_deg(Vector2(-gate.z, gate.x).angle())
	var itself := 0
	for i in sign_tree.says.size():
		var arm: Dictionary = _place.pieces.filter(func(piece: Dictionary) -> bool: return piece.has("signs"))[0].signs.arms[i]
		if arm.get("arm", "") == "signpost_arm_self":
			itself += 1
			assert_false("Gate" in sign_tree.says[i])
		else:
			assert_almost_eq(rad_to_deg(angle_difference(deg_to_rad(sign_tree.points[i]), deg_to_rad(to_gate))), 0.0, 6.0)
			assert_string_contains(sign_tree.says[i], "Gate")
	assert_gt(itself, 0)
	assert_lt(itself, sign_tree.says.size())


func test_each_plate_says_what_the_place_says_and_that_fits() -> void:
	var plates := 0
	for kind in BrassLabel.KINDS:
		for one: BrassLabel in _of(kind):
			assert_gt(one.says.size(), 0, "%s at %.1v" % [kind, one.position])
			var room: Vector2 = one._shape.get_meta(BrassLabel.SIZE)
			for label: Label3D in one.find_children("Says?", "Label3D", false, false):
				plates += 1
				var wide := label.get_aabb().size
				assert_lt(wide.x, room.x + 0.03, label.text)
				assert_lt(wide.y, room.y + 0.05, label.text)
				assert_gt(label.pixel_size * SignTree.DRAWN * SignTree.CAPITAL, 0.028, "one can read it from where one stands: %s" % label.text)
	assert_eq(plates, 9)


## The two with shears go on by themselves, from time to time; the third has none.
func test_the_hedge_still_cuts_itself() -> void:
	var with_shears := 0
	for kind: String in ["failed_hedge_a", "failed_hedge_b", "failed_hedge_c"]:
		var hedge := _of(kind)[0] as WildHedge
		if not hedge.cuts:
			hedge.snip()
			continue
		with_shears += 1
		_player.global_position = hedge.position + Vector3(0, 0.05, 4)
		await wait_until(func() -> bool: return hedge.snips > 0, WildHedge.RESTS.y + 8.0)
		assert_gt(hedge.snips, 0, kind)
		await wait_until(func() -> bool: return hedge._since < 0.0, 6.0)
		assert_almost_eq(hedge._upper.rotation.z, WildHedge.AJAR, 0.01, "and they come to rest")
	assert_eq(with_shears, 2)


## Grass grows in the old beds and over the path, but not in the one that weeds itself.
func test_only_what_nobody_noticed_is_kept() -> void:
	var lies := func(kind: String) -> bool:
		var piece: Dictionary = _place.pieces.filter(func(one: Dictionary) -> bool: return one.kind == kind)[0]
		var at := Vector2(piece.at[0], -piece.at[1])
		return _field.lying_in(Rect2(at - Vector2.ONE, Vector2.ONE * 2.0)).any(func(line: PackedVector2Array) -> bool:
			return Geometry2D.get_closest_point_to_segment(at, line[0], line[1]).distance_to(at) < line[2].x)
	assert_true(lies.call("unnoticed_bed"))
	for kind: String in ["failed_bed_a", "failed_bed_b", "failed_bed_c", "failed_path"]:
		assert_false(lies.call(kind), kind)


## In by the gate and up the path; and into the glasshouse by its door, and out.
func test_one_walks_in_and_through_the_glasshouse_door() -> void:
	_player.global_position = Vector3(0.0, 0.05, 12.0)
	await _walk(0.0, 6.5)
	assert_lt(_player.global_position.z, 4.0, "past the gate, which hangs open")
	var house: Dictionary = _place.pieces.filter(func(piece: Dictionary) -> bool: return piece.kind == "failed_glasshouse")[0]
	var door := Vector3(house.at[0] - 0.65, 0.05, -house.at[1] + 1.9)
	_player.global_position = door + Vector3(0, 0, 1.6)
	await _walk(0.0, 1.7)
	assert_lt(_player.global_position.z, door.z - 0.6, "in")
	await _walk(PI, 2.4)
	assert_gt(_player.global_position.z, door.z + 0.8, "and out")


## From wherever one can stand one gets away, at least three ways of eight; and one ends nowhere below the ground.
func test_nobody_gets_stuck() -> void:
	var chance := RandomNumberGenerator.new()
	chance.seed = 466
	var space := _player.get_world_3d().direct_space_state
	await wait_physics_frames(3)
	var body := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.36
	capsule.height = 1.7
	body.shape = capsule
	body.exclude = [_player.get_rid()]
	var tried := 0
	while tried < 60:
		var at := Vector3(chance.randf_range(INSIDE.position.x, INSIDE.end.x), 0.0, -chance.randf_range(INSIDE.position.y, INSIDE.end.y))
		body.transform.origin = at + Vector3.UP * 0.95
		if not space.intersect_shape(body, 1).is_empty():
			continue
		tried += 1
		var ways := 0
		for i in 8:
			_player.global_position = at + Vector3.UP * 0.03
			_player.velocity = Vector3.ZERO
			await _walk(TAU * i / 8.0, 0.9)
			var went := _player.global_position - at
			ways += int(Vector2(went.x, went.z).length() > 0.7)
			assert_gt(_player.global_position.y, -0.1)
			if ways == 3:
				break
		assert_gte(ways, 3, "from %.1v" % at)
