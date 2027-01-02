extends GutTest
## PlotStuff.structure() and PlotBend (#582; docs/design/buildings.md, "How a large structure bends"): a large structure of a plot is as crooked as a house, and what belongs to it goes along. On a barn that stands nowhere (sample_barn.gd).

const Barn := preload("res://tests/assets/sample_barn.gd")
const PlotBend := preload("res://tools/plots/plot_bend.gd")
const PlotBuilder := preload("res://tools/plots/plot_builder.gd")
const PlotEdges := preload("res://tools/plots/plot_edges.gd")
const HouseHand := preload("res://tools/houses/house_hand.gd")
const SEEDS: Array[int] = [3, 5, 8, 13]
const HALF := Barn.HALF


## Lays out a plot on which a shelter is the barn.
class Farm extends PlotBuilder:
	var made: Array[PlotEdges] = []

	func _new_stuff() -> PlotEdges:
		_count += 1
		var stuff := Barn.new(_count, 0.45)
		stuff.tidy = _tidy
		stuff.kept = _kept
		made.append(stuff)
		return stuff


func _barn(seed_number: int, how := {}) -> Barn:
	var barn := Barn.new(seed_number)
	barn.barn(how)
	return barn


func _mesh_of(stuff: PlotEdges, only := "") -> TriangleMesh:
	var faces := PackedVector3Array()
	for name: String in stuff.skin.surfaces:
		if only in ["", name]:
			for i: int in stuff.skin.surfaces[name].indices:
				faces.append(stuff.skin.surfaces[name].vertices[i])
	var all := TriangleMesh.new()
	all.create_from_faces(faces)
	return all


## Where a line first meets what is solid of [param stuff], or INF.
func _solid_at(stuff: PlotEdges, from: Vector3, to: Vector3) -> Vector3:
	var first := Vector3.INF
	for one in stuff.solids:
		var back: Transform3D = (one.at as Transform3D).affine_inverse()
		var hit: Variant = AABB(-one.size / 2.0, one.size).intersects_segment(back * from, back * to)
		if hit != null and (first == Vector3.INF or from.distance_to(one.at * (hit as Vector3)) < from.distance_to(first)):
			first = one.at * (hit as Vector3)
	return first


func _flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


func test_no_wall_is_straight_or_upright_and_no_corner_square() -> void:
	for number in SEEDS:
		var bend: PlotBend = _barn(number)._structures[0]
		var corners: Array[Vector3] = [Vector3(-HALF.x, 0, -HALF.y), Vector3(HALF.x, 0, -HALF.y), Vector3(HALF.x, 0, HALF.y), Vector3(-HALF.x, 0, HALF.y)]
		for y: float in [0.0, Barn.EAVES]:
			var off := PackedFloat32Array()
			for i in 4:
				var here := bend.at(corners[i] + Vector3.UP * y)
				var turn := rad_to_deg(_flat(bend.at(corners[i - 1] + Vector3.UP * y) - here).angle_to(_flat(bend.at(corners[(i + 1) % 4] + Vector3.UP * y) - here)))
				off.append(absf(absf(turn) - 90.0))
				assert_lt(off[i], 9.0, "but it is a barn still")
			assert_gt(Array(off).max(), 0.8, "%d, at %s" % [number, y])
			assert_gt(Array(off).min(), 0.02)
		var highs := PackedFloat32Array()
		for i in 4:
			var low := bend.at(corners[i])
			var high := bend.at(corners[i] + Vector3.UP * Barn.EAVES)
			assert_almost_eq(low.y, 0.0, 0.001, "its foot is on the ground")
			assert_between(_flat(high - low).length(), 0.012, 0.35, "a post of %d leans" % number)
			highs.append(high.y)
			# Halfway along the wall, and halfway up it.
			var next := bend.at(corners[(i + 1) % 4] + Vector3.UP * Barn.EAVES)
			var middle := bend.at((corners[i] + corners[(i + 1) % 4]) / 2.0 + Vector3.UP * Barn.EAVES)
			var halfway := bend.at(corners[i] + Vector3.UP * Barn.EAVES / 2.0)
			assert_gt(maxf(middle.distance_to((high + next) / 2.0), halfway.distance_to((low + high) / 2.0)), 0.004)
		assert_gt(Array(highs).max() - Array(highs).min(), 0.03, "one corner has sunk")
		var ruled: PlotBend = _barn(number, {"bend": {"sags": 0.0}})._structures[0]
		var hangs := [-HALF.x, 1.0].map(func(x: float) -> float: return ruled.at(Vector3(x, Barn.RIDGE, 0)).y - bend.at(Vector3(x, Barn.RIDGE, 0)).y)
		assert_almost_eq(hangs[0], 0.0, 0.0001)
		assert_gt(hangs[1], 0.02, "the ridge hangs through")


func test_its_parts_still_meet() -> void:
	for number in SEEDS:
		var barn := _barn(number)
		var bend: PlotBend = barn._structures[0]
		var seen := _mesh_of(barn)
		for i in 13:
			for k in 9:
				var place := Vector3(lerpf(-HALF.x - 0.15, Barn.ENDS + 0.1, i / 12.0), 2.2, lerpf(-HALF.y, HALF.y, k / 8.0))
				var at := bend.at(place)
				assert_false(seen.intersect_segment(Vector3(at.x, 9.0, at.z), Vector3(at.x, 1.2, at.z)).is_empty(), "there is a roof over %s of %d" % [place, number])
		for i in 11:
			# Under the ridge the two sides of the roof close, and it lies on what carries it.
			var ridge := bend.at(Vector3(lerpf(-HALF.x, HALF.x, i / 10.0), Barn.RIDGE - 0.1, 0))
			assert_false(seen.intersect_segment(ridge + Vector3.BACK * 3.0, ridge).is_empty() or seen.intersect_segment(ridge + Vector3.FORWARD * 3.0, ridge).is_empty(), "the ridge of %d" % number)
		for z: float in [-1.7, 0.2, 1.6]:
			# Where the newer part was added there is no seam.
			for y: float in [0.3, 1.5]:
				assert_lt(bend.at(Vector3(HALF.x - 0.001, y, z)).distance_to(bend.at(Vector3(HALF.x + 0.001, y, z))), 0.004)


func test_what_is_solid_lies_where_one_sees_it() -> void:
	for number in SEEDS:
		var barn := _barn(number, {"kept": 1.0})
		var bend: PlotBend = barn._structures[0]
		var seen := _mesh_of(barn)
		var looked := 0
		for x: float in [-1.9, -0.6, 0.6, 1.9]:
			for z: float in [-1.4, 0.1, 1.3]:
				var at := bend.at(Vector3(x, 1.2, z))
				var floor_at: Vector3 = seen.intersect_segment(at, at + Vector3.DOWN * 1.2).position
				assert_almost_eq(_solid_at(barn, at, at + Vector3.DOWN * 1.2).y, floor_at.y, 0.07, "the floor of %d" % number)
			for y: float in [0.5, 1.4, 1.9]:
				var wall := bend.at(Vector3(x, y, -HALF.y))
				var hit: Dictionary = seen.intersect_segment(wall + Vector3.FORWARD, wall + Vector3.BACK * 0.3)
				if not hit.is_empty() and absf(hit.position.z - wall.z) < 0.15:
					looked += 1
					assert_lt(hit.position.distance_to(_solid_at(barn, wall + Vector3.FORWARD, wall + Vector3.BACK * 0.3)), 0.12, "the wall of %d" % number)
		assert_gt(looked, 8)
		for one in barn.solids:
			assert_almost_eq((one.at as Transform3D).basis.determinant(), 1.0, 0.001)


func test_words_lamps_and_moving_parts_go_along() -> void:
	var meant := _barn(5, {"straight": true})
	var barn := _barn(5)
	var bend: PlotBend = barn._structures[0]
	assert_eq(barn.problems, PackedStringArray())
	var word: Transform3D = barn.words[0].at
	assert_gt(word.origin.distance_to((meant.words[0].at as Transform3D).origin), 0.02)
	var board := _mesh_of(barn, Barn.PAINT)
	for x: float in [-1.0, 0.0, 1.0]:
		for y: float in [-0.06, 0.06]:
			var hit := board.intersect_segment(word * Vector3(x, y, 0.1), word * Vector3(x, y, -0.1))
			assert_false(hit.is_empty())
			assert_between((word.affine_inverse() * (hit.position as Vector3)).z, -0.012, -0.001, "it is on its board, and not in it")
	assert_almost_eq(barn.lamps[0], bend.at(meant.lamps[0]), Vector3.ONE * 0.0001)
	var turns: Transform3D = barn.moves[0].at
	assert_lt(turns.origin.distance_to(bend.at((meant.moves[0].at as Transform3D).origin)), 0.03)
	assert_true(turns.basis.is_equal_approx(turns.basis.orthonormalized()), "it isn't bent itself")
	assert_between(rad_to_deg(turns.basis.z.angle_to((meant.moves[0].at as Transform3D).basis.z)), 0.1, 8.0)


func test_what_stands_on_it_goes_along_and_its_household_keeps_it() -> void:
	var plot := {"household": "madder", "house": "none", "kept": "well_off", "things": [{"thing": "shelter", "at": [0, 0], "kept": 0.2, "how": {"bend": {"sinks": "front_right", "by": 0.2}},
			"bears": [{"thing": "basket", "at": [1.8, 1.3], "up": 0.225}, {"thing": "basket", "at": [-1.8, -1.3], "up": 0.225}]}]}
	var farm := Farm.new()
	assert_not_null(autofree(farm.build(plot, null, func(_at: Vector2) -> float: return 0.0)), ", ".join(farm.problems))
	assert_eq(farm.made.map(func(one: PlotEdges) -> float: return one.kept), [0.2, 0.9, 0.9])
	var seen := _mesh_of(farm.made[0])
	var barn: Transform3D = farm.placed[0].at
	for i: int in [1, 2]:
		var stands: Vector3 = barn.affine_inverse() * (farm.placed[i].at as Transform3D).origin
		var floor_at: Vector3 = seen.intersect_segment(stands + Vector3.UP * 0.25, stands + Vector3.DOWN * 0.4).position
		assert_almost_eq(stands.y, floor_at.y, 0.03, "a basket on the floor")
	assert_lt((farm.placed[1].at as Transform3D).origin.y, (farm.placed[2].at as Transform3D).origin.y - 0.02, "and it is lower where the floor has sunk")


func test_what_was_built_later_looks_newer() -> void:
	var barn := _barn(5, {"kept": 0.0})
	var on: RefCounted = barn.skin.surfaces[Barn.BOARDS]
	var old := PackedFloat32Array()
	var newer := PackedFloat32Array()
	for i: int in on.vertices.size():
		if on.vertices[i].x > HALF.x + 0.5:
			newer.append(on.others[i].y)
		elif on.vertices[i].x < HALF.x - 0.5:
			old.append(on.others[i].y)
	assert_gt(_mean(old), _mean(newer) + 0.4)
	assert_gt(_spread(_ages({"built": "scrap", "years": [70, 30]})), _spread(_ages({"years": [70, 30]})) * 2.0, "and what was put together of scrap has wood of all ages")
	assert_eq(barn.skin.wear, 1.45, "whoever comes after it has his own hands")


func _ages(how: Dictionary) -> PackedFloat32Array:
	var on: RefCounted = _barn(5, how).skin.surfaces[Barn.BOARDS]
	var all := PackedFloat32Array()
	for i: int in on.vertices.size():
		if on.vertices[i].x > HALF.x + 0.5:
			all.append(on.others[i].y)
	return all


func _mean(of: PackedFloat32Array) -> float:
	return Array(of).reduce(func(sum: float, one: float) -> float: return sum + one, 0.0) / of.size()


func _spread(of: PackedFloat32Array) -> float:
	var mean := _mean(of)
	return sqrt(Array(of).reduce(func(sum: float, one: float) -> float: return sum + (one - mean) ** 2, 0.0) / of.size())


func test_who_has_more_keeps_it_better() -> void:
	var poor := _barn(5, {"kept": 0.0})
	var rich := _barn(5, {"kept": 1.0})
	assert_gt((poor._structures[0] as PlotBend).crooked, (rich._structures[0] as PlotBend).crooked)
	var paint := [poor, rich].map(func(barn: Barn) -> float: return barn.skin.surfaces[Barn.PAINT].others[0].y)
	assert_gt(paint[0], paint[1] + 0.3, "the paint of who can pay for it is new")
	assert_gt(_barn(5, {"bend": {"crooked": 2.0}})._structures[0].crooked, 1.9, "a plot has the last word")


func test_a_household_keeps_things_by_its_means_unless_its_plot_says_so() -> void:
	var of: Dictionary = TownRecords.read("goldthorpe").households[0]
	var plot := {"household": of.id, "town": "goldthorpe"}
	assert_eq(PlotBuilder.kept_of(plot), HouseHand.KEPT[of.means])
	assert_eq(PlotBuilder.kept_of(plot.merged({"kept": 0.35})), 0.35)
	assert_eq(PlotBuilder.kept_of(plot.merged({"kept": "rich"})), 1.0)
	assert_eq(PlotBuilder.kept_of({"household": "nobody", "town": "goldthorpe"}), -1.0, "nobody knows")
	assert_eq(PlotBuilder.kept_of({"household": "nobody", "town": "nowhere"}), -1.0, "nor of a town without a file")
	var builder := PlotBuilder.new()
	builder.check({"household": "nobody", "kept": "splendid", "things": [{"thing": "barrel", "at": [0, 0], "kept": 3.0}]})
	assert_eq(builder.problems.size(), 2)


func test_what_spans_the_ground_stays_on_it() -> void:
	var hill := func(at: Vector2) -> float: return 0.16 * at.x + 0.2 * sin(at.y)
	var bend := PlotBend.new(Rect2(-5, -3, 10, 6), 7.0, 11, {}, hill)
	for x: float in [-5.0, -1.0, 4.0]:
		for z: float in [-3.0, 0.5, 3.0]:
			var foot := bend.at(Vector3(x, hill.call(Vector2(x, z)), z))
			assert_almost_eq(foot.y, float(hill.call(_flat(foot))), 0.005)
	bend.adds("top", 5.0, {"aside": [0.2, 0.0]})
	var was := PlotBend.new(Rect2(-5, -3, 10, 6), 7.0, 11, {}, hill)
	assert_almost_eq(bend.at(Vector3(0, 6, 0)).x - was.at(Vector3(0, 6, 0)).x, 0.2, 0.001, "a cap that sits aside")
	assert_almost_eq(bend.at(Vector3(0, 3, 0)), was.at(Vector3(0, 3, 0)), Vector3.ONE * 0.0001)


func test_what_is_no_structure_is_as_it_was() -> void:
	var made := []
	for how_kept: float in [-1.0, 0.0, 1.0]:
		var stuff := PlotEdges.new(5)
		stuff.kept = how_kept
		stuff.make("shelter", {})
		assert_eq(stuff.carries(Vector3(0.3, 0.0, 0.2)), Transform3D.IDENTITY)
		made.append(stuff.skin.surfaces[PlotEdges.TIMBER].arrays())
	assert_eq(made[0], made[1])
	assert_eq(made[0], made[2])
