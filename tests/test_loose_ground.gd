extends GutTest
## Glints on snow and dry sand, and what the wind blows of them (LooseGround and BlownVeils, #336;
## docs/design/world-building.md, "Glints, and what the wind blows"), on a small ground that this test makes, of 256 x
## 256 m in strips from north to south: snow, desert, beach, and then grounds on which nothing lies loose. It is flat but
## for a ridge across all of them in the east.
##
## A veil sets out where a gust is strong, on snow and dry sand alone; it goes with the wind that bends the grass, and none in a calm or a breeze; not
## under a roof and no farther than a wall; and the settings turn it all off.

const SPACING := 2.0
const SIDE := 128
const STRIPS: Array[String] = ["snow", "desert", "beach", "grassland", "rock", "earth"]
const WIDE := 40.0
const DRY := -100.0
const RIDGE_AT := 210.0
const RIDGE_HIGH := 10.0
const WAY := Vector3(Wind.WAY.x, 0, Wind.WAY.y)

var _terrain: Terrain3D
var _sun: DirectionalLight3D
var _body: CharacterBody3D
var _loose: LooseGround


func before_all() -> void:
	_terrain = Terrain3D.new()
	_terrain.vertex_spacing = SPACING
	_terrain.free_editor_textures = false
	_terrain.collision_mode = Terrain3DCollision.DISABLED
	GroundMix.lay_on(_terrain, DRY)
	add_child(_terrain)
	_terrain.set_clipmap_target(_terrain)
	_terrain.change_region_size(SIDE)
	var heights := PackedFloat32Array()
	var control := PackedInt32Array()
	for z in SIDE:
		for x in SIDE:
			heights.append(maxf(0.0, RIDGE_HIGH * (1.0 - absf(x * SPACING - RIDGE_AT) / 16.0)))
			control.append(Terrain3DUtil.enc_base(GroundMix.grounds().find(STRIPS[mini(int(z * SPACING / WIDE), STRIPS.size() - 1)])))
	var region := Terrain3DRegion.new()
	region.location = Vector2i.ZERO
	region.region_size = SIDE
	region.vertex_spacing = SPACING
	region.height_map = Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RF, heights.to_byte_array())
	region.control_map = Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RF, control.to_byte_array())
	region.calc_height_range()
	_terrain.data.add_region(region)


func after_all() -> void:
	_terrain.free()
	get_node("/root/GameSettings").reset()


func before_each() -> void:
	get_node("/root/GameSettings").reset()
	seed(3)


## A place in a strip, so that a veil round it stays there.
func _on(ground: String, x := 90.0) -> Vector3:
	return Vector3(x, 0.0, (STRIPS.find(ground) + 0.5) * WIDE)


## The loose ground round someone at [param at], with the sea at [param sea]; it does nothing by itself.
func _start(at: Vector3, sea := DRY) -> void:
	var water := WaterLevel.new()
	water.terrain = _terrain
	water.sea_level = sea
	add_child_autofree(water)
	_sun = DirectionalLight3D.new()
	_sun.light_energy = 1.1
	add_child_autofree(_sun)
	_body = CharacterBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	_body.add_child(shape)
	_body.position = at + Vector3.UP
	add_child_autofree(_body)
	_loose = LooseGround.new()
	add_child_autofree(_loose)
	_loose.begin(_terrain, water, _body, _sun)
	_loose.set_physics_process(false)
	_loose.set_process(false)
	await wait_physics_frames(2)


## Has the wind blown so long that all that can is driven along at [param place], or
## nothing for some metres round it.
func _blow(place: Vector3, strong := true) -> void:
	for tenth in 20000:
		_loose.wind_time = 0.1 * tenth
		var gusts := []
		for along: float in [0.0] if strong else [-6.0, -3.0, 0.0, 3.0, 6.0]:
			gusts.append(_loose.gust_at(Vector2(place.x, place.z) + Wind.WAY * along))
		if gusts[0] > 0.95 if strong else gusts.max() < 0.25:
			_loose.veils.time = _loose.wind_time
			return
	fail_test("there is no such gust")


## How many of 20 veils set out round [param place] in a gust.
func _sent(place: Vector3, strong := true) -> int:
	# They set out some ten metres before it.
	_blow(place - WAY * 10.0, strong)
	_loose.veils.clear()
	var sent := 0
	for i in 20:
		sent += int(_loose.send(place + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2))))
	assert_eq(_loose.veils.count(), sent)
	return sent


func _wall(at: Vector3, size: Vector3) -> void:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	wall.add_child(shape)
	wall.position = at
	add_child_autofree(wall)


func test_a_gust_drives_snow_and_dry_sand_along() -> void:
	await _start(_on("snow"))
	for ground: String in ["snow", "desert", "beach"]:
		assert_gt(_sent(_on(ground)), 12, "in a gust: " + ground)
		assert_eq(_sent(_on(ground), false), 0, "calm: " + ground)


## The seconds of play in which something is driven along at a place, of so many, and how much of it on average.
func _driven(strength: float) -> Array:
	_loose.strength = strength
	var seconds := 0
	var much := 0.0
	for second in 2000:
		_loose.wind_time = 5.0 * second
		var driven := _loose._driven_at(_on("snow"))
		seconds += int(driven > 0.05)
		much += driven
	return [seconds / 2000.0, much / 2000.0]


func test_the_stronger_the_wind_the_more_it_drives_and_a_breeze_nothing() -> void:
	await _start(_on("snow"))
	for level: String in ["calm", "breeze"]:
		_loose.strength = Wind.LEVELS[level]
		assert_eq(_sent(_on("snow")), 0, "no veils in a " + level)
		assert_eq(_driven(_loose.strength), [0.0, 0.0], "nor anything else")
	_loose.strength = Wind.LEVELS.breeze
	_blow(_on("snow"))
	_loose._look_for_a_ridge(Vector3(RIDGE_AT, 1, 20))
	for i in 60:
		_loose._physics_process(0.1)
	assert_eq(_loose.veils.count(), 0)
	var last := [0.0, 0.0]
	for strength: float in [Wind.FAIR, 0.57, Wind.STRONG, 0.85, 1.0]:
		var driven := _driven(strength)
		gut.p("strength %.2f: %.2f of the time, %.3f on average" % [strength, driven[0], driven[1]])
		assert_gt(driven[0], last[0], "more often at %.2f" % strength)
		assert_gt(driven[1], last[1], "and more at %.2f" % strength)
		last = driven


func test_nothing_blows_on_other_grounds() -> void:
	await _start(_on("snow"))
	for ground: String in ["grassland", "rock", "earth"]:
		assert_eq(_sent(_on(ground)), 0, ground)

## A road over the snow and the sand (#382), from north to south at x 121, as tools/worldgen/paint.py paints one: it is half
## of what the maps say up to 3.3 m beside it, and the red of the colour says where its edge is.
func test_nothing_lies_loose_on_a_road_but_right_beside_it() -> void:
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
	await _start(_on("snow"))
	for ground: String in ["snow", "desert"]:
		for side: float in [-1.0, 1.0]:
			assert_eq(_loose.loose_at(_on(ground, ROAD_X + side * (half - 0.4))), {}, "nothing on the stones over " + ground)
			assert_eq(_loose.loose_at(_on(ground, ROAD_X + side * (half + 0.4))), _loose.loose_at(_on(ground, 60.0)), "right beside them as anywhere: " + ground)
	region.control_map = control
	region.color_map = colour
	_terrain.data.update_maps()



func test_a_wet_beach_lies_still() -> void:
	await _start(_on("beach"), -0.3)
	assert_eq(_sent(_on("beach")), 0)


func test_it_is_calm_most_of_the_time() -> void:
	await _start(_on("snow"))
	assert_between(_driven(Wind.STRONG)[0], 0.05, 0.4, "also in a strong wind")


func test_the_wind_is_that_of_the_grass() -> void:
	await _start(_on("snow"))
	_loose.wind_time = 100.0
	var here := Vector2(40, 60)
	var gust := _loose.gust_at(here)
	_loose.wind_time += 7.0
	assert_almost_eq(_loose.gust_at(here + Wind.WAY * Wind.SPEED * 7.0), gust, 0.01, "a gust goes on with the wind")
	# The grass reckons its gusts in a compute shader, which cannot include the other: the numbers are in both.
	var grass := FileAccess.get_file_as_string("res://scenes/world/grass_tufts.glsl")
	var ground := FileAccess.get_file_as_string("res://scenes/world/ground_loose.gdshaderinc")
	for part: String in ["turned_by(blown, 0.5) * vec2(1.0, 0.6) / 130.0", "turned_by(blown, 1.1) / 47.0", "smoothstep(-0.6, 2.0, gust", "0.45 *"]:
		assert_true(grass.contains(part), "the grass: " + part)
		assert_true(ground.contains(part), "the ground: " + part)
	assert_eq(LooseGround.DRIVES_ALL, 0.35)
	assert_true(ground.contains("smoothstep(drift_from, drift_from + 0.35, gust)"))
	var wind := Wind.new()
	add_child_autofree(wind)
	wind.set_process(false)
	wind.blown = 321.0
	wind.strength = 0.6
	_loose.wind = wind
	_loose._process(0.1)
	assert_eq([_loose.wind_time, _loose.veils.time, _loose.strength], [321.0, 321.0, 0.6])


func test_a_veil_ends_before_a_wall_and_none_sets_out_under_a_roof() -> void:
	var middle := _on("desert")
	await _start(middle)
	_blow(middle - WAY * 10.0)
	assert_gt(_ends_at(_loose.path_at(middle), middle), 6.0, "with nothing in its way it goes on")
	# Across the way of the wind, some metres past the middle of the path.
	_wall(middle + WAY * 3.0 + Vector3.UP, Vector3(0.5, 4, 30))
	await wait_physics_frames(2)
	for i in 10:
		var path := _loose.path_at(middle)
		assert_between(_ends_at(path, middle), 1.0, 3.6, "it does not come through")
		assert_gt(path.length - path.lives * Wind.SPEED, LooseGround.LONG.x - 0.01, "and is as long as ever")
	_wall(middle + Vector3.UP * 5.0, Vector3(80, 0.5, 80))
	await wait_physics_frames(2)
	assert_eq(_sent(middle), 0, "under a roof")
	_loose._physics_process(LooseGround.LOOKS)
	assert_eq(_loose._opens, 0.0, "nor are there streaks round who is under it")


## Metres past [param middle] on the way of the wind where a veil's path ends.
func _ends_at(path: Dictionary, middle: Vector3) -> float:
	return (path.from + WAY * path.length - middle).dot(WAY)


func test_a_veil_follows_the_ground() -> void:
	await _start(_on("snow"))
	var before := Vector3(RIDGE_AT - 16.0, 0, 20)
	_blow(before - WAY * 10.0)
	var path := _loose.path_at(before)
	for i in BlownVeils.HEIGHTS:
		var at: Vector3 = path.from + WAY * path.length * i / (BlownVeils.HEIGHTS - 1)
		assert_almost_eq(path.from.y + path.heights[i], GroundHeight.at(_terrain, at), 0.01)
	assert_gt(path.heights[-1], 1.0, "it goes up the ridge")


func test_a_ridge_smokes() -> void:
	await _start(_on("snow", 170.0))
	for i in 400:
		_loose._look_for_a_ridge(_body.global_position)
	assert_gt(_loose.ridges(), 0)
	for ridge in _loose._ridges:
		assert_almost_eq(ridge.place.x, RIDGE_AT, 7.0)
		assert_lt(ridge.place.z, 3 * WIDE, "of snow or sand")
	_blow(_loose._ridges[0].place)
	_loose.veils.clear()
	_loose._blow_off_ridges(_body.global_position)
	assert_gt(_loose.veils.count(), 0)
	_wall(Vector3(RIDGE_AT + 14.0, 0, 128), Vector3(0.5, 60, 256))
	await wait_physics_frames(2)
	_loose.veils.clear()
	for ridge in _loose._ridges:
		ridge.next = 0.0
	_loose._blow_off_ridges(_body.global_position)
	assert_eq(_loose.veils.count(), 0, "not through a wall")
	_body.position.x += 5000.0
	_loose._blow_off_ridges(_body.global_position)
	assert_eq(_loose.ridges(), 0, "those far away are forgotten")


func test_it_blows_less_in_a_hollow() -> void:
	await _start(_on("snow"))
	var on_top := _loose.open_at(Vector3(RIDGE_AT, RIDGE_HIGH, 20))
	assert_eq(on_top, 1.0)
	assert_lt(_loose.open_at(Vector3(90, -5, 20)), 0.7)


func test_the_settings_turn_it_off() -> void:
	assert_eq(LooseGround.QUALITY.keys(), SettingsCatalog.choice_values(SettingsCatalog.find("drift")))
	var settings: Node = get_node("/root/GameSettings")
	await _start(_on("snow"))
	assert_true(_loose.glints)
	assert_eq(_loose.quality, "medium")
	for change: Array in [["drift", "off", "medium"], ["reduce_motion", true, false]]:
		assert_gt(_sent(_on("snow")), 0)
		_loose._look_for_a_ridge(_body.global_position)
		settings.set_value(change[0], change[1])
		assert_eq(_loose.veils.count(), 0, "%s: those in the air are gone" % change[0])
		assert_eq(_loose.ridges(), 0)
		_body.global_position = _on("snow") + Vector3.UP
		for i in 60:
			_loose._physics_process(0.1)
		assert_eq(_loose.veils.count(), 0, "%s: and none sets out" % change[0])
		settings.set_value(change[0], change[2])
	_blow(_on("snow"))
	for i in 60:
		_loose._physics_process(0.1)
	assert_gt(_loose.veils.count(), 0, "on again")
	settings.set_values(SettingsCatalog.PRESETS.low)
	assert_false(_loose.glints, "low has neither")
	assert_eq(_loose.quality, "off")


func test_a_ground_says_what_lies_loose_on_it() -> void:
	var assets: Terrain3DAssets = load(GroundMix.TEXTURES)
	var mix := {
		"painted": {"ash": {"family": "ash", "loose": "flakes"}, "slab": {"family": "slab"}},
		"loose": {"flakes": {"glints": 0.3, "blows": 0.6}},
		"families": {"ash": {"layers": [{"texture": "snow_soft"}]}, "slab": {"layers": [{"texture": "snow_soft"}]}},
	}
	assert_eq(GroundMix.problems(mix, assets), PackedStringArray())
	assert_eq(GroundMix.loose(mix), [{"glints": 0.3, "blows": 0.6, "colour": [1.0, 1.0, 1.0]}, {}] as Array[Dictionary])
	var given := GroundMix.parameters(mix, assets)
	assert_almost_eq(given.painted_loose[0].x, 0.3, 0.001)
	assert_almost_eq(given.painted_loose[0].y, 0.6, 0.001)
	assert_eq(given.painted_loose[1], Vector4.ZERO)
	assert_eq([given.layer_land[0].w, given.layer_land[1].w], [1.0, 0.0], "the shader draws it on that family alone")
	mix.painted.slab.loose = "dust"
	mix.loose.flakes.shines = 1
	assert_eq(GroundMix.problems(mix, assets).size(), 2)
	# Of the game's own.
	var names := GroundMix.grounds()
	var loose := GroundMix.loose()
	for i in names.size():
		assert_eq(not loose[i].is_empty(), names[i] in ["snow", "desert", "desert_pan", "beach"], names[i])
	assert_gt(loose[names.find("snow")].glints, loose[names.find("desert")].glints, "less on sand")
	assert_eq(loose[names.find("desert_pan")].glints, 0.0)


## The ground's shader with the glints and the streaks in it, where there is a display.
func test_the_ground_is_drawn_with_it() -> void:
	if RenderingServer.get_rendering_device() == null:
		pending("needs a renderer: xvfb-run")
		return
	await _start(_on("snow"))
	var view := SubViewport.new()
	view.size = Vector2i(480, 270)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child_autofree(view)
	var camera := Camera3D.new()
	view.add_child(camera)
	camera.look_at_from_position(_on("snow") + Vector3(0, 1.6, 0), _on("snow") + Vector3(3, 0, 0))
	camera.make_current()
	_terrain.set_camera(camera)
	_sun.look_at_from_position(Vector3.ZERO, Vector3(-1, -1.2, 0.3))
	_blow(_on("snow"), false)
	var glinting := func() -> int:
		var images: Array[Image] = []
		for with: bool in [false, true]:
			_loose.glints = with
			_loose._process(0.0)
			for i in 4:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			images.append(view.get_texture().get_image())
		var count := 0
		for y in range(60, 270):
			for x in 480:
				count += int(images[1].get_pixel(x, y).get_luminance() > images[0].get_pixel(x, y).get_luminance() + 0.08)
		return count
	var found: int = await glinting.call()
	assert_between(found, 5, 1500, "some, but few")
	# In the shade of a large board over it.
	_sun.shadow_enabled = true
	_sun.shadow_opacity = 0.75
	var board := MeshInstance3D.new()
	board.mesh = BoxMesh.new()
	board.mesh.size = Vector3(60, 0.2, 60)
	board.position = _on("snow") + Vector3.UP * 8.0
	add_child_autofree(board)
	var in_shade: int = await glinting.call()
	gut.p("%d pixels glint, and %d in the shade" % [found, in_shade])
	assert_lt(in_shade, maxi(found / 10, 2), "none in the shade")
