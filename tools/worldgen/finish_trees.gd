extends SceneTree
## Writes the trees of the forests (#408; docs/design/world-building.md, "The trees") out of the raw ones of build_trees.py,
## which runs this:
##
##     godot --headless -s tools/worldgen/finish_trees.gd -- <raw folder> <out folder>
##
## It sinks each tree as far into a slope as its foot is wide, and gives it the colour of its leaves ([LeafPalette]) and how light
## its bark is ([ProceduralTree]), by its place. [TreeField] reads what it writes. It prints FINISHED at the end, when all went well.

## The numbers of a raw tree: x, height, z, turn, width, height, slope and a chance.
const RAW := 8
## Metres along a place in the map of the crowns, or more, so that it is not larger than [constant CANOPY_MOST].
const CANOPY_CELL := 4.0
const CANOPY_MOST := 2048
## How much of the sky a crown covers over its middle, and how high a tree is of which it is that much.
const COVERS := 0.85
const COVERS_FROM := 12.0
## Metres: what is lower is no roof.
const COVERS_NOT_BELOW := 2.5
## How much of what stands in the ground on level land still does so on the lower side of a slope.
const STAYS := 0.3


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var problem := _run(args[0], args[1]) if args.size() == 2 else "usage: -- <raw folder> <out folder>"
	if not problem.is_empty():
		printerr("finish_trees.gd: " + problem)
	quit(0 if problem.is_empty() else 1)


## Returns what went wrong, or "".
func _run(raw: String, out: String) -> String:
	var facts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(raw.path_join("trees.json")))
	var bytes := FileAccess.get_file_as_bytes(raw.path_join("trees.raw"))
	var squares := int(facts.squares)
	var count := int(facts.count)
	if bytes.size() != 4 * (squares * TreeField.ROW + count * RAW):
		return "trees.raw is not whole"
	var table := bytes.slice(0, 4 * squares * TreeField.ROW).to_int32_array()
	var trees := bytes.slice(4 * squares * TreeField.ROW).to_float32_array()
	# Of each kind: how wide its foot is, how deep it stands in level ground, and how light its bark can be.
	var feet: Array[Vector2] = []
	var barks: Array[Vector2] = []
	# How far its crown reaches, and how high it is.
	var crowns: Array[Vector2] = []
	var coloured: Array[bool] = []
	for id: String in facts.kinds:
		var tree: ProceduralTree = (load(TreeField.TREES % id) as PackedScene).instantiate()
		feet.append(_foot(tree))
		barks.append(tree.bark_brightness)
		coloured.append(tree.takes_leaf_palette)
		var box: AABB = TreeField.meshes_of(tree)[0].get_aabb()
		crowns.append(Vector2(minf(box.size.x, box.size.z) / 2.0, box.end.y))
		tree.free()
	var palettes: Array[LeafPalette] = []
	for forest: Dictionary in facts.forests:
		palettes.append(LeafPalette.named(forest.palette))
		if palettes[-1] == null:
			return "there is no palette %s" % forest.palette
	var parts: Array[PackedFloat32Array] = []
	parts.resize(squares)
	var work := func(row: int) -> void:
		var about := table.slice(row * TreeField.ROW, (row + 1) * TreeField.ROW)
		parts[row] = _finished(trees.slice(about[4] * RAW, (about[4] + about[5]) * RAW), feet[about[2]], barks[about[2]],
				palettes[about[3]] if coloured[about[2]] else null)
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(work, squares))
	var all := PackedFloat32Array()
	for part in parts:
		all.append_array(part)
	var file := FileAccess.open(out.path_join("trees.bin"), FileAccess.WRITE)
	if file == null or not (file.store_buffer(table.to_byte_array()) and file.store_buffer(all.to_byte_array())):
		return "it could not write trees.bin"
	file.close()
	facts.canopy = _canopy(table, all, crowns, out.path_join("canopy.bin"))
	if facts.canopy.is_empty():
		return "it could not write canopy.bin"
	file = FileAccess.open(out.path_join("trees.json"), FileAccess.WRITE)
	if file == null or not file.store_string(JSON.stringify(facts, " ", false) + "\n"):
		return "it could not write trees.json"
	file.close()
	print("FINISHED %d trees" % count)
	return ""


## The [constant TreeField.NUMBERS] of each of some trees of one kind.
func _finished(trees: PackedFloat32Array, foot: Vector2, bark: Vector2, palette: LeafPalette) -> PackedFloat32Array:
	var found := PackedFloat32Array()
	for i in range(0, trees.size(), RAW):
		var place := Vector3(trees[i], trees[i + 1], trees[i + 2])
		# None is as the texture of the kind has them.
		var leaves := LeafPalette.for_shader(palette.color_at(place)) if palette != null else Vector3.ZERO
		var wide := trees[i + 4]
		var high := trees[i + 5]
		place.y -= maxf(wide * foot.x * trees[i + 6] - high * foot.y * (1.0 - STAYS), 0.0)
		found.append_array([place.x, place.y, place.z, trees[i + 3], wide, high, ProceduralTree.brightness_at(place, bark), trees[i + 7],
				leaves.x, leaves.y, leaves.z, 0.0])
	return found


## Writes how much of the sky the crowns cover, 0 to 1, and how high above the sea they reach (two 16-bit floats for each place, row by row
## from the north), and returns where the map lies: x, z, cell, columns and rows. Empty if it can't.
static func _canopy(table: PackedInt32Array, trees: PackedFloat32Array, crowns: Array[Vector2], path: String) -> Dictionary:
	var first := Vector2.INF
	var last := -Vector2.INF
	for i in range(0, trees.size(), TreeField.NUMBERS):
		var at := Vector2(trees[i], trees[i + 2])
		first = first.min(at)
		last = last.max(at)
	if trees.is_empty():
		first = Vector2.ZERO
		last = Vector2.ZERO
	first -= Vector2.ONE * 24.0
	last += Vector2.ONE * 24.0
	var cell := maxf(CANOPY_CELL, ceilf(maxf(last.x - first.x, last.y - first.y) / CANOPY_MOST))
	var size := Vector2i(((last - first) / cell).ceil())
	var open := PackedFloat32Array()
	open.resize(size.x * size.y)
	open.fill(1.0)
	var tops := PackedFloat32Array()
	tops.resize(size.x * size.y)
	for square in range(0, table.size(), TreeField.ROW):
		var crown := crowns[table[square + 2]]
		if crown.y < COVERS_NOT_BELOW:
			continue
		for tree in range(table[square + 4], table[square + 4] + table[square + 5]):
			var i := tree * TreeField.NUMBERS
			var at := (Vector2(trees[i], trees[i + 2]) - first) / cell - Vector2.ONE * 0.5
			# As the map is no finer than this, a crown reaches a little farther in it.
			var reach := crown.x * trees[i + 4] / cell + 0.5
			var covers := COVERS * minf(crown.y * trees[i + 5] / COVERS_FROM, 1.0)
			var top := trees[i + 1] + crown.y * trees[i + 5]
			for row in range(maxi(ceili(at.y - reach), 0), mini(floori(at.y + reach), size.y - 1) + 1):
				for column in range(maxi(ceili(at.x - reach), 0), mini(floori(at.x + reach), size.x - 1) + 1):
					var away := at.distance_to(Vector2(column, row)) / reach
					if away < 1.0:
						open[row * size.x + column] *= 1.0 - covers * (1.0 - away * away * away)
						tops[row * size.x + column] = maxf(tops[row * size.x + column], top)
	var bytes := PackedByteArray()
	bytes.resize(open.size() * 4)
	for row in size.y:
		for column in size.x:
			var cover := 0.0
			var top := 0.0
			var weight := 0.0
			# Softened, for light comes in from aside; and beyond the last crown its height goes on.
			for y in range(maxi(row - 1, 0), mini(row + 2, size.y)):
				for x in range(maxi(column - 1, 0), mini(column + 2, size.x)):
					var share := (1.0 if y == row else 0.5) * (1.0 if x == column else 0.5) / 4.0
					cover += share * (1.0 - open[y * size.x + x])
					if tops[y * size.x + x] != 0.0:
						top += share * tops[y * size.x + x]
						weight += share
			bytes.encode_half(4 * (row * size.x + column), cover)
			bytes.encode_half(4 * (row * size.x + column) + 2, top / weight if weight > 0.0 else 0.0)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null or not file.store_buffer(bytes):
		return {}
	file.close()
	return {"x": first.x, "z": first.y, "cell": cell, "columns": size.x, "rows": size.y}


## How far from its middle a tree comes out of the ground, and how deep it goes into it.
static func _foot(tree: Node3D) -> Vector2:
	var foot := Vector2.ZERO
	for shape: CollisionShape3D in tree.find_children("*", "CollisionShape3D", true, false):
		for corner in (shape.shape as ConcavePolygonShape3D).get_faces():
			foot.y = maxf(foot.y, -corner.y)
			if corner.y < 0.1:
				foot.x = maxf(foot.x, Vector2(corner.x, corner.z).length())
	return foot
