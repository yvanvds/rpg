extends GutTest
## The people of the towns (data/towns/, scripts/world/town_records.gd): that every town's file agrees with
## itself and with the world, and that its page for the owner (docs/towns/) agrees with the file.

const WorldDataScript := preload("res://scripts/world/world_data.gd")
const HONEYWELL := "honeywell"
const REEDBY := "reedby"
const GOLDTHORPE := "goldthorpe"


## A town of two households with nothing wrong in it: old Ann with her son Bo, and next door her daughter Cy with Di, who has a stair.
static func _town() -> Dictionary:
	return {
		"id": "ham", "name": "Ham", "about": "A.", "beginning": "B.", "worry": "W.",
		"builds_with": {"footing": "f", "frame": "f", "walls": "w", "roof": "r"}, "landmarks": {"well": "The well."},
		"customs": [], "has": [{"what": "a baker", "households": ["ash"]}], "lacks": [{"what": "a smith", "go_to": "farport", "how": "On foot."}],
		"quirks": [], "big_thing": {"id": "it", "name": "It", "keeper": "ann_ash", "what": "W.", "story": "S."},
		"households": [
			_household("ash", [_person("ann_ash", 60), _person("bo_ash", 30, ["ann_ash"])], {"far_from": ["well"]}, [
				{"kind": "first_room", "years_ago": 50, "why": "W.", "rooms": [_room("kitchen", 0, ["ann_ash", "bo_ash"], true)]},
				{"kind": "porch", "years_ago": 0, "why": "W.", "side": "front", "view": "well", "against": "kitchen", "rooms": []}]),
			_household("birch", [_person("cy_birch", 25, ["ann_ash"], "di_birch"), _person("di_birch", 26, [], "cy_birch")], {"near": ["ash"]}, [
				{"kind": "first_room", "years_ago": 50, "why": "W.", "rooms": [_room("kitchen", 0, [], true)]},
				{"kind": "roof_room", "years_ago": 5, "why": "W.", "against": "kitchen", "for": ["cy_birch"], "stair": {"kind": "ladder", "from": "kitchen"}, "rooms": [_room("loft", 1, ["cy_birch"])]},
				{"kind": "wing", "years_ago": 4, "why": "W.", "side": "left", "against": "kitchen", "through": "loft", "rooms": [_room("far_loft", 1, ["di_birch"])]}]),
		],
		"ties": [{"kind": "kin", "between": ["ash", "birch"], "people": ["bo_ash", "di_birch"], "what": "W."},
			{"kind": "works_for", "between": ["ash", "birch"], "people": ["bo_ash"], "what": "W."}],
		"beyond": [{"settlement": "farport", "kind": "trade", "households": ["ash"], "what": "W."}],
	}


static func _person(id: String, age: int, parents := [], partner := "") -> Dictionary:
	var person := {"id": id, "name": id.capitalize(), "age": age, "race": "human", "pronouns": "they", "about": "A."}
	if not parents.is_empty():
		person["parents"] = parents
	if partner != "":
		person["partner"] = partner
	return person


static func _room(id: String, level: int, sleeps := [], hearth := false) -> Dictionary:
	return {"id": id, "name": id, "floor": level, "use": "living", "hearth": hearth, "sleeps": sleeps}


static func _household(id: String, people: Array, places: Dictionary, history: Array) -> Dictionary:
	var plot := {"lies": "L.", "near": [], "far_from": [], "edge": "E.", "garden": "G.", "yard": {"for": "F.", "has": []}, "state": "S."}
	plot.merge(places, true)
	return {"id": id, "name": id.capitalize(), "means": "poor", "came": 40, "lives_from": "L.", "about": "A.", "people": people, "gone": [],
		"house": {"called": "C.", "kind": "cottage", "door": "red", "chimneys": "one", "looks": "L.", "history": history}, "plot": plot}


static func _around() -> Dictionary:
	return {"settlements": {"ham": {"id": "ham", "name": "Ham", "people": ["human"], "others": []}, "farport": {"id": "farport", "name": "Farport", "people": ["gnome", "elf"]}},
		"npcs": {}}


func test_every_town_agrees_with_itself_and_with_the_world() -> void:
	var around := TownRecords.world_around()
	var towns: Array[Dictionary] = []
	assert_has(TownRecords.ids(), HONEYWELL)
	for id in TownRecords.ids():
		var town := TownRecords.read(id)
		assert_eq(town.get("id"), id, "the id of %s.json" % id)
		var problems := TownRecords.problems(town, around)
		assert_eq(problems, PackedStringArray(), "%s:\n%s" % [id, "\n".join(problems)])
		if problems.is_empty():
			towns.append(town)
	assert_eq(TownRecords.shared_ids(towns), PackedStringArray(), "a person's id is used once in the world")
	assert_eq(TownRecords.disagreements(towns), PackedStringArray(), "the towns agree on what is between them")


func test_the_page_of_every_town_tells_of_everybody() -> void:
	var world_doc := FileAccess.get_file_as_string("res://docs/WORLD.md")
	for id in TownRecords.ids():
		var page := FileAccess.get_file_as_string("res://docs/towns/%s.md" % id)
		var words := " ".join(page.replace("**", "").replace("\n", " ").split(" ", false))
		var town := TownRecords.read(id)
		assert_string_contains(world_doc, "(towns/%s.md)" % id, "docs/WORLD.md links the page of %s" % id)
		assert_string_contains(words, town.big_thing.name)
		for household: Dictionary in town.households:
			assert_string_contains(page, "### %s\n" % household.name)
			for person: Dictionary in household.people:
				assert_string_contains(words, "%s (%d)" % [str(person.name).get_slice(" ", 0), person.age], "%s with their age" % person.name)
			for person: Dictionary in household.gone:
				assert_string_contains(page, str(person.name).get_slice(" ", 0), "%s, who is gone" % person.name)


func test_honeywell_has_houses_for_poor_and_better_off() -> void:
	var town := TownRecords.read(HONEYWELL)
	assert_between(town.households.size(), 10, 15, "about 12 households")
	var kinds := {}
	var races := {}
	for household: Dictionary in town.households:
		kinds[household.house.kind] = true
		for person: Dictionary in household.people:
			races[person.race] = true
	for kind: String in ["hovel", "cottage", "farmhouse"]:
		assert_has(kinds, kind)
	assert_eq(races.keys(), ["human", "fairy"], "as the layout says")


func test_reedby_lives_on_the_water_and_has_a_gnomes_house() -> void:
	var town := TownRecords.read(REEDBY)
	assert_between(town.households.size(), 18, 22, "about 20 households")
	var on_piles := 0
	var races := {}
	var for_gnomes := {}
	for household: Dictionary in town.households:
		if "over the water" in household.house.history[0].get("built_of", {}).get("footing", ""):
			on_piles += 1
		for person: Dictionary in household.people:
			races[person.race] = true
		for step: Dictionary in household.house.history:
			if step.get("sized_for", "") == "gnome":
				for_gnomes[household.id] = true
	assert_between(on_piles, 3, 10, "some houses stand on piles")
	assert_eq(races.keys(), ["human", "gnome"], "as the layout says")
	assert_eq(for_gnomes.keys(), ["tumblewick", "plum"])
	var everyone := TownRecords.everyone(town)
	var opinions := {}
	for side: Dictionary in town.big_thing.sides:
		assert_true(everyone.has(side.who) and not everyone[side.who].has("how"), "%s lives here" % side.who)
		opinions[side.for] = true
	assert_eq(opinions.size(), 2, "some are for the walking boat, and some against")


func test_nobody_of_a_town_is_in_the_game_yet() -> void:
	var world: WorldDataScript = autofree(WorldDataScript.new())
	world.load_dir(WorldDataScript.DEFAULT_DIR)
	for id in TownRecords.ids():
		for person: String in TownRecords.everyone(TownRecords.read(id)):
			assert_eq(world.get_npc(person), {}, person)


func test_a_good_town_has_no_problems() -> void:
	assert_eq(TownRecords.problems(_town(), _around()), PackedStringArray())


## One change to the good town for each case, and what is said of it.
func test_each_problem_is_one_line() -> void:
	var cases := {
		"$.households[0]: missing required property \"plot\"": func(t: Dictionary) -> void: t.households[0].erase("plot"),
		"two people \"bo_ash\"": func(t: Dictionary) -> void: t.households[0].people.append(_person("bo_ash", 30, ["ann_ash"])),
		"\"Bo Ash\" is no id: lower case, with underscores": func(t: Dictionary) -> void: t.households[0].gone = [
			{"id": "Bo Ash", "name": "B", "age": 3, "race": "human", "pronouns": "he", "about": "A.", "how": "died", "years_ago": 1}],
		"bo_ash: partner \"nobody\" doesn't exist": func(t: Dictionary) -> void: t.households[0].people[1].partner = "nobody",
		"cy_birch: di_birch doesn't name them as partner": func(t: Dictionary) -> void: t.households[1].people[1].erase("partner"),
		"di_birch: too young for a partner": func(t: Dictionary) -> void: t.households[1].people[1].age = 17,
		"bo_ash: parent \"nobody\" doesn't exist": func(t: Dictionary) -> void: t.households[0].people[1].parents = ["ann_ash", "nobody"],
		"bo_ash: only 17 years younger than parent ann_ash": func(t: Dictionary) -> void: t.households[0].people[1].age = 43,
		"$.households[0].people[1]: missing required property \"pronouns\"": func(t: Dictionary) -> void: t.households[0].people[1].erase("pronouns"),
		"$.households[0].gone[0]: missing required property \"pronouns\"": func(t: Dictionary) -> void: t.households[0].gone = [
			{"id": "old_ash", "name": "O", "age": 50, "race": "human", "about": "A.", "how": "died", "years_ago": 3}],
		"bo_ash: their half is human, and so is their race": func(t: Dictionary) -> void: t.households[0].people[1].half = "human",
		"bo_ash: the layout has no mermaid anywhere": func(t: Dictionary) -> void: t.households[0].people[1].half = "mermaid",
		"bo_ash: born after parent old_ash was gone": func(t: Dictionary) -> void:
			t.households[0].people[1].parents = ["ann_ash", "old_ash"]
			t.households[0].gone = [{"id": "old_ash", "name": "O", "age": 50, "race": "human", "pronouns": "he", "about": "A.", "how": "died", "years_ago": 32}],
		"bo_ash: the layout has no gnome in Ham": func(t: Dictionary) -> void: t.households[0].people[1].race = "gnome",
		"big_thing: keeper \"nobody\" doesn't live here": func(t: Dictionary) -> void: t.big_thing.keeper = "nobody",
		"has: household \"oak\" doesn't exist": func(t: Dictionary) -> void: t.has[0].households = ["oak"],
		"lacks: \"moon\" is no other settlement": func(t: Dictionary) -> void: t.lacks[0].go_to = "moon",
		"beyond: \"ham\" is no other settlement": func(t: Dictionary) -> void: t.beyond[0].settlement = "ham",
		"birch: plot: \"oak\" is no other household and no landmark": func(t: Dictionary) -> void: t.households[1].plot.near = ["oak"],
		"tie works_for of ash and birch: \"nobody\" doesn't live in either": func(t: Dictionary) -> void: t.ties[1].people = ["bo_ash", "nobody"],
		"tie works_for of ash and birch: nobody of the first household works": func(t: Dictionary) -> void: t.ties[1].people = ["cy_birch"],
		"tie friend of ash and birch: names nobody of one of them": func(t: Dictionary) -> void: t.ties[1].merge({"kind": "friend"}, true),
		"cy_birch and their parent ann_ash live apart, and their households have no tie of kin": func(t: Dictionary) -> void: t.ties.remove_at(0),
		"tie kin of ash and birch: bo_ash and di_birch are no family": func(t: Dictionary) -> void: t.households[1].people[0].erase("parents"),
		"ash: came 60 years ago, before the house was there": func(t: Dictionary) -> void: t.households[0].came = 60,
		"ash: the first room has no hearth": func(t: Dictionary) -> void: t.households[0].house.history[0].rooms[0].hearth = false,
		"ash: \"bo_ash\" sleeps nowhere": func(t: Dictionary) -> void: t.households[0].house.history[0].rooms[0].sleeps = ["ann_ash"],
		"birch: wing of 4 years ago: \"cy_birch\" sleeps in far_loft, and elsewhere too": func(t: Dictionary) -> void:
			t.households[1].house.history[2].rooms[0].sleeps = ["di_birch", "cy_birch"],
		"birch: wing of 9 years ago: the history isn't in order": func(t: Dictionary) -> void: t.households[1].house.history[2].years_ago = 9,
		"birch: roof_room of 5 years ago: no way to loft": func(t: Dictionary) -> void: t.households[1].house.history[1].erase("stair"),
		"birch: roof_room of 5 years ago: its stair leads to no room of it": func(t: Dictionary) -> void: t.households[1].house.history[1].stair_to = "cellar",
		"birch: wing of 4 years ago: kitchen is on another floor": func(t: Dictionary) -> void: t.households[1].house.history[2].through = "kitchen",
		"birch: wing of 4 years ago: \"against\" names no older room": func(t: Dictionary) -> void: t.households[1].house.history[2].against = "hall",
		"birch: wing of 4 years ago: needs a side": func(t: Dictionary) -> void: t.households[1].house.history[2].erase("side"),
		"birch: wing of 4 years ago: the left of kitchen is taken": func(t: Dictionary) -> void:
			t.households[1].house.history[1] = {"kind": "bay", "years_ago": 5, "why": "W.", "side": "left", "against": "kitchen",
				"stair": {"kind": "ladder", "from": "kitchen"}, "rooms": [_room("loft", 1, ["cy_birch"])]},
		"birch: wing of 4 years ago: the back of kitchen is taken": func(t: Dictionary) -> void:
			for years: int in [6, 5]:
				t.households[1].house.history.insert(1 if years == 6 else 2, {"kind": "lean_to", "years_ago": years, "why": "W.", "side": "back", "against": "kitchen", "rooms": [_room("shed_%d" % years, 0)]})
			t.households[1].house.history[4].side = "back",
		"birch: roof_room of 5 years ago: loft is on floor 0": func(t: Dictionary) -> void:
			t.households[1].house.history[1].rooms[0].floor = 0
			t.households[1].house.history[2].through = "loft"
			t.households[1].house.history[2].rooms[0].floor = 0,
		"birch: roof_room of 28 years ago: cy_birch wasn't born": func(t: Dictionary) -> void: t.households[1].house.history[1].years_ago = 28,
		"birch: roof_room of 5 years ago: only a floor that was put on the house sags at a corner": func(t: Dictionary) -> void: t.households[1].house.history[1].sags = "back_left",
		"birch: wing of 4 years ago: only a porch or a gallery has a view": func(t: Dictionary) -> void: t.households[1].house.history[2].view = "well",
		"birch: roof_room of 5 years ago: sized for a gnome, and none lives there": func(t: Dictionary) -> void:
			t.households[1].house.history[1].sized_for = "gnome",
		"birch: moat of 4 years ago: no kind of addition": func(t: Dictionary) -> void:
			t.households[1].house.history[2].kind = "moat"
			t.households[1].house.history[1].rooms[0].sleeps = ["cy_birch", "di_birch"],
	}
	for problem: String in cases:
		var town := _town()
		cases[problem].call(town)
		var problems := TownRecords.problems(town, _around())
		assert_eq(Array(problems), [problem])


func test_a_child_of_two_peoples_has_something_of_each_parent() -> void:
	var around := _around()
	around.settlements.ham.others = ["gnome"]
	var town := _town()
	town.households[1].people[0].age = 35
	town.households[1].people[1].merge({"race": "gnome", "age": 36}, true)
	town.households[1].people.append(_person("ed_birch", 3, ["cy_birch", "di_birch"]))
	town.households[1].house.history[0].rooms[0].sleeps = ["ed_birch"]
	assert_eq(TownRecords.problems(town, around), PackedStringArray(), "a child without a half may be adopted")
	town.households[1].people[2].half = "gnome"
	assert_eq(TownRecords.problems(town, around), PackedStringArray())
	# The layout knows elves, but not in this town: half of somebody may come from elsewhere, if a parent does.
	town.households[1].people[2].half = "elf"
	assert_eq(Array(TownRecords.problems(town, around)), ["ed_birch: human and half elf, and parent di_birch is neither", "ed_birch: elf, and neither parent is"])
	town.households[1].people[1].half = "elf"
	assert_eq(TownRecords.problems(town, around), PackedStringArray())


func test_a_parent_may_be_eighteen_years_older() -> void:
	var town := _town()
	town.households[0].people[1].age = 42
	assert_eq(TownRecords.problems(town, _around()), PackedStringArray())


func test_a_sheet_is_about_the_same_person() -> void:
	var around := _around()
	around.npcs["bo_ash"] = {"name": "Bo Ash", "age": 30.0, "race": "human"}
	assert_eq(TownRecords.problems(_town(), around), PackedStringArray())
	around.npcs.bo_ash.age = 31.0
	assert_eq(Array(TownRecords.problems(_town(), around)), ["bo_ash: another age than in their sheet"])


func test_an_id_is_used_in_one_town() -> void:
	var other := _town()
	other.households.remove_at(1)
	assert_eq(Array(TownRecords.shared_ids([_town(), other])), ["ann_ash", "bo_ash"])


func test_two_towns_name_the_same_ties() -> void:
	var here := _town()
	var there := _town()
	there.id = "farport"
	there.beyond = [{"settlement": "ham", "kind": "trade", "what": "W."}, {"settlement": "elsewhere", "kind": "kin", "what": "W."}]
	assert_eq(TownRecords.disagreements([here, there]), PackedStringArray(), "nothing is asked of a town without a file")
	there.beyond[0].kind = "kin"
	assert_eq(Array(TownRecords.disagreements([here, there])),
		["ham names a tie of trade with farport, which doesn't", "farport names a tie of kin with ham, which doesn't"])


func test_goldthorpe_has_a_mansion_and_people_who_work_for_it() -> void:
	var town := TownRecords.read(GOLDTHORPE)
	assert_between(town.households.size(), 32, 38, "about 35 households")
	var means := {}
	var kinds := {}
	var races := {}
	for household: Dictionary in town.households:
		means[household.means] = true
		kinds[household.house.kind] = true
		for person: Dictionary in household.people:
			races[person.race] = true
	for how: String in ["poor", "getting_by", "comfortable", "well_off", "rich"]:
		assert_has(means, how)
	for kind: String in ["hovel", "cottage", "house", "farmhouse", "mansion"]:
		assert_has(kinds, kind)
	races.erase("human")
	assert_eq_deep(races, {"gnome": true, "dwarf": true})

	var hall: Dictionary = town.households[0].house
	assert_eq(hall.kind, "mansion")
	assert_eq(hall.history[0].rooms.size(), 1, "it began as one room")
	assert_gt(hall.history.size(), 8, "it grew addition by addition")
	var rooms := 0
	for step: Dictionary in hall.history:
		rooms += step.rooms.size()
	assert_between(rooms, 25, 40, "about thirty rooms")

	var work_for_it := 0
	for tie: Dictionary in town.ties:
		if tie.kind == "works_for" and tie.between[1] == town.households[0].id:
			work_for_it += 1
	assert_gt(work_for_it, 7, "many work for the mansion")

	var everyone := TownRecords.everyone(town)
	for horse: Dictionary in town.big_thing.horses:
		assert_true(everyone.has(horse.owner), "%s has an owner here" % horse.name)
	for cheat: Dictionary in town.big_thing.cheating:
		assert_true(everyone.has(cheat.who) and not everyone[cheat.who].has("how"), "%s lives here" % cheat.who)
		assert_ne(cheat.trace, "", "one can find out about %s" % cheat.who)


func test_honeywell_and_reedby_find_at_goldthorpe_what_they_lack() -> void:
	var there := ""
	for trade: Dictionary in TownRecords.read(GOLDTHORPE).has:
		there += trade.what + "\n"
	for id: String in [HONEYWELL, REEDBY]:
		var town := TownRecords.read(id)
		var goes := 0
		for need: Dictionary in town.lacks:
			if need.get("go_to", "") == GOLDTHORPE:
				goes += 1
				var trade: String = str(need.what).get_slice(" ", 1)
				assert_string_contains(there, trade, "%s goes to Goldthorpe for %s" % [town.name, need.what])
		assert_gt(goes, 1, "%s needs Goldthorpe" % town.name)
