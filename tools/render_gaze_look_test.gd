extends SceneTree
## Renders the gaze look test (#281) and the faces that live (#286): the NPCs of the real
## village looking at the player who comes by, at each other and at the player's face in a
## talk, and what their faces do, as frame sequences for the owner to judge in motion.
##
## The scenes ([constant SCENES]):
## - "pass": Marta, Brannoc and Elowen stand along the way in the square, and the
##   player walks past them, 2 m in front.
## - "near": the same walk, from close by, at eye level, on Marta and Brannoc.
## - "stroll": Marta and Brannoc walk towards the player and past.
## - "talk": the player walks up to Marta from the side and talks with her: a long
##   answer, a silence, a short answer, and one the player walks away from (#310).
##   Brannoc is beside them.
## - "gesture", "gesture_beard" and "gesture_elf": a talk with Marta, Brannoc and Elowen
##   from close by, from head to foot, to see that only the hands go up as they speak
##   (#312): a long answer, one that comes in as fast as the real model's (1.5 s), one
##   that begins as the hands still sink, and one the player walks away from.
## - "moods", "moods_beard" and "moods_elf": a talk with Marta, Brannoc and Elowen through
##   three moods each, from close by.
## - "moods_game": Marta's again, as the player sees it, with the panel.
## - "view", "view_dwarf" and "view_elf": the player walks up to Marta, Brannoc and Elowen in
##   the open and talks with them, through the player's own camera, with the panel (#314): the
##   camera comes near and goes back. The player is a human, a tall elf and a dwarf; Elowen
##   offers a quest, whose card makes the panel tall.
## - "view_wall", "view_corner", "view_alley" and "view_prop": the same beside the tavern's wall,
##   in the corner of two houses, between two houses, where there is no room beside them, and
##   with a boiler on the side where the camera would stand.
## - "view_moved": Fizzwick walks through the view, and Marta is moved, during the talk.
## - "view_hearing": the council hears the player, before the tavern.
## - "view_off": "view" with the setting off.
## - "step": the step up to the NPC as a talk opens (#329), from the side, from head to foot:
##   the player comes up to Marta from 2 m, from 1.6 m while looking aside, and as a dwarf.
## - "step_crate" and "step_closed": the same through the player's own camera, with a crate in
##   between, and with the talk closed in the middle of the step.
## - "company": Marta, Brannoc and Elowen stand together, with the player out of the
##   way.
## - "evening": the player walks to the tavern in the evening, where people are by
##   their schedule, and stands there for a while, from the player's own camera.
##   (Fizzwick's stand-in, who has no gaze, would hide the others: he is away.)
##
## Each writes <out>/<scene>/frame_NNNN.png, one per frame. Join them with
## ffmpeg, e.g.
##
##     ffmpeg -framerate 30 -i OUT/pass/frame_%04d.png -pix_fmt yuv420p pass.mp4
##
## It needs a real renderer, not --headless, and --fixed-fps 30. From the repo root:
##
##     xvfb-run -a godot --path . --fixed-fps 30 --resolution 960x540 \
##         -s tools/render_gaze_look_test.gd -- [--out DIR] [--only SCENE]...
##
## --out defaults to user://gaze_look_test. The output is a review render, not an
## asset: nothing is committed.

const VILLAGE := preload("res://scenes/world/village.tscn")
const SAVE_ROOT := "user://gaze_look_test_saves"
const FPS := 30
const SCENES: Array[String] = ["pass", "near", "stroll", "talk", "gesture", "gesture_beard", "gesture_elf", "moods", "moods_beard", "moods_elf", "moods_game",
		"view", "view_dwarf", "view_elf", "view_wall", "view_corner", "view_alley", "view_prop", "view_moved", "view_hearing", "view_off",
		"step", "step_crate", "step_closed",
		"company", "evening"]
## Someone out of the way stands here, from the square's centre.
const AWAY := Vector3(0.0, 0.0, -30.0)
## Which way the scenes in the square go.
const ALONG := Vector3(1.0, 0.0, 0.0)

const MARTA_SAYS := [["happy", "There you are, love! Sit down, the stew is hot and the bread is fresh today."],
		["angry", "You took it from her shelf? Get out of my sight before I call the whole council!"],
		["sad", "My mother stood behind this bar for thirty years. I don't know how much longer I can."]]


## Streams its replies in by the film's time, which isn't the clock's.
class FilmProvider:
	extends FakeAiProvider

	func _poll_job(job: AiJob) -> AiResult:
		var text: String = job.data.reply.text
		var share := (Engine.get_process_frames() - int(job.data.started_frame)) \
				/ (float(job.data.reply.delay_sec) * FPS)
		if share >= 1.0:
			return _result_from_reply(text, job.schema)
		_emit_partial(job, text.left(int(text.length() * share)))
		return null


var _village: Village
var _player: Player
var _camera: Camera3D
var _dir := ""
var _frame := 0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out := "user://gaze_look_test"
	var scenes: Array[String] = []
	var i := 0
	while i < args.size():
		if args[i] == "--out" and i + 1 < args.size():
			i += 1
			out = args[i]
		elif args[i] == "--only" and i + 1 < args.size() and args[i + 1] in SCENES:
			i += 1
			scenes.append(args[i])
		else:
			_fail("unknown argument %s (the scenes: %s)" % [args[i], ", ".join(SCENES)])
			return
		i += 1
	if DisplayServer.get_name() == "headless":
		_fail("needs a real renderer: run it under xvfb-run, not --headless")
		return
	_render_all.call_deferred(out, scenes if not scenes.is_empty() else SCENES)


func _fail(message: String) -> void:
	push_error("render_gaze_look_test.gd: " + message)
	quit(2)


func _render_all(out: String, scenes: Array[String]) -> void:
	root.get_node("SaveSystem").root_dir = SAVE_ROOT
	for scene in scenes:
		_dir = out.path_join(scene)
		_frame = 0
		DirAccess.make_dir_recursive_absolute(_dir)
		for old in DirAccess.get_files_at(_dir):
			DirAccess.remove_absolute(_dir.path_join(old))
		await _open_village(18.5 if scene == "evening" else 11.0)
		await call("_" + scene)
		Input.action_release(&"move_forward")
		_village.free()
		print("render_gaze_look_test.gd: wrote %d frames to %s" % [_frame, ProjectSettings.globalize_path(_dir)])
	quit(0)


func _open_village(hour: float) -> void:
	var clock: Node = root.get_node("GameClock")
	clock.paused = true
	clock.set_time(hour)
	_village = VILLAGE.instantiate()
	_player = _village.get_node("%Player")
	_player.capture_mouse = false
	root.add_child(_village)
	_player.set_appearance(CharacterAppearance.preset("human"))
	_player.equipment.load_dict(Equipment.from_entries(root.get_node("WorldData"), {"chest": "homespun_tunic"}).to_dict())
	_player.hud.visible = false
	while not _village.is_navigation_ready():
		await physics_frame


func _pass() -> void:
	_stand("marta", Vector3(-3.0, 0.0, -2.0), Vector3.BACK)
	_stand("brannoc", Vector3(0.0, 0.0, -2.0), Vector3.BACK)
	_stand("elowen", Vector3(3.0, 0.0, -2.0), Vector3.BACK)
	_stand("fizzwick", AWAY, Vector3.BACK)
	_put_player(Vector3(-8.0, 0.0, 0.0), ALONG)
	_look_from(Vector3(1.0, 1.7, 5.0), Vector3(-0.3, 1.2, -1.0), 50.0)
	await _record(0.5)
	Input.action_press(&"move_forward")
	await _record(9.5)


func _near() -> void:
	_stand("marta", Vector3(-0.8, 0.0, -2.0), Vector3.BACK)
	_stand("brannoc", Vector3(0.8, 0.0, -2.0), Vector3.BACK)
	_stand("elowen", AWAY + ALONG * 6.0, Vector3.BACK)
	_stand("fizzwick", AWAY, Vector3.BACK)
	_put_player(Vector3(-6.0, 0.0, 0.0), ALONG)
	_look_from(Vector3(0.6, 1.6, 1.7), Vector3(0.0, 1.35, -2.0), 36.0)
	await _record(0.5)
	Input.action_press(&"move_forward")
	await _record(8.0)


func _stroll() -> void:
	_stand("marta", Vector3(6.0, 0.0, -0.9), -ALONG)
	_stand("brannoc", Vector3(7.5, 0.0, 1.0), -ALONG)
	_stand("elowen", AWAY + ALONG * 6.0, Vector3.BACK)
	_stand("fizzwick", AWAY, Vector3.BACK)
	_put_player(Vector3(-5.0, 0.0, 0.0), ALONG)
	_look_from(Vector3(-2.2, 1.6, 1.7), Vector3(2.5, 1.2, -0.4), 45.0)
	await _record(0.3)
	for id: String in ["marta", "brannoc"]:
		var npc: Npc = _village.npc_spawner.get_npc(id)
		npc._set_target(npc.global_position - ALONG * 16.0, npc.body_wander_speed())
		npc.state = Npc.State.WANDERING
	Input.action_press(&"move_forward")
	await _record(6.5)


func _talk() -> void:
	var provider := FilmProvider.new()
	_village.add_child(provider)
	for reply: Array in [["Good day to you! Sit down, there is stew.", 5.0], ["Aye.", 0.3],
			["Safe travels, then, and mind the road.", 5.0]]:
		provider.replies.append({"text": JSON.stringify({"speech": reply[0], "mood": "happy",
				"attitude_delta": 1, "actions": []}, "", false), "delay_sec": reply[1]})
	_village.conversation.provider = provider
	_stand("marta", Vector3(0.0, 0.0, -2.0), Vector3.BACK)
	_stand("brannoc", Vector3(2.2, 0.0, -1.6), Vector3(-0.8, 0.0, 1.0))
	_stand("elowen", AWAY + ALONG * 6.0, Vector3.BACK)
	_stand("fizzwick", AWAY, Vector3.BACK)
	_put_player(Vector3(-5.0, 0.0, -1.2), ALONG)
	_look_from(Vector3(0.7, 1.7, 2.2), Vector3(0.1, 1.35, -1.6), 45.0)
	Input.action_press(&"move_forward")
	while _player.global_position.x < _village.get_place_position("square").x - 1.4:
		await _record(1.0 / FPS)
	Input.action_release(&"move_forward")
	await _record(0.4)
	var marta: Npc = _village.npc_spawner.get_npc("marta")
	_village.conversation.open(marta, _player)
	_village.conversation.visible = false
	_player.camera_yaw = PI
	_camera.current = true
	await _record(2.0)
	_village.conversation.send_message("Good day.")
	await _record(8.0)
	_village.conversation.send_message("Is it hot?")
	await _record(5.0)
	_village.conversation.send_message("I must go.")
	await _record(2.0)
	_village.conversation.close()
	await _record(0.5)
	Input.action_press(&"move_forward")
	await _record(3.5)


func _gesture() -> void:
	await _gesture_through("marta")


func _gesture_beard() -> void:
	await _gesture_through("brannoc")


func _gesture_elf() -> void:
	await _gesture_through("elowen")


func _gesture_through(id: String) -> void:
	var provider := FilmProvider.new()
	_village.add_child(provider)
	for reply: Array in [["Good day to you! Sit down, there is stew.", 4.5], ["Aye, it is hot enough.", 1.5],
			["That it is.", 1.5], ["Safe travels, then, and mind the road.", 5.0]]:
		provider.replies.append({"text": JSON.stringify({"mood": "happy", "speech": reply[0], "actions": []}, "", false),
				"delay_sec": reply[1]})
	_village.conversation.provider = provider
	for npc: Npc in _village.npc_spawner.get_npcs():
		_stand(npc.npc_id, AWAY + ALONG * 3.0 * npc.get_index(), Vector3.BACK)
	var npc: Npc = _village.npc_spawner.get_npc(id)
	npc.nameplate_range = 0.0
	_stand(id, Vector3(0.0, 0.0, -2.0), Vector3.BACK)
	_put_player(Vector3(0.0, 0.0, -0.4), Vector3.FORWARD)
	_look_from(Vector3(2.3, 1.3, -0.5), Vector3(0.1, 0.95, -1.8), 48.0)
	await _record(0.5)
	_village.conversation.open(npc, _player)
	_village.conversation.visible = false
	_camera.current = true
	await _record(1.5)
	_village.conversation.send_message("Good day.")
	await _record(6.0)
	_village.conversation.send_message("Is it hot?")
	await _record(3.15)  # Its gesture is just over: the hands are on their way down.
	_village.conversation.send_message("Good stew.")
	await _record(5.0)
	_village.conversation.send_message("I must go.")
	await _record(2.0)
	_village.conversation.close()
	await _record(2.0)


func _moods() -> void:
	await _talk_through("marta", MARTA_SAYS)


func _moods_beard() -> void:
	await _talk_through("brannoc", [["annoyed", "The Company again. Nobody asks what it costs to keep a forge lit all winter."],
			["happy", "Ha! That is the best news I have had since the thaw. Sit, sit."],
			["afraid", "You saw them? On the north road? How many, tell me, and how far off?"]])


func _moods_elf() -> void:
	await _talk_through("elowen", [["curious", "A leaf with silver veins, you say? Where did you find such a thing?"],
			["sad", "There were groves here once. I knew every tree of them by name."],
			["neutral", "The path by the river is dry. You may take it before evening."]])


func _moods_game() -> void:
	await _talk_through("marta", MARTA_SAYS, false)


## A talk with the NPC [param id] through [param says], [mood, speech] each, from
## [param close] by or through the player's own camera.
func _talk_through(id: String, says: Array, close := true) -> void:
	var provider := FilmProvider.new()
	_village.add_child(provider)
	for one: Array in says:
		provider.replies.append({"text": JSON.stringify({"mood": one[0], "speech": one[1], "actions": []}, "", false),
				"delay_sec": 4.0})
	_village.conversation.provider = provider
	for npc: Npc in _village.npc_spawner.get_npcs():
		_stand(npc.npc_id, AWAY + ALONG * 3.0 * npc.get_index(), Vector3.BACK)
	var npc: Npc = _village.npc_spawner.get_npc(id)
	_stand(id, Vector3(0.0, 0.0, -2.0), Vector3.BACK)
	_put_player(Vector3(0.0, 0.0, -0.4), Vector3.FORWARD)
	if close:
		npc.nameplate_range = 0.0
		var height := Gaze.eyes_of(npc).y - _on_ground(Vector3(0.0, 0.0, -2.0)).y
		_look_from(Vector3(0.6, height + 0.05, -0.25), Vector3(0.04, height - 0.03, -1.9), 14.0)
	await _record(3.0)
	_village.conversation.open(npc, _player)
	if close:
		_village.conversation.visible = false
		_camera.current = true
	await _record(2.0)
	for one: Array in says:
		_village.conversation.send_message("Go on.")
		await _record(7.5)
	_village.conversation.close()
	await _record(4.0)


func _view() -> void:
	await _walk_up_and_talk("marta", Vector3(0.0, 0.0, -2.0), Vector3.BACK)


func _view_off() -> void:
	root.get_node("GameSettings").set_value("talk_camera", false)
	await _view()
	root.get_node("GameSettings").set_value("talk_camera", true)


func _view_dwarf() -> void:
	var looks := CharacterAppearance.preset("elf")
	looks.set_value("height", 0.7)
	_player.set_appearance(looks)
	await _walk_up_and_talk("brannoc", Vector3(0.0, 0.0, -2.0), Vector3(0.6, 0.0, 1.0))


func _view_elf() -> void:
	_player.set_appearance(CharacterAppearance.preset("dwarf"))
	await _walk_up_and_talk("elowen", Vector3(0.0, 0.0, -2.0), Vector3(-0.6, 0.0, 1.0), true)


func _view_wall() -> void:
	# The wall faces the square; both stand along it.
	await _walk_up_and_talk("marta", Vector3(-17.0, 0.0, -4.1) - _village.get_place_position("square"), Vector3.BACK)


func _view_corner() -> void:
	_put_house(Vector3(-2.0, 0.0, 0.0))
	_put_house(Vector3(2.0, 0.0, -5.0))
	await _walk_up_and_talk("marta", Vector3(0.7, 0.0, -1.9), Vector3(0.7, 0.0, 1.0))


func _view_alley() -> void:
	_put_house(Vector3(-2.0, 0.0, -1.0))
	_put_house(Vector3(3.4, 0.0, -1.0))
	await _walk_up_and_talk("marta", Vector3(0.7, 0.0, -2.0), Vector3.BACK)


func _view_prop() -> void:
	var boiler: Node3D = load("res://scenes/world/props/boiler.tscn").instantiate()
	_village.add_child(boiler)
	boiler.global_position = _on_ground(Vector3(1.6, 0.0, -1.2))
	await _walk_up_and_talk("marta", Vector3(0.0, 0.0, -2.0), Vector3.BACK)


func _view_moved() -> void:
	_prepare_view("marta", Vector3(0.0, 0.0, -2.0), Vector3.BACK, 1.6)
	var fizzwick: Npc = _village.npc_spawner.get_npc("fizzwick")
	_stand("fizzwick", Vector3(6.0, 0.0, -0.9), -ALONG)
	await _record(1.0)
	_village.conversation.open(_village.npc_spawner.get_npc("marta"), _player)
	await _record(2.0)
	# He comes to stand where the camera is.
	fizzwick._set_target(_on_ground(Vector3(1.4, 0.0, -0.8)), 1.4)
	fizzwick.state = Npc.State.WANDERING
	await _record(7.0)
	var marta: Npc = _village.npc_spawner.get_npc("marta")
	for step in FPS:
		marta.global_position += Vector3(-0.8, 0.0, 0.3) / FPS
		await _record(1.0 / FPS)
	await _record(3.0)
	_village.conversation.close()
	await _record(2.0)


func _step() -> void:
	for one: Array in [["human", 2.0, 0.0], ["human", 1.6, 1.1], ["dwarf", 2.0, 0.0]]:
		_player.set_appearance(CharacterAppearance.preset(one[0]))
		_prepare_view("marta", Vector3(0.0, 0.0, -2.0), Vector3.BACK, one[1])
		_player.face(Vector3.FORWARD.rotated(Vector3.UP, one[2]))
		_player.hud.visible = false
		_look_from(Vector3(3.6, 1.1, -0.9), Vector3(0.0, 0.85, -0.9), 42.0)
		await _record(0.7)
		_village.conversation.open(_village.npc_spawner.get_npc("marta"), _player)
		_village.conversation.visible = false
		_camera.current = true
		await _record(2.0)
		_village.conversation.close()
		_village.conversation.visible = true
		await _record(1.0)


func _step_crate() -> void:
	var crate: Node3D = load("res://scenes/world/props/crate_big.tscn").instantiate()
	_village.add_child(crate)
	crate.global_position = _on_ground(Vector3(0.75, 0.0, -1.07))
	await _open_and_close(3.0)


func _step_closed() -> void:
	await _open_and_close(0.4)
	await _open_and_close(3.0)


## A talk with Marta from 2 m, closed after [param seconds]; the player then walks back.
func _open_and_close(seconds: float) -> void:
	_prepare_view("marta", Vector3(0.0, 0.0, -2.0), Vector3.BACK, 1.99)
	await _record(0.7)
	_player.interact()
	await _record(seconds)
	_village.conversation.close()
	Input.action_press(&"move_back")
	await _record(1.5)
	Input.action_release(&"move_back")


func _view_hearing() -> void:
	var tavern := _village.get_place_position("tavern")
	var square := _village.get_place_position("square")
	_prepare_view("marta", tavern - square + Vector3(-0.5, 0.0, -1.3), ALONG, 5.0)
	_stand("fizzwick", tavern - square + Vector3(-0.5, 0.0, 1.3), ALONG)
	var provider := FilmProvider.new()
	_village.add_child(provider)
	for reply: Array in [["curious", "Brannoc is a neighbour, and he wants his sword back. Where were you that morning, dear?"],
			["annoyed", "Hm! A sword doesn't walk off by itself. I'd know: I have tried to build one that does."]]:
		provider.replies.append({"text": JSON.stringify({"mood": reply[0], "speech": reply[1], "actions": [], "lean": "mild"},
				"", false), "delay_sec": 4.0})
	var conversation := _village.conversation
	provider.default_reply = {"text": JSON.stringify({"mood": "neutral", "speech": "So be it.", "actions": [], "lean": "mild"}),
			"delay_sec": 1.0}
	conversation.provider = provider
	var event := _village.events.record("theft", WorldEvents.PLAYER, "brannoc", "smithy", {"brannoc": true})
	_village.law._open("mossbrook", event.id, [])
	Input.action_press(&"move_forward")
	await _record(1.2)
	Input.action_release(&"move_forward")
	var judges: Array[Npc] = [_village.npc_spawner.get_npc("marta"), _village.npc_spawner.get_npc("fizzwick")]
	conversation.open_hearing(_village.law.cases[-1], judges, _player)
	await _record(2.5)
	for said: String in ["I only borrowed it.", "What do you think, Fizzwick?"]:
		conversation.send_message(said)
		await _record(6.0)
	conversation.close()
	await _record(2.0)


func _put_house(at: Vector3) -> void:
	var house: Node3D = load("res://scenes/world/props/home_b.tscn").instantiate()
	_village.add_child(house)
	house.global_position = _on_ground(at)


## The NPC [param id] stands at [param at], facing the player, who is [param distance] off.
func _prepare_view(id: String, at: Vector3, facing: Vector3, distance: float) -> void:
	for npc: Npc in _village.npc_spawner.get_npcs():
		_stand(npc.npc_id, AWAY + ALONG * 3.0 * npc.get_index(), Vector3.BACK)
	_stand(id, at, facing)
	_put_player(at + facing.normalized() * distance, -facing.normalized())
	_player.hud.visible = true


## The player walks up to the NPC [param id], talks and leaves, as the player sees it.
func _walk_up_and_talk(id: String, at: Vector3, facing: Vector3, with_quest := false) -> void:
	var provider := FilmProvider.new()
	_village.add_child(provider)
	var npc: Npc = _village.npc_spawner.get_npc(id)
	var actions := [{"type": "offer_quest", "title": "Glowcaps for the salve",
			"description": "Fetch three glowcaps from the standing stones, for the hedge-warden's salve.",
			"objectives": [{"type": "fetch", "item_id": "glowcap", "count": 3}],
			"reward": {"item_id": "healing_salve", "count": 1}}] if with_quest else []
	for one: Array in [["happy", "There you are! Sit down for a moment, and tell me how the road was.", []],
			["sad", "I don't know how much longer it can go on like this. But we do what we can.", actions]]:
		provider.replies.append({"text": JSON.stringify({"mood": one[0], "speech": one[1], "actions": one[2]}, "", false),
				"delay_sec": 4.0})
	_village.conversation.provider = provider
	_prepare_view(id, at, facing, 4.0)
	await _record(0.4)
	Input.action_press(&"move_forward")
	while _player.global_position.distance_to(npc.global_position) > 1.95:
		await _record(1.0 / FPS)
	Input.action_release(&"move_forward")
	await _record(0.6)
	_village.conversation.open(npc, _player)
	await _record(2.5)
	for said: String in ["Good day.", "How are things here?"]:
		_village.conversation.send_message(said)
		await _record(6.5)
	if with_quest:
		await _record(1.5)
		_village.conversation.decline_offer()
		await _record(3.0)
	_village.conversation.close()
	await _record(0.4)
	Input.action_press(&"move_back")
	await _record(1.6)
	Input.action_release(&"move_back")


func _evening() -> void:
	var tavern := _village.get_place_position("tavern")
	_stand("fizzwick", AWAY, Vector3.BACK)
	for npc: Npc in _village.npc_spawner.get_npcs():
		if npc.scheduled_place() == "tavern" and npc.npc_id != "fizzwick":
			npc.global_position = npc._spot_near("tavern")
	var path := NavigationServer3D.map_get_path(_village.get_navigation_map(),
			_village.get_place_position("square"), tavern, true)
	_player.global_position = path[0] + Vector3.UP * 0.2
	_player.camera_pitch = deg_to_rad(-6.0)
	Input.action_press(&"move_forward")
	var next := 1
	for step in FPS * 30:
		var to_next := path[next] - _player.global_position
		to_next.y = 0.0
		if to_next.length() < (0.4 if next < path.size() - 1 else 2.2):
			next += 1
			if next == path.size():
				break
			continue
		_player.camera_yaw = lerp_angle(_player.camera_yaw, atan2(-to_next.x, -to_next.z), 0.12)
		_player._apply_camera_rotation()
		await _record(1.0 / FPS)
	Input.action_release(&"move_forward")
	await _record(8.0)


func _company() -> void:
	_stand("marta", Vector3(-1.1, 0.0, -2.0), Vector3(0.4, 0.0, 1.0))
	_stand("brannoc", Vector3(0.3, 0.0, -2.6), Vector3.BACK)
	_stand("elowen", Vector3(1.5, 0.0, -1.7), Vector3(-0.7, 0.0, 1.0))
	_stand("fizzwick", AWAY, Vector3.BACK)
	_put_player(Vector3(0.0, 0.0, 12.0), ALONG)
	_look_from(Vector3(0.1, 1.6, 2.3), Vector3(0.2, 1.35, -2.0), 36.0)
	await _record(25.0)


## Stands the NPC [param id] at [param at] from the square's centre, facing
## [param facing], to stay there.
func _stand(id: String, at: Vector3, facing: Vector3) -> void:
	var npc: Npc = _village.npc_spawner.get_npc(id)
	npc.global_position = _on_ground(at)
	npc.face(facing)
	npc.current_place = npc.wanted_place()
	npc.state = Npc.State.AT_PLACE
	npc._pause_left = INF


func _put_player(at: Vector3, facing: Vector3) -> void:
	_player.global_position = _on_ground(at)
	_player.look_toward(facing)
	_player.camera_yaw = atan2(-facing.x, -facing.z)
	_player.camera_pitch = deg_to_rad(-8.0)
	_player._apply_camera_rotation()


func _look_from(from: Vector3, to: Vector3, fov: float) -> void:
	_camera = Camera3D.new()
	_camera.fov = fov
	_village.add_child(_camera)
	_camera.look_at_from_position(_on_ground(from) + Vector3.UP * from.y, _on_ground(to) + Vector3.UP * to.y)
	_camera.current = true


func _on_ground(at: Vector3) -> Vector3:
	var place := _village.get_place_position("square") + at
	place.y = (_village.get_node("Mossbrook/Terrain") as Terrain).get_height(place.x, place.z)
	return place


func _record(seconds: float) -> void:
	for step in maxi(1, roundi(seconds * FPS)):
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(_dir.path_join("frame_%04d.png" % _frame))
		_frame += 1
