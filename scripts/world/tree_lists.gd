class_name TreeLists
extends RefCounted
## What of the trees of the forests is drawn, listed by the GPU each frame (#408): scenes/world/trees.glsl goes through all
## trees and puts each that is seen in a MultiMesh of its kind and level of detail, straight on the GPU, which is drawn
## indirectly. For [TreeField], which says what the trees and their meshes are, and for [FallenField], which has no pictures.

## Of the lists of a kind: its three levels of detail, and its shadows.
const OF_KIND := 4
## The numbers that a surface has in what one draws with; the second is how many there are.
const PER_SURFACE := 5

## How many lists there are after those of the kinds, which all kinds share: the pictures, and what throws their shadows.
var shared := 2

## They have to stay as long as the lists do.
var _meshes: Array[Mesh] = []
var _lists: Array[RID] = []
var _instances: Array[RID] = []
## How many surfaces each has.
var _surfaces := PackedInt32Array()
var _before_draw := BeforeDraw.new()
## The renderer's; only used on its thread.
var _shader := RID()
var _pipeline := RID()
var _field := RID()
var _trees := RID()
var _sets: Array[RID] = []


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
	_before_draw.forget()
	RenderingServer.call_on_render_thread(_take_down)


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
	_sets = [device.uniform_set_create([GpuLists._uniform(RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER, 0, [_field]),
			GpuLists._uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 1, [_trees])] as Array[RDUniform], _shader, 0)]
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


func _clear(device: RenderingDevice) -> void:
	for i in _lists.size():
		var draws := RenderingServer.multimesh_get_command_buffer_rd_rid(_lists[i])
		for surface in _surfaces[i]:
			device.buffer_clear(draws, 4 * (PER_SURFACE * surface + 1), 4)


func _take_down() -> void:
	var device := RenderingServer.get_rendering_device()
	# The sets of the lists went with them.
	for rid: RID in _sets + [_field, _trees, _pipeline, _shader]:
		if rid.is_valid() and (not rid in _sets or device.uniform_set_is_valid(rid)):
			device.free_rid(rid)
	_sets.clear()


func _fill(numbers: PackedByteArray, kinds: Array[PackedByteArray], counts: PackedInt32Array) -> void:
	if _sets.is_empty() or _lists.is_empty():
		return
	var device := RenderingServer.get_rendering_device()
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
