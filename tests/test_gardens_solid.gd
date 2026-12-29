extends "res://tests/test_wonders_solid.gd"
## What people keep in the gardens of the desert (#450; docs/design/trees-and-foliage.md, "The gardens of the desert"), as test_wonders_solid.gd has it: a rim, a jar and a fig are solid as
## one sees them. And one walks on over a bed, a ditch and all, as onto a step.


func _is_mine(kind: String) -> bool:
	return kind.begins_with(WonderField.GARDEN)


func test_one_walks_on_over_beds_and_ditches() -> void:
	for kind: String in ["garden_greens", "garden_melons", "garden_fallow", "garden_ditch"]:
		var stands: Transform3D = _standing[_standing.map(func(one: Array) -> String: return one[0]).rfind(kind)][1]
		_player.velocity = Vector3.ZERO
		_player.global_position = stands * Vector3(0.0, 0.1, 3.0)
		_player.camera_yaw = 0.7
		Input.action_press(&"move_forward")
		await wait_physics_frames(200)
		Input.action_release(&"move_forward")
		assert_lt((stands.affine_inverse() * _player.global_position).z, -1.5, "across %s" % kind)
