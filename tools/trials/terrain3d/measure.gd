extends SceneTree
## Loads a world of import_world.gd and measures it (#247): the time to load
## it, memory, and a frame at 1920 x 1080 from each of the views, with a
## picture of each. It needs a real renderer:
##
##     xvfb-run -a -s "-screen 0 1920x1080x24" godot -s measure.gd -- <world> <spacing> <pictures>

const T := preload("trial.gd")
const SETTLE := 60
const TIMED := 300
## Where the camera stands (x, z), how high above the ground, and where it
## looks: degrees from north over east, and up.
const VIEWS := {
	"peak": [Vector2(4536, 1272), 3.0, 278.0, -9.0],
	"valley": [Vector2(-790, -1500), 1.7, 5.0, 4.0],
	"coast": [Vector2(-2560, 4215), 2.5, 125.0, -3.0],
	"edge_of_the_data": [Vector2(6900, -400), 120.0, 90.0, -8.0],
	"corner": [Vector2(5200, 5200), 900.0, 135.0, -20.0],
	# The levelled plot of import_world.gd, painted with sand, and its hole.
	"hole": [Vector2(-995, -385), 14.0, 0.0, -45.0],
}

var _terrain: Terrain3D
var _camera := Camera3D.new()


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	T.light(root)
	_camera.far = 60000.0
	_camera.near = 0.1
	root.add_child(_camera)
	_camera.current = true
	for frame in 30:
		await process_frame
	var result := {"gpu": RenderingServer.get_video_adapter_name(), "screen": str(root.size)}
	var ram := T.ram_mb()
	var vram := T.vram_mb()
	var start := Time.get_ticks_usec()
	_terrain = T.open_world(root, args[0], float(args[1]))
	result["load_s"] = (Time.get_ticks_usec() - start) / 1e6
	_terrain.set_camera(_camera)
	_place("peak")
	start = Time.get_ticks_usec()
	await process_frame
	await process_frame
	result["first_frames_s"] = (Time.get_ticks_usec() - start) / 1e6
	for frame in 10:
		await process_frame
	result["regions"] = _terrain.data.get_region_count()
	result["ram_mb"] = T.ram_mb().x - ram.x
	result["ram_peak_mb"] = T.ram_mb().y - ram.x
	result["vram_mb"] = T.vram_mb() - vram
	result["vram_process_mb"] = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0
	result["empty_scene"] = {}
	for view: String in VIEWS:
		_place(view)
		result[view] = {"ground": _terrain.data.get_surface_height(_flat(VIEWS[view][0]))}
		_terrain.ocean_enabled = false
		result[view]["terrain"] = await _time()
		_terrain.ocean_enabled = true
		result[view]["with_ocean"] = await _time()
		root.get_texture().get_image().save_png(args[2].path_join(view + ".png"))
		_terrain.visible = false
		_terrain.ocean_enabled = false
		result["empty_scene"][view] = await _time()
		_terrain.visible = true
	T.report("measure", result)
	quit()


func _flat(at: Vector2) -> Vector3:
	return Vector3(at.x, 0, at.y)


func _place(view: String) -> void:
	var where: Array = VIEWS[view]
	var at := _flat(where[0])
	var ground: float = _terrain.data.get_surface_height(at)
	at.y = maxf(ground if is_finite(ground) else 0.0, 0.0) + where[1]
	_camera.position = at
	_camera.rotation_degrees = Vector3(where[3], -where[2], 0)


## The mean milliseconds of a frame, drawn but not shown (Xvfb is slow at
## that): on the GPU, and in all; with the number of draw calls and triangles.
func _time() -> Dictionary:
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	# The terrain moves its mesh to the camera, and its collision.
	for frame in 4:
		await physics_frame
		await process_frame
	for frame in SETTLE:
		RenderingServer.force_draw(false, 1.0 / 60.0)
	var gpu := 0.0
	var start := Time.get_ticks_usec()
	for frame in TIMED:
		RenderingServer.force_draw(false, 1.0 / 60.0)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(viewport)
	var frame_ms := (Time.get_ticks_usec() - start) / 1000.0 / TIMED
	return {
		"gpu_ms": snappedf(gpu / TIMED, 0.01), "frame_ms": snappedf(frame_ms, 0.01),
		"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"triangles": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
	}
