extends "res://tests/assets/worldgen_trees_test.gd"
## The hollow trees of a forest (#426) and its rare ones (#410), as tools/worldgen/build_trees.py makes them among the others, which stay as they are. See worldgen_trees_test.gd.


## The wood with dead wood in it, in one part, in which there are hollow trees.
func _with_hollows(each := 45) -> Dictionary:
	var forests := _with_fallen()
	for kind: String in ["oak_hollow", "oak_hollow_low", "oak_hollow_split", "oak_hollow_broken"]:
		forests.kinds[kind] = {"crown": 6.0, "free": 2.8, "size": [0.95, 1.1]}
	var wood: Dictionary = forests.forests.wood
	wood["hollow"] = {"apart": 45, "becomes": {"oak_tall": ["oak_hollow", "oak_hollow_low", "oak_hollow_split", "oak_hollow_broken"], "oak_hollow": ["oak_hollow_low"]}}
	wood["parts"] = {"wood": {"share": 1.0, "layers": {"old": {}, "young": {}, "briars": {}}, "fallen": wood.fallen}}
	if each > 0:
		wood.parts.wood["hollow"] = {"each": each, "kinds": {"oak_hollow": 1.0, "oak_hollow_low": 1.0, "oak_hollow_split": 1.0, "oak_hollow_broken": 1.0}}
	return forests


func test_some_old_trees_are_hollow_and_nothing_else_changes() -> void:
	if not _has_world():
		return
	assert_eq(_build(_with_hollows(0))[0], 0)
	var field := _trees()
	assert_eq(field.hollows.all.size(), 0)
	var before := {}
	for tree in field.count():
		before[_flat(field.transform_of(tree).origin)] = [field.kind_of(tree), field.transform_of(tree)]
	var lying := FileAccess.get_file_as_bytes(_scratch("world/trees/fallen.bin"))

	var built := _build(_with_hollows())
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	assert_true(FileAccess.get_file_as_bytes(_scratch("world/trees/fallen.bin")) == lying, "what lies there lies as it did")
	field = _trees()
	assert_eq(field.count(), before.size())
	var changed := {}
	var wrong := PackedStringArray()
	for tree in field.count():
		var stands := field.transform_of(tree)
		var was: Array = before.get(_flat(stands.origin), ["none", null])
		var kind := field.kind_of(tree)
		if kind.begins_with("oak_hollow"):
			changed[_flat(stands.origin)] = kind
			wrong.append_array([] if was[0] == "oak_tall" else ["%s was %s" % [kind, was[0]]])
		elif was[0] != kind or was[1] != stands:
			wrong.append("%s at %s was %s" % [kind, stands.origin, was])
	assert_eq(wrong.slice(0, 4), PackedStringArray(), "only old trees became something else, where they stood")
	await _check_the_list(field, changed)

	var hollows := func() -> Array: return JSON.parse_string(FileAccess.get_file_as_string(_scratch("world/trees/trees.json"))).hollows
	var once := FileAccess.get_file_as_bytes(_scratch("world/trees/trees.bin"))
	var listed: Array = hollows.call()
	# A kind of another forest, that needs much more room, changes nothing (#412).
	var forests := _with_hollows()
	forests.kinds["giant_hollow"] = {"crown": 15.0, "free": 6.0, "size": [0.9, 1.1]}
	assert_eq(_build(forests, 1)[0], 0)
	assert_eq_deep(hollows.call(), listed)
	assert_true(FileAccess.get_file_as_bytes(_scratch("world/trees/trees.bin")) == once, "the same data gives the same trees")
	_check_huge_boulders_change_nothing_else(field)
	# For the other tests there are none.
	assert_eq(_build(_forests())[0], 0)


## Boulders as large as a house (#400) come after all that: what lies in the wood of [param field] and its hollow trees are as without them, and the
## way to every opening stays free.
func _check_huge_boulders_change_nothing_else(field: TreeField) -> void:
	var list := func() -> Array: return JSON.parse_string(FileAccess.get_file_as_string(_scratch("world/trees/trees.json"))).hollows
	var hollows: Array = list.call()
	var before := {}
	for piece in field.fallen.count():
		before[field.fallen.transform_of(piece)] = field.fallen.kind_of(piece)
	var forests := _with_hollows()
	forests.forests.wood.parts.wood.fallen["crags"] = 4
	var built := _build(forests)
	assert_eq(built[0], 0, built[1])
	assert_eq_deep(list.call(), hollows)
	var with := _trees().fallen
	var crags: Array[Transform3D] = []
	for piece in with.count():
		if with.kind_of(piece).begins_with("crag"):
			crags.append(with.transform_of(piece))
		else:
			assert_eq(before.get(with.transform_of(piece), ""), with.kind_of(piece))
	assert_eq(with.count() - crags.size(), before.size())
	assert_gt(crags.size(), 2)
	for crag in crags:
		for hollow: Dictionary in hollows:
			assert_gt(_flat(crag.origin).distance_to(Vector2(hollow.x, hollow.z)), 10.0, "none stands before an opening")


## Each hollow tree is in the list, they are not alike nor beside each other, and there is room in each.
func _check_the_list(field: TreeField, changed: Dictionary) -> void:
	var all := field.hollows.all
	assert_gt(changed.size(), 20)
	assert_eq(all.size(), changed.size(), "every one is in the list")
	var ids := {}
	var kinds := {}
	var looks := {}
	for hollow in all:
		ids[hollow.id] = true
		kinds[hollow.kind] = kinds.get(hollow.kind, 0) + 1
		looks[roundi(rad_to_deg(hollow.looks[0].signed_angle_to(Vector3.FORWARD, Vector3.UP)) / 90.0)] = true
		assert_eq(hollow.part, "wood")
		assert_eq(hollow.looks.size(), 2 if hollow.kind == "oak_hollow_split" else 1)
		assert_eq(hollow.holds, HollowTrees.SMALL if hollow.kind == "oak_hollow_low" else HollowTrees.PERSON)
		assert_eq(field.hollows.near(hollow.place, 44.0).size(), 1, "none is beside another")
	assert_eq(ids.size(), all.size(), "each has an id of its own")
	assert_eq(kinds.size(), 4, "%s" % kinds)
	assert_gt(kinds.values().min(), all.size() / 8, "%s" % kinds)
	assert_gt(looks.size(), 2, "their openings look different ways")

	# The solid trunks, as the game has them.
	add_child(field)
	field.begin(null, null, null)
	var in_the_wood := PackedStringArray()
	for hollow in all:
		field.solidify_near(hollow.place)
		await wait_physics_frames(2)
		var room := CylinderShape3D.new()
		room.radius = hollow.wide
		room.height = hollow.high - 0.1
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = room
		query.transform.origin = hollow.place + Vector3.UP * (0.1 + room.height / 2.0)
		if not field.get_world_3d().direct_space_state.intersect_shape(query).is_empty():
			in_the_wood.append(hollow.id)
		# And out through each opening.
		for way in hollow.looks:
			var ray := PhysicsRayQueryParameters3D.create(hollow.place + Vector3.UP * 0.35, hollow.place + Vector3.UP * 0.35 + way * 4.0)
			if not field.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
				in_the_wood.append("%s, to %s" % [hollow.id, way])
	assert_eq(in_the_wood, PackedStringArray(), "what is put there touches no wood")
	remove_child(field)


## Lines and places by which the rare trees of [method _with_rare] are, as x, z and how far from there.
const VEIN: Array[Vector2] = [Vector2(-250, -40), Vector2(-60, -20), Vector2(140, -10)]
const VEIN_REACH := 45.0


## The wood with hollow trees and dead wood, in which some old trees are emberroots with emberwort at their foot, there are rowans, and one tree has a name.
func _with_rare() -> Dictionary:
	var forests := _with_hollows()
	for kind: String in ["rowan", "emberroot"]:
		forests.kinds[kind] = {"crown": 3.0, "free": 1.5, "size": [0.9, 1.1]}
	forests.kinds["emberwort"] = {"crown": 0.6, "free": 0.3, "size": [0.8, 1.1]}
	var wood: Dictionary = forests.forests.wood
	wood["rare"] = {
		"emberroots": {"kinds": {"emberroot": 1.0}, "groups": 3, "apart": 90, "count": [2, 3], "within": 30, "becomes": ["oak_tall"],
				"near": [{"line": VEIN.map(func(at: Vector2) -> Array: return [at.x, at.y]), "within": VEIN_REACH}],
				"with": {"kind": "emberwort", "count": [4, 8], "within": [1.0, 6.0]}},
		"rowans": {"kinds": {"rowan": 1.0}, "groups": 12, "apart": 60, "likes": {"light": 2.0, "edge": 1.0}, "beside": {"boulder_a": 1.0}},
	}
	wood["named"] = [{"id": "old_tom", "name": "Old Tom", "why": "To test it.", "kind": "emberroot", "at": [-200, 60], "size": 1.4}]
	return forests


func test_rare_trees_come_last_and_nothing_moves_for_them() -> void:
	if not _has_world():
		return
	assert_eq(_build(_with_hollows())[0], 0)
	var before := {}
	var field := _trees()
	for tree in field.count():
		before[_flat(field.transform_of(tree).origin)] = [field.kind_of(tree), field.transform_of(tree)]
	var lying := FileAccess.get_file_as_bytes(_scratch("world/trees/fallen.bin"))
	var hollows := field.hollows.all.map(func(hollow: HollowTrees.Hollow) -> String: return hollow.id)

	var built := _build(_with_rare())
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	field = _trees()
	assert_true(FileAccess.get_file_as_bytes(_scratch("world/trees/fallen.bin")) == lying, "what lies there lies as it did")
	assert_eq(field.hollows.all.map(func(hollow: HollowTrees.Hollow) -> String: return hollow.id), hollows, "the same trees are hollow")
	var found := {"emberroot": [], "rowan": [], "emberwort": []}
	var wrong := PackedStringArray()
	var stay := 0
	for tree in field.count():
		var stands := field.transform_of(tree)
		var kind := field.kind_of(tree)
		var was: Array = before.get(_flat(stands.origin), ["none", null])
		if found.has(kind):
			found[kind].append(stands.origin)
			wrong.append_array([] if was[0] == ("oak_tall" if kind == "emberroot" else "none") else ["%s was %s" % [kind, was[0]]])
		else:
			stay += 1
			wrong.append_array([] if was == [kind, stands] else ["%s at %s was %s" % [kind, stands.origin, was]])
	assert_eq(wrong.slice(0, 4), PackedStringArray(), "the rest of the wood is as it was")
	assert_eq(stay + found.emberroot.size(), before.size(), "none is gone")
	_check_rare_trees_are_where_they_belong(field, found)

	var once := FileAccess.get_file_as_bytes(_scratch("world/trees/trees.bin"))
	assert_eq(_build(_with_rare(), 1)[0], 0)
	assert_true(FileAccess.get_file_as_bytes(_scratch("world/trees/trees.bin")) == once, "the same data gives the same")
	# For the other tests there are none.
	assert_eq(_build(_forests())[0], 0)


func _check_rare_trees_are_where_they_belong(field: TreeField, found: Dictionary) -> void:
	assert_between(found.emberroot.size(), 5, 10, "three groups of two or three, and the one with a name")
	assert_between(found.rowan.size(), 8, 12)
	assert_gt(found.emberwort.size(), 12)
	_check_nothing_is_in_the_way(Array(found.rowan + found.emberroot, TYPE_VECTOR3, &"", null), -1)
	var named: Array = JSON.parse_string(FileAccess.get_file_as_string(_scratch("world/trees/trees.json"))).named
	assert_eq(named.size(), 1)
	var tom := Vector2(named[0].x, named[0].z)
	assert_lt(tom.distance_to(Vector2(-200, 60)), 30.0, "about where it was put")
	assert_between(Vector2(named[0].from[0], named[0].from[1]).distance_to(tom), 14.5, 22.5, "one can stand before it")
	for place: Vector3 in found.emberroot:
		var nearest := INF
		for i in VEIN.size() - 1:
			nearest = minf(nearest, Geometry2D.get_closest_point_to_segment(_flat(place), VEIN[i], VEIN[i + 1]).distance_to(_flat(place)))
		assert_true(nearest < VEIN_REACH + 0.1 or _flat(place).distance_to(tom) < 0.1, "%s is by the vein, or has a name" % place)
	for place: Vector3 in found.emberwort:
		assert_true(found.emberroot.any(func(tree: Vector3) -> bool: return _flat(tree).distance_to(_flat(place)) < 6.1), "%s is at the foot of an emberroot" % place)
	for i: int in found.rowan.size():
		for j: int in i:
			assert_gt(_flat(found.rowan[i]).distance_to(_flat(found.rowan[j])), 59.9)
		for hollow: HollowTrees.Hollow in field.hollows.all:
			assert_gt(_flat(found.rowan[i]).distance_to(_flat(hollow.place)), 6.0, "not before an opening")
