extends GutTest
## WaterLevel (#295) against known water: a lake, a river that falls, the sea with its
## waves, and places without water. Of the built continent's water it is tested in
## tests/assets/test_world_walk.gd.

const SEA := "res://scenes/world/sea_material.tres"


## Ground that rises to the east, 1 in 10, and has sea level at x = 0.
class Slope:
	extends WaterLevel

	func ground_at(place: Vector3) -> float:
		return place.x * 0.1 if place.x > -1000.0 else -INF


var _water: WaterLevel


func before_each() -> void:
	_water = autofree(Slope.new())


## A square of two triangles, with a height and a current at its west and its east side.
func _add(at: Vector3, size: Vector2, west: float, east: float, flow_west := Vector2.ZERO, flow_east := Vector2.ZERO) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, west, 0), Vector3(size.x, east, 0), Vector3(size.x, east, size.y), Vector3(0, west, size.y)])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([flow_west, flow_east, flow_east, flow_west])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	_water.add_mesh(at, AABB(Vector3(0, minf(west, east), 0), Vector3(size.x, absf(east - west), size.y)), arrays)


func test_a_lake() -> void:
	_add(Vector3(50, 0, 20), Vector2(100, 40), 8.0, 8.0)
	var here := _water.at(Vector3(60, 500, 30))
	assert_eq(here.kind, WaterLevel.LAKE)
	assert_almost_eq(here.surface, 8.0, 0.001, "however high one asks from")
	assert_eq(here.level, here.surface, "a lake has no waves")
	assert_almost_eq(here.depth(), 2.0, 0.001)
	assert_eq(here.current, Vector3.ZERO)
	assert_eq([here.normal, here.to_sea, here.width, here.waves], [Vector3.UP, INF, 0.0, 0.0])
	# Where two triangles meet, and on the very edge.
	for at: Vector3 in [Vector3(75, 0, 30), Vector3(52, 0, 20.8), Vector3(50, 0, 20), Vector3(60, 0, 20)]:
		assert_not_null(_water.at(at), str(at))
	assert_null(_water.at(Vector3(90, 0, 30)), "the mesh goes on under the bank, the water does not")
	assert_null(_water.at(Vector3(40, 0, 30)), "beside the mesh")
	assert_null(_water.at(Vector3(60, 0, 70)))


## A small one (#443) says how black its water is, or how clear, where a river has how wide it is, as water.gdshader takes it.
func test_a_small_lake_says_how_its_water_looks() -> void:
	for look: Array in [[0.0, 0.0, 0.0], [-0.6, 0.6, 0.0], [-1.0, 1.0, 0.0], [-2.4, 0.0, 0.4], [-3.0, 0.0, 1.0]]:
		_water = autofree(Slope.new())
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, 8, 0), Vector3(20, 8, 0), Vector3(20, 8, 20), Vector3(0, 8, 20)])
		arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
		arrays[Mesh.ARRAY_CUSTOM0] = PackedFloat32Array([9000, look[0], 0, 9000, look[0], 0, 9000, look[0], 0, 9000, look[0], 0])
		arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
		_water.add_mesh(Vector3(50, 0, 20), AABB(Vector3(0, 8, 0), Vector3(20, 0.1, 20)), arrays)
		var here := _water.at(Vector3(60, 0, 30))
		assert_eq([here.kind, here.width], [WaterLevel.LAKE, 0.0], "it is a lake, whatever it says: %s" % look[0])
		assert_almost_eq(here.dark, float(look[1]), 0.001)
		assert_almost_eq(here.clear, float(look[2]), 0.001)


func test_a_river_falls_and_runs() -> void:
	# As wide and as deep as its mesh says at that place.
	_add(Vector3(20, 1, 0), Vector2(40, 6), 5.0, 9.0, Vector2(-1.0, 0.5), Vector2(-3.0, 0.5))
	var here := _water.at(Vector3(30, 0, 3))
	assert_eq(here.kind, WaterLevel.RIVER)
	assert_almost_eq(here.surface, 7.0, 0.001, "a quarter of the way, on a mesh at 1 m")
	assert_almost_eq(here.depth(), 4.0, 0.001)
	assert_almost_eq(here.current, Vector3(-1.5, 0, 0.5), Vector3.ONE * 0.001)


func test_how_a_river_lies_how_wide_it_is_and_how_far_from_the_sea() -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, 5, 0), Vector3(40, 9, 0), Vector3(40, 9, 6), Vector3(0, 5, 6)])
	var steep := Vector3(-0.1, 1, 0).normalized()
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, steep, steep, Vector3.UP])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.LEFT, Vector2.LEFT, Vector2.LEFT, Vector2.LEFT])
	arrays[Mesh.ARRAY_CUSTOM0] = PackedFloat32Array([10.0, 30.0, 2.0, 50.0, 6.0, 1.0, 50.0, 6.0, 1.0, 10.0, 30.0, 2.0])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	_water.add_mesh(Vector3(0, 0, 0), AABB(Vector3(0, 5, 0), Vector3(40, 4, 6)), arrays)
	var here := _water.at(Vector3(20, 0, 2))
	assert_almost_eq(here.to_sea, 30.0, 0.001)
	assert_almost_eq(here.width, 18.0, 0.001, "it gets wider on its way")
	assert_almost_eq(here.normal, Vector3(-0.05, 1, 0).normalized(), Vector3.ONE * 0.001)


## Where a brook comes to a river (#291), the mesh of either goes on under that of the other.
func test_the_highest_of_two_rivers_counts() -> void:
	_add(Vector3(20, 0, 0), Vector2(40, 6), 5.0, 5.0, Vector2(-1, 0), Vector2(-1, 0))
	_add(Vector3(20, 0, 0), Vector2(40, 6), 4.0, 8.0, Vector2(0, 2), Vector2(0, 2))
	var here := _water.at(Vector3(22, 0, 3))
	assert_almost_eq(here.surface, 5.0, 0.001)
	assert_almost_eq(here.current, Vector3(-1, 0, 0), Vector3.ONE * 0.001)
	here = _water.at(Vector3(50, 0, 3))
	assert_almost_eq(here.surface, 7.0, 0.001)
	assert_almost_eq(here.current, Vector3(0, 0, 2), Vector3.ONE * 0.001)


func test_water_is_found_all_over_a_mesh_and_far_from_the_middle() -> void:
	# From one square of WaterLevel.SQUARE metres into the next ones, on both sides of 0.
	_add(Vector3(-300, 0, -900), Vector2(900, 1000), 80.0, 80.0)
	for at: Vector3 in [Vector3(-299, 0, -899), Vector3(599, 0, 99), Vector3(-1, 0, -1), Vector3(520, 0, -520)]:
		assert_not_null(_water.at(at), str(at))
		assert_true(_water.may_be_in(Rect2(at.x, at.z, 1, 1), 0.0), str(at))
	assert_null(_water.at(Vector3(-301, 0, 0)))
	assert_false(_water.may_be_in(Rect2(610, 0, 5, 5), 0.0))


func test_the_sea_goes_up_and_down() -> void:
	assert_null(_water.at(Vector3(-100, 0, 0)), "a world without a sea")
	_water.sea_level = 0.0
	var flat := _water.at(Vector3(-100, 0, 0))
	assert_eq([flat.kind, flat.surface, flat.current], [WaterLevel.SEA, 0.0, Vector3.ZERO])
	assert_almost_eq(flat.depth(), 10.0, 0.001)
	assert_eq(flat.to_sea, 0.0)
	assert_null(_water.at(Vector3(20, -5, 0)), "dry land, also under it")

	var material: ShaderMaterial = load(SEA).duplicate()
	_water.sea_material = material
	var river := ShaderMaterial.new()
	river.shader = load("res://scenes/world/water.gdshader")
	_water.river_materials = [river]
	var highest := 0.0
	var lowest := 0.0
	var at_shore := 0.0
	var fastest := 0.0
	var last := NAN
	for i in 1200:
		_water._physics_process(0.05)
		var here := _water.at(Vector3(-100, 0, 40))
		assert_eq(here.level, 0.0)
		highest = maxf(highest, here.surface)
		lowest = minf(lowest, here.surface)
		if is_finite(last):
			fastest = maxf(fastest, absf(here.surface - last) / 0.05)
		last = here.surface
		at_shore = maxf(at_shore, absf(_water.at(Vector3(-5, 0, 40)).surface))
	assert_between(highest, 0.08, 0.2, "metres")
	assert_between(lowest, -0.2, -0.08)
	assert_lt(at_shore, highest * 0.7, "calmer in the shallows")
	assert_lt(fastest, 0.4, "m/s: it does not jump")
	assert_almost_eq(_water.time, 60.0, 0.001)
	_water._process(0.05)
	assert_between(_water.time, 59.949, 60.001, "a frame shows it between the last two steps")
	assert_almost_eq(float(material.get_shader_parameter("swell_time")), _water.time, 0.001, "the shader has the same time")
	assert_eq(river.get_shader_parameter("swell_time"), material.get_shader_parameter("swell_time"), "and the mouths of the rivers")
	assert_eq(_water.at(Vector3(-2000, 0, 0)).depth(), INF, "no bottom out there")


func test_the_higher_water_counts_where_a_river_meets_the_sea() -> void:
	_water.sea_level = 0.0
	_add(Vector3(-20, 0, 0), Vector2(30, 10), -1.0, 2.0, Vector2(-1, 0), Vector2(-1, 0))
	assert_eq(_water.at(Vector3(-15, 0, 5)).kind, WaterLevel.SEA, "the river is under it there")
	assert_eq(_water.at(Vector3(-5, 0, 5)).kind, WaterLevel.RIVER)
	assert_almost_eq(_water.at(Vector3(-10.01, 0, 5)).surface, _water.at(Vector3(-9.99, 0, 5)).surface, 0.01, "no step")
