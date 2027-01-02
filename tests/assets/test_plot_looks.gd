extends GutTest
## Each thing on a plot keeps its look (#581; docs/design/plots.md, "Each thing keeps its look"): nothing that is added, moved or removed beside it changes that, and tools/plots/plot_looks.gd names what did get another. On a
## made-up plot.

const PlotBuilder := preload("res://tools/plots/plot_builder.gd")
const PlotDice := preload("res://tools/plots/plot_dice.gd")
const PlotEdges := preload("res://tools/plots/plot_edges.gd")
const PlotLooks := preload("res://tools/plots/plot_looks.gd")
const CheckPlots := preload("res://tools/plots/check_plots.gd")
const COMPARE := "res://tools/plots/compare_plots.py"
## Written by hand as the files of data/plots/ are, with a brace and a quote where they are not meant.
const TEXT := """{
	"_comment": "A {small} plot, \\"theirs\\".",
	"household": "madder", "house": "none", "paint": "#8c2f4a",
	"edge": [{"kind": "wattle", "line": [[-10, 11.6], [0, 12], [9.4, 13]], "gates": [{"at": [0, 12], "kind": "wattle"}]},
		{"kind": "pickets", "line": [[-11, -12], [9, -12]]}],
	"paths": [{"of": "worn", "line": [[0, 13], [-0.7, 3.6]]}, {"of": "flags", "line": [[-0.7, 6], [6, 6]]}],
	"ground": [{"of": "mud", "at": [6, 7], "size": 3}],
	"things": [
		{"thing": "tub", "at": [8, 3], "row": {"count": 3, "step": [0, -1.2]}},
		{"thing": "barrel", "at": [-3, 2] },
		{"thing": "barrel", "groups": [{"at": [4, -4], "count": 3}, {"at": [-7, 1], "count": 2}]},
		{"thing": "shelter", "at": [-7, 7], "bears": [
			{"thing": "basket", "at": [0.4, 0]}
		]},
		{"thing": "bench", "at": [2, 1], "grows": {"plant": "poppy"}}
	],
	"beds": [{"at": [-6, -5], "size": [4, 2], "rim": "boards", "rows": [{"plant": "poppy", "gap": 0.3}, {"plant": "leek", "label": "LEEKS"}]}],
	"patches": [{"plant": "clover", "at": [14, -4], "size": 4}, {"plant": "daisy", "at": [14, 6], "size": 4}]
}
"""


## A builder that makes one kind of thing otherwise than the others do.
class Other extends PlotLooks.Looks:
	var kind := ""

	class Stuff extends PlotEdges:
		var kind := ""

		func make(thing: String, how := {}) -> void:
			super(thing, how)
			if thing == kind:
				for on: HouseSkin.Surface in skin.surfaces.values():
					for i in on.colors.size():
						on.colors[i].r *= 0.5

	func _new_stuff() -> PlotEdges:
		_count += 1
		var stuff := Stuff.new(hash([_of, _count]), float(_plot.get("age", 0.45)))
		stuff.kind = kind
		return stuff


func _plot() -> Dictionary:
	return JSON.parse_string(TEXT)


func _looks(plot: Dictionary, looks := PlotLooks.Looks.new()) -> Dictionary:
	var found := PlotLooks.looks_of(plot, looks)
	assert_false(found.has("problem"), str(found.get("problem", "")))
	return {"madder": found}


## All that stands there by where: its kind, every corner of it, and its place.
func _all(plot: Dictionary) -> PackedStringArray:
	var looks := PlotLooks.Looks.new()
	PlotLooks.looks_of(plot, looks)
	var all := PackedStringArray(looks.seen.map(func(one: Dictionary) -> String: return str(one)))
	for one in looks.placed:
		all.append("%s %s" % [one.thing, var_to_str(one.at)])
	return all


func test_what_is_added_moved_or_removed_changes_nothing_else() -> void:
	var before := _plot()
	var after := _plot()
	after.things.insert(1, {"thing": "churn", "at": [-2, -8]})
	after.edge.insert(0, {"kind": "rails", "line": [[-14, -15], [0, -15]]})
	after.paths.insert(0, {"of": "flags", "line": [[-14, -18], [0, -18]]})
	after.beds.insert(0, {"at": [-12, -20], "size": [2, 1], "rows": [{"plant": "leek"}]})
	after.things.remove_at(2)  # The barrel in the middle.
	after.patches.remove_at(0)
	var then := _all(after)
	var gone := Array(_all(before)).filter(func(one: String) -> bool: return not one in then)
	# The barrel and the clover, and where the barrel was the grass may grow.
	assert_eq(gone.size(), 3, str(gone))
	for one: String in gone:
		assert_true("barrel" in one or "clover" in one, one)
	var said := Array(PlotLooks.differences(_looks(before), _looks(after))).map(func(line: String) -> String: return line.get_slice(" at ", 0))
	said.sort()
	assert_eq(said, ["madder: barrel: gone", "madder: bed: new", "madder: churn: new", "madder: edge of rails: new", "madder: flags: new", "madder: ground of worn: new", "madder: patch of clover: gone"])


func test_what_is_only_moved_looks_the_same() -> void:
	var before: Dictionary = PlotDice.numbered(_plot())
	var after := before.duplicate(true)
	after.things[1].at = [-4.0, -1.0]
	after.things[4].merge({"at": [1.0, 2.0], "faces": 70}, true)
	after.things.reverse()
	assert_eq(PlotLooks.differences(_looks(before), _looks(after)), PackedStringArray())


func test_another_look_of_one_kind_is_named_and_no_other() -> void:
	var other := Other.new()
	other.kind = "barrel"
	var found := PlotLooks.differences(_looks(_plot()), _looks(_plot(), other))
	assert_eq(found.size(), 1, str(found))
	assert_string_starts_with(found[0], "madder: barrel: at (")
	assert_eq(found[0].count("another colour"), 6)
	assert_eq(found[0].count("shape"), 0)
	other = Other.new()
	assert_eq(PlotLooks.differences(_looks(_plot()), _looks(_plot(), other)), PackedStringArray(), "the same kind of builder")


func test_what_the_file_says_otherwise_is_named() -> void:
	var before := PlotDice.numbered(_plot())
	var after := before.duplicate(true)
	after.things[1].dice += 1
	after.edge[1].high = 0.9
	after.things[3].bears[0].thing = "bucket"
	var found := "\n".join(PlotLooks.differences(_looks(before), _looks(after)))
	assert_string_contains(found, "barrel: at (-3.0, 2.0) another colour, shape, size")
	assert_string_contains(found, "edge of pickets: at (")
	assert_string_contains(found, "basket: gone at")
	assert_string_contains(found, "bucket: new at")
	assert_eq(found.count("\n"), 3, found)


func test_a_thing_in_a_patch_takes_only_the_plants_that_were_there() -> void:
	var plants := func(plot: Dictionary) -> Array:
		for one: Dictionary in _looks(plot).madder.things:
			if one.kind == "patch of daisy":
				return one.plants
		return []
	var before: Array = plants.call(_plot())
	var plot := _plot()
	plot.things.append({"thing": "barrel", "at": [14, 6]})
	var after: Array = plants.call(plot)
	assert_lt(after.size(), before.size())
	assert_eq(after.filter(func(one: String) -> bool: return not one in before), [])


func test_numbers_get_in_the_file_and_change_nothing() -> void:
	var path := "user://test_plot_looks.json"
	FileAccess.open(path, FileAccess.WRITE).store_string(TEXT)
	var count := PlotDice.all_in(_plot()).size()
	assert_gt(PlotDice.wrong_in(_plot()).size(), 0)
	assert_eq(CheckPlots.number(path), count)
	var text := FileAccess.get_file_as_string(path)
	var plot: Dictionary = JSON.parse_string(text)
	assert_eq(PlotDice.wrong_in(plot), PackedStringArray())
	assert_eq(_all(plot), _all(_plot()))
	assert_eq(RegEx.create_from_string(", \"dice\": \\d+").sub(text, "", true), TEXT, "the rest is as it was")
	assert_eq(CheckPlots.number(path), 0)
	assert_eq(FileAccess.get_file_as_string(path), text)
	DirAccess.remove_absolute(path)
	plot.things[1].dice = plot.things[0].dice
	assert_eq(PlotDice.wrong_in(plot).size(), 1, "a copied line has the dice of the other")


func test_dice_of_before_go_on_from_where_they_were() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var first := rng.state
	for i in 1234:
		rng.randi()
	assert_eq(PlotDice.state_after(first, 1234), rng.state)
	assert_eq(PlotDice.state_after(first, 0), first)
	var old := PlotDice.new([7.0, 30.0, 41.0])
	assert_eq(old.next(), [7, 30] as Array[int])
	assert_eq(old.next(), [7, 41] as Array[int])
	assert_gt(old.next()[0], PlotDice.PIECES, "what was not there before has others")
	var fresh := PlotDice.new(4711.0)
	var times := [fresh.next(), fresh.next()]
	assert_ne(times[0], times[1])


## What stood on the common land of a town before #607 has the name of its piece in its dice, and looks as it did there wherever it is now.
func test_dice_can_be_those_of_another_plot() -> void:
	var before := _plot()
	var all := PlotDice.all_in(before)
	for i in all.size():
		all[i].of.dice = [i, 100 * i] if not all[i].path.contains("groups") else [i, 100 * i, 100 * i + 40]
	var after := before.duplicate(true)
	after.household = "common"
	assert_ne(_all(after), _all(before), "the name of a plot is part of its dice")
	for one in PlotDice.all_in(after):
		one.of.dice.push_front("madder")
	assert_eq(_all(after), _all(before))
	assert_eq(PlotDice.first_of(["madder", 7.0, 30.0]), 7)
	var rims := [before, after, before.merged({"household": "common"}, true)].map(func(plot: Dictionary) -> Array:
		var looks := PlotLooks.Looks.new()
		PlotLooks.looks_of(plot, looks)
		return looks.laid.grass())
	assert_eq(rims[1], rims[0], "the rim of its ground too")
	assert_ne(rims[2], rims[0])


func test_a_commit_that_is_not_there_is_said() -> void:
	var out := []
	assert_eq(OS.execute("python3", ["-B", ProjectSettings.globalize_path(COMPARE), "--base", "no_such_commit"], out, true), 2)
	assert_string_contains(out[0], "compare_plots.py: ")
