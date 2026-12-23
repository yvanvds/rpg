extends SceneTree
## The same ground near the origin and 7168 m from it on both axes, at the
## edge of the world (#247): a walk over it, and pictures of it, compared.
##
##     xvfb-run ... godot -s edge.gd -- <world> <spacing> <pictures>
##
## The regions round Mossbrook are put down twice. The walker starts at
## (832, 832) and at (8000, 8000).

const T := preload("trial.gd")
const NEAR := Vector3(832, 0, 832)
const FAR := Vector3(8000, 0, 8000)
const SECONDS := 20
const SHOTS := 40

var _terrain: Terrain3D
var _camera := Camera3D.new()
var _walker := CharacterBody3D.new()


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	T.light(root)
	_terrain = T.new_terrain(float(args[1]))
	_terrain.assets = load(args[0].path_join("assets.res"))
	# So that the textures lie on the ground in the same way in both places.
	for asset: Terrain3DTextureAsset in _terrain.assets.texture_list:
		asset.uv_scale = 0.1875
		asset.detiling_rotation = 0.0
	root.add_child(_terrain)
	var first := true
	for x in 3:
		for z in 3:
			for corner: Vector2i in [Vector2i(-1, -1), Vector2i(13, 13)]:
				var file: String = args[0].path_join(Terrain3DUtil.location_to_filename(Vector2i(x - 3, z - 2)))
				var region: Terrain3DRegion = ResourceLoader.load(file, "", ResourceLoader.CACHE_MODE_IGNORE)
				if first:
					_terrain.change_region_size(region.region_size)
					first = false
				region.location = corner + Vector2i(x, z)
				_terrain.data.add_region(region, false)
	_terrain.data.update_maps(Terrain3DRegion.TYPE_MAX, true, false)

	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.shape.radius = 0.4
	shape.shape.height = 1.8
	var body := MeshInstance3D.new()
	body.mesh = CapsuleMesh.new()
	body.mesh.radius = 0.4
	body.mesh.height = 1.8
	shape.position.y = 0.9
	body.position.y = 0.9
	_walker.add_child(shape)
	_walker.add_child(body)
	root.add_child(_walker)
	root.add_child(_camera)
	_camera.far = 20000.0
	_camera.current = true
	_terrain.set_camera(_camera)

	var near := await _walk(NEAR)
	var far := await _walk(FAR)
	var walk := {"seconds": SECONDS, "metres": 0.0, "sideways_mm": 0.0, "height_mm": 0.0,
			"off_the_floor_near": near.airborne, "off_the_floor_far": far.airborne,
			"off_the_ground_near_mm": near.gap * 1000.0, "off_the_ground_far_mm": far.gap * 1000.0}
	for i in near.track.size():
		var apart: Vector3 = (near.track[i] - near.track[0]) - (far.track[i] - far.track[0])
		walk.sideways_mm = maxf(walk.sideways_mm, Vector2(apart.x, apart.z).length() * 1000.0)
		walk.height_mm = maxf(walk.height_mm, absf(apart.y) * 1000.0)
	# What an eye would see as jitter: how much one tick's step differs from
	# the one before it.
	for run: Array in [["near", near.track], ["far", far.track]]:
		var mean := 0.0
		var most := 0.0
		for i in range(2, run[1].size()):
			var jerk: float = (run[1][i] - 2.0 * run[1][i - 1] + run[1][i - 2]).length() * 1000.0
			if absi(i - SECONDS * 30) <= 2:
				continue  # The sprint starts here.
			mean += jerk / run[1].size()
			most = maxf(most, jerk)
		walk["uneven_steps_%s_mm" % run[0]] = {"mean": mean, "most": most}
	walk.metres = (near.track[-1] - near.track[0]).length()
	T.report("walk_at_the_edge", walk)

	var shots := await _shoot(NEAR, args[2].path_join("edge_near.png"))
	var there := await _shoot(FAR, args[2].path_join("edge_far.png"))
	var control := await _shoot(NEAR, "")
	T.report("pictures_at_the_edge", {"far_and_near": _compare(shots, there), "near_twice": _compare(shots, control)})
	quit()


func _on_ground(at: Vector3) -> Vector3:
	return Vector3(at.x, _terrain.data.get_surface_height(at), at.z)


func _follow() -> void:
	_camera.position = _walker.position + Vector3(0.6, 2.0, 3.6)
	_camera.rotation_degrees = Vector3(-8, 0, 0)


## Walks in a slow curve, at a walk and then at a sprint, as the player's body.
func _walk(from: Vector3) -> Dictionary:
	_walker.position = _on_ground(from) + Vector3.UP * 0.05
	_walker.velocity = Vector3.ZERO
	_follow()
	for tick in 30:
		await physics_frame
		_walker.velocity.y -= 9.8 / 60.0
		_walker.move_and_slide()
	var found := {"track": PackedVector3Array(), "airborne": 0, "gap": 0.0}
	for tick in SECONDS * 60:
		await physics_frame
		var speed := 1.6 if tick < SECONDS * 30 else 6.5
		var heading := tick / 240.0
		_walker.velocity.x = sin(heading) * speed
		_walker.velocity.z = -cos(heading) * speed
		_walker.velocity.y -= 9.8 / 60.0
		_walker.move_and_slide()
		_follow()
		found.track.append(_walker.position)
		found.airborne += 0 if _walker.is_on_floor() else 1
		found.gap = maxf(found.gap, absf(_walker.position.y - _on_ground(_walker.position).y))
	return found


## Pictures from a camera that creeps 1 mm sideways a frame: a mesh that
## jitters would show as a difference between the two places.
func _shoot(from: Vector3, save_as: String) -> Array[Image]:
	_walker.position = _on_ground(from)
	_follow()
	for frame in 20:
		await physics_frame
		await process_frame
	var start := _camera.position
	var shots: Array[Image] = []
	for i in SHOTS:
		_camera.position = start + Vector3(i * 0.001, 0, 0)
		await process_frame
		await RenderingServer.frame_post_draw
		shots.append(root.get_texture().get_image())
	if save_as:
		shots[0].save_png(save_as)
	return shots


## How far two series of pictures are apart, in steps of 1/255.
func _compare(a: Array[Image], b: Array[Image]) -> Dictionary:
	var mean := 0.0
	var worst := 0.0
	for i in a.size():
		var metrics: Dictionary = a[i].compute_image_metrics(b[i], false)
		mean += metrics.mean / a.size()
		worst = maxf(worst, metrics.max)
	return {"mean": mean, "worst": worst}
