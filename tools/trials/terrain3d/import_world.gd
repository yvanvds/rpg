extends SceneTree
## Turns the raw files of make_world.py into Terrain3D's own (#247), without
## the editor and without a GPU:
##
##     godot --headless -s import_world.gd -- <raw world> <textures> <out>
##
## It also paints and cuts a hole with the API's setters, saves, loads again
## and checks that everything came back, and tries the other import formats.

const T := preload("trial.gd")


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0].path_join("world.json")))
	var out := args[2]
	DirAccess.make_dir_recursive_absolute(out)
	for file in DirAccess.get_files_at(out):
		DirAccess.remove_absolute(out.path_join(file))
	var start := Time.get_ticks_msec()
	T.make_assets(args[1]).save(out.path_join("assets.res"))
	var result := {"textures_s": _since(start)}

	var terrain := T.make_terrain(root, world.spacing)
	terrain.change_region_size(int(world.region_size))
	start = Time.get_ticks_msec()
	for file in DirAccess.get_files_at(args[0]):
		if file.ends_with(".raw"):
			terrain.data.add_region(_read_region(args[0].path_join(file), int(world.region_size), world.spacing), false)
	terrain.data.update_maps(Terrain3DRegion.TYPE_MAX, true, true)
	result["build_regions_s"] = _since(start)
	result["regions"] = terrain.data.get_region_count()
	start = Time.get_ticks_msec()
	terrain.data.save_directory(out)
	result["save_s"] = _since(start)
	result["heights"] = str(terrain.data.get_height_range())
	result["setters"] = _try_setters(terrain, out)
	result["import_images"] = _try_import_images(args[0], world, out.get_base_dir())
	var bytes := 0
	for file in DirAccess.get_files_at(out):
		if file.begins_with("terrain3d"):
			bytes += FileAccess.get_file_as_bytes(out.path_join(file)).size()
	result["disk_mb"] = bytes / 1048576.0
	T.report("import", result)
	quit()


func _since(start: int) -> float:
	return (Time.get_ticks_msec() - start) / 1000.0


func _read_region(path: String, size: int, spacing: float) -> Terrain3DRegion:
	var bytes := FileAccess.get_file_as_bytes(path)
	var plane := size * size * 4
	var parts := path.get_file().get_basename().split("_")
	var region := Terrain3DRegion.new()
	region.location = Vector2i(int(parts[0]), int(parts[1]))
	region.region_size = size
	region.vertex_spacing = spacing
	region.height_map = Image.create_from_data(size, size, false, Image.FORMAT_RF, bytes.slice(0, plane))
	region.control_map = Image.create_from_data(size, size, false, Image.FORMAT_RF, bytes.slice(plane, 2 * plane))
	region.color_map = Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, bytes.slice(2 * plane))
	region.calc_height_range()
	region.modified = true
	return region


## Painting, levelling and a hole, 10 x 10 m, through the setters; then saved
## and loaded into a second terrain.
func _try_setters(terrain: Terrain3D, out: String) -> Dictionary:
	var data := terrain.data
	var corner := T.HOLE
	var spacing := terrain.vertex_spacing
	var start := Time.get_ticks_usec()
	var cells := 0
	var x := 0.0
	while x <= 10.0:
		var z := 0.0
		while z <= 10.0:
			var at := corner + Vector3(x, 0, z)
			data.set_height(at, 80.0)
			data.set_control_base_id(at, 3)
			data.set_control_blend(at, 0.0)
			data.set_control_hole(at, x > 2.0 and x < 8.0 and z > 2.0 and z < 8.0)
			cells += 1
			z += spacing
		x += spacing
	data.update_maps(Terrain3DRegion.TYPE_MAX, true, false)
	var took := (Time.get_ticks_usec() - start) / 1000.0
	var region_at := data.get_region_location(corner)
	data.set_region_modified(region_at, true)
	data.save_region(region_at, out)
	var again := T.make_terrain(root, spacing)
	again.data.load_directory(out)
	var checks := {
		"cells": cells, "ms": took,
		"height_at_edge": again.data.get_height(corner),
		"height_in_hole": str(again.data.get_height(corner + Vector3(5, 0, 5))),
		"surface_height_in_hole": str(again.data.get_surface_height(corner + Vector3(5, 0, 5))),
		"texture_at_edge": str(again.data.get_texture_id(corner)),
		"regions_loaded": again.data.get_region_count(),
	}
	again.queue_free()
	return checks


## Terrain3D's own import, of one region written as exr and as r16.
func _try_import_images(raw: String, world: Dictionary, scratch: String) -> Dictionary:
	var region := _read_region(raw.path_join("-1_-1.raw"), int(world.region_size), world.spacing)
	var size := region.region_size
	var span := region.height_range
	region.height_map.save_exr(scratch.path_join("one.exr"), true)
	var r16 := PackedByteArray()
	r16.resize(size * size * 2)
	for i in size * size:
		var h := region.height_map.get_pixel(i % size, i / size).r
		r16.encode_u16(i * 2, roundi((h - span.x) / (span.y - span.x) * 65535.0))
	var file := FileAccess.open(scratch.path_join("one.r16"), FileAccess.WRITE)
	file.store_buffer(r16)
	file.close()
	var found := {"range_m": span.y - span.x}
	for format: String in ["exr", "r16"]:
		var terrain := T.make_terrain(root, world.spacing)
		terrain.change_region_size(size)
		var image: Image = Terrain3DUtil.load_image(scratch.path_join("one." + format),
				ResourceLoader.CACHE_MODE_IGNORE, span, Vector2i(size, size))
		var corner: Vector3 = Vector3(-size, 0, -size) * float(world.spacing)
		terrain.data.import_images([image, null, null], corner, 0.0, 1.0)
		var worst := 0.0
		for i in range(0, size * size, 37):
			var at := corner + Vector3(i % size, 0, i / size) * float(world.spacing)
			worst = maxf(worst, absf(terrain.data.get_height(at) - region.height_map.get_pixel(i % size, i / size).r))
		found[format + "_worst_error_m"] = worst
		terrain.queue_free()
	return found
