extends SceneTree
## Measures the assets named, by hand (docs/design/assets.md, "The check by
## hand"; #269): a new asset before it is approved, and everything worn on the
## base body after a change to that body. It is neither a gate nor part of CI:
## an approved asset is just a file, which no test measures again.
##
##     godot --headless -s tools/check_asset.gd -- --only ID [--only ID]...
##     godot --headless -s tools/check_asset.gd -- --worn
##
## --only names an asset as its tool does: by its file's name (leather_jerkin,
## hair_topknot, boiler, anvil_1, oak), or by its whole res:// path when more
## than one kind of asset has that name (a gear piece and its icon). It must be
## in tools/asset_manifest.json, as every asset is once its tool has written it,
## and imported (godot --headless --import). --worn checks every gear piece,
## hairstyle and beard, which takes a few minutes.
##
## What it checks, by kind (tools/asset_checks.gd): the sidecar, the triangle
## budget, the size, standing on the ground, and clipping with the body and the
## gear. It prints what it measured and each problem, and exits 0 when there is
## none, 1 when there is, and 2 when it could not start. It looks at no picture:
## look at the asset's renders too.

const AssetManifest := preload("res://tools/asset_manifest.gd")
const Checks := preload("res://tools/asset_checks.gd")
const GenerateTrees := preload("res://tools/generate_trees.gd")
const PROG := "check_asset.gd"
const TEXTURE_TOOL := "res://tools/asset_pipeline/finish_textures.py"
## What is worn on the base body.
const WORN: Array[String] = ["gear", "hair"]


func _init() -> void:
	var options := parse_args(OS.get_cmdline_user_args())
	if options.error != "":
		printerr("%s: %s" % [PROG, options.error])
		quit(2)
		return
	_run.call_deferred(options)


## The command line as {"only": the assets named, "worn", "manifest",
## "error": what is wrong with it, or ""}.
static func parse_args(args: PackedStringArray) -> Dictionary:
	var options := {"only": [] as Array[String], "worn": false, "manifest": AssetManifest.PATH, "error": ""}
	var i := 0
	while i < args.size():
		var parts := args[i].split("=", true, 1)
		if args[i] == "--worn":
			options.worn = true
		elif parts[0] in ["--only", "--manifest"]:
			if parts.size() == 1:
				i += 1
				if i >= args.size():
					options.error = "%s needs a value" % parts[0]
					return options
			var value := parts[1] if parts.size() == 2 else args[i]
			if parts[0] == "--only":
				options.only.append(value)
			else:
				options.manifest = value
		else:
			options.error = "unknown argument %s (expected --only ID or --worn)" % args[i]
			return options
		i += 1
	if options.only.is_empty() and not options.worn:
		options.error = "name the assets to check with --only ID, or --worn for everything worn on the base body"
	return options


## The kind of asset the generated file [param path] is the main file of, or ""
## when it is part of another or has no check.
static func kind_of(path: String, entry: Dictionary) -> String:
	var folder := path.get_base_dir()
	var parent := folder.get_file()
	match path.get_extension():
		"glb":
			if folder.get_base_dir().ends_with("/assets/generated"):
				return "generated"
			if path.ends_with("/assets/characters/base_body/base_body.glb"):
				return "base_body"
			if folder.ends_with("/assets/" + parent):
				return {"gear": "gear", "hair": "hair", "mossbrook_props": "prop", "mossbrook_items": "item"}.get(parent, "")
		"scn":
			return "tree" if folder.ends_with("/assets/trees") else "farm_thing" if folder.ends_with("/assets/farm") else ""
		"png":
			if folder.ends_with("/assets/trees/textures") or entry.get("tool") == TEXTURE_TOOL:
				return "tree_texture"
			if parent == "icons" and not path.ends_with("_mask.png"):
				return "icon"
			if parent == "mossbrook_portraits":
				return "portrait"
		"webp":
			if folder.ends_with("/assets/trees/textures"):
				return "tree_texture"
			if folder.contains("/assets/ground") and path.ends_with("_albedo.webp"):
				return "ground_texture"
	return ""


## The files of [param assets] (the manifest's) to check for [param options],
## as {"files": {path: kind}, "errors"}.
static func select(assets: Dictionary, options: Dictionary) -> Dictionary:
	var result := {"files": {}, "errors": [] as Array[String]}
	var kinds := {}
	for path: String in assets:
		kinds[path] = kind_of(path, assets[path])
		if options.worn and kinds[path] in WORN:
			result.files[path] = kinds[path]
	for target: String in options.only:
		var named := assets.keys().filter(func(path: String) -> bool:
			return target in [path, path.get_file().get_basename(), assets[path].get("id", "")])
		var checked := named.filter(func(path: String) -> bool: return kinds[path] != "")
		for path: String in checked:
			result.files[path] = kinds[path]
		if named.is_empty():
			result.errors.append("no asset \"%s\" in the manifest" % target)
		elif checked.is_empty():
			result.errors.append("%s has no check: it is not a kind this tool measures, or part of another asset" % target)
	return result


func _run(options: Dictionary) -> void:
	var manifest: RefCounted = AssetManifest.open(options.manifest)
	var selected := select(manifest.assets, options)
	if not selected.errors.is_empty():
		for error: String in selected.errors:
			printerr("%s: %s" % [PROG, error])
		quit(2)
		return
	var failed := 0
	for path: String in selected.files:
		var report := Checks.Report.new()
		await check(path, selected.files[path], manifest.assets[path], root, report)
		print("%s: %s (%s): %s" % [PROG, path.trim_prefix("res://"), selected.files[path],
				"%d problem(s)" % report.problems.size() if not report.problems.is_empty() else "ok"])
		for note in report.notes:
			print("    " + note)
		for problem in report.problems:
			print("    PROBLEM: " + problem)
		failed += int(not report.problems.is_empty())
	print("%s: %s: %d of %d assets have problems" % [PROG, "FAILED" if failed > 0 else "PASSED", failed,
			selected.files.size()])
	quit(1 if failed > 0 else 0)


## Checks the asset whose main file is [param path], of [param kind]
## ([method kind_of]), listed as [param entry]. Await it.
static func check(path: String, kind: String, entry: Dictionary, stage: Node, report: Checks.Report) -> void:
	if not report.expect(FileAccess.file_exists(path), "%s does not exist" % path):
		return
	var id := path.get_file().get_basename()
	var sidecar: Variant = Checks.read_json(path.get_basename() + ".json")
	match kind:
		"gear":
			await Checks.gear(GearPiece.from_dict(sidecar, path.get_base_dir() + "/"), sidecar, stage, report, chest_pieces())
		"hair":
			Checks.hair(HairStyle.from_dict(sidecar, path.get_base_dir() + "/"), sidecar, chest_pieces(), stage, report)
			Checks.quantized(Checks.glb_json(path), report)
		"generated":
			Checks.generated(path, entry, report)
		"base_body":
			Checks.base_body(Checks.glb_json(path), report)
		"prop", "farm_thing", "item", "tree":
			var model := Checks.load_model(path)
			if report.expect(model != null, "it does not load"):
				if kind == "prop":
					Checks.prop(model, report, id.begins_with("bush"))
				elif kind == "farm_thing":
					# The feet of what stands on uneven ground reach into it a little.
					Checks.prop(model, report, true, Checks.SLIVER)
				elif kind == "item":
					Checks.item(model, report)
				else:
					var species := GenerateTrees.species_data(GenerateTrees.DATA_DIR + id + ".json")
					if report.expect(species.errors.is_empty(), "\n".join(species.errors)):
						Checks.tree(model, species.data, report)
				model.free()
		"tree_texture":
			var import := ConfigFile.new()
			if report.expect(import.load(path + ".import") == OK, "it is not imported"):
				Checks.tree_texture(import, Checks.batch_asset(entry).get("finish") == "cut_out" if entry.has("batch") \
						else id.ends_with("_leaves"), report)
		"ground_texture":
			var normal := _image(path.replace("_albedo.", "_normal."))
			var albedo := _image(path)
			if report.expect(albedo != null and normal != null, "it does not load, or its normal tile"):
				Checks.ground_texture(albedo, normal, report)
		"icon", "portrait":
			var image := _image(path)
			if report.expect(image != null, "it does not load") and kind == "portrait":
				Checks.portrait(image, report)
			elif image != null:
				var mask := path.get_basename() + "_mask.png"
				# The lantern is a gear piece without tints.
				var tinted := path.contains("/assets/gear/") and GearPiece.find(path.get_file().get_basename()).kind != "hung"
				Checks.icon(image, _image(mask), tinted, report)


## The imported picture at [param path], or null when there is none.
static func _image(path: String) -> Image:
	return (load(path) as Texture2D).get_image() if ResourceLoader.exists(path) else null


## The chest pieces in assets/gear/, which hair must lie on and underwear must stay under.
static func chest_pieces() -> Array[GearPiece]:
	var found: Array[GearPiece] = []
	for id in GearPiece.ids():
		if GearPiece.find(id).slot == "chest":
			found.append(GearPiece.find(id))
	return found
