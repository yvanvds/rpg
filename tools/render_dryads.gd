extends SceneTree
## Renders dryads for a look by eye (docs/design/dryads.md; #385): from the front beside a human, from close by, from
## behind, walking and in each mood.
##
##     xvfb-run -a godot --path . -s tools/render_dryads.gd -- --out DIR [--only NAME]... [--view VIEW]...
##
##     xvfb-run -a godot --path . --fixed-fps 30 --resolution 1280x720 -s tools/render_dryads.gd -- --out DIR --film 1
##
## With --film it makes a film's frames of them in the running game instead (<out>/film/frame_NNNN.jpg): two as NPCs among
## oaks in the village, that walk past a human player and then talk with them, through several moods. Join them with
## ffmpeg -framerate 30.
##
## The names are [constant DRYADS]'s, the views [constant VIEWS]'s. Each picture is <out>/<name>_<view>.png. The output is
## for review, not an asset: nothing is committed.

const RenderHair := preload("res://tools/render_hair.gd")
const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
const ENVIRONMENT := preload("res://scenes/env/world_environment.tscn")
## Different persons, as their sheets' "body" would have them.
const DRYADS := {
	"oak": {"race": "dryad", "tree": "oak", "eye_color": "#e0a030", "sliders": {"dryad_gnarl": 0.9, "dryad_leaves": 0.4, "dryad_season": 0.75,
			"dryad_branches": 0.9, "shoulders": 0.6, "muscle": 0.6, "height": 0.3}},
	"beech": {"race": "dryad", "tree": "beech", "eye_color": "#9fc04a", "sliders": {"dryad_gnarl": 0.35, "dryad_leaves": 0.8, "dryad_season": 0.3,
			"height": -0.2, "shoulders": -0.4}},
	"birch": {"race": "dryad", "tree": "birch", "eye_color": "#e8c860", "sliders": {"dryad_gnarl": 0.3, "dryad_leaves": 0.45, "dryad_season": 1.0,
			"dryad_branches": 0.4, "height": 0.2}},
	"willow": {"race": "dryad", "tree": "willow", "eye_color": "#b8d060", "sliders": {"dryad_gnarl": 0.05, "dryad_leaves": 0.9, "dryad_season": 0.4,
			"weight": -0.6, "leg_length": 0.5}},
}
## Which height the camera looks at (or how far over the head joint), how much it sees from top to bottom, how
## far to the side, and which way the dryad is turned.
const VIEWS := {
	"front": {"size": Vector2i(900, 1000), "look": 1.06, "sees": 2.4, "x": 0.45, "turn": 0.0, "human": true, "distance": 4.5},
	"close": {"size": Vector2i(900, 1000), "over": -0.05, "sees": 0.85, "x": 0.0, "turn": -18.0, "distance": 2.2},
	"back": {"size": Vector2i(620, 1000), "look": 1.06, "sees": 2.4, "x": 0.0, "turn": 150.0, "distance": 4.5},
	"walk": {"size": Vector2i(620, 1000), "look": 1.06, "sees": 2.4, "x": 0.0, "turn": -50.0, "distance": 4.5, "poses": [0.0, 0.25, 0.5]},
	"moods": {"size": Vector2i(480, 560), "over": 0.06, "sees": 0.40, "x": 0.0, "turn": -12.0, "distance": 1.6,
			"moods": ["neutral", "happy", "angry", "sad", "afraid"]},
}
const APART := 0.95
const VILLAGE := preload("res://scenes/world/village.tscn")
const OAK := preload("res://assets/trees/oak.scn")
const FPS := 30
## Where the wood is, from the village's square, and what is said there: who, the mood and the words.
const WOOD_PLACE := "forest_edge"
const SAYS := {
	"oak": [["neutral", "You walk loudly, for something so small. Stand still a moment, and listen."],
			["angry", "They cut the old grove for a chimney. I was a seed when it was old."],
			["happy", "Ha! You brought water. The others only ever bring an axe."]],
	"birch": [["curious", "What is that on your back? Is it dead, or is it sleeping?"],
			["sad", "The glowcaps are fading. I counted fewer of them this spring."]],
}


## Streams its replies in by the film's time, which isn't the clock's.
class FilmProvider:
	extends FakeAiProvider

	func _poll_job(job: AiJob) -> AiResult:
		var text: String = job.data.reply.text
		var share := (Engine.get_process_frames() - int(job.data.started_frame)) / (float(job.data.reply.delay_sec) * FPS)
		if share >= 1.0:
			return _result_from_reply(text, job.schema)
		_emit_partial(job, text.left(int(text.length() * share)))
		return null


class Hour extends Node:
	var hour := 10.0


func _init() -> void:
	physics_interpolation = false
	_run.call_deferred(OS.get_cmdline_user_args())


func _run(args: PackedStringArray) -> void:
	var chosen := {"--out": [], "--only": [], "--view": [], "--film": []}
	for i in range(0, args.size(), 2):
		if not chosen.has(args[i]) or i + 1 >= args.size():
			push_error("render_dryads: unknown argument %s" % args[i])
			quit(1)
			return
		chosen[args[i]].append(args[i + 1])
	var out: String = chosen["--out"][0] if not chosen["--out"].is_empty() else "user://dryads"
	DirAccess.make_dir_recursive_absolute(out)
	if not chosen["--film"].is_empty():
		await _film(out.path_join("film"))
		quit()
		return
	for id: String in chosen["--only"] if not chosen["--only"].is_empty() else DRYADS.keys():
		for view: String in chosen["--view"] if not chosen["--view"].is_empty() else VIEWS.keys():
			var images := await _view(DRYADS[id], VIEWS[view])
			var size := images[0].get_size()
			var sheet := Image.create(size.x * images.size(), size.y, false, images[0].get_format())
			for i in images.size():
				sheet.blit_rect(images[i], Rect2i(Vector2i.ZERO, size), Vector2i(size.x * i, 0))
			var file := out.path_join("%s_%s.png" % [id, view])
			sheet.save_png(file)
			print("wrote ", ProjectSettings.globalize_path(file))
	quit()


func _view(body: Dictionary, view: Dictionary) -> Array[Image]:
	var viewport := SubViewport.new()
	viewport.size = view.size
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var environment := ENVIRONMENT.instantiate()
	viewport.add_child(environment)
	var clock := Hour.new()
	viewport.add_child(clock)
	var cycle := SunCycle.new()
	cycle.clock = clock
	cycle.world_environment = environment
	viewport.add_child(cycle)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	ground.mesh.size = Vector2(60, 60)
	var earth := StandardMaterial3D.new()
	earth.albedo_color = Color(0.36, 0.38, 0.27)
	earth.roughness = 1.0
	ground.material_override = earth
	viewport.add_child(ground)

	var dryad := NpcBody.build({"age": 200, "race": "dryad", "body": body}, null, viewport)
	dryad.rotation_degrees.y = view.turn
	if view.get("human", false):
		var human: Node3D = BASE_BODY.instantiate()
		viewport.add_child(human)
		human.position.x = APART
		CharacterGear.wear_underwear(human)
		CharacterGear.wear(human, GearPiece.find("leather_jerkin"))
		var looks := CharacterAppearance.preset("human")
		looks.hair = "hair_short_curls"
		looks.set_color("hair", Color.html("#4a3322"))
		looks.bake(human)
		RenderHair.pose_at(human, &"idle", 0.0)

	var camera := Camera3D.new()
	viewport.add_child(camera)
	camera.current = true
	camera.fov = rad_to_deg(2.0 * atan(view.sees / 2.0 / view.distance))
	var images: Array[Image] = []
	for shot: Variant in view.get("poses", view.get("moods", [0.0])):
		RenderHair.pose_at(dryad, &"walk" if view.has("poses") else &"idle", shot if view.has("poses") else 0.0)
		if view.has("moods"):
			CharacterFace.of(dryad).set_shapes(CharacterFace.mood(shot))
		var skeleton := Gaze.skeleton_of(dryad)
		var head := skeleton.get_bone_global_pose(skeleton.find_bone(&"Head")).origin.y
		var look: float = view.look if view.has("look") else head + view.over
		# At eye level, so that a full figure is looked at slightly from above.
		camera.look_at_from_position(Vector3(view.x, maxf(1.62, look), view.distance), Vector3(view.x, look, 0.0))
		for frame in 5:
			await process_frame
		await RenderingServer.frame_post_draw
		images.append(viewport.get_texture().get_image())
	viewport.queue_free()
	await process_frame
	return images


var _village: Village
var _player: Player
var _camera: Camera3D
var _dir := ""
var _frame := 0


func _film(dir: String) -> void:
	_dir = dir
	DirAccess.make_dir_recursive_absolute(dir)
	root.get_node("SaveSystem").root_dir = "user://dryad_film_saves"
	var clock: Node = root.get_node("GameClock")
	clock.paused = true
	clock.set_time(10.5)
	_village = VILLAGE.instantiate()
	_player = _village.get_node("%Player")
	_player.capture_mouse = false
	root.add_child(_village)
	var looks := CharacterAppearance.preset("human")
	looks.hair = "hair_short_curls"
	looks.set_color("hair", Color.html("#4a3322"))
	_player.set_appearance(looks)
	_player.equipment.load_dict(Equipment.from_entries(root.get_node("WorldData"), {"chest": "homespun_tunic"}).to_dict())
	_player.hud.visible = false
	while not _village.is_navigation_ready():
		await physics_frame
	for npc: Npc in _village.npc_spawner.get_npcs():
		_stand(npc, Vector3(0.0, 0.0, 60.0), Vector3.BACK)
	_plant()
	_camera = Camera3D.new()
	_village.add_child(_camera)
	var oak := _spawn("oak")
	var birch := _spawn("birch")

	# They come out of the wood, past the player.
	_stand(oak, Vector3(-0.9, 0.0, -10.0), Vector3.BACK)
	_stand(birch, Vector3(1.1, 0.0, -11.5), Vector3.BACK)
	_put_player(Vector3(2.3, 0.0, -1.5), Vector3(-0.6, 0.0, -1.0))
	_look_from(Vector3(0.6, 1.65, 2.6), Vector3(0.3, 1.1, -6.0), 45.0)
	await _record(1.0)
	for npc: Npc in [oak, birch]:
		npc._set_target(npc.global_position + Vector3.BACK * 16.0, npc.body_wander_speed())
		npc.state = Npc.State.WANDERING
	await _record(9.0)

	# From the side, walking, from head to foot.
	_stand(oak, Vector3(-4.0, 0.0, -3.0), Vector3.RIGHT)
	_stand(birch, Vector3(-5.6, 0.0, -4.0), Vector3.RIGHT)
	_put_player(Vector3(3.0, 0.0, -5.5), Vector3(-0.6, 0.0, 0.4))
	_look_from(Vector3(-0.6, 1.5, 1.8), Vector3(-0.6, 0.95, -3.4), 48.0)
	for npc: Npc in [oak, birch]:
		npc._set_target(npc.global_position + Vector3.RIGHT * 14.0, npc.body_wander_speed())
		npc.state = Npc.State.WANDERING
	await _record(5.5)

	for id: String in SAYS:
		var npc := oak if id == "oak" else birch
		_stand(birch if npc == oak else oak, Vector3(-2.6, 0.0, -4.4), Vector3(0.5, 0.0, 1.0))
		_stand(npc, Vector3(0.0, 0.0, -3.0), Vector3.BACK)
		_put_player(Vector3(0.0, 0.0, -1.4), Vector3.FORWARD)
		var provider := FilmProvider.new()
		_village.add_child(provider)
		for one: Array in SAYS[id]:
			provider.replies.append({"text": JSON.stringify({"mood": one[0], "speech": one[1], "actions": []}, "", false), "delay_sec": 3.5})
		_village.conversation.provider = provider
		var eyes := npc.eye_position().y - _on_ground(Vector3(0.0, 0.0, -3.0)).y
		_look_from(Vector3(0.95, eyes + 0.02, -1.35), Vector3(0.0, eyes - 0.0, -2.95), 19.0)
		await _record(0.6)
		_village.conversation.open(npc, _player)
		_village.conversation.visible = false
		_camera.current = true
		await _record(1.4)
		for one: Array in SAYS[id]:
			_village.conversation.send_message("Go on.")
			await _record(5.5)
		_village.conversation.close()
		_village.conversation.visible = true
	print("wrote %d frames to %s" % [_frame, ProjectSettings.globalize_path(_dir)])


func _spawn(id: String) -> Npc:
	var world: Node = root.get_node("WorldData")
	var sheet: Dictionary = world.get_npc("elowen").duplicate(true)
	sheet.merge({"id": id, "name": id.capitalize(), "race": "dryad", "body": DRYADS[id], "resting_mood": "neutral"}, true)
	world.npcs[id] = sheet
	var npc: Npc = load("res://scenes/npc/npc.tscn").instantiate()
	npc.setup(id, sheet, _village, _player, root.get_node("GameClock"))
	npc.equipment = NpcBody.equipment(sheet, world)
	npc.nameplate_range = 0.0
	_village.npc_spawner.add_child(npc)
	return npc


## Oaks round the place, with a clearing.
func _plant() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var planted := PackedVector3Array()
	for i in 400:
		var at := Vector3(rng.randf_range(-20.0, 20.0), 0.0, rng.randf_range(-32.0, 1.0))
		if absf(at.x) < 3.4 and at.z > -13.0 or at.z > -6.5 and absf(at.x) < 7.0 \
				or Array(planted).any(func(other: Vector3) -> bool: return other.distance_to(at) < 4.2):
			continue
		planted.append(at)
		var tree: Node3D = OAK.instantiate()
		_village.add_child(tree)
		tree.global_position = _on_ground(at)
		tree.rotation.y = rng.randf() * TAU
		tree.scale = Vector3.ONE * rng.randf_range(0.8, 1.2)


func _stand(npc: Npc, at: Vector3, facing: Vector3) -> void:
	npc.global_position = _on_ground(at)
	npc.velocity = Vector3.ZERO
	npc.face(facing)
	npc.current_place = npc.wanted_place()
	npc.state = Npc.State.AT_PLACE
	npc._pause_left = INF
	npc.reset_physics_interpolation()


func _put_player(at: Vector3, facing: Vector3) -> void:
	_player.global_position = _on_ground(at)
	_player.look_toward(facing)
	_player.reset_physics_interpolation()


func _look_from(from: Vector3, to: Vector3, fov: float) -> void:
	_camera.fov = fov
	_camera.look_at_from_position(_on_ground(from) + Vector3.UP * from.y, _on_ground(to) + Vector3.UP * to.y)
	_camera.reset_physics_interpolation()
	_camera.current = true


func _on_ground(at: Vector3) -> Vector3:
	var place := _village.get_place_position(WOOD_PLACE) + at
	place.y = (_village.get_node("Mossbrook/Terrain") as Terrain).get_height(place.x, place.z)
	return place


func _record(seconds: float) -> void:
	for step in maxi(1, roundi(seconds * FPS)):
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(_dir.path_join("frame_%04d.jpg" % _frame), 0.92)
		_frame += 1
