extends GutTest
## Tracks in snow and sand (GroundTracks, Footfalls and FootPuffs, #335; docs/design/world-building.md, "Tracks in snow
## and sand") on a small flat ground that this test makes, of 192 x 192 m in strips from west to east: snow, desert,
## beach, and then grounds that take none. The real player walks on it with the real controls.
##
## A foot leaves a print where it is, in its direction, as its ground has it; on other grounds it leaves none; and it
## fills up in time, or a wave takes it. The map on the GPU is looked at where there is one (xvfb-run, not --headless).

const PLAYER := preload("res://scenes/player/player.tscn")
const SPACING := 2.0
const SIDE := 128
## The strips from north to south, and metres that each is wide.
const STRIPS: Array[String] = ["snow", "desert", "beach", "grassland", "rock", "earth", "desert_pan", "sand_bar"]
const WIDE := 24.0
const DRY := -100.0
## Metres under the ground where the sea keeps it wet, but its waves don't come.
const WET := -0.3
## The game runs so many times as fast, in steps as long as they always are.
const FASTER := 3
## Milliseconds that a frame may take on a busy machine: as many physics steps as fit in one.
const LONG_FRAME := 60

var _terrain: Terrain3D
var _floor: StaticBody3D
var _water: WaterLevel
var _player: Player
var _tracks: GroundTracks
var _ticks := Engine.physics_ticks_per_second


func before_all() -> void:
	Engine.physics_ticks_per_second = _ticks * FASTER
	Engine.time_scale = FASTER
	_terrain = Terrain3D.new()
	_terrain.vertex_spacing = SPACING
	_terrain.free_editor_textures = false
	GroundMix.lay_on(_terrain, DRY)
	add_child(_terrain)
	_terrain.set_clipmap_target(_terrain)
	_terrain.change_region_size(SIDE)
	var heights := PackedFloat32Array()
	var control := PackedInt32Array()
	for z in SIDE:
		for x in SIDE:
			heights.append(0.0)
			var strip := mini(int(z * SPACING / WIDE), STRIPS.size() - 1)
			control.append(Terrain3DUtil.enc_base(GroundMix.grounds().find(STRIPS[strip])))
	var region := Terrain3DRegion.new()
	region.location = Vector2i.ZERO
	region.region_size = SIDE
	region.vertex_spacing = SPACING
	region.height_map = Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RF, heights.to_byte_array())
	region.control_map = Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RF, control.to_byte_array())
	region.calc_height_range()
	_terrain.data.add_region(region)
	_floor = StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	_floor.add_child(shape)
	add_child(_floor)


func after_all() -> void:
	Engine.physics_ticks_per_second = _ticks
	Engine.time_scale = 1.0
	_floor.free()
	_terrain.free()
	get_node("/root/GameSettings").reset()


func before_each() -> void:
	get_node("/root/GameSettings").reset()


func after_each() -> void:
	for action: StringName in [&"move_forward", &"sprint", &"jump"]:
		Input.action_release(action)


## The middle of a strip, from its west end.
func _on(ground: String, x := 40.0) -> Vector3:
	return Vector3(x, 0.0, (STRIPS.find(ground) + 0.5) * WIDE)


func _a_player(at: Vector3, facing := Vector3.RIGHT) -> Player:
	var player: Player = PLAYER.instantiate()
	player.capture_mouse = false
	player.position = at
	add_child_autofree(player)
	player.look_toward(facing)
	return player


## The player on [param ground], looking east, with the sea at [param sea].
func _start(ground: String, sea := DRY) -> void:
	_water = WaterLevel.new()
	_water.terrain = _terrain
	_water.sea_level = sea
	add_child_autofree(_water)
	_player = _a_player(_on(ground))
	_tracks = GroundTracks.new()
	add_child_autofree(_tracks)
	_tracks.begin(_terrain, _water, _player)
	await wait_physics_frames(10)


func _walk(seconds: float, runs := false) -> void:
	Input.action_press(&"move_forward")
	if runs:
		Input.action_press(&"sprint")
	await wait_physics_frames(int(seconds * _ticks))
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")


## The prints since the first few, made while the player stood.
func _made_since(count: int) -> Array[GroundTracks.Print]:
	return _tracks.prints.slice(count)


func test_a_walk_leaves_prints_where_the_feet_were() -> void:
	for ground: String in ["snow", "desert"]:
		await _start(ground)
		var before := _tracks.prints.size()
		var from := _player.global_position
		await _walk(2.5)
		var went := _player.global_position.x - from.x
		var prints := _made_since(before)
		assert_gt(prints.size(), 4, "%s: %.1f m" % [ground, went])
		var left := 0
		for i in prints.size():
			var print := prints[i]
			left += int(print.left)
			assert_gt(print.way.dot(Vector2.RIGHT), 0.8, "%s: its toes point where the player went" % ground)
			assert_between(print.place.x, from.x - 0.5, _player.global_position.x + 0.8, "on the way")
			# The left foot is to the north of who walks east.
			assert_between((from.z - print.place.y) * (1.0 if print.left else -1.0), -0.06, 0.3, "on its own side")
			assert_between(print.length, 0.15, 0.4, "as long as a foot")
			assert_gt(_tracks.depth_at(print.place), 0.01, "the ground is pressed in there")
			assert_eq(_tracks.depth_at(print.place + Vector2(0, 1.5)), 0.0, "and not beside it")
		assert_almost_eq(left, prints.size() - left, 2, "both feet")
		_tracks.free()
		_player.free()


func test_a_print_is_where_the_foot_is() -> void:
	await _start("snow")
	await _walk(1.5)
	var skeleton: Skeleton3D = _player.find_children("*", "Skeleton3D", true, false)[0]
	# The feet stand still now, each in its print.
	await wait_physics_frames(30)
	for side: String in ["Left", "Right"]:
		var ankle := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(side + "Foot")).origin
		var ball := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(side + "Toes")).origin
		var way := Vector2(ball.x - ankle.x, ball.z - ankle.z).normalized()
		var its := _tracks.prints.filter(func(print: GroundTracks.Print) -> bool: return print.left == (side == "Left"))
		var print: GroundTracks.Print = its.back()
		var off := Vector2(ball.x, ball.z) - way * Footfalls.BALL * print.length - print.place
		# As the player stops, a foot slides on a little, by how far they were in their step (#398).
		assert_lt(absf(off.dot(way)), Footfalls.SLID + 0.005, "%s: no farther along than a foot slides in its print" % side)
		assert_lt(absf(off.dot(way.orthogonal())), 0.03, "%s: and not beside it" % side)
		assert_gt(way.dot(print.way), 0.99, "%s: the same way" % side)


## They last as long as their ground has it, however far the player goes, who may come back along their own track (#398).
func test_who_goes_far_and_comes_back_finds_their_prints() -> void:
	await _start("snow")
	await _walk(1.5)
	var prints := _tracks.prints.duplicate()
	assert_gt(prints.size(), 2)
	var here := _player.global_position
	_player.set_physics_process(false)
	_player.global_position.x += 4.0 * _tracks.reach()
	_player.reset_physics_interpolation()
	await wait_seconds(3.0 * GroundTracks.LOOKS)
	_player.global_position = here
	_player.reset_physics_interpolation()
	await wait_seconds(GroundTracks.LOOKS)
	for print: GroundTracks.Print in prints:
		assert_true(print in _tracks.prints)
		assert_gt(_tracks.depth_at(print.place), 0.9 * print.deep, "and as deep as they were")


func test_other_grounds_take_none() -> void:
	for ground: String in ["grassland", "rock", "earth", "desert_pan"]:
		await _start(ground)
		await _walk(1.5)
		assert_eq(_tracks.prints.size(), 0, ground)
		assert_eq(_tracks.puffs.count(), 0, ground)
		assert_eq((_player.get_node(^"Visual").get_child(0) as Node3D).position.y, 0.0, "one does not sink into " + ground)
		_tracks.free()
		_player.free()

## A road over the snow and the sand (#382), from north to south at x 121, as tools/worldgen/paint.py paints one: it is half
## of what the maps say up to 3.3 m beside it, and the red of the colour says where its edge is.
func test_a_road_takes_none_and_the_ground_beside_it_all() -> void:
	const ROAD_X := 121.0
	var region := _terrain.data.get_region(Vector2i.ZERO)
	var control := region.control_map
	var colour := region.color_map
	var ids := GroundMix.grounds()
	var half := GroundMix.roads()[ids.find("cobbles")]
	region.control_map = control.duplicate()
	region.color_map = Image.create_empty(SIDE, SIDE, false, Image.FORMAT_RGBA8)
	region.color_map.fill(Color(1.0, 0.5, 1.0, 0.5))
	for z in SIDE:
		for x in SIDE:
			var from := x * SPACING - ROAD_X
			region.color_map.set_pixel(x, z, Color(0.5 + 0.5 * clampf(from / half / GroundMix.NO_ROAD, -1.0, 1.0), 0.5, 1.0, 0.5))
			if absf(from) < half + 3.3:
				var land := Terrain3DUtil.get_base(Terrain3DUtil.as_uint(control.get_pixel(x, z).r))
				var both := Terrain3DUtil.enc_base(land) | Terrain3DUtil.enc_overlay(ids.find("cobbles")) | Terrain3DUtil.enc_blend(128)
				region.control_map.set_pixel(x, z, Color(Terrain3DUtil.as_float(both), 0, 0))
	_terrain.data.update_maps()
	await _start("snow")
	for ground: String in ["snow", "desert"]:
		for side: float in [-1.0, 1.0]:
			var beside: Array = _tracks.ground_at(_on(ground, ROAD_X + side * (half + 0.4)))
			assert_eq(_tracks.ground_at(_on(ground, ROAD_X + side * (half - 0.4)))[1], 0.0, "none on the stones over " + ground)
			assert_eq(beside, _tracks.ground_at(_on(ground, 60.0)), "right beside them as anywhere: " + ground)
			assert_almost_eq(beside[1], 1.0, 0.001)
	region.control_map = control
	region.color_map = colour
	_terrain.data.update_maps()



func test_each_ground_has_prints_of_its_own_kind() -> void:
	var mix := GroundMix.read()
	await _start("snow")
	var snow: Array = _tracks.ground_at(_on("snow"))
	var sand: Array = _tracks.ground_at(_on("beach"))
	assert_eq([snow[1], sand[1]], [1.0, 1.0])
	assert_eq(snow[0].deep, mix.tracks.snow.deep)
	assert_eq(sand[0].deep, mix.tracks.dry_sand.deep, "far from the sea a beach is dry")
	assert_gt(snow[0].deep, sand[0].deep, "one sinks in farther")
	assert_gt(snow[0].lasts, sand[0].lasts, "loose sand runs back sooner")
	assert_eq(_tracks.ground_at(_on("sand_bar"))[0].deep, mix.tracks.wet_sand.deep, "by a river it is always wet")
	_tracks.free()
	_player.free()
	await _start("beach", WET)
	var wet: Array = _tracks.ground_at(_on("beach"))
	assert_eq(wet[0].deep, mix.tracks.wet_sand.deep)
	assert_lt(wet[0].deep, sand[0].deep, "it is firm")
	assert_gt(wet[0].sole, sand[0].sole, "so one sees the toes")
	assert_eq(wet[0].puff, 0.0, "and nothing flies up")
	assert_eq(_tracks.ground_at(_on("snow"))[0].deep, mix.tracks.snow.deep, "snow is snow by the sea too")
	await _walk(1.5)
	assert_gt(_tracks.prints.size(), 2)
	assert_eq(_tracks.puffs.count(), 0)


func test_prints_fade_out_where_the_ground_ends() -> void:
	await _start("beach")
	# The last vertex of the beach is 2 m from the first of the grassland.
	var border := STRIPS.find("grassland") * WIDE
	var last := 1.0
	for i in 9:
		var ground := _tracks.ground_at(Vector3(40, 0, border - 2.0 + 0.25 * i))
		assert_lte(ground[1], last, "less and less")
		if ground[1] == 0.0:
			assert_eq(ground[0], {})
		last = ground[1]
	assert_eq(last, 0.0)
	assert_almost_eq(_tracks.ground_at(Vector3(40, 0, border - 1.0))[1], 0.5, 0.01, "half of it halfway")


func test_who_runs_or_lands_presses_deeper() -> void:
	await _start("snow")
	await _walk(1.5)
	var walked := _tracks.prints.back() as GroundTracks.Print
	var before := _tracks.prints.size()
	await _walk(1.5, true)
	var ran := _made_since(before).map(func(print: GroundTracks.Print) -> float: return print.deep)
	assert_gt(ran.size(), 2)
	assert_gt(ran.max(), walked.deep * 1.1, "deeper than %.3f" % walked.deep)
	assert_gt(_tracks.puffs.count(), 0, "and snow flies up")
	await wait_physics_frames(30)
	before = _tracks.prints.size()
	var jump := InputEventAction.new()
	jump.action = &"jump"
	jump.pressed = true
	Input.parse_input_event(jump)
	await wait_physics_frames(8)
	jump = jump.duplicate()
	jump.pressed = false
	Input.parse_input_event(jump)
	await wait_physics_frames(6)
	var in_the_air := _tracks.prints.size()
	await wait_physics_frames(8)
	assert_false(_player.is_on_floor())
	assert_eq(_tracks.prints.size(), in_the_air, "none in the air")
	before = in_the_air
	await wait_until(_player.is_on_floor, 3.0)
	await wait_physics_frames(12)
	var landed := _made_since(before).map(func(print: GroundTracks.Print) -> float: return print.deep)
	assert_gt(landed.size(), 1, "both feet")
	assert_gt(landed.max(), ran.max(), "who lands presses deepest")


func test_who_stands_still_makes_no_more() -> void:
	await _start("snow")
	await wait_physics_frames(30)
	var before := _tracks.prints.size()
	await wait_physics_frames(120)
	assert_eq(_tracks.prints.size(), before)


func test_the_body_sinks_into_soft_ground() -> void:
	await _start("snow")
	await _walk(1.5)
	var body: Node3D = _player.get_node(^"Visual").get_child(0)
	assert_almost_eq(body.position.y, -float(GroundMix.read().tracks.snow.sinks), 0.02)
	_tracks.free()
	assert_eq(body.position.y, 0.0, "and is itself again without the tracks")


func test_prints_fill_up_in_time() -> void:
	await _start("desert")
	await _walk(1.5)
	# They still slow down, and would put a last foot over that print: after the time below, when a frame takes long (#433).
	_player.set_physics_process(false)
	var print := _tracks.prints.back() as GroundTracks.Print
	var deep := _tracks.depth_at(print.place)
	var lasts := print.ends - print.born
	OS.delay_msec(LONG_FRAME)
	_tracks.time += lasts * 0.5
	await wait_process_frames(2)
	assert_almost_eq(_tracks.depth_at(print.place), deep * 0.5, deep * 0.1, "half of it is left")
	OS.delay_msec(LONG_FRAME)
	_tracks.time += lasts * 0.6
	await wait_process_frames(2)
	assert_eq(_tracks.depth_at(print.place), 0.0)
	assert_false(print in _tracks.prints, "and it is forgotten")


func test_a_wave_washes_them_out() -> void:
	await _start("beach", WET)
	await _walk(1.5)
	var count := _tracks.prints.size()
	assert_gt(count, 2)
	await wait_process_frames(10)
	assert_gt(_tracks.prints.back().ends - _tracks.time, 60.0, "where no wave comes they stay")
	_water.sea_level = 0.1
	_player.set_physics_process(false)
	await wait_seconds(GroundTracks.WASHES + 1.0)
	assert_eq(_tracks.prints.size(), 0)


func test_others_near_by_leave_tracks_too() -> void:
	await _start("snow")
	# Someone else on the same legs, and one who is too far away.
	var other := _a_player(_on("snow") + Vector3(0, 0, 5))
	other.add_to_group(Footfalls.GROUP)
	var far := _a_player(_on("snow", 40.0 + _tracks.reach() * 1.2))
	far.add_to_group(Footfalls.GROUP)
	await wait_seconds(GroundTracks.LOOKS + 0.1)
	await _walk(1.5)
	var beside := func(who: Player) -> int:
		var at := Vector2(who.global_position.x, who.global_position.z)
		return _tracks.prints.filter(func(print: GroundTracks.Print) -> bool: return print.place.distance_to(at) < 3.0).size()
	assert_gt(beside.call(other), 2)
	assert_eq(beside.call(far), 0)
	# One who goes takes nothing along.
	other.free()
	await wait_process_frames(3)
	assert_gt(_tracks.prints.size(), 4)


func test_the_graphics_settings_say_how_much() -> void:
	assert_eq(GroundTracks.QUALITY.keys(), SettingsCatalog.choice_values(SettingsCatalog.find("tracks")))
	var settings: Node = get_node("/root/GameSettings")
	await _start("snow")
	assert_eq(_tracks.quality, "medium")
	await _walk(1.5)
	assert_gt(_tracks.prints.size(), 2)
	settings.set_value("tracks", "off")
	assert_eq(_tracks.quality, "off")
	assert_eq(_tracks.prints.size(), 0)
	assert_eq((_player.get_node(^"Visual").get_child(0) as Node3D).position.y, 0.0, "one stands on the ground again")
	await _walk(1.0)
	assert_eq(_tracks.prints.size(), 0, "off is off")
	assert_eq(_tracks.puffs.count(), 0)
	var reach := 0.0
	for level: String in ["low", "medium", "high", "ultra"]:
		settings.set_value("tracks", level)
		assert_gt(_tracks.reach(), reach, "%s reaches farther" % level)
		reach = _tracks.reach()
	await _walk(1.5)
	assert_gt(_tracks.prints.size(), 2, "and on again")


func test_a_puff_ends() -> void:
	var puffs := FootPuffs.new()
	add_child_autofree(puffs)
	var kind := GroundMix.TRACKS.merged(GroundMix.read().tracks.snow, true)
	assert_eq(puffs.count(), 0)
	assert_eq(puffs.multimesh.visible_instance_count, 0, "nothing is drawn")
	for i in FootPuffs.MOST + 5:
		puffs.add(Vector3.ZERO, Vector2.RIGHT, 1.0, 3.0, kind)
	assert_eq(puffs.count(), FootPuffs.MOST, "the oldest make room")
	puffs.add(Vector3.ZERO, Vector2.RIGHT, 0.0, 3.0, kind)
	puffs.time = 0.5 * kind.puff_hangs
	assert_eq(puffs.count(), FootPuffs.MOST)
	puffs.time = FootPuffs.LASTS * kind.puff_hangs
	assert_eq(puffs.count(), 0)
	assert_eq(puffs.multimesh.visible_instance_count, 0)


## Rendered only with a display.
func test_the_map_has_the_prints() -> void:
	if RenderingServer.get_rendering_device() == null:
		pass_test("headless: there is no map without a renderer")
		return
	await _start("snow")
	await _walk(2.0)
	await wait_process_frames(3)
	var map := _tracks.read_map()
	var deepest := 0.0
	for print in _tracks.prints:
		var there := map.get_pixelv(_tracks.texel_at(print.place)).r
		deepest = minf(deepest, there)
		assert_lt(there, -0.5 * print.deep, "pressed in at %s" % print.place)
		assert_almost_eq(map.get_pixelv(_tracks.texel_at(print.place + Vector2(0, 1.5))).r, 0.0, 0.001, "and flat beside it")
	var print := _tracks.prints.back() as GroundTracks.Print
	var deep := map.get_pixelv(_tracks.texel_at(print.place)).r
	# They keep their place in the map when it moves, and fill up as the rules say.
	_player.global_position.x += 3.0
	_player.reset_physics_interpolation()
	_tracks.time += (print.ends - print.born) * 0.5
	await wait_process_frames(GroundTracks.PARTS + 3)
	var later := _tracks.read_map().get_pixelv(_tracks.texel_at(print.place)).r
	assert_almost_eq(later, deep * 0.5, absf(deep) * 0.2, "half full, of %.3f" % deep)
	# Far away and back: those that left the map come back into it.
	var here := _player.global_position
	_player.global_position.x += 2.5 * _tracks.reach()
	_player.reset_physics_interpolation()
	_player.set_physics_process(false)
	await wait_process_frames(3)
	assert_almost_eq(_tracks.read_map().get_pixelv(_tracks.texel_at(print.place)).r, 0.0, 0.001, "wiped, for another place is there now")
	_player.global_position = here
	_player.reset_physics_interpolation()
	await wait_process_frames(3)
	assert_almost_eq(_tracks.read_map().get_pixelv(_tracks.texel_at(print.place)).r, later, absf(deep) * 0.2)


## A map that only counts what the GPU is asked to do, for it needs none.
class Counted extends GroundTracks:
	var asked: Array[int] = []

	func _set_quality() -> void:
		_texture = Texture2DRD.new()
		_filled.resize(PARTS)
		_filled.fill(time)

	func _take_down() -> void:
		pass

	func _work(jobs: Array[PackedByteArray]) -> void:
		asked.append(jobs.size())


## While the window is minimised the game goes on, but what the GPU is asked to do stays with the renderer until a frame is
## drawn (#449): so nothing is asked, and the map is made anew when there is one. Without a display no frame is ever drawn,
## but those that this asks for.
func test_nothing_is_asked_of_the_gpu_while_no_frame_is_drawn() -> void:
	if RenderingServer.get_rendering_device() != null:
		pass_test("with a display the next test looks at the map itself")
		return
	_player = _a_player(_on("snow"))
	_tracks = Counted.new()
	add_child_autofree(_tracks)
	_tracks.begin(_terrain, null, _player)
	await _walk(2.0)
	var asked: Array[int] = _tracks.asked
	assert_gt(_tracks.prints.size(), 3, "the prints are counted all the same")
	assert_eq(asked, [] as Array[int], "but not drawn")
	assert_eq(_tracks._jobs.size(), 0, "nor kept for later")
	RenderingServer.force_draw(false)
	assert_eq(asked.size(), 1)
	assert_eq(asked[0], 1 + _tracks.prints.size(), "the map is wiped and has all of them")
	RenderingServer.force_draw(false)
	assert_eq(asked.size(), 1, "once")


## Rendered only with a display.
func test_the_map_has_the_prints_made_while_no_frame_was_drawn() -> void:
	if RenderingServer.get_rendering_device() == null:
		pass_test("headless: there is no map without a renderer")
		return
	await _start("snow")
	await _walk(1.5)
	await wait_process_frames(3)
	RenderingServer.render_loop_enabled = false
	await _walk(1.5)
	# Long enough that the ground would be flat again if the whole of it were filled up at once afterwards.
	_tracks.time += 0.5 * (_tracks.prints[0].ends - _tracks.prints[0].born)
	await wait_process_frames(3)
	RenderingServer.render_loop_enabled = true
	await wait_process_frames(GroundTracks.PARTS + 3)
	var map := _tracks.read_map()
	var looked := 0
	for print in _tracks.prints:
		if _tracks.prints.any(func(other: GroundTracks.Print) -> bool: return other != print and other.place.distance_to(print.place) < 0.6 * print.length):
			# The deeper of two in one place is seen.
			continue
		looked += 1
		var left := print.deep * _tracks._left_of(print)
		assert_almost_eq(map.get_pixelv(_tracks.texel_at(print.place)).r, -left, 0.4 * left, "as deep as it is now, at %s" % print.place)
	assert_gt(looked, 3)
