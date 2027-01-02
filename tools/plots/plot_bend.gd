extends RefCounted
## How far a large structure of a plot is from how it was meant (#582; docs/design/buildings.md, "How a large structure bends"): what HouseBend is for a house. It was put up by eye, and it has stood for long:
##
## - none of its corners is square, and what was meant to be round or to have eight equal sides isn't quite;
## - one corner has sunk, and the whole leans that way, and turns a little as it goes up;
## - its posts and walls bow, and its ridge hangs through in the middle;
## - what was added to it stands at an angle to it, lower or higher, and leans by itself ([method adds]).
##
## Everything of it goes through [method at], in one go and without a seam, so what fits together as it was meant still does. The ground stays where it is, also where it slopes under what "spans" it.

const HouseBend := preload("res://tools/houses/house_bend.gd")
const CORNERS: PackedStringArray = ["back_left", "back_right", "front_right", "front_left"]
## A structure so many metres wide is as far from square as a house, a smaller one less; but no less than such a share of it.
const AS_A_HOUSE := 6.0
const LEAST := 0.3
## Degrees that it leans at the least and at the most, and turns from its foot to its top; and metres that its top is beside its foot by that at the most.
const LEANS := Vector2(0.7, 1.7)
const LEANS_MOST := 0.35
const TURNS := 1.3
## How far its walls bow between the ground and the top, as a share of how high it is; and its ridge in the middle, of how long that is.
const BOWS := 0.006
const SAGS := Vector2(0.006, 0.015)
## How far what is round or has equal sides is from that, as a share of how wide it is, and metres at the most.
const UNEVEN := 0.016
const UNEVEN_MOST := 0.09
## Degrees that what was added is turned from what it was added to, metres that it has sunk, and that its top leans away.
const ADDED_TURNS := Vector2(2.0, 4.5)
const ADDED_SINKS := Vector2(0.02, 0.07)
const ADDED_LEANS := Vector2(0.02, 0.06)
## The same of what was put on top: how far it is aside.
const PUT_ASIDE := Vector2(0.03, 0.06)
const PUT_LEANS := 1.6
## Up to so high over the ground the ground holds on to it.
const HELD := 0.6
## What is solid is so far at the most from where one sees it, across what is thinner than THIN, and RIM_OFF along what isn't. No part that it is cut into is longer than SMALLEST without need; two parts go INTO each other.
const SOLID_OFF := 0.045
const SMALLEST := 1.2
const THIN := 0.5
const RIM_OFF := 0.1
const INTO := 0.05
const NEAR := 0.05

## Where it stands, its height, and how high the ground is at (x, z).
var foot := Rect2()
var high := 1.0
var crooked := 1.0

var _ground := Callable()
var _rng := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()
var _corners: Array[Vector3] = []
var _held := HELD
var _lean := Vector2.ZERO
var _bow := Vector2.ZERO
var _turn := 0.0
var _sags := 0.0
var _ridge_is_x := true
var _uneven := 0.0
var _phases := PackedFloat32Array()
var _added: Array[Dictionary] = []


## It stands on [param on], seen from above, and is [param how_high]. [param how] can say: "crooked", against the usual (1); "sinks", which corner has sunk, and "by" how many metres; "leans", how many metres [x, z] its top is
## from over its foot; "sags", metres that its ridge hangs through, and "ridge", "x" or "z", when that isn't the way it is longest. What isn't said is left to chance.
func _init(on: Rect2, how_high: float, seed_number: int, how := {}, ground := func(_at: Vector2) -> float: return 0.0) -> void:
	foot = on
	high = maxf(how_high, 0.5)
	crooked = how.get("crooked", 1.0)
	_ground = ground
	_rng.seed = hash([seed_number, "bend"])
	_noise.seed = seed_number
	_noise.frequency = 1.0 / HouseBend.BULGE
	_noise.fractal_octaves = 2
	for i in 6:
		_phases.append(_rng.randf() * TAU)
	var wide := (foot.size.x + foot.size.y) / 2.0
	var share := clampf(wide / AS_A_HOUSE, LEAST, 1.0)
	var lowest := _rng.randi() % 4
	if how.has("sinks"):
		lowest = maxi(CORNERS.find(how.sinks), 0)
	var by: float = float(how.get("by", HouseBend.SINKS * maxf(share, 0.45) * _rng.randf_range(0.7, 1.0) * crooked))
	var middle := Vector3.ZERO
	for i in 4:
		var one := Vector3(_either() * _rng.randf_range(0.35, 1.0), 0.0, _either() * _rng.randf_range(0.35, 1.0)) * HouseBend.OFF_SQUARE * share * crooked
		middle += one / 4.0
		_corners.append(one + Vector3.DOWN * by * (1.0 if i == lowest else _rng.randf_range(0.0, 0.4)))
	for i in 4:
		_corners[i] -= middle
	_held = maxf(HELD, by * 3.0)
	var to := Vector2(-1.0 if lowest in [0, 3] else 1.0, -1.0 if lowest in [0, 1] else 1.0)
	_lean = to.normalized().rotated(_rng.randf_range(-0.6, 0.6)) * minf(high * tan(deg_to_rad(_rng.randf_range(LEANS.x, LEANS.y))), LEANS_MOST) * crooked
	if how.has("leans"):
		_lean = Vector2(how.leans[0], how.leans[1])
	_bow = Vector2.from_angle(_rng.randf() * TAU) * clampf(high * BOWS, 0.012, 0.06) * crooked
	_turn = deg_to_rad(_either() * _rng.randf_range(0.4, 1.0) * TURNS) * crooked
	_ridge_is_x = how.get("ridge", "x" if foot.size.x >= foot.size.y else "z") == "x"
	_sags = how.get("sags", maxf(foot.size.x, foot.size.y) * _rng.randf_range(SAGS.x, SAGS.y) * crooked)
	_uneven = minf(wide * UNEVEN, UNEVEN_MOST) * crooked


func _either() -> float:
	return 1.0 if _rng.randf() < 0.5 else -1.0


## Something was added to it: on the [param side] "left", "right", "back" or "front" of it, from [param from] on along that (the x or z where the two meet), or on "top", from that height on. [param how] can say how many
## degrees it "turns", how many metres it has sunk ("by") and how far its top "leans" away; or of what is on top, how far that is "aside": [x, z].
func adds(side: String, from: float, how := {}) -> void:
	var more := minf(crooked, 1.3)
	if side == "top":
		var aside: Array = how.get("aside", [])
		_added.append({"is_top": true, "at": from, "aside": Vector2(aside[0], aside[1]) if aside.size() == 2 else Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(PUT_ASIDE.x, PUT_ASIDE.y) * more,
				"falls": Vector2.from_angle(_rng.randf() * TAU) * tan(deg_to_rad(PUT_LEANS * _rng.randf_range(0.5, 1.0))) * more})
		return
	_added.append({"is_top": false, "is_x": side in ["left", "right"], "way": 1.0 if side in ["right", "front"] else -1.0, "at": from,
			"turns": tan(deg_to_rad(float(how.get("turns", _either() * _rng.randf_range(ADDED_TURNS.x, ADDED_TURNS.y) * more)))),
			"sinks": float(how.get("by", _rng.randf_range(ADDED_SINKS.x, ADDED_SINKS.y) * more)), "leans": float(how.get("leans", _rng.randf_range(ADDED_LEANS.x, ADDED_LEANS.y) * more))})


## Where a place of it is, by where it was meant to be.
func at(place: Vector3) -> Vector3:
	var flat := Vector2(place.x, place.z)
	var ground: float = _ground.call(flat)
	var over := place.y - ground
	var up := maxf(over, 0.0)
	var t := up / high
	var u := clampf((flat.x - foot.position.x) / foot.size.x, -0.15, 1.15)
	var v := clampf((flat.y - foot.position.y) / foot.size.y, -0.15, 1.15)
	var corner := _corners[0].lerp(_corners[1], u).lerp(_corners[3].lerp(_corners[2], u), v)
	var off := Vector2(corner.x, corner.z)
	var lower := corner.y
	var out := flat - foot.get_center()
	for one in _added:
		if one.is_top:
			var on := smoothstep(one.at - 0.12, one.at + 0.12, over)
			off += one.aside * on
			lower += out.dot(one.falls) * on
			continue
		var far: float = ((flat.x if one.is_x else flat.y) - one.at) * one.way
		if far > 0.0:
			off += (Vector2.DOWN if one.is_x else Vector2.RIGHT) * one.turns * far
			off += (Vector2.RIGHT if one.is_x else Vector2.DOWN) * one.way * one.leans * clampf(far, 0.0, 1.0) * t
			lower -= one.sinks * clampf(far / 1.2, 0.0, 1.0)
	off += _lean * t + _bow * sin(PI * minf(t, 1.0)) + out.rotated(_turn * t) - out
	# Long waves, by which nothing that was meant equal is; those that a wall gets with its height, as in a house; and how rough people build.
	var large := HouseBend.BULGE / maxf(foot.size.x, foot.size.y) * 1.7
	off += _uneven * 2.0 * Vector2(_noise.get_noise_2d(flat.x * large + 37.0, flat.y * large), _noise.get_noise_2d(flat.x * large, flat.y * large + 91.0))
	var tall := minf(up / 6.0, 1.5) * crooked * HouseBend.WAVES
	off += tall * Vector2(sin(0.5 * flat.y + _phases[0]) + 0.8 * sin(0.36 * flat.x + _phases[1]), sin(0.45 * flat.x + _phases[2]) + 0.6 * sin(0.6 * flat.y + _phases[3]))
	var rough := crooked * HouseBend.ROUGH
	off += rough * Vector2(_noise.get_noise_3dv(place), _noise.get_noise_3d(place.x + 71.0, place.y, place.z))
	lower += crooked * (0.012 + 0.006 * minf(up, 6.0)) * sin(0.55 * flat.x + _phases[4]) * cos(0.62 * flat.y + _phases[5]) + rough * 0.4 * _noise.get_noise_3d(place.x, place.y + 71.0, place.z)
	lower *= smoothstep(0.0, _held, over)
	var along := (u if _ridge_is_x else v) * 2.0 - 1.0
	lower -= _sags * (1.0 - along * along) * smoothstep(0.5, 1.0, t)
	var there := flat + off
	# What stands on the ground still does, where that slopes.
	lower += (float(_ground.call(there)) - ground) * (1.0 - smoothstep(0.0, 1.0, over))
	return Vector3(there.x, place.y + lower, there.y)


## The same, with what becomes there of a short way along each axis: for a normal the inverse of that, turned over.
func near(place: Vector3) -> Transform3D:
	var here := at(place)
	return Transform3D((at(place + Vector3(NEAR, 0, 0)) - here) / NEAR, (at(place + Vector3(0, NEAR, 0)) - here) / NEAR, (at(place + Vector3(0, 0, NEAR)) - here) / NEAR, here)


## Where something is that doesn't bend, and has its middle at [param there] and that [param size]: by the two ways it is longest.
func lay(there: Transform3D, size: Vector3) -> Transform3D:
	var a := size.max_axis_index()
	var b := (a + 1) % 3 if size[(a + 1) % 3] >= size[(a + 2) % 3] else (a + 2) % 3
	var c := 3 - a - b
	var turned := there.basis.orthonormalized()
	var ends := PackedVector3Array()
	for axis: int in [a, b]:
		for side: float in [-1.0, 1.0]:
			ends.append(at(there.origin + turned[axis] * side * maxf(size[axis] / 2.0, NEAR)))
	var laid := Basis.IDENTITY
	laid[a] = (ends[1] - ends[0]).normalized()
	laid[b] = (ends[3] - ends[2]).slide(laid[a]).normalized()
	laid[c] = laid[a].cross(laid[b]) * signf(turned[a].cross(turned[b]).dot(turned[c]))
	return Transform3D(laid, (ends[0] + ends[1] + ends[2] + ends[3]) / 4.0)


## Something solid as it is there, in as many parts as it takes to be where one sees it. What is round is only cut across.
func solids_of(solid: Dictionary) -> Array[Dictionary]:
	var size: Vector3 = solid.size
	var there: Transform3D = solid.at
	var is_round: bool = solid.get("round", false)
	var laid := lay(there, size) if not is_round else lay(there, Vector3(minf(size.x, 0.5), size.y, minf(size.z, 0.5)))
	var long := size.y if is_round else size[size.max_axis_index()]
	# A wall or a floor has to lie where its face is seen; how askew it is along that one only meets at its rim.
	var most := Vector3(SOLID_OFF if size.x < THIN else RIM_OFF, SOLID_OFF if size.y < THIN else RIM_OFF, SOLID_OFF if size.z < THIN else RIM_OFF)
	var is_near := true
	for x: float in [0.0] if is_round else [-0.5, 0.0, 0.5]:
		for y: float in [-0.5, 0.0, 0.5]:
			for z: float in [0.0] if is_round else [-0.5, 0.0, 0.5]:
				var place := Vector3(x, y, z) * size
				var off := (laid.affine_inverse() * at(there * place) - place).abs()
				is_near = is_near and off.x < most.x and off.y < most.y and off.z < most.z
	if is_near or long <= SMALLEST:
		return [solid.merged({"at": laid}, true)]
	var axis := 1 if is_round else size.max_axis_index()
	var half := size
	# The two go into each other, or one falls through between them where a square has become askew.
	half[axis] = size[axis] / 2.0 + INTO
	var all: Array[Dictionary] = []
	for side: float in [-1.0, 1.0]:
		var middle := Vector3.ZERO
		middle[axis] = side * (size[axis] / 4.0 - INTO / 2.0)
		all.append_array(solids_of(solid.merged({"at": there * Transform3D(Basis.IDENTITY, middle), "size": half}, true)))
	return all
