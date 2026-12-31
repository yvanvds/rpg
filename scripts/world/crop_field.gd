class_name CropField
extends Node
## What grows on the ploughed fields round a town, round the camera (#496; docs/design/world-building.md, "The farmland"): wheat, barley, flax, beans and cabbages, in the rows in
## which they were sown. Which field has what comes from [Farmland], and how each is sown and looks from [constant Farmland.PATH].
##
## It is drawn as [MeadowField] is, and [GrassField], whose child it is, starts it, gives it its numbers and has it filled: the GPU goes through the cells of three grids that lie still in the
## world (scenes/world/crops.glsl), and lists what the camera sees. One walks through it, and pushes it aside. But its maps are those of the town, so that all of its fields are there as far as
## one sees them. Only those of the nearest town are drawn.

const MATERIAL := preload("res://assets/plants/crops.tres")
const COMPUTE := preload("res://scenes/world/crops.glsl")
const MESH := "res://assets/plants/%s%s.res"
## The meshes of each crop, for farther and farther away, as in tools/generate_crops.gd.
const DETAILS: Array[String] = ["", "_far", "_stand", "_afar"]
## For how many the shader has lists.
const MAX_CROPS := 5
const MAX_FIELDS := 256
## Every setting of how a crop is sown and looks. What each means is in docs/design/world-building.md, "The farmland".
const CROP := {"rows": [0.2, 0.26], "edge": 1.5, "wavers": 0.5, "size": [0.85, 1.1], "missing": 0.3, "colours": [[1.0, 1.0, 1.0], [1.0, 1.0, 1.0]]}
## Metres from cell to cell of each grid: less than the smallest of "rows", and than a piece of the field, over the root of two.
const PITCH: Array[float] = [0.125, 0.78, 2.4]
## Metres that the pieces of the last two are apart.
const PIECES: Array[float] = [1.12, 3.4]
## Metres up to which there are tufts, pieces and large pieces, on the grade "medium" of PlantField.QUALITY; and from which on a tuft is the lighter mesh.
const REACHES: Array[float] = [32.0, 125.0, 520.0]
const LIGHTER := 9.0
## Metres from the middle of a town within which its fields are drawn.
const NEAR_TOWN := 1100.0
## For how many of each mesh there is room. What is over is left out.
const ROOM: Array[int] = [5000, 26000, 9000, 6000]

## False for none, for tools that measure what they cost.
var shown := true

var _farmland: Farmland
## The number of the town in [member Farmland.farms] whose fields are drawn, or -1.
var _farm := -1
var _lists: GpuLists
var _maps: Array[ImageTexture] = []
var _grids: Array[PackedFloat32Array] = []
## What [method start] was given, for the next town.
var _given := []


func _init() -> void:
	name = "Crops"


func _exit_tree() -> void:
	stop()


## Draws the fields of [param farmland] from the next [method start] on.
func sow(farmland: Farmland) -> void:
	_farmland = farmland
	_farm = -1


## Draws them on [param terrain] from now on, none without fields; near by as [param quality] of [constant PlantField.QUALITY] says. [param variation] is the noise of the ground, and
## [param field_bytes] how large the Field is that [method fill] gets.
func start(terrain: Terrain3D, quality: String, variation: RID, field_bytes: int) -> void:
	stop()
	_given = [terrain, quality, variation, field_bytes]


func stop() -> void:
	if _lists != null:
		_lists.free_all()
	_lists = null
	_farm = -1


## Lists what is seen now, as [method MeadowField.fill] does.
func fill(field: PackedByteArray, eye: Vector3, feet: Vector3, random_seed: int) -> void:
	var nearest := _farmland.nearest(eye, NEAR_TOWN) if _farmland != null else -1
	if nearest != _farm:
		_go_to(nearest)
	if _lists == null:
		return
	MATERIAL.set_shader_parameter(&"feet", feet)
	var grids: Array[PackedFloat32Array] = []
	for level in _grids.size() if shown else 0:
		grids.append(GpuLists.grid(eye, _grids[level][0], _grids[level][1], level))
	_lists.fill(field, grids, random_seed)


## The ids of the crops, in the order of [method count].
func ids() -> Array:
	return Farmland.crops(_farmland.data) if _farmland != null else []


## How many of each mesh were drawn in the last frame, [constant DETAILS] for each of [method ids]. It waits for the GPU: for tools and tests.
func count() -> PackedInt32Array:
	return _lists.count() if _lists != null else PackedInt32Array()


## Where those of each mesh stood in the last frame: for tests.
func drawn() -> Array[Array]:
	var found: Array[Array] = []
	for of_mesh: PackedFloat32Array in _lists.drawn() if _lists != null else []:
		var places := []
		for i in range(0, of_mesh.size(), GpuLists.NUMBERS):
			places.append(BrookStones.transform_of(of_mesh, i))
		found.append(places)
	return found


func _go_to(number: int) -> void:
	var given := _given
	stop()
	_farm = number
	if number < 0 or given.is_empty() or not is_instance_valid(given[0]) or RenderingServer.get_rendering_device() == null:
		return
	var farm: Dictionary = _farmland.farms[number]
	var meshes: Array[ArrayMesh] = []
	var room := PackedInt32Array()
	var shadows: Array[int] = []
	var crops := ids()
	for i in MAX_CROPS:
		for detail in DETAILS.size():
			if PlantField.QUALITY[given[1]].shadows and detail == 0:
				shadows.append(meshes.size())
			meshes.append(load(MESH % [crops[i] if i < crops.size() else crops[0], DETAILS[detail]]))
			room.append(ROOM[detail] if i < crops.size() else 1)
	_maps = [ImageTexture.create_from_image(farm.fields_map), ImageTexture.create_from_image(farm.ground_map)]
	var maps: Dictionary[int, RID] = {1: _maps[0].get_rid(), 2: _maps[1].get_rid(), 3: given[2]}
	var reach: float = PlantField.QUALITY[given[1]].reach
	_grids.clear()
	for level in PITCH.size():
		_grids.append(PackedFloat32Array([PITCH[level], REACHES[level] * (reach if level < 2 else 1.0)]))
	_lists = GpuLists.new(meshes)
	_lists.make(room, (given[0] as Terrain3D).get_world_3d().scenario, shadows, maps, numbers(farm, _farmland.data, given[1]), given[3], COMPUTE.get_spirv())


## The fields of the town [param farm] and what is sown there by [param given], as the Crops in crops.glsl.
static func numbers(farm: Dictionary, given: Dictionary, quality := "medium") -> PackedByteArray:
	var how: Dictionary = PlantField.QUALITY[quality]
	var crops := Farmland.crops(given)
	var values := PackedVector4Array([
		Vector4(farm.map.x, farm.map.z, farm.map.cell, farm.map.count), Vector4(farm.map.x, farm.map.z, farm.cell_of_ground, farm.ground_map.get_width()),
		Vector4(REACHES[0] * how.reach, REACHES[1] * how.reach, REACHES[2], LIGHTER * how.finer), Vector4(PIECES[0], PIECES[1], lerpf(1.0, how.amount, 0.6), given.get("tones", 0.0))])
	for i in MAX_CROPS:
		if i >= crops.size():
			values.append_array([Vector4.ONE, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO])
			continue
		var crop := CROP.merged(given.grows[crops[i]], true)
		var high := (load(MESH % [crops[i], ""]) as Mesh).get_aabb().end.y
		values.append_array([Vector4(crop.rows[0], crop.rows[1], crop.wavers, crop.edge), Vector4(crop.size[0], crop.size[1], high, crop.missing),
				PlantField._linear(crop.colours[0]), PlantField._linear(crop.colours[1])])
	for i in MAX_CROPS * DETAILS.size():
		values.append(Vector4(ROOM[i % DETAILS.size()] if i / DETAILS.size() < crops.size() else 0, 0, 0, 0))
	for i in MAX_FIELDS:
		var field: Dictionary = farm.fields[i - 1] if i > 0 and i <= farm.fields.size() else {}
		var crop := crops.find(field.get("grows", ""))
		values.append(Vector4(crop, cos(field.way), sin(field.way), fposmod(i * 0.618, 1.0)) if crop >= 0 else Vector4(-1, 1, 0, 0))
	return values.to_byte_array()
