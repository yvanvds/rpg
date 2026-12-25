extends SceneTree
## Renders the face look test (#285): what a face can do, for the owner to judge
## (docs/design/player-character.md, "Faces that move"). Each sheet is one image of the
## faces in FACES (a row each): the race presets, two faces with every face slider at
## an end, and two bearded ones.
##
## The sheets ([constant SHEETS]):
## - "moods": the seven moods (CharacterFace.MOODS), from the front and three-quarter.
## - "shapes": every expression shape alone, at full weight.
## - "eyes": the eyes turned as far as they go, half and whole blinks, a blink
##   while looking down and one in a narrowed eye, from close by.
## - "talk": the moods on Marta, Brannoc and Elowen in the real village, from the
##   player's side of a talk, with the player in view, shown as the game shows them
##   ([method FaceLife.feel]): "neutral" is the NPC's own face at rest.
##
## Each writes <out>/<sheet>.png. It needs a real renderer, not --headless. From the
## repo root:
##
##     xvfb-run -a godot --path . -s tools/render_face_look_test.gd -- [--out DIR] [--only SHEET]... [--face NAME]... [--tile PIXELS] [--live]
##
## --face takes a name of [constant FACES], and leaves "talk" alone.
## The faces are baked, as the game's NPCs are, or with --live blend-shaped, as in the
## character creator. --out defaults to user://face_look_test. The output is a review
## render, not an asset: nothing is committed.

const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
const ENVIRONMENT := preload("res://scenes/env/world_environment.tscn")
const VILLAGE := preload("res://scenes/world/village.tscn")
const SAVE_ROOT := "user://face_look_test_saves"
const RENDER_HAIR := preload("res://tools/render_hair.gd")
const SHEETS: Array[String] = ["moods", "shapes", "eyes", "talk"]
## The rows: a race's preset with the hair and the beard given, or with "seed", every
## face slider at one of its ends, picked by it.
const FACES := [
	{"name": "human", "race": "human", "hair": "hair_crop_side_part", "hair_color": "#4a3324"},
	{"name": "elf", "race": "elf", "hair": "hair_half_up_knot", "hair_color": "#d8c08e", "eye_color": "#4f7a5a"},
	{"name": "dwarf", "race": "dwarf", "hair": "hair_pixie_cut", "hair_color": "#7a3b22"},
	{"name": "extreme 1", "race": "human", "seed": 3, "hair": "", "hair_color": "#4a3324"},
	{"name": "extreme 2", "race": "human", "seed": 8, "hair": "", "hair_color": "#1e1915", "skin_color": "#b8aca4"},
	{"name": "full beard", "race": "human", "hair": "hair_crop_side_part", "beard": "beard_full", "hair_color": "#6b4a2b"},
	{"name": "braided beard", "race": "dwarf", "hair": "hair_receding_long", "beard": "beard_braided",
			"hair_color": "#a8542c"},
]
const EYE_POSES := [
	{"name": "at rest"},
	{"name": "left", "eyes": Vector2(30.0, 0.0)},
	{"name": "right", "eyes": Vector2(-30.0, 0.0)},
	{"name": "up", "eyes": Vector2(0.0, 20.0)},
	{"name": "down", "eyes": Vector2(0.0, -24.0)},
	{"name": "down and left", "eyes": Vector2(30.0, -24.0)},
	{"name": "half a blink", "shapes": {&"blink_l": 0.5, &"blink_r": 0.5}},
	{"name": "blink", "shapes": {&"blink_l": 1.0, &"blink_r": 1.0}},
	{"name": "left eye shut", "shapes": {&"blink_l": 1.0}},
	{"name": "blink, looking down", "eyes": Vector2(0.0, -24.0), "shapes": {&"blink_l": 1.0, &"blink_r": 1.0}},
	{"name": "blink, narrowed", "shapes": {&"blink_l": 1.0, &"blink_r": 1.0, &"lids_narrow": 1.0}},
	{"name": "blink, wide", "shapes": {&"blink_l": 1.0, &"blink_r": 1.0, &"lids_wide": 1.0}},
]
const FOV := 26.0
## How long a mood in "talk" has been felt when its picture is taken, in seconds: the one
## before is gone, and it is still at its strongest (FaceLife.FEEL_RATE, PEAK_SEC).
const MOOD_SEC := 1.3

var _live := false
var _only_faces: PackedStringArray = []


func _init() -> void:
	# What it puts somewhere is there at once, and not a physics step later (#354).
	physics_interpolation = false
	var args := OS.get_cmdline_user_args()
	var out := "user://face_look_test"
	var sheets: Array[String] = []
	var tile := 300
	var i := 0
	while i < args.size():
		if args[i] == "--live":
			_live = true
		elif args[i] == "--out" and i + 1 < args.size():
			i += 1
			out = args[i]
		elif args[i] == "--face" and i + 1 < args.size():
			i += 1
			_only_faces.append(args[i])
		elif args[i] == "--tile" and i + 1 < args.size() and args[i + 1].to_int() >= 32:
			i += 1
			tile = args[i].to_int()
		elif args[i] == "--only" and i + 1 < args.size() and args[i + 1] in SHEETS:
			i += 1
			sheets.append(args[i])
		else:
			_fail("unknown argument %s (the sheets: %s)" % [args[i], ", ".join(SHEETS)])
			return
		i += 1
	if DisplayServer.get_name() == "headless":
		_fail("needs a real renderer: run it under xvfb-run, not --headless")
		return
	_render_all.call_deferred(out, sheets if not sheets.is_empty() else SHEETS, tile)


func _fail(message: String) -> void:
	push_error("render_face_look_test.gd: " + message)
	quit(2)


func _render_all(out: String, sheets: Array[String], tile: int) -> void:
	DirAccess.make_dir_recursive_absolute(out)
	for sheet in sheets:
		var image: Image = await call("_" + sheet, tile)
		var path := out.path_join(sheet + ".png")
		image.save_png(path)
		print("render_face_look_test.gd: wrote %s" % ProjectSettings.globalize_path(path))
	quit(0)


func _moods(tile: int) -> Image:
	var poses := []
	for mood: String in CharacterFace.MOODS:
		for turn: float in [0.0, -38.0]:
			poses.append({"name": mood if turn == 0.0 else "", "shapes": CharacterFace.mood(mood), "turn": turn})
	return await _faces(poses, tile, 0.62, 0.05)


func _shapes(tile: int) -> Image:
	var poses := [{"name": "at rest"}]
	for shape in CharacterFace.SHAPES:
		poses.append({"name": shape, "shapes": {shape: 1.0}, "turn": -18.0})
	return await _faces(poses, tile, 0.62, 0.05)


func _eyes(tile: int) -> Image:
	return await _faces(EYE_POSES, tile, 0.42, 0.075)


## A row for each of FACES, in each of [param poses], the camera [param distance] away
## and level with [param above] the head joint.
func _faces(poses: Array, tile: int, distance: float, above: float) -> Image:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(tile, tile)
	viewport.own_world_3d = true
	viewport.msaa_3d = ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d", Viewport.MSAA_DISABLED)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	viewport.add_child(ENVIRONMENT.instantiate())
	var camera := Camera3D.new()
	camera.fov = FOV
	viewport.add_child(camera)
	var rows := []
	for described: Dictionary in FACES:
		if not _only_faces.is_empty() and not described.name in _only_faces:
			continue
		var model: Node3D = BASE_BODY.instantiate()
		viewport.add_child(model)
		var looks := _looks(described)
		if _live:
			looks.apply(model)
		else:
			looks.bake(model)
		RENDER_HAIR.stand(model)
		var skeleton: Skeleton3D = CharacterAppearance._skeleton(model)
		var face := CharacterFace.of(model)
		var tiles: Array[Image] = []
		for pose: Dictionary in poses:
			model.rotation_degrees.y = pose.get("turn", 0.0)
			face.set_shapes(pose.get("shapes", {}))
			var eyes: Vector2 = pose.get("eyes", Vector2.ZERO)
			face.turn_eyes(Vector2(deg_to_rad(eyes.x), deg_to_rad(eyes.y)))
			var joint := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(&"Head")).origin
			var size := skeleton.get_bone_pose_scale(skeleton.find_bone(&"Head")).x
			var middle := Vector3(joint.x, joint.y + above * size, 0.0)
			camera.look_at_from_position(middle + Vector3(0.0, 0.0, distance + 0.12), middle)
			for frame in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			tiles.append(viewport.get_texture().get_image())
		rows.append({"label": described.name, "tiles": tiles})
		model.queue_free()
		await process_frame
	viewport.queue_free()
	return await _compose(rows, poses.map(func(pose: Dictionary) -> String: return pose.name), Vector2i(tile, tile))


func _looks(described: Dictionary) -> CharacterAppearance:
	var looks := CharacterAppearance.preset(described.race)
	if described.has("seed"):
		var rng := RandomNumberGenerator.new()
		rng.seed = described.seed
		for slider in looks.definitions.sliders:
			if CharacterAppearance.in_group(slider, "face") and looks.races.applies(looks.race, slider.id):
				looks.sliders[slider.id] = looks.races.slider_range(looks.race, slider.id)[rng.randi_range(0, 1)]
	looks.hair = described.hair
	looks.beard = described.get("beard", "")
	looks.hair_color = Color.html(described.hair_color)
	for kind in ["skin", "eye"]:
		if described.has(kind + "_color"):
			looks.set_color(kind, Color.html(described[kind + "_color"]))
	return looks


func _talk(tile: int) -> Image:
	root.get_node("SaveSystem").root_dir = SAVE_ROOT
	var clock: Node = root.get_node("GameClock")
	clock.paused = true
	clock.set_time(11.0)
	var village: Village = VILLAGE.instantiate()
	var player: Player = village.get_node("%Player")
	player.capture_mouse = false
	root.add_child(village)
	player.set_appearance(_looks(FACES[0]))
	player.hud.visible = false
	while not village.is_navigation_ready():
		await physics_frame
	root.size = Vector2i(tile * 16 / 9, tile)
	var rows := []
	var camera := Camera3D.new()
	camera.fov = 24.0
	village.add_child(camera)
	var spot := village.get_place_position("square")
	for id: String in ["marta", "brannoc", "elowen"]:
		# The others out of the way, each on a place of its own, or they push each other. They
		# stay there, or they walk into the picture.
		for other: Npc in village.npc_spawner.get_npcs():
			other.set_physics_process(other.npc_id == id)
			other.global_position = spot + Vector3(8.0 + 2.0 * other.get_index(), 0.0, 12.0)
		await physics_frame
		await physics_frame
		var npc: Npc = village.npc_spawner.get_npc(id)
		npc.nameplate_range = 0.0
		npc.global_position = spot
		npc.face(Vector3.BACK)
		npc.current_place = npc.wanted_place()
		npc.state = Npc.State.AT_PLACE
		npc._pause_left = INF
		player.global_position = spot + Vector3(0.0, 0.1, 1.5)
		player.look_toward(Vector3.FORWARD)
		var eyes := Gaze.eyes_of(npc)
		camera.look_at_from_position(spot + Vector3(0.62, 1.7, 2.1), Vector3(spot.x + 0.08, eyes.y - 0.05, eyes.z))
		camera.current = true
		var tiles: Array[Image] = []
		for mood: String in CharacterFace.MOODS:
			# The NPC's own FaceLife sets the whole face every frame, so the mood goes through it.
			npc.face_life.feel(mood)
			var shown := 0.0
			# The head has to turn to the player first. No picture in the middle of a blink.
			while shown < (2.5 if tiles.is_empty() else MOOD_SEC) or npc.face_life._blink_time >= 0.0:
				await process_frame
				shown += npc.get_process_delta_time()
			await RenderingServer.frame_post_draw
			tiles.append(root.get_texture().get_image())
		rows.append({"label": id, "tiles": tiles})
	village.free()
	return await _compose(rows, CharacterFace.MOODS.keys(), root.size)


## One image of [param rows], a tile for each of [param columns], with captions.
func _compose(rows: Array, columns: Array, tile: Vector2i) -> Image:
	var caption := 30
	var viewport := SubViewport.new()
	viewport.size = Vector2i(tile.x * columns.size(), caption + tile.y * rows.size())
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	for column in columns.size():
		_caption(viewport, columns[column], Vector2(column * tile.x + 6, 2))
	for row in rows.size():
		for column in columns.size():
			var picture := TextureRect.new()
			picture.texture = ImageTexture.create_from_image(rows[row].tiles[column])
			picture.position = Vector2(column * tile.x, caption + row * tile.y)
			viewport.add_child(picture)
		_caption(viewport, rows[row].label, Vector2(6, caption + row * tile.y))
	for frame in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	viewport.queue_free()
	return image


func _caption(parent: Node, text: String, at: Vector2) -> void:
	var label := Label.new()
	label.text = text
	label.position = at
	parent.add_child(label)
