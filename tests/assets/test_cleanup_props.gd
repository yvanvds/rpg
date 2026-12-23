extends CleanupTest
## The real cleanup of plain props (skipped without Blender): the sample's
## messy, non-manifold, many-piece chest, and its shrub, which needs a
## foliage approach; its slatted crate, whose tiny tunnels stop the collapse
## of LOD0 short of its LODs' ratios, so they come from a coarser shell, on
## LOD0's texture (#93). And Godot imports a cleaned model, in a project of
## its own, with its textures as they are: it extracts nothing, so the
## cleanup's manifest entries are all its files (#147).

## Run in the test's own project: prints each mesh of the imported model
## with the paths of its material's albedo and normal map.
const PROBE := """extends SceneTree
func _init() -> void:
	var scene: Node = load("res://assets/generated/cleanup_sample/sample_box_1.glb").instantiate()
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var material := (node as MeshInstance3D).mesh.surface_get_material(0) as StandardMaterial3D
		print("%s albedo %s normal %s" % [node.name, material.albedo_texture.resource_path,
			material.normal_texture.resource_path])
	scene.free()
	quit()
"""


func test_cleanup_makes_the_messy_sample_chest_a_clean_prop_and_reports_the_shrub() -> void:
	if not _has_blender():
		pending("Blender is not installed (it is a build-time tool, not a gate)")
		return
	var raw := _scratch("raw")
	for shape in ["chest", "shrub"]:
		var made := _blender(SAMPLE, ["--out", raw.path_join("sample_%s_1.glb" % shape), "--shape", shape])
		assert_eq(made[0], 0, made[1])
	var out := _scratch("out")
	var result := _blender(CLEANUP, ["--batch", ProjectSettings.globalize_path(BATCH), "--in", raw,
		"--out", out, "--report", _scratch("report.json")])
	assert_eq(result[0], 0, "a foliage model does not fail the run: %s" % result[1])
	var report := _report()

	# The chest: within its tolerance, under its ceiling, its LODs fewer.
	var chest: Dictionary = report.get("sample_chest_1", {})
	assert_eq(chest.get("status"), "ok", result[1])
	if chest.get("status") != "ok":
		return
	var lods: Array = chest["lods"]
	assert_eq(lods.size(), 3, "LOD0, LOD1 and LOD2")
	assert_lte(lods[0], chest["ceiling"], "LOD0 is under its ceiling")
	assert_lt(lods[0], 2000.0, "a chest this plain needs far fewer triangles than the ceiling")
	assert_lt(lods[1], lods[0])
	assert_lt(lods[2], lods[1])
	assert_lte(chest["error"], chest["tolerance"], "LOD0 is within its tolerance of the shell")
	var chest_lines: String = result[1].get_slice("sample_chest_1: raw", 1).get_slice("sample_shrub_1: raw", 0)
	assert_string_contains(chest_lines, " fragments (",
		"the floating fragments (the cube above the chest, bits of the fin) are dropped")
	assert_gt(chest.get("fragments", {}).get("dropped", 0.0), 0.0, "the report counts them")
	assert_eq(chest.get("pieces"), 1.0, "and the chest is left in one piece")

	# Its .glb's material has an albedo and a normal map, each a PNG beside
	# it, referenced, not embedded (#147); the mask is beside it too.
	var glb := out.path_join("sample_chest_1.glb")
	var gltf := _glb_json(glb)
	var material: Dictionary = gltf.get("materials", [{}])[0]
	assert_eq(_texture_uri(gltf, material.get("pbrMetallicRoughness", {}).get("baseColorTexture")),
		"sample_chest_1_albedo.png", "the albedo is the PNG beside it")
	assert_eq(_texture_uri(gltf, material.get("normalTexture")), "sample_chest_1_normal.png",
		"the normal map is the PNG beside it")
	assert_eq(gltf.get("images", []).size(), 2, "no other image")
	for image: Dictionary in gltf.get("images", []):
		assert_false(image.has("bufferView"), "%s is not embedded in the .glb" % image.get("name"))
	for suffix in ["_albedo.png", "_normal.png"]:
		var texture := Image.load_from_file(out.path_join("sample_chest_1" + suffix))
		assert_true(texture != null and texture.get_width() == 1024, "sample_chest_1%s is a 1024 px PNG" % suffix)
	assert_false(_glb_arrays(glb, "sample_chest_1_LOD0").get("albedo") == null,
		"the .glb loads with its albedo, from beside it")
	var mask := Image.load_from_file(out.path_join("sample_chest_1_condition.png"))
	assert_not_null(mask, "the condition mask is beside the .glb")
	if mask != null:
		var most := Color(0, 0, 0)
		for y in range(0, mask.get_height(), 4):
			for x in range(0, mask.get_width(), 4):
				var c := mask.get_pixel(x, y)
				most = Color(maxf(most.r, c.r), maxf(most.g, c.g), maxf(most.b, c.b))
		assert_gt(most.r, 0.5, "R marks cavities")
		assert_gt(most.g, 0.5, "G marks edges")
		assert_gt(most.b, 0.5, "B marks the brass")

	# Upright, facing the front (+Z in Godot), its base flat at y = 0.
	var vertices := _glb_vertices(glb, "sample_chest_1_LOD0")
	assert_gt(vertices.size(), 0, "LOD0 loads")
	if vertices.is_empty():
		return
	var box := AABB(vertices[0], Vector3.ZERO)
	for v in vertices:
		box = box.expand(v)
	assert_almost_eq(box.position.y, 0.0, 0.001, "the origin is at the base")
	assert_almost_eq(box.size.x, 0.9, 0.01, "it is 0.9 m wide, along x")
	assert_lt(box.size.y, 0.7, "it is not taller than the chest: the fragment above it is gone")
	var front := box.end.z
	var bottom_xs := []
	for v in vertices:
		if v.z > front - 0.01:
			assert_lt(absf(v.x), 0.1, "only the lock, in the middle of the front, is foremost")
		if v.y < 0.01:
			bottom_xs.append(v.x)
	assert_gt(bottom_xs.max() - bottom_xs.min(), 0.8, "its flat base spans its width: it stands upright")

	# The shrub needs a foliage approach.
	var shrub: Dictionary = report.get("sample_shrub_1", {})
	assert_eq(shrub.get("status"), "foliage", result[1])
	assert_string_contains(str(shrub.get("reason")), "breaks off into fragments")
	assert_false(FileAccess.file_exists(out.path_join("sample_shrub_1.glb")), "nothing is written for it")


func test_godot_imports_a_cleaned_model_as_it_is_and_extracts_nothing() -> void:
	if not _has_blender():
		pending("Blender is not installed (it is a build-time tool, not a gate)")
		return
	# The cleanup writes into a project of its own, which Godot then imports
	# as gate 1 does (#147).
	var raw := _scratch("raw")
	var made := _blender(SAMPLE, ["--out", raw.path_join("sample_box_1.glb"), "--shape", "box"])
	assert_eq(made[0], 0, made[1])
	var project := _scratch("project")
	_write(project.path_join("project.godot"), "config_version=5\n\n[application]\n\nconfig/name=\"cleanup import\"\n")
	var out := project.path_join("assets/generated/cleanup_sample")
	var result := _blender(CLEANUP, ["--batch", ProjectSettings.globalize_path(BATCH), "--in", raw, "--out", out])
	assert_eq(result[0], 0, result[1])
	if result[0] != 0:
		return
	var output := []
	var code := OS.execute(OS.get_executable_path(), PackedStringArray(["--headless", "--path", project, "--import"]),
		output, true)
	assert_eq(code, 0, "".join(output))

	# Only Godot's .import files are added: every texture is one of the
	# cleanup's files, which the cleanup lists in the manifest.
	var expected: Array[String] = ["cleanup_report.json"]
	for suffix in SUFFIXES:
		expected.append("sample_box_1" + suffix)
		expected.append("sample_box_1" + suffix + ".import")
	expected.sort()
	var found := Array(DirAccess.get_files_at(out))
	found.sort()
	assert_eq(found, expected, "the cleanup's four files and their .import files, and nothing extracted")
	# Godot's import of it uses those textures.
	var probed := _probe(project)
	assert_eq(probed[0], 0, probed[1])
	var lines: PackedStringArray = probed[1].split("\n")
	var used := Array(lines).filter(func(line: String) -> bool: return line.begins_with("sample_box_1_LOD"))
	assert_eq(used.size(), 3, "LOD0 to LOD2: %s" % probed[1])
	for line: String in used:
		assert_string_contains(line, " albedo res://assets/generated/cleanup_sample/sample_box_1_albedo.png "
			+ "normal res://assets/generated/cleanup_sample/sample_box_1_normal.png", "its imported textures")


func test_the_probe_of_a_model_that_is_missing_ends() -> void:
	# Needs no Blender: a project the cleanup wrote no model into (#261).
	var project := _scratch("project")
	_write(project.path_join("project.godot"), "config_version=5\n")
	var probed := _probe(project)
	assert_eq(probed[0], 0, "it ends by itself, not at the time limit (124): %s" % probed[1])
	assert_string_contains(probed[1], "sample_box_1.glb")
	assert_false(probed[1].contains("sample_box_1_LOD"), "and it reports no mesh")


## Runs PROBE in the Godot project at [param project]; returns [exit code,
## output]. An error in a SceneTree script's _init() skips its quit(), and
## Godot then runs on for ever (#261), so --quit-after ends it. The time limit
## is a backstop: a probe that hangs fails (exit code 124).
func _probe(project: String) -> Array:
	_write(project.path_join("probe.gd"), PROBE)
	return _run([], ["timeout", "60", OS.get_executable_path(), "--headless", "--path", project,
		"--quit-after", "1", "-s", "probe.gd"])


func test_lods_of_a_model_with_many_tiny_tunnels_reach_their_ratios_on_lod0s_texture() -> void:
	if not _has_blender():
		pending("Blender is not installed (it is a build-time tool, not a gate)")
		return
	var raw := _scratch("raw")
	var made := _blender(SAMPLE, ["--out", raw.path_join("sample_crate_1.glb"), "--shape", "crate"])
	assert_eq(made[0], 0, made[1])
	var out := _scratch("out")
	var result := _blender(CLEANUP, ["--batch", ProjectSettings.globalize_path(BATCH), "--in", raw,
		"--out", out, "--report", _scratch("report.json")])
	assert_eq(result[0], 0, result[1])
	var crate: Dictionary = _report().get("sample_crate_1", {})
	assert_eq(crate.get("status"), "ok", result[1])
	if crate.get("status") != "ok":
		return

	# The collapse of LOD0 stops short; a coarser shell reaches the ratios.
	var lods: Array = crate["lods"]
	assert_eq(lods.size(), 3, "LOD0, LOD1 and LOD2")
	assert_lte(lods[0], crate["ceiling"])
	assert_lte(lods[1], lods[0] * 0.5 * 1.1, "LOD1 is about half of LOD0: %s" % [lods])
	assert_lte(lods[2], lods[0] * 0.25 * 1.1, "LOD2 is about a quarter of LOD0: %s" % [lods])
	assert_string_contains(result[1], "-voxel shell) triangles", "the report says LOD2 came from a coarser shell")
	assert_false(result[1].contains("stops it short"), "no LOD stays short of its ratio")

	# LOD2 shares LOD0's texture and condition mask, and shows on each part
	# what LOD0 does: the mask's metal (B) on the brass posts at the
	# corners, none on the wooden walls and lid. LOD0 is held to the same.
	var glb := out.path_join("sample_crate_1.glb")
	var gltf := _glb_json(glb)
	assert_eq(gltf.get("images", []).size(), 2, "one albedo and one normal map, for every LOD")
	assert_eq(gltf.get("materials", []).size(), 1, "one material, for every LOD")
	var mask := Image.load_from_file(out.path_join("sample_crate_1_condition.png"))
	assert_not_null(mask, "the condition mask is beside the .glb")
	if mask == null:
		return
	for lod in ["LOD0", "LOD2"]:
		var arrays := _glb_arrays(glb, "sample_crate_1_" + lod)
		assert_false(arrays.is_empty(), "%s loads" % lod)
		if not arrays.is_empty():
			var parts := _metal_on_parts(arrays, mask)
			assert_gt(parts.x, 0.8, "%s: %d%% of the posts' points are metal" % [lod, parts.x * 100])
			assert_lt(parts.y, 0.1, "%s: %d%% of the wood's points are metal" % [lod, parts.y * 100])


## The share of points on the crate's posts (x) and on its wood (y) that
## [param mask] marks as metal, at the UVs of the mesh [param arrays]:
## points on its triangles, at its corners (both |x| and |z| past the
## slats' ends, which are 0.37 of the 0.426 m from the centre to the
## battens' faces) or well away from them.
func _metal_on_parts(arrays: Dictionary, mask: Image) -> Vector2:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var box := AABB(vertices[0], Vector3.ZERO)
	for v in vertices:
		box = box.expand(v)
	var half := minf(box.size.x, box.size.z) / 2.0
	var weights: Array[Vector3] = [Vector3(1, 1, 1) / 3.0, Vector3(4, 1, 1) / 6.0, Vector3(1, 4, 1) / 6.0,
		Vector3(1, 1, 4) / 6.0]
	var counts := [Vector2i.ZERO, Vector2i.ZERO]  # [metal, all] on the posts, on the wood
	for t in range(0, indices.size(), 3):
		for w in weights:
			var a := indices[t]
			var b := indices[t + 1]
			var c := indices[t + 2]
			var point := vertices[a] * w.x + vertices[b] * w.y + vertices[c] * w.z
			var near := absf(point.x - box.get_center().x) / half
			var far := absf(point.z - box.get_center().z) / half
			var part := -1
			if minf(near, far) > 0.88:
				part = 0
			elif minf(near, far) < 0.7:
				part = 1
			if part < 0:
				continue
			var metal := _texel(mask, uvs[a] * w.x + uvs[b] * w.y + uvs[c] * w.z).b > 0.5
			counts[part] += Vector2i(1 if metal else 0, 1)
	return Vector2(float(counts[0].x) / maxi(counts[0].y, 1), float(counts[1].x) / maxi(counts[1].y, 1))
