extends SceneTree
## Renders the item icons: one per model a base type or material names in
## data/items/ (docs/design/items.md), written to the icon path the data
## gives, with its tint mask beside it (the icon's name + "_mask.png": white
## where the item's tint goes, black elsewhere).
##
## Each model is drawn in an offscreen viewport, turned a little and seen
## from the front and above, under a soft key and fill light, on a
## transparent background. Its tinted surfaces (material "tint") are drawn
## white, so the tint can be multiplied in at run time
## (scenes/items/item_icon.gdshader); a model without any is tinted all
## over, so its mask is its whole silhouette.
##
## A worn base type (one with a "gear" piece, docs/design/gear.md) is
## drawn as its gear piece (GearPiece) with its tints white, and its mask is
## the piece's own tint mask, unshaded: R, G and B where the primary,
## secondary and trim channels go. A weapon is laid on its side first. A hung
## piece (the lantern) takes no tints: its mask is black.
##
## Each icon (with its mask) is an asset of its own
## (tools/asset_manifest.json, docs/design/assets.md), named by
## its file name (e.g. "amulet", "sword"). A run renders the icons named
## with --only (an icon's name or its res:// path; --icon=PATH is the same),
## every one with --all, or else only those missing or draft in the
## manifest; it refuses to overwrite an approved icon without --force
## (tools/asset_manifest.gd).
##
## Each icon is rendered in a Godot process of its own (this script, run
## again with "-- --render-icon=<icon path>"). In one process, an icon's
## pixels depend on what the run drew before it: the renderer's draw order
## for surfaces at the same depth follows the shader and material IDs
## handed out earlier, which shifts anti-aliased edges and z-fighting. A
## process per icon makes each icon depend only on its own model.
##
## It needs a real renderer, not --headless. From the repo root:
##
##     xvfb-run -a godot --path . -s tools/render_item_icons.gd -- --only amulet
##     godot --headless --import

const AssetManifest := preload("res://tools/asset_manifest.gd")
const StudioSky := preload("res://tools/studio_sky.gd")
const WorldDataScript := preload("res://scripts/world/world_data.gd")

## The size of an icon, in pixels; it is rendered at twice that and scaled
## down, for smooth edges.
const ICON_SIZE := 128
## How the model is turned before it is drawn; a long, thin model (lying
## along x, more than [constant LONG_RATIO] times longer than it is wide or
## tall) is turned further, to lie across the icon's diagonal.
const MODEL_YAW_DEG := 30.0
const LONG_MODEL_YAW_DEG := 58.0
const LONG_RATIO := 2.5
## Where the camera looks from (towards the model's centre).
const VIEW_DIRECTION := Vector3(0.35, 0.8, 1.0)
## Room round the model, as a fraction of the icon.
const MARGIN := 0.08
## The user argument that makes a run render one icon, in the process
## _render_all() starts for it.
const RENDER_ARG := "--render-icon="
## The same as --only PATH.
const ICON_ARG := "--icon="


func _init() -> void:
	# What it puts somewhere is there at once, and not a physics step later (#354).
	physics_interpolation = false
	var world: WorldDataScript = WorldDataScript.new()
	world.load_dir(WorldDataScript.DEFAULT_DIR)
	var jobs := {}
	for entry in world.base_types.values() + world.materials.values():
		jobs[entry.icon] = {"mesh": entry.mesh, "gear": entry.get("gear", "")}
	world.free()
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with(RENDER_ARG):
			var icon_path := arg.trim_prefix(RENDER_ARG)
			if not jobs.has(icon_path):
				push_error("no base type or material has the icon %s" % icon_path)
				quit(1)
				return
			_render.call_deferred(icon_path, jobs[icon_path])
			return
	var owned := icons(jobs.keys())
	if owned.is_empty():
		quit(1)
		return
	var manifest: RefCounted = AssetManifest.open()
	var build: Variant = manifest.select("render_item_icons.gd", owned, _targets_as_names(args, owned))
	if build == null:
		quit(1)
		return
	var icon_paths: Array = []
	for icon_name: String in build:
		icon_paths.append(owned[icon_name][0])
	_render_all(icon_paths, manifest)


## Each icon in [param icon_paths] (which may name one twice), by its
## name, to its files (the icon and its mask); empty, with an error, when
## two icons share a name.
static func icons(icon_paths: Array) -> Dictionary:
	var sorted := icon_paths.duplicate()
	sorted.sort()
	var out := {}
	for icon_path: String in sorted:
		var icon_name := icon_path.get_file().get_basename()
		if out.has(icon_name) and out[icon_name][0] != icon_path:
			push_error("two icons are named %s: %s and %s" % [icon_name, out[icon_name][0], icon_path])
			return {}
		out[icon_name] = [icon_path, WorldDataScript.icon_mask_path(icon_path)]
	return out


## [param args] with each icon named by its path (--only PATH, --icon=PATH)
## named by its name instead.
static func _targets_as_names(args: PackedStringArray, owned: Dictionary) -> PackedStringArray:
	var by_path := {}
	for icon_name: String in owned:
		by_path[owned[icon_name][0]] = icon_name
	var out := PackedStringArray()
	for arg in args:
		if arg.begins_with(ICON_ARG):
			arg = AssetManifest.ONLY_ARG + "=" + arg.trim_prefix(ICON_ARG)
		for prefix in ["", AssetManifest.ONLY_ARG + "="]:
			if arg.begins_with(prefix) and by_path.has(arg.trim_prefix(prefix)):
				arg = prefix + by_path[arg.trim_prefix(prefix)]
		out.append(arg)
	return out


## Renders each icon in [param icon_paths] in a process of its own, with the
## arguments this run was started with, and lists what it wrote in
## [param manifest].
func _render_all(icon_paths: Array, manifest: RefCounted) -> void:
	var failed := 0
	var written: Array = []
	for icon_path: String in icon_paths:
		var output := []
		var args := OS.get_cmdline_args() + PackedStringArray(["--", RENDER_ARG + icon_path])
		var code := OS.execute(OS.get_executable_path(), args, output, true)
		for line: String in output:
			for text in line.split("\n", false):
				if text.begins_with("wrote ") or code != 0:
					print(text)
		if code != 0:
			push_error("rendering %s failed (exit code %d)" % [icon_path, code])
			failed += 1
		else:
			written.append_array([icon_path, WorldDataScript.icon_mask_path(icon_path)])
	manifest.record(written, "res://tools/render_item_icons.gd")
	quit(1 if failed > 0 else 0)


## Renders one icon and its mask, then quits.
func _render(icon_path: String, job: Dictionary) -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(ICON_SIZE, ICON_SIZE) * 2
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_8X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)

	var environment := Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.85, 0.88, 0.95)
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	StudioSky.mirror_in(environment)
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	viewport.add_child(world_environment)
	var key := DirectionalLight3D.new()
	key.light_energy = 0.75
	key.light_color = Color(1.0, 0.96, 0.88)
	viewport.add_child(key)
	key.look_at_from_position(Vector3(-0.6, 1.0, 0.8), Vector3.ZERO)
	var fill := DirectionalLight3D.new()
	fill.light_energy = 0.25
	viewport.add_child(fill)
	fill.look_at_from_position(Vector3(1.0, 0.3, -0.4), Vector3.ZERO)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	viewport.add_child(camera)

	var gear: String = job.gear
	var piece := GearPiece.find(gear) if gear != "" else null
	var model: Node3D = _gear_model(piece) if piece != null else load(job.mesh).instantiate()
	var size := _model_box(model).size
	var long := size.x > LONG_RATIO * maxf(size.y, size.z)
	model.rotation.y = deg_to_rad(LONG_MODEL_YAW_DEG if long else MODEL_YAW_DEG)
	viewport.add_child(model)
	_frame(camera, model)
	if piece != null:
		_set_gear_pass(model, piece, false)
	else:
		_set_pass(model, false)
	var icon := await _grab(viewport)
	if piece != null:
		_set_gear_pass(model, piece, true)
	else:
		_set_pass(model, true)
	var mask := await _grab(viewport)
	model.free()
	var ok := _save(icon, icon_path)
	ok = _save(_mask_from(mask, piece != null), WorldDataScript.icon_mask_path(icon_path)) and ok
	quit(0 if ok else 1)


## [param piece]'s mesh in a holder; a weapon (long along +Y) laid along x.
func _gear_model(piece: GearPiece) -> Node3D:
	var holder := Node3D.new()
	var instance := MeshInstance3D.new()
	instance.name = "Piece"
	instance.mesh = piece.get_mesh()
	if piece.kind == "weapon":
		instance.rotation.z = -PI / 2.0
	holder.add_child(instance)
	return holder


## [param model]'s box in its own space. A gear piece's is that of its
## vertices: a soft piece's mesh box also holds every blend shape's reach.
func _model_box(model: Node3D) -> AABB:
	var instance := model.get_node_or_null("Piece") as MeshInstance3D
	if instance == null:
		return ItemVisuals.local_aabb(model)
	var vertices := PackedVector3Array()
	for surface in instance.mesh.get_surface_count():
		vertices.append_array(instance.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX])
	var box := AABB(instance.transform * vertices[0], Vector3.ZERO)
	for vertex in vertices:
		box = box.expand(instance.transform * vertex)
	return box


## Sets up a gear piece for the icon (its own material, tints white) or,
## with [param mask], for the mask (its tint mask, unshaded).
func _set_gear_pass(model: Node3D, piece: GearPiece, mask: bool) -> void:
	var instance: MeshInstance3D = model.get_node("Piece")
	if not mask:
		instance.material_override = null
		return
	var flat := StandardMaterial3D.new()
	flat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if piece.mask_path() != "":
		flat.albedo_texture = load(piece.mask_path())
	else:
		flat.albedo_color = Color.BLACK
	instance.material_override = flat


## Points [param camera] at [param model] so it fills the view.
func _frame(camera: Camera3D, model: Node3D) -> void:
	var box := model.transform * _model_box(model)
	var direction := VIEW_DIRECTION.normalized()
	camera.look_at_from_position(box.get_center() + direction * 10.0, box.get_center())
	var right := camera.global_basis.x
	var up := camera.global_basis.y
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for i in 8:
		var corner := box.get_endpoint(i) - box.get_center()
		var p := Vector2(corner.dot(right), corner.dot(up))
		low = low.min(p)
		high = high.max(p)
	var middle := (low + high) / 2.0
	camera.global_position += right * middle.x + up * middle.y
	camera.size = maxf(high.x - low.x, high.y - low.y) / (1.0 - 2.0 * MARGIN)


## Sets up [param model]'s surfaces for the icon (its own materials, the
## tinted ones made white) or, with [param mask], for the mask (unshaded
## white where the tint goes, black elsewhere).
func _set_pass(model: Node3D, mask: bool) -> void:
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	var has_tint := false
	for instance: MeshInstance3D in meshes:
		for i in instance.mesh.get_surface_count():
			var material := instance.mesh.surface_get_material(i)
			has_tint = has_tint or (material != null and material.resource_name == ItemVisuals.TINT_MATERIAL)
	for instance: MeshInstance3D in meshes:
		for i in instance.mesh.get_surface_count():
			var material := instance.mesh.surface_get_material(i)
			var tinted := not has_tint or (material != null and material.resource_name == ItemVisuals.TINT_MATERIAL)
			if not mask:
				instance.set_surface_override_material(i, null)
				continue
			var flat := StandardMaterial3D.new()
			flat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			flat.albedo_color = Color.WHITE if tinted else Color.BLACK
			instance.set_surface_override_material(i, flat)


func _grab(viewport: SubViewport) -> Image:
	for _i in 3:
		await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	image.resize(ICON_SIZE, ICON_SIZE, Image.INTERPOLATE_LANCZOS)
	return image


## The mask render as a greyscale image (white where the tint goes) or,
## with [param channels], as an RGB one (the gear's three channels).
func _mask_from(render: Image, channels := false) -> Image:
	var mask := Image.create(render.get_width(), render.get_height(), false,
			Image.FORMAT_RGB8 if channels else Image.FORMAT_L8)
	for y in render.get_height():
		for x in render.get_width():
			var c := render.get_pixel(x, y)
			if channels:
				mask.set_pixel(x, y, Color(c.r * c.a, c.g * c.a, c.b * c.a))
			else:
				mask.set_pixel(x, y, Color(c.r * c.a, c.r * c.a, c.r * c.a))
	return mask


func _save(image: Image, path: String) -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var err := image.save_png(path)
	if err != OK:
		push_error("could not write %s: %s" % [path, error_string(err)])
		return false
	print("wrote ", path)
	return true
