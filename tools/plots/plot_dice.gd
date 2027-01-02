extends RefCounted
## The dice of all that a plot has (#581; docs/design/plots.md, "Each thing keeps its look"): chance decides how a thing is warped, how large it is and what colour it has, and its "dice" in the file decide on chance. They are
## a number of its own, so nothing that is added, moved or removed beside it changes how it looks.
##
## What stood there before #581 has a list: what PlotBuilder had counted up to there, and how far the plot's stream of chance had got. A group has that twice, for where its things go and for the things.
## On the common land of a town (#607; tools/worldgen/town_dice.py) the name of the piece that it was in goes before that: what it hangs on is not called that any more.

## The numbers that are given out, which nothing from before comes near.
const LEAST := 1000
const MOST := 1000000
## What is made more than once, such as a cup on each of three tables, has other dice each time.
const AGAIN := 1000000
## PlotBuilder counts on from here for each piece of it, and never gets to the next number.
const PIECES := 1000
## How far apart two numbers are in the stream of chance of the plot: no patch of flowers throws so many dice.
const FAR := 1 << 24
## What Godot's RandomNumberGenerator (PCG32) multiplies its state with at each throw.
const TIMES := 6364136223846793005

## Whether these are of before #581.
var is_from_before := false
## The name of the plot on which these were thrown, or "" where that is the one that they are of.
var of := ""
var _numbers: Array[int] = []
var _times := 0


func _init(dice: Variant) -> void:
	is_from_before = dice is Array
	var numbers: Array = dice.duplicate() if is_from_before else [dice]
	if numbers[0] is String:
		of = numbers.pop_front()
	for one: float in numbers:
		_numbers.append(int(one))


## The next throw: what PlotBuilder has counted up to there, and how far its stream of chance is.
func next() -> Array[int]:
	_times += 1
	if _times < _numbers.size():
		return [_numbers[0], _numbers[_times]]
	var number := _numbers[0] + (_times - (_numbers.size() if is_from_before else 1)) * AGAIN
	return [number * PIECES, number * FAR]


## [param plot] as PlotBuilder has it: each "dice" is one of these.
static func ready(plot: Dictionary) -> Dictionary:
	var made := numbered(plot)
	var script: GDScript = load("res://tools/plots/plot_dice.gd")
	for one in all_in(made):
		one.of.dice = script.new(one.of.dice)
	return made


## All in [param plot] that has dice, in the order of the file: [{"path": where that is in the file, "called", "of": the description itself}]. A tree has none, and of what comes in groups each group has them.
static func all_in(plot: Dictionary) -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	if plot.has("land"):
		all.append({"path": "land", "called": "land", "of": plot.land})
	for key: String in ["paths", "ground", "decks", "edge", "beds", "rows", "patches"]:
		for i: int in plot.get(key, []).size():
			var one: Dictionary = plot[key][i]
			var path := "%s/%d" % [key, i]
			all.append({"path": path, "called": "%s %s" % [key, one.get("kind", one.get("plant", one.get("of", "")))], "of": one})
			for k: int in one.get("gates", []).size():
				all.append({"path": "%s/gates/%d" % [path, k], "called": "gate", "of": one.gates[k]})
	_add_things(all, plot.get("things", []), "things")
	return all


static func _add_things(all: Array[Dictionary], things: Array, within: String) -> void:
	for i in things.size():
		var thing: Dictionary = things[i]
		var path := "%s/%d" % [within, i]
		for k: int in thing.get("groups", []).size():
			all.append({"path": "%s/groups/%d" % [path, k], "called": "group of %s" % thing.get("thing", ""), "of": thing.groups[k]})
		if not thing.has("groups"):
			all.append({"path": path, "called": thing.get("thing", ""), "of": thing})
		_add_things(all, thing.get("bears", []), path + "/bears")


## [param plot] with dice for all in it. What has none in its file gets a number by what it is and where: what is added beside it leaves it as it is, but it changes when it is moved itself, until the number is in the file.
static func numbered(plot: Dictionary) -> Dictionary:
	var made := plot.duplicate(true)
	var all := all_in(made)
	var used := {}
	for one in all:
		if one.of.has("dice"):
			used[first_of(one.of.dice)] = true
	for one in all:
		if not one.of.has("dice"):
			var number := LEAST + absi(hash([one.called, _place_of(one.of)])) % (MOST - LEAST)
			while used.has(number):
				number += 1
			used[number] = true
			one.of.dice = number
	return made


## The number, by path, of each in [param plot] that has no dice in its file.
static func missing_in(plot: Dictionary) -> Dictionary:
	var dice := {}
	var before := all_in(plot)
	var after := all_in(numbered(plot))
	for i in before.size():
		if not before[i].of.has("dice"):
			dice[before[i].path] = after[i].of.dice
	return dice


static func first_of(dice: Variant) -> int:
	return int(dice[1] if dice[0] is String else dice[0]) if dice is Array else int(dice)


## Where [param one] is or begins, as the numbers in the file, or by which edge.
static func _place_of(one: Dictionary) -> String:
	var at: Array = one.get("at", one.get("line", one.get("around", [[one.get("by", 0), one.get("aside", 0)]])))
	if at[0] is Array:
		at = at[0]
	return "%.3f %.3f" % [at[0], at[1]]


## The dice that are wrong in [param plot], in words: what has none of its own in the file, and what has those of another.
static func wrong_in(plot: Dictionary) -> PackedStringArray:
	var problems := PackedStringArray()
	var without := PackedStringArray()
	var of := {}
	for one in all_in(plot):
		if not one.of.has("dice"):
			without.append(one.called)
			continue
		# What made nothing of its own didn't count before #581, so a piece of ground or a patch of grass may have the same list as its neighbour.
		if one.of.dice is Array and not one.path.begins_with("things/"):
			continue
		var dice := str(one.of.dice)
		if of.has(dice):
			problems.append("%s and %s have the same dice, %s: take them out of the one that was copied" % [of[dice], one.path, dice])
		of[dice] = one.path
	if not without.is_empty():
		problems.append("%d have no dice yet (%s): write those with --number" % [without.size(), ", ".join(without)])
	return problems


## What [member RandomNumberGenerator.state] is after [param count] throws more than in [param from].
static func state_after(from: int, count: int) -> int:
	# One throw is state * TIMES + plus, so many of them are one as well (F. Brown, "Random number generation with arbitrary strides").
	var rng := RandomNumberGenerator.new()
	rng.state = from
	rng.randi()
	var plus := rng.state - from * TIMES
	var times := TIMES
	var all_times := 1
	var all_plus := 0
	while count > 0:
		if count & 1:
			all_times *= times
			all_plus = all_plus * times + plus
		plus *= times + 1
		times *= times
		count >>= 1
	return all_times * from + all_plus


## The [param text] of a plot's file with the "dice" that [param dice] has by path, as [method all_in] has those, each at the end of its description. All else stays as somebody wrote it.
static func written_in(text: String, dice: Dictionary) -> String:
	var puts := []
	var on: Array[Dictionary] = []
	var i := 0
	while i < text.length():
		var mark := text[i]
		if mark == "\"":
			var from := i + 1
			i += 1
			while text[i] != "\"":
				i += 2 if text[i] == "\\" else 1
			if not on.is_empty() and not on[-1].is_list:
				on[-1].last = text.substr(from, i - from) if on[-1].wants_key else on[-1].last
				on[-1].wants_key = false
		elif mark == "{" or mark == "[":
			var path := ""
			if not on.is_empty():
				path = (on[-1].path + "/" if on[-1].path != "" else "") + (str(on[-1].count) if on[-1].is_list else on[-1].last)
			on.append({"is_list": mark == "[", "path": path, "count": 0, "last": "", "wants_key": true})
		elif mark == "," and not on.is_empty():
			on[-1].count += 1
			on[-1].wants_key = true
		elif mark == "}" or mark == "]":
			var closed: Dictionary = on.pop_back()
			if mark == "}" and dice.has(closed.path):
				var at := i
				while text[at - 1] in " \t\n\r":
					at -= 1
				puts.append([at, ", \"dice\": " + _as_text(dice[closed.path])])
		i += 1
	for k in range(puts.size() - 1, -1, -1):
		text = text.insert(puts[k][0], puts[k][1])
	return text


static func _as_text(dice: Variant) -> String:
	return "[%s]" % ", ".join(Array(dice).map(func(one: Variant) -> String: return str(int(one)))) if dice is Array else str(int(dice))
