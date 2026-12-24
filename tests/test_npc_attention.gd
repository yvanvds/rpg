extends GutTest
## NpcAttention (#281): whom an NPC looks at, when and for how long, stepped by hand.

const STEP := 0.2
const NEUTRAL := Vector2.ZERO
const WARY := Vector2(1.0, 0.0)
const FOND := Vector2(0.0, 1.0)

var _player: Node3D
var _other: Node3D
var _regard := NEUTRAL


func before_each() -> void:
	_player = autofree(Node3D.new())
	_other = autofree(Node3D.new())
	_regard = NEUTRAL


func _player_at(distance: float, angle_deg := 20.0) -> Array[NpcAttention.Sight]:
	return [NpcAttention.Sight.new(_player, distance, deg_to_rad(angle_deg), true)]


func _step(attention: NpcAttention, sights: Array[NpcAttention.Sight]) -> void:
	attention.step(STEP, sights, func() -> Vector2: return _regard)


## Steps [param seconds] with [param sights], and returns when it looked at
## [param who]: one entry per step.
func _looks(attention: NpcAttention, sights: Array[NpcAttention.Sight], seconds: float, who: Node3D) -> Array[bool]:
	var result: Array[bool] = []
	for i in roundi(seconds / STEP):
		_step(attention, sights)
		result.append(attention.subject == who)
	return result


func _seconds(looks: Array[bool]) -> float:
	return looks.count(true) * STEP


func test_someone_who_passes_close_by_is_looked_at_for_a_moment() -> void:
	for npc in 30:
		var looks := _looks(NpcAttention.new(npc), _player_at(2.0), 9.0, _player)
		assert_true(true in looks, "NPC %d looks up" % npc)
		assert_lt(looks.find(true) * STEP, 1.3, "and soon")
		assert_between(_seconds(looks), 0.9, 5.2, "and looks for a moment")
		assert_false(looks[-1], "and not for ever")


func test_the_same_npc_does_not_stare_again_at_once() -> void:
	for npc in 30:
		var attention := NpcAttention.new(npc)
		var looks := _looks(attention, _player_at(2.0), 120.0, _player)
		var ended := -1
		for i in range(1, looks.size()):
			if looks[i - 1] and not looks[i]:
				ended = i
			elif looks[i] and not looks[i - 1] and ended >= 0:
				assert_gt((i - ended) * STEP, NpcAttention.REST.x - 1.0, "NPC %d rests" % npc)
		assert_lt(_seconds(looks), 40.0, "it has more to do than look at the player")


func test_further_off_not_everyone_looks_and_not_all_at_once() -> void:
	var starts := {}
	var looked := 0
	for npc in 60:
		var looks := _looks(NpcAttention.new(npc), _player_at(4.5), 3.0, _player)
		if true in looks:
			looked += 1
			starts[looks.find(true)] = true
	assert_between(looked, 15, 50, "of 60 NPCs")
	assert_gt(starts.size(), 2, "at different moments")


func test_the_same_seed_makes_the_same_choices_and_another_seed_others() -> void:
	var sights := _player_at(4.5)
	sights.append(NpcAttention.Sight.new(_other, 2.0, 0.3))
	var first := _looks(NpcAttention.new(7), sights, 120.0, _player)
	assert_eq(_looks(NpcAttention.new(7), sights, 120.0, _player), first)
	assert_ne(_looks(NpcAttention.new(8), sights, 120.0, _player), first)


func test_nobody_behind_or_far_off_is_noticed() -> void:
	for npc in 20:
		assert_false(true in _looks(NpcAttention.new(npc), _player_at(1.5, 100.0), 20.0, _player), "behind")
		assert_false(true in _looks(NpcAttention.new(npc), _player_at(7.0), 20.0, _player), "far off")


func test_someone_out_of_sight_is_let_go_of() -> void:
	var attention := NpcAttention.new(1)
	while attention.subject == null:
		_step(attention, _player_at(2.0))
	var looks := _looks(attention, [], 2.0, _player)
	assert_true(looks[0], "not in the same moment")
	assert_false(looks[-1])


func test_a_wary_npc_keeps_watching_from_further_off() -> void:
	_regard = WARY
	for npc in 20:
		assert_gt(_seconds(_looks(NpcAttention.new(npc), _player_at(8.0), 60.0, _player)), 30.0)


func test_one_that_is_fond_of_the_player_looks_longer() -> void:
	var neutral := 0.0
	var fond := 0.0
	for npc in 20:
		_regard = NEUTRAL
		neutral += _seconds(_looks(NpcAttention.new(npc), _player_at(2.0), 9.0, _player))
		_regard = FOND
		fond += _seconds(_looks(NpcAttention.new(npc), _player_at(2.0), 9.0, _player))
	assert_gt(fond, neutral * 1.5)


func test_npcs_look_at_each_other_now_and_then() -> void:
	var sights: Array[NpcAttention.Sight] = [NpcAttention.Sight.new(_other, 2.0, 0.5)]
	for npc in 20:
		var looks := _looks(NpcAttention.new(npc), sights, 120.0, _other)
		assert_between(_seconds(looks), 5.0, 60.0, "NPC %d, of 120 s" % npc)


## As the Npc does: it only looks for others when the attention minds them.
func test_the_others_are_only_needed_when_they_are_minded() -> void:
	var attention := NpcAttention.new(3)
	var none: Array[NpcAttention.Sight] = []
	var sights: Array[NpcAttention.Sight] = [NpcAttention.Sight.new(_other, 2.0, 0.5)]
	var seconds := 0.0
	var asked := 0
	for i in 600:
		var minds := attention.minds_others()
		asked += int(minds)
		_step(attention, sights if minds else none)
		seconds += STEP if attention.subject == _other else 0.0
	assert_gt(seconds, 5.0)
	assert_lt(asked, 400, "most of the time it needn't know")


func test_who_is_looked_at_may_look_back() -> void:
	var sights: Array[NpcAttention.Sight] = [NpcAttention.Sight.new(_other, 2.0, 0.5)]
	var back := 0
	for npc in 60:
		var attention := NpcAttention.new(npc)
		attention.meet(_other)
		back += int(true in _looks(attention, sights, 1.4, _other))
	assert_between(back, 20, 52, "of 60")


func test_in_a_talk_it_looks_at_the_other_until_it_ends() -> void:
	var attention := NpcAttention.new(1)
	attention.hold(_player)
	assert_false(false in _looks(attention, [], 60.0, _player), "whatever else there is")
	attention.release()
	var looks := _looks(attention, _player_at(2.0), 9.0, _player)
	assert_true(looks[0], "it looks after them")
	assert_lt(_seconds(looks), 2.5, "and lets them be")


func test_a_subject_that_is_gone_is_nobody() -> void:
	var gone := Node3D.new()
	var attention := NpcAttention.new(1)
	attention.hold(gone)
	gone.free()
	_step(attention, [])
	assert_null(attention.subject)


func test_the_regard_comes_from_what_is_recorded() -> void:
	var memory := NpcMemory.new("marta")
	assert_eq(NpcAttention.regard("marta", memory, null), NEUTRAL, "a stranger")
	memory.attitude = 30
	assert_almost_eq(NpcAttention.regard("marta", memory, null).y, 0.5, 0.001)
	memory.attitude = 90
	assert_eq(NpcAttention.regard("marta", memory, null), FOND)
	memory.last_mood = "afraid"
	assert_eq(NpcAttention.regard("marta", memory, null), WARY, "it fears them")
	memory.last_mood = "neutral"
	memory.add_grievance("e1", "the theft", -10)
	assert_eq(NpcAttention.regard("marta", memory, null), WARY, "it holds something against them")
	var hostile := NpcMemory.new("marta")
	hostile.attitude = -40
	assert_eq(NpcAttention.regard("marta", hostile, null), WARY)


func test_a_suspicion_makes_it_wary() -> void:
	var events := WorldEvents.new()
	events.setup(get_tree().root.get_node("WorldData"), null)
	var event := events.record("theft", WorldEvents.PLAYER, "marta", "tavern")
	assert_eq(NpcAttention.regard("marta", NpcMemory.new("marta"), events), NEUTRAL)
	events.add_witness(event, "marta", true)
	assert_eq(NpcAttention.regard("marta", NpcMemory.new("marta"), events), WARY)
