extends "res://tools/plots/plot_edges.gd"
## A barn that stands nowhere (#582): a large structure on which test_plot_structures.gd tries what PlotStuff.structure() does. An old part, a newer one against its right side, a floor one walks on, a name over its door, a lamp under that, and
## something that turns on its gable.

## The old part, seen from above; how high its walls and its ridge are; and where the newer one ends.
const HALF := Vector2(2.5, 1.9)
const EAVES := 2.3
const RIDGE := 3.9
const ENDS := 4.6
const LOW := 1.75
const FOOT := Rect2(-HALF.x, -HALF.y, HALF.x + ENDS, HALF.y * 2.0)


## It is what a plot gets that asks for a shelter, in the tests.
func make(id: String, how: Dictionary) -> void:
	if id == "shelter":
		barn(how)
	else:
		super(id, how)


## [param how]: "straight" as it is meant, "bend" and "kept" as a plot says them, and the "years" of both parts.
func barn(how := {}) -> void:
	kept = how.get("kept", kept)
	if how.get("straight", false):
		_old()
		_newer()
		return
	var years: Array = how.get("years", [70, 6])
	structure(FOOT, RIDGE, {"years": years[0]}.merged(how.get("bend", {})), func() -> void:
		_old()
		part(years[1], {"side": "right", "from": HALF.x, "built": how.get("built", "sawn")}, _newer))


func _old() -> void:
	for x: float in [-HALF.x, 0.0, HALF.x]:
		for z: float in [-HALF.y, HALF.y]:
			beam(Vector3(x, -0.6, z), Vector3(x, EAVES, z), 0.2, 0.2)
			solid(Vector3(x, EAVES / 2.0, z), Vector3(0.2, EAVES, 0.2))
	for z: float in [-HALF.y, HALF.y]:
		beam(Vector3(-HALF.x - 0.2, EAVES - 0.14, z), Vector3(HALF.x + 0.2, EAVES - 0.14, z), 0.16, 0.18)
	_barn_wall(Vector3(-HALF.x, 0, -HALF.y), Vector3(HALF.x, 0, -HALF.y), func(_at: Vector3) -> float: return EAVES)
	for x: float in [-HALF.x, HALF.x]:
		_barn_wall(Vector3(x, 0, -HALF.y), Vector3(x, 0, HALF.y), func(at: Vector3) -> float: return EAVES + (1.0 - absf(at.z) / HALF.y) * (RIDGE - EAVES) - 0.03)
	_barn_wall(Vector3(-HALF.x, 0, HALF.y), Vector3(0, 0, HALF.y), func(_at: Vector3) -> float: return EAVES)
	gable_roof(BOARDS, HALF.x * 2.0 + 0.5, HALF.y, EAVES + 0.05, RIDGE, 0.35, 4)
	for i in 10:
		var x := -HALF.x + 0.25 + i * 0.5
		board(BOARDS, Vector3(x, 0.2, -HALF.y), Vector3(x, 0.2, HALF.y), 0.49, 0.05, Vector3.RIGHT)
	solid(Vector3(0, 0.12, 0), Vector3(HALF.x * 2.0, 0.21, HALF.y * 2.0))
	board(PAINT, Vector3(-0.1, 1.98, HALF.y + 0.14), Vector3(2.5, 1.98, HALF.y + 0.14), 0.34, 0.03, UP, true)
	say("TO LET, AS IT IS", Transform3D(Basis.IDENTITY, Vector3(1.2, 1.98, HALF.y + 0.161)), Vector2(2.5, 0.34), 0.11, "brush", "paint", Color(0.9, 0.86, 0.72))
	lamps.append(Vector3(-0.3, 1.9, HALF.y + 0.2))
	var turns: Variant = _another()
	turns.beam(Vector3(-0.8, 0, 0), Vector3(0.8, 0, 0), 0.08, 0.04)
	turns.beam(Vector3(0, -0.8, 0), Vector3(0, 0.8, 0), 0.08, 0.04)
	moves.append({"script": MILL_SAILS, "at": Transform3D(Basis(UP, -PI / 2.0), Vector3(-HALF.x - 0.25, 3.0, 0)), "set": {}, "parts": [{"name": "Sails", "at": Transform3D.IDENTITY, "stuff": turns}]})


func _newer() -> void:
	for z: float in [-HALF.y, 0.0, HALF.y]:
		beam(Vector3(ENDS, -0.6, z), Vector3(ENDS, LOW, z), 0.14, 0.14)
		solid(Vector3(ENDS, LOW / 2.0, z), Vector3(0.14, LOW, 0.14))
	var high := func(at: Vector3) -> float: return lerpf(EAVES - 0.1, LOW, (at.x - HALF.x) / (ENDS - HALF.x))
	_barn_wall(Vector3(ENDS, 0, -HALF.y), Vector3(ENDS, 0, HALF.y), high)
	_barn_wall(Vector3(HALF.x, 0, -HALF.y), Vector3(ENDS, 0, -HALF.y), high)
	for i in 10:
		var z := -HALF.y - 0.05 + i * 0.42
		board(BOARDS, Vector3(HALF.x, EAVES - 0.05, z), Vector3(ENDS + 0.3, LOW - 0.02, z), 0.48, 0.03, Vector3.BACK)


## Boards side by side, each as high as [param high] says there.
func _barn_wall(from: Vector3, to: Vector3, high: Callable) -> void:
	var long := from.distance_to(to)
	var way := (to - from) / long
	var s := 0.0
	while s < long - 0.02:
		var wide := minf(rng.randf_range(0.2, 0.32), long - s)
		if long - s - wide < 0.1:
			wide = long - s
		var at := from + way * (s + wide / 2.0)
		mended(14.0, func() -> void: board(BOARDS, at - UP * 0.35, at + UP * float(high.call(at)), wide - 0.004, 0.03, way))
		s += wide
	var middle := (from + to) / 2.0
	var top: float = minf(high.call(from), high.call(to))
	solid(middle + UP * (top / 2.0 - 0.1), Vector3(long, top + 0.2, 0.08) if absf(way.x) > 0.5 else Vector3(0.08, top + 0.2, long))
