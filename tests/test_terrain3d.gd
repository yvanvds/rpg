extends GutTest
## The Terrain3D addon (addons/terrain_3d/, #264) works in the game's project
## without a display: a small terrain takes heights from a script and gives them
## back. The spacing and the region size are the ones chosen for the continent
## (docs/design/world-building.md, "The ground in the game").

const SPACING := 2.0
const REGION_SIZE := 256
## The square of ground the test shapes, in metres from the region's corner.
const SIDE := 40.0

var _terrain: Terrain3D


func before_all() -> void:
	_terrain = Terrain3D.new()
	_terrain.vertex_spacing = SPACING
	# Else it warns that its textures are not saved in a file.
	_terrain.free_editor_textures = false
	add_child(_terrain)
	# There is no camera to follow, and without either a frame is an error.
	_terrain.set_clipmap_target(_terrain)
	_terrain.change_region_size(REGION_SIZE)
	_terrain.data.add_region_blank(Vector2i.ZERO)
	for x in range(0, int(SIDE) + 1, int(SPACING)):
		for z in range(0, int(SIDE) + 1, int(SPACING)):
			_terrain.data.set_height(Vector3(x, 0, z), _slope(x, z))
	_terrain.data.update_maps(Terrain3DRegion.TYPE_HEIGHT)


func after_all() -> void:
	_terrain.free()


## A slope, so that the height between the vertices is known too.
func _slope(x: float, z: float) -> float:
	return 10.0 + 0.25 * x - 0.5 * z


func _assert_height(x: float, z: float) -> void:
	assert_almost_eq(_terrain.data.get_surface_height(Vector3(x, 0, z)), _slope(x, z), 0.001, "at (%s, %s)" % [x, z])


func test_heights_come_back_at_the_vertices() -> void:
	for at: Vector2 in [Vector2(0, 0), Vector2(2, 0), Vector2(0, 2), Vector2(18, 26), Vector2(38, 38)]:
		_assert_height(at.x, at.y)


func test_heights_come_back_between_the_vertices() -> void:
	for at: Vector2 in [Vector2(1, 1), Vector2(0.5, 1.5), Vector2(17.3, 26.9), Vector2(37.9, 0.1)]:
		_assert_height(at.x, at.y)


func test_there_is_no_height_outside_the_regions() -> void:
	assert_eq(_terrain.data.get_region_count(), 1)
	assert_true(is_nan(_terrain.data.get_surface_height(Vector3(-10, 0, 10))), "west of the only region")
