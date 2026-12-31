class_name TalkCameraVillage
extends GutTest
## The village (scenes/world/village.tscn) for the end-to-end tests of the camera of a talk
## (#314; docs/design/conversation.md, "The camera"): puts people in their places and
## measures what the camera shows. The tests are in test_talk_camera_village.gd and
## test_talk_camera_places_village.gd, two scripts so that they run side by side.

const SCENE := preload("res://scenes/world/village.tscn")
const HOUSE := preload("res://scenes/world/props/home_b.tscn")
## Someone out of the way stands here, from the square's centre.
const AWAY := Vector3(0.0, 0.0, -40.0)
const TIMEOUT := 10.0

var _village: Village
var _player: Player
var _conversation: Conversation
var _view: TalkCamera
var _rig: Camera3D
var _clock: Node
var _saved := {}
var _houses: Array[Node3D] = []
var _window_size: Vector2i
var _steps := Engine.max_physics_steps_per_frame


## On a busy machine some frames take long, and the game goes on by up to 8 physics steps in one (#395, #433). Who is
## put somewhere and waits a few steps may then talk before any frame has shown them there, and the camera comes from
## where they were. So here the game goes on by one step in a frame at most: it gets slower then, and all else stays the
## same.
func before_all() -> void:
	Engine.max_physics_steps_per_frame = 1
	_window_size = get_window().size
	get_window().size = Vector2i(1280, 720)  # Headless it is a square.
	_clock = get_tree().root.get_node("GameClock")
	_saved = {"paused": _clock.paused, "hour": _clock.hour}
	_clock.paused = true
	_clock.set_time(11.0)
	_village = SCENE.instantiate()
	_player = _village.get_node("%Player")
	_player.capture_mouse = false
	add_child(_village)
	_conversation = _village.conversation
	_conversation.provider = FakeAiProvider.new()
	add_child(_conversation.provider)
	_view = _player.talk_camera
	_rig = _player.get_node(^"%Camera3D")
	await UnwatchedWaits.navigation(self, _village, 30.0)


func after_all() -> void:
	_conversation.provider.free()
	_village.free()
	_clock.set_time(_saved.hour)
	_clock.paused = _saved.paused
	get_window().size = _window_size
	Engine.max_physics_steps_per_frame = _steps


func after_each() -> void:
	_conversation.close()
	for house in _houses:
		house.free()
	_houses.clear()
	get_node(^"/root/GameSettings").set_value("talk_camera", true)
	assert_true(await wait_until(func() -> bool: return not _view.is_active(), TIMEOUT))


func _on_ground(at: Vector3) -> Vector3:
	var place := _village.get_place_position("square") + at
	place.y = (_village.get_node("Mossbrook/Terrain") as Terrain).get_height(place.x, place.z)
	return place


func _npc(id: String) -> Npc:
	return _village.npc_spawner.get_npc(id)


func _stand(npc: Npc, at: Vector3, facing: Vector3) -> void:
	npc.global_position = _on_ground(at)
	npc.velocity = Vector3.ZERO
	npc.face(facing)
	npc.current_place = npc.wanted_place()
	npc.state = Npc.State.AT_PLACE
	npc._pause_left = INF


## Puts the NPC [param id] and the player at these places from the square's centre, facing
## each other, and everybody else away.
func _place(id: String, npc_at: Vector3, player_at: Vector3) -> void:
	for npc: Npc in _village.npc_spawner.get_npcs():
		_stand(npc, AWAY + Vector3.RIGHT * 4.0 * npc.get_index(), Vector3.BACK)
	_player.global_position = _on_ground(AWAY + Vector3.LEFT * 5.0)
	await wait_physics_frames(3)  # Or they would carry who comes to stand where they stood.
	_stand(_npc(id), npc_at, player_at - npc_at)
	_player.global_position = _on_ground(player_at)
	_player.velocity = Vector3.ZERO
	_player.look_toward(npc_at - player_at)
	await wait_physics_frames(5)


func _put_house(at: Vector3) -> void:
	var house: Node3D = HOUSE.instantiate()
	_village.add_child(house)
	house.global_position = _on_ground(at)
	_houses.append(house)


func _talk(id: String) -> void:
	assert_true(_conversation.open(_npc(id), _player))
	assert_true(await wait_until(_view.has_arrived, TIMEOUT), "it arrives")


## Where [param point] is on the screen, from -1 to 1 to the right and up.
func _on_screen(point: Vector3) -> Vector2:
	var place := _view.unproject_position(point) / get_viewport().get_visible_rect().size * 2.0 - Vector2.ONE
	return Vector2(place.x, -place.y)


## How much of the screen's height the head of [param who] takes.
func _head_size(who: Node3D) -> float:
	var ahead := -(_view.global_transform.affine_inverse() * (who.eye_position() as Vector3)).z
	return who.head_radius() / (ahead * tan(deg_to_rad(_view.fov) * 0.5))


## The angle, in degrees, at which the camera sees the face of [param who]: 0 from the front.
func _seen_from(who: Node3D) -> float:
	var way: Vector3 = _view.global_position - who.eye_position()
	return rad_to_deg(Vector2(way.x, way.z).angle_to(Vector2(who.get_facing().x, who.get_facing().z)))


## Nothing with a collider is between the camera and the face of [param who].
func _assert_free(who: Node3D, name: String) -> void:
	var query := PhysicsRayQueryParameters3D.create(who.eye_position(), _view.global_position)
	query.exclude = [_player.get_rid(), _conversation.npc.get_rid()]
	assert_eq(_view.get_world_3d().direct_space_state.intersect_ray(query), {}, "%s: nothing before the face" % name)


## Whether the panel is before the face of [param who].
func _is_covered(who: Node3D) -> bool:
	var panel: Control = _conversation.get_node("%Panel")
	var pixels: Vector2 = _view.unproject_position(who.eye_position())
	var half := _head_size(who) * get_viewport().get_visible_rect().size.y * 0.5
	return panel.get_global_rect().intersects(Rect2(pixels - Vector2(half, half) * 0.7, Vector2(half, half) * 1.4))


## The face of [param who] is in view, clear of the panel.
func _assert_face(who: Node3D, name: String) -> void:
	assert_false(_view.is_position_behind(who.eye_position()), name)
	var at := _on_screen(who.eye_position())
	assert_true(Rect2(-0.95, -0.95, 1.9, 1.9).has_point(at), "%s: on the screen (%s)" % [name, at])
	assert_false(_is_covered(who), "%s: clear of the panel" % name)
	_assert_free(who, name)


func _assert_both_faces(name: String) -> void:
	assert_eq(_view.stand.kind, TalkCamera.Kind.FACES, name)
	_assert_face(_conversation.npc, name + ", the NPC")
	_assert_face(_player, name + ", the player")
	assert_lt(absf(_seen_from(_conversation.npc)), 80.0, "%s: the NPC's face is seen" % name)
	assert_lt(absf(_seen_from(_player)), 100.0, "%s: and the player's" % name)


## Watches the camera on the screen until [param done], and returns the most it moved in a
## frame, in metres a second, and turned, in degrees a second.
##
## On a busy machine some frames take long, and the one after such a frame is short (#395). So a
## movement goes by the time of its own frame, and with one physics step in a frame at most
## (before_all) no jump is lost in a long one.
func _watch(done: Callable) -> Vector2:
	var most := Vector2.ZERO
	var before := DrawnFrames.drawn(get_viewport().get_camera_3d())
	var film := DrawnFrames.of([])
	add_child(film)
	film.start()
	var gone := 0.0
	while not done.call() and gone < TIMEOUT:
		await film.noted
		var now := DrawnFrames.drawn(get_viewport().get_camera_3d())
		most = most.max(Vector2(before.origin.distance_to(now.origin),
				rad_to_deg(before.basis.get_rotation_quaternion().angle_to(now.basis.get_rotation_quaternion())))
				/ maxf(film.seconds[-1], 1.0 / 240.0))
		before = now
		gone += film.seconds[-1]
	film.queue_free()
	return most
