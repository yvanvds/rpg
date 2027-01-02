extends RefCounted
## Who built a part of a house, and when (#492; docs/design/houses.md, "Built bit by bit"): each step of a house's history has its own. From the years follows how old the part looks and what was
## the fashion then; so two parts built soon after each other look alike, and what came a generation later doesn't.

const HouseStuff := preload("res://tools/houses/house_stuff.gd")
## Years after which a part looks as old as it ever will.
const OLD := 80.0
## How well people keep the wash on their walls when nothing else is said, by their means (data/towns/<town>.json): from 0, when they never do, to 1, when they chalk them every spring.
const KEPT := {"poor": 0.0, "getting_by": 0.2, "comfortable": 0.6, "well_off": 0.9, "rich": 1.0}
const CLEAN := 0.11
## Where they put ochre in the lime: how much of it goes in, by their means, 0 to 1. Ochre comes by cart and is paid by the sack.
const OCHRE := {"poor": 0.12, "getting_by": 0.3, "comfortable": 0.55, "well_off": 0.8, "rich": 1.0}
## And how much more or less the next part of the house got, which was washed with what was left.
const NEXT_BUCKET := 0.34
## From when on people whose walls are of clay have lime on them in the rooms.
const LIMED := 0.6
## People wash the walls of their rooms more often than the outside of the house: as a share of its age.
const AGE_INSIDE := 0.5
## The fashions, by how many years ago they began at least: large panels between heavy, bent wood; uprights close to each other; small squares of thin sawn wood. What only leans on a house is
## clad in boards, whenever it came.
const FASHIONS := {"panels": 45, "studs": 15, "squares": 0}

## "panels", "studs", "squares", "boards", or "stone", which has none.
var fashion := "panels"
var years := 0
## 0 when it is new, 1 when it is as old as OLD.
var age := 0.5
## Metres between two posts at most, and how thick its timbers are, how bent, and how far from where they should be, against the usual.
var posts := 1.45
var wide := 1.0
var bow := 1.0
var astray := 1.0
## How likely a brace is in a panel, at a corner and elsewhere, and a rail in the middle; or the heights of its rails, as a share.
var braces := Vector2.ZERO
var rail := 0.0
var rails := PackedFloat32Array()
## The wash on its walls: 0 is white, 0.5 cream, and 1 a yellow that was meant to be cream.
var wash := 0.5
## How old the wash looks outside and inside: 0 is chalked this spring, CLEAN is clean but not white any more, and 1 is as worn as it gets. By how old the part is, unless somebody sees to it.
var wash_age := Vector2(0.5, 0.25)
## How large the stones are under it against the usual, and how high the wall of them is.
var stone := Vector2.ONE
var base := 0.42
## How large its windows are against the usual, and how many panes one is high.
var window := Vector2.ONE
var panes := 3
## What it is built of (HouseStuff): "daub" between timbers, "stone" or "boards"; and "thatch", "slate" or "turf". What it is built of is not a matter of fashion, but of the land.
var walls := "daub"
var roof := "thatch"
## What is on the walls of its rooms: "limewash", or "clay" as it came out of the lake. Whether its boards are tarred, and whether it stands on piles (#500).
var inner := "limewash"
var tar := false
var piles := false
## What its outer walls are washed with: "limewash", or "ochre", of which [member wash] then says how much is in it.
var lime := "limewash"
## How far the points of the straw on its ridge come down against the usual.
var points := 1.0


## Those of all the steps of [param history], in a town that [param builds_with] what its land gives. A step can be "built_of" something else; and a change that says so is about the part it changed.
static func all_of(history: Array, seed_number: int, builds_with := {}) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_number, "hands"])
	# No two walls that stand beside each other get the same wash.
	var washes := [0.0, 0.5, 1.0]
	for i in 2:
		var other := rng.randi_range(i, 2)
		var one: float = washes[i]
		washes[i] = washes[other]
		washes[other] = one
	var hands := []
	var washed := 0
	for step: Dictionary in history:
		var hand: RefCounted = load("res://tools/houses/house_hand.gd").new()
		hand._build(int(step.get("years_ago", 0)), step.kind in ["lean_to", "shed"], step.kind == "first_room", rng)
		if hand.fashion != "boards" and not step.get("rooms", []).is_empty():
			hand.wash = washes[washed % 3]
			washed += 1
		hands.append(hand)
		hand.walls = HouseStuff.walls(HouseStuff.usual(builds_with.get("walls", "")))
		hand.roof = HouseStuff.roof(HouseStuff.usual(builds_with.get("roof", "")))
		hand.lime = HouseStuff.lime(builds_with.get("walls", ""))
		if hand.fashion == "boards":
			hand.walls = "boards"
		hand.tar = HouseStuff.is_tarred(builds_with.get("walls", ""))
	for i in history.size():
		var of: Dictionary = history[i].get("built_of", {})
		var part: RefCounted = hands[i]
		if history[i].kind == "change":
			for j in i:
				if history[j].get("rooms", []).any(func(room: Dictionary) -> bool: return room.id == history[i].get("against", "")):
					part = hands[j]
			if not of.is_empty():
				# It was built again.
				part.years = hands[i].years
				part.age = hands[i].age
				part.keep(-1.0, -1.0)
		if of.has("walls"):
			part.walls = HouseStuff.walls(of.walls)
		if of.has("roof"):
			part.roof = HouseStuff.roof(of.roof)
		if part.walls in ["boards", "coach"] and part.fashion != "boards":
			part.fashion = "boards"
			part.posts = 9.0
			part.braces = Vector2.ZERO
			part.rail = 0.0
			part.rails = PackedFloat32Array()
		if part.walls == "stone" and part.fashion != "stone":
			part.fashion = "stone"
			part.posts = 99.0
			part.braces = Vector2.ZERO
			part.rail = 0.0
			part.rails = PackedFloat32Array()
	var stands: bool = history.any(func(step: Dictionary) -> bool: return step.get("against", "") == history[0].rooms[0].id and HouseStuff.on_piles(step.get("built_of", {}).get("footing", "")))
	for i in history.size():
		if i == 0 and stands:
			hands[0].piles = true
			hands[0]._cover()
			continue
		hands[i].piles = HouseStuff.on_piles(history[i].get("built_of", {}).get("footing", "")) or i > 0 and hands[0].piles
		hands[i]._cover()
	return hands


## Of clay or of reed: only the posts at its corners and round its openings show.
func _cover() -> void:
	if walls in ["clay", "bundles"]:
		# No wash: only one clay a little greyer than the next.
		wash *= 0.5
	if walls in ["clay", "bundles", "half_brick"] and fashion != "boards":
		fashion = "covered"
		posts = 9.0
		braces = Vector2.ZERO
		rail = 0.0
		rails = PackedFloat32Array()
		base = 0.3
	if walls in ["brick", "limed_brick"]:
		fashion = "stone"
		posts = 99.0
	if walls == "limed_brick":
		# It was all whitened together.
		wash = 0.3
		braces = Vector2.ZERO
		rail = 0.0
		rails = PackedFloat32Array()
	if piles:
		base = 0.02


## The same, with its outer wall clad in [param of]: "tar" or "boards", or "brick".
func clad_in(of: String) -> RefCounted:
	var hand: RefCounted = get_script().new()
	for one in get_property_list():
		if one.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			hand.set(one.name, get(one.name))
	hand.fashion = "boards" if of != "brick" else "stone"
	hand.walls = of if of == "brick" else "boards"
	hand.tar = of == "tar"
	hand.posts = 9.0
	hand.braces = Vector2.ZERO
	hand.rail = 0.0
	hand.rails = PackedFloat32Array()
	return hand


## Its walls are kept so well [param outside] and [param inside], as KEPT; below 0 nothing is known of it.
func keep(outside: float, inside: float) -> void:
	wash_age = Vector2(_washed(age, outside), _washed(age * AGE_INSIDE, inside))
	# Who can pay for lime has it in the rooms at least.
	inner = "clay" if walls in HouseStuff.COVERS and inside < LIMED else "limewash"


## The same hand on a side for which too little of the ochre was left (#579).
func paled() -> RefCounted:
	var hand := clad_in("")
	for what: String in ["fashion", "walls", "tar", "posts", "braces", "rail", "rails"]:
		hand.set(what, get(what))
	hand.wash *= 0.12
	return hand


## So much ochre is in the wash of the part, where the town has it: [param much] of the whole house, and a little more or less than in the wall beside it.
func colour(much: float) -> void:
	if lime == "ochre":
		wash = clampf(much + (wash - 0.5) * NEXT_BUCKET, 0.0, 1.0)


static func _washed(old: float, kept: float) -> float:
	if kept <= 0.0:
		return old
	return lerpf(old, minf(old, CLEAN), kept * 2.0) if kept < 0.5 else lerpf(minf(old, CLEAN), 0.0, kept * 2.0 - 1.0)


func _build(years_ago: int, is_clad: bool, is_first: bool, rng: RandomNumberGenerator) -> void:
	years = years_ago
	age = clampf(pow(years / OLD, 0.7), 0.0, 1.0)
	keep(-1.0, -1.0)
	wide = lerpf(0.8, 1.32, age) * rng.randf_range(0.95, 1.05)
	bow = lerpf(0.75, 1.8, age)
	astray = lerpf(0.7, 1.5, age)
	points = lerpf(1.35, 0.3, age)
	panes = 3 if age > 0.5 else 2
	for one: String in FASHIONS:
		if years >= FASHIONS[one]:
			fashion = one
			break
	if is_clad:
		fashion = "boards"
	match fashion:
		"panels":
			posts = 1.6
			braces = Vector2(0.9, 0.2)
			rail = 0.75
			stone = Vector2(1.2, 1.25)
			window = Vector2(0.95, 0.94)
		"studs":
			posts = 0.62
			wide *= 0.92
			stone = Vector2(0.95, 0.9)
			window = Vector2(1.22, 0.96)
		"squares":
			posts = 1.2
			wide *= 0.95
			braces = Vector2(0.6, 0.12)
			rails = PackedFloat32Array([0.36, 0.68])
			stone = Vector2(0.95, 0.7)
			window = Vector2(0.98, 1.1)
		"boards":
			posts = 9.0
			stone = Vector2(1.0, 1.05)
			base = 0.62
	if is_first:
		# The first of a house stood on its own, on the wet ground.
		base = 0.92
