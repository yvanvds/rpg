extends SceneTree
## Writes the regions of the continent in Terrain3D's format, out of the raw ones
## of build_regions.py, which runs this (#267; docs/design/world-building.md, "The
## ground's regions"):
##
##     godot --headless -s tools/worldgen/import_regions.gd -- <raw folder> <out folder>
##
## A raw region, <x>_<z>.raw, is its heights (32-bit floats), its control map (32
## bits) and its colour map (RGBA, 8 bits). It prints IMPORTED at the end, when all
## went well.

## What the numbers of the textures in the control maps stand for.
const TEXTURES := "res://assets/ground/ground_textures.tres"


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var problem := _run(args[0], args[1]) if args.size() == 2 else "usage: -- <raw folder> <out folder>"
	if not problem.is_empty():
		printerr("import_regions.gd: " + problem)
	quit(0 if problem.is_empty() else 1)


## Returns what went wrong, or "".
func _run(raw: String, out: String) -> String:
	var facts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(raw.path_join("terrain.json")))
	var assets: Terrain3DAssets = load(TEXTURES)
	if assets == null:
		return "%s does not load" % TEXTURES
	var names := assets.texture_list.map(func(texture: Terrain3DTextureAsset) -> String: return texture.name)
	if names != facts.textures:
		return "the textures of paint.py, %s, are not those of %s, %s" % [facts.textures, TEXTURES, names]
	var count := 0
	for file in DirAccess.get_files_at(raw):
		if file.get_extension() != "raw":
			continue
		var region := _read(raw.path_join(file), int(facts.region_size), facts.spacing)
		if region == null:
			return "%s is not whole" % file
		var err := region.save(out.path_join(Terrain3DUtil.location_to_filename(region.location)))
		if err != OK:
			return "%s: %s" % [file, error_string(err)]
		count += 1
	print("IMPORTED %d regions" % count)
	return ""


func _read(path: String, size: int, spacing: float) -> Terrain3DRegion:
	var bytes := FileAccess.get_file_as_bytes(path)
	var plane := size * size * 4
	if bytes.size() != 3 * plane:
		return null
	var place := path.get_file().get_basename().split("_")
	var region := Terrain3DRegion.new()
	region.location = Vector2i(int(place[0]), int(place[1]))
	region.region_size = size
	region.vertex_spacing = spacing
	region.height_map = Image.create_from_data(size, size, false, Image.FORMAT_RF, bytes.slice(0, plane))
	region.control_map = Image.create_from_data(size, size, false, Image.FORMAT_RF, bytes.slice(plane, 2 * plane))
	region.color_map = Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, bytes.slice(2 * plane))
	region.calc_height_range()
	# Else save() has nothing to do.
	region.modified = true
	return region
