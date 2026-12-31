class_name GpuLists
extends RefCounted
## What grows and lies on the ground round the camera, listed by the GPU each frame (#283, #337): one MultiMesh for each
## of some meshes, which scenes/world/grass_tufts.glsl fills with those that the camera sees, straight on the GPU, and
## that are drawn indirectly. For [GrassField] and [StrewnField], which say what is in them.

## How many numbers an instance has: the matrix, the colour and the custom data.
const NUMBERS := 20
## The side of a group of cells in the shader.
const GROUP_SIZE := 8

var _meshes: Array[ArrayMesh] = []
var _lists: Array[RID] = []
var _instances: Array[RID] = []
var _before_draw := BeforeDraw.new()
## The renderer's; only used on its thread.
var _shader := RID()
var _pipeline := RID()
var _sampler := RID()
var _field := RID()
var _kinds := RID()
var _sets: Array[RID] = []


func _init(meshes: Array[ArrayMesh]) -> void:
	_meshes = meshes


func is_empty() -> bool:
	return _lists.is_empty()


## Makes the lists, each with [param room] for so many, in [param scenario]. Those whose number is in [param shadows] throw
## some, but not in every light ([ListShadows]). [param maps] are the textures of the shader and the number each is bound at, [param kinds] the settings at number
## 5, and [param field_bytes] how large its Field is.
func make(room: PackedInt32Array, scenario: RID, shadows: Array[int], maps: Dictionary[int, RID], kinds: PackedByteArray, field_bytes: int, code: RDShaderSPIRV) -> void:
	for i in _meshes.size():
		var list := RenderingServer.multimesh_create()
		RenderingServer.multimesh_allocate_data(list, room[i], RenderingServer.MULTIMESH_TRANSFORM_3D, true, true, true)
		RenderingServer.multimesh_set_mesh(list, _meshes[i].get_rid())
		var instance := RenderingServer.instance_create2(list, scenario)
		# Always looked at: what the camera does not see is not in the list.
		RenderingServer.instance_set_custom_aabb(instance, AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5))
		RenderingServer.instance_geometry_set_cast_shadows_setting(instance,
				RenderingServer.SHADOW_CASTING_SETTING_ON if i in shadows else RenderingServer.SHADOW_CASTING_SETTING_OFF)
		if i in shadows:
			RenderingServer.instance_set_layer_mask(instance, ListShadows.LAYER | ListShadows.NEAR_LAYER)
		_lists.append(list)
		_instances.append(instance)
	RenderingServer.call_on_render_thread(_set_up.bind(_lists.duplicate(), maps, kinds, field_bytes, code))


func free_all() -> void:
	if _lists.is_empty():
		return
	for rid in _instances + _lists:
		RenderingServer.free_rid(rid)
	_instances.clear()
	_lists.clear()
	_before_draw.forget()
	RenderingServer.call_on_render_thread(_take_down)


## Fills the lists anew, for the next frame that is drawn. [param numbers] are those of the Field, and for each of
## [param grids] it goes through its cells: [the first cell's x and z, cells on a side, pitch, level].
func fill(numbers: PackedByteArray, grids: Array[PackedFloat32Array], random_seed: int) -> void:
	if not _lists.is_empty():
		_before_draw.ask(_fill.bind(numbers, grids, random_seed))


## The grid round [param eye] with a cell every [param pitch] metres, as far as [param reach], for [method fill].
static func grid(eye: Vector3, pitch: float, reach: float, level: int) -> PackedFloat32Array:
	var side := ceilf((2.0 * reach / pitch + 2.0) / GROUP_SIZE) * GROUP_SIZE
	return PackedFloat32Array([floorf(eye.x / pitch - side / 2.0), floorf(eye.z / pitch - side / 2.0), side, pitch, level])


## How many were drawn in the last frame, of each mesh. It waits for the GPU: for tools and tests.
func count() -> PackedInt32Array:
	var counts := PackedInt32Array()
	for list in _lists:
		counts.append(RenderingServer.get_rendering_device().buffer_get_data(RenderingServer.multimesh_get_command_buffer_rd_rid(list), 4, 4).to_int32_array()[0])
	return counts


## The [constant NUMBERS] of each that was drawn in the last frame, for each mesh: for tests.
func drawn() -> Array[PackedFloat32Array]:
	var found: Array[PackedFloat32Array] = []
	var counts := count()
	for i in _lists.size():
		found.append(PackedFloat32Array() if counts[i] == 0 else RenderingServer.get_rendering_device().buffer_get_data(
				RenderingServer.multimesh_get_buffer_rd_rid(_lists[i]), 0, counts[i] * NUMBERS * 4).to_float32_array())
	return found


# -- On the renderer's thread ----------------------------------------------------

func _set_up(lists: Array[RID], maps: Dictionary[int, RID], kinds: PackedByteArray, field_bytes: int, code: RDShaderSPIRV) -> void:
	var device := RenderingServer.get_rendering_device()
	_shader = device.shader_create_from_spirv(code)
	_pipeline = device.compute_pipeline_create(_shader)
	var state := RDSamplerState.new()
	state.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	state.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	state.repeat_u = RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT
	state.repeat_v = RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT
	_sampler = device.sampler_create(state)
	_field = device.uniform_buffer_create(field_bytes)
	_kinds = device.uniform_buffer_create(kinds.size(), kinds)
	var given: Array[RDUniform] = [_uniform(RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER, 0, [_field]),
			_uniform(RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER, 5, [_kinds])]
	for number in maps:
		given.append(_uniform(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, number, [_sampler, RenderingServer.texture_get_rd_texture(maps[number])]))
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


func _fill(numbers: PackedByteArray, grids: Array[PackedFloat32Array], random_seed: int) -> void:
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
	for cells in grids:
		var about := PackedInt32Array([int(cells[0]), int(cells[1])]).to_byte_array() + PackedFloat32Array([cells[3]]).to_byte_array() \
				+ PackedInt32Array([int(cells[4]), random_seed]).to_byte_array()
		device.compute_list_set_push_constant(compute, about, about.size())
		var groups := int(cells[2]) / GROUP_SIZE
		device.compute_list_dispatch(compute, groups, groups, 1)
	device.compute_list_end()
