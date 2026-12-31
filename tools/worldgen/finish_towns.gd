extends SceneTree
## Makes what the game loads of the houses that stand in the world (#493; docs/design/world-building.md, "The towns"), for build_towns.py, which runs this:
##
##     godot --headless -s tools/worldgen/finish_towns.gd -- cut <folder> <house>...
##     godot --headless -s tools/worldgen/finish_towns.gd -- foot <folder> <file>
##     godot --headless -s tools/worldgen/finish_towns.gd -- plots <folder> <file>
##
## "cut" cuts houses of assets/houses/ into the parts that the game loads by distance (tools/houses/house_parts.gd), and writes in the folder <house>_afar.scn, <house>_outside.scn and <house>_inside.scn,
## and <house>.json with what the world has to know of it. "foot" makes the stones and the steps of each house that stands somewhere: the file has of each its "name", its "house", a "seed", and in
## "ground" how high the ground is round it, seen from the house: its first place "x" and "z", "cell", "count" and the "heights". "plots"
## builds the plot round each house, and the pieces of common land ([PlotBuilder], docs/design/plots.md): the file has of each its "name", its "house" or "", its "plot", and such a "ground". It writes <name>.scn, and
## <name>.json with how far it "reaches", where one "stands" there, and how high the "grass" may be. It prints FINISHED at the end, when all went well.

const PlotBuilder := preload("res://tools/plots/plot_builder.gd")
const HouseParts := preload("res://tools/houses/house_parts.gd")
const HOUSE := "res://assets/houses/%s.scn"
const DATA := "res://data/houses/%s.json"


func _init() -> void:
	# The world's scripts need the tree.
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var problem := "usage: -- cut <folder> <house>... | foot <folder> <file> | plots <folder> <file>"
	if args.size() > 1 and args[0] == "cut":
		problem = ""
		for id in args.slice(2):
			if problem.is_empty():
				problem = cut(id, args[1])
	elif args.size() == 3 and args[0] == "foot":
		problem = put_feet(JSON.parse_string(FileAccess.get_file_as_string(args[2])), args[1])
	elif args.size() == 3 and args[0] == "plots":
		problem = lay_plots(JSON.parse_string(FileAccess.get_file_as_string(args[2])), args[1])
	if problem.is_empty():
		print("FINISHED")
	else:
		printerr("finish_towns.gd: " + problem)
	quit(0 if problem.is_empty() else 1)


## Writes the parts of the house [param id] in [param folder]. Returns what went wrong, or "".
static func cut(id: String, folder: String) -> String:
	if not ResourceLoader.exists(HOUSE % id):
		return "there is no house %s: tools/generate_houses.gd builds it" % id
	var house: House = (load(HOUSE % id) as PackedScene).instantiate()
	var facts := HouseParts.measure(house)
	facts.called = called(id)
	var problem := ""
	for part: Array in [["afar", HouseParts.afar(house)], ["outside", HouseParts.outside(house)], ["inside", HouseParts.inside(house)]]:
		if problem.is_empty() and part[0] == "inside":
			problem = problem_of(part[1])
		if problem.is_empty():
			problem = _save(part[1], folder.path_join("%s_%s.scn" % [id, part[0]]))
		part[1].free()
	var file := FileAccess.open(folder.path_join(id + ".json"), FileAccess.WRITE)
	if problem.is_empty() and file == null:
		problem = "could not write in %s" % folder
	if problem.is_empty():
		file.store_string(JSON.stringify(facts) + "\n")
	return problem


## What the people of its town call the house [param id].
static func called(id: String) -> String:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA % id)) if FileAccess.file_exists(DATA % id) else null
	if data is Dictionary:
		if data.has("called"):
			return data.called
		for household: Dictionary in TownRecords.read(data.town).get("households", []) if data.has("town") else []:
			if household.id == data.get("household", ""):
				return household.house.called
	return id.capitalize()


## Writes the foot of each of [param houses] that needs one in [param folder], as <name>_foot.scn. Returns what went wrong, or "".
static func put_feet(houses: Array, folder: String) -> String:
	for one: Dictionary in houses:
		var facts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join(one.house + ".json")))
		var foot := HouseParts.foot(facts, height_in.bind(one.ground), int(one.seed))
		if foot == null:
			continue
		var problem := _save(foot, folder.path_join(one.name + "_foot.scn"))
		foot.free()
		if not problem.is_empty():
			return problem
	return ""


## Writes each of [param plots] in [param folder], as <name>.scn and <name>.json. Returns what went wrong, or "".
static func lay_plots(plots: Array, folder: String) -> String:
	var builders: Array[PlotBuilder] = []
	var houses: Array[House] = []
	for one: Dictionary in plots:
		var house: House = (load(HOUSE % one.house) as PackedScene).instantiate() if one.house != "" else null
		var builder := PlotBuilder.new()
		houses.append(house)
		builders.append(builder)
		if not builder.begin(one.plot, house, height_in.bind(one.ground)):
			return "%s: %s" % [one.name, "; ".join(builder.problems)]
	var task := WorkerThreadPool.add_group_task(func(i: int) -> void: builders[i].work(), builders.size())
	WorkerThreadPool.wait_for_group_task_completion(task)
	var problem := ""
	for i in plots.size():
		var name: String = plots[i].name
		var plot := builders[i].finish()
		if problem.is_empty() and not builders[i].problems.is_empty():
			problem = "%s: %s" % [name, "; ".join(builders[i].problems)]
		var stands := {}
		for place in plot.stands:
			stands[place] = [snappedf(plot.stands[place].x, 0.01), snappedf(plot.stands[place].y, 0.01), snappedf(plot.stands[place].z, 0.01)]
		var facts := {"reaches": [plot.reaches.position.x, plot.reaches.position.y, plot.reaches.size.x, plot.reaches.size.y], "stands": stands,
				"grass": {"from": [plot.grass_from.x, plot.grass_from.y], "wide": plot.grass_wide, "cell": plot.grass_cell, "high": plot.grass.hex_encode()}}
		if not builders[i].decks().is_empty():
			facts["decks"] = builders[i].decks().map(func(deck: Dictionary) -> Dictionary:
				return {"half": snappedf(deck.half, 0.01), "line": Array(deck.line).map(func(at: Vector3) -> Array: return [snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01)])})
		# The world has that on a map of the whole town.
		plot.grass = PackedByteArray()
		plot.grass_wide = 0
		if problem.is_empty():
			problem = problem_of(plot)
		if problem.is_empty():
			problem = _save(plot, folder.path_join(name + ".scn"))
		plot.free()
		if houses[i] != null:
			houses[i].free()
		var file := FileAccess.open(folder.path_join(name + ".json"), FileAccess.WRITE)
		if problem.is_empty() and file == null:
			problem = "could not write in %s" % folder
		if problem.is_empty():
			file.store_string(JSON.stringify(facts) + "\n")
	return problem


## How high the ground is at [param at] in that [param ground].
static func height_in(at: Vector2, ground: Dictionary) -> float:
	var on := ((at - Vector2(ground.x, ground.z)) / float(ground.cell)).clamp(Vector2.ZERO, Vector2.ONE * (float(ground.count) - 1.001))
	var column := int(on.x)
	var row := int(on.y)
	var number := row * int(ground.count) + column
	var share := on - Vector2(column, row)
	return lerpf(lerpf(ground.heights[number], ground.heights[number + 1], share.x), lerpf(ground.heights[number + int(ground.count)], ground.heights[number + int(ground.count) + 1], share.x), share.y)


## Why another thread may not make [param root] from its file, as [TownPlot] and [TownHouse] have it do, or "": see docs/design/plots.md, "In the world" (#526).
static func problem_of(root: Node) -> String:
	var labels := root.find_children("*", "Label3D", true, false)
	return "" if labels.is_empty() else "%s in %s is a Label3D, and only the main thread may make those: keep what it says as data, as Plot.words does" % [labels[0].name, root.name]


static func _save(root: Node, path: String) -> String:
	var scene := PackedScene.new()
	var wrong := scene.pack(root)
	if wrong == OK:
		wrong = ResourceSaver.save(scene, path, ResourceSaver.FLAG_COMPRESS)
	return "" if wrong == OK else "could not write %s: %s" % [path, error_string(wrong)]
