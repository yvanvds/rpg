extends GutTest
## A house that was drawn by hand (tools/houses/house_drawn.gd, house_fine.gd; #504; docs/design/houses.md, "A house that was drawn"), on a small one of its own: an old farmhouse of one room with
## walls of clay, before it a hall of two floors in limed brick, a wing beside that, a room in the roof, and a lantern on it.
##
## - What the history and the drawing don't agree on is refused, with a reason.
## - One can go everywhere, and a doorway goes through the walls of both parts.
## - Each part has its own roof. Nothing of one is seen in a room of another or in a doorway between two, and who looks at the house from outside never sees into a room.
## - Nothing of the lantern comes through the ceiling of the attic under it, and the landing has a rail all round its stair, also where the well is wider than that.
## - A fine room has a flat ceiling, panels and no beams; the old one keeps its clay floor, its beams and the words in the one over the fire.

const GenerateHouses := preload("res://tools/generate_houses.gd")
const HousePlan := preload("res://tools/houses/house_plan.gd")
const HouseShape := preload("res://tools/houses/house_shape.gd")
const HouseSkin := preload("res://tools/houses/house_skin.gd")
const Common := preload("res://tests/assets/test_generate_houses.gd")
const SEED := 11
const LIME := {"walls": "brick, with lime on it", "roof": "slate"}
const HISTORY: Array[Dictionary] = [
	{"kind": "first_room", "years_ago": 150, "built_of": {"walls": "clay and straw", "roof": "thatch"}, "rooms": [{"id": "old", "name": "the old kitchen", "floor": 0, "use": "living", "hearth": true}]},
	{"kind": "roof_room", "years_ago": 140, "against": "old", "stair": {"kind": "ladder", "from": "old"}, "rooms": [{"id": "loft", "name": "the loft", "floor": 1, "use": "store"}]},
	{"kind": "wing", "years_ago": 50, "side": "front", "against": "old", "built_of": LIME, "stair": {"kind": "inside", "from": "hall"}, "rooms": [
		{"id": "hall", "name": "the hall", "floor": 0, "use": "guests"}, {"id": "landing", "name": "the landing", "floor": 1, "use": "passage"}]},
	{"kind": "wing", "years_ago": 40, "side": "right", "against": "hall", "through": "landing", "built_of": LIME, "rooms": [
		{"id": "parlour", "name": "the parlour", "floor": 0, "use": "guests", "hearth": true}, {"id": "chamber", "name": "the chamber", "floor": 1, "use": "bedroom", "sleeps": ["a"]}]},
	{"kind": "roof_room", "years_ago": 30, "against": "landing", "stair": {"kind": "inside", "from": "landing"}, "rooms": [{"id": "attic", "name": "the attic", "floor": 2, "use": "store"}]},
	{"kind": "turret", "years_ago": 6, "against": "attic", "stair": {"kind": "ladder", "from": "attic"}, "built_of": {"walls": "boards, painted", "roof": "slate"}, "rooms": [{"id": "glass", "name": "the glass room", "floor": 3, "use": "guests"}]},
	{"kind": "porch", "years_ago": 40, "side": "front", "against": "hall", "rooms": []},
]
const DRAWN := {
	"parts": [
		{"rooms": ["old", "loft"], "x": [-3.4, 3.4], "z": [-2.5, 2.3], "thick": 0.6, "levels": [0.18, 3.11], "attic": true, "ridge": "x", "plate": 3.5, "pitch": 1.35, "collar": 5.9},
		{"rooms": ["hall", "landing", "attic"], "x": [-4.2, 4.2], "z": [3.2, 11.6], "attic": true, "ridge": "z", "plate": 7.4, "pitch": 0.85, "collar": 10.11},
		{"rooms": ["parlour", "chamber"], "x": [4.8, 11.0], "z": [3.7, 10.2], "flat": true, "ridge": "x", "plate": 6.43, "pitch": 0.7, "hips": [0, 1], "goes_on": [2.8, 0]},
		{"rooms": ["glass"], "on": "attic", "x": [-1.5, 1.5], "z": [6.0, 9.0], "levels": [0, 0, 0, 10.26], "ridge": "x", "plate": 12.51, "pitch": 1.1, "collar": 13.2, "hips": [1, 1]},
	],
	"rooms": {
		"old": {"y": 0.18, "high": 2.93}, "loft": {"z": [-2.1, 1.9]}, "hall": {"flat": true}, "landing": {"flat": true, "middle": [2.9, 9.0]}, "attic": {"x": [-3.3, 3.3]},
		"glass": {"middle": [0.7, 8.3], "furniture": [["chair", 0.6, 0.6]]},
	},
	"hearths": {"old": {"side": "left", "from": -0.9, "to": 1.2}, "parlour": {"side": "right", "from": 6.4, "to": 8.5}},
	"stairs": [
		{"from": "hall", "to": "landing", "x": [-4.2, -2.5], "z": [6.6, 10.35], "up": "back", "open": "right", "well": [[-4.2, 1.0], [6.6, 10.35]]},
		{"from": "old", "to": "loft", "kind": "ladder", "x": [2.28, 3.4], "z": [-1.65, 0.15], "up": "front", "open": "left", "turned": true},
		{"from": "landing", "to": "attic", "kind": "roof", "x": [-2.1, 0.6], "z": [3.2, 4.4], "up": "right", "open": "front"},
		{"from": "attic", "to": "glass", "kind": "ladder", "x": [-1.5, -0.38], "z": [6.3, 8.1], "up": "front", "open": "right", "turned": true},
	],
	"doors": [
		{"of": "hall", "side": "front", "at": 0.0, "wide": 2.3, "high": 2.6, "look": "wide", "front": true},
		{"of": "old", "side": "front", "at": 1.0, "to": "hall", "into": "old"},
		{"of": "hall", "side": "right", "at": 7.9, "to": "parlour", "wide": 2.1, "high": 2.55, "look": "wide"},
		{"of": "landing", "side": "right", "at": 4.9, "to": "chamber"},
		{"of": "old", "side": "back", "at": 0.6},
	],
	"windows": {"old": [["back", -1.6]], "hall": [["front", -2.7], ["front", 2.7]], "landing": [["front", 0.0]], "parlour": [["front", 7.9]], "chamber": [["front", 7.9]], "glass": [["front", 0.0], ["left", 7.0]], "attic": [["front", 0.0, 0.9, 1.0]]},
	"porch": {"x": [-2.3, 2.3], "z": [11.9, 14.2]},
}
const BUILT := {"old": {"floor": "clay", "hearth": "inglenook", "cut": [["THE WET YEAR", 0.06, 0.0, 0.0]]}, "hall": {"floor": "chequers"}, "parlour": {"wash": "green", "hearth": "dressed"}, "drawn": DRAWN}

static var _made: HouseShape
static var _mesh: TriangleMesh  # Of all that one sees of it, but the doors.
static var _names: PackedStringArray  # Of each of its faces, what it is of.


func before_all() -> void:
	_made = HouseShape.new(HousePlan.of(HISTORY, SEED, BUILT), SEED)
	var faces := PackedVector3Array()
	_names = PackedStringArray()
	for name in _made.skin.surfaces:
		var indices: PackedInt32Array = _made.skin.surfaces[name].indices
		for i in indices.size():
			faces.append(_made.skin.surfaces[name].vertices[indices[i]])
			if i % 3 == 0:
				_names.append(name)
	_mesh = TriangleMesh.new()
	_mesh.create_from_faces(faces)


func after_all() -> void:
	_made = null
	_mesh = null


## What one sees from [param from] on the way to [param to], both places of the plan: [the name of its surface, or "" for nothing, where].
static func _seen(from: Vector3, to: Vector3) -> Array:
	var hit := _mesh.intersect_segment(_made.skin.bend(from), _made.skin.bend(to))
	return ["", to] if hit.is_empty() else [_names[hit.face_index], hit.position]


## The drawing with [param what] put in it.
static func _with(what: Dictionary) -> Dictionary:
	var built := BUILT.duplicate()
	built.drawn = DRAWN.merged(what, true)
	return built


# -- The plan ---------------------------------------------------------------------

func test_one_can_go_everywhere_and_nothing_is_in_the_way() -> void:
	assert_eq(_made.plan.problem, "")
	assert_true(_made.plan.is_drawn)
	assert_eq(Common._wrong(_made.plan), PackedStringArray())
	assert_eq(HouseShape.gap_in(_made.plan), "", "walls all round")
	assert_eq(_made.free_doors(), "", "every door opens")
	assert_eq(_made.loose_flues(), "", "every chimney is in a breast")
	assert_eq(_made.plan.room("old").y, 0.18, "the old floor is a step lower than that of the hall")
	assert_eq(_made.plan.room("hall").y, HousePlan.PLINTH)


func test_what_the_drawing_and_the_history_do_not_agree_on_is_refused() -> void:
	var without: Array = HISTORY.slice(0, 4) + HISTORY.slice(6)
	assert_string_contains(HousePlan.of(without, SEED, BUILT).problem, "attic is drawn")
	var short := DRAWN.duplicate(true)
	short.parts.pop_back()
	short.stairs.pop_back()
	short.windows.erase("glass")
	assert_string_contains(HousePlan.of(HISTORY, SEED, {"drawn": short}).problem, "the history has glass")
	var steep: Array = DRAWN.stairs.duplicate(true)
	steep[0].z = [6.6, 9.0]
	assert_string_contains(HousePlan.of(HISTORY, SEED, _with({"stairs": steep})).problem, "the stair to landing has to be")
	assert_string_contains(HousePlan.of(HISTORY, SEED, _with({"stairs": DRAWN.stairs.slice(0, 3)})).problem, "no way to glass")
	assert_string_contains(HousePlan.of(HISTORY, SEED, _with({"hearths": {"old": DRAWN.hearths.old}})).problem, "no place for the hearth of parlour")
	assert_string_contains(HousePlan.of(HISTORY, SEED, _with({"doors": DRAWN.doors.slice(1)})).problem, "no door is the front door")
	var far: Array = DRAWN.doors + [{"of": "old", "side": "right", "at": 0.0, "to": "parlour"}]
	assert_eq(HousePlan.of(HISTORY, SEED, _with({"doors": far})).problem, "", "1.4 m of wall is thick, but it is a wall")
	far[-1] = {"of": "old", "side": "left", "at": 0.0, "to": "parlour"}
	assert_string_contains(HousePlan.of(HISTORY, SEED, _with({"doors": far})).problem, "m from parlour")


func test_one_stands_where_the_drawing_says() -> void:
	var house: House = GenerateHouses.make({"seed": SEED, "history": HISTORY, "built": BUILT, "hearths": "never"}, 0)[0]
	assert_eq(house.find_children("*", "Label3D", true, false), [], "another thread reads its rooms, so the scene has no Label3D (#526)")
	add_child_autofree(house)
	assert_lt(Vector2(house.middle_of("landing").x, house.middle_of("landing").z).distance_to(Vector2(2.9, 9.0)), 0.5)
	assert_eq(house.find_children("Bees*", "Bees", true, false).size(), 1, "in the second pillar of the porch live bees")


# -- Where its parts meet --------------------------------------------------------

## Walls of both, the roof of the lower one and the footing under them all come to a doorway between two parts.
func test_a_doorway_between_two_parts_is_free_from_end_to_end() -> void:
	var doorways := 0
	for opening in _made.plan.openings:
		if opening.kind != "door" or opening.is_outside():
			continue
		doorways += 1
		var along := Vector3.RIGHT if opening.along == "x" else Vector3.BACK
		var out := Vector3.BACK if opening.along == "x" else Vector3.RIGHT
		var foot := out * opening.at + along * opening.middle + Vector3.UP * opening.y
		var found := {}
		for i in 12:
			for j in 20:
				var at := foot + along * (opening.wide / 2.0 - 0.1) * lerpf(-1.0, 1.0, i / 11.0) + Vector3.UP * lerpf(0.06, opening.high - 0.06, j / 19.0)
				var seen: Array = _seen(at - out * (opening.thick / 2.0 - 0.02), at + out * (opening.thick / 2.0 - 0.02))
				if seen[0] != "":
					found[seen[0]] = seen[1]
		assert_eq(found, {}, "in the doorway between %s" % [opening.rooms.map(func(room: HousePlan.Room) -> String: return room.id)])
	assert_eq(doorways, 3)


func test_nothing_of_the_outside_is_seen_in_a_room() -> void:
	var holes := Common._holes(_made)
	var rays := 0
	for room in _made.plan.rooms:
		var found := {}
		for i in 7:
			for j in 7:
				var at := room.rect.position + room.rect.size * Vector2(i + 0.5, j + 0.5) / 7.0
				if room.taken.any(func(rect: Rect2) -> bool: return rect.grow(0.1).has_point(at)) or _made.plan.ceiling(room, at) < room.y + 1.7:
					continue
				var from := _made.skin.bend(Vector3(at.x, room.y + 1.5, at.y))
				for k in 160:
					var up := lerpf(-1.0, 1.0, (k + 0.5) / 160.0)
					var way := Vector3(cos(k * 2.39996) * sqrt(1.0 - up * up), up, sin(k * 2.39996) * sqrt(1.0 - up * up))
					var hit := _mesh.intersect_ray(from, way)
					rays += 1
					if hit.is_empty() or _names[hit.face_index].begins_with("outside/"):
						var to: Vector3 = from + way * 20.0 if hit.is_empty() else hit.position
						if not holes.any(func(hole: AABB) -> bool: return hole.intersects_segment(from, to) != null):
							found["nothing" if hit.is_empty() else _names[hit.face_index]] = to.snappedf(0.01)
		assert_eq(found, {}, "in %s" % room.id)
	assert_gt(rays, 30000)


func test_who_looks_at_it_from_outside_sees_no_room() -> void:
	var holes := Common._holes(_made)
	var found := {}
	var hits := 0
	for i in 50:
		for j in 50:
			var at := Vector2(lerpf(-5.0, 12.0, i / 49.0), lerpf(-4.0, 13.0, j / 49.0))
			for way: Vector3 in [Vector3.DOWN, Vector3(1, -1, 0.2), Vector3(-1, -1, -0.2), Vector3(0.2, -1, 1), Vector3(-0.2, -1, -1), Vector3(1, -0.4, 0.1), Vector3(-1, -0.4, -0.1), Vector3(0.1, -0.4, 1), Vector3(-0.1, -0.4, -1)]:
				way = way.normalized()
				var from := Vector3(at.x, 5.0, at.y) - way * 30.0
				var hit := _mesh.intersect_ray(from, way)
				if hit.is_empty() or holes.any(func(hole: AABB) -> bool: return hole.intersects_segment(from, hit.position + way * 0.1) != null):
					continue
				hits += 1
				if _names[hit.face_index].begins_with("inside/"):
					found[_names[hit.face_index]] = (hit.position as Vector3).snappedf(0.01)
	assert_gt(hits, 9000)
	assert_eq(found, {})


## Its eaves lie over the walls of the hall, which are higher than those of the old house: without that they hung in the room and in the doorway.
func test_the_eaves_of_a_part_keep_above_the_rooms_beside_it() -> void:
	var old: HouseShape.HouseRoof = _made.roofs[0]
	assert_true(old.keeps_over.is_valid())
	var door: HousePlan.Opening = _made.plan.openings.filter(func(one: HousePlan.Opening) -> bool: return one.kind == "door" and not one.is_outside() and one.rooms[0].block != one.rooms[1].block)[0]
	var at := door.place(door.middle)
	assert_gt(old.top(at) - old.thick, door.y + door.high, "over the head of the doorway")
	assert_eq(old.top(Vector2(-1.0, 0.0)), old._own_top(Vector2(-1.0, 0.0)), "and elsewhere it is as it would be")


func test_nothing_of_the_lantern_comes_through_the_ceiling_under_it() -> void:
	var attic := _made.plan.room("attic")
	var inside := []
	for name: String in ["outside/timber", "outside/boards", "outside/paint", "outside/slate"]:
		for there in _made.skin.surfaces[name].vertices if _made.skin.surfaces.has(name) else PackedVector3Array():
			var at := _made.skin.bender.back(there)
			var flat := Vector2(at.x, at.z)
			if attic.rect.grow(-0.05).has_point(flat) and at.y > attic.y + 0.1 and at.y < _made.plan.ceiling(attic, flat) - 0.03 \
					and not _made.plan.stairs[3].well.grow(0.2).has_point(flat):
				inside.append([name, at.snappedf(0.01)])
	assert_eq(inside.size(), 0, str(inside.slice(0, 4)))


# -- What it is like inside ------------------------------------------------------

func test_the_landing_has_a_rail_all_round_its_stair() -> void:
	var stair := _made.plan.stairs[0]
	assert_gt(stair.well.end.x, stair.rect.end.x + 1.0, "its well is wider than the flight")
	var solid := TriangleMesh.new()
	solid.create_from_faces(_made.solid())
	var y := stair.to.y
	# Along the open side and the front end of the well, and at its back beside the last step.
	var ways := {"beside it": [Vector2(stair.well.end.x, stair.well.position.y + 0.3), Vector2(stair.well.end.x, stair.well.end.y - 0.3), Vector2.RIGHT],
		"before it": [Vector2(stair.well.position.x + 0.4, stair.well.end.y), Vector2(stair.well.end.x - 0.3, stair.well.end.y), Vector2.DOWN],
		"behind it": [Vector2(stair.rect.end.x + 0.3, stair.well.position.y), Vector2(stair.well.end.x - 0.3, stair.well.position.y), Vector2.UP]}
	for named: String in ways:
		var open := 0
		for i in 12:
			var at: Vector2 = (ways[named][0] as Vector2).lerp(ways[named][1], i / 11.0)
			var out: Vector2 = ways[named][2]
			var from := _made.skin.bend(Vector3(at.x + out.x * 0.5, y + 0.5, at.y + out.y * 0.5))
			if solid.intersect_segment(from, _made.skin.bend(Vector3(at.x - out.x * 0.5, y + 0.5, at.y - out.y * 0.5))).is_empty():
				open += 1
		assert_eq(open, 0, "places where one falls down the stair, %s" % named)
	# But one gets off it at its top.
	var top := Vector2(stair.rect.get_center().x, stair.well.position.y)
	assert_true(solid.intersect_segment(_made.skin.bend(Vector3(top.x, y + 0.9, top.y + 0.3)), _made.skin.bend(Vector3(top.x, y + 0.9, top.y - 0.6))).is_empty(), "the way up is free")


func test_a_fine_room_is_flat_and_white_and_the_old_one_is_neither() -> void:
	for id: String in ["hall", "parlour", "chamber", "old"]:
		var room := _made.plan.room(id)
		var is_fine := id != "old"
		assert_eq(_made._fine.is_fine(room), is_fine, id)
		var lowest := INF
		var highest := -INF
		var over := {}
		for i in 12:
			for j in 12:
				var at := room.rect.grow(-1.2).position + room.rect.grow(-1.2).size * Vector2(i, j) / 11.0
				# Through its well one sees the floor above.
				if (room.taken + [_made.plan.stairs[0].well]).any(func(rect: Rect2) -> bool: return rect.grow(0.2).has_point(at)):
					continue
				var seen: Array = _seen(Vector3(at.x, room.y + 1.5, at.y), Vector3(at.x, room.y + 5.0, at.y))
				over[seen[0]] = true
				lowest = minf(lowest, seen[1].y)
				highest = maxf(highest, seen[1].y)
		assert_eq("inside/timber" in over, not is_fine, "beams over %s: %s" % [id, over.keys()])
		if is_fine:
			assert_lt(highest - lowest, 0.25, "the ceiling of %s is flat, but for what is moulded on it" % id)
	var floor_of := func(id: String, at: Vector2) -> String: return _seen(Vector3(at.x, _made.plan.room(id).y + 1.0, at.y), Vector3(at.x, _made.plan.room(id).y - 0.2, at.y))[0]
	assert_eq(floor_of.call("old", Vector2(0.6, 0.0)), "inside/clay")
	assert_true(floor_of.call("hall", Vector2(1.5, 8.0)) in ["inside/marble", "inside/flags"], "chequers, of white stone and dark")


## How far before the right wall of the chamber its panels and its cornice are, at the middle of the hearth under it: [low, high].
static func _before_the_wall(shape: HouseShape) -> Array[float]:
	var room := shape.plan.room("chamber")
	var faces := PackedVector3Array()
	for name: String in shape.skin.surfaces:
		for i in shape.skin.surfaces[name].indices if name.begins_with("inside/") else PackedInt32Array():
			faces.append(shape.skin.surfaces[name].vertices[i])
	var mesh := TriangleMesh.new()
	mesh.create_from_faces(faces)
	var found: Array[float] = []
	for y: float in [room.y + 0.5, shape.plan.ceiling(room, Vector2(room.rect.end.x - 0.1, 7.45)) - 0.05]:
		var hit := mesh.intersect_segment(shape.skin.bend(Vector3(room.rect.end.x - 2.0, y, 7.45)), shape.skin.bend(Vector3(room.rect.end.x + 0.3, y, 7.45)))
		found.append(INF if hit.is_empty() else room.rect.end.x - shape.skin.bender.back(hit.position).x)
	return found


func test_a_room_over_a_sham_hearth_has_no_breast_but_the_chimney_is_on_the_roof() -> void:
	var breast := _made.plan.room("chamber").breasts[0]
	for before in _before_the_wall(_made):
		assert_between(before, breast.size.x - 0.02, breast.size.x + 0.2, "over a real hearth they go round the breast")
	var history := HISTORY.duplicate(true)
	history[3].rooms[0].erase("hearth")
	var hearths: Dictionary = DRAWN.hearths.duplicate(true)
	hearths.parlour.sham = true
	var sham := HouseShape.new(HousePlan.of(history, SEED, _with({"hearths": hearths})), SEED)
	assert_eq(sham.plan.problem, "")
	assert_eq(sham.plan.room("chamber").breasts.size(), 0)
	assert_eq(sham.plan.room("chamber").taken.filter(func(taken: Rect2) -> bool: return taken.intersects(breast)), [], "its place is free")
	for before in _before_the_wall(sham):
		assert_between(before, -0.05, 0.2, "over a sham one they follow the wall")
	assert_eq(sham.plan.room("old").breasts.size() + sham.plan.room("loft").breasts.size(), 1, "the real hearth beside it keeps its own")
	assert_eq(sham.loose_flues(), "")
	var top := func(shape: HouseShape) -> float:
		var highest := -INF
		for at in shape.skin.surfaces["outside/clay"].vertices:
			var flat: Vector3 = shape.skin.bender.back(at)
			if breast.grow(0.5).has_point(Vector2(flat.x, flat.z)):
				highest = maxf(highest, flat.y)
		return highest
	assert_gt(top.call(sham), sham.plan.room("chamber").block.plate + 1.0, "its pots stand over the roof")
	assert_almost_eq(top.call(sham), top.call(_made), 0.3, "as high as those of a real one")


func test_the_words_in_the_beam_have_to_fit() -> void:
	assert_eq(_made.signs.size(), 1)
	assert_eq(_made.signs[0].text, "THE WET YEAR")
	# They are in what one sees of the room, before the beam: the light of its fire falls on them as on that.
	var lies: Transform3D = (_made.signs[0].at as Transform3D).affine_inverse()
	var in_it := Array((_made.skin.surfaces["inside/boards"] as HouseSkin.Surface).vertices).map(func(at: Vector3) -> Vector3: return lies * at).filter(func(at: Vector3) -> bool: return absf(at.z) < 0.001 and at.length() < 1.0)
	assert_gt(in_it.size(), 100)
	var wide: float = in_it.map(func(at: Vector3) -> float: return at.x).max() - in_it.map(func(at: Vector3) -> float: return at.x).min()
	assert_almost_eq(wide, SignTree.width_of("THE WET YEAR", 0.06), 0.03)
	var large := BUILT.duplicate()
	large.old = BUILT.old.merged({"cut": [["THE VERY WET YEAR IN WHICH THE BROOK CAME IN BY THE WINDOW", 0.12, 0.0, 0.0]]}, true)
	var made := GenerateHouses.make({"seed": SEED, "history": HISTORY, "built": large, "hearths": "never"}, 0)
	assert_null(made[0])
	assert_string_contains(made[1], "THE VERY WET")
