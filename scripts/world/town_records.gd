class_name TownRecords
extends RefCounted
## The records of a town: who lives there, in what kind of house, and how it grew
## (data/towns/<town id>.json; docs/design/towns.md, "How a town is written down").
##
## [codeblock]
## var town := TownRecords.read("honeywell")
## var problems := TownRecords.problems(town, TownRecords.world_around())
## [/codeblock]
##
## The houses and the yards of a town are made from this, and later the sheets of its people. The game
## itself doesn't read it: nobody of these towns is in the world or in a prompt yet.
##
## [method problems] checks that a file agrees with itself (ages, families, who sleeps where, how one
## gets to each room, ties) and with the world round it (the layout's settlements and peoples, the ids of
## the other towns, the NPCs and the voices). Each problem is one line.

const DIR := "res://data/towns"
const LAYOUT := "res://data/world/layout.json"

const MEANS: Array[String] = ["poor", "getting_by", "comfortable", "well_off", "rich"]
const HOUSES: Array[String] = ["hovel", "cottage", "house", "farmhouse", "mansion", "other"]
const USES: Array[String] = ["living", "bedroom", "guests", "work", "shop", "store", "animals", "passage"]
const SIDES: Array[String] = ["left", "right", "front", "back"]
const STAIRS: Array[String] = ["inside", "outside", "ladder"]
const CORNERS: Array[String] = ["front_left", "front_right", "back_left", "back_right"]
const TIES: Array[String] = ["kin", "friend", "quarrel", "works_for", "trades_with"]
const PRONOUNS: Array[String] = ["he", "she", "they"]
const BEYOND: Array[String] = ["kin", "friend", "quarrel", "trade"]
## What a house's history is made of. "side": it stands against one side of an older room. "rooms": it has
## one or more. "floors": the floors that those may be on.
const KINDS := {
	"first_room": {"side": false, "rooms": true, "floors": [0]},
	"bay": {"side": true, "rooms": true, "floors": [0, 1]},
	"wing": {"side": true, "rooms": true, "floors": [0, 1]},
	"lean_to": {"side": true, "rooms": true, "floors": [0]},
	"shed": {"side": true, "rooms": true, "floors": [0]},
	"gate_room": {"side": true, "rooms": true, "floors": [1]},
	"upper_floor": {"side": false, "rooms": true, "floors": [1, 2]},
	"roof_room": {"side": false, "rooms": true, "floors": [1, 2]},
	"turret": {"side": false, "rooms": true, "floors": [1, 2, 3]},
	"cellar": {"side": false, "rooms": true, "floors": [-1]},
	"porch": {"side": true, "rooms": false},
	"gallery": {"side": true, "rooms": false},
	"change": {"side": false, "rooms": false},
}

## A parent is at least this much older than a child, and a married person at least this old.
const PARENT_YEARS := 18
const MARRIED_AGE := 18
## Kin are at most this many steps apart (parent, child, husband or wife).
const KIN_STEPS := 4

const TEXT := {"type": "string", "minLength": 1}
const TEXTS := {"type": "array", "items": TEXT}
const YEARS := {"type": "integer", "minimum": 0}
const PERSON := {
	"id": TEXT, "name": TEXT, "age": YEARS, "race": TEXT, "half": TEXT, "about": TEXT,
	"pronouns": {"type": "string", "enum": PRONOUNS}, "partner": TEXT, "parents": {"type": "array", "items": TEXT, "minItems": 1, "maxItems": 2},
}
const PERSON_NEEDS: Array[String] = ["id", "name", "age", "race", "pronouns", "about"]
const STAIR := {"type": "object", "additionalProperties": false, "required": ["kind", "from"],
	"properties": {"kind": {"type": "string", "enum": STAIRS}, "from": TEXT}}
const ROOM := {"type": "object", "additionalProperties": false, "required": ["id", "name", "floor", "use"], "properties": {
	"id": TEXT, "name": TEXT, "floor": {"type": "integer", "minimum": -1, "maximum": 3},
	"use": {"type": "string", "enum": USES}, "hearth": {"type": "boolean"}, "sleeps": TEXTS, "over": TEXT}}
const STEP := {"type": "object", "additionalProperties": false, "required": ["kind", "years_ago", "why", "rooms"], "properties": {
	"kind": TEXT, "years_ago": YEARS, "why": TEXT, "side": {"type": "string", "enum": SIDES}, "against": TEXT,
	"for": TEXTS, "stair": STAIR, "stair_to": TEXT, "through": TEXT, "unfinished": TEXT, "sized_for": TEXT, "rooms": {"type": "array", "items": ROOM},
	"built_of": {"type": "object", "additionalProperties": TEXT}, "sags": {"type": "string", "enum": CORNERS}, "view": TEXT}}
const HOUSE := {"type": "object", "additionalProperties": false, "required": ["called", "kind", "door", "chimneys", "looks", "history"],
	"properties": {"called": TEXT, "kind": {"type": "string", "enum": HOUSES}, "door": TEXT, "chimneys": TEXT, "looks": TEXT,
		"history": {"type": "array", "minItems": 1, "items": STEP}}}
const PLOT := {"type": "object", "additionalProperties": false,
	"required": ["lies", "near", "far_from", "edge", "garden", "yard", "state"], "properties": {
		"lies": TEXT, "near": TEXTS, "far_from": TEXTS, "edge": TEXT, "garden": TEXT, "state": TEXT,
		"yard": {"type": "object", "additionalProperties": false, "required": ["for", "has"], "properties": {"for": TEXT, "has": TEXTS}}}}
const HOUSEHOLD := {"type": "object", "additionalProperties": false,
	"required": ["id", "name", "means", "came", "lives_from", "about", "people", "gone", "house", "plot"], "properties": {
		"id": TEXT, "name": TEXT, "means": {"type": "string", "enum": MEANS}, "came": YEARS, "lives_from": TEXT, "about": TEXT,
		"people": {"type": "array", "minItems": 1, "items": {"type": "object", "additionalProperties": false,
			"required": PERSON_NEEDS, "properties": PERSON}},
		"gone": {"type": "array", "items": {"type": "object", "required": PERSON_NEEDS + ["how", "years_ago"],
			"properties": {"id": TEXT, "name": TEXT, "age": YEARS, "race": TEXT, "half": TEXT, "about": TEXT, "partner": TEXT,
				"pronouns": {"type": "string", "enum": PRONOUNS},
				"parents": TEXTS, "how": {"type": "string", "enum": ["died", "left"]}, "years_ago": YEARS}, "additionalProperties": false}},
		"house": HOUSE, "plot": PLOT}}
const NAMED := {"type": "object", "additionalProperties": false, "required": ["id", "name", "what"],
	"properties": {"id": TEXT, "name": TEXT, "what": TEXT, "households": TEXTS}}
const TOWN := {"type": "object", "additionalProperties": false, "required": ["id", "name", "about", "beginning", "worry", "builds_with",
		"landmarks", "customs", "has", "lacks", "quirks", "big_thing", "households", "ties", "beyond"], "properties": {
	"_comment": TEXT, "id": TEXT, "name": TEXT, "about": TEXT, "beginning": TEXT, "worry": TEXT,
	"builds_with": {"type": "object", "required": ["footing", "frame", "walls", "roof"], "additionalProperties": TEXT},
	"landmarks": {"type": "object", "additionalProperties": TEXT},
	"customs": {"type": "array", "items": NAMED}, "quirks": {"type": "array", "items": NAMED},
	"has": {"type": "array", "minItems": 1, "items": {"type": "object", "additionalProperties": false, "required": ["what", "households"],
		"properties": {"what": TEXT, "households": {"type": "array", "minItems": 1, "items": TEXT}}}},
	"lacks": {"type": "array", "minItems": 1, "items": {"type": "object", "additionalProperties": false, "required": ["what", "how"],
		"properties": {"what": TEXT, "go_to": TEXT, "how": TEXT}}},
	"big_thing": {"type": "object", "required": ["id", "name", "keeper", "what", "story"], "properties": {
		"id": TEXT, "name": TEXT, "keeper": TEXT, "what": TEXT, "story": TEXT}},
	"households": {"type": "array", "minItems": 1, "items": HOUSEHOLD},
	"ties": {"type": "array", "items": {"type": "object", "additionalProperties": false, "required": ["kind", "between", "people", "what"],
		"properties": {"kind": {"type": "string", "enum": TIES}, "between": {"type": "array", "minItems": 2, "maxItems": 2, "items": TEXT},
			"people": {"type": "array", "minItems": 1, "items": TEXT}, "what": TEXT}}},
	"beyond": {"type": "array", "items": {"type": "object", "additionalProperties": false, "required": ["settlement", "kind", "households", "what"],
		"properties": {"settlement": TEXT, "kind": {"type": "string", "enum": BEYOND}, "households": TEXTS, "what": TEXT}}}}}


## The ids of the towns whose people are written down.
static func ids() -> PackedStringArray:
	var found := PackedStringArray()
	for file in DirAccess.get_files_at(DIR):
		if file.ends_with(".json"):
			found.append(file.get_basename())
	return found


## The records of the town [param id], or {} when there are none or they are no JSON object.
static func read(id: String) -> Dictionary:
	return _object(DIR.path_join(id + ".json"))


## What [method problems] compares a town with: [code]"settlements"[/code], those of the layout by id, and
## [code]"npcs"[/code], every sheet of an NPC or a voice by id.
static func world_around() -> Dictionary:
	var around := {"settlements": {}, "npcs": {}}
	for one: Dictionary in _object(LAYOUT).get("settlements", []):
		around.settlements[one.id] = one
	for dir: String in ["res://data/npcs", "res://data/voices"]:
		for file in DirAccess.get_files_at(dir):
			if file.ends_with(".json"):
				around.npcs[file.get_basename()] = _object(dir.path_join(file))
	return around


## Everyone of [param town] by id, those who are gone too. Each has their sheet's fields, and also "household"
## and "born", how many years ago.
static func everyone(town: Dictionary) -> Dictionary:
	var all := {}
	for household: Dictionary in town.households:
		for person: Dictionary in household.people + household.gone:
			var one := person.duplicate()
			one["household"] = household.id
			one["born"] = person.age + person.get("years_ago", 0)
			all[person.id] = one
	return all


## The ids that are in more than one of [param towns]: a person's id is used once in the whole world.
static func shared_ids(towns: Array[Dictionary]) -> PackedStringArray:
	var seen := {}
	var shared := PackedStringArray()
	for town in towns:
		for id: String in everyone(town):
			if seen.has(id):
				shared.append(id)
			seen[id] = true
	return shared


## What [param towns] say of each other that doesn't agree, one line for each: when one names a tie of a kind with
## another of them, so does the other.
static func disagreements(towns: Array[Dictionary]) -> PackedStringArray:
	var said := {}
	for town in towns:
		said[town.id] = {}
		for tie: Dictionary in town.beyond:
			said[town.id]["%s with %s" % [tie.kind, tie.settlement]] = tie
	var found := PackedStringArray()
	for id: String in said:
		for tie: Dictionary in said[id].values():
			if said.has(tie.settlement) and not said[tie.settlement].has("%s with %s" % [tie.kind, id]):
				found.append("%s names a tie of %s with %s, which doesn't" % [id, tie.kind, tie.settlement])
	return found


## All that is wrong with [param town], one line for each problem.
static func problems(town: Dictionary, around: Dictionary) -> PackedStringArray:
	var shape := JsonSchemaLite.validate(town, TOWN)
	if shape != "":
		return PackedStringArray([shape])
	var found := PackedStringArray()
	var all := everyone(town)
	var households := {}
	var ids_seen := {}
	for household: Dictionary in town.households:
		if households.has(household.id):
			found.append("two households \"%s\"" % household.id)
		households[household.id] = household
		for person: Dictionary in household.people + household.gone:
			if ids_seen.has(person.id):
				found.append("two people \"%s\"" % person.id)
			ids_seen[person.id] = true
	for id: String in ids_seen.keys() + households.keys():
		if id != id.to_snake_case() or not id.is_valid_ascii_identifier():
			found.append("\"%s\" is no id: lower case, with underscores" % id)
	_check_families(all, found)
	_check_world(town, all, around, found)
	_check_town(town, households, all, around, found)
	_check_ties(town, households, all, found)
	for household: Dictionary in town.households:
		_check_house(household, all, found)
	return found


static func _check_families(all: Dictionary, found: PackedStringArray) -> void:
	for id: String in all:
		var person: Dictionary = all[id]
		if person.has("partner"):
			var partner: Dictionary = all.get(person.partner, {})
			if partner.is_empty():
				found.append("%s: partner \"%s\" doesn't exist" % [id, person.partner])
			elif person.partner == id or partner.get("partner", "") != id:
				found.append("%s: %s doesn't name them as partner" % [id, person.partner])
			elif person.age < MARRIED_AGE:
				found.append("%s: too young for a partner" % id)
		for parent_id: String in person.get("parents", []):
			var parent: Dictionary = all.get(parent_id, {})
			if parent.is_empty():
				found.append("%s: parent \"%s\" doesn't exist" % [id, parent_id])
			elif parent.born - person.born < PARENT_YEARS:
				found.append("%s: only %d years younger than parent %s" % [id, parent.born - person.born, parent_id])
			elif person.born + 1 < parent.get("years_ago", 0):
				found.append("%s: born after parent %s was gone" % [id, parent_id])
		if person.has("half"):
			_check_half(id, all, found)


## Somebody of two peoples has something of each parent, and nothing that neither of them is. Who has no "half" isn't
## compared with their parents: they may be adopted.
static func _check_half(id: String, all: Dictionary, found: PackedStringArray) -> void:
	var person: Dictionary = all[id]
	if person.half == person.race:
		found.append("%s: their half is %s, and so is their race" % [id, person.half])
		return
	var mine := _peoples(person)
	var of_parents: Array[String] = []
	var known := 0
	for parent_id: String in person.get("parents", []):
		if not all.has(parent_id):
			continue
		known += 1
		var theirs := _peoples(all[parent_id])
		of_parents.append_array(theirs)
		if not mine.any(func(people: String) -> bool: return people in theirs):
			found.append("%s: %s and half %s, and parent %s is neither" % [id, person.race, person.half, parent_id])
	if known == 2:
		for people in mine:
			if not people in of_parents:
				found.append("%s: %s, and neither parent is" % [id, people])


static func _peoples(person: Dictionary) -> Array[String]:
	var peoples: Array[String] = [person.race]
	if person.has("half"):
		peoples.append(person.half)
	return peoples


static func _check_world(town: Dictionary, all: Dictionary, around: Dictionary, found: PackedStringArray) -> void:
	var here: Dictionary = around.settlements.get(town.id, {})
	if here.is_empty():
		found.append("\"%s\" is no settlement of the layout" % town.id)
		return
	if here.name != town.name:
		found.append("its name in the layout is \"%s\"" % here.name)
	var peoples := {}
	for settlement: Dictionary in around.settlements.values():
		for people: String in settlement.get("people", []) + settlement.get("others", []):
			peoples[people] = true
	for id: String in all:
		var person: Dictionary = all[id]
		if not person.race in here.people + here.others:
			found.append("%s: the layout has no %s in %s" % [id, person.race, town.name])
		# The other half may be of a people that lives elsewhere.
		if person.has("half") and not peoples.has(person.half):
			found.append("%s: the layout has no %s anywhere" % [id, person.half])
		# Once somebody has a sheet, it is about the same person.
		var sheet: Dictionary = around.npcs.get(id, {})
		for field: String in ["name", "age", "race"]:
			if not sheet.is_empty() and sheet.get(field) != person[field]:
				found.append("%s: another %s than in their sheet" % [id, field])


static func _check_town(town: Dictionary, households: Dictionary, all: Dictionary, around: Dictionary, found: PackedStringArray) -> void:
	var living: Dictionary = all.get(town.big_thing.keeper, {})
	if living.is_empty() or living.has("how"):
		found.append("big_thing: keeper \"%s\" doesn't live here" % town.big_thing.keeper)
	for list: String in ["customs", "has", "quirks", "beyond"]:
		for entry: Dictionary in town[list]:
			for id: String in entry.get("households", []):
				if not households.has(id):
					found.append("%s: household \"%s\" doesn't exist" % [list, id])
	for entry: Dictionary in town.lacks:
		if entry.has("go_to") and (entry.go_to == town.id or not around.settlements.has(entry.go_to)):
			found.append("lacks: \"%s\" is no other settlement" % entry.go_to)
	for entry: Dictionary in town.beyond:
		if entry.settlement == town.id or not around.settlements.has(entry.settlement):
			found.append("beyond: \"%s\" is no other settlement" % entry.settlement)
	for household: Dictionary in town.households:
		for step: Dictionary in household.house.history:
			if step.has("sized_for") and not household.people.any(func(person: Dictionary) -> bool: return person.race == step.sized_for):
				found.append("%s: %s of %d years ago: sized for a %s, and none lives there" % [household.id, step.kind, step.years_ago, step.sized_for])
		for place: String in household.plot.near + household.plot.far_from:
			if place == household.id or not (households.has(place) or town.landmarks.has(place)):
				found.append("%s: plot: \"%s\" is no other household and no landmark" % [household.id, place])


static func _check_ties(town: Dictionary, households: Dictionary, all: Dictionary, found: PackedStringArray) -> void:
	var kin_pairs := {}
	for tie: Dictionary in town.ties:
		var name := "tie %s of %s" % [tie.kind, " and ".join(tie.between)]
		var from_here := {}
		if tie.between[0] == tie.between[1]:
			found.append("%s: one household" % name)
		for id: String in tie.between:
			if not households.has(id):
				found.append("%s: household \"%s\" doesn't exist" % [name, id])
		for id: String in tie.people:
			var person: Dictionary = all.get(id, {})
			if person.is_empty() or person.has("how") or not person.household in tie.between:
				found.append("%s: \"%s\" doesn't live in either" % [name, id])
			else:
				from_here[person.household] = person
		if tie.kind == "works_for":
			if not from_here.has(tie.between[0]):
				found.append("%s: nobody of the first household works" % name)
			continue
		if from_here.size() < 2:
			found.append("%s: names nobody of one of them" % name)
		elif tie.kind == "kin":
			kin_pairs[_pair(tie.between[0], tie.between[1])] = true
			for id: String in tie.people:
				for other: String in tie.people:
					if id < other and not _are_kin(id, other, all):
						found.append("%s: %s and %s are no family" % [name, id, other])
	# Parents and children who live apart have a tie: it is what one would want to know of both households.
	for id: String in all:
		var person: Dictionary = all[id]
		for parent_id: String in person.get("parents", []):
			var parent: Dictionary = all.get(parent_id, {})
			if parent.is_empty() or person.has("how") or parent.has("how") or parent.household == person.household:
				continue
			if not kin_pairs.has(_pair(parent.household, person.household)):
				found.append("%s and their parent %s live apart, and their households have no tie of kin" % [id, parent_id])


static func _pair(a: String, b: String) -> String:
	return "%s %s" % ([a, b] if a < b else [b, a])


static func _are_kin(from: String, to: String, all: Dictionary) -> bool:
	var reached := {from: true}
	for step in KIN_STEPS:
		var next := {}
		for id: String in all:
			for other: String in all[id].get("parents", []) + ([all[id].partner] if all[id].has("partner") else []):
				if reached.has(id) or reached.has(other):
					next[id] = true
					next[other] = true
		reached.merge(next)
	return reached.has(to)


static func _check_house(household: Dictionary, all: Dictionary, found: PackedStringArray) -> void:
	var house: Dictionary = household.house
	var rooms := {}
	var sides := {}
	var asleep := {}
	var before: int = house.history[0].years_ago
	var living: Array = household.people.map(func(person: Dictionary) -> String: return person.id)
	if house.history[0].kind != "first_room":
		found.append("%s: its house doesn't begin with a first room" % household.id)
	elif house.kind != "other" and not house.history[0].rooms.any(func(room: Dictionary) -> bool: return room.get("hearth", false)):
		found.append("%s: the first room has no hearth" % household.id)
	if before < household.came:
		found.append("%s: came %d years ago, before the house was there" % [household.id, household.came])
	for i in house.history.size():
		var step: Dictionary = house.history[i]
		var name := "%s: %s of %d years ago" % [household.id, step.kind, step.years_ago]
		if not KINDS.has(step.kind) or (step.kind == "first_room") != (i == 0):
			found.append("%s: no kind of addition" % name)
			continue
		var kind: Dictionary = KINDS[step.kind]
		if step.years_ago > before:
			found.append("%s: the history isn't in order" % name)
		before = step.years_ago
		if i > 0 and not rooms.has(step.get("against", "")):
			found.append("%s: \"against\" names no older room" % name)
		if step.has("side") != kind.side:
			found.append("%s: %s" % [name, "needs a side" if kind.side else "has no side"])
		elif kind.side and kind.rooms:
			var side := "the %s of %s" % [step.side, step.get("against", "")]
			sides[side] = sides.get(side, 0) + 1
			# Behind a long house there is room for two, side by side.
			if sides[side] > (2 if step.side == "back" else 1):
				found.append("%s: %s is taken" % [name, side])
		if kind.rooms == step.rooms.is_empty():
			found.append("%s: %s" % [name, "has no room" if kind.rooms else "has no rooms of its own"])
		if step.has("sags") and step.kind != "upper_floor":
			found.append("%s: only a floor that was put on the house sags at a corner" % name)
		if step.has("view") and not step.kind in ["porch", "gallery"]:
			found.append("%s: only a porch or a gallery has a view" % name)
		_check_who_for(name, step, all, found)
		_check_way_in(name, step, rooms, found)
		for room: Dictionary in step.rooms:
			if rooms.has(room.id):
				found.append("%s: two rooms \"%s\"" % [name, room.id])
			if kind.rooms and not int(room.floor) in kind.floors:
				found.append("%s: %s is on floor %d" % [name, room.id, room.floor])
			if room.has("over") and not rooms.has(room.over):
				found.append("%s: %s lies over no older room" % [name, room.id])
			for id: String in room.get("sleeps", []):
				if asleep.has(id) or not id in living:
					found.append("%s: \"%s\" sleeps in %s, and %s" % [name, id, room.id, "elsewhere too" if asleep.has(id) else "doesn't live here"])
				asleep[id] = true
				if step.has("unfinished"):
					found.append("%s: %s sleeps in a room that isn't finished" % [name, id])
		for room: Dictionary in step.rooms:
			rooms[room.id] = room
	for id: String in living:
		if not asleep.has(id):
			found.append("%s: \"%s\" sleeps nowhere" % [household.id, id])


## Whom an addition was for was there by then, or on the way.
static func _check_who_for(name: String, step: Dictionary, all: Dictionary, found: PackedStringArray) -> void:
	for id: String in step.get("for", []):
		var person: Dictionary = all.get(id, {})
		if person.is_empty():
			found.append("%s: is for \"%s\", who doesn't exist" % [name, id])
		elif person.born + 1 < step.years_ago:
			found.append("%s: %s wasn't born" % [name, id])
		elif person.get("years_ago", 0) > step.years_ago:
			found.append("%s: %s was gone" % [name, id])


## One comes to a room that isn't on the ground by a stair, or through an older room on its floor.
static func _check_way_in(name: String, step: Dictionary, older: Dictionary, found: PackedStringArray) -> void:
	var off_ground: Array = step.rooms.filter(func(room: Dictionary) -> bool: return room.floor != 0)
	if step.has("stair") and not older.has(step.stair.from) and not step.rooms.any(func(room: Dictionary) -> bool: return room.id == step.stair.from):
		found.append("%s: its stair begins in no room" % name)
	if step.has("stair_to") and not (step.has("stair") and step.rooms.any(func(room: Dictionary) -> bool: return room.id == step.stair_to)):
		found.append("%s: its stair leads to no room of it" % name)
	if step.has("through") and not older.has(step.through):
		found.append("%s: \"through\" names no older room" % name)
	elif step.has("through") and not off_ground.is_empty() and older[step.through].floor != off_ground[0].floor:
		found.append("%s: %s is on another floor" % [name, step.through])
	if not off_ground.is_empty() and not step.has("stair") and not step.has("through"):
		found.append("%s: no way to %s" % [name, off_ground[0].id])


static func _object(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}
