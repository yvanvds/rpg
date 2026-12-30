extends RefCounted
## Who built a part of a house, and when (#492; docs/design/houses.md, "Built bit by bit"): each step of a house's history has its own. From the years follows how old the part looks and what was
## the fashion then; so two parts built soon after each other look alike, and what came a generation later doesn't.

## Years after which a part looks as old as it ever will.
const OLD := 80.0
## The fashions, by how many years ago they began at least: large panels between heavy, bent wood; uprights close to each other; small squares of thin sawn wood. What only leans on a house is
## clad in boards, whenever it came.
const FASHIONS := {"panels": 45, "studs": 15, "squares": 0}

## "panels", "studs", "squares" or "boards".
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
## How large the stones are under it against the usual, and how high the wall of them is.
var stone := Vector2.ONE
var base := 0.42
## How large its windows are against the usual, and how many panes one is high.
var window := Vector2.ONE
var panes := 3
## How far the points of the straw on its ridge come down against the usual.
var points := 1.0


## Those of all the steps of [param history].
static func all_of(history: Array, seed_number: int) -> Array:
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
	return hands


func _build(years_ago: int, is_clad: bool, is_first: bool, rng: RandomNumberGenerator) -> void:
	years = years_ago
	age = clampf(pow(years / OLD, 0.7), 0.0, 1.0)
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
