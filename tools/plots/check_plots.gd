extends SceneTree
## Measures the plots of data/plots/ by hand, after a change to them (#495; docs/design/plots.md, "To check one"): what stands in a wall, before a door or in something else, what floats or sinks in on a slope, and what each
## costs. Ends with 1 when something is wrong.
##
##     godot --headless -s tools/plots/check_plots.gd                              # all
##     godot --headless -s tools/plots/check_plots.gd -- --only brindle --slope 8  # one, on steeper land
##     godot --headless -s tools/plots/check_plots.gd -- --number                 # first writes dice for what has none yet, which changes no look

const PlotBuilder := preload("res://tools/plots/plot_builder.gd")
const PlotDice := preload("res://tools/plots/plot_dice.gd")
const PlotEdges := preload("res://tools/plots/plot_edges.gd")
const PlotHand := preload("res://tools/plots/plot_hand.gd")
const HousePlan := preload("res://tools/houses/house_plan.gd")
const HOUSE := "res://assets/houses/%s.scn"
## Metres that something may be over the ground at a corner of its foot, more than its feet reach into that; and how far it may be in it.
const FLOATS := 0.06
const SINKS := 0.2
## How near to where something leans there has to be what it leans on, before it or behind.
const LEANS := 0.2
## Room before a door, and how much two things may be in each other.
const BEFORE_DOOR := 0.95
const IN_OTHER := 0.06
## What hangs on the wall before a door is at least so high over its sill: the tallest elf, 2.44 m, walks in under it.
const HEAD_ROOM := 2.5
## A deck may lie before a door, and be this much higher than its sill: one steps up. A door that opens outwards has to go over it.
const STEPS_UP := 0.3
const SWINGS_OVER := 0.05
## Nothing of a plot is higher than this, or lower, in metres from its middle.
const FAR_UP := 100.0
## Metres of an edge that may be as straight as a ruler. A string goes straight from stick to stick.
const STRAIGHT := 6.0
## A place that a plot names is this far from the rooms of the house: a wall is between them, and who is sent there is so wide.
const FROM_ROOM := 0.6
## A tree that stands nearer to a room than a wall is thick stands in that wall. And its boughs may come so far over the edge of a room, because walls are crooked.
const WALL := HousePlan.WALL
const BOUGHS_IN := 0.1
## A corner of the described outline this near to a right one, in degrees, with both sides this near to an axis, was drawn on squared paper.
const RIGHT := 5.0


func _init() -> void:
	var only := PackedStringArray()
	var slope := 6.0
	var arguments := Array(OS.get_cmdline_user_args())
	var gives_numbers := "--number" in arguments
	arguments.erase("--number")
	for i in range(0, arguments.size() - 1, 2):
		if arguments[i] == "--only":
			only.append(arguments[i + 1])
		elif arguments[i] == "--slope":
			slope = arguments[i + 1].to_float()
	var is_wrong := false
	for id in only if not only.is_empty() else PlotBuilder.all_of():
		if gives_numbers:
			print("%s: %d got dice" % [id, number(PlotBuilder.DATA % id)])
		var plot := PlotBuilder.read(id)
		var found := measure(plot, slope)
		found[1].append_array(PlotDice.wrong_in(plot))
		print("%s: %s" % [id, found[0]])
		for problem: String in found[1]:
			print("    ", problem)
			is_wrong = true
	quit(1 if is_wrong else 0)


## Gives all in the plot of the file [param path] that has no dice the ones that it is built with without them, and returns how many that are.
static func number(path: String) -> int:
	var text := FileAccess.get_file_as_string(path)
	var plot: Variant = JSON.parse_string(text)
	if not plot is Dictionary:
		return 0
	var dice := PlotDice.missing_in(plot)
	if not dice.is_empty():
		FileAccess.open(path, FileAccess.WRITE).store_string(PlotDice.written_in(text, dice))
	return dice.size()


## [what it costs, what is wrong] of [param plot], on land that falls [param slope] degrees to the front and the right.
static func measure(plot: Dictionary, slope: float) -> Array:
	var falls := tan(deg_to_rad(slope))
	var ground := func(at: Vector2) -> float: return _over_lake(plot, at, -(0.35 * at.x + 0.94 * at.y) * falls)
	if plot.has("lake"):
		plot = plot.merged({"water": plot.lake.level})
	# At a shore the slope may come under the water where the land there doesn't.
	var is_all_lake: bool = plot.has("lake") and not plot.lake.has("from")
	var of: String = plot.get("house", plot.get("household", ""))
	# A plot may have none (#498).
	var house: House = (load(HOUSE % of) as PackedScene).instantiate() if of != "none" else null
	var builder := PlotBuilder.new()
	var made := builder.build(plot, house, ground)
	if made == null:
		if house != null:
			house.free()
		return ["", Array(builder.problems)]
	var problems := Array(builder.problems)
	var things := builder.placed.filter(func(one: Dictionary) -> bool: return one.has("foot"))
	for one in things:
		if not one.borne:
			problems.append_array(_how_it_stands(one, builder.floor_at, builder.floor_at.bind(0.0)))
			if is_all_lake and one.at.origin.y < float(plot.water) - FLOATS and one.thing != "lantern_post":
				problems.append("%s at %s stands in the lake" % [one.thing, _where(one)])
	for door in house.doors() if house != null else []:
		if "" in door.leads and door.position.y < 1.5:
			var out := door.way * (1.0 if door.leads[1] == "" else -1.0)
			var at := door.position + door.basis * Vector3(door.size.x / 2.0, 0, 0) + out * BEFORE_DOOR / 2.0
			var free := AABB(at - Vector3(0.4, 0, 0.4), Vector3(0.8, 1.9, 0.8))
			for one in builder.placed:
				if one.solids.any(func(solid: Dictionary) -> bool: return not _is_floor(one, solid, door.position.y + STEPS_UP) and _flat(_box(one, solid)).intersects(_flat(free))):
					problems.append("%s stands before the door of %s" % [one.thing, " and ".join(door.leads)])
			# What a wall bears is not solid (#574).
			var way_in := AABB(free.position, Vector3(free.size.x, HEAD_ROOM, free.size.z))
			for one in things:
				if PlotEdges.THINGS[one.thing] == "wall" and ((one.at as Transform3D) * (one.seen as AABB)).intersects(way_in):
					problems.append("%s at %s hangs in the way of the door of %s" % [one.thing, _where(one), " and ".join(door.leads)])
			if door.leads[1] != "":
				continue
			# One that opens to the outside (#542) needs its room there.
			var swings := AABB(door.position + (door.get_node(^"Use") as Node3D).position, Vector3(0, 1.9, 0)).grow(door.size.x / 2.0)
			swings.position += out * (door.size.x / 2.0 + 0.1)
			for one in builder.placed:
				if one.solids.any(func(solid: Dictionary) -> bool: return not _is_floor(one, solid, door.position.y + SWINGS_OVER) and _flat(_box(one, solid)).intersects(_flat(swings))):
					problems.append("%s is in the way of the door of %s, that opens outwards" % [one.thing, door.leads[0]])
	for one in things:
		if house != null and not one.borne and one.solids.any(func(solid: Dictionary) -> bool: return _is_in(house, _flat(_box(one, solid)).get_center())):
			problems.append("%s at %s is in the house" % [one.thing, _where(one)])
	problems.append_array(_trees_in(builder.placed, house) if house != null else [])
	for place: String in plot.get("stands", {}) if house != null else {}:
		if _is_in(house, _point(plot.stands[place]), FROM_ROOM):
			problems.append("the place %s at %s is in the house" % [place, plot.stands[place]])
	for i in things.size():
		for k in i:
			if _is_in_other(things[i], things[k]):
				problems.append("%s at %s and %s at %s are in each other" % [things[i].thing, _where(things[i]), things[k].thing, _where(things[k])])
	for one in things:
		for edge in builder.placed:
			if edge.thing == "edge" and not one.borne and one.solids.any(func(solid: Dictionary) -> bool: return _is_on(edge.line, one, solid)):
				problems.append("%s at %s stands in the %s" % [one.thing, _where(one), edge.kind])
				break
	problems.append_array(_leans_on_nothing(builder.placed, house))
	problems.append_array(_too_neat(plot, builder.placed))
	var count := 0
	for node: MeshInstance3D in made.find_children("*", "MeshInstance3D", true, true):
		for i in node.mesh.get_surface_count():
			count += (node.mesh as ArrayMesh).surface_get_array_index_len(i) / 3
	var plants := made.plants.reduce(func(sum: int, kind: Dictionary) -> int: return sum + kind.places.size() / 5, 0) as int
	var costs := "%d triangles, %d plants, %d things, %.0f x %.0f m" % [count, plants, things.size(), made.reaches.size.x, made.reaches.size.y]
	made.free()
	if house != null:
		house.free()
	return [costs, problems]


## How high it is at [param at], where the land is [param land] high: lower in the lake, if there is one, as in the scene in which one looks at a plot.
static func _over_lake(plot: Dictionary, at: Vector2, land: float) -> float:
	var lake: Dictionary = plot.get("lake", {})
	if lake.is_empty() or not lake.has("from"):
		return lake.get("bed", land)
	var from := _point(lake.from)
	var falls := _point(lake.to) - from
	return lerpf(land, lake.bed, smoothstep(0.0, 1.0, (at - from).dot(falls) / falls.length_squared()))


## What leans, and has nothing behind it there (#545).
static func _leans_on_nothing(placed: Array, house: House) -> Array:
	var problems := []
	var walls := PackedVector3Array()
	for node: MeshInstance3D in house.find_children("*", "MeshInstance3D", true, false) if house != null else []:
		if node.mesh == null:
			# What is painted on it ([HandWords]) is made in the world.
			continue
		var there := node.transform
		var over := node.get_parent()
		while over != house:
			there = (over as Node3D).transform * there if over is Node3D else there
			over = over.get_parent()
		walls.append_array(there * node.mesh.get_faces())
	var wall := TriangleMesh.new()
	if not walls.is_empty():
		wall.create_from_faces(walls)
	for one: Dictionary in placed:
		for part: PackedVector3Array in one.get("leaning", []):
			var way: Vector3 = -(one.at.basis.z * Vector3(1, 0, 1)).normalized() * LEANS
			var is_held := false
			for i in 9:
				var at: Vector3 = one.at * part[0].lerp(part[1], i / 8.0)
				is_held = is_held or not walls.is_empty() and not wall.intersect_segment(at - way, at + way).is_empty()
				for other: Dictionary in placed:
					is_held = is_held or not is_same(other, one) and other.solids.any(func(solid: Dictionary) -> bool: return _box(other, solid).intersects_segment(at - way, at + way) != null)
					# The boughs of a tree.
					is_held = is_held or other.thing == "tree" and Vector2(at.x - other.at.origin.x, at.z - other.at.origin.z).length() < 1.0
			if not is_held:
				problems.append("%s at %s leans on nothing" % [one.thing, _where(one)])
	return problems


## What nobody would have made so who had no ruler (docs/design/art-direction.md, "Made by hand, not with a ruler").
static func _too_neat(plot: Dictionary, placed: Array) -> Array:
	var problems := []
	var stand := {}
	for one: Dictionary in placed:
		if one.thing == "edge":
			var straight := PlotHand.straightest(one.line)
			if one.kind != "string" and straight > STRAIGHT:
				problems.append("%.1f m of the %s are straight" % [straight, one.kind])
		elif one.has("foot") and not one.borne:
			stand.get_or_add(one.thing, PackedVector2Array()).append(Vector2(one.at.origin.x, one.at.origin.z))
	for thing: String in stand:
		var neat := PlotHand.too_neat(stand[thing])
		if neat != "":
			problems.append("the %d of %s stand %s" % [stand[thing].size(), thing, neat])
	for edge: Dictionary in plot.get("edge", []):
		for i in range(1, edge.line.size() - 1):
			var before := (_point(edge.line[i]) - _point(edge.line[i - 1])).angle()
			var after := (_point(edge.line[i + 1]) - _point(edge.line[i])).angle()
			var off := deg_to_rad(RIGHT)
			if absf(absf(angle_difference(before, after)) - PI / 2.0) < off and absf(angle_difference(before, snappedf(before, PI / 2.0))) < off:
				problems.append("the %s has a right angle at %s" % [edge.kind, edge.line[i]])
	return problems


## The trees that stand in [param house] or in its wall, and those of which a bough comes into a room, on any floor (#573). One may grow against a wall, and over a roof.
static func _trees_in(placed: Array, house: House) -> Array:
	var problems := []
	var rooms := house.rooms.map(func(room: Dictionary) -> AABB: return (room.box as AABB).grow(-BOUGHS_IN))
	for one: Dictionary in placed:
		if one.thing != "tree":
			continue
		var called := "%s at %s" % [one.tree, _where(one)]
		if _is_in(house, _flat_of(one.at.origin), WALL):
			problems.append("%s stands in the house or its wall" % called)
		var faces := _faces_near(one.node as Node3D)
		for i in rooms.size():
			if _comes_into(faces, one.at, rooms[i]):
				problems.append("the boughs of %s reach into %s" % [called, house.rooms[i].id])
	return problems


## The triangles of [param tree] as one sees it from near by, where it is in itself.
static func _faces_near(tree: Node3D) -> PackedVector3Array:
	var faces := PackedVector3Array()
	for node: MeshInstance3D in tree.find_children("*", "MeshInstance3D", true, false):
		if node.visibility_range_begin > 0.0:
			continue
		var there := node.transform
		var over := node.get_parent()
		while over != tree:
			there = (over as Node3D).transform * there if over is Node3D else there
			over = over.get_parent()
		faces.append_array(there * node.mesh.get_faces())
	return faces


## Whether any of the triangles [param faces], which stand [param at] there, is in [param room]: a bunch of leaves is a large one, and can have all its corners outside.
static func _comes_into(faces: PackedVector3Array, at: Transform3D, room: AABB) -> bool:
	var there := at * faces
	for i in range(0, there.size(), 3):
		var piece := there.slice(i, i + 3)
		if not AABB(piece[0], Vector3.ZERO).expand(piece[1]).expand(piece[2]).intersects(room):
			continue
		for axis in 3:
			for side: float in [-1.0, 1.0]:
				var out := Vector3.ZERO
				out[axis] = side
				if not piece.is_empty():
					piece = Geometry3D.clip_polygon(piece, Plane(out, (room.end if side > 0.0 else room.position)[axis] * side))
		if not piece.is_empty():
			return true
	return false


static func _point(of: Array) -> Vector2:
	return Vector2(of[0], of[1])


## By how it is turned, since of something as long as a stand the box round it is far larger than it is (#506); also of what was made standing and lies on its side.
static func _is_on(line: PackedVector2Array, one: Dictionary, solid: Dictionary) -> bool:
	var box := AABB(-solid.size / 2.0, solid.size)
	var from_world := ((one.at as Transform3D) * (solid.at as Transform3D)).affine_inverse()
	for place in line:
		if box.intersects_segment(from_world * Vector3(place.x, -FAR_UP, place.y), from_world * Vector3(place.x, FAR_UP, place.y)):
			return true
	return false


## Whether [param solid] is planks of a deck that are not above [param high]: its rail is no floor.
static func _is_floor(one: Dictionary, solid: Dictionary, high: float) -> bool:
	return one.thing in ["deck", "oak_threshold"] and _box(one, solid).end.y < high


## [param ground] is what the corners of its foot stand on. Those may stick out over the edge of a deck, but its middle may not: that stands on [param planks], which say how high it is without any room beside a deck.
static func _how_it_stands(one: Dictionary, ground: Callable, planks := Callable()) -> Array:
	var foot: Rect2 = one.foot
	if one.has("feet"):
		# Each of its feet was made as long as it has to be; but it has to reach.
		return one.feet.filter(func(at: Vector3) -> bool: return absf((one.at * at).y - float(ground.call(_flat_of(one.at * at)))) > FLOATS).map(func(at: Vector3) -> String: return "a foot of %s at %s, (%.1f, %.1f) from its middle, isn't on the ground" % [one.thing, _where(one), at.x, at.z])
	var most := -INF
	var least := INF
	for corner: Vector2 in [foot.position, foot.end, Vector2(foot.position.x, foot.end.y), Vector2(foot.end.x, foot.position.y), foot.get_center()]:
		var at: Vector3 = one.at * Vector3(corner.x, 0, corner.y)
		var on := planks if planks.is_valid() and corner == foot.get_center() else ground
		var over: float = at.y - on.call(Vector2(at.x, at.z))
		most = maxf(most, over)
		least = minf(least, over)
	if most > FLOATS - one.seen.position.y:
		return ["%s at %s is %.2f m over the ground" % [one.thing, _where(one), most]]
	return ["%s at %s is %.2f m in the ground" % [one.thing, _where(one), -least]] if least < -SINKS else []


static func _flat_of(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


static func _where(one: Dictionary) -> String:
	return "(%.1f, %.1f)" % [one.at.origin.x, one.at.origin.z]


static func _box(one: Dictionary, solid: Dictionary) -> AABB:
	return (one.at as Transform3D) * ((solid.at as Transform3D) * AABB(-solid.size / 2.0, solid.size))


static func _flat(box: AABB) -> Rect2:
	return Rect2(box.position.x, box.position.z, box.size.x, box.size.z)


## Whether [param at] is in a room of [param house] on the ground, or closer to one than [param by].
static func _is_in(house: House, at: Vector2, by := 0.0) -> bool:
	return house.rooms.any(func(room: Dictionary) -> bool: return room.box.position.y < 1.0 and room.box.end.y > 0.5 and _flat(room.box).grow(by).has_point(at))


## What is borne, and what stands under a roof on posts, may be in the box of the other.
static func _is_in_other(one: Dictionary, other: Dictionary) -> bool:
	if one.borne or other.borne:
		return false
	for a: Dictionary in one.solids:
		for b: Dictionary in other.solids:
			var shared := _box(one, a).intersection(_box(other, b))
			if minf(shared.size.x, minf(shared.size.y, shared.size.z)) > IN_OTHER and _share_ground(_outline(one, a), _outline(other, b)):
				return true
	return false


## Whether two outlines are more than IN_OTHER in each other.
static func _share_ground(one: PackedVector2Array, other: PackedVector2Array) -> bool:
	for a in Geometry2D.offset_polygon(one, -IN_OTHER / 2.0):
		for b in Geometry2D.offset_polygon(other, -IN_OTHER / 2.0):
			if not Geometry2D.intersect_polygons(a, b).is_empty():
				return true
	return false


## What [param solid] covers, seen from above: its box is larger, as soon as it is round or turned.
static func _outline(one: Dictionary, solid: Dictionary) -> PackedVector2Array:
	var there := (one.at as Transform3D) * (solid.at as Transform3D)
	var points := PackedVector2Array()
	var count := 16 if solid.get("round", false) else 4
	for i in count:
		var out := Vector2.from_angle(TAU * (i + 0.5) / count) * (0.5 if count > 4 else sqrt(0.5))
		for up: float in [-0.5, 0.5]:
			var at := there * (Vector3(out.x, up, out.y) * (solid.size as Vector3))
			points.append(Vector2(at.x, at.z))
	return Geometry2D.convex_hull(points)
