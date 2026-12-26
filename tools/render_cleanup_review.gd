extends SceneTree
## Renders what tools/blender/cleanup_generated.py and
## tools/blender/build_detailed_props.py made, for review by eye
## before an asset is approved (docs/ASSET_PIPELINE.md, "Checking the
## cleanup"): each .glb's LOD0 (or the LODs --lod names) in the painterly
## prop shader (scenes/world/painterly_prop.gdshader), with its albedo and
## normal map (the PNGs beside the .glb that it references, #147) and its
## condition mask (<id>_<n>_condition.png beside the .glb, if there is one),
## under the game's environment, lit from the side, seen
## from the front (the model must face you) and in a three-quarter view
## like the prop framing's images. The background is transparent.
##
## A prop of build_detailed_props.py (#334) has one mesh, and its materials
## in .tres files beside the .glb: it is shown with those, as the game shows
## it. Their textures are imported ones, so run godot --headless --import
## first. Its levels of detail are made at import, so it has no --lod but 0.
##
## It reads the .glb files where they are (outside the project too: they are
## loaded at run time, not imported) and writes <out>/<id>_<n>_review.png,
## two views side by side; it writes nothing else. It needs a real
## renderer, not --headless. From the repo root:
##
##     xvfb-run -a godot --path . -s tools/render_cleanup_review.gd -- DIR [--out DIR] [--only ID]... [--lod N]... [--wear W]... [--normal-strength S]... [--ortho]
##
## DIR holds the .glb files (e.g. assets/generated/hair_01); --out defaults
## to DIR/review; --only (repeatable) names the models to render. --wear
## (repeatable, 0 new to 1 battered; default 0) renders the model at each
## wear (#89, PropCondition), one row per wear, all under the same light.
## --lod (repeatable; default 0) renders each LOD named, one row (or one
## row per wear) each, at LOD0's scale: to check that a LOD keeps the shape
## and the texture (#93). --normal-strength (repeatable, 0 to 2; default
## the shader's own, 1) renders the model at each strength of its normal
## map, one row each, all under the same light; 0 renders it without its
## normal map (#101: to judge what the baked normal map adds). --ortho
## renders, instead of those two views, three straight on: the front, the
## right side (as the front view shows it) and the top (the front down),
## to judge whether a boxy model's walls are upright and parallel (#102).
## Every view is orthographic, so a vertical edge stays vertical.

const SHADER := preload("res://scenes/world/painterly_prop.gdshader")
## GLTFState's flag that gives a mesh the tangents its normal map needs, as the import does.
const GENERATE_TANGENTS := 8
## The condition mask's file, beside the .glb (tools/blender/cleanup_generated.py).
const CONDITION_SUFFIX := "_condition.png"
const ENVIRONMENT := preload("res://scenes/env/world_environment.tscn")

## One view's size in pixels.
const VIEW_SIZE := Vector2i(512, 512)
## Where the camera looks from (towards the model's centre): the front, a
## little above; and its front right, from above, as the prop framing sees
## it (the model's front turned to your left).
const VIEWS: Array[Vector3] = [Vector3(0.0, 0.18, 1.0), Vector3(0.57, 0.3, 0.82)]
## The views of --ortho, straight on: the front, the right side and the top.
const ORTHO_VIEWS: Array[Vector3] = [Vector3(0.0, 0.0, 1.0), Vector3(1.0, 0.0, 0.0), Vector3(0.0, 1.0, 0.0)]
## The sun: from the model's front left, above.
const SUN_DIRECTION := Vector3(0.8, -0.6, -0.5)
## Room round the model, as a share of the view.
const MARGIN := 0.12
## The normal map's strength when --normal-strength gives none: the
## shader's own default.
const DEFAULT_NORMAL_STRENGTH := -1.0
## The highest --normal-strength (the shader's normal_strength range).
const MAX_NORMAL_STRENGTH := 2.0


func _init() -> void:
	# What it puts somewhere is there at once, and not a physics step later (#354).
	physics_interpolation = false
	var options := parse_args(OS.get_cmdline_user_args())
	if options.error != "":
		push_error("render_cleanup_review.gd: %s" % options.error)
		quit(2)
		return
	var dir: String = options.dir
	var out: String = options.out
	var only: Array[String] = options.only
	DirAccess.make_dir_recursive_absolute(out)
	var stems: Array[String] = []
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".glb") and (only.is_empty() or file.get_basename() in only):
			stems.append(file.get_basename())
	stems.sort()
	var views: Array[Vector3] = ORTHO_VIEWS if options.ortho else VIEWS
	_render_all.call_deferred(dir, out, stems, options.lods, options.wears, options.strengths, views)


## The command line [param args] read into a dictionary: dir, out, only,
## lods, wears, strengths (the normal map's strengths; -1 is the
## shader's default) and ortho, with the defaults filled in; and error, the
## reason the arguments can't be used, or "" when they can.
static func parse_args(args: PackedStringArray) -> Dictionary:
	var options := {
		dir = "", out = "", only = [] as Array[String], lods = [] as Array[int],
		wears = [] as Array[float], strengths = [] as Array[float], ortho = false, error = "",
	}
	var i := 0
	while i < args.size():
		var arg := args[i]
		if arg == "--out" and i + 1 < args.size():
			i += 1
			options.out = args[i]
		elif arg == "--only" and i + 1 < args.size():
			i += 1
			options.only.append(args[i])
		elif arg == "--lod" and i + 1 < args.size() and args[i + 1].is_valid_int():
			i += 1
			options.lods.append(args[i].to_int())
		elif arg == "--wear" and i + 1 < args.size() and args[i + 1].is_valid_float():
			i += 1
			options.wears.append(clampf(args[i].to_float(), 0.0, 1.0))
		elif arg == "--normal-strength" and i + 1 < args.size() and args[i + 1].is_valid_float():
			i += 1
			options.strengths.append(clampf(args[i].to_float(), 0.0, MAX_NORMAL_STRENGTH))
		elif arg == "--ortho":
			options.ortho = true
		elif options.dir == "" and not arg.begins_with("--"):
			options.dir = arg
		else:
			options.error = "unknown argument %s" % arg
			return options
		i += 1
	if options.dir == "" or not DirAccess.dir_exists_absolute(options.dir):
		options.error = "give the directory of the .glb files"
		return options
	if options.wears.is_empty():
		options.wears.append(0.0)
	if options.lods.is_empty():
		options.lods.append(0)
	if options.strengths.is_empty():
		options.strengths.append(DEFAULT_NORMAL_STRENGTH)
	if options.out == "":
		options.out = String(options.dir).path_join("review")
	return options


func _render_all(dir: String, out: String, stems: Array[String], lods: Array[int], wears: Array[float],
		strengths: Array[float], views: Array[Vector3]) -> void:
	var failed := 0
	for stem in stems:
		var image := await _render(dir.path_join(stem + ".glb"), lods, wears, strengths, views)
		if image == null:
			failed += 1
			continue
		var path := out.path_join(stem + "_review.png")
		image.save_png(path)
		print("render_cleanup_review.gd: wrote %s" % path)
	quit(1 if failed else 0)


## The model's LODs [param lods] from each of [param views] (directions
## from the model towards the camera), side by side, one row per LOD, wear
## in [param wears] and normal-map strength in [param strengths]; null when
## the .glb can't be read or lacks one of them.
func _render(path: String, lods: Array[int], wears: Array[float], strengths: Array[float],
		views: Array[Vector3]) -> Image:
	var loaded := load_model(path)
	if loaded.has("error"):
		push_error("render_cleanup_review.gd: %s" % loaded.error)
		return null
	var model: Node3D = loaded.model
	var meshes: Dictionary = loaded.meshes
	for lod in lods:
		if not meshes.has(lod):
			push_error("render_cleanup_review.gd: %s has no LOD%d" % [path, lod])
			model.free()
			return null

	var viewport := SubViewport.new()
	viewport.size = VIEW_SIZE
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	add_stage(viewport)
	viewport.add_child(model)
	var box: AABB = loaded.box
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = box.size.length() * (1.0 + MARGIN)
	camera.far = box.size.length() * 20.0
	viewport.add_child(camera)
	camera.current = true

	var sheet := Image.create(VIEW_SIZE.x * views.size(), VIEW_SIZE.y * lods.size() * wears.size() * strengths.size(),
		false, Image.FORMAT_RGBA8)
	var row := 0
	for lod in lods:
		var shown: MeshInstance3D = meshes[lod]
		for other: int in meshes:
			(meshes[other] as MeshInstance3D).visible = other == lod
		for wear in wears:
			PropCondition.set_wear(shown, wear)
			for strength in strengths:
				for look: Dictionary in loaded.looks:
					_set_normal_strength(look.material, look.normal_map, strength, look.strength)
				await _render_row(viewport, camera, box, sheet, row, views)
				row += 1
	viewport.queue_free()
	return sheet


## The model at [param path], set up for review as this tool renders it, and
## as the triage app (scripts/debug/asset_triage.gd, #135) shows it, its
## meshes hidden:
## - a .glb of tools/blender/cleanup_generated.py: every LOD in the painterly
##   prop shader, with the model's albedo, normal map and condition mask
##   (beside the .glb);
## - one of tools/blender/build_detailed_props.py, which has <id>.tres beside
##   it (#334): its one mesh, as LOD 0, with its own materials.
## Returns {model (the scene, not in the tree), meshes (LOD number ->
## MeshInstance3D), looks (for each material with a normal map: {material,
## normal_map, strength (its own, null for the shader's default)}), detailed
## (whether it is of the second kind), box (LOD0's bounds)}; or {error}, when
## the .glb or a material can't be read, or it has no mesh to show.
static func load_model(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {error = "there is no %s" % path}
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var detailed := FileAccess.file_exists(path.get_basename() + ".tres")
	if document.append_from_file(path, state, GENERATE_TANGENTS if detailed else 0) != OK:
		return {error = "can't read %s" % path}
	var model: Node = document.generate_scene(state)
	if model == null:
		return {error = "can't read %s" % path}
	if detailed:
		return _load_detailed(path, model)
	var meshes := {}
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var lod := String(node.name).get_slice("_LOD", 1)
		if String(node.name).contains("_LOD") and lod.is_valid_int():
			meshes[lod.to_int()] = node
		node.visible = false
	if not meshes.has(0):
		model.free()
		return {error = "%s has no _LOD0 mesh" % path}
	var lod0: MeshInstance3D = meshes[0]
	var standard := lod0.mesh.surface_get_material(0) as StandardMaterial3D
	var material := ShaderMaterial.new()
	material.shader = SHADER
	var normal_map: Texture2D = null
	if standard != null:
		material.set_shader_parameter(&"albedo_texture", _mipmapped(standard.albedo_texture))
		normal_map = _mipmapped(standard.normal_texture)
		material.set_shader_parameter(&"normal_texture", normal_map)
	var mask_path := path.get_basename() + CONDITION_SUFFIX
	if FileAccess.file_exists(mask_path):
		var mask := Image.load_from_file(mask_path)
		if mask != null:
			mask.generate_mipmaps()
			material.set_shader_parameter(&"condition_mask", ImageTexture.create_from_image(mask))
	for lod: int in meshes:
		(meshes[lod] as MeshInstance3D).material_override = material
	return {model = model, meshes = meshes, detailed = false, box = lod0.mesh.get_aabb(),
		looks = [{material = material, normal_map = normal_map, strength = null}]}


## [method load_model] for the scene [param model] of a detailed prop's .glb:
## each surface gets a copy of the material of its name beside the .glb.
static func _load_detailed(path: String, model: Node) -> Dictionary:
	var found := model.find_children("*", "MeshInstance3D", true, false)
	if found.size() != 1:
		model.free()
		return {error = "%s has a material beside it, so it should have one mesh, not %d" % [path, found.size()]}
	var mesh: MeshInstance3D = found[0]
	mesh.visible = false
	var looks: Array[Dictionary] = []
	for surface in mesh.mesh.get_surface_count():
		var slot := mesh.mesh.surface_get_material(surface)
		var file := path.get_base_dir().path_join("%s.tres" % (slot.resource_name if slot != null else ""))
		var own: ShaderMaterial = null
		if FileAccess.file_exists(file):
			own = ResourceLoader.load(ProjectSettings.localize_path(file)) as ShaderMaterial
		if own == null:
			model.free()
			return {error = "can't read the material %s; if it is there, run godot --headless --import" % file}
		var material: ShaderMaterial = own.duplicate()
		mesh.set_surface_override_material(surface, material)
		var normal_map := material.get_shader_parameter(&"normal_texture") as Texture2D
		if normal_map != null:
			looks.append({material = material, normal_map = normal_map,
				strength = material.get_shader_parameter(&"normal_strength")})
	return {model = model, meshes = {0: mesh}, detailed = true, box = mesh.mesh.get_aabb(), looks = looks}


## Adds the game's environment to [param parent], its sun lit from the
## model's front left, above ([constant SUN_DIRECTION]), without shadows:
## the light every review is seen in. Returns the environment.
static func add_stage(parent: Node) -> Node:
	var environment := ENVIRONMENT.instantiate()
	parent.add_child(environment)
	var sun := environment.get_node_or_null("Sun") as DirectionalLight3D
	if sun != null:
		sun.shadow_enabled = false
		sun.basis = Basis.looking_at(SUN_DIRECTION)
	return environment


## Renders each of [param views] into row [param row] of [param sheet].
func _render_row(viewport: SubViewport, camera: Camera3D, box: AABB, sheet: Image, row: int,
		views: Array[Vector3]) -> void:
	for v in views.size():
		var direction := views[v].normalized()
		camera.position = box.get_center() + direction * box.size.length() * 5.0
		camera.look_at(box.get_center(), camera_up(direction))
		for frame in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var view := viewport.get_texture().get_image()
		view.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(view, Rect2i(Vector2i.ZERO, VIEW_SIZE), Vector2i(VIEW_SIZE.x * v, VIEW_SIZE.y * row))


## The camera's up for a view from [param direction]: +Y, but from straight
## above (where +Y is the view's own direction) -Z, so the model's front
## (+Z) is at the bottom of the image.
static func camera_up(direction: Vector3) -> Vector3:
	return Vector3.FORWARD if absf(direction.normalized().y) > 0.999 else Vector3.UP


## Gives [param material] the normal map [param normal_map] at
## [param strength]: none at 0, and at [constant DEFAULT_NORMAL_STRENGTH] the
## strength [param own] that the model's material has, or the shader's
## default when that is null.
static func _set_normal_strength(material: ShaderMaterial, normal_map: Texture2D, strength: float,
		own: Variant = null) -> void:
	material.set_shader_parameter(&"normal_texture", normal_map if strength != 0.0 else null)
	if strength == DEFAULT_NORMAL_STRENGTH:
		material.set_shader_parameter(&"normal_strength", own)
	else:
		material.set_shader_parameter(&"normal_strength", strength)


static func _mipmapped(texture: Texture2D) -> Texture2D:
	if texture == null:
		return null
	var image := texture.get_image()
	if image == null:
		return texture
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
