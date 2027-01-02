extends SceneTree
## Says how each thing on the plots looks, in numbers, and what of it differs from how it looked before (#581; docs/design/plots.md, "Each thing keeps its look"). tools/plots/compare_plots.py runs it, first on what was there
## before and then here:
##
##     godot --headless -s tools/plots/plot_looks.gd -- --write <file> [--also <file>] [--only ID]...
##     godot --headless -s tools/plots/plot_looks.gd -- --against <file> [--also <file>] [--only ID]...
##
## "--also" has the pieces of the common land of the towns, which are in no file of data/plots/. Ends with 1 when something has another look, and with 2 when a plot can't be built.

const PlotBuilder := preload("res://tools/plots/plot_builder.gd")
const PlotEdges := preload("res://tools/plots/plot_edges.gd")
const PlotStuff := preload("res://tools/plots/plot_stuff.gd")
const PlotGround := preload("res://tools/plots/plot_ground.gd")
const CheckPlots := preload("res://tools/plots/check_plots.gd")
const HOUSE := "res://assets/houses/%s.scn"
## One more whenever a look is written down otherwise: then compare_plots.py has what was there before written down by this script too, and not by its own.
const FORMAT := 1
## Metres between something and what may be it with another look. What is farther is gone there, and new here.
const NEAR := 3.0
## Of plants in a patch or along a row: this much of them stands as it did, or it looks otherwise. Something put among them takes the place of some.
const SAME_PLANTS := 0.7
## What is said of what is no word for itself: how far it leans, and its words, lamps, moving parts and what grows in it.
const CALLED := {"stands": "stance", "more": "things on it"}


func _init() -> void:
	var of := {"--write": "", "--against": "", "--also": ""}
	var only := PackedStringArray()
	var arguments := OS.get_cmdline_user_args()
	for i in range(0, arguments.size() - 1, 2):
		if of.has(arguments[i]):
			of[arguments[i]] = arguments[i + 1]
		elif arguments[i] == "--only":
			only.append(arguments[i + 1])
	var plots := {}
	for id in PlotBuilder.all_of():
		plots[id] = PlotBuilder.read(id)
	if not of["--also"].is_empty():
		plots.merge(JSON.parse_string(FileAccess.get_file_as_string(of["--also"])))
	var looks := {}
	var is_wrong := false
	for id: String in plots:
		if only.is_empty() or id in only:
			looks[id] = looks_of(plots[id], Looks.new())
			if looks[id].has("problem"):
				printerr("%s can't be built: %s" % [id, looks[id].problem])
				is_wrong = true
	if is_wrong:
		quit(2)
	elif not of["--write"].is_empty():
		FileAccess.open(of["--write"], FileAccess.WRITE).store_string(JSON.stringify({"format": FORMAT, "plots": looks}))
		quit()
	else:
		var before: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(of["--against"]))
		var found := differences(before.plots, looks)
		for line: String in found:
			print(line)
		print("no change of look on %d plots" % looks.size() if found.is_empty() else "%d changes of look" % found.size())
		quit(0 if found.is_empty() else 1)


## All on [param plot], on flat land: {"things": [{"kind", "at", and of how it looks: "shape", "size", "colour", "material", "stands", "more", or "plants"}]}, or {"problem"}.
static func looks_of(plot: Dictionary, looks: Looks) -> Dictionary:
	var ground := func(at: Vector2) -> float: return CheckPlots._over_lake(plot, at, 0.0)
	if plot.has("lake"):
		plot = plot.merged({"water": plot.lake.level})
	var of: String = plot.get("house", plot.get("household", ""))
	var house: House = (load(HOUSE % of) as PackedScene).instantiate() if of != "none" else null
	if looks.begin(plot, house, ground):
		looks.work()
		looks.hang_gates()
	if house != null:
		house.free()
	if not looks.seen.is_empty() or looks.problems.is_empty():
		# As it comes back out of a file.
		return {"things": JSON.parse_string(JSON.stringify(looks.seen))}
	return {"problem": ", ".join(looks.problems)}


## What has another look [param after] than [param before], what is new and what is gone, in words, by plot and by kind: of both the plots by name, as [method looks_of] says of them. What only stands elsewhere has not.
static func differences(before: Dictionary, after: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	for id: String in before:
		if not after.has(id):
			lines.append("%s: a plot that is gone" % id)
	for id: String in after:
		if not before.has(id):
			lines.append("%s: a new plot" % id)
			continue
		var kinds := {}
		for side: int in 2:
			for thing: Dictionary in [before, after][side][id].things:
				if not kinds.has(thing.kind):
					kinds[thing.kind] = [[], []]
				kinds[thing.kind][side].append(thing)
		for kind: String in kinds:
			var line := _difference(kinds[kind][0], kinds[kind][1])
			if not line.is_empty():
				lines.append("%s: %s: %s" % [id, kind, line])
	return lines


static func _difference(before: Array, after: Array) -> String:
	# What looks the same is the same, wherever it is.
	var by_look := {}
	for thing: Dictionary in before:
		by_look.get_or_add(_look_of(thing), []).append(thing)
	var left := after.filter(func(thing: Dictionary) -> bool:
		var same: Array = by_look.get(_look_of(thing), [])
		return same.pop_back() == null)
	var gone := []
	for same: Array in by_look.values():
		gone.append_array(same)
	# The rest is what is nearest to it, with another look.
	var pairs := []
	for i in left.size():
		for k in gone.size():
			var far := _at(left[i]).distance_to(_at(gone[k]))
			if far < NEAR:
				pairs.append([far, i, k])
	pairs.sort()
	var ours := {}
	var theirs := {}
	var said := PackedStringArray()
	for pair: Array in pairs:
		if ours.has(pair[1]) or theirs.has(pair[2]):
			continue
		ours[pair[1]] = true
		theirs[pair[2]] = true
		var what := _other(gone[pair[2]], left[pair[1]])
		if not what.is_empty():
			said.append("at %s another %s" % [_where(left[pair[1]]), ", ".join(what)])
	for i in left.size():
		if not ours.has(i):
			said.append("new at %s" % _where(left[i]))
	for k in gone.size():
		if not theirs.has(k):
			said.append("gone at %s" % _where(gone[k]))
	return "; ".join(said)


static func _look_of(thing: Dictionary) -> String:
	var look := thing.duplicate()
	look.erase("at")
	return JSON.stringify(look)


## What is not the same of [param before] and [param after], which are the same thing.
static func _other(before: Dictionary, after: Dictionary) -> PackedStringArray:
	var what := PackedStringArray()
	for key: String in after:
		if key == "plants" and before.has(key):
			var known := {}
			for plant: String in before.plants:
				known[plant] = true
			var same: int = after.plants.filter(func(plant: String) -> bool: return known.has(plant)).size()
			if same < SAME_PLANTS * maxi(before.plants.size(), after.plants.size()):
				what.append("growth")
		elif key != "at" and before.get(key) != after[key]:
			what.append("size (%s m, it was %s)" % [" x ".join(after.size.map(func(one: float) -> String: return "%.2f" % one)), " x ".join(before.size.map(func(one: float) -> String: return "%.2f" % one))] if key == "size" else CALLED.get(key, key))
	return what


static func _at(thing: Dictionary) -> Vector2:
	return Vector2(thing.at[0], thing.at[1])


static func _where(thing: Dictionary) -> String:
	return "(%.1f, %.1f)" % thing.at


## A builder that makes no meshes of what it makes, but writes down how that looks, each thing in its own frame.
class Looks extends PlotBuilder:
	var seen: Array[Dictionary] = []
	## What is being made, and in what: the thing on a table goes before the rest of the table.
	var _making: Array[Dictionary] = []

	func hang_gates() -> void:
		var root := Plot.new()
		for gate in _gates:
			_hang_gate(root, gate)
		root.free()

	func _start(kind: String) -> void:
		_making.append({"kind": kind, "shapes": [], "colours": [], "materials": {}, "more": [], "box": AABB(), "at": null, "up": 0.0})

	func _stop() -> void:
		var made: Dictionary = _making.pop_back()
		if made.materials.is_empty():
			return
		var middle: Vector3 = made.at if made.at != null else made.box.get_center()
		var names: Array = made.materials.keys()
		names.sort()
		seen.append({"kind": made.kind, "at": [middle.x, middle.z], "shape": _sum(made.shapes), "size": [snappedf(made.box.size.x, 0.0001), snappedf(made.box.size.y, 0.0001), snappedf(made.box.size.z, 0.0001)], "colour": _sum(made.colours), "material": ", ".join(names), "stands": made.up, "more": _sum(made.more)})

	static func _sum(all: Array) -> String:
		return var_to_bytes(all).hex_encode().md5_text()

	func _put(thing: Dictionary, how: Dictionary, at: Vector2, faces: float, on := Transform3D.IDENTITY, is_borne := false) -> void:
		_start(thing.thing)
		super(thing, how, at, faces, on, is_borne)
		_stop()

	func _put_edge(edge: Dictionary) -> void:
		_start("edge of " + String(edge.kind))
		super(edge)
		_stop()

	func _hang_gate(root: Plot, gate: Dictionary) -> void:
		_start("gate of " + String(gate.how.get("kind", "gap")))
		super(root, gate)
		_stop()

	func _dig(bed: Dictionary) -> void:
		_start("bed")
		super(bed)
		_stop()

	func _lay_flags(track: PlotHand.Track, wide: float, step: float) -> void:
		_start("flags")
		super(track, wide, step)
		_stop()

	func _lay_ground() -> void:
		super()
		for shape: Dictionary in laid.shapes + laid.mown:
			var points: PackedVector2Array = shape.get("line", shape.get("around", PackedVector2Array()))
			var at: Vector2 = shape.get("at", points[points.size() / 2] if not points.is_empty() else Vector2.ZERO)
			var of: String = shape.get("of", "")
			# How its rim wavers is no part of what is written down.
			shape = shape.duplicate()
			shape.erase("wavers")
			seen.append({"kind": "ground" + (" of " + of if not of.is_empty() else " that is mown"), "at": [at.x, at.y], "shape": _sum([shape])})

	func _plant_row(row: Dictionary) -> void:
		var from := _grown(row)
		super(row)
		_sown("row of ", row, from)

	func _plant_patch(patch: Dictionary) -> void:
		var from := _grown(patch)
		super(patch)
		_sown("patch of ", patch, from)

	func _grown(sown: Dictionary) -> int:
		return _plants[sown.plant].size() if _plants.has(sown.get("plant", "")) else 0

	## What has grown of it since there were [param from], by where it is and how large.
	func _sown(what: String, sown: Dictionary, from: int) -> void:
		var of: String = sown.get("plant", "")
		var plants := []
		var middle := Vector2.ZERO
		for i in range(from, _grown(sown), 5):
			var plant := _plants[of].slice(i, i + 5)
			plants.append("%.2f %.2f %.3f" % [plant[0], plant[2], plant[4]])
			middle += Vector2(plant[0], plant[2])
		if not plants.is_empty():
			middle /= plants.size()
			seen.append({"kind": what + of, "at": [middle.x, middle.y], "plants": plants})

	func _grow(plant: String, at: Vector3, scale: float) -> void:
		super(plant, at, scale)
		if not _making.is_empty():
			_making[-1].more.append([plant, _plants[plant][-1]])

	func _take(stuff: PlotStuff, there: Transform3D, is_big: bool, paint: Color, by_size := false) -> AABB:
		if _making.is_empty():
			_start("deck")
			var box := _take(stuff, there, is_big, paint, by_size)
			_stop()
			return box
		var made: Dictionary = _making[-1]
		if there != Transform3D.IDENTITY and made.at == null:
			made.at = there.origin
			made.up = snappedf(rad_to_deg(there.basis.y.angle_to(Vector3.UP)), 0.01)
		made.more.append([stuff.words, stuff.lamps])
		made.shapes.append([stuff.solids])
		for one in stuff.moves:
			made.more.append([one.script, one.at, one.set])
			for part: Dictionary in one.parts:
				var about := part.duplicate()
				about.erase("stuff")
				made.more.append(about)
		return super(stuff, there, is_big, paint, by_size)

	func _gather(_groups_of: Dictionary, stuff: PlotStuff, _there: Transform3D, group: String, paint: Color) -> void:
		var made: Dictionary = _making[-1]
		var groups := {}
		# As it is before somebody puts it somewhere.
		super(groups, stuff, Transform3D.IDENTITY, group, paint)
		for of: String in groups:
			for key: String in groups[of]:
				var on: HouseSkin.Surface = groups[of][key]
				made.shapes.append([on.vertices, on.normals, on.indices, on.uvs])
				made.colours.append([on.colors, on.others, key.get_slice("#", 1) if "#" in key else ""])
				made.materials[key.get_slice("#", 0)] = true
				for at in on.vertices:
					made.box = AABB(at, Vector3.ZERO) if made.box == AABB() else made.box.expand(at)

	func _forms_of(_of: Dictionary) -> Array[Dictionary]:
		return []
