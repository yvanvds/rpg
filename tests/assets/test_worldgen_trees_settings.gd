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
		"129 kinds are more than the 128": func(forests: Dictionary) -> void:
			for i in 129 - forests.kinds.size():
				forests.kinds["birch_%d" % i] = forests.kinds.birch,
		"needs pitch": func(forests: Dictionary) -> void: forests.forests.wood.layers[0].erase("pitch"),
	}
	for part: String in wrong:
		var forests := _forests()
		wrong[part].call(forests)
		var built := _build(forests)
		assert_eq(built[0], 2, part)
		assert_string_contains(built[1], part)
