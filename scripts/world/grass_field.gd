class_name GrassField
extends Node3D
## Grass on the ground of the open world, round the camera (#283, #330; docs/design/world-building.md,
## "The grass"): the sward of the grassland, and the tufts of other grounds. Where it stands and how high it is says [GrassMap], which this node keeps round
## the camera. Which tufts the camera sees is worked out on the GPU, each frame, by
## scenes/world/grass_tufts.glsl, straight into the MultiMeshes that scenes/world/grass.gdshader
## draws. So a tuft that isn't seen costs nearly nothing, and nothing of it is on the CPU.
##
## [method begin] once the terrain is in the tree. GraphicsApplier sets [member quality]. Without a
## display (--headless) there is only the map.

## The group of these nodes, for GraphicsApplier.
const GROUP := &"grass"
const SHADER := preload("res://scenes/world/grass.gdshader")
const COMPUTE := preload("res://scenes/world/grass_tufts.glsl")
## Metres from cell to cell of the finest grid; each of the next is twice as coarse.
const PITCH := 0.07
const LEVELS := 4
## The grid of the stems with flowers and seed heads, and its number in grass_tufts.glsl.
const STEMS_PITCH := 0.4
const STEMS := 4
## The player's graphics setting "lod" -> how far away, in metres, the last tufts of every grid
## stand (one cell in 64 is in the last), and how much wider the blades are, to cover as much with
## fewer. Not farther than the map reaches.
const QUALITY := {
	"low": {"ends": Vector4(4.0, 15.0, 36.0, 68.0), "wider": 1.25},
	"medium": {"ends": Vector4(9.0, 22.0, 50.0, 95.0), "wider": 1.0},
	"high": {"ends": Vector4(13.0, 30.0, 68.0, 125.0), "wider": 1.0},
	"ultra": {"ends": Vector4(15.0, 36.0, 80.0, 145.0), "wider": 0.95},
}
## Metres: the lowest and highest short grass, which is from the ankle to halfway up the calf, and
## the same for tall grass, which comes to the knee.
const HEIGHTS := Vector4(0.1, 0.27, 0.38, 0.54)
const BLADE := 0.0052
## How wide a tuft is at the ground.
const TUFT := 0.09
## How much of the grass's colour the ground has between the blades.
const BETWEEN := 0.6
const STRAW := Color(0.66, 0.58, 0.34)
## Metres round a pair of feet that bends.
const FEET := 0.55
## How far the gusts of a fair wind bend the grass.
const GUSTS := 0.62
## Metres round the mouth of a cave without undergrowth.
const BEFORE_CAVE := 9.0
## Milliseconds a frame for the map, while the camera moves.
const BUDGET := 1.5
## For how many tufts of each list there is room, as a share of the cells that are gone through: four
## times what a camera in the highest grass has seen. What is over is left out.
const ROOM: Array[float] = [0.09, 0.11, 0.15, 0.02]
## How large the Field in grass_tufts.glsl is: 19 times four numbers.
const FIELD_BYTES := 19 * 16
## Metres from the edge of a town at which its map of the grass is the one that counts. Farther off than the last tuft.
const TOWN_NEAR := 260.0

var map: GrassMap
## A key of [constant QUALITY].
var quality := "medium":
	set(value):
		quality = value
		_set_quality()
## Whose feet push the grass aside, if anyone's.
var walker: Node3D
## The wind in it; without one a fair wind blows.
var wind: Wind
## What lies loose on the beaches (#337): it goes by the same map and is there when this is.
var strewn: StrewnField
## The undergrowth of the woods (#409), when there is a roof of trees ([method PlantField.cover]).
var plants: PlantField
## The plants in and by slow water (#418), from [method grow_by_water] on.
var water_plants: WaterPlantField
## The flowers of the open land (#416), from [method bloom] on.
var meadows: MeadowField
## What grows on the fields round the towns, for a world with [method sow].
var crops: CropField

var _terrain: Terrain3D
var _camera: Camera3D
var _seed := 1
var _material := ShaderMaterial.new()
var _land: ImageTexture
var _growth: ImageTexture
var _grounds: ImageTexture
var _lies: ImageTexture
var _gathers: ImageTexture
var _waters: ImageTexture
## The town whose map of the grass counts, if any, and that as a texture; and one that says that all may grow.
var _town: TownGrass
var _town_grass: ImageTexture
var _look := {}
var _tufts := PackedByteArray()
var _small := PackedByteArray()
var _finer := 1.0
## As [member Wind.blown], and how far the wind bends the grass, as a share of what a fair one does.
var _blown := 0.0
var _bends := 1.0
## As [constant Wind.BLOWS_ON].
var _blows_on := 0.0
## The tufts near by, farther away and far away, and the stems, and for how many of each there is room.
var _lists: GpuLists
var _room := PackedInt32Array([0, 0, 0, 0])


func _init() -> void:
	name = "Grass"
	add_to_group(GROUP)
	# After whatever moves the camera.
	process_priority = 1000
	visibility_changed.connect(_set_quality)
	_material.shader = SHADER
	_material.set_shader_parameter("straw", STRAW)
	_material.set_shader_parameter("wind_way", Wind.WAY)
	var meshes: Array[ArrayMesh] = []
	for detail in 3:
		meshes.append(GrassMeshes.tuft(detail))
	meshes.append(GrassMeshes.stems())
	for mesh in meshes:
		mesh.surface_set_material(0, _material)
	_lists = GpuLists.new(meshes)
	strewn = StrewnField.new()
	add_child(strewn)
	plants = PlantField.new()
	add_child(plants)
	water_plants = WaterPlantField.new()
	add_child(water_plants)
	meadows = MeadowField.new()
	add_child(meadows)
	crops = CropField.new()
	add_child(crops)


func _exit_tree() -> void:
	_colour_ground(GroundMix.AFAR, 0.0)
	_lists.free_all()


func _enter_tree() -> void:
	_set_quality.call_deferred()


## Grows the grass on [param terrain], which is in the tree and has the grounds of [GroundMix] on
## it, round [param camera].
func begin(terrain: Terrain3D, water: WaterLevel, camera: Camera3D, random_seed := 1, mix := GroundMix.read()) -> void:
	_terrain = terrain
	_camera = camera
	_seed = random_seed
	map = GrassMap.new(terrain, water, random_seed, mix)
	_look = GroundMix.look_of_grass(mix)
	_tufts = GroundMix.tufts(mix).to_byte_array()
	_small = Meadows.small_elsewhere().to_byte_array()
	_land = ImageTexture.create_from_image(_land_image())
	_growth = ImageTexture.create_from_image(_bytes_image(map.growth))
	_grounds = ImageTexture.create_from_image(_bytes_image(map.grounds))
	_lies = ImageTexture.create_from_image(_lies_image())
	_gathers = ImageTexture.create_from_image(_bytes_image(map.gathers))
	_waters = ImageTexture.create_from_image(_bytes_image(map.waters))
	_set_quality()


## Has undergrowth in the woods of [param trees], but not in the settlements of [param layout] nor before the mouths of [param caves].
func grow_under(trees: TreeField, layout := {}, caves: Array = []) -> void:
	map.parts = trees.parts
	keep_free(layout, caves)
	map.fallen = trees.fallen
	plants.cover(trees.canopy, trees.canopy_lies, trees.parts)
	_set_quality()


## Has reeds, lilies and what else there is in and by the slow waters, by those [param shores], but not in the settlements of [param layout]. Before the
## first [method snap].
func grow_by_water(shores: Shores, layout := {}, caves: Array = []) -> void:
	keep_free(layout, caves)
	map.shores = shores
	_set_quality()


## Has the flowers of [param open_land], with fewer of them under the roof of [param trees], if there are any; but not in the settlements of [param layout] nor
## before the mouths of [param caves]. After [method grow_under].
func bloom(open_land: Meadows, trees: TreeField = null, layout := {}, caves: Array = []) -> void:
	map.meadows = open_land
	keep_free(layout, caves)
	_small = open_land.small(meadows.data).to_byte_array()
	if trees != null:
		meadows.lay_out(open_land, trees.canopy, trees.canopy_lies)
	else:
		meadows.lay_out(open_land)
	_set_quality()


## Has what is sown on the fields of [param farmland].
func sow(farmland: Farmland) -> void:
	crops.sow(farmland)
	_set_quality()


## Has none of the plants in the settlements of [param layout], but for those round its water, nor before the mouths of [param caves].
## A place that is itself a glade of its forest, as Thimble Dell is, has what grows in that glade, and so has one that is itself a meadow, as Poppy Ring.
## One whose middle lies on a common of its own (#442) has what grows there, so that nobody sees how far its houses may stand.
func keep_free(layout: Dictionary, caves: Array) -> void:
	map.kept_free.clear()
	map.kept_free_round.clear()
	map.kept_open.clear()
	var forests := ForestParts.read() if map.parts != null else {}
	for place: Dictionary in layout.get("settlements", []):
		if map.parts != null and place.has("at") and not place.get("underground", false) and map.parts.is_made(place.at[0], place.at[1], forests):
			continue
		if place.has("outline"):
			map.kept_free.append(PackedVector2Array(place.outline.map(func(at: Array) -> Vector2: return Vector2(at[0], at[1]))))
		elif not place.get("underground", false) and (map.parts == null or map.parts.glade_at(Vector3(place.at[0], 0.0, place.at[1])).is_empty()) \
				and not (place.get("kind", "") == "grove" and map.meadows != null and map.meadows.is_by_hand(map.meadows.number_at(place.at[0], place.at[1]), meadows.data)):
			map.kept_free_round.append(Vector3(place.at[0], place.at[1], place.radius))
		if place.has("water"):
			map.kept_open.append(Vector3(place.water[0], place.water[1], place.water[2]))
	for cave: Dictionary in caves:
		map.kept_free_round.append(Vector3(cave.mouth[0], cave.mouth[1], BEFORE_CAVE))


## The camera round which the grass stands, and that sees it.
func set_camera(camera: Camera3D) -> void:
	_camera = camera


## Has all the grass there at once, round where the camera is now: after a jump.
func snap() -> void:
	map.move_to(_camera.global_position)
	if map.work():
		_show_map()
	water_plants.snap(_camera.global_position)


## Goes by the map of the town that is near [param at]. Returns whether the shader needs another texture for that, which is only so when the towns are new: it is as large as that of the largest town.
func _go_by_town(at: Vector3) -> bool:
	var nearest: TownGrass = null
	var side := 1
	for one in map.towns.grass if map.towns != null else []:
		side = maxi(side, one.image.get_width())
		if Rect2(one.from, Vector2.ONE * one.size).grow(TOWN_NEAR).has_point(Vector2(at.x, at.z)):
			nearest = one
	var is_new := _town_grass == null or _town_grass.get_width() != side
	if nearest == _town and not is_new:
		return false
	_town = nearest
	var all := _map_of(_town, side)
	if is_new:
		_town_grass = ImageTexture.create_from_image(all)
	else:
		_town_grass.update(all)
	return is_new


## How high the grass may be in [param town], in a map of so many places on a side; without one all may grow.
static func _map_of(town: TownGrass, side: int) -> Image:
	var all := Image.create_empty(side, side, false, Image.FORMAT_R8)
	all.fill(Color.WHITE)
	if town != null:
		all.blit_rect(town.image, Rect2i(Vector2i.ZERO, town.image.get_size()), Vector2i.ZERO)
	return all


func _process(delta: float) -> void:
	if map == null or not is_visible_in_tree() or not is_instance_valid(_camera):
		return
	if is_instance_valid(wind):
		_blown = wind.blown
		_bends = Wind.on(Wind.BENDS, wind.strength)
		_blows_on = Wind.on(Wind.BLOWS_ON, wind.strength)
	else:
		_blown += delta
	_material.set_shader_parameter("wind_time", _blown)
	var moved := map.move_to(_camera.global_position)
	if map.work(BUDGET) or moved:
		_show_map()
	if _go_by_town(_camera.global_position):
		_set_quality()
	if not _lists.is_empty() and _camera.is_inside_tree():
		var numbers := _numbers()
		_lists.fill(numbers, _grids(), _seed)
		strewn.fill(numbers, _camera.global_position, _seed)
		plants.fill(numbers, _camera.global_position, _feet(), _seed)
		water_plants.fill(numbers, _camera.global_position, _feet(), _seed)
		meadows.fill(numbers, _camera.global_position, _feet(), _seed)
		crops.fill(numbers, _camera.global_position, _feet(), _seed, Vector3(Wind.SPEED * _blown, GUSTS * _bends, _blows_on))


## How many tufts and stems were drawn in the last frame, as [tufts near by, farther away, far away,
## stems]. It waits for the GPU: for tools and tests.
func count() -> PackedInt32Array:
	return _lists.count()


## Where the tufts of the last frame stand (x, y, z) and how high they are: for tests.
func drawn() -> PackedVector4Array:
	var found := PackedVector4Array()
	for numbers in _lists.drawn():
		for at in range(0, numbers.size(), GpuLists.NUMBERS):
			found.append(Vector4(numbers[at], numbers[at + 1], numbers[at + 2], numbers[at + 3]))
	return found


## Draws the grass as for a screen with [param times] fewer pixels in a row than there are, for
## tools/ground_flicker.gd.
func set_finer(times: float) -> void:
	_finer = times


func _set_quality() -> void:
	if map == null or not is_inside_tree():
		return
	_lists.free_all()
	strewn.stop()
	plants.stop()
	water_plants.stop()
	meadows.stop()
	crops.stop()
	if not is_visible_in_tree():
		_colour_ground(GroundMix.AFAR, 0.0)
		return
	var ends: Vector4 = QUALITY[quality].ends
	# The ground has the grass's colour before the grass is thin.
	_colour_ground(Vector2(0.3 * ends.y, 1.05 * ends.z), BETWEEN)
	if RenderingServer.get_rendering_device() != null:
		_make_lists()


## From where to where the ground takes on the colour of the grass, and how much of it at once.
func _colour_ground(afar: Vector2, between: float) -> void:
	if is_instance_valid(_terrain):
		_terrain.material.set_shader_param("afar_with_grass", Vector3(afar.x, afar.y, between))


func _make_lists() -> void:
	var cells := 0.0
	for grid: PackedFloat32Array in _grids():
		cells += grid[2] * grid[2]
	for i in _room.size():
		_room[i] = int(ROOM[i] * cells)
	var maps := {1: _land.get_rid(), 2: _growth.get_rid(), 4: _grounds.get_rid(), 6: _lies.get_rid(),
			3: (_terrain.material.get(&"_shader_parameters").variation as Texture2D).get_rid()} as Dictionary[int, RID]
	maps[7] = _gathers.get_rid()
	if _town_grass == null:
		_go_by_town(_camera.global_position if is_instance_valid(_camera) and _camera.is_inside_tree() else Vector3.INF)
	maps[10] = _town_grass.get_rid()
	_lists.make(_room, get_world_3d().scenario, [], maps, _tufts + _small, FIELD_BYTES, COMPUTE.get_spirv(&"grass"))
	strewn.start(_terrain, map.sea_level, quality, maps, FIELD_BYTES, COMPUTE.get_spirv(&"strewn"))
	plants.start(_terrain, quality, maps, FIELD_BYTES, COMPUTE.get_spirv(&"plants"))
	water_plants.start(_terrain, map, _waters, quality, maps, FIELD_BYTES, COMPUTE.get_spirv(&"water"))
	meadows.start(_terrain, quality, maps, FIELD_BYTES, COMPUTE.get_spirv(&"meadow"))
	crops.start(_terrain, quality, maps[3], FIELD_BYTES)


## The grids to go through: for each [the first cell's x and z, cells on a side, pitch, level].
func _grids() -> Array[PackedFloat32Array]:
	var ends: Vector4 = QUALITY[quality].ends
	var eye := _camera.global_position if is_instance_valid(_camera) and _camera.is_inside_tree() else Vector3.ZERO
	var grids: Array[PackedFloat32Array] = []
	for level in LEVELS + 1:
		var pitch := STEMS_PITCH if level == STEMS else PITCH * (1 << level)
		var reach := ends.z if level == STEMS else ends[level]
		if reach <= 0.0:
			continue
		grids.append(GpuLists.grid(eye, pitch, reach, level))
	return grids


func _feet() -> Vector3:
	return walker.get_global_transform_interpolated().origin if is_instance_valid(walker) else Vector3(0, -10000, 0)


## The numbers of the Field in grass_tufts.glsl.
func _numbers() -> PackedByteArray:
	var numbers := PackedVector4Array()
	# Left, top, right and bottom.
	for plane: Plane in _camera.get_frustum().slice(2, 6):
		numbers.append(Vector4(plane.normal.x, plane.normal.y, plane.normal.z, plane.d))
	var eye := _camera.global_position
	var green: Color = _look.green.srgb_to_linear()
	var dry: Color = _look.dry.srgb_to_linear()
	var feet := _feet()
	var viewport := _camera.get_viewport()
	var rows := viewport.get_visible_rect().size.y * viewport.scaling_3d_scale if not viewport is Window else (viewport as Window).size.y * viewport.scaling_3d_scale
	var pixel := 2.0 * tan(deg_to_rad(_camera.fov) / 2.0) / rows
	numbers.append_array([
		Vector4(eye.x, eye.y, eye.z, _blown),
		QUALITY[quality].ends,
		Vector4(green.r, green.g, green.b, 0),
		Vector4(dry.r, dry.g, dry.b, 0),
		Vector4(_look.cool.x, _look.cool.y, _look.cool.z, _blows_on),
		Vector4(_look.warm.x, _look.warm.y, _look.warm.z, 0),
		_look.get("turf_sizes", Vector4.ZERO),
		_look.get("turf_field", Vector4.ZERO),
		Vector4(feet.x, feet.y, feet.z, FEET),
		Vector4(Wind.WAY.x, Wind.WAY.y, Wind.SPEED, GUSTS * _bends),
		HEIGHTS,
		Vector4(BLADE * QUALITY[quality].wider, TUFT, pixel * _finer, GrassMap.SIZE * map.spacing),
		Vector4(GroundMix.VARY.x, GroundMix.VARY.y, map.spacing, _look.get("turf_from", -9.0)),
	])
	var town := Vector4(_town.from.x, _town.from.y, _town_grass.get_width() * _town.cell, 0.0) if _town != null else Vector4.ZERO
	return numbers.to_byte_array() + _room.to_byte_array() + PackedVector4Array([town]).to_byte_array()


func _show_map() -> void:
	_land.update(_land_image())
	_growth.update(_bytes_image(map.growth))
	_grounds.update(_bytes_image(map.grounds))
	_lies.update(_lies_image())
	_gathers.update(_bytes_image(map.gathers))
	if map.shores != null:
		_waters.update(_bytes_image(map.waters))


func _land_image() -> Image:
	return Image.create_from_data(GrassMap.SIZE, GrassMap.SIZE, false, Image.FORMAT_RGBAF, map.land.to_byte_array())


func _lies_image() -> Image:
	return Image.create_from_data(GrassMap.SIZE, GrassMap.SIZE, false, Image.FORMAT_RGBAF, map.lies.to_byte_array())


static func _bytes_image(bytes: PackedByteArray) -> Image:
	return Image.create_from_data(GrassMap.SIZE, GrassMap.SIZE, false, Image.FORMAT_RGBA8, bytes)
