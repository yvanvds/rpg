extends CleanupTest
## Smoke tests of what is left of the hair prototypes of #179 (#206 retires
## it): option A, tools/blender/proto_hair_key.py, which the game does not
## use, and the tool that draws prototypes side by side. Blender builds them
## in the scratch directory (skipped when Blender is not installed); the
## grids themselves need a display and are judged by eye. Option B, the
## chosen method, is the game's hair tool since #203
## (tests/test_build_hair.gd).
##
## - The committed side braid bust, its pale mannequin painted blue
##   (--stand-in), is cut by colour and keeps no blue; as it is, its
##   mannequin is not blue, and is refused. It never writes into assets/.

const TOOL := preload("res://tools/render_proto_hair.gd")
const KEY := "res://tools/blender/proto_hair_key.py"
const STYLES := "res://tools/blender/hair/"
const STYLE := "hair_side_braid"
const BUST := "res://assets/generated/queue_01/hair_side_braid_1.glb"
## The share of the cut hair's surface that may be blue: next to none. Before
## the key repainted what blue it keeps (specks in the hair, the fringe along
## the cut), 7.7% was.
const MOST_BLUE := 0.005
## The neutral body's crown (y, metres).
const CROWN := 1.798


func _parse(args: Array[String]) -> Dictionary:
	return TOOL.parse_args(PackedStringArray(args))


func test_the_renderer_reads_its_command_line() -> void:
	var dir := _scratch("")
	var options := _parse(["--out", "/x", "--b", dir, "--only", "one", "--only", "two", "--tile", "64"])
	assert_eq(options.error, "")
	assert_eq([options.out, options.a, options.b, options.tile], ["/x", "", dir, 64])
	assert_eq(options.only, ["one", "two"] as Array[String])
	assert_ne(_parse(["--b", dir]).error, "", "--out is required")
	assert_ne(_parse(["--out", "/x"]).error, "", "--a or --b is required")
	assert_ne(_parse(["--out", "/x", "--a", dir.path_join("none")]).error, "", "a directory must exist")
	assert_ne(_parse(["--out", "/x", "--b"]).error, "", "an option needs its value")
	assert_ne(_parse(["--out", "/x", "--b", dir, "--bogus", "1"]).error, "")
	assert_ne(_parse(["--out", "/x", "--b", dir, "--tile", "4"]).error, "")


func test_the_renderer_takes_names_views_and_a_level_of_detail() -> void:
	var dir := _scratch("")
	var plain := _parse(["--out", "/x", "--b", dir])
	assert_eq(plain.views, TOOL.DEFAULT_VIEWS)
	assert_eq(plain.lod, 0)
	var options := _parse(["--out", "/x", "--a", dir, "--b", dir, "--a-name", "before", "--b-name", "after",
			"--views", "front,play distance", "--lod", "1"])
	assert_eq(options.error, "")
	assert_eq([options["a-name"], options["b-name"], options.lod], ["before", "after", 1])
	assert_eq(options.views, ["front", "play distance"] as Array[String])
	assert_string_contains(_parse(["--out", "/x", "--b", dir, "--views", "front,sideways"]).error, "sideways")
	assert_ne(_parse(["--out", "/x", "--b", dir, "--lod", "-1"]).error, "")
	assert_eq(TOOL.DEFAULT_VIEWS, ["front", "three-quarter", "back"] as Array[String],
			"asking for views leaves the default alone")


func test_there_is_a_data_file_for_each_style_of_option_a_s_batch() -> void:
	var batch: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://asset_batches/hair_key_01.json"))
	for asset: Dictionary in batch.assets:
		var style: Variant = JSON.parse_string(FileAccess.get_file_as_string(STYLES + asset.id + ".json"))
		assert_true(style is Dictionary and style.get("id") == asset.id, "%s has its data file" % asset.id)


func test_option_a_cuts_the_hair_off_a_blue_mannequin() -> void:
	if not _has_blender():
		pending("Blender is not installed")
		return
	var out := _scratch("a")
	var args := ["--model", ProjectSettings.globalize_path(BUST), "--style", STYLE, "--out", out]
	var refused := _blender(KEY, args)
	assert_ne(refused[0], 0, "a pale mannequin is refused")
	assert_string_contains(refused[1], "not blue enough")
	var run := _blender(KEY, args + ["--stand-in"])
	assert_eq(run[0], 0, run[1])
	var mesh := _mesh(out, ["hair", "strands"])
	if mesh == null:
		return
	assert_gt(mesh.get_aabb().end.y, CROWN, "the hair covers the crown")
	var albedo := Image.load_from_file(out.path_join(STYLE + "_albedo.png"))
	for surface in mesh.get_surface_count():
		if mesh.surface_get_name(surface) == "hair":
			assert_lt(_blue_share(mesh.surface_get_arrays(surface), albedo), MOST_BLUE,
					"hardly any of the cut hair's surface is blue")
	_assert_worn(mesh)


func test_option_a_never_writes_into_the_assets() -> void:
	if not _has_blender():
		pending("Blender is not installed")
		return
	var inside := ProjectSettings.globalize_path("res://assets/hair/proto")
	var run := _blender(KEY, ["--model", ProjectSettings.globalize_path(BUST), "--style", STYLE, "--out", inside,
			"--stand-in"])
	assert_ne(run[0], 0)
	assert_string_contains(run[1], "never goes in assets/")
	assert_false(DirAccess.dir_exists_absolute(inside))


## The prototype in [param dir] as the renderer loads it, in the game's hair
## shader; its materials must be [param materials].
func _mesh(dir: String, materials: Array) -> ArrayMesh:
	var found := TOOL.prototypes(dir)
	assert_true(found.has(STYLE), "%s has a sidecar" % dir)
	if not found.has(STYLE):
		return null
	var names: Array = found[STYLE].materials.keys()
	names.sort()
	assert_eq(names, materials)
	var mesh := TOOL.load_mesh(found[STYLE]) as ArrayMesh
	assert_not_null(mesh)
	return mesh


## The share of the surface of [param arrays] whose faces' middles are blue in
## [param albedo].
func _blue_share(arrays: Array, albedo: Image) -> float:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var blue := 0.0
	var total := 0.0
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		var area := (points[b] - points[a]).cross(points[c] - points[a]).length()
		var texel := _texel(albedo, (uvs[a] + uvs[b] + uvs[c]) / 3.0)
		total += area
		blue += area if texel.b > 2.0 * maxf(texel.r, 0.04) else 0.0
	return blue / total


## On every preset, the renderer puts [param mesh] on the head.
func _assert_worn(mesh: ArrayMesh) -> void:
	for race in TOOL.RACES:
		var model: Node3D = TOOL.BASE_BODY.instantiate()
		add_child_autofree(model)
		var looks := CharacterAppearance.preset(race)
		looks.hair = ""
		looks.beard = ""
		assert_true(looks.apply(model))
		TOOL.stand(model)
		var piece := TOOL.put_on(model, mesh, Color.WHITE, TOOL.neutral_points(model))
		var crown := -INF
		for point in TOOL.body_points(model):
			crown = maxf(crown, point.y)
		assert_between(piece.mesh.get_aabb().end.y, crown, crown + 0.06, "the hair covers the %s's crown" % race)
