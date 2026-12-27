extends GutTest
## End-to-end: what an NPC knows of the weather (#387). With a Weather in the village (scenes/world/village.tscn, which has none of its
## own) the prompt of an NPC names it, and not when the NPC is under a roof and can't tell. A FakeAiProvider, as no answer is needed.

const SCENE := preload("res://scenes/world/village.tscn")
const TIMEOUT := 30.0
const NPC := "marta"
## On the square, under the sky.
const OPEN := Vector3(0.0, 0.1, 0.0)
const SAYS := "The weather here now: "

var _clock: Node
var _saved := {}
var _fake: FakeAiProvider
var _village: Village


func before_all() -> void:
	_clock = get_tree().root.get_node("GameClock")
	_saved = {"paused": _clock.paused, "hour": _clock.hour, "day": _clock.day}
	_clock.paused = true
	_fake = FakeAiProvider.new()
	add_child(_fake)
	_village = SCENE.instantiate()
	_village.get_node("%Player").capture_mouse = false
	add_child(_village)
	_village.conversation.provider = _fake
	await UnwatchedWaits.navigation(self, _village, TIMEOUT)


func after_all() -> void:
	_village.free()
	_fake.free()
	_clock.day = _saved.day
	_clock.set_time(_saved.hour)
	_clock.paused = _saved.paused
	RenderingServer.global_shader_parameter_set(&"rain_state", Vector4.ZERO)


## What the prompt of the NPC says now, in a talk with the player.
func _situation() -> String:
	var npc: Npc = _village.npc_spawner.get_npc(NPC)
	_village.player.global_position = npc.global_position + Vector3(0.0, 0.2, 1.5)
	_village.player.velocity = Vector3.ZERO
	await wait_physics_frames(2)
	assert_true(_village.conversation.open(npc, _village.player))
	var said := _village.conversation.brain.situation_text()
	_village.conversation.close()
	return said


func test_an_npc_knows_the_weather_unless_it_is_indoors() -> void:
	assert_false((await _situation()).contains(SAYS), "the village has no weather yet")
	var weather := Weather.new()
	weather.who = _village.player
	weather.fixed = "rain"
	_village.add_child(weather)
	var npc: Npc = _village.npc_spawner.get_npc(NPC)
	npc.global_position = OPEN
	assert_string_contains(await _situation(), SAYS + "rain.")
	weather.fixed = "snow"
	weather.begin()
	assert_string_contains(await _situation(), SAYS + "snow.")
	# The magical weather too (#388), and what people believe about it is known to all.
	for kind: Array in [["dust", "a dust fall"], ["embers", "ember rain"], ["quiet", "quiet snow"]]:
		weather.fixed = kind[0]
		weather.begin()
		assert_string_contains(await _situation(), SAYS + kind[1])
	var world := get_tree().root.get_node("WorldData")
	for id: String in ["marta", "brannoc", "elowen", "fizzwick"]:
		assert_eq(NpcKnowledge.depth_of(world.get_npc(id), world.get_lore_entry("strange_weather")), "common", id)

	var roof := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(8, 0.2, 8)
	roof.add_child(shape)
	_village.add_child(roof)
	roof.global_position = npc.global_position + Vector3.UP * 4.0
	await wait_physics_frames(2)
	assert_false((await _situation()).contains(SAYS), "under a roof it can't tell")
	roof.free()
	weather.free()
