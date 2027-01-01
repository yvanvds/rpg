class_name CropField
extends Node
## What grows on the ploughed fields round the towns, round the camera (#496; docs/design/world-building.md, "The farmland"): wheat, barley, flax, beans and cabbages, in the rows in
## which they were sown. Which field has what comes from [Farmland], and how each is sown and looks from [constant Farmland.PATH].
##
## It is drawn as [MeadowField] is, and [GrassField], whose child it is, starts it, gives it its numbers and has it filled: the GPU goes through the cells of three grids that lie still in the
## world (scenes/world/crops.glsl), and lists what the camera sees. One walks through it, and pushes it aside. But its maps are those of a town, so that all of its fields are there as far as
## one sees them, and every town whose fields are near has lists of its own.
##
## Past the last of its pieces the ground takes their place (#503): it is as high as they are, and has their colour and their waves in the wind, as far as one sees. ground.gdshader does that,
## with what [method _take_over] gives it.

const MATERIAL := preload("res://assets/plants/crops.tres")
const COMPUTE := preload("res://scenes/world/crops.glsl")
const MESH := "res://assets/plants/%s%s.res"
## The meshes of each crop, for farther and farther away, as in tools/generate_crops.gd.
const DETAILS: Array[String] = ["", "_far", "_stand", "_afar"]
## For how many the shader has lists.
const MAX_CROPS := 5
const MAX_FIELDS := 256
## Every setting of how a crop is sown and looks. What each means is in docs/design/world-building.md, "The farmland".
const CROP := {"rows": [0.2, 0.26], "edge": 1.5, "wavers": 0.5, "size": [0.85, 1.1], "missing": 0.3, "colours": [[1.0, 1.0, 1.0], [1.0, 1.0, 1.0]], "gives": 1.0}
## Metres from cell to cell of each grid: less than the smallest of "rows", and than a piece of the field, over the root of two.
const PITCH: Array[float] = [0.125, 0.78, 2.4]
## Metres that the pieces of the last two are apart.
const PIECES: Array[float] = [1.12, 3.4]
## Metres up to which there are tufts, pieces and large pieces, on the grade "medium" of PlantField.QUALITY, the last of them on every grade; and from which on a tuft is the lighter mesh.
const REACHES: Array[float] = [32.0, 125.0, 300.0]
const LIGHTER := 9.0
## For how many of each mesh there is room. What is over is left out.
const ROOM: Array[int] = [5000, 26000, 14000, 9000]

## False for none, for tools that measure what they cost.
var shown := true:
	set(value):
		shown = value
		_take_over()

var _farmland: Farmland
## Of each town whose fields are near, by its number in [member Farmland.farms], what is drawn there and the maps of it.
var _drawn: Dictionary[int, GpuLists] = {}
var _maps: Dictionary[int, Array] = {}
var _grids: Array[PackedFloat32Array] = []
## What [method start] was given, for the next town.
var _given := []
## Where the ground takes their place: the two images of [member Farmland.afar], and where they lie.
var _afar: Array[ImageTexture] = []
var _afar_lies := Vector4.ZERO


func _init() -> void:
	name = "Crops"


func _exit_tree() -> void:
	stop()
	_take_over()


func _enter_tree() -> void:
	_take_over()


## Draws the fields of [param farmland] from the next [method start] on.
func sow(farmland: Farmland) -> void:
	_farmland = farmland
	_free_all()
	_afar.clear()
	_afar_lies = Vector4.ZERO
	if farmland != null and not farmland.afar.is_empty():
		var about := farmland.afar
		for image: Image in [about.tones, about.heights]:
			# A copy: the farmland keeps them as they are.
			var all: Image = image.duplicate()
			all.generate_mipmaps()
			_afar.append(ImageTexture.create_from_image(all))
		_afar_lies = Vector4(about.x, about.z, 1.0 / (about.cell * about.count), REACHES[-1])
	_take_over()


## Draws them on [param terrain] from now on, none without fields; near by as [param quality] of [constant PlantField.QUALITY] says. [param variation] is the noise of the ground, and
## [param field_bytes] how large the Field is that [method fill] gets.
func start(terrain: Terrain3D, quality: String, variation: RID, field_bytes: int) -> void:
	stop()
	_given = [terrain, quality, variation, field_bytes]
	var reach: float = PlantField.QUALITY[quality].reach
	_grids.clear()
	for level in PITCH.size():
		_grids.append(PackedFloat32Array([PITCH[level], REACHES[level] * (reach if level < 2 else 1.0)]))


func stop() -> void:
	_free_all()
	_given = []


func _free_all() -> void:
	for lists: GpuLists in _drawn.values():
		lists.free_all()
	_drawn.clear()
	_maps.clear()


## Lists what is seen now, as [method MeadowField.fill] does. [param wind] is how many metres the wind went, how far its gusts bend the grass and how hard it blows on between them, for the ground
## that takes their place.
func fill(field: PackedByteArray, eye: Vector3, feet: Vector3, random_seed: int, wind := Vector3.ZERO) -> void:
	RenderingServer.global_shader_parameter_set(&"crop_wind", Vector4(wind.x, wind.y, wind.z, Wind.WAY.angle()))
	# A town is let go of a little farther away than it came, so that none comes and goes with each step.
	var near: Array[int] = _farmland.near(eye, REACHES[-1] + 20.0) if _farmland != null and not _given.is_empty() else ([] as Array[int])
	var still: Array[int] = _farmland.near(eye, REACHES[-1] + 120.0) if not _drawn.is_empty() else ([] as Array[int])
	for number: int in _drawn.keys():
		if not number in still:
			_drawn[number].free_all()
			_drawn.erase(number)
			_maps.erase(number)
	for number in near:
		if not _drawn.has(number):
			_draw(number)
	if _drawn.is_empty():
		return
	MATERIAL.set_shader_parameter(&"feet", feet)
	var grids: Array[PackedFloat32Array] = []
	for level in _grids.size() if shown else 0:
		grids.append(GpuLists.grid(eye, _grids[level][0], _grids[level][1], level))
	for lists: GpuLists in _drawn.values():
		lists.fill(field, grids, random_seed)


## The ids of the crops, in the order of [method count].
func ids() -> Array:
	return Farmland.crops(_farmland.data) if _farmland != null else []


## How many of each mesh were drawn in the last frame, [constant DETAILS] for each of [method ids]. It waits for the GPU: for tools and tests.
func count() -> PackedInt32Array:
	var counts := PackedInt32Array()
	for lists: GpuLists in _drawn.values():
		var of_town := lists.count()
		counts.resize(of_town.size())
		for i in of_town.size():
			counts[i] += of_town[i]
	return counts


## The [constant GpuLists.NUMBERS] of each that was drawn in the last frame, for each mesh: for tests.
func numbers_drawn() -> Array[PackedFloat32Array]:
	var found: Array[PackedFloat32Array] = []
	for lists: GpuLists in _drawn.values():
		var of_town := lists.drawn()
		for i in of_town.size():
			if i >= found.size():
				found.append(PackedFloat32Array())
			found[i].append_array(of_town[i])
	return found


## Where those of each mesh stood in the last frame: for tests.
func drawn() -> Array[Array]:
	var found: Array[Array] = []
	for of_mesh in numbers_drawn():
		var places := []
		for i in range(0, of_mesh.size(), GpuLists.NUMBERS):
			places.append(BrookStones.transform_of(of_mesh, i))
		found.append(places)
	return found


## Has the ground take their place beyond [constant REACHES], or no longer.
func _take_over() -> void:
	var takes := shown and is_inside_tree() and not _afar.is_empty()
	if takes:
		RenderingServer.global_shader_parameter_set(&"crop_tones", _afar[0])
		RenderingServer.global_shader_parameter_set(&"crop_heights", _afar[1])
	RenderingServer.global_shader_parameter_set(&"crop_lies", _afar_lies if takes else Vector4.ZERO)


func _draw(number: int) -> void:
	if not is_instance_valid(_given[0]) or RenderingServer.get_rendering_device() == null:
		return
	var farm: Dictionary = _farmland.farms[number]
	var meshes: Array[ArrayMesh] = []
	var shadows: Array[int] = []
	var crops := ids()
	var room := PackedInt32Array()
	for some in room_of(farm, crops):
		room.append(maxi(some, 1))
	for i in MAX_CROPS:
		for detail in DETAILS.size():
			if PlantField.QUALITY[_given[1]].shadows and detail == 0:
				shadows.append(meshes.size())
			meshes.append(load(MESH % [crops[i] if i < crops.size() else crops[0], DETAILS[detail]]))
	_maps[number] = [ImageTexture.create_from_image(farm.fields_map), ImageTexture.create_from_image(farm.ground_map)]
	var maps: Dictionary[int, RID] = {1: _maps[number][0].get_rid(), 2: _maps[number][1].get_rid(), 3: _given[2]}
	_drawn[number] = GpuLists.new(meshes)
	_drawn[number].make(room, (_given[0] as Terrain3D).get_world_3d().scenario, shadows, maps, numbers(farm, _farmland.data, _given[1]), _given[3], COMPUTE.get_spirv())


## For how many of each mesh there is room in the town [param farm]: for none of what it has on no field. [param crops] are the ids of all.
static func room_of(farm: Dictionary, crops: Array) -> PackedInt32Array:
	var has := {}
	for field: Dictionary in farm.fields:
		has[field.grows] = true
	var room := PackedInt32Array()
	for i in MAX_CROPS * DETAILS.size():
		room.append(ROOM[i % DETAILS.size()] if i / DETAILS.size() < crops.size() and has.has(crops[i / DETAILS.size()]) else 0)
	return room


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
		var other := PlantField._linear(crop.colours[1])
		values.append_array([Vector4(crop.rows[0], crop.rows[1], crop.wavers, crop.edge), Vector4(crop.size[0], crop.size[1], high, crop.missing),
				PlantField._linear(crop.colours[0]), Vector4(other.x, other.y, other.z, crop.gives)])
	for some in room_of(farm, crops):
		values.append(Vector4(some, 0, 0, 0))
	for i in MAX_FIELDS:
		var field: Dictionary = farm.fields[i - 1] if i > 0 and i <= farm.fields.size() else {}
		var crop := crops.find(field.get("grows", ""))
		values.append(Vector4(crop, field.way, field.get("tall", 1.0), fposmod(i * 0.618, 1.0)) if crop >= 0 else Vector4(-1, 0, 1, 0))
	return values.to_byte_array()
