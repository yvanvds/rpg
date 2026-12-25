extends GutTest
## One level of detail is always drawn, whatever the camera did before (#309):
## a character's hair and beard (CharacterHair), a procedural tree placed by
## itself (ProceduralTree) and scattered trees (Scatter), all by LodLevels.
##
## A character's box also holds its hair in any pose: lying down does not cull it.
##
## The camera cuts from beside the model, and from far off, to distances on
## both sides of every hand-over. What is drawn is worked out from the nodes by
## Godot's own rule (_drawn), and, with a display (xvfb-run, not --headless),
## also counted in triangles as rendered.

const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
const OAK := "res://assets/trees/oak.scn"
## How far round a hand-over the cuts go, and in what steps, as a share of its
## distance.
const REACH := 0.15
const STEP := 0.01

var _viewport: SubViewport
var _camera: Camera3D


func before_each() -> void:
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(64, 64)
	_viewport.own_world_3d = true
	_viewport.mesh_lod_threshold = 0.0  # Without the import's own LODs, which thin a mesh out.
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child_autofree(_viewport)
	_camera = Camera3D.new()
	_camera.fov = 100.0
	_viewport.add_child(_camera)
	_camera.current = true


func _dressed() -> Node3D:
	var model: Node3D = BASE_BODY.instantiate()
	_viewport.add_child(model)
	assert_true(CharacterHair.wear(model, HairStyle.find("hair_receding_long")))
	assert_true(CharacterHair.wear(model, HairStyle.find("beard_braided")))
	return model


func _oak() -> Array[GeometryInstance3D]:
	var tree := (load(OAK) as PackedScene).instantiate()
	_viewport.add_child(tree)
	return _geometry(tree.find_children("*_LOD*", "MeshInstance3D", false, false))


func _scattered(limit := 0.0) -> Array[GeometryInstance3D]:
	var terrain := Terrain.new()
	terrain.size = Vector2(80, 80)
	terrain.playable_area = Rect2(-40, -40, 80, 80)
	terrain.features_root = ^""
	add_child_autofree(terrain)
	await wait_physics_frames(2)
	var scatter := Scatter.new()
	scatter.models = [load(OAK)]
	scatter.terrain = terrain
	scatter.area = Rect2(-3, -3, 6, 6)
	scatter.count = 1
	scatter.visibility_range = limit
	_viewport.add_child(scatter)
	return _geometry(scatter.find_children("*", "MultiMeshInstance3D", false, false))


func _geometry(nodes: Array) -> Array[GeometryInstance3D]:
	var out: Array[GeometryInstance3D] = []
	out.assign(nodes)
	return out


## How many of [param levels] are drawn with the camera at [param from], as
## [param shown] (node -> bool) keeps from cut to cut, by the rule of Godot's
## culling (RendererSceneCull::_visibility_range_check): each is measured from the
## centre of its box; without a fade, a level that is shown stays for its margin
## outside its range, and one that is hidden comes in only its margin inside it.
func _drawn(levels: Array[GeometryInstance3D], from: Vector3, shown: Dictionary) -> int:
	var count := 0
	for level in levels:
		var side := 1.0 if shown.get(level, false) else -1.0
		var begin := level.visibility_range_begin
		var end := level.visibility_range_end
		var distance := from.distance_to(_centre(level))
		shown[level] = not (begin > 0.0 and distance < begin - side * level.visibility_range_begin_margin) \
				and not (end > 0.0 and distance > end + side * level.visibility_range_end_margin)
		count += int(shown[level])
	return count


## Where [param level]'s distance is measured from.
func _centre(level: GeometryInstance3D) -> Vector3:
	var box := level.custom_aabb if level.custom_aabb != AABB() else level.get_aabb()
	return level.global_transform * box.get_center()


## The distances to cut to: round each of [param hand_overs].
func _cuts(hand_overs: Array) -> Array[float]:
	var out: Array[float] = []
	for hand_over: float in hand_overs:
		for i in range(-roundi(REACH / STEP), roundi(REACH / STEP) + 1):
			out.append(hand_over * (1.0 + (i + 0.1) * STEP))
	return out


## Cuts to every distance round [param hand_overs], from beside the model and
## from far off, and checks that one of [param levels] is drawn.
func _check(levels: Array[GeometryInstance3D], hand_overs: Array, what: String) -> void:
	assert_eq(levels.size(), 3, "%s has three levels" % what)
	var centre := _centre(levels[0])
	var bad := PackedStringArray()
	for from: float in [0.5, 1000.0]:
		for distance in _cuts(hand_overs):
			var shown := {}
			_drawn(levels, centre + Vector3.BACK * from, shown)
			var count := _drawn(levels, centre + Vector3.BACK * distance, shown)
			if count != 1:
				bad.append("%.2f m from %.1f m: %d" % [distance, from, count])
	assert_eq(bad, PackedStringArray(), "%s: one level drawn after every cut" % what)
	if DisplayServer.get_name() == "headless":
		return
	await _check_rendered(levels, hand_overs, what)


func _check_rendered(levels: Array[GeometryInstance3D], hand_overs: Array, what: String) -> void:
	# Only the levels are in view, so the triangles drawn name the level.
	var all := _viewport.find_children("*", "GeometryInstance3D", true, false)
	var hidden := all.filter(func(node: GeometryInstance3D) -> bool: return node.visible and node not in levels)
	for node: GeometryInstance3D in hidden:
		node.visible = false
	var triangles: Array[int] = []
	for level in levels:
		var mesh: Mesh = level.mesh if level is MeshInstance3D else level.multimesh.mesh
		var count := 0
		for surface in mesh.get_surface_count():
			count += mesh.surface_get_array_index_len(surface) / 3
		triangles.append(count)
	var centre := _centre(levels[0])
	var bad := PackedStringArray()
	for from: float in [0.5, 1000.0]:
		for distance in _cuts(hand_overs):
			await _render_at(centre, from)
			var drawn := await _render_at(centre, distance)
			if drawn not in triangles:
				bad.append("%.2f m from %.1f m: %d" % [distance, from, drawn])
	assert_eq(bad, PackedStringArray(), "%s: one of %s rendered after every cut" % [what, triangles])
	for node: GeometryInstance3D in hidden:
		node.visible = true


## The triangles drawn with the camera [param distance] from [param centre].
func _render_at(centre: Vector3, distance: float) -> int:
	_camera.far = 2000.0
	_camera.position = centre + Vector3(0.0, 0.0, distance)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return RenderingServer.viewport_get_render_info(_viewport.get_viewport_rid(),
			RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
			RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)


func test_hair_and_beard_are_drawn_after_a_cut_to_any_distance() -> void:
	var model := _dressed()
	for kind: String in ["hair", "beard"]:
		await _check(_geometry(CharacterHair.style_meshes(model, kind)), HairStyle.LOD_DISTANCES, "the " + kind)


func test_the_hairs_box_holds_it_in_a_lying_pose() -> void:
	var model := _dressed()
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var head := skeleton.find_bone("Head")
	assert_ne(head, -1)
	var at := skeleton.get_bone_global_rest(head).origin
	for kind: String in ["hair", "beard"]:
		for level in CharacterHair.style_meshes(model, kind):
			for turn: float in [-PI / 2.0, PI / 2.0]:
				for axis: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
					var lying := Transform3D(Basis(axis, turn), Vector3.ZERO)
					assert_true(level.custom_aabb.encloses(lying * level.get_aabb()),
							"the %s's %s, with the head from %s to %s" % [kind, level.name, at, lying * at])


func test_a_tree_placed_by_itself_is_drawn_after_a_cut_to_any_distance() -> void:
	await _check(_oak(), [50.0, 100.0], "the oak")


func test_a_scatters_own_range_still_ends_the_last_level() -> void:
	var levels := await _scattered(80.0)
	assert_eq(levels.size(), 2, "LOD2 starts past the 80 m range")
	var centre := _centre(levels[0])
	assert_eq(_drawn(levels, centre + Vector3.BACK * 79.0, {}), 1)
	assert_eq(_drawn(levels, centre + Vector3.BACK * 81.0, {}), 0, "nothing is drawn past the range")


func test_scattered_trees_are_drawn_after_a_cut_to_any_distance() -> void:
	await _check(await _scattered(), [50.0, 100.0], "the scattered oak")
