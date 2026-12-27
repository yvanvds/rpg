extends SceneTree
## Renders what tools/generate_trees.gd made, for review by eye before a
## species is approved (docs/design/trees-and-foliage.md): each tree or
## bush at LOD0, in its own materials (the bark in the prop shader, the
## leaves in the foliage shader), next to the base body for scale and style,
## on a patch of ground under the game's environment with shadows.
##
## Two views side by side: from the front, lit from the side (the sun to
## the left, so the crown's lit and shadow sides show); and from the
## front right, the sun behind the tree (the back light through the
## leaves). With --lods, a second row shows LOD1 and LOD2 from the front.
##
## With --group it renders a group of the species instead, scattered as the
## world scatters trees (scripts/world/scatter.gd) under the game's own sun,
## seen from eye height: above, each with its own bark brightness (the
## species' bark_brightness); below, the same group without that variation.
## With --palette as well, the group above has the leaf colours of that forest
## (data/world/leaf_palettes.json), and the one below the species' own.
##
## It writes <out>/<id>_review.png (<out>/<id>_group.png with --group) and
## nothing else. It needs a real renderer, not --headless. From the repo root:
##
##     xvfb-run -a godot --path . -s tools/render_tree_review.gd -- [--out DIR] [--only ID]... [--lods | --group [--palette ID]]
##
## --out defaults to user://tree_review; --only (repeatable) names the
## species (tools/generate_trees.gd's ids) to render, all by default.

const GenerateTrees := preload("res://tools/generate_trees.gd")
const ENVIRONMENT := preload("res://scenes/env/world_environment.tscn")

const VIEW_SIZE := Vector2i(640, 640)
## Where the camera looks from (towards the scene's centre), and where the
## sun shines from (towards the tree), per view: side-lit from the front;
## back-lit from the front right.
const VIEWS: Array[Vector3] = [Vector3(0.0, 0.25, 1.0), Vector3(0.7, 0.25, 0.7)]
const SUNS: Array[Vector3] = [Vector3(1.0, -0.55, 0.15), Vector3(-0.3, -0.5, -1.0)]
## The base body stands this far to the tree's right, beyond its crown.
const BODY_GAP := 0.6
const GROUND_COLOR := Color(0.33, 0.4, 0.25)
## Room round the scene, as a share of the view.
const MARGIN := 0.15

const GROUP_VIEW_SIZE := Vector2i(1600, 640)
const GROUP_COUNT := 16
## With a palette, enough trees and room to see its drifts.
const DRIFTS_COUNT := 60
const DRIFTS_AREA := Rect2(-45.0, -62.0, 90.0, 62.0)
const DRIFTS_CAMERA := Vector3(0.0, 9.0, 24.0)
## Where the group stands (x, z), in metres, the camera in front of it.
const GROUP_AREA := Rect2(-15.0, -22.0, 30.0, 22.0)
const GROUP_CAMERA := Vector3(0.0, 2.2, 12.0)


func _init() -> void:
	# What it puts somewhere is there at once, and not a physics step later (#354).
	physics_interpolation = false
	var args := OS.get_cmdline_user_args()
	var out := "user://tree_review"
	var only: Array[String] = []
	var lods := false
	var group := false
	var palette := &""
	var i := 0
	while i < args.size():
		if args[i] == "--out" and i + 1 < args.size():
			i += 1
			out = args[i]
		elif args[i] == "--only" and i + 1 < args.size():
			i += 1
			only.append(args[i])
		elif args[i] == "--palette" and i + 1 < args.size():
			i += 1
			palette = args[i]
		elif args[i] == "--lods":
			lods = true
		elif args[i] == "--group":
			group = true
		else:
			push_error("render_tree_review.gd: unknown argument %s" % args[i])
			quit(2)
			return
		i += 1
	var owned := GenerateTrees.species()
	for id in only:
		if not owned.has(id):
			push_error("render_tree_review.gd: no species \"%s\" (expected one of %s)" % [id, ", ".join(owned.keys())])
			quit(2)
			return
	DirAccess.make_dir_recursive_absolute(out)
	_render_all.call_deferred(out, owned, only if not only.is_empty() else owned.keys(), lods, group, palette)


func _render_all(out: String, owned: Dictionary, ids: Array, lods: bool, group: bool, palette: StringName) -> void:
	var failed := 0
	for id: String in ids:
		var path: String = owned[id][0]
		if not ResourceLoader.exists(path):
			push_error("render_tree_review.gd: %s is not built (tools/generate_trees.gd)" % path)
			failed += 1
			continue
		var image := await _render_group(load(path), palette) if group else await _render(load(path), lods)
		var file := out.path_join(id + ("_group.png" if group else "_review.png"))
		image.save_png(file)
		print("render_tree_review.gd: wrote %s" % ProjectSettings.globalize_path(file))
	quit(1 if failed else 0)


func _render(scene: PackedScene, lods: bool) -> Image:
	var viewport := SubViewport.new()
	viewport.size = VIEW_SIZE
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var environment := ENVIRONMENT.instantiate()
	viewport.add_child(environment)
	var sun := environment.get_node("Sun") as DirectionalLight3D

	var tree := scene.instantiate() as Node3D
	viewport.add_child(tree)
	var meshes := tree.find_children("*_LOD*", "MeshInstance3D", false, false)
	var box := AABB()
	for node: MeshInstance3D in tree.find_children("*_LOD0", "MeshInstance3D", false, false):
		box = node.mesh.get_aabb() if box.size == Vector3.ZERO else box.merge(node.mesh.get_aabb())
	# Every LOD in view at any distance; one shown at a time.
	for node: MeshInstance3D in meshes:
		node.visibility_range_begin = 0.0
		node.visibility_range_end = 0.0

	var body := (load(CharacterAnimations.BASE_BODY_SCENE) as PackedScene).instantiate() as Node3D
	body.position = Vector3(box.end.x + BODY_GAP, 0.0, 0.0)
	viewport.add_child(body)
	var player := body.get_node_or_null("AnimationPlayer") as AnimationPlayer
	var idle: StringName = CharacterAnimations.BASE_BODY_CLIPS[&"idle"]
	if player != null and player.has_animation(idle):
		player.play(idle)
	var scene_box := box.merge(AABB(body.position - Vector3(0.3, 0.0, 0.3), Vector3(0.6, 1.8, 0.6)))

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * scene_box.size.length() * 12.0
	var ground_material := StandardMaterial3D.new()
	ground_material.albedo_color = GROUND_COLOR
	ground_material.roughness = 1.0
	plane.material = ground_material
	ground.mesh = plane
	viewport.add_child(ground)

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = maxf(scene_box.size.y, scene_box.size.x) * (1.0 + MARGIN)
	camera.far = scene_box.size.length() * 4.0
	viewport.add_child(camera)
	camera.current = true

	var rows := 2 if lods else 1
	var sheet := Image.create(VIEW_SIZE.x * VIEWS.size(), VIEW_SIZE.y * rows, false, Image.FORMAT_RGBA8)
	for v in VIEWS.size():
		_show_lod(meshes, 0)
		await _render_view(viewport, camera, sun, scene_box, v, sheet, Vector2i(v, 0))
	if lods:
		for lod in [1, 2]:
			_show_lod(meshes, lod)
			await _render_view(viewport, camera, sun, scene_box, 0, sheet, Vector2i(lod - 1, 1))
	viewport.queue_free()
	return sheet


## The group of [param scene]'s species, with its bark variation above the same
## group without, or with the leaves of [param palette] above the same without.
func _render_group(scene: PackedScene, palette: StringName) -> Image:
	var drifts := not palette.is_empty()
	var plain_tree := scene.instantiate()
	if plain_tree is ProceduralTree and not drifts:
		plain_tree.bark_brightness = Vector2.ONE
	var plain := PackedScene.new()
	plain.pack(plain_tree)
	plain_tree.free()

	var sheet := Image.create(GROUP_VIEW_SIZE.x, GROUP_VIEW_SIZE.y * 2, false, Image.FORMAT_RGBA8)
	for row in 2:
		var viewport := SubViewport.new()
		viewport.size = GROUP_VIEW_SIZE
		viewport.own_world_3d = true
		viewport.msaa_3d = Viewport.MSAA_4X
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(viewport)
		viewport.add_child(ENVIRONMENT.instantiate())
		var terrain := Terrain.new()
		terrain.size = Vector2(200, 200)
		terrain.playable_area = Rect2(-90, -90, 180, 180)
		terrain.features_root = ^""
		viewport.add_child(terrain)
		var scatter := Scatter.new()
		scatter.models = [scene if row == 0 else plain]
		scatter.terrain = terrain
		scatter.area = DRIFTS_AREA if drifts else GROUP_AREA
		scatter.count = DRIFTS_COUNT if drifts else GROUP_COUNT
		scatter.leaf_palette = palette if row == 0 else &""
		scatter.min_distance = 4.5
		viewport.add_child(scatter)
		var camera := Camera3D.new()
		camera.fov = 36.0
		viewport.add_child(camera)
		var from := DRIFTS_CAMERA if drifts else GROUP_CAMERA
		camera.position = from + Vector3.UP * terrain.get_height(from.x, from.z)
		camera.look_at(camera.position + Vector3(0.0, -0.05 if drifts else 0.03, -1.0))
		camera.current = true
		for frame in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		if row == 0:
			var values := Array(scatter.bark_brightness)
			print("render_tree_review.gd: %d trees, bark brightness %.2f to %.2f" % [
				values.size(), values.min(), values.max()])
		var image := viewport.get_texture().get_image()
		image.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(image, Rect2i(Vector2i.ZERO, GROUP_VIEW_SIZE), Vector2i(0, row * GROUP_VIEW_SIZE.y))
		viewport.free()
	return sheet


func _show_lod(meshes: Array, lod: int) -> void:
	for node: MeshInstance3D in meshes:
		node.visible = String(node.name).ends_with("_LOD%d" % lod)


func _render_view(viewport: SubViewport, camera: Camera3D, sun: DirectionalLight3D, box: AABB, view: int,
		sheet: Image, cell: Vector2i) -> void:
	var direction := VIEWS[view].normalized()
	# Close: the environment's fog thickens with the camera's distance.
	camera.position = box.get_center() + direction * box.size.length() * 1.5
	camera.look_at(box.get_center())
	sun.basis = Basis.looking_at(SUNS[view])
	for frame in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	sheet.blit_rect(image, Rect2i(Vector2i.ZERO, VIEW_SIZE), cell * VIEW_SIZE)
