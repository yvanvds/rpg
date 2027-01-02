extends GutTest
## A [Ladder] and the way a body goes up it ([PlayerClimbing]), without a player or physics (#584): rungs, the two ends, and where hands and feet are at every moment, for
## bodies and ladders of every size. In the game: tests/test_player_climbing.gd.

const SIZES := [[3.3, 0.5, 0.26, 0.5], [1.65, 0.25, 0.17, 0.42], [2.4, 0.3, 0.26, 0.5], [6.0, 0.8, 0.3, 0.55], [1.0, 0.2, 0.25, 0.5]]
## How large next to a human: a gnome, a human, the tallest elf.
const TALL := [0.4, 1.0, 1.45]


func _ladder(size: Array) -> Ladder:
	var ladder := Ladder.new()
	ladder.height = size[0]
	ladder.lean = size[1]
	ladder.gap = size[2]
	ladder.width = size[3]
	add_child_autofree(ladder)
	return ladder


func _body(tall: float) -> PlayerClimbing.Body:
	var body := PlayerClimbing.Body.new()
	for part: String in ["leg", "hip", "ankle", "ball", "aside", "ahead", "foot", "shoulder", "shoulder_aside", "arm", "hand", "neck"]:
		body.set(part, body.get(part) * tall)
	return body


func _each(what: Callable) -> void:
	for size: Array in SIZES:
		var ladder := _ladder(size)
		for tall: float in TALL:
			what.call(ladder, _body(tall), "%.2f m, body %.2f" % [size[0], tall])


func test_the_rungs_end_at_the_upper_floor() -> void:
	for size: Array in SIZES:
		var ladder := _ladder(size)
		assert_almost_eq(ladder.point(ladder.get_length(), 0.0), Vector3(0.0, size[0], -size[1]), Vector3.ONE * 0.001)
		assert_almost_eq(ladder.get_gap(), size[2], 0.06)
		for number in range(1, ladder.count()):
			assert_between(ladder.rung(number).y, 0.1, ladder.height - 0.1)
			assert_gt(ladder.rung(number).y, ladder.rung(number - 1).y)


func test_where_one_gets_on() -> void:
	var ladder := _ladder(SIZES[1])
	ladder.rotation.y = 1.0
	ladder.position = Vector3(5, 2, 3)
	for at: Array in [[Vector3(0, 0, 0.8), true, false], [Vector3(0, 1.65, -1.0), false, true], [Vector3(0, 0, -1.0), false, false], [Vector3(0, 1.65, 0.5), false, false],
			[Vector3(0, 0, 1.5), false, false], [Vector3(1.0, 0, 0.5), false, false], [Vector3(0, 0.9, 0.5), false, false]]:
		assert_eq(ladder.is_at_end(ladder.to_global(at[0]), false), at[1], "foot, %s" % at[0])
		assert_eq(ladder.is_at_end(ladder.to_global(at[0]), true), at[2], "top, %s" % at[0])


func test_what_is_solid_stops_no_camera() -> void:
	var ladder := _ladder(SIZES[0])
	var solid: StaticBody3D = ladder.get_node("Solid")
	assert_eq(solid.collision_layer, Ladder.LAYER)
	assert_eq(solid.collision_mask, 0)


func test_it_shows_itself_unless_the_scene_does() -> void:
	assert_not_null(_ladder(SIZES[0]).get_node_or_null("Drawn"))
	var bare := Ladder.new()
	bare.shows = false
	add_child_autofree(bare)
	assert_null(bare.get_node_or_null("Drawn"))
	var mesh := LadderShape.build(bare)
	assert_gt(mesh.get_aabb().size.y, bare.height + bare.above * 0.9)


func test_up_and_down_without_a_jump() -> void:
	_each(func(ladder: Ladder, body: PlayerClimbing.Body, who: String) -> void:
		for at_top: bool in [false, true]:
			var course := PlayerClimbing.new(ladder, body, at_top)
			course.phase = PlayerClimbing.CLIMBS
			assert_almost_eq(course.place(course.way).y, ladder.height if at_top else 0.0, 0.001, who)
			var ticks := 0
			var far := 0.0
			while course.phase == PlayerClimbing.CLIMBS and ticks < 3000:
				var before := course.place(course.way)
				course.climb(-1 if at_top else 1, false, 1.0 / 60.0)
				far = maxf(far, before.distance_to(course.place(course.way)))
				ticks += 1
			assert_eq(course.phase, PlayerClimbing.OVER, who)
			assert_lt(far, 0.03, who)
			assert_almost_eq(course.place(course.way).y, 0.0 if at_top else ladder.height, 0.001, who))


func test_hands_and_feet_go_from_rung_to_rung() -> void:
	_each(func(ladder: Ladder, body: PlayerClimbing.Body, who: String) -> void:
		var course := PlayerClimbing.new(ladder, body, false)
		var last := {}
		var jumps := 0.0
		var both_off := 0
		var steps := 1200
		for step in steps + 1:
			var way := course._whole * step / steps
			var off := 0
			for limb in 4:
				var spot := course.foot(limb, way) if limb < 2 else course.hand(limb - 2, way)
				if last.has(limb):
					jumps = maxf(jumps, spot.at.distance_to(last[limb]))
				last[limb] = spot.at
				if limb < 2 and spot.swings > 0.02:
					off += 1
			both_off += int(off == 2)
		assert_lt(jumps, 0.05, who + ": no hand or foot jumps")
		assert_eq(both_off, 0, who + ": one foot always stands"))


func test_a_foot_that_stands_can_be_reached() -> void:
	# The leg is long enough for where the foot is, and is not folded to nothing.
	_each(func(ladder: Ladder, body: PlayerClimbing.Body, who: String) -> void:
		var course := PlayerClimbing.new(ladder, body, false)
		var longest := 0.0
		for step in 400:
			var way := course._floor * step / 400
			var hip := course.place(way) + course.hips(way) + Vector3(0.0, body.hip, 0.0)
			for side in 2:
				var ball := course.foot(side, way).at
				var ankle := ball + Vector3(0.0, body.ankle - body.ball, body.foot)
				longest = maxf(longest, (hip - ankle).length() / body.leg)
		assert_lt(longest, 1.08, "%s: %.2f of the leg" % [who, longest]))


func test_at_rest_they_hang_on_a_rung_and_stay() -> void:
	_each(func(ladder: Ladder, body: PlayerClimbing.Body, who: String) -> void:
		var course := PlayerClimbing.new(ladder, body, false)
		course.phase = PlayerClimbing.CLIMBS
		while course.way < course._last_rest * 0.6:
			course.climb(1, false, 1.0 / 60.0)
		for tick in 120:
			course.climb(0, false, 1.0 / 60.0)
		var at := course.way
		course.climb(0, false, 1.0 / 60.0)
		assert_almost_eq(course.way, at, 0.0001, who)
		assert_true(course.can_let_go())
		for side in 2:
			assert_almost_eq(course.foot(side, at).swings, 0.0, 0.03, who)
			assert_almost_eq(course.hand(side, at).swings, 0.0, 0.15, who))


func test_a_way_that_is_blocked_is_given_up() -> void:
	var course := PlayerClimbing.new(_ladder(SIZES[0]), _body(1.0), false)
	var ticks := 0
	while course.phase == PlayerClimbing.COMES and ticks < 600:
		course.come(Vector3(0.5, 0.0, 1.2), 1.5, 1.0 / 60.0)
		ticks += 1
	assert_eq(course.phase, PlayerClimbing.OVER)
	assert_lt(ticks, 60)


func test_its_pieces_are_the_same_ladder() -> void:
	# (#585) A house gives each of them its own colour.
	var ladder := _ladder(SIZES[0])
	var pieces := LadderShape.pieces(ladder)
	assert_eq(pieces.size(), 2 + ladder.count() - 1, "two poles, and the rungs")
	var corners := 0
	for arrays: Array in pieces:
		corners += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size()
	assert_eq(corners, (LadderShape.build(ladder).surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size())
