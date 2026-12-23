extends GutTest
## The owner's renders of the hairstyles and beards, tools/render_hair.gd: it
## reads its command line, and shows the styles named, or every one of the kind
## its sheet is for. It renders nothing here: that needs a real renderer.

const RENDER := preload("res://tools/render_hair.gd")
const HAIR := "hair_wild_mane"
const BEARD := "beard_goatee"


func _parse(args: Array) -> Dictionary:
	return RENDER.parse_args(PackedStringArray(args))


func test_it_reads_its_command_line() -> void:
	var options := _parse(["--out", "/x", "--only", HAIR, "--tile", "200"])
	assert_eq([options.error, options.out, options.only, options.tile, options.sheet],
			["", "/x", [HAIR] as Array[String], 200, "worn"])
	for sheet: String in RENDER.SHEETS:
		assert_eq([_parse(["--out", "/x", "--sheet", sheet]).error, _parse(["--out", "/x", "--sheet", sheet]).sheet],
				["", sheet])
	var beard := _parse(["--out", "/x", "--sheet", "beards", "--only", BEARD, "--hair", HAIR])
	assert_eq([beard.error, beard.only, beard.hair], ["", [BEARD] as Array[String], HAIR])
	assert_eq(_parse(["--out", "/x", "--sheet", "beards"]).hair, RENDER.BEARD_HAIR,
			"beards are shown with the receding long hair unless --hair says")


func test_it_names_what_is_wrong_with_its_command_line() -> void:
	assert_string_contains(_parse(["--only", HAIR]).error, "--out")
	for bad: Array in [["--sheet", "nape"], ["--only", "hair_bald_9"], ["--tile", "8"], ["--bogus", "1"], ["--hair", BEARD],
			["--sheet", "beards", "--only", HAIR]]:
		assert_ne(_parse(["--out", "/x"] + bad).error, "", "%s is refused" % [bad])


func test_it_shows_the_styles_named_or_every_one_of_the_kind() -> void:
	assert_eq(RENDER.styles([HAIR] as Array[String]), [HAIR] as Array[String])
	assert_eq(RENDER.styles(["hair_side_braid_1"] as Array[String]), ["hair_side_braid"] as Array[String],
			"an old id renders its new style")
	for kind: String in HairStyle.KINDS:
		assert_eq(PackedStringArray(RENDER.styles([] as Array[String], kind)), HairStyle.ids(kind))
