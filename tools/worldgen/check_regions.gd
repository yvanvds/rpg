extends SceneTree
## Checks the regions that build_regions.py built, by hand (#267;
## docs/design/world-building.md, "The ground's regions"):
##
##     godot --headless -s tools/worldgen/check_regions.gd
##     godot --headless -s tools/worldgen/check_regions.gd -- --world DIR
##
## The built world is output: no gate and no CI run builds or measures it. This
## loads the regions as the game does, beside the detailed ground they were made
## from, and checks that
##
## - they are of that ground, and their textures are the game's;
## - every place that is not deep sea has a region, and no deep sea has one;
## - Terrain3DData.get_surface_height() is within [constant OFF] of the ground, at every
##   [constant EVERY]th vertex each way.
##
## It also prints how much of the land has which texture, and what lies on the
## steep part of it. It exits 0 when all is well, 1 when something is wrong (a
## line for each problem), and 2 when there are no built regions.

const BuiltRegions := preload("res://tools/worldgen/built_regions.gd")
const OFF := 0.01
## With no factor in common with the size of a region, so that it comes by every
## row and column.
const EVERY := 5
const STEEP := 45.0

var _problems := PackedStringArray()


func _init() -> void:
	# The terrain reads its regions once the tree is running.
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var world := BuiltRegions.WORLD
	if args.size() == 2 and args[0] == "--world":
		world = args[1]
	elif not args.is_empty():
		printerr("check_regions.gd: usage: -- [--world DIR]")
		quit(2)
		return
	var facts := BuiltRegions.facts(world)
	var ground := BuiltRegions.read_json(world.path_join("ground/ground.json"))
	if facts.is_empty() or ground.is_empty():
		printerr("check_regions.gd: no built regions in %s (run build_regions.py first)" % world)
		quit(2)
		return
	_check(world, facts, ground)
	for problem in _problems:
		printerr("check_regions.gd: " + problem)
	print("check_regions.gd: %s: %d regions, %d problems" % ["PASSED" if _problems.is_empty() else "FAILED", facts.regions, _problems.size()])
	quit(0 if _problems.is_empty() else 1)


func _check(world: String, facts: Dictionary, ground: Dictionary) -> void:
	if facts.ground != ground.input:
		_problems.append("they were made from an earlier ground: build them again")
	var terrain := BuiltRegions.open(world)
	root.add_child(terrain)
	terrain.set_clipmap_target(terrain)
	var names := terrain.assets.texture_list.map(func(texture: Terrain3DTextureAsset) -> String: return texture.name)
	if names != facts.textures:
		_problems.append("their textures are %s, and the game's %s" % [facts.textures, names])
		return
	if terrain.data.get_region_count() != facts.regions:
		_problems.append("there are %d regions, not %d" % [terrain.data.get_region_count(), facts.regions])

	var spacing: float = facts.spacing
	var size := int(facts.region_size)
	var step := roundi(ground.tile / spacing)  # Vertices along a tile, less its last.
	var across := roundi(ground.size / ground.tile)
	var land := PackedInt64Array()
	land.resize(names.size())
	var steep := land.duplicate()
	var worst := 0.0
	var checked := 0
	for row in across:
		for column in across:
			var name := "x%dz%d" % [column, row]
			var heights := _heights(world.path_join("ground/height_%s.npy" % name))
			if heights.size() != (step + 1) * (step + 1):
				_problems.append("tile %s of the ground is not whole" % name)
				continue
			var first := Vector2i(column, row) * step - Vector2i.ONE * (across * step / 2)
			_check_regions(terrain, name, heights, first, step, size, facts.sea_level + facts.deep)
			for z in range(posmod(-first.y, EVERY), step, EVERY):
				for x in range(posmod(-first.x, EVERY), step, EVERY):
					var at := Vector3((first.x + x) * spacing, 0, (first.y + z) * spacing)
					if not terrain.data.has_regionp(at):
						continue
					var height := heights[z * (step + 1) + x]
					var off := absf(terrain.data.get_surface_height(at) - height)
					checked += 1
					# Not a number, in a hole, is worse than anything.
					if not off <= worst:
						worst = off
					if height > facts.sea_level:
						var texture := terrain.data.get_control_base_id(at)
						land[texture] += 1
						if terrain.data.get_normal(at).y < cos(deg_to_rad(STEEP)):
							steep[texture] += 1
	if not worst <= OFF:
		_problems.append("their height is up to %.3f m off from the ground" % worst)
	print("Heights: at most %.4f m off, at %d vertices." % [worst, checked])
	print("The land: %s." % _shares(names, land))
	print("Where it is steeper than %d degrees: %s." % [STEEP, _shares(names, steep)])


## Whether the regions of a tile are there, but for those of deep sea. [param first] is
## the tile's first vertex.
func _check_regions(terrain: Terrain3D, tile: String, heights: PackedFloat32Array, first: Vector2i, step: int, size: int, deep: float) -> void:
	var image := Image.create_from_data(step + 1, step + 1, false, Image.FORMAT_RF, heights.to_byte_array())
	for z in range(0, step, size):
		for x in range(0, step, size):
			var highest := Terrain3DUtil.get_min_max(image.get_region(Rect2i(x, z, size, size))).y
			var place := (first + Vector2i(x, z)) / size
			if terrain.data.has_region(place) != (highest >= deep):
				_problems.append("region %s, in tile %s, %s, and its highest ground is at %.1f m" % [place, tile,
						"is missing" if highest >= deep else "is there", highest])


static func _shares(names: Array, counts: PackedInt64Array) -> String:
	var all := 0
	for count in counts:
		all += count
	var parts := PackedStringArray()
	for i in names.size():
		parts.append("%s %.1f%%" % [names[i], 100.0 * counts[i] / maxi(all, 1)])
	return ", ".join(parts)


## The heights of a tile. A .npy file is a header, whose length is at byte 8, and
## then the raw values.
static func _heights(path: String) -> PackedFloat32Array:
	var bytes := FileAccess.get_file_as_bytes(path)
	return bytes.slice(10 + bytes.decode_u16(8)).to_float32_array() if bytes.size() > 10 else PackedFloat32Array()
