extends GutTest
## What the player meets at the trees of the Elderwood (docs/design/trees-and-foliage.md, #407): a trunk stops who walks
## into it, and the hollow oak lets them in through its opening, and no further.

const TREES := "res://assets/trees/"
const FROM := 5.0

var _walker: CharacterBody3D


func before_each() -> void:
	_walker = CharacterBody3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.8
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	shape.position.y = 0.95
	_walker.add_child(shape)
	add_child_autofree(_walker)


## How far from the middle of the trunk of [param id] one comes who walks at it from [param way].
func _nearest(id: String, way: Vector3) -> float:
	var tree := (load(TREES + id + ".scn") as PackedScene).instantiate() as Node3D
	add_child_autofree(tree)
	await wait_physics_frames(2)
	_walker.global_position = way * FROM
	var hit := _walker.move_and_collide(-way * FROM)
	return _walker.global_position.length() if hit != null else 0.0


func test_a_trunk_stops_the_player() -> void:
	for id: String in ["beech_tall", "birch"]:
		var nearest := await _nearest(id, Vector3.BACK)
		assert_between(nearest, 0.35, 2.0, id)


func test_one_can_go_into_the_hollow_oak_only_through_its_opening() -> void:
	assert_lt(await _nearest("oak_hollow", Vector3.BACK), 0.3, "through the opening, up to its middle")
	assert_gt(await _nearest("oak_hollow", Vector3.FORWARD), 1.0, "not through the back")
