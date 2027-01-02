extends GutTest
## tools/plots/ (#495; docs/design/plots.md): it lays out a plot from its description, on ground that slopes, with what it is told and nothing in the way; and says what is wrong with a description. On made-up plots, among
## which that of a trade that no household of Honeywell has. The plots of the towns are data, and measured by hand with tools/plots/check_plots.gd.

const PlotBuilder := preload("res://tools/plots/plot_builder.gd")
const PlotEdges := preload("res://tools/plots/plot_edges.gd")
const PlotHand := preload("res://tools/plots/plot_hand.gd")
const PlotGround := preload("res://tools/plots/plot_ground.gd")
const CheckPlots := preload("res://tools/plots/check_plots.gd")
## A dyer: nobody wrote a line for that trade.
const DYER := {
	"household": "madder", "house": "sallow", "paint": "#8c2f4a",
	"edge": [{"kind": "wattle", "line": [[-10, 11.6], [0, 12], [9.4, 13], [11, 3], [9.6, -7.6], [-2, -9], [-11, -7]], "closed": true, "gates": [{"at": [0, 12], "kind": "wattle", "wide": 1.4, "closes_after": 2.0}]}],
	"paths": [{"of": "worn", "line": [[0, 13], [-0.7, 3.6]], "wide": 1.2}, {"of": "flags", "line": [[-0.7, 6], [6, 6]]}],
	"ground": [{"of": "mud", "at": [6, 7], "size": 3}],
	"things": [
		{"thing": "copper", "at": [6, 7]},
		{"thing": "tub", "at": [8, 3], "row": {"count": 3, "step": [0, -1.2]}},
		{"thing": "barrel", "apart": 0.9, "groups": [{"at": [4, -4], "count": 5}, {"at": [-7, 1], "count": 3, "faces": 90}]},
		{"thing": "shelter", "at": [-7, 7], "how": {"wide": 3.0, "deep": 2.4, "roof": "thatch"}, "bears": [{"thing": "basket", "at": [0.4, 0]}]},
		{"thing": "washing", "at": [6, -4], "how": {"hangs": ["sheet", "shirt:0.6", "stocking", "cloth"], "long": 4}},
	],
	"beds": [{"at": [-6, -5], "size": [4, 2], "rim": "boards", "rows": [{"plant": "poppy", "gap": 0.3}, {"plant": "leek", "gap": 0.25, "label": "LEEKS"}]}],
	"trees": [{"tree": "cherry_low", "at": [7, -5], "size": 0.6}],
	"stands": {"gate": [0, 13.5], "yard": [4, 8]},
}


func _slope(at: Vector2) -> float:
	return -0.09 * at.y - 0.03 * at.x


func _build(plot: Dictionary, ground := _slope) -> Array:
	var builder := PlotBuilder.new()
	var house: House = autofree((load("res://assets/houses/sallow.scn") as PackedScene).instantiate())
	var made := builder.build(plot, house, ground)
	if made != null:
		add_child_autofree(made)
	return [made, builder]


func test_a_new_trade_is_laid_out_from_pieces_that_exist() -> void:
	var made := _build(DYER)
	assert_eq(made[1].problems, PackedStringArray())
	var plot: Plot = made[0]
	assert_eq(plot.household, "madder")
	var things: Array = made[1].placed.map(func(one: Dictionary) -> String: return one.thing)
	assert_eq(things.count("tub"), 3)
	for thing: String in ["copper", "shelter", "basket", "washing", "bed", "label", "tree", "edge", "gate"]:
		assert_has(things, thing)
	assert_eq(things.count("barrel"), 8)
	var plants := plot.plants.map(func(kind: Dictionary) -> String: return kind.plant)
	assert_has(plants, "poppy")
	assert_has(plants, "leek")
	assert_gt(plot.find_children("poppy*", "MultiMeshInstance3D", true, false).size(), 0)
	assert_eq(CheckPlots.measure(DYER, 6.0)[1], [])


func test_all_of_it_follows_the_slope() -> void:
	var made := _build(DYER)
	for one: Dictionary in made[1].placed:
		if one.has("foot") and not one.borne:
			assert_eq(CheckPlots._how_it_stands(one, _slope), [], one.thing)
	var plot: Plot = made[0]
	for kind in plot.plants:
		for i in kind.places.size() / 5:
			var at := Vector2(kind.places[i * 5], kind.places[i * 5 + 2])
			assert_between(kind.places[i * 5 + 1] - _slope(at), -0.05, 0.3, "%s at %s" % [kind.plant, at])
	var ground: ArrayMesh = (plot.get_node(^"Ground") as MeshInstance3D).mesh
	for at: Vector3 in ground.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		assert_between(at.y - _slope(Vector2(at.x, at.z)), -0.12, 0.08)
	assert_almost_eq(plot.stands.gate.y, _slope(Vector2(0, 13.5)), 0.001)


func test_the_gate_is_an_opening_in_the_edge_and_what_looks_solid_is() -> void:
	var made := _build(DYER)
	var plot: Plot = made[0]
	await wait_physics_frames(2)
	var space := plot.get_world_3d().direct_space_state
	var hits := func(from: Vector2, to: Vector2) -> bool:
		var a := Vector3(from.x, _slope(from) + 0.5, from.y)
		var b := Vector3(to.x, _slope(to) + 0.5, to.y)
		return not space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b)).is_empty()
	assert_true(hits.call(Vector2(4, 13), Vector2(4, 11)), "a fence")
	assert_true(hits.call(Vector2(0, 13), Vector2(0, 11)), "a gate that is shut")
	var gate: PlotGate = plot.find_children("*", "HouseDoor", true, false)[0]
	assert_eq(gate.closes_after, 2.0)
	gate.swing(true, true)
	await wait_physics_frames(2)
	assert_false(hits.call(Vector2(0, 13), Vector2(0, 11)), "open")
	assert_true(hits.call(Vector2(6, 9), Vector2(6, 5)), "the copper")
	assert_true(hits.call(Vector2(7, -3), Vector2(7, -7)), "the tree")
	# It turns towards the house.
	var leaf: Node3D = gate.get_node(^"Leaf")
	assert_lt((leaf.global_transform * Vector3(1.4, 0, 0)).z, 12.0)


func test_grass_grows_neither_on_a_path_nor_in_a_bed_and_elsewhere_as_ever() -> void:
	var plot: Plot = _build(DYER)[0]
	assert_lt(plot.grass_at(Vector2(-0.3, 9)), 0.3, "the path")
	assert_eq(plot.grass_at(Vector2(-6, -5)), 0.0, "the bed")
	assert_eq(plot.grass_at(Vector2(0, 0)), 0.0, "the house")
	assert_eq(plot.grass_at(Vector2(3, -6)), 1.0)
	assert_eq(plot.grass_at(Vector2(90, 90)), 1.0)
	var mown := DYER.duplicate(true)
	mown.ground.append({"at": [3, -6], "size": 3, "grass": 0.3})
	assert_almost_eq((_build(mown)[0] as Plot).grass_at(Vector2(3, -6)), 0.3, 0.02)


## The edge of a yard can also be no more than where the short grass ends (#547).
func test_the_land_of_a_household_is_kept_short_where_nothing_stands_round_it() -> void:
	var open := DYER.duplicate(true)
	open.erase("edge")
	open["land"] = {"around": [[-10, 11.6], [0, 12], [9.4, 13], [11, 3], [9.6, -7.6], [-2, -9], [-11, -7]], "grass": 0.5}
	var plot: Plot = _build(open)[0]
	assert_almost_eq(plot.grass_at(Vector2(3.5, 10)), 0.5, 0.02)
	assert_eq(plot.grass_at(Vector2(3, -12.5)), 1.0, "and beyond it as ever")
	assert_eq(plot.grass_at(Vector2(-6, -5)), 0.0, "but none in the bed")
	assert_eq(plot.find_children("*", "HouseDoor", true, false).size(), 0, "without an edge it has no gate")
	for wrong: Array in [[{"around": [[0, 0], [1, 1]]}, "three points"], [{"around": [[0, 0], [4, 1], [2, 5]], "of": "mud"}, "doesn't know 'of'"]]:
		open["land"] = wrong[0]
		assert_string_contains("; ".join(_build(open)[1].problems), wrong[1])


## What beasts leave stands in tufts: as much of it as it says, as high as the grass elsewhere, in the land that is theirs and nowhere else (#548).
func test_grazed_land_has_tufts_that_nothing_eats() -> void:
	var shares: Array[float] = []
	for rough: float in [0.0, 0.2, 0.5]:
		var ground := PlotGround.new(_slope, 3)
		ground.mown.append_array(PlotGround.parts_of({"around": PackedVector2Array([Vector2(-20, -20), Vector2(20, -20), Vector2(20, 20), Vector2(-20, 20)]), "grass": 0.2, "rough": rough}))
		var made := ground.grass()
		var high := 0
		var count := 0
		var least := 255
		for i: int in (made[2] as PackedByteArray).size():
			var at: Vector2 = made[0] + (Vector2(i % int(made[1]), i / int(made[1])) + Vector2.ONE * 0.5) * PlotGround.GRASS_CELL
			if Rect2(-18, -18, 36, 36).has_point(at):
				count += 1
				high += int(made[2][i] > 128)
				least = mini(least, int(made[2][i]))
		assert_gt(least, 48, "it is nowhere shorter than it says")
		shares.append(float(high) / count)
	assert_eq(shares[0], 0.0)
	assert_between(shares[1], 0.03, 0.3)
	assert_between(shares[2], 0.3, 0.7)


## A board with a hole for each name: what is written on it lies on the planks, not in them, and a peg stands out of the hole of who has a beast there.
func test_the_pegs_of_a_board_are_those_that_it_is_told() -> void:
	var reach := func(is_in: Array) -> float:
		var stuff := PlotEdges.new(7)
		stuff.make("peg_board", {"title": "THE GREEN", "rule": "Ask first.", "names": ["ASH", "TUMBLEWICKS", "ELM", "FIR", "OAK"], "in": is_in, "hands": {"ELM": "child"}})
		assert_eq(stuff.problems, PackedStringArray())
		assert_eq(stuff.words.size(), 7)
		# A name begins beside its hole, a short one as well as a long one, and ends before the next hole, half a metre on.
		var begins: Array = ["ASH", "TUMBLEWICKS"].map(func(name: String) -> float:
			var word: Dictionary = stuff.words.filter(func(other: Dictionary) -> bool: return other.text == name)[0]
			return word.at.origin.x - HandWords.size_of(name, word.hand, word.high, false, word.time).x / 2.0)
		assert_almost_eq(begins[1] - begins[0], 0.5, 0.04)
		for word: Dictionary in stuff.words:
			assert_gt(word.at.origin.z, 0.0185, word.text)
		var far := 0.0
		for vertex: Vector3 in stuff.skin.surfaces[PlotEdges.TIMBER].vertices:
			if vertex.x < 0.6 and vertex.y < 1.3:
				far = maxf(far, vertex.z)
		return far
	assert_lt(reach.call([]), 0.06)
	assert_gt(reach.call(["ASH"]), 0.08)


func test_the_same_description_gives_the_same_plot_and_it_can_be_kept_in_a_file() -> void:
	var first: Plot = _build(DYER)[0]
	var again: Plot = _build(DYER)[0]
	assert_eq(first.plants, again.plants)
	assert_eq(first.grass, again.grass)
	var file := PackedScene.new()
	assert_eq(file.pack(first), OK)
	var kept: Plot = autofree(file.instantiate())
	assert_eq(kept.plants, first.plants)
	assert_eq(kept.stands, first.stands)
	assert_eq(kept.find_children("*", "CollisionShape3D", true, false).size(), first.find_children("*", "CollisionShape3D", true, false).size())
	assert_eq(kept.find_children("*", "HouseDoor", true, false).size(), 1)
	# What is written is not in it: another thread makes a plot from its file, and may make no Label3D (#526).
	assert_true(kept.words.any(func(word: Dictionary) -> bool: return word.text == "LEEKS"))
	assert_eq(kept.words, first.words)
	assert_eq(kept.find_children("*", "Label3D", true, false) + kept.find_children("*", "HandWords", true, false), [])
	assert_eq(first.find_children("*", "HandWords", true, false).size(), first.words.size())


## No word runs over the edge of its board (#546): it isn't written, and it says which words they are and what they need. Then build_towns.py stops, and check_plots.gd names it.
func test_words_that_do_not_fit_are_refused() -> void:
	var slate := {"thing": "slate", "at": [3, 7], "how": {"text": "NO FISH THAT MOVES", "wide": 0.5, "letters": 0.065}}
	var plot := DYER.duplicate(true)
	plot.things.append(slate)
	var built := _build(plot)
	assert_string_contains("; ".join(built[1].problems), "NO FISH THAT MOVES")
	assert_false((built[0] as Plot).words.any(func(word: Dictionary) -> bool: return word.text == slate.how.text))
	slate.how.text = "NO FISH\nTHAT\nMOVES"
	built = _build(plot)
	assert_eq(built[1].problems, PackedStringArray())
	assert_true((built[0] as Plot).words.any(func(word: Dictionary) -> bool: return word.text == slate.how.text and word.stuff == "chalk"))


## No board or slate comes out through what is written on it (#575): a long one bends by more than its words lie before it. However it turned out, so each is made with many numbers of chance.
func test_what_is_written_on_lies_behind_its_words() -> void:
	for one: Array in [["slate", {"text": "FRIEND OF MINE\n...\nRAIN LIKELY", "letters": 0.07, "wide": 1.08, "high": 0.6}], ["slate", {"text": "WREN", "letters": 0.07}], ["crate", {"text": "NOT EGGS", "letters": 0.07}],
			["hut", {}], ["sickles", {}], ["museum_opinions", {}], ["museum_invisible", {}], ["nest_boxes", {"count": 5, "rows": 2}]]:
		for chance in 16:
			var stuff := PlotEdges.new(chance)
			stuff.make(one[0], one[1])
			var written := stuff.words.filter(func(word: Dictionary) -> bool: return word.has("hand"))
			assert_gt(written.size(), 0, one[0])
			for word: Dictionary in written:
				assert_lt(_comes_out(stuff, word), 0.0, "'%s' on the %s made with %d" % [word.text, one[0], chance])


## How far what [param stuff] is made of comes out before its [param word], in metres: less than 0 when all of it lies behind that.
func _comes_out(stuff: PlotEdges, word: Dictionary) -> float:
	var half := HandWords.size_of(word.text, word.hand, word.high, word.list, word.time) / 2.0
	var into := (word.at as Transform3D).affine_inverse()
	var out := -1.0
	for surface: PlotEdges.HouseSkin.Surface in stuff.skin.surfaces.values():
		var at := into * surface.vertices
		for i in range(0, surface.indices.size(), 3):
			var corners: Array[Vector3] = [at[surface.indices[i]], at[surface.indices[i + 1]], at[surface.indices[i + 2]]]
			var box := AABB(corners[0], Vector3.ZERO).expand(corners[1]).expand(corners[2])
			if box.position.x > half.x or box.end.x < -half.x or box.position.y > half.y or box.end.y < -half.y or box.end.z < 0.0 or box.position.z > 0.1:
				continue
			for x in 11:
				for y in 5:
					var spot := Vector3(lerpf(-half.x, half.x, x / 10.0), lerpf(-half.y, half.y, y / 4.0), 0.1)
					var hit: Variant = Geometry3D.segment_intersects_triangle(spot, spot + Vector3.FORWARD * 0.1, corners[0], corners[1], corners[2])
					if hit != null:
						out = maxf(out, (hit as Vector3).z)
	return out


## A plot may have no house, and something on it may move by itself (#498): that is there again when it comes out of a file, with its parts and what was said of them.
func test_what_moves_on_a_plot_without_a_house_is_kept_in_a_file() -> void:
	var made: Plot = PlotBuilder.new().build({"household": "nobody", "town": "nowhere", "house": "none", "things": [{"thing": "museum_clockwork", "at": [1, 2], "faces": 30, "how": {"size": 1.2}}],
		"stands": {"gate": [0, 6]}}, null, _slope)
	assert_not_null(made)
	add_child_autofree(made)
	var file := PackedScene.new()
	assert_eq(file.pack(made), OK)
	var kept: Plot = autofree(file.instantiate())
	var hive: SunHive = kept.find_children("*", "SunHive", true, false)[0]
	assert_not_null(hive.get_node_or_null(^"Body/Wheel0"))
	assert_gt(hive.get_node(^"Body").find_children("*", "MeshInstance3D", true, false).size(), 0)
	var bees: Bees = hive.get_node(^"Body/Bees")
	assert_ne(bees.home, Vector3.ZERO, "they come home to the back")
	# The mill of Goldthorpe (#505): its sails are not a part of it, for they go round.
	var with_mill: Plot = PlotBuilder.new().build({"household": "nobody", "town": "nowhere", "house": "none", "things": [{"thing": "windmill", "at": [1, 2], "faces": 30}], "stands": {"gate": [0, 9]}}, null, _slope)
	add_child_autofree(with_mill)
	assert_eq(file.pack(with_mill), OK)
	var mill: MillSails = (autofree(file.instantiate()) as Plot).find_children("*", "MillSails", true, false)[0]
	assert_gt(mill.get_node(^"Sails").find_children("*", "MeshInstance3D", true, false).size(), 0)
	# A clock of Ten To (#569) keeps what time it shows.
	var with_clock: Plot = PlotBuilder.new().build({"household": "nobody", "town": "nowhere", "house": "none", "things": [{"thing": "wall_clock", "at": [1, 2], "up": 2.0, "how": {"ahead": 3.5, "stopped": 9.0}}],
		"stands": {"gate": [0, 9]}}, null, _slope)
	add_child_autofree(with_clock)
	assert_eq(file.pack(with_clock), OK)
	var hands: ClockHands = (autofree(file.instantiate()) as Plot).find_children("*", "ClockHands", true, false)[0]
	assert_eq([hands.ahead, hands.stopped], [3.5, 9.0])
	for called: String in ["Hours", "Minutes"]:
		assert_gt(hands.get_node(called).find_children("*", "MeshInstance3D", true, false).size(), 0, called)
	# And the clock of a race track (#580), which has to know where that goes.
	var with_lap_clock: Plot = PlotBuilder.new().build({"household": "nobody", "town": "nowhere", "house": "none", "things": [{"thing": "lap_clock", "at": [5, 4], "faces": -40, "how": {"track": "a", "called": "THE LONG WAY ROUND THE MILL", "start": [[0, 5], [0, 9]], "gates": [[[9, 0], [14, 0]], [[0, -5], [0, -9]]]}}],
		"stands": {"gate": [0, 12]}}, null, _slope)
	assert_not_null(with_lap_clock)
	add_child_autofree(with_lap_clock)
	assert_eq(file.pack(with_lap_clock), OK)
	var clock: LapClock = (autofree(file.instantiate()) as Plot).find_children("*", "LapClock", true, false)[0]
	assert_eq([clock.track, clock.start, clock.finish, clock.gates.size(), clock.gates[1]], ["a", PackedVector2Array([Vector2(0, 5), Vector2(0, 9)]), PackedVector2Array(), 2, PackedVector2Array([Vector2(0, -5), Vector2(0, -9)])])
	for part: String in ["Hand", "Minutes", "Pendulum", "Hat", "Now0", "Best3", "Arm1", "Bell2"]:
		assert_gt(clock.get_node(NodePath(part)).find_children("*", "MeshInstance3D", true, false).size(), 0, part)


## Whoever lives in a hive has a number and a way of its own, and a hive looks the same without them (#531).
func test_a_hive_has_bees_unless_it_is_empty() -> void:
	var of := func(id: String, how: Dictionary, seed_number := 7) -> PlotEdges:
		var stuff := PlotEdges.new(seed_number)
		stuff.make(id, how)
		return stuff
	for one: Array in [["hive", 1], ["hive_log", 1], ["hive_log_hung", 1], ["hook_tree", 2], ["skep", 0], ["hive_half_done", 0], ["hive_plinth", 0]]:
		assert_eq(of.call(one[0], {}).moves.size(), one[1], one[0])
	for id: String in ["hive", "hive_log", "hive_log_hung", "hook_tree"]:
		var empty: PlotEdges = of.call(id, {"bees": false})
		var lived_in: PlotEdges = of.call(id, {})
		assert_eq(empty.moves, [] as Array[Dictionary], id)
		for name: String in lived_in.skin.surfaces:
			assert_eq(empty.skin.surfaces[name].vertices, lived_in.skin.surfaces[name].vertices, "%s of %s" % [name, id])
	assert_eq(of.call("skep", {"bees": true}).moves.size(), 1)
	# Those in the roof of a well leave whoever draws water in peace (#535).
	assert_eq(of.call("well", {}).moves, [] as Array[Dictionary])
	var well: PlotEdges = of.call("well", {"bees": true})
	assert_eq(well.moves.size(), 1)
	assert_lt(well.moves[0].set.count, 34, "fewer than of a hive")
	assert_gt(well.moves[0].at.origin.y, 2.0, "over one's head")
	assert_lt(well.moves[0].at.basis.z.x, -0.9, "and away from the crank")
	assert_eq(well.skin.surfaces.keys(), of.call("well", {}).skin.surfaces.keys())
	var ways := {}
	for i in 12:
		var move: Dictionary = of.call("hive", {}, i).moves[0]
		ways[[move.set.busy, move.set.toward, move.set.own]] = true
		assert_gt(move.at.origin.z, 0.2, "before its front")
	assert_eq(ways.size(), 12)


## Whoever writes a plot can't draw a line with a ruler (docs/design/art-direction.md, "Made by hand, not with a ruler").
func test_a_straight_line_comes_out_bent_and_what_stands_together_is_not_neat() -> void:
	var made := _build(DYER)
	var barrels := PackedVector2Array()
	for one: Dictionary in made[1].placed:
		if one.thing == "edge":
			assert_lt(PlotHand.straightest(one.line), CheckPlots.STRAIGHT)
		elif one.thing == "barrel":
			barrels.append(Vector2(one.at.origin.x, one.at.origin.z))
	assert_eq(PlotHand.too_neat(barrels), "")
	# As the data had it.
	assert_gt(PlotHand.straightest(PackedVector2Array([Vector2(-10, 12), Vector2(10, 12)])), 19.0)
	var tidy := DYER.duplicate(true)
	tidy.tidy = 1.0
	for one: Dictionary in _build(tidy)[1].placed:
		if one.thing == "edge":
			assert_lt(PlotHand.straightest(one.line), 12.0, "not even with who is tidy")


func test_the_check_finds_what_was_laid_out_with_a_ruler() -> void:
	var line := PackedVector2Array()
	var ring := PackedVector2Array()
	var grid := PackedVector2Array()
	for i in 6:
		line.append(Vector2(i * 1.0 + 0.3 * (i % 2), 2))
		ring.append(Vector2.from_angle([0.0, 0.8, 2.1, 3.0, 4.4, 5.1][i]) * 4.0)
		grid.append(Vector2(i % 3, i / 3) * 1.5)
	assert_eq(PlotHand.too_neat(line), "in a line")
	assert_eq(PlotHand.too_neat(ring), "on a circle")
	assert_eq(PlotHand.too_neat(grid), "all as far from the next")
	var ruled := DYER.duplicate(true)
	ruled.edge[0].line = [[-10, 12], [10, 12], [10, -8], [-10, -8]]
	assert_string_contains("; ".join(CheckPlots.measure(ruled, 0.0)[1]), "has a right angle at [10, 12]")


func test_it_says_what_is_wrong_with_a_description() -> void:
	for wrong: Array in [
		["things", {"thing": "vat", "at": [0, 9]}, "there is no thing 'vat'"], ["things", {"thing": "tub", "at": [0, 9], "color": "red"}, "the thing 'tub' doesn't know 'color'"],
		["things", {"thing": "shelter", "at": [0, 9], "bears": [{"thing": "vat", "at": [0, 0]}]}, "there is no thing 'vat'"],
		["things", {"thing": "tub", "at": [0, 9], "grows": {"plant": "madder"}}, "there is no plant 'madder'"],
		["edge", {"kind": "moat", "line": [[0, 0], [1, 1]]}, "there is no edge 'moat'"], ["edge", {"kind": "wattle", "line": [[0, 0]]}, "needs a line"],
		["edge", {"kind": "wattle", "line": [[0, 0], [9, 0]], "gates": [{"at": [4, 0], "wide": 0.7}]}, "too narrow"],
		["paths", {"of": "gold", "line": [[0, 0], [1, 1]]}, "there is no path of 'gold'"], ["ground", {"of": "gold", "at": [0, 0], "size": 1}, "there is no ground of 'gold'"],
		["beds", {"at": [0, 0], "size": [1, 1], "rows": [{"plant": "madder"}]}, "there is no plant 'madder'"], ["trees", {"tree": "madder", "at": [0, 0]}, "there is no tree 'madder'"],
		["things", {"thing": "tub", "arc": {"count": 5}}, "the thing 'tub' doesn't know 'arc'"],
	]:
		var plot := DYER.duplicate(true)
		plot[wrong[0]].append(wrong[1])
		var made := _build(plot)
		assert_null(made[0])
		assert_string_contains("; ".join(made[1].problems), wrong[2])
	assert_null(_build({})[0])


## A track that nobody can run is named as words are that don't fit, and its clock stands still (#580).
func test_a_clock_says_what_is_wrong_with_its_track() -> void:
	for wrong: Array in [[{}, "it needs a 'track'"], [{"track": "a", "start": [[0, 0]]}, "go from one place to another"],
			[{"track": "a", "start": [[0, 0], [0, 4]], "gates": [[[9, 0], [9, 4]]]}, "needs two gates"]]:
		var plot := DYER.duplicate(true)
		plot.things.append({"thing": "lap_clock", "at": [3, 7], "how": wrong[0]})
		var made := _build(plot)
		assert_string_contains("; ".join(made[1].problems), wrong[1])
		assert_eq((made[0] as Plot).find_children("*", "LapClock", true, false).size(), 0)


## Every piece, as it is without a word about how.
func test_every_thing_edge_and_gate_can_be_made() -> void:
	for id: String in PlotEdges.THINGS:
		var stuff := PlotEdges.new(7)
		stuff.make(id, {})
		var count := 0
		for name: String in stuff.skin.surfaces:
			count += stuff.skin.surfaces[name].indices.size() / 3
			assert_true(ResourceLoader.exists(PlotEdges.FOLDERS[name.trim_suffix("_thin").get_slice("/", 0)] % name.trim_suffix("_thin").get_file()), "%s of %s" % [name, id])
			# What has its colour in its corners got one: without, it is a red that nobody could make (#579).
			if name in [PlotEdges.MATTE, PlotEdges.SHINY, PlotEdges.CLOTH]:
				assert_false(Array(stuff.skin.surfaces[name].colors).any(func(color: Color) -> bool: return color.r == 1.0 and color.g == 0.0), "%s of %s has no colour" % [name, id])
		# A boat with a cabin on it and stairs before it is as large as a house (#501), and the stable and the dovecote are buildings, which only the mansion has (#504). So is a windmill, of which a town has one (#505), and a lime kiln is a small building of stones (#569). The stand at the races is for two hundred, and across its course lies a whole row of barrels (#506).
		# What only rises from the ground is no mesh of its own (#579).
		assert_between(count, int(stuff.moves.is_empty()), {"punctual": 70000, "stable": 50000, "team_stable": 50000, "dovecote": 50000, "windmill": 55000, "lime_kiln": 20000, "race_stand": 70000, "jump_barrels": 20000}.get(id, 12000), id)
	for kind: String in PlotEdges.KINDS:
		var stuff := PlotEdges.new(7)
		stuff.ground = _slope
		stuff.edge(kind, PackedVector2Array([Vector2(0, 0), Vector2(5, 0), Vector2(5, 3)]), {})
		assert_true(stuff.solids.size() > 0 or kind in ["hoops", "parts", "limed"], "%s, but for what one steps over" % kind)
	for kind: String in PlotEdges.GATES:
		var plot := DYER.duplicate(true)
		plot.edge[0].gates[0].kind = kind
		assert_eq((_build(plot)[0] as Plot).find_children("*", "HouseDoor", true, false).size(), 0 if kind == "gap" else 1, kind)


## Of the yards along a road (#569): a board that hangs aside leaves a gap in the pickets where a child goes through, and a rail is thinner where horses bit it.
func test_a_board_hangs_aside_and_a_rail_is_chewed() -> void:
	var edge := func(kind: String, how: Dictionary) -> PlotEdges:
		var stuff := PlotEdges.new(7)
		stuff.ground = func(_at: Vector2) -> float: return 0.0
		stuff.edge(kind, PackedVector2Array([Vector2(0, 0), Vector2(6, 0)]), how)
		return stuff
	# How much of each hand's breadth between the rails is board.
	var filled := func(stuff: PlotEdges) -> float:
		var found := 0
		for vertex: Vector3 in stuff.skin.surfaces[PlotEdges.PAINT].vertices:
			found += int(absf(vertex.x - 2.5) < 0.06 and vertex.y < 0.2)
		return found
	assert_gt(filled.call(edge.call("pickets", {})), 0.0)
	assert_eq(filled.call(edge.call("pickets", {"aside": 2.5})), 0.0)
	# How thin the topmost rail is where it is thinnest: in slices of a hand's breadth, away from the posts at its ends.
	var thinnest := func(stuff: PlotEdges) -> float:
		var slices: Dictionary[int, Vector2] = {}
		for vertex: Vector3 in stuff.skin.surfaces[PlotEdges.TIMBER].vertices:
			if vertex.y > 0.8:
				var slice: Vector2 = slices.get(int(vertex.x / 0.15), Vector2(INF, -INF))
				slices[int(vertex.x / 0.15)] = Vector2(minf(slice.x, vertex.z), maxf(slice.y, vertex.z))
		return slices.values().reduce(func(least: float, slice: Vector2) -> float: return minf(least, slice.y - slice.x), INF)
	assert_lt(thinnest.call(edge.call("rails", {"chewed": true})), 0.08)


## Of the Row (#571): what is in front of a door to be stepped over can be stepped over, and both of its edges stop who walks into them.
func test_a_threshold_is_a_step_and_bales_and_hurdles_are_an_edge() -> void:
	var top := func(stuff: PlotEdges) -> float: return stuff.solids.reduce(func(most: float, one: Dictionary) -> float: return maxf(most, (one.at as Transform3D).origin.y + (one.size as Vector3).y / 2.0), -INF)
	var threshold := PlotEdges.new(7)
	threshold.ground = func(_at: Vector2) -> float: return 0.0
	threshold.make("oak_threshold", {"wide": 2.1})
	assert_between(top.call(threshold), 0.05, 0.2)
	for kind: String in ["bales", "leaning"]:
		var stuff := PlotEdges.new(7)
		stuff.ground = func(_at: Vector2) -> float: return 0.0
		stuff.edge(kind, PackedVector2Array([Vector2(0, 0), Vector2(2, 0.4), Vector2(5, 0)]), {})
		assert_gt(top.call(stuff), 0.5, kind)


## Of the far end of the Row (#579): trunks stop who walks into them, and so does a string with rags on it, from which the rags hang down.
func test_trunks_are_an_edge_and_rags_hang_from_a_string() -> void:
	var edge := func(kind: String, how: Dictionary) -> PlotEdges:
		var stuff := PlotEdges.new(7)
		stuff.ground = func(_at: Vector2) -> float: return 0.0
		stuff.edge(kind, PackedVector2Array([Vector2(0, 0), Vector2(3, 0.5), Vector2(7, 0)]), how)
		return stuff
	assert_gt((edge.call("trunks", {}) as PlotEdges).solids.size(), 0)
	var rags := func(how: Dictionary) -> int: return (edge.call("string", how) as PlotEdges).skin.surfaces.get(PlotEdges.CLOTH, PlotEdges.HouseSkin.Surface.new()).vertices.size()
	assert_eq(rags.call({}), 0)
	assert_gt(rags.call({"rags": true}), 20)


## A plough that lies on its side is as long as one that stands, and no longer as high.
func test_a_plough_lies_on_its_side() -> void:
	var size := func(how: Dictionary) -> AABB:
		var stuff := PlotEdges.new(7)
		stuff.make("plough", how)
		var all := AABB(stuff.skin.surfaces[PlotEdges.TIMBER].vertices[0], Vector3.ZERO)
		for name: String in stuff.skin.surfaces:
			for at: Vector3 in stuff.skin.surfaces[name].vertices:
				all = all.expand(at)
		return all
	var stands: AABB = size.call({})
	var lies: AABB = size.call({"lies": true})
	assert_almost_eq(lies.size.z, stands.size.z, 0.15)
	assert_lt(lies.size.y, stands.size.y * 0.85)
	assert_between(lies.position.y, -0.12, 0.0, "it lies on the ground")


## What is written on the boards of the far end is what the plot says, and a horse walks into each of the stalls.
func test_what_the_far_end_writes_and_where_its_horses_go() -> void:
	var made := func(id: String, how: Dictionary) -> PlotEdges:
		var stuff := PlotEdges.new(7)
		stuff.make(id, how)
		assert_eq(Array(stuff.problems), [], id)
		return stuff
	var said := func(stuff: PlotEdges) -> Array: return stuff.words.map(func(one: Dictionary) -> String: return one.text)
	assert_eq(said.call(made.call("named_cans", {"names": ["MUDGE", "YELM", "GLEED"]})), ["MUDGE", "YELM", "GLEED"])
	assert_has(said.call(made.call("numbered_cart", {"number": "5"})), "5")
	var names := ["DUMPLING", "PUDDING", "BARGE"]
	var stable: PlotEdges = made.call("team_stable", {"names": names})
	assert_eq(said.call(stable), names)
	var body := StaticBody3D.new()
	for one in stable.solids:
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		(shape.shape as BoxShape3D).size = one.size
		shape.transform = one.at
		body.add_child(shape)
	add_child_autofree(body)
	await wait_physics_frames(2)
	var space := body.get_world_3d().direct_space_state
	# At the height of the legs, where the boards between two of them are: from the yard to the manger.
	var stalls := 0
	var is_open := false
	for i in 200:
		var x := -5.0 + i * 0.05
		var behind := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 0.8, 4.0), Vector3(x, 0.8, -3.5)))
		var free: bool = not behind.is_empty() and behind.position.z < 0.2
		stalls += int(free and not is_open)
		is_open = free
	assert_eq(stalls, 3)


## By the brook (#570): a fence of ribs stops who walks into it, and a row of limed stones one steps over; railings are iron until somebody paints them.
func test_ribs_are_a_fence_and_limed_stones_are_none() -> void:
	var edge := func(kind: String, how: Dictionary) -> PlotEdges:
		var stuff := PlotEdges.new(7)
		stuff.ground = func(_at: Vector2) -> float: return 0.0
		stuff.edge(kind, PackedVector2Array([Vector2(0, 0), Vector2(3, 0.5), Vector2(7, 0)]), how)
		return stuff
	var high := func(stuff: PlotEdges) -> float: return stuff.solids.reduce(func(most: float, one: Dictionary) -> float: return maxf(most, (one.at as Transform3D).origin.y + (one.size as Vector3).y / 2.0), 0.0)
	assert_gt(high.call(edge.call("ribs", {})), 0.9)
	assert_lt(high.call(edge.call("limed", {})), 0.3)
	var corners := func(stuff: PlotEdges, name: String) -> int: return stuff.skin.surfaces[name].vertices.size() if stuff.skin.surfaces.has(name) else 0
	assert_gt(corners.call(edge.call("ribs", {"flowers": true}), PlotEdges.MATTE), corners.call(edge.call("ribs", {}), PlotEdges.MATTE) + 500, "roses")
	assert_eq(corners.call(edge.call("railings", {}), PlotEdges.PAINT), 0)
	assert_gt(corners.call(edge.call("railings", {"paint": "#dddad0"}), PlotEdges.PAINT), 200)


## Under washing that hangs "high" one goes with a cart; and all that hung so stays off the ground.
func test_washing_can_hang_over_a_lane() -> void:
	var lowest := func(how: Dictionary) -> float:
		var stuff := PlotEdges.new(7)
		stuff.make("washing", {"long": 6.0, "hangs": ["pillow", "collar", "cloth"]}.merged(how))
		assert_eq(Array(stuff.problems), [])
		return Array(stuff.skin.surfaces[PlotEdges.CLOTH].vertices).reduce(func(least: float, at: Vector3) -> float: return minf(least, at.y), INF)
	assert_lt(lowest.call({}), 1.5)
	assert_gt(lowest.call({"high": 3.15}), 2.0)


## What is written by the brook is what the plots say: where a crate went, what was bet, and the names of horses.
func test_what_is_written_by_the_brook() -> void:
	for one: Array in [["sent_crate", "says", ["YELM", "MUDGE"]], ["slip_row", "slips", ["BRIAR\n9 TO 1", "MAY BUG\nTO WIN", "NORA\n(SURE)"]], ["named_shoes", "names", ["NORA I", "OLD TOM", "THE OTHER"]]]:
		var stuff := PlotEdges.new(7)
		stuff.make(one[0], {one[1]: one[2]})
		assert_eq(Array(stuff.problems), [], one[0])
		assert_eq(stuff.words.map(func(word: Dictionary) -> String: return word.text), one[2], one[0])


## Over the water (#500): a deck is the floor for what stands on it, what floats lies on the water, and the piles and the steps go down into the lake.
func test_a_deck_on_piles_is_the_floor_and_what_floats_lies_on_the_water() -> void:
	var fisher := {"household": "madder", "house": "sallow", "water": -0.55,
		"decks": [{"line": [[-7, 6.4], [0, 6], [6.95, 6.6]], "wide": [2.0, 3.0, 2.4], "up": 0.0}, {"line": [[0, 6.6], [0.8, 13], [-0.4, 20]], "wide": 1.6, "up": 0.0, "ramp": ["end"], "rail": ["left"]}],
		"things": [{"thing": "barrel", "at": [-3, 6.4]}, {"thing": "boat", "at": [4, 10], "faces": 80}, {"thing": "mooring_post", "at": [-3, 9]}, {"thing": "landing_steps", "at": [7, 6.6], "faces": 88}, {"thing": "net_rack", "at": [4, 5.4], "how": {"long": 3.0}}]}
	# The bed of a lake, and a shore from z = 17 on.
	var bed := func(at: Vector2) -> float: return lerpf(-2.0, -0.2, smoothstep(14.0, 19.0, at.y))
	var made := _build(fisher, bed)
	assert_eq(made[1].problems, PackedStringArray())
	var up := {}
	for one: Dictionary in made[1].placed:
		up[one.thing] = one.at.origin.y
	assert_almost_eq(up.barrel, 0.0, 0.08, "it stands on the planks")
	assert_almost_eq(up.net_rack, 0.0, 0.08)
	assert_almost_eq(up.boat, -0.55, 0.05, "it floats")
	assert_almost_eq(up.landing_steps, 0.0, 0.05)
	var plot: Plot = made[0]
	await wait_physics_frames(2)
	var space := plot.get_world_3d().direct_space_state
	var floor_at := func(at: Vector2) -> float:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(at.x, 1.2, at.y), Vector3(at.x, -5, at.y)))
		return hit.position.y if hit else -INF
	for at: Vector2 in [Vector2(-5, 6.4), Vector2(1, 6.1), Vector2(0.6, 11)]:
		assert_almost_eq(floor_at.call(at), 0.0, 0.07, "one walks on it at %s" % at)
	assert_between(floor_at.call(Vector2(-0.3, 19.6)), -0.25, 0.0, "its end lies on the shore")
	# One climbs out over the steps, from where one still swims: a swimmer slides along what is in the way and steps on nothing, so that is a slope.
	var before := 0.0
	for i in range(1, 7):
		var now: float = floor_at.call(Vector2(7.0 + 0.32 * (i - 0.5), 6.6))
		assert_lt(before - now, 0.36, "no step of them is higher than a step")
		before = now
	var slope := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(8.4, 1.2, 6.6), Vector3(8.4, -5, 6.6)))
	assert_between(rad_to_deg(slope.normal.angle_to(Vector3.UP)), 25.0, 44.0)
	assert_lt(floor_at.call(Vector2(9.2, 6.6)), -0.55 - 1.35, "it goes on under who floats")
	# And the piles stand on the bed.
	var lowest := INF
	for mesh: MeshInstance3D in plot.find_children("*", "MeshInstance3D", true, false):
		lowest = minf(lowest, (mesh.global_transform * mesh.get_aabb()).position.y)
	assert_lt(lowest, -2.05)


## The check by hand measures what stands on a deck against that, and lets a deck lie before a door, but not its rail (#560). What stands beside the planks hangs over the water.
func test_the_check_knows_decks() -> void:
	var check := func(things: Array, more := {}) -> String:
		var deck := {"line": [[-7, 5.4], [0, 5.2], [6.9, 5.6]], "wide": [3.4, 3.8, 3.5], "up": 0.0, "dice": [0, 0]}
		return "; ".join(CheckPlots.measure({"household": "madder", "house": "sallow", "lake": {"level": -0.55, "bed": -1.7}, "decks": [deck.merged(more, true)], "things": things, "stands": {"gate": [0, 6]}}, 6.0)[1])
	assert_eq(check.call([{"thing": "barrel", "at": [-4, 5.6]}, {"thing": "bench", "at": [3, 6.3]}, {"thing": "boat", "at": [4, 10]}, {"thing": "landing_steps", "at": [6.9, 5.6], "faces": 88}]), "")
	assert_string_contains(check.call([{"thing": "barrel", "at": [-4, 7.6]}]), "barrel at (-4.0, 7.6) is", "its middle is beside the planks")
	assert_string_contains(check.call([{"thing": "bench", "at": [-4, 9.5]}]), "stands in the lake", "one that is farther off stands on its bed")
	assert_string_contains(check.call([], {"up": 0.9}), "deck stands before the door", "nobody steps up so high")
	assert_string_contains(check.call([], {"line": [[-7, 4.4], [0, 4.2], [6.9, 4.5]], "wide": 1.6, "rail": ["left", "right"]}), "deck stands before the door", "its rail does")


## What spans the ground (#501) stands upright on a slope, each of its feet as deep as the ground is there, and grass grows between them; and the check says it when one doesn't reach.
func test_what_spans_the_ground_has_each_foot_on_it() -> void:
	var hill := func(at: Vector2) -> float: return 0.12 * at.x + 0.2 * sin(at.y)
	var made := _build({"household": "madder", "house": "sallow", "things": [{"thing": "punctual", "at": [30, 2], "faces": 97}]}, hill)
	assert_eq(made[1].problems, PackedStringArray())
	var boat: Dictionary = made[1].placed[0]
	assert_almost_eq((boat.at as Transform3D).basis.y, Vector3.UP, Vector3.ONE * 0.0001)
	assert_gt(boat.feet.size(), 4)
	for foot: Vector3 in boat.feet:
		var at: Vector3 = boat.at * foot
		assert_almost_eq(at.y, float(hill.call(Vector2(at.x, at.z))), 0.03)
	assert_eq(CheckPlots._how_it_stands(boat, hill), [])
	boat.feet[0].y += 0.4
	assert_string_contains("; ".join(CheckPlots._how_it_stands(boat, hill)), "a foot of punctual")
	assert_eq((made[0] as Plot).find_children("*", "WalkingLeg", true, false).size(), 1, "and its leg can move")


## What stands in a fence is found by how it is turned (#506), also when it lies on its side (#505): the boot of the museum was said to stand in a fence that it lies beside.
func test_the_check_finds_what_stands_in_a_fence() -> void:
	for case: Array in [["museum_boot", [0.2, 16.0], 128, false], ["museum_boot", [1.2, 16.4], 128, true], ["bench", [0.2, 16.0], 20, false], ["bench", [1.2, 16.4], 20, true]]:
		var plot := {"household": "madder", "house": "none", "edge": [{"kind": "rails", "line": [[-5.8, 15.5], [-2.9, 14.5], [0.7, 15.0], [1.7, 17.8], [-0.7, 19.9], [-4.5, 18.7]], "closed": true}],
				"things": [{"thing": case[0], "at": case[1], "faces": case[2], "how": {"lies": true} if case[0] == "museum_boot" else {}}]}
		var found := "; ".join(CheckPlots.measure(plot, 6.0)[1])
		assert_eq("stands in the rails" in found, case[3], "%s at %s: %s" % [case[0], case[1], found])


## Nobody can be sent to a place in the house or in its wall (#562): in a room, and 0.3 m outside one. Before the wall they can stand.
func test_the_check_finds_a_place_in_the_house() -> void:
	var house: House = (load("res://assets/houses/sallow.scn") as PackedScene).instantiate()
	var left := INF
	for room in house.rooms:
		if room.box.position.y < 1.0 and room.box.end.y > 0.5 and room.box.position.z < 0.0 and room.box.end.z > 0.0:
			left = minf(left, room.box.position.x)
	house.free()
	for case: Array in [[1.0, true], [-0.3, true], [-1.0, false]]:
		var plot := {"household": "madder", "house": "sallow", "stands": {"gate": [0, 9], "garden": [left + case[0], 0.0]}}
		var found := "; ".join(CheckPlots.measure(plot, 0.0)[1])
		assert_eq("the place garden" in found, case[1], "%.1f m from the wall: %s" % [case[0], found])
		assert_false("the place gate" in found)


## A sign hangs over the door or beside it, and not where one walks in (#574).
func test_the_check_finds_a_sign_in_the_doorway() -> void:
	var house: House = (load("res://assets/houses/sallow.scn") as PackedScene).instantiate()
	var front := house.doors().filter(func(one: HouseDoor) -> bool: return "" in one.leads and one.position.y < 1.5 and absf(one.way.z) > 0.9 and one.position.z > 0.0)
	assert_gt(front.size(), 0, "it has a door at the front")
	var middle: Vector3 = front[0].position + front[0].basis * Vector3(front[0].size.x / 2.0, 0, 0)
	house.free()
	# The bag hangs 0.9 m down from its bracket.
	for case: Array in [[0.0, 2.4, true], [0.0, 3.9, false], [1.5, 2.4, false]]:
		var plot := {"household": "madder", "house": "sallow", "things": [{"thing": "nosebag", "at": [middle.x + case[0], middle.z + 0.1], "faces": 0, "up": middle.y + case[1]}]}
		var found := "; ".join(CheckPlots.measure(plot, 0.0)[1])
		assert_eq("nosebag at" in found and "hangs in the way of the door" in found, case[2], "%.1f m aside, %.1f m up: %s" % [case[0], case[1], found])


## A tree stands in no wall, and none of its boughs comes into a room (#573). It may grow against the wall, and one beside the house is no matter.
func test_the_check_finds_a_tree_in_the_house() -> void:
	var house: House = (load("res://assets/houses/sallow.scn") as PackedScene).instantiate()
	var left := INF
	for room in house.rooms:
		if room.box.position.y < 1.0 and room.box.end.y > 0.5 and room.box.position.z < 0.0 and room.box.end.z > 0.0:
			left = minf(left, room.box.position.x)
	house.free()
	# A cherry of 0.6 reaches about 2 m.
	for case: Array in [[1.0, true, true], [-0.1, true, true], [-0.6, false, true], [-4.5, false, false]]:
		var plot := {"household": "madder", "house": "sallow", "trees": [{"tree": "cherry_low", "at": [left + case[0], 0.0], "size": 0.6}]}
		var found := "; ".join(CheckPlots.measure(plot, 0.0)[1])
		assert_eq("cherry_low at" in found and "stands in the house or its wall" in found, case[1], "%.1f m from the room: %s" % [case[0], found])
		assert_eq("the boughs of cherry_low" in found, case[2], "%.1f m from the room: %s" % [case[0], found])
	# A bunch of leaves comes in, though each of its corners is outside.
	var across := PackedVector3Array([Vector3(-3, 1, 0.5), Vector3(3, 1, 0.5), Vector3(0, 1, 9)])
	var in_room := AABB(Vector3(-1, 0, 0), Vector3(2, 2, 2))
	assert_true(CheckPlots._comes_into(across, Transform3D.IDENTITY, in_room))
	assert_false(CheckPlots._comes_into(across, Transform3D(Basis(), Vector3(0, 1.5, 0)), in_room), "over the roof")


## Two barrels side by side aren't in each other, however they are turned; two that are, are (#560).
func test_what_is_round_or_turned_is_as_large_as_it_is() -> void:
	var solid := {"at": Transform3D.IDENTITY, "size": Vector3(0.64, 0.9, 0.64), "round": true}
	var beam := {"at": Transform3D.IDENTITY, "size": Vector3(3.0, 0.9, 0.3)}
	var stands := func(of: Dictionary, at: Vector3, turn: float) -> Dictionary: return {"borne": false, "solids": [of], "at": Transform3D(Basis(Vector3.UP, deg_to_rad(turn)), at)}
	for case: Array in [[solid, Vector3(0.3, 0, 0.9), 40.0, false], [solid, Vector3(0.3, 0, 0.4), 40.0, true], [solid, Vector3(0.0, 0, 0.61), 0.0, false], [beam, Vector3(1.0, 0, 0.9), 45.0, false], [beam, Vector3(0.5, 0, -0.5), 45.0, true]]:
		assert_eq(CheckPlots._is_in_other(stands.call(solid, Vector3.ZERO, 40.0), stands.call(case[0], case[1], case[2])), case[3], "%s" % [case.slice(1)])


## A shed with all that can have happened to one (#583), and one that was made longer.
const MENDED := {"wide": 3.4, "deep": 2.8, "roof": "slate", "ridge": true, "high": 2.5, "years": 60, "footing": 0.6, "posts": ["fork", "pad", "mast", "newer"], "window": "left", "pipe": [-0.8, -0.5], "stones": 3, "patch": [0.5, 0.7, 1.1, "sail"],
	"props": [[2.5, -1.0, 1.7, -1.4]], "walls": {"back": [["boards", 1.2], ["staves", 1.1, 25], ["iron", 0]], "left": [["crates", 1.0], ["lying", 0]], "right": [["door", 0.9, 40], ["strakes", 0]]},
	"bend": {"leans": [0.15, -0.05], "sinks": "front_left", "by": 0.12, "sags": 0.1}}
const LONGER := {"wide": 4.6, "deep": 2.6, "roof": "boards", "high": 2.4, "years": 48, "walls": {"back": [["lying", 1.2], ["boards", 0]], "left": [["stone", 0]]}, "bend": {"leans": [-0.15, 0.05], "sinks": "back_left", "by": 0.12},
	"longer": {"side": "right", "wide": 1.8, "years": 6, "walls": {"back": [["boards", 0]], "right": [["wattle", 0]]}}}


## Who stands in it sees no sky but through the open front and what an old shed has between its boards: the sides of a roof meet, and it lies on its walls.
func test_a_shed_is_closed_where_its_roof_and_walls_meet() -> void:
	var walls := ["back", "left", "right"]
	for one: Array in [["hut", {}, 0.01], ["shelter", {"roof": "boards", "walls": walls}, 0.03], ["shelter", {"roof": "slate", "walls": walls}, 0.03], ["shelter", {"roof": "slate", "ridge": true, "walls": walls}, 0.03],
			["shelter", {"roof": "thatch", "walls": walls}, 0.03], ["shelter", MENDED, 0.03], ["shelter", LONGER, 0.03]]:
		for seed_number: int in [3, 7]:
			var stuff := PlotEdges.new(seed_number)
			stuff.make(one[0], one[1])
			var all := _triangles_of(stuff)
			var open := 0
			var count := 0
			for turn in 72:
				for up in range(20, 90, 3):
					var way := Vector3.BACK.rotated(Vector3.LEFT, deg_to_rad(up)).rotated(Vector3.UP, TAU * turn / 72.0)
					# The front of a shed is open.
					if one[0] == "shelter" and way.z > 0.35 * absf(way.x) and up < 65:
						continue
					count += 1
					open += int(all.intersect_ray(Vector3(0, 1.5, 0), way).is_empty())
			assert_lt(float(open) / count, one[2], "%s %s: %d of %d" % [one[0], one[1], open, count])


## A plot says what each wall of a shed was closed with, and hears it when nobody can make that.
func test_a_wall_of_a_shed_is_of_something_that_can_be_made() -> void:
	for of: String in PlotEdges.WALLS:
		for side: String in ["back", "left", "right"]:
			var stuff := PlotEdges.new(7)
			stuff.make("shelter", {"walls": {side: [[of, 0.0]]}})
			assert_eq(stuff.problems, PackedStringArray(), of)
			var out: Vector3 = {"back": Vector3.FORWARD, "left": Vector3.LEFT, "right": Vector3.RIGHT}[side]
			var all := _triangles_of(stuff)
			var hit := 0
			for up in 10:
				hit += int(not all.intersect_ray(Vector3(0.1, 0.4 + 0.12 * up, 0.1), out).is_empty())
			# The clay came off a wall of rods, and a wall of laths is there to let the wind through.
			assert_gt(hit, 1 if of in ["slats", "wattle"] else 7, "a %s wall of %s" % [side, of])
	var wrong := PlotEdges.new(7)
	wrong.make("shelter", {"walls": {"back": [["paper", 0.0]]}})
	assert_string_contains("; ".join(wrong.problems), "can't be of 'paper'")


## The sails go round past a gallery, a foot and a store that time has bent (#583): none of it comes where one of them passes.
func test_the_sails_of_a_mill_pass_clear_of_it() -> void:
	const WIDE := 0.25
	for seed_number: int in [3, 7, 12]:
		var mill := PlotEdges.new(seed_number)
		mill.make("windmill", {})
		var sails: Dictionary = mill.moves[0].parts[0]
		# How far back they come, for each step away from their middle.
		var back := {}
		for at: Vector3 in _triangles_of(sails.stuff).get_faces():
			var on: Vector3 = (sails.at as Transform3D) * at
			for far: int in [-1, 0, 1]:
				var step := int(Vector2(on.x, on.y).length() / WIDE) + far
				back[step] = minf(back.get(step, INF), on.z)
		var least := INF
		var seen := (mill.moves[0].at as Transform3D).affine_inverse()
		for at: Vector3 in _triangles_of(mill).get_faces():
			var on := seen * at
			var step := int(Vector2(on.x, on.y).length() / WIDE)
			# Their axle goes into the cap.
			if step > 4 and back.has(step):
				least = minf(least, float(back[step]) - on.z)
		assert_gt(least, 0.1, "%d: %.2f m between them" % [seed_number, least])


## The walking boat hangs through and is patched, but she doesn't lean, which is what she is called after; and each sole is on the ground, also that of the leg that moves (#583).
func test_the_walking_boat_stands_upright_on_her_legs() -> void:
	for seed_number: int in [3, 7, 12]:
		var boat := PlotEdges.new(seed_number)
		boat.make("punctual", {})
		assert_eq(boat.problems, PackedStringArray())
		var leg: Dictionary = boat.moves.filter(func(one: Dictionary) -> bool: return "walking_leg" in String(one.script))[0]
		var lowest := INF
		var at: Transform3D = leg.at
		# The thigh, the shin on it and the foot on that.
		for part: Dictionary in leg.parts:
			at = at * part.at
			for corner: Vector3 in _triangles_of(part.stuff).get_faces():
				lowest = minf(lowest, (at * corner).y)
		# It sank a little way into what it stands on.
		assert_between(lowest, -0.18, 0.0)


## Every piece of a thing touches another, down to the ground. Rough: it goes by the boxes round them, and leaves out single straws.
func test_no_part_of_a_thing_floats() -> void:
	var all: Array = PlotEdges.THINGS.keys().filter(func(id: String) -> bool: return PlotEdges.THINGS[id] != "wall").map(func(id: String) -> Array: return [id, {}])
	for one: Array in all + [["shelter", MENDED], ["shelter", LONGER]]:
		var id: String = one[0]
		var stuff := PlotEdges.new(7)
		stuff.make(id, one[1])
		var left := _pieces_of(stuff)
		var held := left.filter(func(piece: AABB) -> bool: return piece.position.y < 0.03)
		left = left.filter(func(piece: AABB) -> bool: return piece.position.y >= 0.03)
		while not held.is_empty() and not left.is_empty():
			var by: AABB = held.pop_back()
			for i in range(left.size() - 1, -1, -1):
				if by.intersects(left[i]):
					held.append(left[i])
					left.remove_at(i)
		assert_eq(left.size(), 0, "%s: %s" % [id, left.slice(0, 6).map(func(piece: AABB) -> String: return "%.2v, %.2v large" % [piece.get_center(), piece.size])])


func _triangles_of(stuff: PlotEdges) -> TriangleMesh:
	var faces := PackedVector3Array()
	for name: String in stuff.skin.surfaces:
		for i: int in stuff.skin.surfaces[name].indices:
			faces.append(stuff.skin.surfaces[name].vertices[i])
	var all := TriangleMesh.new()
	all.create_from_faces(faces)
	return all


## The box round each piece that hangs together by its corners, a little larger than it is.
func _pieces_of(stuff: PlotEdges) -> Array:
	var boxes := []
	for name: String in stuff.skin.surfaces:
		var on: Variant = stuff.skin.surfaces[name]
		var of := {}
		var root := func(at: Vector3) -> Vector3:
			while of.get(at, at) != at:
				at = of[at]
			return at
		for i in range(0, on.indices.size(), 3):
			var a: Vector3 = root.call(on.vertices[on.indices[i]].snappedf(0.001))
			for k: int in [1, 2]:
				of[root.call(on.vertices[on.indices[i + k]].snappedf(0.001))] = a
		var found := {}
		for i: int in on.indices:
			var at: Vector3 = root.call(on.vertices[i].snappedf(0.001))
			found[at] = found[at].expand(on.vertices[i]) if found.has(at) else AABB(on.vertices[i], Vector3.ZERO)
		for at: Vector3 in found:
			var piece: AABB = found[at]
			if name not in [PlotEdges.STRAW, PlotEdges.HAY] or piece.get_longest_axis_size() > 0.4:
				boxes.append(piece.grow(0.012))
	return boxes


## One knows a fish by its tail and by its dark back and pale belly (#533); one that was cut open by its flesh, which is paler than its skin; and a smoked one by its brown.
func test_a_fish_is_known_by_its_tail_its_dark_back_and_its_pale_belly() -> void:
	var of := func(id: String, how: Dictionary) -> PlotEdges:
		var stuff := PlotEdges.new(7)
		stuff.make(id, how)
		return stuff
	for one: Array in [["_fish", "perch"], ["_fish", "roach"], ["_fish", "smoked"], ["_split_fish", "dried"], ["_split_fish", "smoked"]]:
		var stuff := PlotEdges.new(7)
		# Its nose to the left, seen from the front, 1 m long.
		stuff.call(one[0], Vector3.ZERO, Vector3.RIGHT, Vector3.BACK, 1.0, one[1])
		var on: PlotEdges.HouseSkin.Surface = stuff.skin.surface(PlotEdges.MATTE)
		var highest := func(from: float, to: float) -> float:
			var most := 0.0
			for at in on.vertices:
				if at.x >= from and at.x <= to:
					most = maxf(most, absf(at.y))
			return most
		var called := "%s %s" % one
		assert_gt(highest.call(0.9, 1.1), 2.5 * highest.call(0.835, 0.845), "%s: its tail is wider than where it begins" % called)
		assert_gt(highest.call(0.25, 0.5), 1.8 * highest.call(-0.1, 0.05), "%s: its nose is narrow" % called)
		var lights: Array = Array(on.colors).map(func(color: Color) -> float: return color.get_luminance())
		assert_gt(lights.max() - lights.min(), 0.25, "%s: dark and pale" % called)
		assert_lt(on.indices.size() / 3, 76, called)
	var brown := func(how: Dictionary) -> float:
		var all: Array = Array((of.call("fish_rack", how) as PlotEdges).skin.surface(PlotEdges.MATTE).colors).map(func(color: Color) -> float: return color.r - color.b)
		return all.reduce(func(sum: float, one: float) -> float: return sum + one, 0.0) / all.size()
	assert_gt(brown.call({"smoked": true}), brown.call({}) + 0.1)
	for how: Dictionary in [{"split": 0.0}, {"split": 1.0}]:
		assert_gt((of.call("fish_rack", how) as PlotEdges).skin.surface(PlotEdges.MATTE).vertices.size(), 0, "all whole, or all cut open")
	# In whatever is round, and in a boat.
	for one: Array in [["tub", {}], ["basket", {"wide": 0.5}], ["boat", {}]]:
		var full: PlotEdges = of.call(one[0], one[1].merged({"holds": "fish"}))
		assert_gt(full.skin.surface(PlotEdges.MATTE).colors.size(), 200, one[0])

## One looks into what is open, from any side (#544): each ray from above its rim meets something that is seen from there, its wall, its floor or what it holds, and not the ground under it.
func test_what_is_open_has_an_inside_all_round_and_a_floor() -> void:
	for one: Array in [["bucket", {}], ["tub", {}], ["tub", {"holds": "water"}], ["tub", {"holds": "fish"}], ["barrel", {"open": true}], ["barrel", {"open": true, "holds": "water"}], ["barrel", {}], ["planter", {}], ["basket", {"wide": 0.5}],
			["basket", {"wide": 0.5, "holds": "fish"}], ["basket", {"holds": "apples"}], ["basket", {"holds": "glass", "wide": 0.6}]]:
		var stuff := PlotEdges.new(5)
		stuff.make(one[0], one[1])
		var faces := PackedVector3Array()
		for name: String in stuff.skin.surfaces:
			var on: RefCounted = stuff.skin.surfaces[name]
			for i: int in on.indices if name != PlotEdges.DARK else PackedInt32Array():
				faces.append(on.vertices[i])
		var solid: Dictionary = stuff.solids[0]
		var rim: float = (solid.at as Transform3D).origin.y + solid.size.y / 2.0
		var half: float = solid.size.x / 2.0
		var missed := 0
		for k in 24:
			var out := Vector3(cos(TAU * k / 24.0), 0, sin(TAU * k / 24.0))
			# From over the rim on this side: at the other side just under its rim, half way down, and at the floor.
			var from := -out * half + Vector3.UP * (rim + 0.4 * half)
			for to: Vector3 in [out * half * 0.95 + Vector3.UP * rim * 0.93, out * half * 0.9 + Vector3.UP * rim * 0.5, out * half * 0.2]:
				missed += int(not _is_seen(faces, from, from + (to - from) * 1.5))
		# Of 72; here and there one looks into the crack between two staves or rods.
		assert_lt(missed, 5, "%s: one looks through it" % [one])


## Whether one sees any of the triangles [param faces] from [param from] to [param to]: only from the side from which its corners go round clockwise, as Godot draws it.
func _is_seen(faces: PackedVector3Array, from: Vector3, to: Vector3) -> bool:
	for i in range(0, faces.size(), 3):
		if (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i]).dot(to - from) > 0.0 and Geometry3D.segment_intersects_triangle(from, to, faces[i], faces[i + 1], faces[i + 2]) != null:
			return true
	return false


## The shader of what is dark moves a place by as much as its second UV says, as a plant in the wind; nothing in a tub is one (#544).
func test_what_is_dark_inside_something_stands_still_in_the_wind() -> void:
	var things := []
	for id: String in ["basket", "bucket", "tub", "barrel", "planter", "well", "goose_house", "hive_log"]:
		things.append({"thing": id, "at": [things.size() * 3.0, 0], "faces": 0})
	var made := _build({"household": "nobody", "town": "nowhere", "house": "sallow", "things": things.map(func(one: Dictionary) -> Dictionary: return one.merged({"at": [one.at[0] - 12.0, 14.0]}, true)), "stands": {"gate": [0, 20]}})
	assert_eq(made[1].problems, PackedStringArray())
	var seen := 0
	for node: MeshInstance3D in (made[0] as Plot).find_children("*", "MeshInstance3D", true, false):
		for i in node.mesh.get_surface_count():
			if node.mesh.surface_get_material(i) == load("res://assets/plots/dark.tres"):
				for moves: Vector2 in node.mesh.surface_get_arrays(i)[Mesh.ARRAY_TEX_UV2]:
					seen += 1
					if moves.x > 0.0:
						fail_test("it moves %.2f m" % moves.x)
						return
	assert_gt(seen, 100)


## A boat is closed all round (#543): whoever looks at it from the side, from before or behind or from below sees its planks and not what is behind them, and who looks into it sees its other side.
func test_a_hull_is_closed_all_round() -> void:
	for how: Dictionary in [{}, {"long": 2.4, "wide": 0.95}, {"tar": false, "long": 5.2, "wide": 1.6}, {"stern": "flat"}]:
		var stuff := PlotEdges.new(5)
		stuff.make("boat", how.merged({"oars": false}))
		var corners := _faces_of(stuff, [PlotEdges.DRY, PlotEdges.DARK])
		var faces := [corners, _mesh_of(corners)]
		var half := Vector2(how.get("wide", 1.4), how.get("long", 4.4)) / 2.0
		var open := PackedStringArray()
		for k in 60:
			# Most of them at its ends, where its planks come together.
			var turn := PI / 2.0 * floorf(k / 15.0) + 0.7 * pow((k % 15) / 7.0 - 1.0, 3.0)
			var out := Vector3(sin(turn), 0, cos(turn))
			for up: float in [-0.9, -0.3, 0.0]:
				for high: float in [-0.12, 0.0, 0.12, 0.24]:
					var to := Vector3(0, high, out.z * half.y * 0.5)
					if not _shows(faces, to + (out + Vector3.UP * up) * 4.0, to):
						open.append("from outside: %.2f, %.1f, %.2f" % [turn, up, high])
			# And from over its rail on this side to the other one.
			var there := Vector3(-out.x * half.x, 0.12, -out.z * half.y)
			if not _shows(faces, Vector3(out.x * half.x * 0.6, 1.1, out.z * half.y * 0.6), there * Vector3(1.2, 1, 1.2)):
				open.append("from within: %.2f" % turn)
		assert_eq(open.size(), 0, "%s: %s" % [how, open.slice(0, 5)])


## The lake is higher than the floor of a boat, and must not be drawn in it (#543): what hides it lies over all of the boat, and not over the water beside it.
func test_the_lake_does_not_stand_in_a_boat() -> void:
	for how: Dictionary in [{}, {"holds": "net"}, {"long": 2.4, "wide": 0.95}]:
		var stuff := PlotEdges.new(8)
		stuff.make("boat", how)
		var over := _mesh_of(_faces_of(stuff, [], PlotEdges.DRY))
		var corners := _faces_of(stuff, [PlotEdges.DRY])
		var hull := [corners, _mesh_of(corners)]
		var wet := 0
		var beside := 0
		var at_all := 0
		for i in 60:
			for k in 24:
				var at := Vector3((k / 23.0 - 0.5) * 1.8, 0, (i / 59.0 - 0.5) * 5.0)
				var is_over := _is_there(over, at + Vector3.UP * 3.0, at)
				var is_boat := _shows(hull, at + Vector3.UP * 3.0, at - Vector3.UP * 0.4)
				at_all += int(is_boat)
				beside += int(is_over and not is_boat)
				if is_boat and not is_over and absf(at.z) < how.get("long", 4.4) / 2.0 - 0.1:
					# On its rail there is no water; and the feet of its two posts are in the lake.
					wet += int(not _shows(hull, at + Vector3.UP * 3.0, at + Vector3.UP * 0.02))
		assert_gt(at_all, 200)
		assert_eq(wet, 0, "%s: here the lake is seen in it" % [how])
		assert_eq(beside, 0, "%s: here the lake is hidden beside it" % [how])
	# What one sees through in the boat comes first, then this, and then the lake; and flames before the lake after that.
	var turns := ["res://assets/plots/net.tres", "res://assets/plots/dry.tres", "res://scenes/world/water_material.tres", "res://scenes/world/brook_material.tres"].map(func(path: String) -> int: return (load(path) as Material).render_priority)
	turns.append(FireLight.AFTER_WATER)
	for i in range(1, turns.size()):
		assert_gt(turns[i], turns[i - 1], "%s" % [turns])
	# And it is a mesh of its own, that throws no shadow and that no coarser mesh of its plot leaves out.
	var made := _build({"household": "nobody", "town": "nowhere", "house": "sallow", "water": -0.55, "things": [{"thing": "boat", "at": [4, 12]}], "stands": {"gate": [0, 20]}}, func(_at: Vector2) -> float: return -2.0)
	var dry: MeshInstance3D = made[0].get_node("Dry")
	assert_eq(dry.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	assert_eq(dry.mesh.surface_get_material(0), load("res://assets/plots/dry.tres"))
	assert_eq(dry.visibility_range_end, 0.0)


## A boat on land hangs nowhere in the air (#543), on a slope neither: on its side it lies on its keel and on its planks, and else what carries it reaches the ground everywhere and the boat.
func test_a_boat_on_land_lies_on_the_ground_or_on_what_carries_it() -> void:
	for seed_number in 4:
		var stuff := PlotEdges.new(seed_number)
		stuff.make("boat", {"lies": "side"})
		var on_ground := AABB(Vector3.UP * 0.001, Vector3.ZERO)
		var is_first := true
		var lowest := INF
		for at in _faces_of(stuff, []):
			lowest = minf(lowest, at.y)
			if at.y < 0.01:
				on_ground = AABB(at, Vector3.ZERO) if is_first else on_ground.expand(at)
				is_first = false
		assert_gt(lowest, -0.1, "it is not in the ground")
		assert_gt(on_ground.size.x, 0.25, "it lies on its keel and on its side")
		assert_gt(on_ground.size.z, 1.0)
	for lies: String in ["side", "keel", "over", "ribs"]:
		for faces: float in [0.0, 70.0, 200.0]:
			var ground := func(at: Vector2) -> float: return -(0.35 * at.x + 0.94 * at.y) * tan(deg_to_rad(6.0))
			var made := _build({"household": "nobody", "town": "nowhere", "house": "sallow", "water": -9.0, "things": [{"thing": "boat", "at": [4, 14], "faces": faces, "how": {"lies": lies}}], "stands": {"gate": [0, 20]}}, ground)
			var one: Dictionary = made[1].placed.filter(func(it: Dictionary) -> bool: return it.thing == "boat")[0]
			assert_false(one.borne, "check_plots.gd measures how it stands")
			assert_eq(CheckPlots._how_it_stands(one, ground), [], "%s, facing %.0f" % [lies, faces])


func _faces_of(stuff: PlotEdges, without: Array, only := "") -> PackedVector3Array:
	var faces := PackedVector3Array()
	for name: String in stuff.skin.surfaces:
		if name in without or (only != "" and name != only):
			continue
		var on: RefCounted = stuff.skin.surfaces[name]
		for i: int in on.indices:
			faces.append(on.vertices[i])
	return faces


func _mesh_of(faces: PackedVector3Array) -> TriangleMesh:
	var all := TriangleMesh.new()
	all.create_from_faces(faces)
	return all


func _is_there(all: TriangleMesh, from: Vector3, to: Vector3) -> bool:
	return not all.intersect_segment(from, to).is_empty()


## What [method _is_seen] says, for many triangles: [param faces] and the mesh of them.
func _shows(faces: Array, from: Vector3, to: Vector3) -> bool:
	var corners: PackedVector3Array = faces[0]
	while true:
		var hit: Dictionary = (faces[1] as TriangleMesh).intersect_segment(from, to)
		if hit.is_empty():
			return false
		var i := int(hit.face_index) * 3
		if (corners[i + 1] - corners[i]).cross(corners[i + 2] - corners[i]).dot(to - from) > 0.0:
			return true
		from = hit.position + (to - from).normalized() * 0.0005
	return false


## A wheel, a ladder or a broom that leans has something behind it (#545), and the check says so when it has not.
func test_what_leans_has_something_to_lean_on() -> void:
	var plot := func(z: float) -> Dictionary: return {"household": "nobody", "town": "nowhere", "house": "sallow", "things": [{"thing": "wheel", "at": [1.5, z], "faces": 0}], "stands": {"gate": [0, 20]}}
	var leans := func(z: float) -> bool: return not CheckPlots.measure(plot.call(z), 0.0)[1].any(func(problem: String) -> bool: return "leans on nothing" in problem)
	assert_false(leans.call(9.0), "in the open")
	assert_true(range(24).any(func(i: int) -> bool: return leans.call(2.6 + 0.05 * i)), "against the front of the house")
	for one: Array in [["ladder", {}], ["broom", {}], ["rake", {"leans": true}], ["wheel", {}]]:
		var stuff := PlotEdges.new(3)
		stuff.make(one[0], one[1])
		assert_eq(stuff.leaning.size(), 1, one[0])
	for id: String in ["broom", "rake"]:
		var stuff := PlotEdges.new(3)
		stuff.make(id, {"leans": false})
		assert_eq(stuff.leaning.size(), 0)
		for at in _faces_of(stuff, []):
			if at.y > 0.35:
				fail_test("a %s that leans on nothing lies on the ground" % id)
				break


## A lamp whose post goes down into the lake is as high over the deck beside it as one that stands on that (#545).
func test_a_lamp_beside_a_deck_is_as_high_as_one_on_it() -> void:
	var made := _build({"household": "nobody", "house": "sallow", "water": -0.35, "decks": [{"line": [[-6, 9], [6, 9.3]], "wide": 2.0, "up": 0.0}],
			"things": [{"thing": "lantern_post", "at": [0, 9.2], "how": {"high": 2.2}}, {"thing": "lantern_post", "at": [3, 11.2], "how": {"high": 2.2}}, {"thing": "lantern_post", "at": [3, 16], "how": {"high": 2.2}}]}, func(_at: Vector2) -> float: return -2.0)
	assert_eq(made[1].problems, PackedStringArray())
	var highs := Array((made[0] as Plot).lamps).map(func(at: Vector3) -> float: return at.y)
	assert_eq(highs.size(), 3)
	assert_almost_eq(highs[0], 1.8, 0.1)
	assert_almost_eq(highs[1], highs[0], 0.1, "beside it")
	assert_almost_eq(highs[2], highs[0] - 0.35, 0.1, "far from any deck it is as high over the water")
	assert_lt(made[1].placed.filter(func(one: Dictionary) -> bool: return one.thing == "lantern_post")[1].at.origin.y, -1.9, "and it stands on the bed")


## The water of a pond ends under its mud all round, so that no corner of it is seen (#545), and it lies in it wherever that bends.
func test_the_water_of_a_pond_ends_in_mud() -> void:
	for how: Dictionary in [{"wide": 0.75, "deep": 4.6}, {"wide": 6.4, "deep": 4.4}, {}]:
		for seed_number in 3:
			var stuff := PlotEdges.new(seed_number)
			stuff.make("pond", how)
			var mud := _mesh_of(_faces_of(stuff, [], PlotEdges.SOIL))
			var water := stuff.skin.surfaces[PlotEdges.WATER] as RefCounted
			var bare := 0
			for at: Vector3 in water.vertices:
				# A ray exactly along the side of a triangle can miss both.
				bare += int(not _is_there(mud, at + Vector3.UP, at) and not _is_there(mud, at + Vector3(0.002, 1, 0.003), at + Vector3(0.002, 0, 0.003)))
			assert_eq(bare, 0, "%s: its edge is seen" % [how])
			var area := 0.0
			for i in range(0, water.indices.size(), 3):
				area += (water.vertices[water.indices[i + 1]] - water.vertices[water.indices[i]]).cross(water.vertices[water.indices[i + 2]] - water.vertices[water.indices[i]]).length() / 2.0
			var outline := PackedVector2Array(Array(water.vertices).map(func(at: Vector3) -> Vector2: return Vector2(at.x, at.z)))
			assert_true(Geometry2D.triangulate_polygon(outline).size() > 0, "its edge crosses itself nowhere")
			var twice := 0.0
			for i in outline.size():
				twice += outline[i].cross(outline[(i + 1) % outline.size()])
			assert_almost_eq(area, absf(twice) / 2.0, 0.02 * area, "%s: it is filled, once" % [how])


## The soot of the oven is a stain: from nearly black over the mouth to none, with every shade between, and nothing of its own lies on the clay (#545).
func test_the_soot_of_an_oven_fades_out() -> void:
	var stuff := PlotEdges.new(4)
	stuff.make("oven", {})
	var clay := stuff.skin.surfaces[PlotEdges.MATTE] as RefCounted
	var shades := {}
	var behind := 1.0
	for i in clay.vertices.size():
		var at: Vector3 = clay.vertices[i]
		if at.y > 1.75:
			continue
		var light: float = clay.colors[i].v
		if at.z > 0.0:
			shades[int(light * 12.0)] = true
		else:
			behind = minf(behind, light)
	var darkest: int = shades.keys().min()
	assert_lt(darkest, 2)
	for shade in range(darkest, shades.keys().max()):
		assert_has(shades, shade)
	assert_gt(behind, 0.3, "none behind")


## A horn hangs under its peg, as far to the one side as to the other, on two cords that both reach it (#545).
func test_a_horn_hangs_under_its_peg() -> void:
	var stuff := PlotEdges.new(6)
	stuff.make("fog_voice", {"of": "horn"})
	var box := AABB()
	for at in _faces_of(stuff, [], PlotEdges.SHINY):
		box = AABB(at, Vector3.ZERO) if box == AABB() else box.expand(at)
	assert_almost_eq(box.get_center().x, 0.02, 0.06)
	assert_almost_eq(box.get_center().z, 0.44, 0.04)
	assert_lt(box.end.y, 1.72)
	assert_gt(box.size.x, 0.4)


## Round a grand house (#504): the gate for carriages has two leaves between piers, and both turn out of the way; who walks against its wall of railings is stopped.
func test_a_gate_for_carriages_has_two_leaves_between_piers() -> void:
	var grand := DYER.duplicate(true)
	grand.edge = [{"kind": "railings", "wall": 0.5, "high": 1.9, "line": [[-10, 11.6], [0, 12], [9.4, 13], [11, 3], [9.6, -7.6], [-2, -9], [-11, -7]], "closed": true,
			"gates": [{"at": [0, 12], "kind": "iron", "wide": 3.2, "two": true, "piers": true, "lantern": true}]}]
	grand["gravel"] = "white"
	grand.paths = [{"of": "gravel", "line": [[0, 13], [-0.7, 3.6]], "wide": 2.6}]
	var made := _build(grand)
	assert_eq(made[1].problems, PackedStringArray())
	var plot: Plot = made[0]
	await wait_physics_frames(2)
	var space := plot.get_world_3d().direct_space_state
	var is_shut := func(x: float, high: float) -> bool:
		var a := Vector3(x, _slope(Vector2(x, 14)) + high, 14)
		var b := Vector3(x, _slope(Vector2(x, 10.2)) + high, 10.2)
		return not space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b)).is_empty()
	var leaves := plot.find_children("*", "HouseDoor", true, false)
	assert_eq(leaves.size(), 2)
	for x: float in [-4.0, -1.0, -0.4, 0.4, 1.0, 4.0]:
		assert_true(is_shut.call(x, 0.9), "shut at %.1f" % x)
	for leaf: PlotGate in leaves:
		leaf.swing(true, true)
	await wait_physics_frames(2)
	for x: float in [-1.3, -0.5, 0.0, 0.5, 1.3]:
		assert_false(is_shut.call(x, 0.9), "open at %.1f" % x)
	for x: float in [-4.0, -2.0, 2.0, 4.0]:
		assert_true(is_shut.call(x, 0.9), "a pier or the railings at %.1f" % x)
	assert_eq(plot.lamps.size(), 2, "one on each pier")
	for at in plot.lamps:
		assert_gt(at.y - _slope(Vector2(at.x, at.z)), 1.2, "over the heads of the dogs")
	var ground := plot.get_node(^"Ground") as MeshInstance3D
	assert_eq(ground.get_instance_shader_parameter(&"gravel_white"), 1.0)
	assert_null((_build(DYER)[0].get_node(^"Ground") as MeshInstance3D).get_instance_shader_parameter(&"gravel_white"), "and nowhere else")


## The door of every box stands open, and one walks up to it where the land falls off along the row; what its name is stands beside it.
func test_one_walks_into_every_box_of_a_stable_on_a_slope() -> void:
	var stuff := PlotEdges.new(7)
	var names := ["Sovereign", "Old Money", "Thrift"]
	stuff.make("stable", {"boxes": 3, "names": names, "shoes": 1})
	assert_eq(stuff.words.map(func(one: Dictionary) -> String: return one.text), names)
	var body := StaticBody3D.new()
	for one in stuff.solids:
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		(shape.shape as BoxShape3D).size = one.size
		shape.transform = one.at
		body.add_child(shape)
	add_child_autofree(body)
	await wait_physics_frames(2)
	var space := body.get_world_3d().direct_space_state
	var high_at := func(x: float, z: float) -> float:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 2.4, z), Vector3(x, -3.0, z)))
		return hit.position.y if hit else -3.0
	var doors := 0
	var is_open := false
	var long := 9.8
	for i in roundi(long / 0.05):
		var x := -long / 2.0 + i * 0.05
		# At the height of a chest, from before the door to the middle of the box.
		var free := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 1.4, 4.0), Vector3(x, 1.4, 0.6))).is_empty()
		if free and not is_open:
			doors += 1
		is_open = free
		if free:
			var before: float = high_at.call(x, 2.6)
			for step in 24:
				var now: float = high_at.call(x, 2.6 + step * 0.1)
				assert_lt(absf(now - before), 0.12, "no step on the way up at %.2f" % x)
				before = now
			assert_lt(before, -0.8, "it reaches the ground where that is a good deal lower")
	assert_eq(doors, 3)


## A course for horses (#506): sand that lies over the rest and knows which way they ran, a white rail with the holes of where it stood before beside it, and because it is so large both are drawn in squares.
func test_a_course_is_drawn_in_squares_and_its_sand_runs_along_its_line() -> void:
	var course := {
		"household": "races", "house": "none", "far": 300,
		"ground": [{"of": "sand", "line": [[-60, 0], [0, 6], [60, 0]], "wide": 5.0}],
		"edge": [{"kind": "race_rail", "line": [[-60, 5], [0, 11], [60, 5]]}],
		"stands": {"gate": [0, 20], "line": [0, 6]},
	}
	var builder := PlotBuilder.new()
	var plot: Plot = builder.build(course, null, _slope)
	add_child_autofree(plot)
	assert_eq(builder.problems, PackedStringArray())
	assert_lt(plot.grass_at(Vector2(0, 6)), 0.2)
	var arrays := (plot.get_node(^"Ground") as MeshInstance3D).mesh.surface_get_arrays(0)
	var most := 0.0
	for i: int in arrays[Mesh.ARRAY_VERTEX].size():
		var runs: Vector2 = arrays[Mesh.ARRAY_TEX_UV][i]
		most = maxf(most, runs.length())
		if runs.length() > 0.5:
			assert_gt(absf(runs.normalized().x), 0.9, "along the line, at %s" % arrays[Mesh.ARRAY_VERTEX][i])
	assert_almost_eq(most, 1.0, 0.01)
	var widest := 0.0
	var squares := 0
	for mesh: MeshInstance3D in plot.find_children("*", "MeshInstance3D", true, false):
		if mesh.name != &"Ground":
			squares += 1
			widest = maxf(widest, mesh.get_aabb().size.x)
	assert_gt(squares, 2)
	assert_lt(widest, PlotBuilder.SQUARE + PlotBuilder.LONGEST)
	# The rail is one all the same: nobody walks through where a length of it ends.
	var lengths: Array = builder.placed.filter(func(one: Dictionary) -> bool: return one.thing == "edge")
	assert_gt(lengths.size(), 4)
	var solids: Array = []
	for one: Dictionary in lengths:
		solids.append_array(one.solids)
	for i in lengths.size():
		if i > 0:
			assert_lt((lengths[i].line[0] as Vector2).distance_to(lengths[i - 1].line[-1]), 0.05)
		for at: Vector2 in lengths[i].line:
			var on := Vector3(at.x, _slope(at) + 0.7, at.y)
			assert_true(solids.any(func(solid: Dictionary) -> bool: return AABB(solid.size * -0.5, solid.size).grow(0.25).has_point((solid.at as Transform3D).affine_inverse() * on)), "at %s" % on)


func test_where_a_rail_was_moved_its_holes_are_filled() -> void:
	var earth := func(how: Dictionary) -> Array:
		var stuff := PlotEdges.new(7)
		stuff.ground = func(_at: Vector2) -> float: return 0.0
		stuff.edge("race_rail", PackedVector2Array([Vector2(0, 0), Vector2(12, 0)]), how)
		return Array(stuff.skin.surfaces[PlotEdges.SOIL].vertices).map(func(at: Vector3) -> float: return at.z) if stuff.skin.surfaces.has(PlotEdges.SOIL) else []
	assert_eq(earth.call({}), [])
	var at: Array = earth.call({"moved": [0.8]})
	assert_gt(at.size(), 0)
	assert_between(absf(at.reduce(func(sum: float, z: float) -> float: return sum + z, 0.0) / at.size()), 0.6, 1.0)


## The stand goes up in steps that one can take, and its box is higher than the first bench: on any slope.
func test_a_stand_has_floors_from_bench_to_bench() -> void:
	var stuff := PlotEdges.new(5)
	stuff.ground = func(_at: Vector2) -> float: return 0.0
	stuff.make("race_stand", {})
	var tops: Array[float] = []
	for solid: Dictionary in stuff.solids:
		# A floor that one sits or walks on, and no rail, leg or roof.
		if solid.size.x > 3.0 and solid.size.z > 0.8 and solid.at.origin.y < 3.0:
			tops.append(snappedf(solid.at.origin.y + solid.size.y / 2.0, 0.01))
	tops.sort()
	assert_gt(tops.size(), 10)
	assert_almost_eq(tops[0], 1.0, 0.02)
	for i in range(1, tops.size()):
		assert_lt(tops[i] - tops[i - 1], 0.35)
