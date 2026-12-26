extends SceneTree
## Pictures of the skin and the form of the body (docs/design/art-direction.md, "Painterly character
## materials"; #301), for the owner to judge a change to them: people of each race, thin, strong and
## heavy, light and dark, all of them adults, in linen underwear (the top on who has a bust) and in the idle pose, with freckles,
## scars, body hair or age (#360).
##
##     xvfb-run -a godot --path . -s tools/render_skin.gd -- --out DIR
##     ... -- --out DIR --sheet close --time sun --who human_strong --view hand      # each repeatable
##     ... -- --out DIR --wet 1                                                      # as they leave the water
##     ... -- --out DIR --marks no                                                   # without freckles and the like
##     ... -- --out DIR --detail low                                                 # the cheaper skin
##     ... -- --out DIR --scale 2.5                                                  # larger pictures
##
## The sheets of --sheet, one picture for each time of day, with a row for each of WHO:
## - close: the face, an ear, the collarbones, the chest and belly, the back, an elbow, a hand, a knee and a shin.
## - body: from the front, the side and the back.
## - play: from as far off as the player's own camera.
##
## It writes <sheet>_<time>.png. It needs a real renderer, not --headless.

const RenderHair := preload("res://tools/render_hair.gd")
const RenderUnderwear := preload("res://tools/render_underwear.gd")
const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
const ENVIRONMENT := preload("res://scenes/env/world_environment.tscn")

## The race's preset with these sliders, their colours, and in "marks" what else shows on their skin.
const WHO := {
	"human_thin": {"race": "human", "sliders": {"weight": -0.9, "muscle": -0.3, "masculinity": -0.5},
			"skin": "#f4dccb", "hair": "hair_top_bun", "hair_color": "#6b4a2b", "eyes": "#5d7f4a",
			"marks": {"freckles_face": 0.6, "freckles_body": 0.5, "moles": 0.3, "scar_shoulder": 0.5}},
	"human_strong": {"race": "human", "sliders": {"weight": -0.4, "muscle": 0.9, "masculinity": 0.7},
			"skin": "#6e5648", "hair": "hair_short_curls", "hair_color": "#1e1915", "eyes": "#3b2a1c",
			"marks": {"scar_brow": 0.7, "scar_side": 0.8, "scar_back": 0.8, "moles": 0.3, "body_hair_chest": 0.5,
			"body_hair_arms": 0.4, "body_hair_legs": 0.5}},
	"human_middling": {"race": "human", "sliders": {}, "skin": "#ffffff", "hair": "hair_crop_side_part",
			"hair_color": "#7a3b22", "eyes": "#4f7a9a", "marks": {"freckles_face": 1.0, "freckles_body": 1.0,
			"moles": 0.4, "moles_where": 0.4, "body_hair_arms": 0.4, "body_hair_legs": 0.4}},
	"human_heavy": {"race": "human", "sliders": {"weight": 0.9, "muscle": -0.2, "masculinity": 0.5},
			"skin": "#c8a48c", "hair": "hair_crop_side_part", "hair_color": "#3b2a1c", "eyes": "#6b4a2b",
			"marks": {"age": 0.5, "scar_cheek": 0.8, "scar_forearm": 0.7, "moles": 0.5, "body_hair_chest": 0.8,
			"body_hair_arms": 0.9, "body_hair_legs": 0.8}},
	"human_old": {"race": "human", "sliders": {"weight": -0.3, "muscle": -0.4, "masculinity": 0.2}, "skin": "#ecd6c8",
			"hair": "hair_crop_side_part", "hair_color": "#8c8782", "eyes": "#8a8f96", "marks": {"age": 1.0, "moles": 0.4,
			"moles_where": 0.7, "freckles_body": 0.3, "scar_throat": 0.6, "scar_lip": 0.5, "body_hair_arms": 0.3, "body_hair_legs": 0.3}},
	"elf": {"race": "elf", "sliders": {"muscle": 0.4, "masculinity": 0.4}, "skin": "#f0dccb",
			"hair": "hair_half_up_knot", "hair_color": "#d8c08e", "eyes": "#4f7a5a",
			"marks": {"scar_nose": 0.6, "scar_shin": 0.6, "freckles_face": 0.3, "moles": 0.2, "moles_where": 0.2}},
	"elf_dark": {"race": "elf", "sliders": {"weight": -0.7, "masculinity": -0.6}, "skin": "#524944",
			"hair": "hair_top_bun", "hair_color": "#1e1915", "eyes": "#9a7b3c", "marks": {"age": 0.8, "scar_cheek": 0.6,
			"scar_hand": 0.6, "moles": 0.4, "moles_where": 0.6, "freckles_face": 0.6}},
	"dwarf": {"race": "dwarf", "sliders": {"weight": -0.1, "muscle": 1.0, "masculinity": 0.8}, "skin": "#e0b89c",
			"hair": "hair_receding_long", "beard": "beard_full", "hair_color": "#a8542c", "eyes": "#4a3a2a",
			"marks": {"age": 0.7, "scar_brow": 0.9, "scar_hand": 0.9, "scar_back": 0.5, "body_hair_chest": 1.0,
			"body_hair_arms": 1.0, "body_hair_legs": 1.0}},
}
## A view: how far the character is turned (degrees), the bone it looks at, or how high, in shares of
## the height, and how far off that (metres: to the right in the picture, up); how many metres it
## sees from top to bottom, or, below 0, how many times the height; and how far off it stands.
const CLOSE := [
	{"name": "face", "turn": -14.0, "bone": &"Head", "off": Vector2(0.0, 0.07), "sees": 0.3, "distance": 1.1},
	{"name": "ear", "turn": -72.0, "bone": &"Head", "off": Vector2(0.02, 0.05), "sees": 0.27, "distance": 1.1},
	{"name": "collar", "turn": 12.0, "bone": &"Neck", "off": Vector2(0.0, -0.05), "sees": 0.42, "distance": 1.6},
	{"name": "chest", "turn": 8.0, "bone": &"Chest", "off": Vector2(0.0, 0.03), "sees": 0.62, "distance": 1.8},
	{"name": "back", "turn": 165.0, "bone": &"UpperChest", "off": Vector2(0.0, 0.05), "sees": 0.72, "distance": 2.0},
	{"name": "elbow", "turn": 215.0, "bone": &"LeftLowerArm", "off": Vector2(0.0, 0.0), "sees": 0.42, "distance": 1.4},
	{"name": "hand", "turn": -80.0, "bone": &"LeftHand", "off": Vector2(0.0, -0.07), "sees": 0.27, "distance": 1.0},
	{"name": "knee", "turn": -20.0, "bone": &"LeftLowerLeg", "off": Vector2(0.0, 0.0), "sees": 0.5, "distance": 1.6},
	{"name": "shin", "turn": 25.0, "bone": &"RightLowerLeg", "off": Vector2(0.0, -0.16), "sees": 0.42, "distance": 1.4},
]
const BODY := [
	{"name": "front", "turn": 0.0, "look": 0.52, "sees": -1.12, "distance": 3.4},
	{"name": "three-quarter", "turn": -40.0, "look": 0.52, "sees": -1.12, "distance": 3.4},
	{"name": "side", "turn": -90.0, "look": 0.52, "sees": -1.12, "distance": 3.4},
	{"name": "back", "turn": 170.0, "look": 0.52, "sees": -1.12, "distance": 3.4},
]
const PLAY := [
	{"name": "front", "turn": -15.0, "look": 0.5, "sees": -1.6, "distance": 4.4},
	{"name": "back", "turn": 160.0, "look": 0.5, "sees": -1.6, "distance": 4.4},
]
const SHEETS := {"close": CLOSE, "body": BODY, "play": PLAY}
const TILES := {"close": Vector2i(400, 480), "body": Vector2i(420, 800), "play": Vector2i(240, 400)}
## The hour, and whether the camera looks towards the sun, something keeps that off, or a lamp burns.
const TIMES := {"sun": {"hour": 10.0}, "backlit": {"hour": 10.0, "behind": true}, "shade": {"hour": 10.0, "shade": true}, "dusk": {"hour": 19.1},
		"lamp": {"hour": 23.0, "lamp": true}}
const LAMP_COLOR := Color(1.0, 0.68, 0.36)
const LAMP_AT := Vector3(-1.3, 1.5, 1.5)
const GROUND := Color(0.42, 0.42, 0.34)

var _wet := 0.0
var _marks := true
var _scale := 1.0


func _init() -> void:
	# What it puts somewhere is there at once, and not a physics step later (#354).
	physics_interpolation = false
	_run.call_deferred(OS.get_cmdline_user_args())


func _run(args: PackedStringArray) -> void:
	var known := {"--out": [], "--sheet": SHEETS.keys(), "--time": TIMES.keys(), "--who": WHO.keys(), "--view": [],
			"--wet": [], "--scale": [], "--detail": ["low", "high"],
			"--marks": ["yes", "no"]}
	var chosen := {}
	for option: String in known:
		chosen[option] = []
	for i in range(0, args.size(), 2):
		if not known.has(args[i]) or i + 1 >= args.size() \
				or (not known[args[i]].is_empty() and not args[i + 1] in known[args[i]]):
			push_error("render_skin.gd: it does not know \"%s\"" % " ".join(args.slice(i, i + 2)))
			quit(2)
			return
		chosen[args[i]].append(args[i + 1])
	if chosen["--out"].is_empty():
		push_error("render_skin.gd: --out DIR is required")
		quit(2)
		return
	for option: String in ["--sheet", "--time", "--who"]:
		if chosen[option].is_empty():
			chosen[option] = known[option]
	if not chosen["--wet"].is_empty():
		_wet = float(chosen["--wet"][0])
	_marks = not "no" in chosen["--marks"]
	if not chosen["--scale"].is_empty():
		_scale = clampf(float(chosen["--scale"][0]), 0.25, 4.0)
	if not chosen["--detail"].is_empty():
		RenderingServer.global_shader_parameter_set(&"skin_detail", 0.0 if chosen["--detail"][0] == "low" else 1.0)
	var out: String = chosen["--out"][0]
	DirAccess.make_dir_recursive_absolute(out)
	for sheet: String in chosen["--sheet"]:
		for time: String in chosen["--time"]:
			var rows := []
			for who: String in chosen["--who"]:
				rows.append(await _row(who, sheet, time, chosen["--view"]))
			var file := out.path_join("%s_%s.png" % [sheet, time])
			RenderUnderwear._sheet(rows).save_png(file)
			print("render_skin.gd: wrote ", file)
	quit()


## The appearance of [param who], one of [constant WHO], with or without what [param marks] their skin.
static func looks_of(who: String, marks := true) -> CharacterAppearance:
	var person: Dictionary = WHO[who]
	var looks := CharacterAppearance.preset(person.race)
	for slider: String in person.sliders:
		looks.set_value(slider, person.sliders[slider])
	if marks:
		for slider: String in person.marks:
			looks.set_value(slider, person.marks[slider])
	looks.set_color("skin", Color.html(person.skin))
	looks.set_color("hair", Color.html(person.hair_color))
	looks.set_color("eye", Color.html(person.eyes))
	looks.hair = person.hair
	looks.beard = person.get("beard", "")
	return looks


## The pictures of [param who] in [param sheet]'s views, side by side.
func _row(who: String, sheet: String, time: String, only: Array) -> Array[Image]:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(Vector2(TILES[sheet]) * _scale)
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var environment := ENVIRONMENT.instantiate()
	viewport.add_child(environment)
	var clock := RenderUnderwear.Hour.new()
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
	if TIMES[time].has("shade"):
		var roof := MeshInstance3D.new()
		roof.mesh = BoxMesh.new()
		roof.mesh.size = Vector3(8, 8, 0.1)
		roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		viewport.add_child(roof)
		roof.look_at_from_position(Vector3.UP + cycle.sun_direction(clock.hour) * 9.0, Vector3.UP)
	if TIMES[time].has("lamp"):
		var lamp := OmniLight3D.new()
		lamp.light_color = LAMP_COLOR
		lamp.light_energy = 2.0
		lamp.omni_range = 9.0
		lamp.shadow_enabled = true
		lamp.shadow_opacity = 0.8
		viewport.add_child(lamp)
		lamp.position = LAMP_AT

	var model: Node3D = BASE_BODY.instantiate()
	viewport.add_child(model)
	var looks := looks_of(who, _marks)
	CharacterGear.wear_underwear(model, CharacterBust.has_bust(looks))
	looks.bake(model)
	if _wet > 0.0:
		var wetness := CharacterWetness.new()
		wetness.step(1.0, CharacterWetness.ALL_OVER)
		wetness.step((1.0 - _wet) * CharacterWetness.MATERIALS[CharacterWetness.SKIN].dries, 0.0)
		wetness.show_on(model)
	var height := NpcBody.top(model)
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	RenderHair.pose_at(model, &"idle", 0.0)

	var camera := Camera3D.new()
	viewport.add_child(camera)
	camera.current = true
	camera.near = 0.02
	var tiles: Array[Image] = []
	# The camera on the other side, and everyone turned with it.
	var side := -1.0 if TIMES[time].has("behind") else 1.0
	for view: Dictionary in SHEETS[sheet]:
		if not only.is_empty() and not view.name in only:
			continue
		model.rotation_degrees.y = view.turn + (180.0 if side < 0.0 else 0.0)
		var target: Vector3 = Vector3.UP * height * view.get("look", 0.0)
		if view.has("bone"):
			await process_frame
			target = (skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(view.bone))).origin
			target += Vector3(view.off.x * side, view.off.y, 0.0)
		var sees: float = view.sees if view.sees > 0.0 else -view.sees * height
		camera.fov = rad_to_deg(2.0 * atan(sees / 2.0 / view.distance))
		camera.look_at_from_position(target + Vector3(0.0, 0.06, view.distance * side), target)
		for frame in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		tiles.append(viewport.get_texture().get_image())
	viewport.queue_free()
	await process_frame
	return tiles
