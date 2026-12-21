extends CleanupTest
## The real cleanup of models whose image's cast shadow became geometry
## (skipped without Blender): the sample's vase, whose shadow became flat
## plates at its base, which are dropped, and its pair of boots, one on a
## doormat as flat as a shadow, which keep every piece (#143); and its vase
## on a dark grey plinth, whose shadow is fused to the plinth's foot as a
## thin sheet of the same grey: the shadow is dropped and the plinth stays
## (#144).


func test_cast_shadow_plates_at_the_base_are_dropped_and_a_pair_keeps_both_pieces() -> void:
	if not _has_blender():
		pending("Blender is not installed (it is a build-time tool, not a gate)")
		return
	# sample_dense_glb.py --shape vase: a round vase 0.3 m across and 0.5 m
	# high whose cast shadow is two flat plates on the ground beside it, as
	# Pixal3D built the test set's potion bottle's (#143); they reach
	# further than the vase, so they make its longest side. --shape boots:
	# a pair of boots, each a separate piece, the left one on a doormat as
	# flat as a shadow plate, with a gap under the boot.
	var raw := _scratch("raw")
	for shape in ["vase", "boots"]:
		var made := _blender(SAMPLE, ["--out", raw.path_join("sample_%s_1.glb" % shape), "--shape", shape])
		assert_eq(made[0], 0, made[1])
	var out := _scratch("out")
	var result := _blender(CLEANUP, ["--batch", ProjectSettings.globalize_path(BATCH), "--in", raw,
		"--out", out, "--report", _scratch("report.json")])
	assert_eq(result[0], 0, result[1])
	var report := _report()
	var vase: Dictionary = report.get("sample_vase_1", {})
	var pair: Dictionary = report.get("sample_boots_1", {})
	assert_eq(vase.get("status"), "ok", result[1])
	assert_eq(pair.get("status"), "ok", result[1])
	assert_eq(vase.get("pieces"), 1.0, "the vase's shell is the vase alone")
	assert_eq(vase.get("shadows", {}).get("dropped"), 2.0, "the report lists both plates, for the triage app")
	assert_gt(vase.get("shadows", {}).get("dropped_area", 0.0), 0.1, "with their share of the area")
	assert_string_contains(result[1].get_slice("sample_vase_1: raw", 1), "dropped 2 cast shadows at its base")
	assert_eq(pair.get("pieces"), 3.0, "both boots and the doormat the left one stands on stay")
	assert_eq(pair.get("shadows", {}).get("dropped"), 0.0, "nothing of the pair is a shadow")

	# LOD0 of the vase is the vase: as wide as it is deep (no plate beside
	# it), 0.5 m high (its size, now that no plate makes its longest side)
	# and centred on its origin. The pair's is as wide as both boots and
	# the doormat.
	var lod0 := _glb_vertices(out.path_join("sample_vase_1.glb"), "sample_vase_1_LOD0")
	assert_false(lod0.is_empty(), "the vase's LOD0 loads")
	if lod0.is_empty():
		return
	var box := AABB(lod0[0], Vector3.ZERO)
	for v in lod0:
		box = box.expand(v)
	assert_almost_eq(box.size.y, 0.5, 0.005, "the vase is its size high: %s" % box)
	assert_almost_eq(box.size.x, 0.3, 0.01, "and 0.3 m across: %s" % box)
	assert_almost_eq(box.size.z, 0.3, 0.01, "both ways: %s" % box)
	assert_lt(Vector2(box.get_center().x, box.get_center().z).length(), 0.005, "centred: %s" % box)
	var boots := _glb_vertices(out.path_join("sample_boots_1.glb"), "sample_boots_1_LOD0")
	assert_false(boots.is_empty(), "the pair's LOD0 loads")
	var low := INF
	var high := -INF
	for v in boots:
		low = minf(low, v.x)
		high = maxf(high, v.x)
	assert_almost_eq(high - low, 0.375, 0.01, "the pair keeps the doormat beside the right boot")


func test_a_cast_shadow_fused_to_the_foot_is_dropped_and_the_plinth_it_runs_into_stays() -> void:
	if not _has_blender():
		pending("Blender is not installed (it is a build-time tool, not a gate)")
		return
	# sample_dense_glb.py --shape skirt: a light vase 0.5 m high on a dark,
	# cool grey plinth (0.2 m across, 4 cm high, narrower than the vase's
	# belly), with its cast shadow fused to the plinth's foot, as Pixal3D
	# fused part of the test set's potion bottle's (#144): a sheet 1 mm thick
	# on the ground, of the plinth's grey, reaching 12 cm out from the plinth
	# on one side and running into it. The plinth is as dark and as grey as
	# the shadow, so only its shape keeps it.
	var raw := _scratch("raw")
	var made := _blender(SAMPLE, ["--out", raw.path_join("sample_skirt_1.glb"), "--shape", "skirt"])
	assert_eq(made[0], 0, made[1])
	var out := _scratch("out")
	var result := _blender(CLEANUP, ["--batch", ProjectSettings.globalize_path(BATCH), "--in", raw,
		"--out", out, "--report", _scratch("report.json")])
	assert_eq(result[0], 0, result[1])
	var skirt: Dictionary = _report().get("sample_skirt_1", {})
	assert_eq(skirt.get("status"), "ok", result[1])
	assert_eq(skirt.get("pieces"), 1.0, "its shell is the vase on its plinth, in one piece")
	assert_eq(skirt.get("shadows", {}).get("dropped"), 1.0, "the report lists the shadow, for the triage app")
	assert_eq(skirt.get("shadows", {}).get("fused"), 1.0, "as one fused to the model")
	assert_gt(skirt.get("shadows", {}).get("dropped_area", 0.0), 0.03, "with its share of the area")
	assert_string_contains(result[1].get_slice("sample_skirt_1: raw", 1),
		"dropped 1 cast shadow at its base (1 fused to it)")

	# LOD0 is the vase on its plinth, centred on its origin: as wide and as
	# deep as its belly (the shadow made it over 0.1 m wider on one side), and
	# at the ground as wide as its plinth, all round, and no wider.
	var lod0 := _glb_vertices(out.path_join("sample_skirt_1.glb"), "sample_skirt_1_LOD0")
	assert_false(lod0.is_empty(), "LOD0 loads")
	if lod0.is_empty():
		return
	var box := AABB(lod0[0], Vector3.ZERO)
	for v in lod0:
		box = box.expand(v)
	assert_almost_eq(box.size.y, 0.5, 0.005, "it is its size high: %s" % box)
	assert_almost_eq(box.size.x, 0.26, 0.01, "as wide as its belly: %s" % box)
	assert_almost_eq(box.size.z, 0.26, 0.01, "both ways: %s" % box)
	assert_lt(Vector2(box.get_center().x, box.get_center().z).length(), 0.005, "centred: %s" % box)
	var reach := {}
	for v in lod0:
		if v.y - box.position.y > 0.02:
			continue
		var side := "+x" if v.x > absf(v.z) else "-x" if -v.x > absf(v.z) else "+z" if v.z > 0.0 else "-z"
		reach[side] = maxf(reach.get(side, 0.0), Vector2(v.x, v.z).length())
	assert_eq(reach.size(), 4, "its plinth stands on the ground all round: %s" % reach)
	for side in reach:
		assert_almost_eq(reach[side], 0.1, 0.01, "at the ground it is its plinth, no wider (%s): %s" % [side, reach])
