extends GutTest
## What the player meets at the trees of the forests (docs/design/trees-and-foliage.md, #407): a trunk stops who walks
## into it, and the hollow oak lets them in through its opening, and no further.

const PLAYER := preload("res://scenes/player/player.tscn")
const TREES := "res://assets/trees/"
const FROM := 5.0

var _walker: CharacterBody3D


func before_each() -> void:
	_walker = CharacterBody3D.new()
	# The body of the player itself: a capsule gets under an arch that stops its flat top (#428).
	var player: Node = PLAYER.instantiate()
	var body: CollisionShape3D = player.get_node(^"CollisionShape3D")
	var shape := CollisionShape3D.new()
	shape.shape = body.shape
	# Off the ground, for this one goes straight on, where the player walks up over the flat tip of a root.
	shape.position = body.position + Vector3.UP * 0.15
	player.free()
	_walker.add_child(shape)
	add_child_autofree(_walker)


## How far from the middle of the trunk of [param id] one comes who walks at it from [param way], where it stands that [param size].
func _nearest(id: String, way: Vector3, size := 1.0) -> float:
	var tree := (load(TREES + id + ".scn") as PackedScene).instantiate() as Node3D
	tree.scale = Vector3.ONE * size
	add_child_autofree(tree)
	await wait_physics_frames(2)
	_walker.global_position = way * FROM
	var hit := _walker.move_and_collide(-way * FROM)
	return _walker.global_position.length() if hit != null else 0.0


## How far from the middle one sees the bark of [param id] reach on that side, as high as a walker can bump into it.
func _wood_towards(id: String, way: Vector3) -> float:
	var tree := (load(TREES + id + ".scn") as PackedScene).instantiate()
	var bark := TreeField.meshes_of(tree)[0].surface_get_arrays(0)
	tree.free()
	var places: PackedVector3Array = bark[Mesh.ARRAY_VERTEX]
	var corners: PackedInt32Array = bark[Mesh.ARRAY_INDEX]
	var aside := way.cross(Vector3.UP)
	var reach := 0.0
	for i in range(0, corners.size(), 3):
		var one := places[corners[i]]
		if one.y > 2.0 or one.length() > 7.0:
			continue
		for high: float in [0.1, 0.25, 0.4]:
			for side: float in [-0.2, 0.0, 0.2]:
				var hit: Variant = Geometry3D.ray_intersects_triangle(way * 9.0 + aside * side + Vector3.UP * high, -way, one, places[corners[i + 1]], places[corners[i + 2]])
				if hit != null:
					reach = maxf(reach, way.dot(hit))
	return reach


func test_a_trunk_stops_the_player() -> void:
	for id: String in ["beech_tall", "birch"]:
		var nearest := await _nearest(id, Vector3.BACK)
		assert_between(nearest, 0.35, 2.0, id)


func test_one_can_go_into_the_hollow_oak_only_through_its_opening() -> void:
	var sizes: Array = (JSON.parse_string(FileAccess.get_file_as_string("res://data/world/forests.json")) as Dictionary).kinds.oak_hollow.size
	for size: float in [sizes[0], 1.0, sizes[1], 1.3]:
		assert_lt(await _nearest("oak_hollow", Vector3.BACK, size), 0.3, "through the opening, up to its middle, at size %s" % size)
		assert_gt(await _nearest("oak_hollow", Vector3.FORWARD, size), 1.0, "not through the back, at size %s" % size)


## The grove of the Northfirs (#411): its branches reach the ground, but one goes under them up to the trunk.
func test_the_nine_winter_mothers_stand_in_their_grove_and_one_goes_up_to_their_trunk() -> void:
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/layout.json"))
	var grove: Dictionary = layout.settlements.filter(func(place: Dictionary) -> bool: return place.id == "winter_mothers")[0]
	var forests: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/forests.json"))
	var mothers: Array = forests.forests.northfirs.named.filter(func(tree: Dictionary) -> bool: return tree.id.begins_with("winter_mother"))
	assert_eq(mothers.size(), 9)
	var kinds := {}
	for mother: Dictionary in mothers:
		kinds[mother.kind] = true
		var at := Vector2(mother.at[0], mother.at[1])
		assert_lt(at.distance_to(Vector2(grove.at[0], grove.at[1])), grove.radius, mother.id)
		for other: Dictionary in mothers:
			assert_true(other == mother or at.distance_to(Vector2(other.at[0], other.at[1])) > 30.0, "%s has room round it" % mother.id)
	assert_eq(kinds.size(), 3, "of three shapes")
	for kind: String in kinds:
		var nearest := await _nearest(kind, Vector3.BACK)
		# Its roots spread over the ground; the walker is 0.6 m wide.
		var wood := _wood_towards(kind, Vector3.BACK)
		assert_between(nearest, wood - 0.1, wood + 0.4, "%s: up to its wood, and not through it" % kind)
