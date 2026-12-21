extends CleanupTest
## The real cleanup of ghost garments (skipped without Blender): the
## sample's vest, a hollow garment whose cloth is thinner than a voxel, which
## breaks up when remeshed as it is but is not foliage, so it is cleaned up
## whole, while the shrub's leaves still are (#141), and whose LODs show no
## dark slit where their faces span the gaps between LOD0's UV islands
## (#146); and its waistcoat, whose hem hangs to two points in front, which
## stands upright, not on its hem, and faces the front (#145).


func test_a_hollow_garment_of_thin_cloth_is_cleaned_up_without_slits_and_leaves_are_still_foliage() -> void:
	if not _has_blender():
		pending("Blender is not installed (it is a build-time tool, not a gate)")
		return
	# sample_dense_glb.py --shape vest: a vest as the gear framing's invisible
	# man wears it, a hollow tube of cloth 0.56 voxels of the 256-voxel shell
	# thick (two faces, closed round its edges), as Pixal3D builds every thin
	# part. Remeshed as it is, it breaks up into lace, as the test set's ghost
	# coat, vest and breastplate and its goggles did, which the foliage test
	# took for leaves (#141); twice as fine, it holds. --shape shrub: 600
	# separate leaves, which break off at any resolution.
	var raw := _scratch("raw")
	for shape in ["vest", "shrub"]:
		var made := _blender(SAMPLE, ["--out", raw.path_join("sample_%s_1.glb" % shape), "--shape", shape])
		assert_eq(made[0], 0, made[1])
	var out := _scratch("out")
	var result := _blender(CLEANUP, ["--batch", ProjectSettings.globalize_path(BATCH), "--in", raw,
		"--out", out, "--report", _scratch("report.json")])
	assert_eq(result[0], 0, result[1])
	var report := _report()

	# The vest's cloth broke up as it is (as much as a tree's leaves: 4% of
	# the area or more), and held twice as fine, so it is not foliage.
	var vest: Dictionary = report.get("sample_vest_1", {})
	assert_eq(vest.get("status"), "ok", result[1])
	var vest_lines: String = result[1].get_slice("sample_vest_1: raw", 1).get_slice("sample_shrub_1: raw", 0)
	var thin := RegEx.create_from_string("thin sheets, not foliage: ([0-9.]+)% .* but ([0-9.]+)% at 512 voxels")
	var found := thin.search(vest_lines)
	assert_not_null(found, "the report says its cloth is thin sheets, not foliage: %s" % vest_lines)
	if found == null:
		return
	assert_gte(found.get_string(1).to_float(), 4.0, "it breaks up as it is, as the ghost garments did")
	assert_lt(found.get_string(2).to_float(), 1.0, "but holds at 512 voxels")
	# Its shell, grown before the remesh, keeps the cloth whole: one piece,
	# with nothing dropped that matters.
	assert_eq(vest.get("pieces"), 1.0, "its shell is one piece")
	assert_lt(vest.get("fragments", {}).get("dropped_area", 1.0), 0.01, "and loses no cloth")

	# LOD0 is the whole vest, 0.6 m high (gear's size): every ray from its
	# middle out through its cloth, below the armholes, meets it.
	var arrays := _glb_arrays(out.path_join("sample_vest_1.glb"), "sample_vest_1_LOD0")
	assert_false(arrays.is_empty(), "LOD0 loads")
	if arrays.is_empty():
		return
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var box := AABB(vertices[0], Vector3.ZERO)
	for v in vertices:
		box = box.expand(v)
	assert_almost_eq(box.size.y, 0.6, 0.006, "it is its size high: %s" % box)
	var misses := 0
	var rays := 0
	for height in [0.05, 0.12, 0.19, 0.26]:
		for k in 24:
			var from := Vector3(box.get_center().x, height, box.get_center().z)
			var direction := Vector3(cos(TAU * k / 24.0), 0.0, sin(TAU * k / 24.0))
			var hit := false
			for t in range(0, indices.size(), 3):
				if Geometry3D.ray_intersects_triangle(from, direction, vertices[indices[t]], vertices[indices[t + 1]],
						vertices[indices[t + 2]]) != null:
					hit = true
					break
			misses += 0 if hit else 1
			rays += 1
	assert_eq(misses, 0, "%d of %d rays out through its cloth meet no LOD0 triangle" % [misses, rays])

	# No LOD shows a dark slit: every point of every LOD's triangles is on
	# a texel the bake filled, not on the black between LOD0's UV islands,
	# which some of LOD2's faces span (#146).
	for lod in ["LOD0", "LOD1", "LOD2"]:
		var lod_arrays := _glb_arrays(out.path_join("sample_vest_1.glb"), "sample_vest_1_" + lod)
		assert_true(lod_arrays.has("albedo"), "%s loads with its albedo" % lod)
		if lod_arrays.has("albedo"):
			var unbaked := _unbaked_points(lod_arrays)
			assert_eq(unbaked.x, 0, "%s: %d of %d points are on unbaked texels" % [lod, unbaked.x, unbaked.y])

	# The shrub's leaves still break off twice as fine: it needs a foliage
	# approach.
	var shrub: Dictionary = report.get("sample_shrub_1", {})
	assert_eq(shrub.get("status"), "foliage", result[1])
	assert_string_contains(str(shrub.get("reason")), "still does at 512 voxels")
	assert_false(FileAccess.file_exists(out.path_join("sample_shrub_1.glb")), "nothing is written for it")


## How many points of the triangles of the mesh [param arrays] (its
## centre and three points near its corners, each) are on texels of its
## albedo that the bake left black (x), of how many (y). The samples'
## cloth is nowhere darker than about 0.3 in any channel.
func _unbaked_points(arrays: Dictionary) -> Vector2i:
	var albedo: Image = arrays["albedo"]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var weights: Array[Vector3] = [Vector3(1, 1, 1) / 3.0, Vector3(4, 1, 1) / 6.0, Vector3(1, 4, 1) / 6.0,
		Vector3(1, 1, 4) / 6.0]
	var counts := Vector2i.ZERO
	for t in range(0, indices.size(), 3):
		for w in weights:
			var uv := uvs[indices[t]] * w.x + uvs[indices[t + 1]] * w.y + uvs[indices[t + 2]] * w.z
			var colour := _texel(albedo, uv)
			counts += Vector2i(1 if maxf(colour.r, maxf(colour.g, colour.b)) < 0.05 else 0, 1)
	return counts


func test_a_ghost_garment_with_a_pointed_hem_stands_upright_and_not_on_its_hem() -> void:
	if not _has_blender():
		pending("Blender is not installed (it is a build-time tool, not a gate)")
		return
	# sample_dense_glb.py --shape waistcoat: the vest, its hem cut to two
	# points in front that hang 0.12 m lower than its back, with a notch
	# between them, as the test set's vest's V-front did (#145). Its hem
	# (but the notch) lies on one plane, about 20 degrees off level and the
	# largest flat face of its hull (7%), on which the cleanup stood it: it
	# leaned 20.5 degrees and came out 0.39 m deep. Gear is a ghost garment,
	# held upright by its invisible body, so only the view's pitch (0) is
	# undone.
	var raw := _scratch("raw")
	var made := _blender(SAMPLE, ["--out", raw.path_join("sample_waistcoat_1.glb"), "--shape", "waistcoat"])
	assert_eq(made[0], 0, made[1])
	var out := _scratch("out")
	var result := _blender(CLEANUP, ["--batch", ProjectSettings.globalize_path(BATCH), "--in", raw,
		"--out", out, "--report", _scratch("report.json")])
	assert_eq(result[0], 0, result[1])
	assert_eq(_report().get("sample_waistcoat_1", {}).get("status"), "ok", result[1])
	var lines: String = result[1].get_slice("sample_waistcoat_1: raw", 1)
	assert_string_contains(lines, "a ghost garment, held upright by its invisible body, so not stood on its hem")
	assert_string_contains(lines, "its mirror plane lined up with the front", "its symmetry turns it to the front")

	# LOD0 stands upright, 0.6 m high (gear's size): as deep as the
	# waistcoat (0.4 m of its 1.12 m), not leaning, and wider than deep.
	var lod0 := _glb_vertices(out.path_join("sample_waistcoat_1.glb"), "sample_waistcoat_1_LOD0")
	assert_false(lod0.is_empty(), "LOD0 loads")
	if lod0.is_empty():
		return
	var box := AABB(lod0[0], Vector3.ZERO)
	for v in lod0:
		box = box.expand(v)
	assert_almost_eq(box.size.y, 0.6, 0.006, "it is its size high: %s" % box)
	assert_lt(box.size.z, 0.24, "it doesn't lean (stood on its hem, it was 0.39 m deep): %s" % box)
	assert_gt(box.size.x, box.size.z * 1.5, "it spans x, across the front: %s" % box)
	# Its points, the lowest of it, are at its front (+Z), one either side
	# of the notch: facing sideways, they would be at a side.
	var left := 0
	var right := 0
	for v in lod0:
		if v.y - box.position.y > 0.005:
			continue
		assert_gt(v.z, box.get_center().z, "only its front is lowest: %s" % v)
		left += 1 if v.x < box.get_center().x - 0.01 else 0
		right += 1 if v.x > box.get_center().x + 0.01 else 0
	assert_true(left > 0 and right > 0, "a point either side of the front: %d left, %d right" % [left, right])
