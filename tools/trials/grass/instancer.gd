extends SceneTree
## The trial of #283: grass drawn by Terrain3D's instancer, against our own
## (scripts/world/grass_field.gd). docs/design/world-building.md, "The grass", has the result.
## It needs the built world and a GPU:
##
##     XDG_DATA_HOME=DIR/xdg xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . \
##         -s tools/trials/grass/instancer.gd -- DIR
##
## It fills SIDE x SIDE metres of the grassland with the same tufts, PITCH apart, at the levels of
## detail at which ours change, and times no grass, ours and the instancer's by turns, at eye level
## and from 50 m up. The instancer's blades have a plain shader: they stand and have a colour. It
## can neither thin out farther away nor know the wind of a tuft, and at our own density it would
## need five times the memory.

const SIDE := 200.0
const PITCH := 0.16
const RUNS := 5
const TIMED := 150
const MEADOW := "ground_grassland"
const PLAIN := "shader_type spatial;
render_mode cull_disabled;
varying float up;
void vertex() {
	up = VERTEX.y;
	vec2 facing = vec2(cos(CUSTOM0.x), sin(CUSTOM0.x));
	VERTEX = vec3(VERTEX.x * 0.13, up * CUSTOM0.z * 0.22, VERTEX.z * 0.13);
	VERTEX.xz += facing * CUSTOM0.y * 0.1 * up * up + vec2(-facing.y, facing.x) * UV.x * 0.0065;
	NORMAL = vec3(0.0, 1.0, 0.0);
}
void fragment() {
	ALBEDO = vec3(0.1, 0.13, 0.03) * mix(0.5, 1.3, up);
}"


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var walk: Node3D = load("res://scenes/debug/world_walk.tscn").instantiate()
	walk.read_arguments = false
	# The same in every run.
	walk.wind_strength = Wind.FAIR
	walk.with_grass = true
	root.add_child(walk)
	root.size = Vector2i(1920, 1080)
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	(walk.get_node(^"Ui") as CanvasLayer).hide()
	walk.player.hud.hide()
	var terrain: Terrain3D = walk.terrain
	var field: GrassField = walk.grass
	walk.go_to(MEADOW)
	var camera := Camera3D.new()
	camera.far = 30000.0
	walk.add_child(camera)
	camera.make_current()
	field.set_camera(camera)
	terrain.set_camera(camera)
	var feet: Vector3 = walk.player.global_position

	# The instancer keeps every tuft's place, and draws them in tiles of 32 m.
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = PLAIN
	var scene := Node3D.new()
	for level in 3:
		var part := MeshInstance3D.new()
		part.name = "TuftLOD%d" % level
		part.mesh = GrassMeshes.tuft(level)
		part.mesh.surface_set_material(0, material)
		scene.add_child(part)
		part.owner = scene
	var packed := PackedScene.new()
	packed.pack(scene)
	scene.free()
	var asset := Terrain3DMeshAsset.new()
	asset.scene_file = packed
	asset.cast_shadows = RenderingServer.SHADOW_CASTING_SETTING_OFF
	var ends: Vector4 = GrassField.QUALITY.medium.ends
	asset.lod0_range = ends.x
	asset.lod1_range = ends.y
	asset.lod2_range = ends.w
	terrain.assets.set_mesh_asset(0, asset)
	var before := _memory()
	var start := Time.get_ticks_msec()
	var side := int(SIDE / PITCH)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var count := 0
	for from in range(0, side, 50):
		var places: Array[Transform3D] = []
		for z in range(from, mini(from + 50, side)):
			for x in side:
				var at := feet + Vector3((x + rng.randf()) * PITCH - SIDE / 2.0, 0, (z + rng.randf()) * PITCH - SIDE / 2.0)
				at.y = terrain.data.get_surface_height(at)
				places.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), at))
		count += places.size()
		terrain.instancer.add_transforms(0, places, PackedColorArray(), false)
	terrain.instancer.update_mmis(-1, Vector2i(1 << 30, 1 << 30), true)
	for frame in 30:
		await process_frame
	print("instancer: %.2f M tufts placed in %.1f s, %d MB of memory and %d MB of the GPU's" % [count / 1e6,
			(Time.get_ticks_msec() - start) / 1000.0, _memory().x - before.x, _memory().y - before.y])

	for view: Array in [["eye", Vector3(0.9, 1.75, 4.2), -9.0], ["above", Vector3(0, 50, 55), -36.0]]:
		camera.global_position = feet + view[1]
		camera.rotation_degrees = Vector3(view[2], 0, 0)
		camera.fov = 65.0
		field.snap()
		var times := {"none": [], "ours": [], "instancer": []}
		for run in RUNS:
			for how: String in times:
				field.visible = how == "ours"
				terrain.instancer_mode = 1 if how == "instancer" else 0
				for frame in 20:
					await process_frame
				times[how].append(_time())
				if run == 0:
					root.get_texture().get_image().save_png(out.path_join("%s_%s.png" % [how, view[0]]))
					if how == "ours":
						print("%s: ours draws %s tufts" % [view[0], field.count()])
		for how: String in times:
			times[how].sort()
			print("%s %s: gpu %.2f ms, the median of %s" % [view[0], how, times[how][RUNS / 2], times[how]])
	quit()


## Megabytes: (of the program, of the GPU).
func _memory() -> Vector2i:
	return Vector2i(OS.get_static_memory_usage() / 1000000, int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)) / 1000000)


func _time() -> float:
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	for frame in 60:
		RenderingServer.force_draw(false, 1.0 / 60.0)
	var gpu := 0.0
	for frame in TIMED:
		RenderingServer.force_draw(false, 1.0 / 60.0)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(viewport)
	return snappedf(gpu / TIMED, 0.01)
