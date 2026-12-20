extends CleanupTest
## The real cleanup of props whose shape it mends (skipped without Blender):
## the sample's leaning box, squared up as a container but left leaning as a
## prop (#102), and never left further off than it was (#129); its bin, whose
## floor, thinner than a voxel, its shell keeps whole (#111); and its oval
## barrel, rounded up as a vessel but left oval as a prop (#126).

## How far LOD0's tolerance (0.5% of its size) lets a wall of the leaning
## box tilt from the squared shape's, in degrees (see its test).
const LOD0_TILT_DEG := 0.9


func test_a_leaning_box_is_squared_up_as_a_container_and_left_as_it_is_as_a_prop() -> void:
	if not _has_blender():
		pending("Blender is not installed (it is a build-time tool, not a gate)")
		return
	# One raw model, a box whose walls lean (sample_dense_glb.py --shape
	# box): sample_box is a container, a boxy kind, sample_block a prop.
	var raw := _scratch("raw")
	var made := _blender(SAMPLE, ["--out", raw.path_join("sample_box_1.glb"), "--shape", "box"])
	assert_eq(made[0], 0, made[1])
	DirAccess.copy_absolute(raw.path_join("sample_box_1.glb"), raw.path_join("sample_block_1.glb"))
	var out := _scratch("out")
	var result := _blender(CLEANUP, ["--batch", ProjectSettings.globalize_path(BATCH), "--in", raw,
		"--out", out, "--report", _scratch("report.json")])
	assert_eq(result[0], 0, result[1])
	var report := _report()
	for stem in ["sample_box_1", "sample_block_1"]:
		assert_eq(report.get(stem, {}).get("status"), "ok", result[1])
	var box_lines: String = result[1].get_slice("sample_box_1: raw", 1)
	assert_string_contains(box_lines.get_slice("\n  size", 0), "squared up: it leaned")
	var lean: Array = report.get("sample_box_1", {}).get("lean", [0, 0])
	assert_gt(lean[0], 2.0, "it leaned before: %s" % [lean])
	assert_lt(lean[1], 0.5, "it no longer does: %s" % [lean])
	# Squaring up keeps the pass nearest square, so it never leaves a model
	# further off than it was (#129).
	assert_true(lean[1] <= lean[0], "squaring up made it no worse: %s" % [lean])
	var block_lines: String = result[1].get_slice("sample_block_1: raw", 1).get_slice("sample_box_1: raw", 0)
	assert_false(block_lines.contains("squared up"), "a prop is not squared up")
	assert_null(report.get("sample_block_1", {}).get("lean"))

	var box := _sides(_glb_arrays(out.path_join("sample_box_1.glb"), "sample_box_1_LOD0"))
	var block := _sides(_glb_arrays(out.path_join("sample_block_1.glb"), "sample_block_1_LOD0"))
	assert_eq(box.size(), 5, "LOD0 of the box has four walls and a top: %s" % box)
	assert_eq(block.size(), 5, "LOD0 of the block has four walls and a top: %s" % block)
	if box.size() < 5 or block.size() < 5:
		return
	# The squared shape is upright to 0.5 deg (its lean, above); LOD0 may be
	# 0.5% of the box's 0.8 m off it, 4 mm at the top of a wall and 4 mm the
	# other way at its foot, which tilts the 0.58 m wall about 0.8 deg, and a
	# pair of walls 1.6 deg from parallel (a different squared shape, a few
	# micrometres off, simplifies to a different LOD0: 52 triangles 0.12%
	# off before #129, 48 triangles 0.46% off after).
	for side: String in ["+x", "-x", "+z", "-z"]:
		assert_lt(_tilt(box[side]), LOD0_TILT_DEG, "the box's %s wall is upright" % side)
	assert_lt(rad_to_deg(box["+x"].angle_to(-box["-x"])), 2 * LOD0_TILT_DEG, "its side walls are parallel")
	assert_lt(rad_to_deg(box["+z"].angle_to(-box["-z"])), 2 * LOD0_TILT_DEG, "its front and back are parallel")
	assert_lt(rad_to_deg(box["top"].angle_to(Vector3.UP)), 0.5, "its top is level")
	# The block leans as the raw model does, 2 degrees to its side and 3 to
	# its front, give or take what its tolerance lets LOD0 change.
	for side: String in ["+x", "-x"]:
		assert_gt(_tilt(block[side]), 1.0, "the block still leans to its side (%s)" % side)
	for side: String in ["+z", "-z"]:
		assert_gt(_tilt(block[side]), 2.0, "the block still leans to its front (%s)" % side)


## The area-weighted mean normal of each side of the mesh [param arrays]
## (Godot's frame: +Y up, the front +Z): its walls, "+x", "-x", "+z" and
## "-z", and its "top"; of the triangles that face within 30 degrees of
## the side's axis.
func _sides(arrays: Dictionary) -> Dictionary:
	if arrays.is_empty():
		return {}
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var axes := {"+x": Vector3.RIGHT, "-x": Vector3.LEFT, "+z": Vector3.BACK, "-z": Vector3.FORWARD,
		"top": Vector3.UP}
	var sums := {}
	for t in range(0, indices.size(), 3):
		var a := vertices[indices[t]]
		var b := vertices[indices[t + 1]]
		var c := vertices[indices[t + 2]]
		# Godot's front faces wind clockwise: this cross product points out.
		var weighted := (c - a).cross(b - a)
		if weighted.length() == 0.0:
			continue
		for side: String in axes:
			if weighted.normalized().dot(axes[side]) > cos(deg_to_rad(30.0)):
				sums[side] = sums.get(side, Vector3.ZERO) + weighted
	var sides := {}
	for side: String in sums:
		sides[side] = (sums[side] as Vector3).normalized()
	return sides


## How far the wall with the normal [param normal] leans from upright, in
## degrees.
func _tilt(normal: Vector3) -> float:
	return rad_to_deg(asin(absf(normal.y)))


func test_the_thin_floor_of_a_bin_stays_whole_in_its_shell() -> void:
	if not _has_blender():
		pending("Blender is not installed (it is a build-time tool, not a gate)")
		return
	# sample_dense_glb.py --shape bin: an open bin whose floor is a board
	# 2 mm thick, under a voxel of the 256-voxel shell, tilted a little to
	# the voxels' grid, as Pixal3D models the floor of a crate (#111). A
	# plain remesh keeps it only where the voxels' centres fall inside it:
	# diagonal stripes of holes.
	var raw := _scratch("raw")
	var made := _blender(SAMPLE, ["--out", raw.path_join("sample_bin_1.glb"), "--shape", "bin"])
	assert_eq(made[0], 0, made[1])
	var out := _scratch("out")
	var result := _blender(CLEANUP, ["--batch", ProjectSettings.globalize_path(BATCH), "--in", raw,
		"--out", out, "--report", _scratch("report.json")])
	assert_eq(result[0], 0, result[1])
	assert_eq(_report().get("sample_bin_1", {}).get("status"), "ok", result[1])
	var glb := out.path_join("sample_bin_1.glb")
	for lod in ["LOD0", "LOD2"]:
		var arrays := _glb_arrays(glb, "sample_bin_1_" + lod)
		assert_false(arrays.is_empty(), "%s loads" % lod)
		if arrays.is_empty():
			continue
		var holes := _floor_holes(arrays)
		assert_gt(holes.y, 0, "%s: its floor was probed" % lod)
		assert_eq(holes.x, 0, "%s: %d of %d points of its floor are holes, not floor" % [lod, holes.x, holes.y])


## How many points of a grid over the bin's inside (x) are under no
## upward-facing triangle of the mesh [param arrays] low enough to be its
## floor, out of how many (y). The bin is 0.8 x 0.6 x 0.4 m with walls
## 0.03 m thick, its floor 0.05 m up (Godot's frame: +Y up).
func _floor_holes(arrays: Dictionary) -> Vector2i:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var box := AABB(vertices[0], Vector3.ZERO)
	for v in vertices:
		box = box.expand(v)
	var floor_triangles: Array[PackedVector2Array] = []
	for t in range(0, indices.size(), 3):
		var a := vertices[indices[t]]
		var b := vertices[indices[t + 1]]
		var c := vertices[indices[t + 2]]
		# Godot's front faces wind clockwise: this cross product points out.
		var normal := (c - a).cross(b - a)
		if normal.length() > 0.0 and normal.normalized().y > 0.7 and maxf(a.y, maxf(b.y, c.y)) < 0.2:
			floor_triangles.append(PackedVector2Array([Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z)]))
	var inside := Vector2(box.size.x, box.size.z) / 2.0 - Vector2(0.07, 0.07)
	var centre := Vector2(box.get_center().x, box.get_center().z)
	var holes := Vector2i.ZERO
	for i in 17:
		for j in 13:
			var point := centre + inside * Vector2(i / 8.0 - 1.0, j / 6.0 - 1.0)
			var covered := false
			for triangle in floor_triangles:
				if Geometry2D.point_is_inside_triangle(point, triangle[0], triangle[1], triangle[2]):
					covered = true
					break
			holes += Vector2i(0 if covered else 1, 1)
	return holes


func test_an_oval_barrel_is_rounded_up_as_a_vessel_and_left_oval_as_a_prop() -> void:
	if not _has_blender():
		pending("Blender is not installed (it is a build-time tool, not a gate)")
		return
	# One raw model, a barrel squashed along its depth as Pixal3D squashed
	# the test set's (sample_dense_glb.py --shape barrel: its staves 1.2 : 1,
	# its rim 1.07 : 1): sample_barrel is a vessel, a round kind, sample_tub
	# a prop (an oval washtub, oval on purpose).
	var raw := _scratch("raw")
	var made := _blender(SAMPLE, ["--out", raw.path_join("sample_barrel_1.glb"), "--shape", "barrel"])
	assert_eq(made[0], 0, made[1])
	DirAccess.copy_absolute(raw.path_join("sample_barrel_1.glb"), raw.path_join("sample_tub_1.glb"))
	var out := _scratch("out")
	var result := _blender(CLEANUP, ["--batch", ProjectSettings.globalize_path(BATCH), "--in", raw,
		"--out", out, "--report", _scratch("report.json")])
	assert_eq(result[0], 0, result[1])
	var report := _report()
	for stem in ["sample_barrel_1", "sample_tub_1"]:
		assert_eq(report.get(stem, {}).get("status"), "ok", result[1])
	var barrel_lines: String = result[1].get_slice("sample_barrel_1: raw", 1).get_slice("sample_tub_1: raw", 0)
	assert_string_contains(barrel_lines.get_slice("\n  size", 0), "rounded up: its round slices")
	var oval: Array = report.get("sample_barrel_1", {}).get("oval", [0, 0])
	assert_gt(oval[0], 1.15, "its slices were oval: %s" % [oval])
	assert_lt(oval[1], 1.02, "they are round within 2%%: %s" % [oval])
	var tub_lines: String = result[1].get_slice("sample_tub_1: raw", 1).get_slice("sample_barrel_1: raw", 0)
	assert_false(tub_lines.contains("rounded up"), "a prop is not rounded up")
	assert_null(report.get("sample_tub_1", {}).get("oval"))

	# Cut across, LOD0 of the barrel is round at every height, its staves
	# and its rim (whose oval the stretch follows: one factor would leave it
	# 11% long the other way); the tub's is as oval as the raw model's.
	var barrel := _glb_arrays(out.path_join("sample_barrel_1.glb"), "sample_barrel_1_LOD0")
	var tub := _glb_arrays(out.path_join("sample_tub_1.glb"), "sample_tub_1_LOD0")
	assert_false(barrel.is_empty() or tub.is_empty(), "both LOD0s load")
	if barrel.is_empty() or tub.is_empty():
		return
	for share in [0.1, 0.25, 0.4, 0.55, 0.7, 0.8, 0.975]:
		var round_ratio := _section_ratio(barrel, share)
		var oval_ratio := _section_ratio(tub, share)
		assert_lt(round_ratio, 1.02, "the barrel at %d%% of its height is round: %.3f : 1" % [share * 100, round_ratio])
		if share < 0.9:
			assert_gt(oval_ratio, 1.15, "the tub's staves at %d%% stay oval: %.3f : 1" % [share * 100, oval_ratio])
		else:
			assert_between(oval_ratio, 1.04, 1.1, "the tub's rim stays a little oval: %.3f : 1" % oval_ratio)


## How oval the cross-section of the mesh [param arrays] is at [param share]
## of its height (Godot's frame: +Y up): long : short, of the ellipse with
## the section's area moments. Each triangle the plane cuts adds its piece
## of the outline, turned so the outside is on its right (Green's theorem:
## the pieces need no order, and an inner wall counts as a hole).
func _section_ratio(arrays: Dictionary, share: float) -> float:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var box := AABB(vertices[0], Vector3.ZERO)
	for v in vertices:
		box = box.expand(v)
	var y := box.position.y + share * box.size.y
	var area := 0.0
	var sx := 0.0
	var sy := 0.0
	var ixx := 0.0
	var iyy := 0.0
	var ixy := 0.0
	for t in range(0, indices.size(), 3):
		var corners: Array[Vector3] = [vertices[indices[t]], vertices[indices[t + 1]], vertices[indices[t + 2]]]
		var cut: Array[Vector2] = []
		for i in 3:
			var a := corners[i]
			var b := corners[(i + 1) % 3]
			if (a.y - y) * (b.y - y) < 0.0:
				var p := a.lerp(b, (y - a.y) / (b.y - a.y))
				cut.append(Vector2(p.x, p.z))
		if cut.size() != 2:
			continue
		# Godot's front faces wind clockwise: this cross product points out.
		var normal := (corners[2] - corners[0]).cross(corners[1] - corners[0])
		var p := cut[0]
		var q := cut[1]
		if normal.x * (q - p).y - normal.z * (q - p).x < 0.0:
			p = cut[1]
			q = cut[0]
		var c := p.x * q.y - q.x * p.y
		area += c / 2.0
		sx += (p.x + q.x) * c / 6.0
		sy += (p.y + q.y) * c / 6.0
		ixx += (p.x * p.x + p.x * q.x + q.x * q.x) * c / 12.0
		iyy += (p.y * p.y + p.y * q.y + q.y * q.y) * c / 12.0
		ixy += (p.x * q.y + 2.0 * p.x * p.y + 2.0 * q.x * q.y + q.x * p.y) * c / 24.0
	if area <= 0.0:
		return INF
	var cx := sx / area
	var cy := sy / area
	var mxx := ixx / area - cx * cx
	var myy := iyy / area - cy * cy
	var mxy := ixy / area - cx * cy
	var spread := sqrt((mxx - myy) * (mxx - myy) / 4.0 + mxy * mxy)
	return sqrt(((mxx + myy) / 2.0 + spread) / ((mxx + myy) / 2.0 - spread))
