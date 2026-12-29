extends "res://tests/assets/worldgen_trees_test.gd"
## What tools/worldgen/build_trees.py says of settings that are wrong. See worldgen_trees_test.gd.


## Puts the wood with glades in [param forests], and returns it.
func _add_glades(forests: Dictionary) -> Dictionary:
	forests.merge(_with_glades(), true)
	return forests.forests.wood


func test_what_is_wrong_with_the_settings_is_said() -> void:
	if not _has_world():
		return
	var wrong := {
		"there is no species palm": func(forests: Dictionary) -> void: forests.kinds["palm"] = {"crown": 3.0, "free": 1.0, "size": [1, 1]},
		"there is no ground lava": func(forests: Dictionary) -> void: forests.grounds["lava"] = 1.0,
		"there is no forest jungle": func(forests: Dictionary) -> void: forests.forests["jungle"] = forests.forests.wood,
		"unknown kind beech": func(forests: Dictionary) -> void: forests.forests.wood.layers[0].kinds["beech"] = 1.0,
		"goes by an unknown moon": func(forests: Dictionary) -> void: forests.kinds.birch.likes["moon"] = 1.0,
		"the ivy of wood has an unknown kind vine": func(forests: Dictionary) -> void:
			forests.forests.wood["ivy"] = {"on": {"oak_tall": "vine"}, "share": 0.5, "groups": [60, 0.4, 0.05]},
		"the part halls of wood goes by an unknown moon": func(forests: Dictionary) -> void: forests.forests.wood["parts"] = {"halls": {"share": 1.0, "likes": {"moon": 1.0}}},
		"the part halls of wood has an unknown layer middle": func(forests: Dictionary) -> void: forests.forests.wood["parts"] = {"halls": {"share": 1.0, "layers": {"middle": {}}}},
		"the part halls of wood has an unknown lava": func(forests: Dictionary) -> void: forests.forests.wood["parts"] = {"halls": {"share": 1.0, "ground": {"favours": {"lava": 1.0}}}},
		"the part halls of wood needs a share, or a place": func(forests: Dictionary) -> void: forests.forests.wood["parts"] = {"halls": {}},
		"the part wood of wood has an unknown glade moor": func(forests: Dictionary) -> void: _add_glades(forests).parts.wood.glades["moor"] = 1,
		"the glade lawn of wood has an unknown kind beech": func(forests: Dictionary) -> void: _add_glades(forests).glades.kinds.lawn["middle"] = {"beech": 1.0},
		"the glade lawn of wood has an unknown layer middle": func(forests: Dictionary) -> void: _add_glades(forests).glades.kinds.lawn.rim["middle"] = {},
		"the glade lawn of wood goes by an unknown moon": func(forests: Dictionary) -> void: _add_glades(forests).glades.kinds.lawn["likes"] = {"moon": 1.0},
		"the glade lawn of wood needs size": func(forests: Dictionary) -> void: _add_glades(forests).glades.kinds.lawn.erase("size"),
		"the hollow trees of wood needs becomes": func(forests: Dictionary) -> void: forests.forests.wood["hollow"] = {"apart": 50},
		"the hollow trees of wood have an unknown kind yew": func(forests: Dictionary) -> void: forests.forests.wood["hollow"] = {"apart": 50, "becomes": {"yew": ["birch"]}},
		"the hollow trees in the part halls of wood have a kind that is not hollow: birch": func(forests: Dictionary) -> void:
			forests.forests.wood["hollow"] = {"apart": 50, "becomes": {"oak_tall": ["birch"]}}
			forests.forests.wood["parts"] = {"halls": {"share": 1.0, "hollow": {"each": 5, "kinds": {"birch": 1.0}}}},
		"the rare elves of wood needs apart, kinds": func(forests: Dictionary) -> void: forests.forests.wood["rare"] = {"elves": {}},
		"the rare elves of wood has an unknown yew": func(forests: Dictionary) -> void:
			forests.forests.wood["rare"] = {"elves": {"kinds": {"birch": 1.0}, "groups": 1, "apart": 9, "becomes": ["yew"]}},
		"the tree tom has an unknown yew": func(forests: Dictionary) -> void:
			forests.forests.wood["named"] = [{"id": "tom", "name": "Tom", "why": "", "kind": "yew", "at": [0, 0]}],
		"wood is in the layout, so it can't have an \"area\"": func(forests: Dictionary) -> void: forests.forests.wood["area"] = [[0, 0], [9, 0], [9, 9]],
		"the shapes of wood have an unknown kind yew": func(forests: Dictionary) -> void: forests.forests.wood["shapes"] = {"birch": {"yew": 1.0}},
		"a kind among the shapes of wood has none": func(forests: Dictionary) -> void: forests.forests.wood["shapes"] = {"birch": {}},
		"what is stunted in wood has an unknown kind yew": func(forests: Dictionary) -> void:
			forests.forests.wood["stunted"] = {"heights": [100, 150], "size": 0.7, "becomes": {"birch": "yew"}},
		"what is stunted in wood needs two heights": func(forests: Dictionary) -> void: forests.forests.wood["stunted"] = {"heights": [150, 100], "size": 0.7, "becomes": {}},
		"what is stunted in wood needs size": func(forests: Dictionary) -> void: forests.forests.wood["stunted"] = {"heights": [100, 150], "becomes": {}},
		"193 kinds are more than the 192": func(forests: Dictionary) -> void:
			for i in 193 - forests.kinds.size():
				forests.kinds["birch_%d" % i] = forests.kinds.birch,
		"needs pitch": func(forests: Dictionary) -> void: forests.forests.wood.layers[0].erase("pitch"),
	}
	for part: String in wrong:
		var forests := _forests()
		wrong[part].call(forests)
		var built := _build(forests)
		assert_eq(built[0], 2, part)
		assert_string_contains(built[1], part)


## A forest has clearings that the coarse map calls grassland. What a part wants for its ground can lie only on land whose biome has it, so there the Gloamwood's
## swamp was a green meadow (#412).
func test_the_ground_that_a_part_asks_for_can_lie_all_over_a_forest() -> void:
	const FAVOURED := 20.0  # As -UNLESS_FAVOURED in tools/worldgen/paint.py: grounds that lie only where something favours them.
	var biomes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/ground_causes.json")).biomes
	var forests: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/forests.json")).forests
	var count := 0
	for id: String in forests:
		for part: String in forests[id].get("parts", {}):
			var favours: Dictionary = forests[id].parts[part].get("ground", {}).get("favours", {})
			for ground: String in favours:
				if favours[ground] > FAVOURED:
					count += 1
					for biome: String in ["forest", "grassland"]:
						assert_true(biomes[biome].cover == ground or biomes[biome].patches.has(ground), "%s in %s of %s, on %s" % [ground, part, id, biome])
	assert_gt(count, 0)
