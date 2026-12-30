extends SceneTree
## Renders the NPC portraits for the conversation panel (NpcPortrait,
## docs/design/conversation.md): each NPC in data/npcs/ as a
## head-and-shoulders bust of its own 3D model (built by NpcBody, as Npc
## builds it: the base body shaped to its sheet's "body" and wearing its
## gear, or its KayKit "model", unarmed), written to
## assets/mossbrook_portraits/<npc_id>.png,
## and the silhouette an NPC without a portrait gets
## (assets/mossbrook_portraits/silhouette.png). What talks and is nobody
## (data/voices/, the burning bush) is drawn whole, from the scene of its id in
## assets/wonders/.
##
## Each model stands in its idle pose in an offscreen viewport, turned a
## little, under a warm key light, a cool fill and a rim light, seen from
## just above eye level. It is drawn on the porthole's dark ground (a
## radial gradient from iron-700 to surface-well, lit from above), so the
## bust reads the same inside the porthole and on its own.
##
## Each portrait is an asset of its own (tools/asset_manifest.json,
## docs/design/assets.md), named by the NPC's id, or
## "silhouette". A run renders the portraits named with --only, every one
## with --all, or else only those missing or draft in the manifest; it
## refuses to overwrite an approved portrait without --force
## (tools/asset_manifest.gd). The portraits a run renders share one
## viewport, so a portrait may depend on those drawn before it in the same
## run; one rendered alone depends only on its own NPC, and the others are
## not touched.
##
## It needs a real renderer, not --headless. From the repo root:
##
##     xvfb-run -a godot --path . -s tools/render_npc_portraits.gd -- --only marta
##     godot --headless --import

const WorldDataScript := preload("res://scripts/world/world_data.gd")
const AssetManifest := preload("res://tools/asset_manifest.gd")
const StudioSky := preload("res://tools/studio_sky.gd")
## The silhouette's name, as a target.
const SILHOUETTE_ID := "silhouette"

## Rendered at twice the portrait size and scaled down, for smooth edges.
const SUPERSAMPLE := 2
## How the model is turned before it is drawn.
const MODEL_YAW_DEG := 18.0
## Where the idle clip is stopped, in seconds.
const POSE_SEC := 0.4
## The bust: from this far under the head bone to the top of the model. The
## base body's head is smaller for its body than a KayKit model's, so its
## bust is cut higher, to show the face as large.
const BUST_BELOW_HEAD := 0.42
const BASE_BODY_BUST_BELOW_HEAD := 0.26
## Room above the head and below the shoulders, as a fraction of the bust.
const MARGIN := 0.1
## The camera: its field of view, and where it looks from (towards the
## bust's centre).
const FOV_DEG := 24.0
const VIEW_DIRECTION := Vector3(0.0, 0.12, 1.0)
## The ground: lit at 50 % 30 %, iron-700 out to surface-well at the edge.
const GROUND_CENTER := Vector2(0.5, 0.3)
## What a voice looks like, and the box of it that is shown, on the ground that
## it stands on: its light would not show on a transparent one.
const VOICE_SCENE := "res://assets/wonders/%s.scn"
const VOICE_BOX := AABB(Vector3(-1.3, -0.4, -0.5), Vector3(2.6, 2.5, 1.0))
const VOICE_SEC := 1.5
## The model the silhouette is cut from.
const SILHOUETTE_MODEL := "Knight"

var _world: WorldDataScript


func _init() -> void:
	# What it puts somewhere is there at once, and not a physics step later (#354).
	physics_interpolation = false
	_world = WorldDataScript.new()
	_world.load_dir(WorldDataScript.DEFAULT_DIR)
	var owned := {}
	for npc_id: String in _world.npc_ids():
		owned[npc_id] = [NpcPortrait.path_for(npc_id)]
	for id: String in _world.voices:
		owned[id] = [NpcPortrait.path_for(id)]
	owned[SILHOUETTE_ID] = [NpcPortrait.SILHOUETTE]
	var manifest: RefCounted = AssetManifest.open()
	var build: Variant = manifest.select("render_npc_portraits.gd", owned, OS.get_cmdline_user_args())
	if build == null:
		_world.free()
		quit(1)
		return
	_render_all.call_deferred(build, manifest)


## Renders the portraits of [param ids] (NPC ids, or the silhouette's), one
## after another, and lists what it wrote in [param manifest].
func _render_all(ids: Array, manifest: RefCounted) -> void:
	var size := NpcPortrait.SIZE * SUPERSAMPLE
	var viewport := SubViewport.new()
	viewport.size = Vector2i(size, size)
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_8X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)

	var environment := Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.78, 0.8, 0.9)
	environment.ambient_light_energy = 0.45
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	StudioSky.mirror_in(environment)
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	viewport.add_child(world_environment)
	var key := DirectionalLight3D.new()
	key.light_energy = 0.9
	key.light_color = Color(1.0, 0.92, 0.8)
	viewport.add_child(key)
	key.look_at_from_position(Vector3(-0.8, 1.0, 1.0), Vector3.ZERO)
	var fill := DirectionalLight3D.new()
	fill.light_energy = 0.25
	fill.light_color = Color(0.8, 0.86, 1.0)
	viewport.add_child(fill)
	fill.look_at_from_position(Vector3(1.0, 0.2, 0.6), Vector3.ZERO)
	var rim := DirectionalLight3D.new()
	rim.light_energy = 0.7
	rim.light_color = Color(1.0, 0.85, 0.6)
	viewport.add_child(rim)
	rim.look_at_from_position(Vector3(0.6, 0.8, -1.0), Vector3.ZERO)
	var camera := Camera3D.new()
	camera.fov = FOV_DEG
	viewport.add_child(camera)

	var ground := _ground(size)
	var written: Array = []
	var ok := true
	for id: String in ids:
		var silhouette := id == SILHOUETTE_ID
		if _world.voices.has(id):
			var shown := await _render_voice(viewport, camera, environment, id, ground)
			if _save(shown, NpcPortrait.path_for(id)):
				written.append(NpcPortrait.path_for(id))
			else:
				ok = false
			continue
		var sheet: Dictionary = {"model": SILHOUETTE_MODEL} if silhouette else _world.npcs[id]
		var path := NpcPortrait.SILHOUETTE if silhouette else NpcPortrait.path_for(id)
		var image := await _render(viewport, camera, sheet, silhouette)
		if _save(_over(ground, image), path):
			written.append(path)
		else:
			ok = false
	manifest.record(written, "res://tools/render_npc_portraits.gd")
	_world.free()
	quit(0 if ok else 1)


## The bust of the NPC of [param sheet], on a transparent ground; with
## [param silhouette], flat iron instead of its own materials.
func _render(viewport: SubViewport, camera: Camera3D, sheet: Dictionary, silhouette: bool) -> Image:
	var model := NpcBody.build(sheet, NpcBody.equipment(sheet, _world), viewport)
	model.rotation.y = deg_to_rad(MODEL_YAW_DEG)
	var player := CharacterAnimations.find_player(model)
	if player != null and CharacterAnimations.play(player, &"idle"):
		player.seek(POSE_SEC, true)
		player.pause()
	if silhouette:
		var flat := StandardMaterial3D.new()
		flat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		flat.albedo_color = UiTokens.IRON_500
		for instance: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			instance.material_override = flat
	await RenderingServer.frame_post_draw
	_frame(camera, model)
	var image := await _grab(viewport)
	model.free()
	return image


## The voice [param id] before [param ground], at the portrait size.
func _render_voice(viewport: SubViewport, camera: Camera3D, environment: Environment, id: String, ground: Image) -> Image:
	var thing: Node3D = (load(VOICE_SCENE % id) as PackedScene).instantiate()
	viewport.add_child(thing)
	var sky := CanvasLayer.new()
	sky.layer = -100
	var picture := TextureRect.new()
	picture.texture = ImageTexture.create_from_image(ground)
	sky.add_child(picture)
	viewport.add_child(sky)
	viewport.transparent_bg = false
	environment.background_mode = Environment.BG_CANVAS
	environment.background_canvas_max_layer = -100
	var distance := VOICE_BOX.size.y / 2.0 / tan(deg_to_rad(FOV_DEG) / 2.0) + VOICE_BOX.size.z
	camera.look_at_from_position(VOICE_BOX.get_center() + VIEW_DIRECTION.normalized() * distance, VOICE_BOX.get_center())
	await create_timer(VOICE_SEC).timeout
	var image := await _grab(viewport)
	image.convert(Image.FORMAT_RGB8)
	image.resize(NpcPortrait.SIZE, NpcPortrait.SIZE, Image.INTERPOLATE_LANCZOS)
	thing.free()
	sky.free()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	viewport.transparent_bg = true
	return image


## Points [param camera] at [param model]'s head and shoulders.
func _frame(camera: Camera3D, model: Node3D) -> void:
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	# The KayKit rig's head bone is "head", the base body's "Head".
	var bone := skeleton.find_bone("head")
	if bone < 0:
		bone = skeleton.find_bone(CharacterGear.HEAD_BONE)
	var head := skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin
	# A skinned mesh's bounds are its rest's, which the pose does not move:
	# they move with the head, as far as the pose lifts or drops it.
	var lift := head.y - (skeleton.global_transform * skeleton.get_bone_global_rest(bone).origin).y
	var top := head.y
	if NpcBody.is_base_body(model):
		top = NpcBody.top(model) + lift
	else:
		for instance: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			if instance.is_visible_in_tree():
				var skinned := not instance.skeleton.is_empty()
				top = maxf(top, (instance.global_transform * instance.get_aabb()).end.y + (lift if skinned else 0.0))
	var bottom := head.y - (BASE_BODY_BUST_BELOW_HEAD * CharacterAppearance.size_of(model) if NpcBody.is_base_body(model) else BUST_BELOW_HEAD)
	var height := (top - bottom) * (1.0 + 2.0 * MARGIN)
	var centre := Vector3(head.x, (top + bottom) / 2.0, head.z)
	var distance := height / 2.0 / tan(deg_to_rad(FOV_DEG) / 2.0)
	camera.look_at_from_position(centre + VIEW_DIRECTION.normalized() * distance, centre)


func _grab(viewport: SubViewport) -> Image:
	for _i in 3:
		await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image()


## The porthole's dark ground, [param size] pixels square.
func _ground(size: int) -> Image:
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var centre := GROUND_CENTER * size
	# radial-gradient(circle at …) reaches the farthest corner.
	var reach := maxf(centre.length(), (Vector2(size, size) - centre).length())
	reach = maxf(reach, maxf(Vector2(size - centre.x, centre.y).length(), Vector2(centre.x, size - centre.y).length()))
	for y in size:
		for x in size:
			var t := clampf((Vector2(x, y) - centre).length() / reach, 0.0, 1.0)
			image.set_pixel(x, y, UiTokens.IRON_700.lerp(UiTokens.SURFACE_WELL, t))
	return image


## [param render] over [param ground], scaled down to the portrait size.
func _over(ground: Image, render: Image) -> Image:
	var image: Image = ground.duplicate()
	render.convert(Image.FORMAT_RGBA8)
	image.blend_rect(render, Rect2i(Vector2i.ZERO, render.get_size()), Vector2i.ZERO)
	image.convert(Image.FORMAT_RGB8)
	image.resize(NpcPortrait.SIZE, NpcPortrait.SIZE, Image.INTERPOLATE_LANCZOS)
	return image


func _save(image: Image, path: String) -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var err := image.save_png(path)
	if err != OK:
		push_error("could not write %s: %s" % [path, error_string(err)])
		return false
	print("wrote ", path)
	return true
