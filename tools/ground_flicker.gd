extends RefCounted
## How much the ground flickers when the camera walks over it (#311;
## docs/design/world-building.md, "How a ground is mixed"): for
## tools/render_grounds.gd, and for tests/assets/test_world_walk.gd on a small ground.
##
## Each frame of a short walk is compared with one of the same moment with four times the
## pixels. What differs by the same all the time is only less sharp; what differs by more
## in one frame and less in the next is counted.

const STEPS := 16
## How far the camera moves from frame to frame, in metres: 2.4 m/s at 60 frames a second.
const STEP := 0.04
## How much a pixel's difference has to go up and down (the standard deviation, of 255) to count
## as clear.
const CLEAR := 8.0
const WIDTH_OF_A_PIXEL := ["dFdxCoarse(v_vertex)", "dFdyCoarse(v_vertex)"]


## Percentages of the pixels below [param top] (0 to 1 down the picture) that clearly go up and
## down. [code]x[/code] is against frames with four times the pixels, as in #282: that also counts
## where the ground gets more detail as one comes nearer. [code]y[/code] is against frames in
## which the ground has the same detail: only what really flickers. The walk goes along
## [param forward]; its frames are saved in [param folder], if there is one. With [param grass] the
## wind blows in it, the same in each walk.
static func measure(viewport: Viewport, terrain: Terrain3D, camera: Camera3D, forward: Vector3, top := 0.35, folder := "",
		grass: GrassField = null) -> Vector2:
	var shader: Shader = terrain.material.shader_override
	var same := Shader.new()
	same.code = shader.code
	for width: String in WIDTH_OF_A_PIXEL:
		if shader.code.count(width) != 1:
			push_error("ground_flicker.gd: the shader does not have %s once" % width)
			return Vector2(NAN, NAN)
		same.code = same.code.replace(width, "2.0 * " + width)
	var start := camera.global_position
	var played := await _walk(viewport, camera, forward, folder, grass)
	viewport.scaling_3d_scale = 2.0
	var finer := await _walk(viewport, camera, forward, "", grass)
	terrain.material.shader_override = same
	if grass != null:
		grass.set_finer(2.0)
	var finer_same := await _walk(viewport, camera, forward, "", grass)
	if grass != null:
		grass.set_finer(1.0)
		grass.wind_blows = true
	terrain.material.shader_override = shader
	viewport.scaling_3d_scale = 1.0
	camera.global_position = start
	var size: Vector2i = viewport.get_texture().get_size()
	return Vector2(_clear(played, finer, size, top), _clear(played, finer_same, size, top))


## The brightness of each pixel in each frame.
static func _walk(viewport: Viewport, camera: Camera3D, forward: Vector3, folder := "", grass: GrassField = null) -> Array[PackedByteArray]:
	var tree := viewport.get_tree()
	var start := camera.global_position
	for frame in 12:
		await tree.process_frame
	var frames: Array[PackedByteArray] = []
	for i in STEPS:
		camera.global_position = start + forward * STEP * i
		if grass != null:
			grass.wind_blows = false
			grass.wind_time = 100.0 + i / 60.0
		for frame in 2:
			await tree.process_frame
		RenderingServer.force_draw(false, 0.0001)
		var image := viewport.get_texture().get_image()
		if not folder.is_empty():
			DirAccess.make_dir_recursive_absolute(folder)
			image.save_png(folder.path_join("%02d.png" % i))
		image.convert(Image.FORMAT_L8)
		frames.append(image.get_data())
	camera.global_position = start
	return frames


## Of every second pixel of every second row, or it takes a minute.
static func _clear(played: Array[PackedByteArray], finer: Array[PackedByteArray], size: Vector2i, top: float) -> float:
	var clear := 0
	var count := 0
	for y in range(int(size.y * top), size.y, 2):
		for at in range(y * size.x, (y + 1) * size.x, 2):
			var sum := 0
			var squares := 0
			for i in STEPS:
				var difference := played[i][at] - finer[i][at]
				sum += difference
				squares += difference * difference
			if squares * STEPS - sum * sum > CLEAR * CLEAR * STEPS * STEPS:
				clear += 1
			count += 1
	return 100.0 * clear / count
