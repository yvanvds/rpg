extends SceneTree
## Pictures of underwear as the game wears it (docs/design/gear.md, "Underwear"; #299), for
## the owner to judge a set, as in a clothing catalogue: a light and a heavy build of each
## race, all of them adults, standing in the idle pose, in the sun and in the shade.
## Both pieces are on, whatever the build: it shows the clothes.
##
##     xvfb-run -a godot --path . -s tools/render_underwear.gd -- --out DIR
##     ... -- --out DIR --sheet near --time sun --who human_light       # each repeatable
##     ... -- --out DIR --only linen_drawers                            # these pieces instead of the default set
##
## The sheets of --sheet, one picture for each time of day:
## - near: from the front, the side and the back, close by; a row for each of WHO.
## - play: the same from as far off as the player's own camera.
## - cloth: the front, the hem and the back of the cloth, very close.
## - moving: a step, a stride and a stroke of swimming.
## - gear: under each chest piece of GEAR.
## - legs: from the front, the side and the back, from the waist down, for long pieces.
## - sets (only when asked for): one picture for each set of data/characters/underwear.json, set_<id>_<time>.png, or those
##   of --set: a light and a heavy build of each race, with a flat chest (the first pictures) and a full one, both pieces on
##   (#300).
## - bust (only when asked for): one picture for each race, bust_<race>_<time>.png, for the owner to pick the
##   limit in data/characters/bust.json from which a body has a bust (#373): the chest from flat to full in numbered steps, from
##   the front and the side, without and with the top. A line marks the limit.
##
## It writes <sheet>_<time>.png. It needs a real renderer, not --headless.

const RenderHair := preload("res://tools/render_hair.gd")
const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
const ENVIRONMENT := preload("res://scenes/env/world_environment.tscn")

## The builds: the race's preset with these sliders, and their colours.
const WHO := {
	"human_light": {"race": "human", "sliders": {"weight": -0.6, "muscle": 0.1, "masculinity": -0.6},
			"skin": "#f4dccb", "hair": "hair_low_ponytail", "hair_color": "#6b4a2b"},
	"human_heavy": {"race": "human", "sliders": {"weight": 0.8, "muscle": 0.3, "masculinity": 0.7},
			"skin": "#6e5648", "hair": "hair_short_curls", "hair_color": "#1e1915"},
	"elf_light": {"race": "elf", "sliders": {"masculinity": 0.4},
			"skin": "#f0dccb", "hair": "hair_straight_long", "hair_color": "#d8c08e"},
	"elf_heavy": {"race": "elf", "sliders": {"weight": 0.4, "masculinity": -0.6, "chest": 0.4, "hips": 0.4},
			"skin": "#c8a48c", "hair": "hair_top_bun", "hair_color": "#3b2a1c"},
	"dwarf_light": {"race": "dwarf", "sliders": {"weight": -0.3, "masculinity": -0.6},
			"skin": "#e0b89c", "hair": "hair_side_braid", "hair_color": "#a8542c"},
	"dwarf_heavy": {"race": "dwarf", "sliders": {"weight": 0.9, "masculinity": 0.8},
			"skin": "#d8a888", "hair": "hair_receding_long", "beard": "beard_full", "hair_color": "#8c8782"},
}
## A view: the pose and the share of its cycle, how far the character is turned (degrees), and,
## in shares of its height, how high the camera looks and how much it sees; how far off it
## stands (metres).
const NEAR := [
	{"name": "front", "turn": 0.0, "look": 0.62, "sees": 0.52, "distance": 3.0},
	{"name": "three-quarter", "turn": -40.0, "look": 0.62, "sees": 0.52, "distance": 3.0},
	{"name": "side", "turn": -90.0, "look": 0.62, "sees": 0.52, "distance": 3.0},
	{"name": "back", "turn": 180.0, "look": 0.62, "sees": 0.52, "distance": 3.0},
]
const PLAY := [
	{"name": "front", "turn": 0.0, "look": 0.52, "sees": 1.35, "distance": 4.1},
	{"name": "side", "turn": -90.0, "look": 0.52, "sees": 1.35, "distance": 4.1},
	{"name": "back", "turn": 180.0, "look": 0.52, "sees": 1.35, "distance": 4.1},
]
const CLOTH := [
	{"name": "top, front", "turn": 0.0, "look": 0.73, "sees": 0.16, "distance": 1.2},
	{"name": "top, side", "turn": -75.0, "look": 0.73, "sees": 0.16, "distance": 1.2},
	{"name": "waist", "turn": -10.0, "look": 0.57, "sees": 0.16, "distance": 1.2},
	{"name": "leg, side", "turn": -75.0, "look": 0.47, "sees": 0.16, "distance": 1.2},
]
const MOVING := [
	{"name": "walking", "pose": &"walk", "share": 0.25, "turn": -35.0, "look": 0.6, "sees": 0.7, "distance": 3.0},
	{"name": "walking, back", "pose": &"walk", "share": 0.75, "turn": 150.0, "look": 0.6, "sees": 0.7, "distance": 3.0},
	{"name": "running", "pose": &"run", "share": 0.25, "turn": -35.0, "look": 0.55, "sees": 0.75, "distance": 3.0},
	{"name": "running, side", "pose": &"run", "share": 0.6, "turn": -90.0, "look": 0.55, "sees": 0.75, "distance": 3.0},
	{"name": "swimming", "pose": &"swim", "share": 0.3, "turn": -60.0, "look": 0.0, "sees": 0.9, "distance": 3.0},
	{"name": "treading water", "pose": &"swim_idle", "share": 0.4, "turn": -35.0, "look": -0.2, "sees": 0.9, "distance": 3.0},
]
## The rows of the bust sheet: how far the character is turned, and whether the top is on.
const BUST_ROWS := [{"turn": -20.0, "top": false}, {"turn": -20.0, "top": true},
	{"turn": -80.0, "top": false}, {"turn": -80.0, "top": true}]
## The chest's depths in its columns, in millimetres (CharacterBust.depth).
const BUST_STEPS: Array[float] = [10.0, 12.0, 14.0, 16.0, 17.0, 18.0, 19.0, 20.0, 21.0, 22.0, 24.0, 27.0, 31.0, 35.0]
const BUST_TILE := Vector2i(270, 270)
## How many metres each of its pictures shows from top to bottom.
const BUST_SEES := 0.52
const LEGS := [
	{"name": "front", "turn": 0.0, "look": 0.33, "sees": 0.62, "distance": 3.0},
	{"name": "three-quarter", "turn": -40.0, "look": 0.33, "sees": 0.62, "distance": 3.0},
	{"name": "side", "turn": -90.0, "look": 0.33, "sees": 0.62, "distance": 3.0},
	{"name": "back", "turn": 180.0, "look": 0.33, "sees": 0.62, "distance": 3.0},
]
## The sheet of a set: its rows, and in each a flat and a full chest from these sides.
const SET_VIEWS := [
	{"name": "front", "turn": -12.0, "look": 0.47, "sees": 0.98, "distance": 4.0},
	{"name": "side", "turn": -75.0, "look": 0.47, "sees": 0.98, "distance": 4.0},
	{"name": "back", "turn": 168.0, "look": 0.47, "sees": 0.98, "distance": 4.0},
]
const SET_BUILDS := {"light": {"weight": -0.6, "muscle": 0.0}, "heavy": {"weight": 0.85, "muscle": 0.3}}
const SET_CHESTS := {"flat": {"masculinity": 0.7, "chest": -0.4}, "full": {"masculinity": -0.8, "chest": 0.8}}
const SET_LOOKS := {
	"human": {"skin": "#8f6a55", "hair": "hair_short_curls", "hair_color": "#1e1915"},
	"elf": {"skin": "#f0dccb", "hair": "hair_top_bun", "hair_color": "#d8c08e"},
	"dwarf": {"skin": "#e0b89c", "hair": "hair_topknot", "hair_color": "#a8542c"},
}
const SHEETS := {"near": NEAR, "play": PLAY, "cloth": CLOTH, "moving": MOVING, "gear": NEAR, "legs": LEGS, "sets": SET_VIEWS}
const GEAR: Array[String] = ["leather_jerkin", "iron_breastplate"]
## The hour, and whether something keeps the sun off.
const TIMES := {"sun": {"hour": 10.0, "shade": false}, "shade": {"hour": 10.0, "shade": true}}
const GROUND := Color(0.42, 0.42, 0.34)
const TILE := Vector2i(460, 560)
const PLAY_TILE := Vector2i(400, 560)
const SET_TILE := Vector2i(300, 540)


## A stand-in for the GameClock, for the SunCycle.
class Hour extends Node:
	var hour := 10.0


func _init() -> void:
	# What it puts somewhere is there at once, and not a physics step later (#354).
	physics_interpolation = false
	_run.call_deferred(OS.get_cmdline_user_args())


func _run(args: PackedStringArray) -> void:
	var chosen := {"--out": [], "--sheet": [], "--time": [], "--who": [], "--only": [], "--set": []}
	for i in range(0, args.size() - 1, 2):
		if not chosen.has(args[i]):
			push_error("render_underwear.gd: unknown argument %s" % args[i])
			quit(2)
			return
		chosen[args[i]].append(args[i + 1])
	if chosen["--out"].is_empty():
		push_error("render_underwear.gd: --out DIR is required")
		quit(2)
		return
	var out: String = chosen["--out"][0]
	DirAccess.make_dir_recursive_absolute(out)
	if "bust" in chosen["--sheet"]:
		chosen["--sheet"].erase("bust")
		for time: String in chosen["--time"] if not chosen["--time"].is_empty() else TIMES.keys():
			for race in CharacterRaces.get_default().playable_ids():
				var file := out.path_join("bust_%s_%s.png" % [race, time])
				(await _bust(race, time)).save_png(file)
				print("render_underwear.gd: wrote ", file)
		if chosen["--sheet"].is_empty():
			quit()
			return
	if "sets" in chosen["--sheet"]:
		chosen["--sheet"].erase("sets")
		for entry: Dictionary in UnderwearSets.all():
			if not chosen["--set"].is_empty() and not entry.id in chosen["--set"]:
				continue
			for time: String in chosen["--time"] if not chosen["--time"].is_empty() else TIMES.keys():
				var file := out.path_join("set_%s_%s.png" % [entry.id, time])
				(await _set_sheet([entry.top, entry.bottom], time)).save_png(file)
				print("render_underwear.gd: wrote ", file)
		if chosen["--sheet"].is_empty():
			quit()
			return
	for sheet: String in chosen["--sheet"] if not chosen["--sheet"].is_empty() else ["near", "play", "cloth", "moving", "gear"]:
		for time: String in chosen["--time"] if not chosen["--time"].is_empty() else TIMES.keys():
			var rows := []
			for who: String in chosen["--who"] if not chosen["--who"].is_empty() else WHO.keys():
				for gear: String in GEAR if sheet == "gear" else [""]:
					rows.append(await _row(who, gear, sheet, time, chosen["--only"]))
			var file := out.path_join("%s_%s.png" % [sheet, time])
			_sheet(rows).save_png(file)
			print("render_underwear.gd: wrote ", file)
	quit()


## The pictures of one of [constant WHO] in [param sheet]'s views, side by side.
func _row(who: String, gear: String, sheet: String, time: String, only: Array) -> Array[Image]:
	return await _pictures(WHO[who], gear, SHEETS[sheet], PLAY_TILE if sheet == "play" else TILE, time, only)


## The sheet of the set of [param pieces].
func _set_sheet(pieces: Array, time: String) -> Image:
	var rows := []
	for race: String in SET_LOOKS:
		for build: String in SET_BUILDS:
			var row: Array[Image] = []
			for chest: String in SET_CHESTS:
				var person: Dictionary = SET_LOOKS[race].duplicate()
				person.race = race
				person.sliders = SET_BUILDS[build].merged(SET_CHESTS[chest])
				row.append_array(await _pictures(person, "", SET_VIEWS, SET_TILE, time, pieces))
			rows.append(row)
	return _sheet(rows)


## The pictures in [param views] of [param person], as in [constant WHO], who wears the pieces [param only].
func _pictures(person: Dictionary, gear: String, views: Array, tile: Vector2i, time: String, only: Array) -> Array[Image]:
	var viewport := _stage(tile, time)
	var ground: Node3D = viewport.get_node("Ground")
	var looks := CharacterAppearance.preset(person.race)
	for slider: String in person.sliders:
		looks.set_value(slider, person.sliders[slider])
	looks.set_color("skin", Color.html(person.skin))
	looks.set_color("hair", Color.html(person.hair_color))
	looks.hair = person.hair
	looks.beard = person.get("beard", "")
	var model: Node3D = BASE_BODY.instantiate()
	viewport.add_child(model)
	for id: String in only if not only.is_empty() else CharacterGear.UNDERWEAR.values():
		CharacterGear.wear(model, GearPiece.find(id))
	if gear != "":
		CharacterGear.wear(model, GearPiece.find(gear))
	looks.bake(model)
	var height := NpcBody.top(model)

	var camera := Camera3D.new()
	viewport.add_child(camera)
	camera.current = true
	var tiles: Array[Image] = []
	for view: Dictionary in views:
		RenderHair.pose_at(model, view.get("pose", &"idle"), view.get("share", 0.0))
		# A swimmer lies round the ground's height, which is the water's.
		ground.visible = view.look > 0.0
		model.rotation_degrees.y = view.turn
		var target := Vector3(0.0, height * view.look, 0.0)
		camera.fov = rad_to_deg(2.0 * atan(height * view.sees / 2.0 / view.distance))
		camera.look_at_from_position(target + Vector3(0.0, 0.12, view.distance), target)
		for frame in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		tiles.append(viewport.get_texture().get_image())
	viewport.queue_free()
	await process_frame
	return tiles


## A viewport of [param size] with the ground, the sky and the sun of [param time], one of [constant TIMES].
func _stage(size: Vector2i, time: String) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = size
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var environment := ENVIRONMENT.instantiate()
	viewport.add_child(environment)
	var clock := Hour.new()
	clock.hour = TIMES[time].hour
	viewport.add_child(clock)
	var cycle := SunCycle.new()
	cycle.clock = clock
	cycle.world_environment = environment
	viewport.add_child(cycle)
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	ground.mesh = PlaneMesh.new()
	ground.mesh.size = Vector2(60, 60)
	var earth := StandardMaterial3D.new()
	earth.albedo_color = GROUND
	earth.roughness = 1.0
	ground.material_override = earth
	viewport.add_child(ground)
	if TIMES[time].shade:
		var roof := MeshInstance3D.new()
		roof.mesh = BoxMesh.new()
		roof.mesh.size = Vector3(8, 8, 0.1)
		roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		viewport.add_child(roof)
		roof.look_at_from_position(Vector3.UP + cycle.sun_direction(clock.hour) * 9.0, Vector3.UP)
	return viewport


## The chest of [param race] in [constant BUST_STEPS], a column for each, in [constant BUST_ROWS].
func _bust(race: String, time: String) -> Image:
	var rows := []
	for row in BUST_ROWS:
		rows.append([] as Array[Image])
	var limit := CharacterBust.limit() * 1000.0
	for step in BUST_STEPS.size():
		var viewport := _stage(BUST_TILE, time)
		var looks := bust_of(race, BUST_STEPS[step] / 1000.0)
		looks.set_color("skin", Color.html("#ecd6c8"))
		var model: Node3D = BASE_BODY.instantiate()
		viewport.add_child(model)
		CharacterGear.wear_underwear(model)
		looks.bake(model)
		RenderHair.pose_at(model, &"idle", 0.0)
		var height := NpcBody.top(model)
		var camera := Camera3D.new()
		viewport.add_child(camera)
		camera.current = true
		camera.fov = rad_to_deg(2.0 * atan(BUST_SEES / 2.0 / 3.0))
		var target := Vector3(0.0, height * 0.71 - 0.06, 0.0)
		camera.look_at_from_position(target + Vector3(0.0, 0.1, 3.0), target)
		var label := Label.new()
		label.text = "%d: %d mm, %s" % [step + 1, BUST_STEPS[step], "on" if CharacterBust.has_bust(looks) else "off"]
		label.add_theme_color_override(&"font_color", Color.BLACK)
		label.position = Vector2(12, BUST_TILE.y - 26)
		viewport.add_child(label)
		if BUST_STEPS[step] >= limit and (step == 0 or BUST_STEPS[step - 1] < limit):
			var line := ColorRect.new()
			line.color = Color.RED
			line.size = Vector2(6, BUST_TILE.y)
			viewport.add_child(line)
		for i in BUST_ROWS.size():
			model.rotation_degrees.y = BUST_ROWS[i].turn
			CharacterGear.piece_node(model, "under_top").visible = BUST_ROWS[i].top
			for frame in 4:
				await process_frame
			await RenderingServer.frame_post_draw
			rows[i].append(viewport.get_texture().get_image())
		viewport.queue_free()
		await process_frame
	return _sheet(rows)


## A body of [param race] whose chest stands out [param depth] metres: its preset, somewhere between the most
## masculine with the least chest and the most feminine with the most.
static func bust_of(race: String, depth: float) -> CharacterAppearance:
	var looks := CharacterAppearance.preset(race)
	var low := -1.0
	var high := 1.0
	for halving in 24:
		var middle := (low + high) / 2.0
		looks.set_value("chest", middle)
		looks.set_value("masculinity", -middle)
		if CharacterBust.depth(looks.shape_weights()) < depth:
			low = middle
		else:
			high = middle
	looks.set_value("chest", high)
	looks.set_value("masculinity", -high)
	return looks


static func _sheet(rows: Array) -> Image:
	var tile: Vector2i = rows[0][0].get_size()
	var sheet := Image.create(tile.x * rows[0].size(), tile.y * rows.size(), false, rows[0][0].get_format())
	for y in rows.size():
		for x in rows[y].size():
			sheet.blit_rect(rows[y][x], Rect2i(Vector2i.ZERO, tile), Vector2i(tile.x * x, tile.y * y))
	return sheet
