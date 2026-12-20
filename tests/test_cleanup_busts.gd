extends CleanupTest
## The real cleanup of hair and beard busts (skipped without Blender): the
## sample's bust, turned the other way than its framing asks, whose front the
## mannequin bust it is registered to finds (#94, #96); its bust with a braid
## behind one shoulder, turned the other way, which has no clear mirror
## plane, so the view's turn left it 70 degrees off the front, but the
## mannequin bust finds its front (#96), by a mirror plane that leaves the
## braid out, clear by a margin (#171); and its hair bust, cut off on a slant
## across its chest, which stands upright, not on that cut (#163). And
## make_mannequin_bust.py makes a mannequin bust from the sample bust, and
## none from a model without a clear mirror plane (#96).

## The tool that makes the mannequin bust busts are turned by (#96).
const MAKE_MANNEQUIN := "res://tools/blender/make_mannequin_bust.py"


func test_a_bust_turned_the_other_way_than_its_framing_asks_faces_the_front_by_the_mannequin() -> void:
	if not _has_blender():
		pending("Blender is not installed (it is a build-time tool, not a gate)")
		return
	# The hair framing asks for the bust turned 35 degrees to the viewer's
	# left (sample_dense_glb.py's default --yaw -215); the image model turned
	# it 35 degrees to the right instead, as it did the test set's beard. The
	# view's turn would leave it 70 degrees off the front.
	var raw := _scratch("raw")
	var made := _blender(SAMPLE, ["--out", raw.path_join("sample_bust_1.glb"), "--shape", "bust",
		"--yaw", "-145", "--levels", "4"])
	assert_eq(made[0], 0, made[1])
	var out := _scratch("out")
	var result := _blender(CLEANUP, ["--batch", ProjectSettings.globalize_path(BATCH), "--in", raw,
		"--out", out, "--report", _scratch("report.json")])
	assert_eq(result[0], 0, result[1])
	assert_eq(_report().get("sample_bust_1", {}).get("status"), "ok", result[1])
	assert_string_contains(result[1], "a mannequin bust: its mirror plane nearest 145 deg",
		"the turn the other way fits the mannequin bust best, and its mirror plane there turns it")
	_assert_faces_the_front(out, "sample_bust_1")


## Asserts that LOD0 of [param stem], in [param out], faces the front (+Z
## in Godot): its shoulders span x, and its nose, in the middle of its face,
## is its foremost point (turned 70 degrees off, a shoulder would be).
func _assert_faces_the_front(out: String, stem: String) -> void:
	var vertices := _glb_vertices(out.path_join(stem + ".glb"), stem + "_LOD0")
	assert_gt(vertices.size(), 0, "LOD0 loads")
	if vertices.is_empty():
		return
	var box := AABB(vertices[0], Vector3.ZERO)
	for v in vertices:
		box = box.expand(v)
	assert_gt(box.size.x, box.size.z * 1.5, "its shoulders span x, across the front: %s" % box)
	for v in vertices:
		if v.z > box.end.z - 0.005:
			assert_lt(absf(v.x - box.get_center().x), 0.02, "only the nose is foremost: %s" % v)


func test_a_bust_with_a_braid_behind_one_shoulder_turned_the_other_way_faces_the_front() -> void:
	if not _has_blender():
		pending("Blender is not installed (it is a build-time tool, not a gate)")
		return
	# sample_dense_glb.py --shape braid_bust: the bust with a braid that
	# falls from behind its left ear down behind its left shoulder, clear of
	# its back, turned 35 degrees to the viewer's right where the framing
	# asks for the left. The braid spoils its symmetry: its best mirror
	# plane is 2.0-2.1% of its size off, over MIRROR_FIT (1.5%), so before
	# #96 it got the view's turn, 70 degrees off the front. The braid's
	# mirror image, which falls in the air, is left out of the mirror plane
	# near the turn the other way, which is then 0.9-1.0% off, and the
	# mannequin bust fits it best there. Both were on MIRROR_FIT (1.5%)
	# before #171, when the braid was thicker and lay on the front of the
	# shoulder, and pulled the centroid, which the plane goes through,
	# aside: the plane was clear in one run and not in the next, as the
	# sample's triangles come out in a different order each time, so the
	# cleanup samples other points of its surface.
	var raw := _scratch("raw")
	var made := _blender(SAMPLE, ["--out", raw.path_join("sample_braid_bust_1.glb"), "--shape", "braid_bust",
		"--yaw", "-145", "--levels", "4"])
	assert_eq(made[0], 0, made[1])
	var out := _scratch("out")
	var result := _blender(CLEANUP, ["--batch", ProjectSettings.globalize_path(BATCH), "--in", raw,
		"--out", out, "--report", _scratch("report.json")])
	assert_eq(result[0], 0, result[1])
	assert_eq(_report().get("sample_braid_bust_1", {}).get("status"), "ok", result[1])
	var line: String = result[1].get_slice("sample_braid_bust_1: raw", 1)
	var plane := RegEx.create_from_string("turned ([0-9.]+) deg \\(a mannequin bust: its mirror plane nearest 145 deg, "
		+ "([0-9.]+)% of its size off").search(line)
	assert_not_null(plane, "the mannequin bust finds the side it faces, and its mirror plane there turns it: %s" % line)
	if plane != null:
		assert_lte(float(plane.get_string(2)), 1.2,
			"its mirror plane is clear by a margin, not on MIRROR_FIT (1.5%%): %s" % line)
		assert_almost_eq(float(plane.get_string(1)), 145.0, 1.5, "turned by that plane: %s" % line)
	_assert_faces_the_front(out, "sample_braid_bust_1")


func test_the_mannequin_bust_is_made_from_a_symmetric_bust_and_never_from_an_asymmetric_model() -> void:
	if not _has_blender():
		pending("Blender is not installed (it is a build-time tool, not a gate)")
		return
	var raw := _scratch("raw")
	for shape in ["bust", "shrub"]:
		var made := _blender(SAMPLE, ["--out", raw.path_join(shape + ".glb"), "--shape", shape, "--yaw", "-145",
			"--levels", "4"])
		assert_eq(made[0], 0, made[1])
	var out := _scratch("mannequin.json")
	var result := _blender(MAKE_MANNEQUIN, ["--raw", raw.path_join("bust.glb"), "--out", out])
	assert_eq(result[0], 0, result[1])
	var bust: Variant = JSON.parse_string(FileAccess.get_file_as_string(out))
	assert_true(bust is Dictionary, result[1])
	if not bust is Dictionary:
		return
	assert_eq(bust.get("source"), "bust.glb")
	assert_almost_eq(float(bust.get("turned_deg", 0.0)), 145.0, 1.0, "turned to the front by its mirror plane")
	var points: Array = bust.get("points", [])
	assert_eq(points.size(), 2000)
	var low := Vector3.INF
	var high := -Vector3.INF
	var x_sum := 0.0
	for p: Array in points:
		var v := Vector3(p[0], p[1], p[2])
		low = low.min(v)
		high = high.max(v)
		x_sum += v.x
	assert_almost_eq(x_sum / points.size(), 0.0, 1e-6, "symmetric about x = 0")
	assert_almost_eq(low.x, -high.x, 1e-5, "symmetric about x = 0")
	# At the scale where the whole bust (0.9 wide, its shoulders) is 1
	# across: without the bottom 30% of its height, which is its shoulders,
	# it is as wide as its hair cap (0.36, so 0.4).
	assert_almost_eq(high.x - low.x, 0.4, 0.02, "its shoulders dropped, at the bust's scale: %s %s" % [low, high])

	# A model with no clear mirror plane (the shrub's leaves are anywhere)
	# can't be turned to the front by it: no bust is made from it.
	var refused := _blender(MAKE_MANNEQUIN, ["--raw", raw.path_join("shrub.glb"), "--out", _scratch("shrub.json")])
	assert_ne(refused[0], 0, refused[1])
	assert_string_contains(refused[1], "has no clear mirror plane")
	assert_false(FileAccess.file_exists(_scratch("shrub.json")))


func test_a_hair_bust_cut_off_on_a_slant_stands_upright_and_not_on_its_cut() -> void:
	if not _has_blender():
		pending("Blender is not installed (it is a build-time tool, not a gate)")
		return
	# sample_dense_glb.py --shape cut_bust: the bust, cut off across its
	# chest on a plane that slants 25 degrees down towards its back, as the
	# images cut queue_01's busts off (#163). That cut is the largest flat
	# face of its hull (16%), on which the cleanup stood it: it leaned 25
	# degrees and came out 0.27 m deep. Hair is made on a mannequin bust,
	# so only the view's pitch (0) is undone.
	var raw := _scratch("raw")
	var made := _blender(SAMPLE, ["--out", raw.path_join("sample_cut_bust_1.glb"), "--shape", "cut_bust",
		"--levels", "4"])
	assert_eq(made[0], 0, made[1])
	var out := _scratch("out")
	var result := _blender(CLEANUP, ["--batch", ProjectSettings.globalize_path(BATCH), "--in", raw,
		"--out", out, "--report", _scratch("report.json")])
	assert_eq(result[0], 0, result[1])
	assert_eq(_report().get("sample_cut_bust_1", {}).get("status"), "ok", result[1])
	var lines: String = result[1].get_slice("sample_cut_bust_1: raw", 1)
	assert_string_contains(lines, "a mannequin bust, so not stood on the cut across its chest")
	assert_string_contains(lines, "a mannequin bust: its mirror plane nearest 215 deg",
		"the view's turn fits the mannequin bust best, and its mirror plane there turns it to the front")

	# LOD0 stands upright: as deep as the bust (0.23 m), and its cut
	# slanting down to its back, so only its back is lowest (stood on its
	# cut, all of the cut was).
	var lod0 := _glb_vertices(out.path_join("sample_cut_bust_1.glb"), "sample_cut_bust_1_LOD0")
	assert_false(lod0.is_empty(), "LOD0 loads")
	if lod0.is_empty():
		return
	var box := AABB(lod0[0], Vector3.ZERO)
	for v in lod0:
		box = box.expand(v)
	assert_lt(box.size.z, 0.25, "it doesn't lean (stood on its cut, it was 0.27 m deep): %s" % box)
	assert_gt(box.size.x, box.size.z * 1.5, "its shoulders span x, across the front: %s" % box)
	for v in lod0:
		if v.y - box.position.y < 0.005:
			assert_lt(v.z, box.get_center().z, "only its back is lowest: %s" % v)
