extends SceneTree
## Pictures of underwear as the game wears it (docs/design/gear.md, "Underwear"; #299), for
## the owner to judge a set, as in a clothing catalogue: a light and a heavy build of each
## race, all of them adults, standing in the idle pose, in the sun and in the shade.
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
const SHEETS := {"near": NEAR, "play": PLAY, "cloth": CLOTH, "moving": MOVING, "gear": NEAR}
const GEAR: Array[String] = ["leather_jerkin", "iron_breastplate"]
## The hour, and whether something keeps the sun off.
const TIMES := {"sun": {"hour": 10.0, "shade": false}, "shade": {"hour": 10.0, "shade": true}}
const GROUND := Color(0.42, 0.42, 0.34)
const TILE := Vector2i(460, 560)
const PLAY_TILE := Vector2i(400, 560)


## A stand-in for the GameClock, for the SunCycle.
class Hour extends Node:
	var hour := 10.0


func _init() -> void:
	# What it puts somewhere is there at once, and not a physics step later (#354).
	physics_interpolation = false
	_run.call_deferred(OS.get_cmdline_user_args())


func _run(args: PackedStringArray) -> void:
	var chosen := {"--out": [], "--sheet": [], "--time": [], "--who": [], "--only": []}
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
	for sheet: String in chosen["--sheet"] if not chosen["--sheet"].is_empty() else SHEETS.keys():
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
	var viewport := SubViewport.new()
	viewport.size = PLAY_TILE if sheet == "play" else TILE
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

	var person: Dictionary = WHO[who]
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
	for view: Dictionary in SHEETS[sheet]:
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


static func _sheet(rows: Array) -> Image:
	var tile: Vector2i = rows[0][0].get_size()
	var sheet := Image.create(tile.x * rows[0].size(), tile.y * rows.size(), false, rows[0][0].get_format())
	for y in rows.size():
		for x in rows[y].size():
			sheet.blit_rect(rows[y][x], Rect2i(Vector2i.ZERO, tile), Vector2i(tile.x * x, tile.y * y))
	return sheet
