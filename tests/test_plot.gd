extends GutTest
## A plot in the game (#495; docs/design/plots.md): its lanterns are lit at dusk, its gates open towards the house and can close by themselves, and what grows on it is drawn far less finely from afar. And each household of
## a town has its own, described, no two gardens the same.

const DATA := "res://data/plots/%s.json"

var _was := 1.0


func before_each() -> void:
	_was = SunCycle.shown_twilight


func after_each() -> void:
	SunCycle.shown_twilight = _was


func test_every_household_has_a_plot_of_its_own() -> void:
	var gardens := {}
	var edges := {}
	var in_town := {"honeywell": 0, "reedby": 0, "goldthorpe": 0}
	for file in DirAccess.get_files_at("res://assets/houses"):
		if not file.ends_with(".scn"):
			continue
		var id := file.get_basename()
		assert_true(FileAccess.file_exists(DATA % id), id)
		var plot: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DATA % id))
		assert_true(in_town.has(plot.get("town")), id)
		# Two towns can have a household of the same name.
		assert_true(plot.household == id or "%s_%s" % [plot.household, plot.town] == id, id)
		in_town[plot.town] += 1
		for place: String in ["gate", "door", "yard", "garden", "back"]:
			assert_true(plot.stands.has(place), "%s has no %s" % [id, place])
		var grows := {}
		for one: Dictionary in plot.get("beds", []).reduce(func(sum: Array, bed: Dictionary) -> Array: return sum + bed.rows, []) + plot.get("rows", []) + plot.get("patches", []):
			if not String(one.get("plant", "")).is_empty():
				grows[one.plant] = true
		var kinds := grows.keys()
		kinds.sort()
		if not kinds.is_empty():
			assert_false(gardens.has(kinds), "%s has the garden of %s" % [id, gardens.get(kinds, "")])
			gardens[kinds] = id
		edges[str(plot.get("edge", []).map(func(edge: Dictionary) -> String: return edge.kind))] = true
	# Goldthorpe is built as far as its square, the Hall (#505), the trades of its east road (#569) and the Row with the houses along the brook (#571, #579).
	assert_eq(in_town, {"honeywell": 13, "reedby": 20, "goldthorpe": 29})
	assert_gt(gardens.size(), 24, "over the water some have none")
	assert_gt(edges.size(), 9, "what stands round them differs")


func test_lanterns_are_lit_at_dusk() -> void:
	var plot := Plot.new()
	plot.lamps = [Vector3(0, 2, 0)]
	add_child_autofree(plot)
	SunCycle.shown_twilight = 1.0
	plot._process(0.0)
	var light: OmniLight3D = plot.find_children("*", "OmniLight3D", true, false)[0]
	assert_false(light.visible)
	SunCycle.shown_twilight = 0.0
	plot._process(0.0)
	assert_true(light.visible)
	assert_gt(light.light_energy, 1.0)


func test_what_grows_is_drawn_near_or_far_by_squares() -> void:
	var plot := Plot.new()
	plot.plants = [{"plant": "leek", "places": PackedFloat32Array([0.5, 0, 0.5, 0, 1, 1.5, 0, 0.5, 1, 1, 20, 0, 0.5, 0, 1])}]
	add_child_autofree(plot)
	var all := plot.find_children("leek*", "MultiMeshInstance3D", true, false)
	assert_eq(all.size(), 4, "two squares, near and far")
	assert_eq(all.map(func(node: MultiMeshInstance3D) -> int: return node.multimesh.instance_count), [2, 2, 1, 1])
	assert_eq(all[0].visibility_range_end, all[1].visibility_range_begin)


func test_words_are_written_as_large_as_they_were_meant() -> void:
	var plot := Plot.new()
	plot.words.append({"text": "Thrupp", "at": Transform3D(Basis.IDENTITY, Vector3(1, 2, 3)), "high": 0.05, "color": Color.RED, "cut": true})
	plot.words.append({"text": "Thrupp", "at": Transform3D(Basis.IDENTITY, Vector3(1, 2, 3)), "high": 0.05, "color": Color.RED, "hand": "child", "stuff": "paint", "list": true, "time": 7})
	add_child_autofree(plot)
	assert_eq(plot.get_children().map(func(one: Node) -> Array: return [one is CutWords, one is HandWords]), [[true, false], [false, true]])
	var cut: CutWords = plot.get_child(0)
	var written: HandWords = plot.get_child(1)
	assert_eq([cut.text, cut.modulate], ["Thrupp", Color.RED])
	assert_eq([written.text, written.color, written.hand, written.stuff, written.is_list, written.time], ["Thrupp", Color.RED, "child", "paint", true, 7])
	assert_not_null(cut.font)
	await wait_process_frames(1)
	for words: GeometryInstance3D in [cut, written]:
		assert_eq(words.position, Vector3(1, 2, 3))
		assert_eq(words.visibility_range_end, Plot.FAR_WORDS)
		# Six letters, of which the tallest is a capital with what is over and under it.
		assert_between(words.get_aabb().size.y, 0.05, 0.12)
		assert_between(words.get_aabb().size.x, 0.12, 0.3)


func test_a_gate_closes_by_itself_when_nobody_stands_in_it() -> void:
	var gate := PlotGate.new()
	gate.size = Vector3(1.4, 1.1, 0.08)
	gate.closes_after = 0.3
	var leaf := AnimatableBody3D.new()
	leaf.name = "Leaf"
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	shape.shape = BoxShape3D.new()
	leaf.add_child(shape)
	gate.add_child(leaf)
	var use := Interactable.new()
	use.name = "Use"
	gate.add_child(use)
	add_child_autofree(gate)
	var who := CharacterBody3D.new()
	var round := CollisionShape3D.new()
	round.shape = SphereShape3D.new()
	who.add_child(round)
	add_child_autofree(who)
	who.global_position = Vector3(0, 0.9, 0)
	gate.swing(true)
	await wait_seconds(1.3)
	assert_true(gate.is_open, "somebody stands in it")
	who.global_position = Vector3(30, 0.9, 0)
	await wait_seconds(0.5)
	assert_false(gate.is_open)
	await wait_seconds(HouseDoor.SECONDS + 0.2)
	assert_eq(leaf.rotation.y, 0.0)
	assert_false(shape.disabled, "and it is solid again")


## One bed is one crop: neighbours are much alike, and yet no two of them quite. By its place alone, so it is the same near by and from afar.
func test_the_leaves_differ_a_little_from_plant_to_plant() -> void:
	var tones := PackedFloat32Array()
	var dry := 0
	for i in 400:
		var tone := Plot.tone_at(Vector2(0.4 * (i % 20), 0.37 * (i / 20)))
		tones.append(tone)
		dry += int(tone > 1.0)
	assert_between(dry, 4, 40)
	assert_gt(Array(tones).max(), 1.0)
	assert_lt(Array(tones).min(), -0.4)
	assert_between(Array(tones).reduce(func(sum: float, tone: float) -> float: return sum + tone, 0.0) / 400.0, -0.25, 0.35)
	var plot: Plot = autofree(Plot.new())
	plot.plants = [{"plant": "leek", "places": PackedFloat32Array([0.5, 0, 0.5, 0, 1])}]
	add_child(plot)
	var drawn := plot.find_children("*", "MultiMeshInstance3D", true, false)
	assert_eq(drawn.size(), 2)
	for one: MultiMeshInstance3D in drawn:
		assert_true(one.multimesh.use_custom_data)
