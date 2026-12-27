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
## Milliseconds a frame for the map, while the camera moves.
const BUDGET := 1.5
## How many numbers an instance has: the matrix, the colour and the custom data.
const NUMBERS := 20
## For how many tufts of each list there is room, as a share of the cells that are gone through: four
## times what a camera in the highest grass has seen. What is over is left out.
const ROOM: Array[float] = [0.09, 0.11, 0.15, 0.02]
## How large the Field in grass_tufts.glsl is: 18 times four numbers.
const FIELD_BYTES := 18 * 16
## The side of a group of cells in grass_tufts.glsl.
const GROUP_SIZE := 8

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

var _terrain: Terrain3D
var _camera: Camera3D
var _seed := 1
var _material := ShaderMaterial.new()
var _land: ImageTexture
var _growth: ImageTexture
var _grounds: ImageTexture
var _lies: ImageTexture
var _look := {}
var _tufts := PackedByteArray()
var _finer := 1.0
## As [member Wind.blown], and how far the wind bends the grass, as a share of what a fair one does.
var _blown := 0.0
var _bends := 1.0
## As [constant Wind.BLOWS_ON].
var _blows_on := 0.0
## The tufts near by, farther away and far away, and the stems: a mesh, a MultiMesh and an instance
## of each, and for how many there is room.
var _meshes: Array[ArrayMesh] = []
var _lists: Array[RID] = []
var _instances: Array[RID] = []
var _room := PackedInt32Array([0, 0, 0, 0])
## The renderer's; only used on its thread.
var _shader := RID()
var _pipeline := RID()
var _sampler := RID()
var _field := RID()
var _kinds := RID()
var _sets: Array[RID] = []


func _init() -> void:
	name = "Grass"
	add_to_group(GROUP)
	# After whatever moves the camera.
	process_priority = 1000
	visibility_changed.connect(_set_quality)
	_material.shader = SHADER
	_material.set_shader_parameter("straw", STRAW)
	_material.set_shader_parameter("wind_way", Wind.WAY)
	for detail in 3:
		_meshes.append(GrassMeshes.tuft(detail))
	_meshes.append(GrassMeshes.stems())
	for mesh in _meshes:
		mesh.surface_set_material(0, _material)


func _exit_tree() -> void:
	_colour_ground(GroundMix.AFAR, 0.0)
	_free_lists()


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
	_land = ImageTexture.create_from_image(_land_image())
	_growth = ImageTexture.create_from_image(_bytes_image(map.growth))
	_grounds = ImageTexture.create_from_image(_bytes_image(map.grounds))
	_lies = ImageTexture.create_from_image(_lies_image())
	_set_quality()


## The camera round which the grass stands, and that sees it.
func set_camera(camera: Camera3D) -> void:
	_camera = camera


## Has all the grass there at once, round where the camera is now: after a jump.
func snap() -> void:
	map.move_to(_camera.global_position)
	if map.work():
		_show_map()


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
	if not _lists.is_empty() and _camera.is_inside_tree():
		RenderingServer.call_on_render_thread(_list_tufts.bind(_numbers(), _grids()))


## How many tufts and stems were drawn in the last frame, as [tufts near by, farther away, far away,
## stems]. It waits for the GPU: for tools and tests.
func count() -> PackedInt32Array:
	var counts := PackedInt32Array()
	for list in _lists:
		counts.append(RenderingServer.get_rendering_device().buffer_get_data(RenderingServer.multimesh_get_command_buffer_rd_rid(list), 4, 4).to_int32_array()[0])
	return counts


## Where the tufts of the last frame stand (x, y, z) and how high they are: for tests.
func drawn() -> PackedVector4Array:
	var found := PackedVector4Array()
	var counts := count()
	for i in _lists.size():
		if counts[i] > 0:
			var numbers := RenderingServer.get_rendering_device().buffer_get_data(RenderingServer.multimesh_get_buffer_rd_rid(_lists[i]), 0, counts[i] * NUMBERS * 4).to_float32_array()
			for at in range(0, numbers.size(), NUMBERS):
				found.append(Vector4(numbers[at], numbers[at + 1], numbers[at + 2], numbers[at + 3]))
	return found


## Draws the grass as for a screen with [param times] fewer pixels in a row than there are, for
## tools/ground_flicker.gd.
func set_finer(times: float) -> void:
	_finer = times


func _set_quality() -> void:
	if map == null or not is_inside_tree():
		return
	_free_lists()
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
	for i in _meshes.size():
		_room[i] = int(ROOM[i] * cells)
	for i in _meshes.size():
		var list := RenderingServer.multimesh_create()
		RenderingServer.multimesh_allocate_data(list, _room[i], RenderingServer.MULTIMESH_TRANSFORM_3D, true, true, true)
		RenderingServer.multimesh_set_mesh(list, _meshes[i].get_rid())
		var instance := RenderingServer.instance_create2(list, get_world_3d().scenario)
		# Always looked at: what the camera does not see is not in the list.
		RenderingServer.instance_set_custom_aabb(instance, AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5))
		RenderingServer.instance_geometry_set_cast_shadows_setting(instance, RenderingServer.SHADOW_CASTING_SETTING_OFF)
		_lists.append(list)
		_instances.append(instance)
	RenderingServer.call_on_render_thread(_set_up.bind(_lists.duplicate(), _land.get_rid(), _growth.get_rid(), _grounds.get_rid(), _lies.get_rid(),
			(_terrain.material.get(&"_shader_parameters").variation as Texture2D).get_rid(), _tufts, COMPUTE.get_spirv()))


func _free_lists() -> void:
	if _lists.is_empty():
		return
	for rid in _instances + _lists:
		RenderingServer.free_rid(rid)
	_instances.clear()
	_lists.clear()
	RenderingServer.call_on_render_thread(_take_down)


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
		var side := ceilf((2.0 * reach / pitch + 2.0) / GROUP_SIZE) * GROUP_SIZE
		grids.append(PackedFloat32Array([floorf(eye.x / pitch - side / 2.0), floorf(eye.z / pitch - side / 2.0), side, pitch, level]))
	return grids


## The numbers of the Field in grass_tufts.glsl.
func _numbers() -> PackedByteArray:
	var numbers := PackedVector4Array()
	# Left, top, right and bottom.
	for plane: Plane in _camera.get_frustum().slice(2, 6):
		numbers.append(Vector4(plane.normal.x, plane.normal.y, plane.normal.z, plane.d))
	var eye := _camera.global_position
	var green: Color = _look.green.srgb_to_linear()
	var dry: Color = _look.dry.srgb_to_linear()
	var feet := walker.get_global_transform_interpolated().origin if is_instance_valid(walker) else Vector3(0, -10000, 0)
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
	return numbers.to_byte_array() + _room.to_byte_array()


# -- On the renderer's thread ----------------------------------------------------

func _set_up(lists: Array[RID], land: RID, growth: RID, grounds: RID, lies: RID, variation: RID, kinds: PackedByteArray, code: RDShaderSPIRV) -> void:
	var device := RenderingServer.get_rendering_device()
	_shader = device.shader_create_from_spirv(code)
	_pipeline = device.compute_pipeline_create(_shader)
	var state := RDSamplerState.new()
	state.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	state.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	state.repeat_u = RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT
	state.repeat_v = RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT
	_sampler = device.sampler_create(state)
	_field = device.uniform_buffer_create(FIELD_BYTES)
	_kinds = device.uniform_buffer_create(kinds.size(), kinds)
	var given: Array[RDUniform] = [_uniform(RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER, 0, [_field])]
	for texture: RID in [land, growth, variation, grounds]:
		given.append(_uniform(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, given.size(), [_sampler, RenderingServer.texture_get_rd_texture(texture)]))
	given.append(_uniform(RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER, given.size(), [_kinds]))
	given.append(_uniform(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, given.size(), [_sampler, RenderingServer.texture_get_rd_texture(lies)]))
	var made: Array[RDUniform] = []
	for list in lists:
		made.append(_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, made.size(), [RenderingServer.multimesh_get_command_buffer_rd_rid(list)]))
	for list in lists:
		made.append(_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, made.size(), [RenderingServer.multimesh_get_buffer_rd_rid(list)]))
	_sets = [device.uniform_set_create(given, _shader, 0), device.uniform_set_create(made, _shader, 1)]
	for list in lists:
		device.buffer_clear(RenderingServer.multimesh_get_command_buffer_rd_rid(list), 4, 4)


static func _uniform(type: RenderingDevice.UniformType, binding: int, ids: Array) -> RDUniform:
	var uniform := RDUniform.new()
	uniform.uniform_type = type
	uniform.binding = binding
	for id: RID in ids:
		uniform.add_id(id)
	return uniform


func _take_down() -> void:
	var device := RenderingServer.get_rendering_device()
	# The set of the lists went with them.
	for rid: RID in _sets + [_field, _kinds, _sampler, _pipeline, _shader]:
		if rid.is_valid() and (not rid in _sets or device.uniform_set_is_valid(rid)):
			device.free_rid(rid)
	_sets.clear()


func _list_tufts(numbers: PackedByteArray, grids: Array[PackedFloat32Array]) -> void:
	if _sets.is_empty() or _lists.is_empty():
		return
	var device := RenderingServer.get_rendering_device()
	device.buffer_update(_field, 0, numbers.size(), numbers)
	for list in _lists:
		device.buffer_clear(RenderingServer.multimesh_get_command_buffer_rd_rid(list), 4, 4)
	var compute := device.compute_list_begin()
	device.compute_list_bind_compute_pipeline(compute, _pipeline)
	device.compute_list_bind_uniform_set(compute, _sets[0], 0)
	device.compute_list_bind_uniform_set(compute, _sets[1], 1)
	for grid in grids:
		var about := PackedInt32Array([int(grid[0]), int(grid[1])]).to_byte_array() + PackedFloat32Array([grid[3]]).to_byte_array() \
				+ PackedInt32Array([int(grid[4]), _seed]).to_byte_array()
		device.compute_list_set_push_constant(compute, about, about.size())
		var groups := int(grid[2]) / GROUP_SIZE
		device.compute_list_dispatch(compute, groups, groups, 1)
	device.compute_list_end()


# --------------------------------------------------------------------------------

func _show_map() -> void:
	_land.update(_land_image())
	_growth.update(_bytes_image(map.growth))
	_grounds.update(_bytes_image(map.grounds))
	_lies.update(_lies_image())


func _land_image() -> Image:
	return Image.create_from_data(GrassMap.SIZE, GrassMap.SIZE, false, Image.FORMAT_RGBAF, map.land.to_byte_array())


func _lies_image() -> Image:
	return Image.create_from_data(GrassMap.SIZE, GrassMap.SIZE, false, Image.FORMAT_RGF, map.lies.to_byte_array())


static func _bytes_image(bytes: PackedByteArray) -> Image:
	return Image.create_from_data(GrassMap.SIZE, GrassMap.SIZE, false, Image.FORMAT_RGBA8, bytes)
