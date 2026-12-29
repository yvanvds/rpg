extends "res://tests/assets/worldgen_trees_test.gd"
## The shapes that a kind can have in a forest (#439; docs/design/world-building.md, "Shapes of the same kind"): tools/worldgen/build_trees.py changes which tree stands somewhere, and
## moves none. See worldgen_trees_test.gd for the ground they stand on.

const SHAPES := {"oak_tall": {"oak_tall": 1.0, "oak_crooked": 1.0, "oak_forked": 1.0}, "oak_tall_ivy": {"oak_crooked_ivy": 1.0, "oak_forked_ivy": 1.0}}


func _with_shapes() -> Dictionary:
	var forests := _forests()
	for kind: String in ["oak_crooked", "oak_forked", "oak_crooked_ivy", "oak_forked_ivy"]:
		forests.kinds[kind] = forests.kinds.oak_tall
	forests.forests.wood["ivy"] = {"on": {"oak_tall": "oak_tall_ivy"}, "share": 0.6, "groups": [60, 0.4, 0.05]}
	forests.forests.wood["named"] = [{"id": "tom", "name": "Tom", "why": "He is.", "kind": "oak_tall", "at": [0, -20], "size": 1.0}]
	return forests


## Where each tree stands, to the centimetre -> its kind.
func _standing(field: TreeField) -> Dictionary[Vector2i, String]:
	var found: Dictionary[Vector2i, String] = {}
	for tree in field.count():
		var at := field.transform_of(tree).origin
		found[Vector2i(roundi(at.x * 100.0), roundi(at.z * 100.0))] = field.kind_of(tree)
	return found


func test_neighbours_have_other_shapes_and_none_moves() -> void:
	if not _has_world():
		return
	var forests := _with_shapes()
	var built := _build(forests)
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	var before := _standing(_trees())
	forests.forests.wood["shapes"] = SHAPES
	assert_eq(_build(forests)[0], 0)
	var bytes := FileAccess.get_file_as_bytes(_scratch("world/trees/trees.bin"))
	var field := _trees()
	var after := _standing(field)
	assert_eq(after.size(), before.size())
	var moved := 0
	var wrong := 0
	var counts := {}
	for at in before:
		moved += int(not after.has(at))
		if after.has(at):
			counts[after[at]] = counts.get(after[at], 0) + 1
			wrong += int(after[at] not in SHAPES[before[at]] if SHAPES.has(before[at]) else after[at] != before[at])
	assert_eq(moved, 0, "each stands where it stood")
	assert_eq(wrong, 0, "in a shape of its own kind")
	assert_false(counts.has("oak_tall_ivy"), "a shape that a forest does not name is not there")
	for kind: String in SHAPES.oak_tall:
		assert_gt(counts[kind], 100, "%s: %s" % [kind, counts])

	# The nearest oak of each has seldom the same shape: by chance it would be one in three, or, where there is ivy, in two.
	var alike := 0
	var all := 0
	for tree in field.count():
		if not field.kind_of(tree).begins_with("oak_") or field.kind_of(tree) == "oak_young":
			continue
		var here := field.transform_of(tree).origin
		var nearest := -1
		for other in field.near(here, 14.0):
			if other != tree and field.kind_of(other).begins_with("oak_") and field.kind_of(other) != "oak_young" \
					and (nearest == -1 or _flat(field.transform_of(other).origin).distance_to(_flat(here)) < _flat(field.transform_of(nearest).origin).distance_to(_flat(here))):
				nearest = other
		if nearest != -1:
			all += 1
			alike += int(TreeField.pictured(field.kind_of(tree)) == TreeField.pictured(field.kind_of(nearest)))
	assert_gt(all, 300)
	assert_lt(float(alike) / all, 0.12, "%d of %d stand beside one of the same shape" % [alike, all])

	var facts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_scratch("world/trees/trees.json")))
	var tom: Dictionary = facts.named[0]
	assert_eq(after[Vector2i(roundi(tom.x * 100.0), roundi(tom.z * 100.0))], "oak_tall", "one with a name stays as it is")

	assert_eq(_build(forests, 1)[0], 0)
	assert_true(FileAccess.get_file_as_bytes(_scratch("world/trees/trees.bin")) == bytes, "the same shapes again")


## High up a forest can stay low (#472): the giants of the Gloamwood on the crags made a mountain look like a hill.
func test_high_up_the_trees_stay_low_and_none_moves() -> void:
	if not _has_world():
		return
	var forests := _forests()
	forests.forests.wood["named"] = [{"id": "tom", "name": "Tom", "why": "He is.", "kind": "oak_tall", "at": [270, -20], "size": 1.0}]
	var built := _build(forests)
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	var field := _trees()
	var before := {}
	for tree in field.count():
		var stands := field.transform_of(tree)
		before[Vector2i(roundi(stands.origin.x * 100.0), roundi(stands.origin.z * 100.0))] = [field.kind_of(tree), stands.basis.get_scale().y]
	# This wood lies from 100 to 150 m high, and noise moves the heights by up to 70 m: so all of it is far above these.
	forests.forests.wood["stunted"] = {"heights": [-500, -400], "size": 0.5, "becomes": {"oak_tall": "oak_young"}}
	assert_eq(_build(forests)[0], 0)
	field = _trees()
	assert_eq(field.count(), before.size())
	var facts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_scratch("world/trees/trees.json")))
	var tom := Vector2i(roundi(facts.named[0].x * 100.0), roundi(facts.named[0].z * 100.0))
	var moved := 0
	var wrong := 0
	for tree in field.count():
		var stands := field.transform_of(tree)
		var at := Vector2i(roundi(stands.origin.x * 100.0), roundi(stands.origin.z * 100.0))
		if not before.has(at):
			moved += 1
			continue
		var was: Array = before[at]
		if at == tom:
			assert_eq(field.kind_of(tree), "oak_tall", "one with a name stays as it is")
			assert_almost_eq(stands.basis.get_scale().y, float(was[1]), 0.001)
		else:
			wrong += int(field.kind_of(tree) != ("oak_young" if was[0] == "oak_tall" else was[0]) or absf(stands.basis.get_scale().y / was[1] - 0.5) > 0.01)
	assert_eq(moved, 0, "each stands where it stood")
	assert_eq(wrong, 0, "all of them low")

	forests.forests.wood["stunted"].heights = [1000, 1100]
	assert_eq(_build(forests)[0], 0)
	field = _trees()
	var other := 0
	for tree in field.count():
		var stands := field.transform_of(tree)
		var was: Array = before.get(Vector2i(roundi(stands.origin.x * 100.0), roundi(stands.origin.z * 100.0)), ["", 0.0])
		other += int(field.kind_of(tree) != was[0] or absf(stands.basis.get_scale().y - was[1]) > 0.001)
	assert_eq(other, 0, "and far below those heights nothing changes")
