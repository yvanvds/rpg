extends GutTest
## The NPCs in the village (scenes/world/village.tscn), loaded once with
## physics running: every NPC in the world data spawns at its spawn with its
## own body; the schedule moves them as the clock changes; walk_to, through
## the NPC action registry, moves an NPC to a real place and rejects an
## unknown one; talking stops an NPC and turns it to the player; the name
## label shows near the player.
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
	if not _village.is_navigation_ready():
		await wait_for_signal(_village.navigation_ready, 30.0, "navigation mesh baked")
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
		assert_eq(model.scene_file_path, "%s/%s.glb" % [Npc.MODEL_DIR, sheet.model], "%s has its model" % id)
		models[model.scene_file_path] = true
		assert_not_null(CharacterAnimations.find_player(model), "%s can be animated" % id)
		for slot in model.find_children("handslot*", "", true, false):
			for item in slot.get_children():
				assert_false(item.visible, "%s does not carry %s" % [id, item.name])
		assert_eq(npc.nameplate.name_label.text, sheet.name)
		assert_eq(npc.nameplate.role_label.text, sheet.role.left(1).to_upper() + sheet.role.substr(1), "%s's role" % id)
		assert_eq([npc.interactable.get_prompt_verb(), npc.interactable.get_prompt_name()], ["Talk", sheet.name])
		assert_true(npc.is_on_floor(), "%s stands on the ground" % id)
		assert_false(_village.get_node("Mossbrook").is_ancestor_of(npc),
				"%s is outside the area, so its body is not baked into the navigation mesh" % id)
	assert_eq(models.size(), ids.size(), "each NPC looks different")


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
