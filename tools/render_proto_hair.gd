extends SceneTree
## Renders the hair prototypes of #179 side by side: for each style, one grid
## with option A (cut by colour from an AI bust, tools/blender/
## proto_hair_key.py) next to option B (sculpted clumps, tools/blender/
## proto_hair_clumps.py), on the human, elf and dwarf presets (a row each),
## standing idle, from the front, three-quarters and the back, under the game's environment
## and in the game's hair shader.
##
## It writes <out>/<id>_grid.png and nothing else. An option with no model of
## a style leaves its half empty, and says so. It needs a real renderer, not
## --headless. From the repo root:
##
##     xvfb-run -a godot --path . -s tools/render_proto_hair.gd -- --out DIR [--a DIR] [--b DIR] [--only ID]... [--tile PIXELS]
##
## Both options are made on the neutral body and sit rigid on the head, as a
## hairstyle does in the game; what hangs below the chin is draped, here only,
## on each preset's own neck, shoulders and back (drape()), so a dwarf's do
## not swallow hair that a finished, rigged style would lay over them.
##
## --a and --b are the directories the two prototype tools wrote; at least one
## is needed.

const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
const ENVIRONMENT := preload("res://scenes/env/world_environment.tscn")
const HAIR_MATERIAL := preload("res://assets/hair/hair.tres")
const RACES: Array[String] = ["human", "elf", "dwarf"]
## A hair colour for each race's row, as in tests/test_hair_showcase.gd: dark
## brown, flaxen and grey.
const COLOURS: Array[String] = ["#3b2a1c", "#d8c08e", "#8c8782"]
const VIEWS := {"front": 0.0, "three-quarter": -40.0, "back": 180.0}
const OPTIONS := {"a": "A: AI bust, cut by colour", "b": "B: sculpted clumps"}
const DEFAULT_TILE := 420
const CAPTION := 34
## The camera: its field of view, how far it stands from the head, and how
## far below the head joint it looks, so hair to the chest is in view.
const FOV := 26.0
const DISTANCE := 1.42
const LOOK_DOWN := 0.07
## How much of the occlusion painted into the vertex colours shows.
const OCCLUSION := 0.85
## Hair is rigid on the head down to DRAPE_TOP and follows the body from
## DRAPE_BOTTOM on (the neutral body's heights, metres: its chin and its
## collar). It moves as the body's skin around it does, the nearest counting
## most, over about DRAPE_REACH; one body vertex in DRAPE_STEP is enough.
const DRAPE_TOP := 1.61
const DRAPE_BOTTOM := 1.51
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


## The command line as a dictionary: out, a, b, only, tile and error ("" when
## it is valid).
static func parse_args(args: PackedStringArray) -> Dictionary:
	var options := {"out": "", "a": "", "b": "", "only": [] as Array[String], "tile": DEFAULT_TILE, "error": ""}
	var i := 0
	while i < args.size():
		var name := args[i].trim_prefix("--")
		if not args[i].begins_with("--") or not name in ["out", "a", "b", "only", "tile"]:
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
	elif options.a == "" and options.b == "":
		options.error = "--a or --b is required"
	elif options.tile < 32 or options.tile > 1024:
		options.error = "--tile must be from 32 to 1024 pixels"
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


## The mesh of [param prototype] (a sidecar from [method prototypes]) in the
## game's hair material, or null (with an error).
static func load_mesh(prototype: Dictionary) -> Mesh:
	var path: String = prototype.dir.path_join(prototype.id + ".glb")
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
			var mesh := load_mesh(sides[side][id])
			if mesh == null:
				failed = true
				continue
			tiles[side] = await _render_option(stage, mesh)
		var grid := await _compose(id, tiles, options.tile)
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
func _render_option(stage: Dictionary, mesh: Mesh) -> Array:
	var rows := []
	for i in RACES.size():
		var model: Node3D = stage.models[i]
		model.visible = true
		var piece := put_on(model, mesh, Color.html(COLOURS[i]), stage.neutral)
		var skeleton := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var row: Array[Image] = []
		for view: String in VIEWS:
			model.rotation_degrees = Vector3(0.0, VIEWS[view], 0.0)
			var joint := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(&"Head")).origin
			var target := Vector3(0.0, joint.y - LOOK_DOWN, 0.0)
			stage.camera.position = target + Vector3(0.0, 0.06, DISTANCE)
			stage.camera.look_at(target)
			for frame in 4:
				await process_frame
			await RenderingServer.frame_post_draw
			row.append(stage.viewport.get_texture().get_image())
		rows.append(row)
		piece.free()
		model.visible = false
	return rows


## One image of [param tiles] (option -> rows of views), option A's half next
## to option B's, with captions.
func _compose(id: String, tiles: Dictionary, tile: int) -> Image:
	var half := tile * VIEWS.size()
	var gap := tile / 12
	var size := Vector2i(half * 2 + gap, CAPTION * 2 + tile * RACES.size())
	var viewport := SubViewport.new()
	viewport.size = size
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var left := 0
	for side: String in OPTIONS:
		_caption(viewport, "%s  |  %s" % [id, OPTIONS[side]], Rect2(left, 0, half, CAPTION))
		for v in VIEWS.size():
			_caption(viewport, VIEWS.keys()[v], Rect2(left + v * tile, CAPTION, tile, CAPTION))
		if not tiles.has(side):
			_caption(viewport, "no model yet", Rect2(left, CAPTION * 2, half, tile * RACES.size()))
		else:
			for row in RACES.size():
				for v in VIEWS.size():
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
