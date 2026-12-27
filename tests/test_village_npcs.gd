extends GutTest
## The NPCs in the village (scenes/world/village.tscn), loaded once with
## physics running: every NPC in the world data spawns at its spawn with its
## own body: the base body, baked, with its gear on (#41, #384). An NPC whose
## sheet has no "body" is on a KayKit model. Brannoc
## holds his smith's hammer in his right hand, in its colours, carried down
## along the leg (#69); Elowen her leaf-carved staff, held upright (#70);
## Marta carries no weapon. The schedule moves them as the clock
## changes; walk_to, through the NPC action registry, moves an NPC to a real
## place and rejects an unknown one; talking stops an NPC and turns it to
## the player; the name label shows near the player.
##
## The GameClock autoload is paused and set by hand. Runs at twice the game
## speed (Engine.time_scale), to keep the walks short.

const SCENE := preload("res://scenes/world/village.tscn")
## An NPC counts as at a place within this many metres of its marker.
const ARRIVAL_RADIUS := 3.0
const TIME_SCALE := 2.0
## Real seconds to allow for a walk.
const WALK_TIMEOUT := 30.0

var _village: Village
var _spawner: NpcSpawner
var _player: Player
var _clock: Node
var _clock_was_paused := false
var _clock_hour := 0.0
## id -> where the NPC was when it entered the tree.
var _spawned_at := {}


func before_all() -> void:
	_clock = get_tree().root.get_node("GameClock")
	_clock_was_paused = _clock.paused
	_clock_hour = _clock.hour
	_clock.paused = true
	_clock.set_time(8.0)
	_village = SCENE.instantiate()
	_player = _village.get_node("%Player")
	_player.capture_mouse = false
	add_child(_village)
	_spawner = _village.get_node("Npcs")
	for npc in _spawner.get_npcs():
		_spawned_at[npc.npc_id] = npc.global_position
	await UnwatchedWaits.navigation(self, _village, 30.0)
	Engine.time_scale = TIME_SCALE


func after_all() -> void:
	Engine.time_scale = 1.0
	_clock.set_time(_clock_hour)
	_clock.paused = _clock_was_paused
	_village.free()


func _world_data() -> Node:
	return get_tree().root.get_node("WorldData")


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _distance_to_place(npc: Npc, place_id: String) -> float:
	return _flat_distance(npc.global_position, _village.get_place_position(place_id))


## Waits until [param npc] stands at [param place_id]; returns whether it did.
func _wait_at_place(npc: Npc, place_id: String) -> bool:
	return await wait_until(func() -> bool:
		return npc.state == Npc.State.AT_PLACE and npc.current_place == place_id \
				and _distance_to_place(npc, place_id) < ARRIVAL_RADIUS,
		WALK_TIMEOUT, "%s reaches %s" % [npc.npc_id, place_id])


func _put_player(at: Vector3, facing: Vector3) -> void:
	_player.global_position = at
	_player.velocity = Vector3.ZERO
	_player.look_toward(facing)


func test_every_npc_spawns_at_its_spawn_with_its_own_body() -> void:
	var ids: Array = _world_data().npc_ids()
	assert_eq(ids.size(), 4, "four NPCs in the data")
	assert_eq(_spawner.get_npcs().size(), ids.size(), "all of them spawned")
	var models := {}
	for id in ids:
		var npc := _spawner.get_npc(id)
		assert_not_null(npc, "%s spawned" % id)
		if npc == null:
			continue
		var spawn := _village.get_npc_spawn(id)
		assert_lt(_flat_distance(_spawned_at[id], spawn.global_position), 0.01, "%s appears at its spawn" % id)
		var sheet: Dictionary = _world_data().get_npc(id)
		var model: Node = npc.get_node("Visual/Model")
		if NpcBody.has_body(sheet):
			_assert_on_base_body(npc, model, sheet)
			models[JSON.stringify(sheet.body)] = true
		else:
			assert_eq(model.scene_file_path, "%s/%s.glb" % [NpcBody.MODEL_DIR, sheet.model], "%s has its model" % id)
			assert_null(npc.appearance)
			models[model.scene_file_path] = true
			for slot in model.find_children("handslot*", "", true, false):
				for item in slot.get_children():
					assert_false(item.visible, "%s does not carry %s" % [id, item.name])
		assert_not_null(CharacterAnimations.find_player(model), "%s can be animated" % id)
		assert_eq(npc.nameplate.name_label.text, sheet.name)
		assert_eq(npc.nameplate.role_label.text, sheet.role.left(1).to_upper() + sheet.role.substr(1), "%s's role" % id)
		assert_eq([npc.interactable.get_prompt_verb(), npc.interactable.get_prompt_name()], ["Talk", sheet.name])
		assert_true(npc.is_on_floor(), "%s stands on the ground" % id)
		assert_false(_village.get_node("Mossbrook").is_ancestor_of(npc),
				"%s is outside the area, so its body is not baked into the navigation mesh" % id)
	assert_eq(models.size(), ids.size(), "each NPC looks different")


func test_everyone_is_on_the_base_body_and_who_has_none_on_kaykit() -> void:
	var races := {}
	for id in ["marta", "elowen", "brannoc", "fizzwick"]:
		var npc := _spawner.get_npc(id)
		assert_true(NpcBody.is_base_body(npc.get_node("Visual/Model")), "%s is on the base body" % id)
		races[id] = npc.appearance.race if npc.appearance != null else ""
	assert_eq(races, {"marta": "human", "elowen": "elf", "brannoc": "dwarf", "fizzwick": "gnome"})
	assert_not_null(_spawner.get_npc("marta").equipment.get_item("under_top"), "Marta wears a top")
	assert_null(_spawner.get_npc("brannoc").equipment.get_item("under_top"), "Brannoc, flat-chested, does not (#373)")
	assert_false(CharacterGear.worn(_spawner.get_npc("brannoc").get_node("Visual/Model")).has("under_top"))
	var young: Dictionary = _spawner.get_npc("brannoc").sheet.duplicate(true)
	young.age = 15
	var on := NpcBody.equipment(young, _world_data()).worn()
	for slot: String in Equipment.UNDER_SLOTS:
		assert_has(on, slot, "who is not an adult always does")
	var sheet: Dictionary = _spawner.get_npc("fizzwick").sheet.duplicate(true)
	sheet.erase("body")
	var stand_in: Npc = load("res://scenes/npc/npc.tscn").instantiate()
	stand_in.setup("stand_in", sheet, null, null, null)
	add_child_autofree(stand_in)
	assert_eq(stand_in.get_node("Visual/Model").scene_file_path, "%s/Rogue.glb" % NpcBody.MODEL_DIR)
	assert_eq([stand_in.appearance, stand_in.gaze, stand_in.attention, stand_in.face_life], [null, null, null, null],
			"with no face or gaze of its own")
	assert_eq([stand_in.body_speed_scale(), stand_in.animation_speed_scale(&"walk", stand_in.walk_speed)], [1.0, 1.0],
			"at its own pace")
	assert_eq(NpcBody.equipment(sheet, _world_data()).worn().keys(), Equipment.UNDER_SLOTS, "no gear")
	var marta := _spawner.get_npc("marta")
	assert_eq(CharacterGear.worn(marta.get_node("Visual/Model")).get("head"), GearPiece.find("headscarf"),
			"Marta wears her red headscarf")
	assert_eq(CharacterGear.get_tints(marta.get_node("Visual/Model"), "head").primary, Color.html("#a8352a"))


## [param model] is [param npc]'s base body: baked to the sheet's body, with
## each item of its equipment on as its gear piece, in the item's colours,
## the plain underwear where its sheet names none (its top only with a bust, #373), and nothing else.
func _assert_on_base_body(npc: Npc, model: Node, sheet: Dictionary) -> void:
	var id := npc.npc_id
	assert_true(NpcBody.is_base_body(model), "%s is on the base body" % id)
	assert_true(CharacterAppearance.is_baked(model), "%s's body is baked" % id)
	assert_not_null(npc.appearance, "%s has its appearance" % id)
	if npc.appearance == null:
		return
	assert_eq(npc.appearance.to_dict(), CharacterAppearance.from_dict(sheet.body).to_dict(), "%s looks as its sheet says" % id)
	var body_mesh: MeshInstance3D = model.find_child("Body", true, false)
	assert_eq(body_mesh.mesh.get_blend_shape_count(), 0, "%s's mesh is baked: no blend shapes" % id)
	var worn := CharacterGear.worn(model)
	var equipment: Dictionary = sheet.body.get("equipment", {}).merged(Equipment.UNDERWEAR)
	if not CharacterBust.has_bust(npc.appearance):
		equipment.erase("under_top")
	assert_eq(worn.keys().size(), equipment.size(), "%s wears exactly its sheet's gear, and underwear" % id)
	for slot: String in equipment:
		var item := npc.equipment.get_item(slot)
		assert_not_null(item, "%s's %s is in its equipment" % [id, slot])
		if item == null:
			continue
		assert_eq(item.id, equipment[slot])
		var piece := ItemVisuals.gear_piece(item, _world_data())
		assert_eq(worn.get(slot), piece, "%s wears the %s" % [id, item.display_name])
		assert_eq(CharacterGear.get_tints(model, slot), piece.tints_from(item.gear_tints()), "in its colours")
		assert_false(npc.inventory.has(item.id), "%s's worn %s is not in its inventory" % [id, item.id])
		var gear_mesh := CharacterGear.piece_mesh(model, slot)
		if piece.kind == "soft":
			assert_eq(gear_mesh.mesh.get_blend_shape_count(), 0, "%s's %s is baked with the body" % [id, slot])


func test_brannoc_holds_his_hammer_and_marta_carries_no_weapon() -> void:
	var brannoc := _spawner.get_npc("brannoc")
	var model: Node3D = brannoc.get_node("Visual/Model")
	var hammer := brannoc.equipment.get_item("weapon")
	assert_not_null(hammer, "Brannoc's weapon slot is filled")
	if hammer == null:
		return
	assert_eq(hammer.id, "smiths_hammer")
	var piece := GearPiece.find("hammer")
	assert_eq(CharacterGear.worn(model).get("weapon"), piece, "he holds the hammer")
	var tints := CharacterGear.get_tints(model, "weapon")
	assert_eq(tints, piece.tints_from(hammer.gear_tints()), "in the item's colours")
	assert_eq(tints.primary, Color.html("#6f747a"), "the smith's hammer's grey head")
	var attachment := CharacterGear.piece_node(model, "weapon") as BoneAttachment3D
	assert_not_null(attachment, "on the hand bone")
	if attachment != null:
		assert_eq(attachment.bone_name, "RightHand", "in the right hand")
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	assert_true(skeleton.get_node_or_null(CharacterGear.HOLD_NODE) is WeaponHold, "his hand closes round it")
	assert_false(brannoc.inventory.has("smiths_hammer"), "the worn hammer is not in his inventory")
	var hold := skeleton.get_node_or_null(CharacterGear.HOLD_NODE) as WeaponHold
	if hold != null:
		assert_false(hold.upright, "carried down along the leg, not upright")
		assert_eq(hold.carry_direction, CharacterGear.carry_direction(piece))
		assert_lt(hold.carry_direction.y, -0.5, "pointing down")
	var marta := _spawner.get_npc("marta")
	var body: Node3D = marta.get_node("Visual/Model")
	assert_null(marta.equipment.get_item("weapon"), "Marta's weapon slot is empty")
	assert_false(CharacterGear.worn(body).has("weapon"), "Marta holds no weapon")
	var bones: Skeleton3D = body.find_children("*", "Skeleton3D", true, false)[0]
	assert_null(bones.get_node_or_null(CharacterGear.HOLD_NODE), "Marta's hand is open")


## Elowen's "staff carved with leaves" (#70): her leaf-carved staff, in
## her right hand, in the item's colours, held upright like a walking staff.
func test_elowen_holds_her_staff_upright() -> void:
	var elowen := _spawner.get_npc("elowen")
	var model: Node3D = elowen.get_node("Visual/Model")
	var staff := elowen.equipment.get_item("weapon")
	assert_not_null(staff, "Elowen's weapon slot is filled")
	if staff == null:
		return
	assert_eq(staff.id, "leafcarved_staff")
	var piece := GearPiece.find("staff")
	assert_eq(CharacterGear.worn(model).get("weapon"), piece, "she holds the staff")
	var tints := CharacterGear.get_tints(model, "weapon")
	assert_eq(tints, piece.tints_from(staff.gear_tints()), "in the item's colours")
	assert_eq(tints.secondary, Color.html("#4f6b3a"), "its moss-green wrap and leaves")
	var attachment := CharacterGear.piece_node(model, "weapon") as BoneAttachment3D
	assert_not_null(attachment, "on the hand bone")
	if attachment != null:
		assert_eq(attachment.bone_name, "RightHand", "in the right hand")
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var hold := skeleton.get_node_or_null(CharacterGear.HOLD_NODE) as WeaponHold
	assert_not_null(hold, "her hand closes round it")
	if hold != null:
		assert_true(hold.upright, "carried upright, like a walking staff")
		assert_gt(hold.carry_direction.y, 0.9, "its head up")
		assert_gt(hold.carry_direction.z, 0.0, "leaning a little forwards")
	assert_false(elowen.inventory.has("leafcarved_staff"), "the worn staff is not in her inventory")


## Whatever an NPC wears or holds moves with it, so SDFGI does not build it
## into the world's light (GraphicsApplier, #253).
func test_every_mesh_of_every_npc_is_kept_out_of_the_built_light() -> void:
	for npc in _spawner.get_npcs():
		var meshes := npc.find_children("*", "MeshInstance3D", true, false)
		assert_false(meshes.is_empty(), "%s has meshes" % npc.npc_id)
		for mesh: MeshInstance3D in meshes:
			assert_eq(mesh.gi_mode, GeometryInstance3D.GI_MODE_DYNAMIC, "%s: %s" % [npc.npc_id, npc.get_path_to(mesh)])


func test_npcs_go_to_their_morning_places() -> void:
	for npc in _spawner.get_npcs():
		var place := npc.scheduled_place()
		assert_eq(place, _world_data().get_npc(npc.npc_id).schedule.morning)
		assert_true(await _wait_at_place(npc, place), "%s is at %s" % [npc.npc_id, place])


func test_the_schedule_moves_npcs_when_the_time_of_day_changes() -> void:
	var start := {}
	for npc in _spawner.get_npcs():
		start[npc.npc_id] = _distance_to_place(npc, npc.sheet.schedule.afternoon)
	_clock.set_time(13.0)
	var marta := _spawner.get_npc("marta")
	var fizzwick := _spawner.get_npc("fizzwick")
	assert_eq(marta.scheduled_place(), "well")
	assert_true(await _wait_at_place(marta, "well"), "Marta walked from the tavern to the well")
	assert_true(await _wait_at_place(fizzwick, "crafting_bench"), "Fizzwick walked to the crafting bench")
	# Brannoc and Elowen have a long way to the forest edge: they are on it.
	for id in ["brannoc", "elowen"]:
		var npc := _spawner.get_npc(id)
		assert_eq(npc.current_place, "forest_edge")
		assert_lt(_distance_to_place(npc, "forest_edge"), start[id] - 10.0, "%s is walking to the forest edge" % id)


func test_walk_to_with_a_valid_place_is_accepted_and_moves_the_npc() -> void:
	_clock.set_time(13.0)
	var marta := _spawner.get_npc("marta")
	var registry := NpcActionRegistry.create_default(_spawner.world_hooks)
	var action := {"type": "walk_to", "target": "tavern"}
	assert_eq(registry.validate(action, marta.sheet), "", "walk_to a real place is accepted")
	watch_signals(marta)
	registry.apply(action, marta.sheet)
	assert_eq(marta.goal, {"type": "walk_to", "place": "tavern"})
	assert_eq(marta.wanted_place(), "tavern", "the goal overrides the schedule (the well)")
	assert_true(await _wait_at_place(marta, "tavern"), "Marta walked to the tavern")
	assert_signal_emitted_with_parameters(marta, "goal_reached", [{"type": "walk_to", "place": "tavern"}])
	assert_eq(marta.goal, {}, "the goal is done")
	await wait_physics_frames(120)
	assert_lt(_distance_to_place(marta, "tavern"), ARRIVAL_RADIUS,
			"she stays there for the rest of the afternoon")
	# Sent where she already is: done at once.
	watch_signals(marta)
	assert_eq(marta.set_goal({"type": "walk_to", "place": "tavern"}), "")
	await wait_physics_frames(2)
	assert_signal_emit_count(marta, "goal_reached", 2)
	assert_eq(marta.goal, {})
	_clock.set_time(19.0)
	await wait_physics_frames(2)
	assert_eq(marta.wanted_place(), "tavern", "in the evening the schedule leads again")


func test_walk_to_through_an_npc_turn() -> void:
	_clock.set_time(13.0)
	var fizzwick := _spawner.get_npc("fizzwick")
	var brain := NpcBrain.new("fizzwick", _world_data(), autofree(FakeAiProvider.new()),
			NpcActionRegistry.create_default(_spawner.world_hooks))
	var turn := brain.resolve(AiResult.success("", {
		"speech": "To the workshop! And then to the moon!",
		"mood": "happy",
		"actions": [{"type": "walk_to", "target": "workshop"}, {"type": "walk_to", "target": "moon"}],
	}))
	assert_eq(turn.accepted, [{"type": "walk_to", "target": "workshop"}])
	assert_eq(turn.rejected.size(), 1)
	if turn.rejected.size() == 1:
		assert_string_contains(turn.rejected[0].reason, "unknown place \"moon\"")
	assert_true(await _wait_at_place(fizzwick, "workshop"), "Fizzwick walked to the workshop")
	_clock.set_time(19.0)
	await wait_physics_frames(2)
	assert_eq(fizzwick.current_place, "tavern", "at evening he heads for the tavern as scheduled")


func test_walk_to_an_unknown_place_is_rejected_with_a_reason() -> void:
	var marta := _spawner.get_npc("marta")
	var registry := NpcActionRegistry.create_default(_spawner.world_hooks)
	var reason := registry.validate({"type": "walk_to", "target": "castle"}, marta.sheet)
	assert_string_contains(reason, "unknown place \"castle\"")
	assert_string_contains(reason, "well", "the reason lists the known places")
	var before := marta.goal.duplicate()
	assert_string_contains(marta.set_goal({"type": "walk_to", "place": "castle"}), "unknown place")
	assert_eq(marta.goal, before, "a rejected goal changes nothing")
	assert_ne(marta.set_goal({"type": "fly_to", "place": "well"}), "")
	assert_ne(marta.set_goal({"type": "walk_to"}), "")
	var stranger := {"id": "nobody", "name": "Nobody"}
	assert_string_contains(registry.validate({"type": "walk_to", "target": "well"}, stranger),
			"not in the village")


func test_talking_stops_the_npc_and_turns_it_to_the_player() -> void:
	_clock.set_time(19.0)  # Elowen walks from the forest edge to her garden.
	var elowen := _spawner.get_npc("elowen")
	elowen.clear_goal()
	assert_true(await wait_until(func() -> bool:
		return elowen.state == Npc.State.WALKING and Vector2(elowen.velocity.x, elowen.velocity.z).length() > 1.5,
		WALK_TIMEOUT, "Elowen is walking"))
	var to_garden := _distance_to_place(elowen, "herb_garden")
	var beside := elowen.global_position + Vector3(2.0, 0.5, 0.0)
	_put_player(beside, Vector3.LEFT)
	elowen.interactable.interact(_player)
	assert_true(elowen.is_talking())
	await wait_physics_frames(30)
	var stopped_at := elowen.global_position
	await wait_physics_frames(60)
	assert_lt(_flat_distance(elowen.global_position, stopped_at), 0.05, "she stands still")
	assert_lt(Vector2(elowen.velocity.x, elowen.velocity.z).length(), 0.05)
	var to_player := _player.global_position - elowen.global_position
	to_player.y = 0.0
	assert_gt(elowen.get_facing().dot(to_player.normalized()), 0.95, "she faces the player")
	assert_gt(_distance_to_place(elowen, "herb_garden"), to_garden - 3.0, "she did not walk on")
	# The player walks off: she goes on her way.
	_put_player(elowen.global_position + Vector3(10.0, 0.5, 0.0), Vector3.RIGHT)
	await wait_physics_frames(5)
	assert_false(elowen.is_talking(), "the talk ends when the player leaves")
	assert_eq(elowen.state, Npc.State.WALKING, "she walks on")


func test_nameplate_shows_near_the_player_and_the_distance_helper() -> void:
	# There are none until the camera is back from a talk (#314).
	assert_true(await wait_until(func() -> bool: return not _player.talk_camera.is_active(), WALK_TIMEOUT))
	var marta := _spawner.get_npc("marta")
	_put_player(marta.global_position + Vector3(0.0, 0.5, 5.0), Vector3.FORWARD)
	await wait_physics_frames(2)
	assert_almost_eq(marta.distance_to_player(), 5.0, 1.0)
	assert_true(marta.nameplate.visible, "the nameplate shows 5 m away")
	assert_has(_spawner.npcs_near_player(8.0), marta)
	_put_player(marta.global_position + Vector3(0.0, 0.5, 30.0), Vector3.FORWARD)
	await wait_physics_frames(2)
	assert_false(marta.nameplate.visible, "the nameplate hides 30 m away")
	assert_does_not_have(_spawner.npcs_near_player(8.0), marta)
	var near := _spawner.npcs_near_player(1000.0)
	assert_eq(near.size(), 4)
	for i in range(1, near.size()):
		assert_true(near[i - 1].distance_to_player() <= near[i].distance_to_player(), "nearest first")
