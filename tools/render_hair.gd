extends SceneTree
## Renders the game's hairstyles as the game wears them (docs/design/hair.md;
## #203), for the owner to judge: for each style, one grid of the presets of the five
## races, each bare-chested and in each chest piece of GEAR (a row
## each), standing, with the head turned, walking, and from the player camera's
## distance (a column each), under the game's environment and its MSAA. Each
## style goes on through CharacterAppearance.apply, as the character creator
## puts it on, so the levels of detail are the ones the camera's distance picks.
##
## It writes <out>/<id>_worn.png and nothing else. With --sheet closeups it
## writes <out>/<id>_closeups.png instead: the head up close (CLOSEUPS: the
## fringe and the hairline from the front, three-quarter and side, the crown,
## the nape, and the collar from the front), bare-chested and in the iron
## breastplate (#213). With --sheet beards it renders the beards (#205), to
## <out>/<id>_beard.png: on each preset, from the front, three-quarter and
## the side, with the head turned, and from the player camera's distance; bare-headed and
## bare-chested, then with a hairstyle (--hair, the receding long hair
## unless given) and in the iron breastplate, as hair and beard are worn
## together. With --sheet overview it renders the styles (#204) into one
## image, <out>/hair_overview.png: a row per style, bare-chested, on the
## presets of the five races in turn, from the front, three-quarter, the
## side and the back (OVERVIEW_VIEWS). It needs a real renderer, not
## --headless. From the repo root:
##
##     xvfb-run -a godot --path . -s tools/render_hair.gd -- --out DIR [--only ID]... [--tile PIXELS]
##         [--sheet worn|closeups|beards|overview] [--hair ID]
##
## Without --only it renders every hairstyle, or with --sheet beards every
## beard. The poses
## (stand(), walk_at(), turn_head()) are the ones tools/asset_checks.gd
## measures.

const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
const ENVIRONMENT := preload("res://scenes/env/world_environment.tscn")
const RACES: Array[String] = ["human", "elf", "dwarf", "gnome", "goblin"]
## A hair colour for each race's rows: dark
## brown, flaxen, grey, copper and black.
const COLOURS: Array[String] = ["#3b2a1c", "#d8c08e", "#8c8782", "#a8542c", "#1e1915"]
## The chest pieces each preset is shown in after bare-chested, and their
## tints.
const GEAR: Array[String] = ["leather_jerkin", "iron_breastplate"]
const TINTS := {"leather_jerkin": ["#6b4a2f", "#3d2b1d", "#b08d57"], "iron_breastplate": ["#9aa0a6", "#5a4632", "#b08d57"]}
## How far the head (and neck) turn to the character's left for "head
## turned" (degrees).
const HEAD_TURN := 45.0
## The views: the pose ("idle", or "walk" at a share of its cycle), the head's
## turn, how far the character is turned (degrees), how far away the camera
## stands (metres), how far above the head joint it looks and how far above
## that point it stands. "play distance" shows the character from the
## player camera's distance, as large as that camera does (3.5 m away, 70
## degrees) on a screen 1080 pixels high at the default --tile.
const VIEWS := [
	{"name": "front", "pose": "idle", "share": 0.0, "head": 0.0, "turn": 0.0, "distance": 1.7, "look": -0.2, "rise": 0.05},
	{"name": "three-quarter", "pose": "idle", "share": 0.0, "head": 0.0, "turn": -40.0, "distance": 1.7, "look": -0.2, "rise": 0.05},
	{"name": "back", "pose": "idle", "share": 0.0, "head": 0.0, "turn": 180.0, "distance": 1.7, "look": -0.2, "rise": 0.05},
	{"name": "head turned", "pose": "idle", "share": 0.0, "head": HEAD_TURN, "turn": 0.0, "distance": 1.7, "look": -0.2, "rise": 0.05},
	{"name": "walking", "pose": "walk", "share": 0.25, "head": 0.0, "turn": -70.0, "distance": 1.7, "look": -0.2, "rise": 0.05},
	{"name": "walking, back", "pose": "walk", "share": 0.75, "head": 0.0, "turn": 150.0, "distance": 1.7, "look": -0.2, "rise": 0.05},
	{"name": "play distance", "pose": "idle", "share": 0.0, "head": 0.0, "turn": -40.0, "distance": 4.13, "look": -0.4, "rise": 0.5},
]
## The close-ups (--sheet closeups), as VIEWS. "fringe" and "hairline" look
## at the forehead, "temple" from the character's right side, "crown" from
## above and behind, "nape" at the back of the neck (a braid's start), and
## "collar" at the hair that falls over the shoulders onto the collar, from
## the front.
const CLOSEUPS := [
	{"name": "fringe", "pose": "idle", "share": 0.0, "head": 0.0, "turn": 0.0, "distance": 0.7, "look": 0.1, "rise": 0.03},
	{"name": "hairline", "pose": "idle", "share": 0.0, "head": 0.0, "turn": -30.0, "distance": 0.7, "look": 0.1, "rise": 0.03},
	{"name": "temple", "pose": "idle", "share": 0.0, "head": 0.0, "turn": 90.0, "distance": 0.75, "look": 0.08, "rise": 0.03},
	{"name": "crown", "pose": "idle", "share": 0.0, "head": 0.0, "turn": 150.0, "distance": 0.75, "look": 0.1, "rise": 0.45},
	{"name": "nape", "pose": "idle", "share": 0.0, "head": 0.0, "turn": 160.0, "distance": 0.75, "look": -0.03, "rise": 0.03},
	{"name": "collar", "pose": "idle", "share": 0.0, "head": 0.0, "turn": -35.0, "distance": 0.8, "look": -0.17, "rise": 0.12},
]
## The beards' views (--sheet beards), as VIEWS: the face and the chest
## under it.
const BEARD_VIEWS := [
	{"name": "front", "pose": "idle", "share": 0.0, "head": 0.0, "turn": 0.0, "distance": 1.05, "look": -0.1, "rise": 0.03},
	{"name": "three-quarter", "pose": "idle", "share": 0.0, "head": 0.0, "turn": -40.0, "distance": 1.05, "look": -0.1, "rise": 0.03},
	{"name": "side", "pose": "idle", "share": 0.0, "head": 0.0, "turn": -90.0, "distance": 1.05, "look": -0.1, "rise": 0.03},
	{"name": "head turned", "pose": "idle", "share": 0.0, "head": HEAD_TURN, "turn": -20.0, "distance": 1.05, "look": -0.1, "rise": 0.03},
	{"name": "play distance", "pose": "idle", "share": 0.0, "head": 0.0, "turn": -40.0, "distance": 4.13, "look": -0.4, "rise": 0.5},
]
## The overview's views (--sheet overview), on each preset in turn: the
## head and shoulders from the front, three-quarter, the side and the back,
## with room above the head for a topknot or a bun (#220).
const OVERVIEW_VIEWS := [
	{"name": "front", "pose": "idle", "share": 0.0, "head": 0.0, "turn": 0.0, "distance": 1.25, "look": 0.0, "rise": 0.04},
	{"name": "three-quarter", "pose": "idle", "share": 0.0, "head": 0.0, "turn": -40.0, "distance": 1.25, "look": 0.0, "rise": 0.04},
	{"name": "side", "pose": "idle", "share": 0.0, "head": 0.0, "turn": -90.0, "distance": 1.25, "look": 0.0, "rise": 0.04},
	{"name": "back", "pose": "idle", "share": 0.0, "head": 0.0, "turn": 180.0, "distance": 1.25, "look": 0.0, "rise": 0.04},
]
## The hairstyle the beards are shown with (--hair).
const BEARD_HAIR := "hair_receding_long"
## What each --sheet shows: the kind of style, its views, its chest pieces
## after bare-chested (a beard's: worn with the hairstyle), and the end of
## its file's name.
const SHEETS := {
	"worn": {"kind": "hair", "views": VIEWS, "gear": GEAR, "file": "_worn.png"},
	"closeups": {"kind": "hair", "views": CLOSEUPS, "gear": ["iron_breastplate"], "file": "_closeups.png"},
	"beards": {"kind": "beard", "views": BEARD_VIEWS, "gear": ["iron_breastplate"], "file": "_beard.png"},
	"overview": {"kind": "hair", "views": OVERVIEW_VIEWS, "gear": [], "file": "hair_overview.png"},
}
const DEFAULT_TILE := 300
const CAPTION := 34
const FOV := 26.0


func _init() -> void:
	# What it puts somewhere is there at once, and not a physics step later (#354).
	physics_interpolation = false
	var options := parse_args(OS.get_cmdline_user_args())
	if options.error != "":
		push_error("render_hair.gd: " + options.error)
		quit(2)
		return
	_render_all.call_deferred(options)


## The command line as a dictionary: out, only, tile, sheet, hair and error
## ("" when it is valid).
static func parse_args(args: PackedStringArray) -> Dictionary:
	var options := {"out": "", "only": [] as Array[String], "tile": DEFAULT_TILE, "sheet": "worn", "hair": BEARD_HAIR,
			"error": ""}
	var i := 0
	while i < args.size():
		var name := args[i].trim_prefix("--")
		if not args[i].begins_with("--") or not options.has(name) or name == "error":
			options.error = "unknown argument %s" % args[i]
			return options
		if i + 1 >= args.size():
			options.error = "%s needs a value" % args[i]
			return options
		i += 1
		if name == "only":
			options.only.append(args[i])
		elif name == "tile":
			options.tile = args[i].to_int()
		else:
			options[name] = args[i]
		i += 1
	if options.out == "":
		options.error = "--out is required"
	elif options.tile < 32 or options.tile > 1024:
		options.error = "--tile must be from 32 to 1024 pixels"
	elif not SHEETS.has(options.sheet):
		options.error = "--sheet is one of %s" % ", ".join(SHEETS.keys())
	var kind: String = SHEETS[options.sheet].kind if SHEETS.has(options.sheet) else "hair"
	for id: String in options.only:
		if options.error == "" and not HairStyle.exists(id, kind):
			options.error = "no %s \"%s\"" % ["beard" if kind == "beard" else "hairstyle", id]
	if options.error == "" and not HairStyle.exists(options.hair, "hair"):
		options.error = "no hairstyle \"%s\" (--hair)" % options.hair
	return options


## The styles of [param kind] to render: [param only] (an old id names the
## style that replaced it), or every one.
static func styles(only: Array[String], kind := "hair") -> Array[String]:
	var wanted := only.map(func(id: String) -> String: return HairStyle.canonical_id(id))
	var found: Array[String] = []
	for id in HairStyle.ids(kind):
		if id in wanted or only.is_empty():
			found.append(id)
	return found


## Puts [param model] in the first frame of [param pose] ("idle" or "walk")
## at [param share] of its cycle, and keeps it there.
static func pose_at(model: Node3D, pose: StringName, share: float) -> void:
	var player := CharacterAnimations.find_player(model)
	CharacterAnimations.play(player, pose)
	player.seek(player.current_animation_length * share, true)
	player.pause()


## Puts [param model] in the idle pose's first frame.
static func stand(model: Node3D) -> void:
	pose_at(model, &"idle", 0.0)


## Puts [param model] at [param share] of the walk.
static func walk_at(model: Node3D, share: float) -> void:
	pose_at(model, &"walk", share)


## Turns [param model]'s head [param degrees] to its left (negative: its
## right) about the upright, half of it at the neck, over the pose it is in.
static func turn_head(model: Node3D, degrees: float) -> void:
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	for bone_name: StringName in [&"Neck", &"Head"]:
		var bone := skeleton.find_bone(bone_name)
		var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone))
		var turned := Basis(Vector3.UP, deg_to_rad(degrees / 2.0)) * skeleton.get_bone_global_pose(bone).basis
		skeleton.set_bone_pose_rotation(bone, (parent.basis.inverse() * turned).get_rotation_quaternion())


func _render_all(options: Dictionary) -> void:
	var sheet: Dictionary = SHEETS[options.sheet]
	var ids := styles(options.only, sheet.kind)
	if ids.is_empty():
		push_error("render_hair.gd: no styles to render")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(options.out)
	var stage := _stage(options.tile)
	var failed := false
	if options.sheet == "overview":
		var lines := []
		var columns := []
		for race in RACES:
			for view: Dictionary in sheet.views:
				columns.append({"name": "%s, %s" % [race, view.name]})
		for id in ids:
			var tiles: Array[Image] = []
			for i in RACES.size():
				var row: Dictionary = await _render_row(stage, {"hair": id, "beard": ""}, RACES[i], Color.html(COLOURS[i]), "",
						sheet.views)
				tiles.append_array(row.tiles)
			lines.append({"label": HairStyle.find(id).name, "tiles": tiles})
		var overview := await _compose("Hairstyles", lines, options.tile, columns)
		var path: String = options.out.path_join(sheet.file)
		failed = overview.save_png(path) != OK
		print("render_hair.gd: wrote %s" % ProjectSettings.globalize_path(path))
		quit(1 if failed else 0)
		return
	for id in ids:
		var rows := []
		for gear in [""] + sheet.gear:
			for i in RACES.size():
				var looks := {"hair": id, "beard": ""}
				if sheet.kind == "beard":
					looks = {"hair": options.hair if gear != "" else "", "beard": id}
				rows.append(await _render_row(stage, looks, RACES[i], Color.html(COLOURS[i]), gear, sheet.views))
		var grid := await _compose("%s  |  %s" % [id, HairStyle.find(id).name], rows, options.tile, sheet.views)
		var file: String = options.out.path_join(id + sheet.file)
		failed = grid.save_png(file) != OK or failed
		print("render_hair.gd: wrote %s" % ProjectSettings.globalize_path(file))
	quit(1 if failed else 0)


## A viewport of [param tile] pixels with the environment and a camera, in
## the game's MSAA.
func _stage(tile: int) -> Dictionary:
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
	camera.current = true
	return {"viewport": viewport, "camera": camera}


## One row: [param race]'s preset wearing [param styles] ("hair" and
## "beard": a style's id, or "") in [param color], and chest piece
## [param gear] ("" for none), in each of [param views].
func _render_row(stage: Dictionary, styles: Dictionary, race: String, color: Color, gear: String, views: Array) -> Dictionary:
	var model: Node3D = BASE_BODY.instantiate()
	stage.viewport.add_child(model)
	var looks := CharacterAppearance.preset(race)
	looks.hair = styles.hair
	looks.beard = styles.beard
	looks.hair_color = color
	if gear != "":
		var tints: Array[Color] = []
		for hex: String in TINTS[gear]:
			tints.append(Color.html(hex))
		CharacterGear.wear(model, GearPiece.find(gear), tints)
	looks.apply(model)
	var skeleton := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var tiles: Array[Image] = []
	for view: Dictionary in views:
		pose_at(model, StringName(view.pose), view.share)
		if view.head != 0.0:
			turn_head(model, view.head)
		model.rotation_degrees = Vector3(0.0, view.turn, 0.0)
		var joint := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(&"Head")).origin
		var target := Vector3(0.0, joint.y + view.look, 0.0)
		stage.camera.position = target + Vector3(0.0, view.rise, view.distance)
		stage.camera.look_at(target)
		for frame in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		tiles.append(stage.viewport.get_texture().get_image())
	model.queue_free()
	await process_frame
	var label := "%s, %s" % [race, gear.replace("_", " ") if gear != "" else "bare"]
	if styles.beard != "" and styles.hair != "":
		label += ", " + HairStyle.find(styles.hair).name.to_lower()
	return {"label": label, "tiles": tiles}


## One image of [param rows] (from [method _render_row]) in [param views],
## with captions, under [param title].
func _compose(title: String, rows: Array, tile: int, views: Array) -> Image:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(tile * views.size(), CAPTION * 2 + tile * rows.size())
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	_caption(viewport, title, Rect2(0, 0, viewport.size.x, CAPTION))
	for v in views.size():
		_caption(viewport, views[v].name, Rect2(v * tile, CAPTION, tile, CAPTION))
	for r in rows.size():
		for v in views.size():
			var picture := TextureRect.new()
			picture.texture = ImageTexture.create_from_image(rows[r].tiles[v])
			picture.position = Vector2(v * tile, CAPTION * 2 + r * tile)
			viewport.add_child(picture)
		var label := _caption(viewport, rows[r].label, Rect2(6, CAPTION * 2 + r * tile, tile * 2, CAPTION))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	for frame in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	viewport.queue_free()
	return image


func _caption(parent: Node, text: String, rect: Rect2) -> Label:
	var label := Label.new()
	label.text = text
	label.position = rect.position
	label.size = rect.size
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(label)
	return label
