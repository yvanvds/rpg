extends SceneTree
## Renders the hair prototypes of #179 (what is left of them: option A, tools/
## blender/proto_hair_key.py, which the game does not use and #206 retires):
## for each style, one grid of one or two directories of prototypes side by
## side, on the human, elf and dwarf presets (a row each), standing idle,
## under the game's environment and in the game's hair shader (or, for hair
## that says so in its sidecar, scenes/characters/
## painterly_hair_strands.gdshader, the same cut out strand by strand). The
## game's procedural hairstyles are rendered by tools/render_hair.gd.
##
## It writes <out>/<id>_grid.png and nothing else. Where the other directory
## has a style, one with no model of it leaves its half empty, and says so. It
## needs a real renderer, not --headless. From the repo root:
##
##     xvfb-run -a godot --path . -s tools/render_proto_hair.gd -- --out DIR [--a DIR] [--b DIR] [--a-name TEXT]
##         [--b-name TEXT] [--only ID]... [--views NAME,NAME...] [--lod N] [--tile PIXELS]
##
## The directories are ones tools/blender/proto_hair_key.py wrote; at least
## one is needed. --views picks from VIEWS (by default front, three-quarter
## and back). --lod renders a lower level of detail.
##
## The hair is made on the neutral body and sits rigid on the head; what
## hangs below the chin is draped, here only, on each preset's own neck,
## shoulders and back (drape()), so a dwarf's do not swallow it.

const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
const ENVIRONMENT := preload("res://scenes/env/world_environment.tscn")
const HAIR_MATERIAL := preload("res://assets/hair/hair.tres")
const STRANDS_SHADER := preload("res://scenes/characters/painterly_hair_strands.gdshader")
const RACES: Array[String] = ["human", "elf", "dwarf"]
## A hair colour for each race's row, as in tests/test_hair_showcase.gd: dark
## brown, flaxen and grey.
const COLOURS: Array[String] = ["#3b2a1c", "#d8c08e", "#8c8782"]
## The views: how far the character is turned (degrees), how far away the
## camera stands (metres), how far above the head joint it looks, and how far
## above that point it stands. At the default --tile, "play distance" shows the
## character as large as the player's camera does (3.5 m away, 70 degrees) on a
## screen 1080 pixels high.
const VIEWS := {
	"front": [0.0, 1.42, -0.07, 0.06],
	"three-quarter": [-40.0, 1.42, -0.07, 0.06],
	"three-quarter right": [40.0, 1.42, -0.07, 0.06],
	"side": [-90.0, 1.42, -0.07, 0.06],
	"back": [180.0, 1.42, -0.07, 0.06],
	"hairline": [-22.0, 0.62, 0.09, 0.02],
	"crown": [-30.0, 0.72, 0.1, 0.5],
	"nape": [180.0, 0.8, 0.0, 0.03],
	"play distance": [-40.0, 4.13, -0.4, 0.5],
}
const DEFAULT_VIEWS: Array[String] = ["front", "three-quarter", "back"]
const OPTIONS := {"a": "A: AI bust, cut by colour", "b": "B: sculpted clumps"}
const DEFAULT_TILE := 420
const CAPTION := 34
const FOV := 26.0
## How much of the occlusion painted into the vertex colours shows.
const OCCLUSION := 0.85
## Hair is rigid on the head down to DRAPE_TOP and follows the body from
## DRAPE_BOTTOM on (the neutral body's heights, metres: its chin and its
## collar). It moves as the body's skin around it does, the nearest counting
## most, over about DRAPE_REACH; one body vertex in DRAPE_STEP is enough.
const DRAPE_TOP := 1.64
const DRAPE_BOTTOM := 1.49
const DRAPE_REACH := 0.04
const DRAPE_STEP := 3
## The arms, which move on their own, lie further out than this.
const DRAPE_HALF_WIDTH := 0.17


func _init() -> void:
	var options := parse_args(OS.get_cmdline_user_args())
	if options.error != "":
		push_error("render_proto_hair.gd: " + options.error)
		quit(2)
		return
	_render_all.call_deferred(options)


## The command line as a dictionary: out, a, b, a-name, b-name, only, views,
## lod, tile and error ("" when it is valid).
static func parse_args(args: PackedStringArray) -> Dictionary:
	var options := {"out": "", "a": "", "b": "", "a-name": OPTIONS.a, "b-name": OPTIONS.b, "only": [] as Array[String],
			"views": DEFAULT_VIEWS.duplicate(), "lod": 0, "tile": DEFAULT_TILE, "error": ""}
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
		elif name == "views":
			options.views.assign(args[i].split(","))
		elif name in ["tile", "lod"]:
			options[name] = args[i].to_int()
		else:
			options[name] = args[i]
		i += 1
	if options.out == "":
		options.error = "--out is required"
	elif options.a == "" and options.b == "":
		options.error = "--a or --b is required"
	elif options.tile < 32 or options.tile > 1024:
		options.error = "--tile must be from 32 to 1024 pixels"
	elif options.lod < 0:
		options.error = "--lod must be 0 or more"
	for view: String in options.views:
		if options.error == "" and not VIEWS.has(view):
			options.error = "no view \"%s\" (expected some of %s)" % [view, ", ".join(VIEWS.keys())]
	for side: String in OPTIONS:
		if options.error == "" and options[side] != "" and not DirAccess.dir_exists_absolute(options[side]):
			options.error = "no directory %s" % options[side]
	return options


## The prototypes in [param dir]: id -> its sidecar, with "dir".
static func prototypes(dir: String) -> Dictionary:
	var found := {}
	if dir == "":
		return found
	for file in DirAccess.get_files_at(dir):
		if not file.ends_with(".json"):
			continue
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join(file)))
		if data is Dictionary and data.get("materials") is Dictionary and data.has("id"):
			data["dir"] = dir
			found[data.id] = data
	return found


## The mesh of [param prototype] (a sidecar from [method prototypes]) at the
## level of detail [param lod] in the game's hair material, or cut out strand
## by strand where its sidecar says "strands"; null (with an error) if it
## cannot be loaded.
static func load_mesh(prototype: Dictionary, lod := 0) -> Mesh:
	var path: String = prototype.dir.path_join(prototype.id + ("_lod%d" % lod if lod > 0 else "") + ".glb")
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(path, state) != OK:
		push_error("render_proto_hair.gd: cannot load %s" % path)
		return null
	var scene: Node = document.generate_scene(state)
	var found := scene.find_children("*", "MeshInstance3D", true, false)
	var mesh: ArrayMesh = found[0].mesh if not found.is_empty() else null
	scene.free()
	if mesh == null:
		push_error("render_proto_hair.gd: %s has no mesh" % path)
		return null
	for surface in mesh.get_surface_count():
		var name := mesh.surface_get_material(surface).resource_name
		if not prototype.materials.has(name):
			push_error("render_proto_hair.gd: %s: no material \"%s\" in its sidecar" % [path, name])
			return null
		var wanted: Dictionary = prototype.materials[name]
		var image := Image.load_from_file(prototype.dir.path_join(wanted.albedo))
		if image == null:
			push_error("render_proto_hair.gd: %s: no texture %s" % [path, wanted.albedo])
			return null
		image.generate_mipmaps()
		var material := HAIR_MATERIAL.duplicate() as ShaderMaterial
		if prototype.get("strands", false):
			material.shader = STRANDS_SHADER
		material.set_shader_parameter(&"albedo_texture", ImageTexture.create_from_image(image))
		material.set_shader_parameter(&"shade", float(wanted.shade))
		material.set_shader_parameter(&"ao_strength", OCCLUSION)
		mesh.surface_set_material(surface, material)
	return mesh


## Puts [param mesh] on [param model] in [param color]: on its head, as
## CharacterHair puts a hairstyle, draped over its shoulders from
## [param neutral] ([method neutral_points]).
static func put_on(model: Node3D, mesh: Mesh, color: Color, neutral: PackedVector3Array) -> MeshInstance3D:
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var head := skeleton.get_bone_global_pose(skeleton.find_bone(&"Head")) \
			* CharacterGear.head_transform(model, CharacterAppearance.applied_weights(model))
	var piece := MeshInstance3D.new()
	piece.mesh = drape(mesh, head, neutral, body_points(model))
	skeleton.add_child(piece)
	piece.set_instance_shader_parameter(&"hair_color", color)
	return piece


## The neutral body's vertices, in the space both options are made in: the
## mesh as it is, unshaped and unposed.
static func neutral_points(model: Node3D) -> PackedVector3Array:
	var body: MeshInstance3D = model.find_child(CharacterAppearance.SKIN_MESH, true, false)
	return body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]


## The body's vertices on [param model], posed, in its skeleton's space.
static func body_points(model: Node3D) -> PackedVector3Array:
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var body: MeshInstance3D = model.find_child(CharacterAppearance.SKIN_MESH, true, false)
	return GearClipping.posed(body, skeleton).positions


## [param mesh] (in the neutral body's space) on the head placed by
## [param head]; below the chin each vertex moves as the skin around it does
## from [param neutral] to [param shaped] (the same body's vertices).
static func drape(mesh: ArrayMesh, head: Transform3D, neutral: PackedVector3Array,
		shaped: PackedVector3Array) -> ArrayMesh:
	var from := PackedVector3Array()
	var moves := PackedVector3Array()
	for i in range(0, neutral.size(), DRAPE_STEP):
		if neutral[i].y < DRAPE_TOP and neutral[i].y > DRAPE_TOP - 0.55 and absf(neutral[i].x) < DRAPE_HALF_WIDTH:
			from.append(neutral[i])
			moves.append(shaped[i] - neutral[i])
	var draped := ArrayMesh.new()
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in points.size():
			var point := points[i]
			var share := smoothstep(DRAPE_TOP, DRAPE_BOTTOM, point.y)
			var placed := head * point
			if share > 0.0 and not from.is_empty():
				var nearest := INF
				for other in from:
					nearest = minf(nearest, other.distance_squared_to(point))
				var move := Vector3.ZERO
				var total := 0.0
				for k in from.size():
					var further := from[k].distance_squared_to(point) - nearest
					if further < DRAPE_REACH * DRAPE_REACH * 5.0:
						var weight := exp(-further / (DRAPE_REACH * DRAPE_REACH))
						move += moves[k] * weight
						total += weight
				placed = placed.lerp(point + move / total, share)
			points[i] = placed
		arrays[Mesh.ARRAY_VERTEX] = points
		draped.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		draped.surface_set_material(surface, mesh.surface_get_material(surface))
	return draped


func _render_all(options: Dictionary) -> void:
	var sides := {"a": prototypes(options.a), "b": prototypes(options.b)}
	var ids: Array[String] = []
	for side: String in sides:
		for id: String in sides[side]:
			if not id in ids and (options.only.is_empty() or id in options.only):
				ids.append(id)
	ids.sort()
	for id: String in options.only:
		if not id in ids:
			push_error("render_proto_hair.gd: no prototype \"%s\"" % id)
			quit(1)
			return
	if ids.is_empty():
		push_error("render_proto_hair.gd: no prototypes to render")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(options.out)
	var stage := _stage(options.tile)
	var failed := false
	for id in ids:
		var tiles := {}
		for side: String in OPTIONS:
			if not sides[side].has(id):
				continue
			var mesh := load_mesh(sides[side][id], options.lod)
			if mesh == null:
				failed = true
				continue
			tiles[side] = await _render_option(stage, mesh, options.views)
		var grid := await _compose(id, tiles, options)
		var file: String = options.out.path_join(id + "_grid.png")
		failed = grid.save_png(file) != OK or failed
		print("render_proto_hair.gd: wrote %s" % ProjectSettings.globalize_path(file))
	quit(1 if failed else 0)


## A viewport of [param tile] pixels with the environment, a camera and the
## three presets, bald, out of one another's sight.
func _stage(tile: int) -> Dictionary:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(tile, tile)
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	viewport.add_child(ENVIRONMENT.instantiate())
	var camera := Camera3D.new()
	camera.fov = FOV
	viewport.add_child(camera)
	camera.current = true
	var models: Array[Node3D] = []
	for race in RACES:
		var model: Node3D = BASE_BODY.instantiate()
		viewport.add_child(model)
		var looks := CharacterAppearance.preset(race)
		looks.hair = ""
		looks.beard = ""
		looks.apply(model)
		stand(model)
		model.visible = false
		models.append(model)
	return {"viewport": viewport, "camera": camera, "models": models, "neutral": neutral_points(models[0])}


## Puts [param model] in the idle pose's first frame, and keeps it there.
static func stand(model: Node3D) -> void:
	var player := CharacterAnimations.find_player(model)
	CharacterAnimations.play(player, &"idle")
	player.seek(0.0, true)
	player.pause()


## The tiles of one option's [param mesh]: a row of views per race.
func _render_option(stage: Dictionary, mesh: Mesh, views: Array[String]) -> Array:
	var rows := []
	for i in RACES.size():
		var model: Node3D = stage.models[i]
		model.visible = true
		var piece := put_on(model, mesh, Color.html(COLOURS[i]), stage.neutral)
		var skeleton := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var row: Array[Image] = []
		for view in views:
			model.rotation_degrees = Vector3(0.0, VIEWS[view][0], 0.0)
			var joint := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(&"Head")).origin
			var target := Vector3(0.0, joint.y + VIEWS[view][2], 0.0)
			stage.camera.position = target + Vector3(0.0, VIEWS[view][3], VIEWS[view][1])
			stage.camera.look_at(target)
			for frame in 4:
				await process_frame
			await RenderingServer.frame_post_draw
			row.append(stage.viewport.get_texture().get_image())
		rows.append(row)
		piece.free()
		model.visible = false
	return rows


## One image of [param tiles] (option -> rows of views): the halves of the
## options asked for next to each other, with captions.
func _compose(id: String, tiles: Dictionary, options: Dictionary) -> Image:
	var tile: int = options.tile
	var views: Array[String] = options.views
	var half := tile * views.size()
	var gap := tile / 12
	var shown: Array = OPTIONS.keys().filter(func(side: String) -> bool: return options[side] != "")
	var viewport := SubViewport.new()
	viewport.size = Vector2i(half * shown.size() + gap * (shown.size() - 1), CAPTION * 2 + tile * RACES.size())
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var left := 0
	for side: String in shown:
		_caption(viewport, "%s  |  %s" % [id, options[side + "-name"]], Rect2(left, 0, half, CAPTION))
		for v in views.size():
			_caption(viewport, views[v], Rect2(left + v * tile, CAPTION, tile, CAPTION))
		if not tiles.has(side):
			_caption(viewport, "no model yet", Rect2(left, CAPTION * 2, half, tile * RACES.size()))
		else:
			for row in RACES.size():
				for v in views.size():
					var picture := TextureRect.new()
					picture.texture = ImageTexture.create_from_image(tiles[side][row][v])
					picture.position = Vector2(left + v * tile, CAPTION * 2 + row * tile)
					viewport.add_child(picture)
				_caption(viewport, RACES[row], Rect2(left, CAPTION * 2 + row * tile, tile / 3.0, CAPTION))
		left += half + gap
	for frame in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	viewport.queue_free()
	return image


func _caption(parent: Node, text: String, rect: Rect2) -> void:
	var label := Label.new()
	label.text = text
	label.position = rect.position
	label.size = rect.size
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(label)
