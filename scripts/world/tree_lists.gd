class_name TreeLists
extends RefCounted
## What of the trees of the forests is drawn, listed by the GPU each frame (#408): scenes/world/trees.glsl goes through all
## trees and puts each that is seen in a MultiMesh of its kind and level of detail, straight on the GPU, which is drawn
## indirectly. For [TreeField], which says what the trees and their meshes are, and for [FallenField], which has no pictures.

## Of the lists of a kind: its three levels of detail, and its shadows.
const OF_KIND := 4
## The numbers that a surface has in what one draws with; the second is how many there are.
const PER_SURFACE := 5
## The regions that a ground can have: 32 by 32 of them, as in trees.glsl.
const REGIONS := 1024

## How many lists there are after those of the kinds, which all kinds share: the pictures, and what throws their shadows.
var shared := 2
## The ground that they stand on, or null: far away it is drawn coarser than it is, and what stands on it with it (#472).
var terrain: Terrain3D

## They have to stay as long as the lists do.
var _meshes: Array[Mesh] = []
var _lists: Array[RID] = []
var _instances: Array[RID] = []
## The kinds that a light in the open has in its shadows ([method let_lights_have]).
var _in_light: Dictionary[int, bool] = {}
## The lists that are hidden, because nothing can be in them ([method let_camera_have]).
var _hidden: Dictionary[int, bool] = {}
## How many surfaces each has.
var _surfaces := PackedInt32Array()
var _before_draw := BeforeDraw.new()
## The renderer's; only used on its thread.
var _shader := RID()
var _pipeline := RID()
var _field := RID()
var _trees := RID()
var _sets: Array[RID] = []
## The heights of the ground that the first of those has, where there are none, and what reads them.
var _heights := RID()
var _no_heights := RID()
var _regions := RID()
var _sampler := RID()


func is_empty() -> bool:
	return _lists.is_empty()


## Makes a list of [param mesh] with [param room] for so many, in [param scenario]. All lists of the kinds come first, one kind
## after another, then the pictures, and what throws the shadows of those.
func add(mesh: Mesh, room: int, scenario: RID, is_shadow: bool) -> void:
	var list := RenderingServer.multimesh_create()
	RenderingServer.multimesh_allocate_data(list, maxi(room, 1), RenderingServer.MULTIMESH_TRANSFORM_3D, true, true, true)
	RenderingServer.multimesh_set_mesh(list, mesh.get_rid())
	var instance := RenderingServer.instance_create2(list, scenario)
	# Always looked at: what the camera does not see is not in the list.
	RenderingServer.instance_set_custom_aabb(instance, AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5))
	RenderingServer.instance_geometry_set_cast_shadows_setting(instance,
			RenderingServer.SHADOW_CASTING_SETTING_SHADOWS_ONLY if is_shadow else RenderingServer.SHADOW_CASTING_SETTING_OFF)
	if is_shadow:
		RenderingServer.instance_set_layer_mask(instance, ListShadows.LAYER)
	_meshes.append(mesh)
	_lists.append(list)
	_instances.append(instance)
	_surfaces.append(mesh.get_surface_count())


## Sets the shader going, when all lists are there: with the numbers of all [param trees], and [param field_bytes] for its Field.
func start(trees: PackedByteArray, field_bytes: int, code: RDShaderSPIRV) -> void:
	RenderingServer.call_on_render_thread(_set_up.bind(trees, field_bytes, code))


func free_all() -> void:
	if _lists.is_empty():
		return
	for rid in _instances + _lists:
		RenderingServer.free_rid(rid)
	_instances.clear()
	_lists.clear()
	_meshes.clear()
	_surfaces.clear()
	_in_light.clear()
	_hidden.clear()
	_before_draw.forget()
	RenderingServer.call_on_render_thread(_take_down)


## Has the list with that number drawn, or not while nothing can be in it: [ListsNear] knows.
func let_camera_have(list: int, has: bool) -> void:
	if _lists.is_empty() or has == (list not in _hidden):
		return
	if has:
		_hidden.erase(list)
	else:
		_hidden[list] = true
	RenderingServer.instance_set_visible(_instances[list], has)


## Has the lights in the open ([method ListShadows.have_near]) throw the shadows of these kinds, by their numbers, and of the pictures when there are any; and of no others.
func let_lights_have(kinds: Dictionary[int, bool]) -> void:
	if _lists.is_empty():
		return
	for kind: int in _in_light.merged(kinds):
		if (kind in kinds) != (kind in _in_light):
			_have_shadow(OF_KIND * kind + OF_KIND - 1, kind in kinds)
	if shared > 0 and kinds.is_empty() != _in_light.is_empty():
		_have_shadow(_lists.size() - 1, not kinds.is_empty())
	_in_light = kinds


func _have_shadow(list: int, near: bool) -> void:
	RenderingServer.instance_set_layer_mask(_instances[list], ListShadows.LAYER | (ListShadows.NEAR_LAYER if near else 0))


## Fills the lists anew, for the next frame that is drawn: [param numbers] are those of the Field, and [param kinds] has the
## push constant of each kind.
func fill(numbers: PackedByteArray, kinds: Array[PackedByteArray], counts: PackedInt32Array) -> void:
	if not _lists.is_empty():
		_before_draw.ask(_fill.bind(numbers, kinds, counts))


## How many were drawn in the last frame, of each list. It waits for the GPU: for tools and tests.
func count() -> PackedInt32Array:
	var found := PackedInt32Array()
	for list in _lists:
		found.append(RenderingServer.get_rendering_device().buffer_get_data(RenderingServer.multimesh_get_command_buffer_rd_rid(list), 4, 4).to_int32_array()[0])
	return found


# -- On the renderer's thread ----------------------------------------------------

func _set_up(trees: PackedByteArray, field_bytes: int, code: RDShaderSPIRV) -> void:
	var device := RenderingServer.get_rendering_device()
	_shader = device.shader_create_from_spirv(code)
	_pipeline = device.compute_pipeline_create(_shader)
	_field = device.uniform_buffer_create(field_bytes)
	_trees = device.storage_buffer_create(trees.size(), trees)
	_sampler = device.sampler_create(RDSamplerState.new())
	_regions = device.storage_buffer_create(4 * REGIONS)
	var format := RDTextureFormat.new()
	format.texture_type = RenderingDevice.TEXTURE_TYPE_2D_ARRAY
	format.format = RenderingDevice.DATA_FORMAT_R32_SFLOAT
	format.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	_no_heights = device.texture_create(format, RDTextureView.new())
	_sets = [RID()]
	_lay_ground(device, false)
	var of_kinds := _lists.size() - shared
	for first in range(0, of_kinds, OF_KIND):
		var lists := _lists.slice(first, first + OF_KIND) + _lists.slice(of_kinds)
		var made: Array[RDUniform] = []
		for list: RID in lists:
			made.append(GpuLists._uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, made.size(), [RenderingServer.multimesh_get_command_buffer_rd_rid(list)]))
		for list: RID in lists:
			made.append(GpuLists._uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, made.size(), [RenderingServer.multimesh_get_buffer_rd_rid(list)]))
		_sets.append(device.uniform_set_create(made, _shader, 1))
	_clear(device)


## Gives the shader the heights of the ground, anew when Terrain3D has made others.
func _lay_ground(device: RenderingDevice, is_there: bool) -> void:
	var heights := RID()
	if is_there:
		heights = RenderingServer.texture_get_rd_texture(terrain.data.get_height_maps_rid())
	if not heights.is_valid():
		heights = _no_heights
	if heights == _heights and device.uniform_set_is_valid(_sets[0]):
		return
	if _sets[0].is_valid() and device.uniform_set_is_valid(_sets[0]):
		device.free_rid(_sets[0])
	_heights = heights
	if heights != _no_heights:
		var regions := terrain.data.get_region_map().to_byte_array()
		device.buffer_update(_regions, 0, regions.size(), regions)
	_sets[0] = device.uniform_set_create([GpuLists._uniform(RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER, 0, [_field]),
			GpuLists._uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 1, [_trees]),
			GpuLists._uniform(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 2, [_sampler, heights]),
			GpuLists._uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 3, [_regions])] as Array[RDUniform], _shader, 0)


func _clear(device: RenderingDevice) -> void:
	for i in _lists.size():
		var draws := RenderingServer.multimesh_get_command_buffer_rd_rid(_lists[i])
		for surface in _surfaces[i]:
			device.buffer_clear(draws, 4 * (PER_SURFACE * surface + 1), 4)


func _take_down() -> void:
	var device := RenderingServer.get_rendering_device()
	# The sets of the lists went with them.
	for rid: RID in _sets + [_field, _trees, _regions, _no_heights, _sampler, _pipeline, _shader]:
		if rid.is_valid() and (not rid in _sets or device.uniform_set_is_valid(rid)):
			device.free_rid(rid)
	_sets.clear()
	_heights = RID()


func _fill(numbers: PackedByteArray, kinds: Array[PackedByteArray], counts: PackedInt32Array) -> void:
	if _sets.is_empty() or _lists.is_empty():
		return
	var device := RenderingServer.get_rendering_device()
	_lay_ground(device, is_instance_valid(terrain))
	device.buffer_update(_field, 0, numbers.size(), numbers)
	_clear(device)
	var compute := device.compute_list_begin()
	device.compute_list_bind_compute_pipeline(compute, _pipeline)
	device.compute_list_bind_uniform_set(compute, _sets[0], 0)
	for kind in kinds.size():
		device.compute_list_bind_uniform_set(compute, _sets[1 + kind], 1)
		device.compute_list_set_push_constant(compute, kinds[kind], kinds[kind].size())
		device.compute_list_dispatch(compute, ceili(counts[kind] / 64.0), 1, 1)
	device.compute_list_end()
