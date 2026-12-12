extends GutTest
## The player's movement maths, without a scene: camera-relative direction,
## the speed-to-animation choice and the facing yaw.

const WALK := 3.0
const SPRINT := 6.5


func _assert_vec_almost_eq(got: Vector3, expected: Vector3, text: String) -> void:
	assert_true(got.is_equal_approx(expected), "%s: expected %s, got %s" % [text, expected, got])


func test_forward_with_camera_looking_down_minus_z_goes_minus_z() -> void:
	_assert_vec_almost_eq(PlayerMovement.camera_relative_direction(Vector2(0, -1), 0.0),
			Vector3(0, 0, -1), "forward")
	_assert_vec_almost_eq(PlayerMovement.camera_relative_direction(Vector2(1, 0), 0.0),
			Vector3(1, 0, 0), "right")
	_assert_vec_almost_eq(PlayerMovement.camera_relative_direction(Vector2(0, 1), 0.0),
			Vector3(0, 0, 1), "back")


func test_direction_turns_with_the_camera_yaw() -> void:
	# Camera turned 90 degrees left looks down -X.
	_assert_vec_almost_eq(PlayerMovement.camera_relative_direction(Vector2(0, -1), PI / 2),
			Vector3(-1, 0, 0), "forward, yaw 90")
	_assert_vec_almost_eq(PlayerMovement.camera_relative_direction(Vector2(1, 0), PI / 2),
			Vector3(0, 0, -1), "right, yaw 90")
	# Turned around, forward is +Z.
	_assert_vec_almost_eq(PlayerMovement.camera_relative_direction(Vector2(0, -1), PI),
			Vector3(0, 0, 1), "forward, yaw 180")
	_assert_vec_almost_eq(PlayerMovement.camera_relative_direction(Vector2(0, -1), -PI / 4),
			Vector3(sqrt(0.5), 0, -sqrt(0.5)), "forward, yaw -45")


func test_diagonals_are_not_faster() -> void:
	var diagonal := PlayerMovement.camera_relative_direction(Vector2(1, -1), 0.3)
	assert_almost_eq(diagonal.length(), 1.0, 0.0001)
	assert_almost_eq(diagonal.y, 0.0, 0.0001, "the direction is horizontal")


func test_no_input_is_no_direction() -> void:
	assert_eq(PlayerMovement.camera_relative_direction(Vector2.ZERO, 1.2), Vector3.ZERO)


func test_analog_input_keeps_its_strength() -> void:
	var half := PlayerMovement.camera_relative_direction(Vector2(0, -0.5), 0.0)
	assert_almost_eq(half.length(), 0.5, 0.0001)


func test_standing_still_is_idle() -> void:
	assert_eq(PlayerMovement.animation_for_speed(0.0, WALK, SPRINT), &"idle")
	assert_eq(PlayerMovement.animation_for_speed(PlayerMovement.IDLE_SPEED - 0.01, WALK, SPRINT), &"idle")


func test_walking_speeds_walk() -> void:
	assert_eq(PlayerMovement.animation_for_speed(PlayerMovement.IDLE_SPEED, WALK, SPRINT), &"walk")
	assert_eq(PlayerMovement.animation_for_speed(WALK, WALK, SPRINT), &"walk")
	assert_eq(PlayerMovement.animation_for_speed((WALK + SPRINT) / 2 - 0.01, WALK, SPRINT), &"walk")


func test_sprinting_speeds_run() -> void:
	assert_eq(PlayerMovement.animation_for_speed((WALK + SPRINT) / 2, WALK, SPRINT), &"run")
	assert_eq(PlayerMovement.animation_for_speed(SPRINT, WALK, SPRINT), &"run")
	assert_eq(PlayerMovement.animation_for_speed(SPRINT * 2, WALK, SPRINT), &"run")


func test_chosen_animations_are_mapped() -> void:
	for speed in [0.0, WALK, SPRINT]:
		var animation := PlayerMovement.animation_for_speed(speed, WALK, SPRINT)
		assert_ne(CharacterAnimations.clip(animation), &"", "'%s' has a clip" % animation)


func test_yaw_facing_turns_plus_z_towards_the_direction() -> void:
	for direction in [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(-1, 0, 1).normalized()]:
		var turned := Vector3(0, 0, 1).rotated(Vector3.UP, PlayerMovement.yaw_facing(direction))
		_assert_vec_almost_eq(turned, direction, "facing %s" % direction)
