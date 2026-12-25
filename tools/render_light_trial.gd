extends SceneTree
## Pictures and frame times of the trial of a smoother light (#284; docs/design/art-direction.md,
## "The trial of a smoother light"), each beside the light as it is, for the owner to judge. It
## needs the built world and a GPU, and a user:// of its own, because it changes the graphics
## settings:
##
##     XDG_DATA_HOME=DIR/xdg xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . \
##         -s tools/render_light_trial.gd -- --out DIR
##     ... -- --out DIR --only face --time dusk --person dark --settings defaults      # each repeatable
##     ... -- --out DIR --measure                                                      # the frame times instead
##
## The sheets of --only:
## - face, side (the ear and the neck), bust, body, chest, lantern: from the same place in the
##   banded and the smooth light, a row for each of LightTrial.TIMES; the first four with each
##   person.
## - moods: every expression, on the light and the dark skin, in the sun and by the lantern.
## - choices: the face and the bust in the present light, in that with more and softer bands, in
##   the engine's own light on the trial's materials, and in the trial's.
## - play: what the player sees, 1920 x 1080 each.
## Each picture is also saved alone, in DIR/single.
##
## --measure puts twenty people in view and takes the time of a frame in both lights by turns,
## ROUNDS times.

const SCENE := "res://scenes/debug/world_walk.tscn"
const LightTrial := preload("res://scripts/debug/light_trial.gd")
const SIZE := Vector2i(1920, 1080)
const TILE := 720
## Metres from the eyes to the camera, degrees to the person's left, degrees that it sees, and how
## far under the eyes it looks.
const VIEWS := {
	"face": [0.95, 18.0, 19.0, 0.035],
	"side": [0.8, 62.0, 22.0, 0.05],
	"bust": [1.75, -20.0, 26.0, 0.25],
	"body": [4.3, 12.0, 27.0, 0.8],
}
## The same, from the prop's middle: metres, degrees round, degrees it sees, degrees down.
const PROP_VIEWS := {"chest": [2.1, 12.0, 30.0, 24.0], "lantern": [1.15, 8.0, 30.0, 12.0]}
const SHEETS := ["face", "side", "bust", "body", "chest", "lantern", "moods", "choices", "play"]
const SETTINGS := {
	"defaults": {},
	"sdfgi": {"gi": "sdfgi", "ssao": "medium", "ssil": "high", "ssr": "medium", "volumetric_fog": "medium",
		"contact_shadows": "medium", "screen_aa": "fxaa"},
}
const LIGHTS := {"banded": false, "smooth": true}
const ROUNDS := 6
const SETTLE := 60
const TIMED := 200
const CROWD := 20

var _walk: Node3D
var _trial: LightTrial
var _camera: Camera3D
var _out := ""
var _asked := {"--only": [], "--time": [], "--person": [], "--settings": []}


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var known := {"--only": SHEETS, "--time": LightTrial.TIMES.keys(), "--settings": SETTINGS.keys(),
			"--person": LightTrial.PEOPLE.map(func(person: Dictionary) -> String: return person.name)}
	var measure := false
	var args := Array(OS.get_cmdline_user_args())
	while not args.is_empty():
		var option: String = args.pop_front()
		if option == "--measure":
			measure = true
			continue
		var value: String = args.pop_front() if not args.is_empty() else ""
		if option == "--out" and not value.is_empty():
			_out = value
		elif known.has(option) and value in known[option]:
			_asked[option].append(value)
		else:
			_fail("it does not know \"%s %s\"" % [option, value])
			return
	if _out.is_empty() or DisplayServer.get_name() == "headless":
		_fail("give a folder for the pictures: --out DIR" if _out.is_empty() else "it draws, so run it under xvfb-run")
		return
	if OS.get_environment("XDG_DATA_HOME").is_empty():
		_fail("give it a user:// of its own with XDG_DATA_HOME, because it changes the graphics settings")
		return
	for option: String in _asked:
		if _asked[option].is_empty():
			_asked[option] = known[option]
	DirAccess.make_dir_recursive_absolute(_out.path_join("single"))

	_walk = load(SCENE).instantiate()
	_walk.read_arguments = false
	_walk.trial = LightTrial.ID
	(_walk.get_node(^"%Player") as Player).capture_mouse = false
	root.add_child(_walk)
	if not _walk.problem.is_empty():
		_fail(_walk.problem)
		return
	_trial = _walk.light_trial
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = SIZE
	(_walk.get_node(^"Ui") as CanvasLayer).hide()
	_walk.player.hud.hide()
	_walk.player.hud.toasts.hide()
	_camera = Camera3D.new()
	_camera.near = 0.05
	_camera.far = 30000.0
	_walk.add_child(_camera)
	_camera.make_current()
	_walk.terrain.set_camera(_camera)
	# Everyone looks straight ahead and holds still.
	_trial.watching = false
	for model: Node3D in _trial.people.values():
		Gaze.of(model).let_go()
	for frame in 90:
		await physics_frame
	for player: AnimationPlayer in _walk.find_children("*", "AnimationPlayer", true, false):
		player.pause()
	for settings: String in _asked["--settings"]:
		root.get_node(^"GameSettings").reset()
		root.get_node(^"GameSettings").set_values(SETTINGS[settings])
		Engine.max_fps = 0
		if measure:
			root.size = SIZE
			await _measure(settings)
			continue
		for sheet: String in _asked["--only"]:
			match sheet:
				"moods":
					await _moods(settings)
				"choices":
					await _choices(settings)
				"play":
					await _play(settings)
				_:
					await _pairs(sheet, settings)
	quit()


## A row for each time, and the two lights beside each other.
func _pairs(sheet: String, settings: String) -> void:
	root.size = Vector2i(TILE, TILE)
	var who: Array = _asked["--person"] if VIEWS.has(sheet) else [""]
	var rows := []
	for time: String in _asked["--time"]:
		_trial.set_time(time)
		var row := {}
		for person: String in who:
			_look(sheet, person)
			await _wait(40 if settings == "sdfgi" else 6)
			for light: String in LIGHTS:
				_trial.set_smooth(LIGHTS[light])
				row["%s %s" % [person, light]] = await _picture([sheet, person, time, settings, light], 12)
		rows.append([LightTrial.TIMES[time].name, row])
	await _sheet("%s_%s" % [sheet, settings], rows)


func _moods(settings: String) -> void:
	root.size = Vector2i(TILE, TILE)
	var rows := []
	for mood: String in CharacterFace.MOODS:
		_trial.set_mood(mood)
		var row := {}
		for time: String in ["sun", "lamp"]:
			_trial.set_time(time)
			for person: String in ["light", "dark"]:
				_look("face", person)
				await _wait(40 if settings == "sdfgi" else 6)
				for light: String in LIGHTS:
					_trial.set_smooth(LIGHTS[light])
					row["%s, %s %s" % [time, person, light]] = await _picture(["mood", mood, person, time, settings, light], 12)
		rows.append([mood, row])
	_trial.set_mood("neutral")
	await _sheet("moods_" + settings, rows)


func _choices(settings: String) -> void:
	root.size = Vector2i(TILE, TILE)
	var rows := []
	for time: String in ["sun", "dusk", "lamp"]:
		_trial.set_time(time)
		for view: String in ["face", "bust"]:
			var row := {}
			_look(view, "light")
			for choice: String in ["as it is", "more bands", "the engine's", "smooth"]:
				_trial.set_smooth(choice in ["the engine's", "smooth"])
				if choice in ["more bands", "the engine's"]:
					_swap(_trial.people.light, _with_more_bands if choice == "more bands" else _without_own_light)
				await _wait(40 if settings == "sdfgi" else 6)
				row[choice] = await _picture(["choice", view, time, settings, choice.replace(" ", "_").replace("'", "")], 12)
			rows.append([LightTrial.TIMES[time].name, row])
	_trial.set_smooth(true)
	await _sheet("choices_" + settings, rows)


## Gives every mesh of [param model] what [param change] makes of the material it shows now.
func _swap(model: Node, change: Callable) -> void:
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for surface in mesh.mesh.get_surface_count():
			mesh.set_surface_override_material(surface, change.call(mesh.get_active_material(surface)))


static func _with_more_bands(material: ShaderMaterial) -> ShaderMaterial:
	var made: ShaderMaterial = material.duplicate()
	made.set_shader_parameter("bands", 6.0)
	made.set_shader_parameter("band_softness", 1.0)
	return made


static func _without_own_light(material: ShaderMaterial) -> ShaderMaterial:
	var made: ShaderMaterial = material.duplicate()
	made.shader = Shader.new()
	made.shader.code = material.shader.code.replace("#include \"res://scenes/shaders/light_trial/surface_light.gdshaderinc\"", "") \
			.get_slice("void light()", 0)
	for uniform: Dictionary in material.shader.get_shader_uniform_list():
		made.set_shader_parameter(uniform.name, material.get_shader_parameter(uniform.name))
	return made


func _play(settings: String) -> void:
	root.size = SIZE
	var player: Player = _walk.player
	for time: String in _asked["--time"]:
		_trial.set_time(time)
		var at := player.global_position
		_camera.fov = 65.0
		# As far off as the game's own camera.
		_camera.look_at_from_position(at + Vector3(0.75, 1.9, 3.4), at + Vector3(0.0, 1.15, -4.0))
		await _wait(60)
		for light: String in LIGHTS:
			_trial.set_smooth(LIGHTS[light])
			await _picture(["play", time, settings, light], 20)


func _look(sheet: String, person: String) -> void:
	if VIEWS.has(sheet):
		var view: Array = VIEWS[sheet]
		var eyes := _eyes(_trial.people[person])
		var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(view[1]))
		var middle: Vector3 = eyes + Vector3.DOWN * view[3]
		_camera.fov = view[2]
		_camera.look_at_from_position(middle + way * view[0], middle)
	else:
		var view: Array = PROP_VIEWS[sheet]
		var prop: Node3D = _trial.get(sheet)[false]
		var middle: Vector3 = prop.global_position + Vector3.UP * (0.28 if sheet == "chest" else 0.17)
		var way := Vector3.BACK.rotated(Vector3.RIGHT, deg_to_rad(-view[3])).rotated(Vector3.UP, deg_to_rad(view[1]))
		_camera.fov = view[2]
		_camera.look_at_from_position(middle + way * view[0], middle)


## Between the eyes of [param model], as they are drawn.
static func _eyes(model: Node3D) -> Vector3:
	var skeleton := Gaze.skeleton_of(model)
	var middle := Vector3.ZERO
	for eye: StringName in [&"LeftEye", &"RightEye"]:
		middle += skeleton.get_bone_global_pose(skeleton.find_bone(eye)).origin / 2.0
	return skeleton.global_transform * middle


func _wait(frames: int) -> void:
	for frame in frames:
		await process_frame


func _picture(parts: Array, settle: int) -> Image:
	await _wait(settle)
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_png(_out.path_join("single").path_join("_".join(parts.filter(func(part: String) -> bool: return part != "")) + ".png"))
	return image


## [param rows]: [name, {column: picture}] each.
func _sheet(title: String, rows: Array) -> void:
	var columns: Array = rows[0][1].keys()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(TILE * columns.size(), (TILE + 34) * rows.size())
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.disable_3d = true
	root.add_child(viewport)
	for row in rows.size():
		for column in columns.size():
			var picture := TextureRect.new()
			picture.texture = ImageTexture.create_from_image(rows[row][1][columns[column]])
			picture.position = Vector2(column * TILE, row * (TILE + 34) + 34)
			viewport.add_child(picture)
			var label := Label.new()
			label.text = "%s: %s" % [rows[row][0], columns[column]]
			label.position = Vector2(column * TILE + 8, row * (TILE + 34) + 4)
			viewport.add_child(label)
	await _wait(3)
	await RenderingServer.frame_post_draw
	var path := _out.path_join(title + ".png")
	viewport.get_texture().get_image().save_png(path)
	print("render_light_trial.gd: wrote " + path)
	viewport.queue_free()


## Milliseconds of a frame with CROWD people in view, in the two lights by turns.
func _measure(settings: String) -> void:
	var crowd: Array[Node3D] = []
	for i in CROWD:
		var described: Dictionary = LightTrial.PEOPLE[i % LightTrial.PEOPLE.size()].duplicate()
		described.name = "crowd%d" % i
		var model: Node3D = _trial._person(described)
		var at: Vector3 = _trial.people.dark.global_position + Vector3(0.9 * (i % 7 - 3), 0.0, -1.2 * (i / 7) + 0.6)
		model.global_position = GroundHeight.on_ground(_walk.terrain, at)
		crowd.append(model)
	for other: Node3D in _trial.people.values():
		other.hide()
	var middle: Vector3 = _trial.people.dark.global_position
	_camera.fov = 65.0
	_trial.set_time("sun")
	for view: Array in [["crowd", 4.6], ["close", 2.2]]:
		_camera.look_at_from_position(middle + Vector3(0.0, 1.8, view[1]), middle + Vector3.UP * 0.9)
		var times := {"banded": [], "smooth": []}
		for round in ROUNDS:
			for light: String in LIGHTS if round % 2 == 0 else {"smooth": true, "banded": false}:
				_trial.set_smooth(LIGHTS[light])
				for model in crowd:
					LightTrial.dress(model, LIGHTS[light])
				await _wait(10)
				times[light].append(_time())
				if round == 0:
					await _picture(["measured", view[0], settings, light], 1)
		for light: String in LIGHTS:
			var frames: Array = times[light].map(func(time: Vector2) -> float: return time.x)
			var gpus: Array = times[light].map(func(time: Vector2) -> float: return time.y)
			frames.sort()
			gpus.sort()
			print("%s, %d people, %s, %s: %.2f ms a frame (%.2f to %.2f), GPU %.2f ms (%.2f to %.2f)" % [view[0], CROWD, settings, light,
					(frames[ROUNDS / 2 - 1] + frames[ROUNDS / 2]) / 2.0, frames[0], frames[-1],
					(gpus[ROUNDS / 2 - 1] + gpus[ROUNDS / 2]) / 2.0, gpus[0], gpus[-1]])
	for model in crowd:
		model.free()
	for other: Node3D in _trial.people.values():
		other.show()


## Milliseconds: (a whole frame, the GPU's part).
func _time() -> Vector2:
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	for frame in SETTLE:
		RenderingServer.force_draw(false, 1.0 / 60.0)
	var gpu := 0.0
	var start := Time.get_ticks_usec()
	for frame in TIMED:
		RenderingServer.force_draw(false, 1.0 / 60.0)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(viewport)
	return Vector2((Time.get_ticks_usec() - start) / 1000.0, gpu) / TIMED


func _fail(why: String) -> void:
	printerr("render_light_trial.gd: " + why)
	quit(1)
