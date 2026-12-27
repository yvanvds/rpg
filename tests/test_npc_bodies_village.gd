extends GutTest
## End-to-end: the NPCs on the base-body system in the village (#41;
## scenes/world/village.tscn; docs/design/npcs.md, "NPCs in the village").
##
## - Marta, Elowen, Brannoc and Fizzwick stand in the village on their own baked
##   base bodies, in their gear. Their heights follow their sheets: Elowen, a
##   tall elf, is the tallest, then come Marta and Brannoc, a dwarf, and
##   Fizzwick, a gnome (#384), is the shortest.
## - Brannoc holds his smith's hammer in his right hand (#69), carried
##   pointing down along the leg, clear of his body, standing in the line-up
##   and walking through the village: the hammer's head stays below his hand
##   and never points across the front of his hips. Marta carries no weapon.
## - Elowen holds her leaf-carved staff in her right hand (#70), upright
##   like a walking staff, clear of her body, standing in the line-up and
##   walking through the village: its lowest point never goes below the
##   ground under her feet.
## - A base-body NPC's walk plays at the speed that keeps its feet on the
##   ground for its legs (CharacterAnimations.ground_speed_on): Brannoc's
##   short legs step faster than Elowen's long ones.
## - A base-body NPC moves at its sheet's speeds times the square root of
##   its leg length next to the base body's (#103), the player's rule
##   (#51): Brannoc walks slower than Marta, Elowen faster, and Fizzwick
##   slowest of all; walking through the village, Brannoc keeps to his.
## - The feet of an NPC can leave tracks (Footfalls, #335):
##   left and right in turns, pointing where it goes.
## - Talking to each opens the conversation with the NPC's own portrait,
##   rendered from its new body (tools/render_npc_portraits.gd).
##
## Run with a display (xvfb-run at 1920×1080, not --headless) to also save
## user://screenshots/npc_bodies_*.png: the four in the square, Elowen
## standing and walking with her staff, Brannoc walking with his hammer,
## and a conversation close-up with each.

const SCENE := preload("res://scenes/world/village.tscn")
const TIMEOUT := 30.0
const BASE_BODY_NPCS: Array[String] = ["marta", "elowen", "brannoc", "fizzwick"]
## Where each stands in the line-up, in metres to the side of the square's
## centre: shortest to tallest, Fizzwick at the end.
const LINE_UP := {"brannoc": -1.8, "marta": -0.6, "elowen": 0.6, "fizzwick": 1.8}
## The fist holds the handle: the hand's own faces are not checked.
const HOLDING_ZONES: PackedStringArray = ["hands"]
## How many moments of a walk the weapon is checked at.
const WALK_SAMPLES := 12

var _village: Village
var _player: Player
var _spawner: NpcSpawner
var _conversation: Conversation
var _fake: FakeAiProvider
var _clock: Node
var _saved := {}
var _camera: Camera3D


func before_all() -> void:
	_clock = get_tree().root.get_node("GameClock")
	_saved = {"paused": _clock.paused, "hour": _clock.hour}
	_clock.paused = true
	_clock.set_time(11.0)
	_village = SCENE.instantiate()
	_player = _village.get_node("%Player")
	_player.capture_mouse = false
	add_child(_village)
	_spawner = _village.get_node("Npcs")
	_conversation = _village.conversation
	_fake = FakeAiProvider.new()
	add_child(_fake)
	_conversation.provider = _fake
	await UnwatchedWaits.navigation(self, _village, TIMEOUT)


func after_all() -> void:
	_village.free()
	_fake.free()
	_clock.set_time(_saved.hour)
	_clock.paused = _saved.paused


func after_each() -> void:
	_conversation.close()
	if _camera != null:
		_camera.queue_free()
		_camera = null
	_player.get_node("%Camera3D").current = true
	for npc in _spawner.get_npcs():
		npc.set_physics_process(true)


func _terrain() -> Terrain:
	return _village.get_node("Mossbrook/Terrain")


## The horizontal direction towards the sun.
func _sun_facing() -> Vector3:
	var sun: DirectionalLight3D = _village.find_child("Sun", true, false)
	var facing := sun.global_basis.z
	facing.y = 0.0
	return facing.normalized() if facing.length() > 0.1 else Vector3.BACK


## Where [param npc]'s head bone is, in metres above its feet.
func _head_height(npc: Npc) -> float:
	var skeleton: Skeleton3D = npc.get_node("Visual/Model").find_children("*", "Skeleton3D", true, false)[0]
	var bone := skeleton.find_bone(CharacterGear.HEAD_BONE)
	if bone < 0:
		bone = skeleton.find_bone("head")
	return (skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin).y - npc.global_position.y


## Stands the four NPCs in a line in the open by the square, facing the
## sun, held still (their schedules paused), and the player out of the way.
func _line_up() -> Vector3:
	var facing := _sun_facing()
	var side := facing.cross(Vector3.UP).normalized()
	var centre := _village.get_place_position("square") + facing * 4.0
	for id: String in LINE_UP:
		var npc := _spawner.get_npc(id)
		npc.set_physics_process(false)
		var at: Vector3 = centre + side * float(LINE_UP[id])
		at.y = _terrain().get_height(at.x, at.z)
		npc.global_position = at
		npc.velocity = Vector3.ZERO
		npc.face(facing)
	_player.global_position = centre - facing * 6.0 + Vector3.UP * 0.3
	_player.velocity = Vector3.ZERO
	await wait_physics_frames(10)
	return centre


func test_the_four_stand_on_their_base_bodies() -> void:
	var centre := await _line_up()
	for id in BASE_BODY_NPCS:
		var npc := _spawner.get_npc(id)
		var model := npc.get_node("Visual/Model")
		assert_true(NpcBody.is_base_body(model), "%s is on the base body" % id)
		assert_true(CharacterAppearance.is_baked(model), "%s is baked" % id)
		assert_true(CharacterGear.worn(model).has("chest"), "%s wears a chest piece" % id)
		assert_true(model.is_visible_in_tree(), "%s is shown" % id)
		assert_eq(CharacterAnimations.find_player(model).current_animation, "base_body/Idle",
				"%s stands in the relaxed idle (#109)" % id)
	assert_eq(CharacterGear.worn(_spawner.get_npc("marta").get_node("Visual/Model")).get("head"),
			GearPiece.find("headscarf"), "Marta in her headscarf")
	assert_eq(CharacterGear.worn(_spawner.get_npc("brannoc").get_node("Visual/Model")).get("weapon"),
			GearPiece.find("hammer"), "Brannoc with his hammer")
	assert_false(CharacterGear.worn(_spawner.get_npc("marta").get_node("Visual/Model")).has("weapon"),
			"Marta carries no weapon")
	assert_eq(CharacterGear.worn(_spawner.get_npc("elowen").get_node("Visual/Model")).get("weapon"),
			GearPiece.find("staff"), "Elowen with her staff")
	# Standing, he carries it pointing down and forwards, clear of the body.
	var brannoc_model: Node3D = _spawner.get_npc("brannoc").get_node("Visual/Model")
	var hits: Dictionary = await GearClipping.weapon_through(brannoc_model, HOLDING_ZONES)
	assert_eq(hits, {}, "standing, the hammer is clear of Brannoc's body")
	assert_lt(GearClipping.last_weapon_axis.y, -0.5, "carried pointing down")
	assert_gt(GearClipping.last_weapon_axis.z, 0.3, "and forwards")
	assert_gt(GearClipping.last_weapon_low, 0.02, "above the ground")
	# Standing, she holds her staff upright beside her, its foot just off
	# the ground.
	var elowen_model: Node3D = _spawner.get_npc("elowen").get_node("Visual/Model")
	hits = await GearClipping.weapon_through(elowen_model, HOLDING_ZONES)
	assert_eq(hits, {}, "standing, the staff is clear of Elowen's body")
	assert_gt(GearClipping.last_weapon_axis.y, 0.95, "held upright")
	assert_between(GearClipping.last_weapon_low, 0.0, CharacterGear.UPRIGHT_CLEARANCE + 0.01,
			"its foot just off the ground")
	var fizzwick := _spawner.get_npc("fizzwick")
	assert_eq([fizzwick.appearance.race, fizzwick.appearance.hair], ["gnome", "hair_wild_mane"], "Fizzwick is a gnome, with wild hair")
	assert_almost_eq(CharacterAppearance.crown_of(fizzwick.get_node("Visual/Model")), 0.9, 0.06, "and of a gnome's height")
	var room: CapsuleShape3D = (fizzwick.get_node("CollisionShape3D") as CollisionShape3D).shape
	assert_lt(room.height, 1.1, "he takes no more room than that")
	assert_eq(((_spawner.get_npc("elowen").get_node("CollisionShape3D") as CollisionShape3D).shape as CapsuleShape3D).height, 2.0)

	var heights := {}
	for id in BASE_BODY_NPCS:
		heights[id] = _head_height(_spawner.get_npc(id))
	gut.p("head heights: %s" % heights)
	assert_gt(heights.elowen, heights.marta, "Elowen, a tall elf, stands taller than Marta")
	assert_lt(heights.brannoc, heights.marta - 0.2, "Brannoc, a dwarf, is much shorter than Marta")
	assert_lt(heights.fizzwick, heights.brannoc - 0.2, "Fizzwick, a gnome, is much shorter still")
	for id in BASE_BODY_NPCS:
		var npc := _spawner.get_npc(id)
		var over: float = npc.nameplate.global_position.y - npc.global_position.y - heights[id]
		assert_between(over, 0.3, 0.8, "%s's nameplate floats just over the head, at its height" % id)

	if _camera == null:
		_camera = Camera3D.new()
		_camera.fov = 40.0
		_village.add_child(_camera)
	var facing := _sun_facing()
	_camera.global_position = centre + facing.rotated(Vector3.UP, deg_to_rad(-15.0)) * 6.0 + Vector3.UP * 1.3
	_camera.look_at(centre + Vector3.UP * 0.9)
	_camera.current = true
	await _shot("line_up")
	# Elowen and her staff, from her front right.
	var elowen := _spawner.get_npc("elowen")
	var right := facing.cross(Vector3.UP).normalized()
	_camera.global_position = elowen.global_position + facing * 2.6 + right * 0.9 + Vector3.UP * 1.2
	_camera.look_at(elowen.global_position + Vector3.UP * 0.95)
	await _shot("elowen_standing")


func test_a_base_body_npc_walks_at_the_pace_of_its_legs() -> void:
	var brannoc := _spawner.get_npc("brannoc")
	var elowen := _spawner.get_npc("elowen")
	var speed := brannoc.walk_speed
	assert_gt(brannoc.animation_speed_scale(&"walk", speed), elowen.animation_speed_scale(&"walk", speed),
			"the dwarf's short legs step faster")
	assert_eq(brannoc.animation_speed_scale(&"idle", 0.0), 1.0)
	assert_gt(brannoc.animation_speed_scale(&"walk", brannoc.body_walk_speed()),
			elowen.animation_speed_scale(&"walk", elowen.body_walk_speed()),
			"at their own speeds, the dwarf still steps a little faster")


func test_a_base_body_npc_moves_at_the_speed_of_its_legs() -> void:
	var scales := {}
	for id: String in BASE_BODY_NPCS:
		var npc := _spawner.get_npc(id)
		var model: Node3D = npc.get_node("Visual/Model")
		var length := CharacterAppearance.leg_length_scale(model)
		assert_almost_eq(npc.body_speed_scale(), sqrt(length), 0.0001,
				"%s moves at the square root of its leg length (%.3f)" % [id, length])
		assert_almost_eq(npc.body_walk_speed(), npc.walk_speed * npc.body_speed_scale(), 0.0001, id)
		assert_almost_eq(npc.body_wander_speed(), npc.wander_speed * npc.body_speed_scale(), 0.0001, id)
		scales[id] = npc.body_speed_scale()
	gut.p("speed scales: %s" % scales)
	assert_lt(scales.brannoc, 0.95, "Brannoc, a dwarf, walks slower than the base body")
	assert_lt(scales.brannoc, scales.marta, "Brannoc walks slower than Marta")
	assert_gt(scales.elowen, scales.marta, "Elowen, a tall elf, walks faster than Marta")
	assert_lt(scales.fizzwick, scales.brannoc, "and Fizzwick, on a gnome's legs, slowest of all")


func test_a_conversation_with_each_shows_its_own_portrait() -> void:
	# Each at its own spawn, held still, and talked to there.
	for npc in _spawner.get_npcs():
		npc.set_physics_process(false)
		npc.global_position = _village.get_npc_spawn(npc.npc_id).global_position
		npc.velocity = Vector3.ZERO
	for id: String in BASE_BODY_NPCS:
		var npc := _spawner.get_npc(id)
		var facing := _sun_facing()
		var at := npc.global_position
		npc.face(facing)
		_player.global_position = at + facing * 1.4 + Vector3.UP * 0.3
		_player.velocity = Vector3.ZERO
		_player.look_toward(-facing)
		await wait_physics_frames(10)
		assert_true(_conversation.open(npc, _player), "the conversation with %s opens" % id)
		var porthole: BvPorthole = _conversation.get_node("%Porthole")
		assert_eq(porthole.texture.resource_path, NpcPortrait.path_for(id), "%s's own portrait" % id)
		_player.zoom(-10.0)
		await _shot("talk_" + id)
		_conversation.close()
	_player.zoom(2.0)


## Last but one: it sends Elowen off and the player away, which the line-up
## and the conversations would otherwise see.
func test_elowen_walks_with_her_staff_upright() -> void:
	var elowen := _spawner.get_npc("elowen")
	var model: Node3D = elowen.get_node("Visual/Model")
	_player.global_position = _village.get_place_position("square") + Vector3(0.0, 0.3, 30.0)
	_player.velocity = Vector3.ZERO
	elowen.set_physics_process(true)
	elowen.global_position = _village.get_npc_spawn("elowen").global_position
	elowen.velocity = Vector3.ZERO
	assert_eq(elowen.set_goal({"type": "walk_to", "place": "square"}), "", "she sets off for the square")
	assert_true(await wait_until(func() -> bool:
		return elowen.state == Npc.State.WALKING and Vector2(elowen.velocity.x, elowen.velocity.z).length() > 1.0,
		TIMEOUT, "Elowen is walking"))
	assert_eq(elowen.current_animation, &"walk")
	var lowest := INF
	for i in WALK_SAMPLES:
		await wait_physics_frames(3)
		var hits: Dictionary = await GearClipping.weapon_through(model, HOLDING_ZONES)
		var label := "walking, sample %d" % i
		assert_eq(hits, {}, "%s: the staff is clear of her body" % label)
		assert_gt(GearClipping.last_weapon_axis.y, 0.95, "%s: the staff stands upright in her hand" % label)
		# The ground plane under her feet is the skeleton's y = 0.
		assert_gt(GearClipping.last_weapon_low, 0.0, "%s: its foot is above the ground" % label)
		lowest = minf(lowest, GearClipping.last_weapon_low)
	assert_lt(lowest, CharacterGear.UPRIGHT_CLEARANCE + 0.01, "its foot stays near the ground")

	# From her right, a little ahead, as she walks.
	if _camera == null:
		_camera = Camera3D.new()
		_camera.fov = 40.0
		_village.add_child(_camera)
	var heading := Vector3(elowen.velocity.x, 0.0, elowen.velocity.z).normalized()
	var right := heading.cross(Vector3.UP).normalized()
	var at := elowen.global_position + heading * 0.15
	_camera.global_position = at + right * 2.6 + heading * 0.8 + Vector3.UP * 0.9
	_camera.look_at(at + Vector3.UP * 0.9)
	_camera.current = true
	await _shot("elowen_walking")
	elowen.clear_goal()


func test_their_feet_come_down_in_turns() -> void:
	_player.global_position = _village.get_place_position("square") + Vector3(0.0, 0.3, 30.0)
	_player.velocity = Vector3.ZERO
	for id: String in ["marta", "fizzwick"]:
		var npc := _spawner.get_npc(id)
		assert_true(npc.is_in_group(Footfalls.GROUP), id)
		npc.set_physics_process(true)
		npc.global_position = _village.get_npc_spawn(id).global_position
		npc.velocity = Vector3.ZERO
		assert_eq(npc.set_goal({"type": "walk_to", "place": "square"}), "", id)
		assert_true(await wait_until(func() -> bool: return npc.velocity.length() > 0.8, TIMEOUT, id + " is walking"))
		# Its feet slide as it sets off.
		await wait_seconds(1.0)
		var feet := Footfalls.new(npc)
		var sides: Array[bool] = []
		var along := 0
		var until := Time.get_ticks_msec() + 20000
		while sides.size() < 8 and Time.get_ticks_msec() < until:
			await get_tree().process_frame
			for fall in feet.step(get_process_delta_time()):
				sides.append(fall.left)
				along += int(fall.way.dot(Vector2(npc.velocity.x, npc.velocity.z).normalized()) > 0.6)
				assert_between(fall.length, 0.1, 0.45, "%s: as long as a foot" % id)
				assert_lt(fall.place.distance_to(npc.global_position), 0.8, "%s: under the body" % id)
		assert_gte(sides.size(), 8, id)
		assert_gte(along, sides.size() - 1, "%s: its toes point where it goes" % id)
		var turns := 0
		for i in range(1, sides.size()):
			turns += int(sides[i] != sides[i - 1])
		assert_gte(turns, sides.size() - 2, "%s: left and right in turns, %s" % [id, sides])
		npc.clear_goal()


## Last: it sends Brannoc off and the player away, which the line-up and
## the conversations would otherwise see.
func test_brannoc_walks_with_his_hammer_pointing_down() -> void:
	var brannoc := _spawner.get_npc("brannoc")
	var model: Node3D = brannoc.get_node("Visual/Model")
	_player.global_position = _village.get_place_position("square") + Vector3(0.0, 0.3, 30.0)
	_player.velocity = Vector3.ZERO
	brannoc.global_position = _village.get_npc_spawn("brannoc").global_position
	brannoc.velocity = Vector3.ZERO
	assert_eq(brannoc.set_goal({"type": "walk_to", "place": "forest_edge"}), "", "he sets off for the forest edge")
	assert_true(await wait_until(func() -> bool:
		return brannoc.state == Npc.State.WALKING \
				and Vector2(brannoc.velocity.x, brannoc.velocity.z).length() > brannoc.body_walk_speed() * 0.75,
		TIMEOUT, "Brannoc is walking"))
	assert_eq(brannoc.current_animation, &"walk")
	assert_almost_eq(brannoc.agent.max_speed, brannoc.body_walk_speed(), 0.0001, "his agent keeps to his speed")
	var fastest := 0.0
	var lowest := INF
	for i in WALK_SAMPLES:
		await wait_physics_frames(3)
		var hits: Dictionary = await GearClipping.weapon_through(model, HOLDING_ZONES)
		var axis := GearClipping.last_weapon_axis
		var label := "walking, sample %d" % i
		assert_eq(hits, {}, "%s: the hammer is clear of his body" % label)
		assert_lt(axis.y, -0.1, "%s: the hammer's head is below his hand" % label)
		# The right hand is on the skeleton's -x side: +x points across the
		# front of the body.
		assert_lt(rad_to_deg(asin(axis.x)), rad_to_deg(WeaponHold.MAX_ACROSS) + 1.0,
				"%s: not across the front of his hips (%.0f° in)" % [label, rad_to_deg(asin(axis.x))])
		# The wrist keeps the whole hammer off the ground, its head's lower
		# edge too, not only the end of its axis (#74).
		assert_gt(GearClipping.last_weapon_low, 0.02, "%s: the hammer is above the ground" % label)
		lowest = minf(lowest, GearClipping.last_weapon_low)
		fastest = maxf(fastest, Vector2(brannoc.velocity.x, brannoc.velocity.z).length())
	assert_gt(lowest, WeaponHold.GROUND_CLEARANCE - 0.01, "the hammer's lowest point keeps off the ground")
	assert_lt(fastest, brannoc.body_walk_speed() + 0.05, "he walks no faster than his legs' speed (#103)")
	assert_lt(fastest, brannoc.walk_speed - 0.1, "slower than the base body would")

	# From his right, a little ahead, as he walks.
	if _camera == null:
		_camera = Camera3D.new()
		_camera.fov = 40.0
		_village.add_child(_camera)
	var heading := Vector3(brannoc.velocity.x, 0.0, brannoc.velocity.z).normalized()
	var right := heading.cross(Vector3.UP).normalized()
	var at := brannoc.global_position + heading * 0.15
	_camera.global_position = at + right * 1.9 + heading * 0.6 + Vector3.UP * 0.6
	_camera.look_at(at + Vector3.UP * 0.6)
	_camera.current = true
	await _shot("brannoc_walking")
	brannoc.clear_goal()


func _shot(file: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var gut_layers := get_tree().root.find_children("GutLayer", "CanvasLayer", true, false)
	for layer: CanvasLayer in gut_layers:
		layer.visible = false
	await wait_process_frames(3)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	var path := "user://screenshots/npc_bodies_%s.png" % file
	get_viewport().get_texture().get_image().save_png(path)
	for layer: CanvasLayer in gut_layers:
		layer.visible = true
	gut.p("screenshot: %s" % ProjectSettings.globalize_path(path))
