extends SceneTree
## Renders what tools/blender/cleanup_generated.py made, for review by eye
## before an asset is approved (docs/ASSET_PIPELINE.md, "Checking the
## cleanup"): each .glb's LOD0 (or the LODs --lod names) in the painterly
## prop shader (scenes/world/painterly_prop.gdshader), with its albedo,
## normal map and condition mask (<id>_<n>_condition.png beside the .glb,
## if there is one), under the game's environment, lit from the side, seen
## from the front (the model must face you) and in a three-quarter view
## like the prop framing's images. The background is transparent.
##
## It reads the .glb files where they are (outside the project too: they are
## loaded at run time, not imported) and writes <out>/<id>_<n>_review.png,
## two views side by side; it writes nothing else. It needs a real
## renderer, not --headless. From the repo root:
##
##     xvfb-run -a godot --path . -s tools/render_cleanup_review.gd -- DIR [--out DIR] [--only ID]... [--lod N]... [--wear W]...
##
## DIR holds the .glb files (e.g. assets/generated/hair_01); --out defaults
## to DIR/review; --only (repeatable) names the models to render. --wear
## (repeatable, 0 new to 1 battered; default 0) renders the model at each
## wear (#89, PropCondition), one row per wear, all under the same light.
## --lod (repeatable; default 0) renders each LOD named, one row (or one
## row per wear) each, at LOD0's scale: to check that a LOD keeps the shape
## and the texture (#93).

const SHADER := preload("res://scenes/world/painterly_prop.gdshader")
## The condition mask's file, beside the .glb (tools/blender/cleanup_generated.py).
const CONDITION_SUFFIX := "_condition.png"
const ENVIRONMENT := preload("res://scenes/env/world_environment.tscn")

## One view's size in pixels.
const VIEW_SIZE := Vector2i(512, 512)
## Where the camera looks from (towards the model's centre): the front, a
## little above; and its front right, from above, as the prop framing sees
## it (the model's front turned to your left).
const VIEWS: Array[Vector3] = [Vector3(0.0, 0.18, 1.0), Vector3(0.57, 0.3, 0.82)]
## The sun: from the model's front left, above.
const SUN_DIRECTION := Vector3(0.8, -0.6, -0.5)
## Room round the model, as a share of the view.
const MARGIN := 0.12


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var dir := ""
	var out := ""
	var only: Array[String] = []
	var wears: Array[float] = []
	var lods: Array[int] = []
	var i := 0
	while i < args.size():
		var arg := args[i]
		if arg == "--out" and i + 1 < args.size():
			i += 1
			out = args[i]
		elif arg == "--only" and i + 1 < args.size():
			i += 1
			only.append(args[i])
		elif arg == "--lod" and i + 1 < args.size() and args[i + 1].is_valid_int():
			i += 1
			lods.append(args[i].to_int())
		elif arg == "--wear" and i + 1 < args.size() and args[i + 1].is_valid_float():
			i += 1
			wears.append(clampf(args[i].to_float(), 0.0, 1.0))
		elif dir == "" and not arg.begins_with("--"):
			dir = arg
		else:
			push_error("render_cleanup_review.gd: unknown argument %s" % arg)
			quit(2)
			return
		i += 1
	if dir == "" or not DirAccess.dir_exists_absolute(dir):
		push_error("render_cleanup_review.gd: give the directory of the .glb files")
		quit(2)
		return
	if wears.is_empty():
		wears.append(0.0)
	if lods.is_empty():
		lods.append(0)
	if out == "":
		out = dir.path_join("review")
	DirAccess.make_dir_recursive_absolute(out)
	var stems: Array[String] = []
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".glb") and (only.is_empty() or file.get_basename() in only):
			stems.append(file.get_basename())
	stems.sort()
	_render_all.call_deferred(dir, out, stems, lods, wears)


func _render_all(dir: String, out: String, stems: Array[String], lods: Array[int], wears: Array[float]) -> void:
	var failed := 0
	for stem in stems:
		var image := await _render(dir.path_join(stem + ".glb"), lods, wears)
		if image == null:
			failed += 1
			continue
		var path := out.path_join(stem + "_review.png")
		image.save_png(path)
		print("render_cleanup_review.gd: wrote %s" % path)
	quit(1 if failed else 0)


## The model's LODs [param lods] from each of [constant VIEWS], side by
## side, one row per LOD and wear in [param wears]; null when the .glb
## can't be read or lacks one of them.
func _render(path: String, lods: Array[int], wears: Array[float]) -> Image:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(path, state) != OK:
		push_error("render_cleanup_review.gd: can't read %s" % path)
		return null
	var model: Node = document.generate_scene(state)
	var meshes := {}
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var lod := String(node.name).get_slice("_LOD", 1)
		if String(node.name).contains("_LOD") and lod.is_valid_int():
			meshes[lod.to_int()] = node
		node.visible = false
	for lod in [0] + lods:
		if not meshes.has(lod):
			push_error("render_cleanup_review.gd: %s has no _LOD%d mesh" % [path, lod])
			model.free()
			return null
	var lod0: MeshInstance3D = meshes[0]
	var standard := lod0.mesh.surface_get_material(0) as StandardMaterial3D
	var material := ShaderMaterial.new()
	material.shader = SHADER
	if standard != null:
		material.set_shader_parameter(&"albedo_texture", _mipmapped(standard.albedo_texture))
		material.set_shader_parameter(&"normal_texture", _mipmapped(standard.normal_texture))
	var mask_path := path.get_basename() + CONDITION_SUFFIX
	if FileAccess.file_exists(mask_path):
		var mask := Image.load_from_file(mask_path)
		if mask != null:
			mask.generate_mipmaps()
			material.set_shader_parameter(&"condition_mask", ImageTexture.create_from_image(mask))
	for lod in lods:
		(meshes[lod] as MeshInstance3D).material_override = material

	var viewport := SubViewport.new()
	viewport.size = VIEW_SIZE
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var environment := ENVIRONMENT.instantiate()
	viewport.add_child(environment)
	var sun := environment.get_node_or_null("Sun") as DirectionalLight3D
	if sun != null:
		sun.shadow_enabled = false
		sun.basis = Basis.looking_at(SUN_DIRECTION)
	viewport.add_child(model)
	var box := lod0.mesh.get_aabb()
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = box.size.length() * (1.0 + MARGIN)
	camera.far = box.size.length() * 20.0
	viewport.add_child(camera)
	camera.current = true

	var sheet := Image.create(VIEW_SIZE.x * VIEWS.size(), VIEW_SIZE.y * lods.size() * wears.size(), false,
		Image.FORMAT_RGBA8)
	var row := 0
	for lod in lods:
		var shown: MeshInstance3D = meshes[lod]
		for other: int in meshes:
			(meshes[other] as MeshInstance3D).visible = other == lod
		for wear in wears:
			PropCondition.set_wear(shown, wear)
			await _render_row(viewport, camera, box, sheet, row)
			row += 1
	viewport.queue_free()
	return sheet


## Renders each of [constant VIEWS] into row [param row] of [param sheet].
func _render_row(viewport: SubViewport, camera: Camera3D, box: AABB, sheet: Image, row: int) -> void:
	for v in VIEWS.size():
		var direction := VIEWS[v].normalized()
		camera.position = box.get_center() + direction * box.size.length() * 5.0
		camera.look_at(box.get_center())
		for frame in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var view := viewport.get_texture().get_image()
		view.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(view, Rect2i(Vector2i.ZERO, VIEW_SIZE), Vector2i(VIEW_SIZE.x * v, VIEW_SIZE.y * row))


func _mipmapped(texture: Texture2D) -> Texture2D:
	if texture == null:
		return null
	var image := texture.get_image()
	if image == null:
		return texture
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
