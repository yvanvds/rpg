class_name PlantField
extends Node
## The undergrowth of the woods, round the camera (#409; docs/design/world-building.md, "The undergrowth"): ferns, nettles and
## the flowers of the forest floor. Which plant grows where is data: [constant PATH]. Bushes and young trees are not in it: those are
## placed with the trees ([TreeField]).
##
## It is drawn as the grass is, and [GrassField], whose child it is, starts it, gives it its maps and has it filled: the GPU
## goes through the cells of three grids that lie still in the world (scenes/world/grass_tufts.glsl, "plants"), and lists what
## the camera sees. So the same plants stand there whenever one comes back. One walks through them, and pushes them aside.
##
## It needs the roof of the forest ([method cover]): that says where there is wood, and how light it is there.

const PATH := "res://data/world/undergrowth.json"
const MATERIAL := preload("res://assets/plants/plants.tres")
## Of each plant the mesh for near by; the lighter one is beside it.
const MESH := "res://assets/plants/%s.res"
const FAR_MESH := "res://assets/plants/%s_far.res"
## Every setting of a plant, with what it is when the file does not say. What each means is in
## docs/design/world-building.md, "The undergrowth".
const PLANT := {"each": 0.3, "cover": 0.3, "strays": 0.05, "field": 0, "patch": 0.0, "size": [0.7, 1.1], "damp": 0.0, "slope": 35.0,
	"over": [0.0, 1.0], "wood": [0.0, 1.0], "varies": 0.0, "seen": 1.0, "shadow": false, "colours": [[1.0, 1.0, 1.0], [1.0, 1.0, 1.0]]}
## Metres from cell to cell of each of the grids, and how far away the last plants of each stand, at most. A plant
## goes in the widest of which it needs no more than [constant FULL] of the cells.
const GRIDS := [[1.0, 110.0], [0.5, 60.0], [0.3, 64.0]]
const FULL := 0.5
## The player's graphics setting "lod" -> how far away a plant is gone and has its lighter mesh, how many of them there are, and
## whether they throw shadows.
const QUALITY := {
	"low": {"reach": 0.55, "finer": 0.6, "amount": 0.6, "shadows": false},
	"medium": {"reach": 1.0, "finer": 1.0, "amount": 1.0, "shadows": true},
	"high": {"reach": 1.2, "finer": 1.5, "amount": 1.0, "shadows": true},
	"ultra": {"reach": 1.4, "finer": 2.2, "amount": 1.0, "shadows": true},
}
## A plant is gone when it is so many times its size away, and has its lighter mesh from so many times on.
const FAR := 72.0
const FINE := 8.0
## In metres: one that is smaller goes as this one does.
const SMALLEST := 0.6
## As in the shader.
const MAX_PLANTS := 8
const MAX_GROUNDS := 32
## For how many of each mesh there is room, near by and farther away. What is over is left out.
const ROOM: Array[int] = [2500, 20000]

## What grows where, as [constant PATH] has it. It counts from the next [method start] on.
var data := read()

var _lists: GpuLists
var _meshes: Array[ArrayMesh] = []
var _grids: Array[PackedFloat32Array] = []
var _canopy: Texture2D
var _canopy_lies := Vector4.ZERO


func _init() -> void:
	name = "Undergrowth"
	for id: String in ids():
		_meshes.append(load(MESH % id))
		_meshes.append(load(FAR_MESH % id))
	_lists = GpuLists.new(_meshes)


func _exit_tree() -> void:
	stop()


static func read(path := PATH) -> Dictionary:
	var found: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return found if found is Dictionary else {}


## What is wrong with [param given] on the grounds of [param mix], a line for each; empty when it is all right.
static func problems(given: Dictionary, mix := GroundMix.read()) -> PackedStringArray:
	var found := PackedStringArray()
	var plants: Dictionary = given.get("plants", {})
	var full := PackedFloat32Array([0.0, 0.0, 0.0])
	for id: String in plants:
		GroundMix._check(plants[id], PLANT, "plant " + id, found)
		for path: String in [MESH % id, FAR_MESH % id]:
			if not ResourceLoader.exists(path):
				found.append("plant %s has no mesh: %s" % [id, path])
		var each: float = plants[id].get("each", PLANT.each)
		var grid := grid_of(each)
		full[grid] += each * GRIDS[grid][0] * GRIDS[grid][0]
	if plants.size() != MAX_PLANTS:
		found.append("there are %d plants, and the shader has lists for %d" % [plants.size(), MAX_PLANTS])
	for grid in GRIDS.size():
		if full[grid] > 1.0:
			found.append("there are more plants than there are cells for, one every %.2f m" % GRIDS[grid][0])
	for ground: String in given.get("grounds", {}):
		if not mix.painted.has(ground):
			found.append("no such ground: " + ground)
	return found


## The number of the grid in which a plant goes of which so many stand on [param each] square metre.
static func grid_of(each: float) -> int:
	for grid in GRIDS.size():
		if each * GRIDS[grid][0] * GRIDS[grid][0] <= FULL:
			return grid
	return GRIDS.size() - 1


## The plants, as the Undergrowth in grass_tufts.glsl. [param sizes] is how large each mesh is.
static func numbers(quality: String, sizes: PackedFloat32Array, canopy_lies: Vector4, given := read(), mix := GroundMix.read()) -> PackedByteArray:
	var how: Dictionary = QUALITY[quality]
	var values := PackedVector4Array([Vector4(FAR * how.reach, FINE * how.finer, how.amount, 0.0),
			Vector4(GRIDS[0][1] * how.reach, GRIDS[1][1] * how.reach, GRIDS[2][1] * how.reach, given.plants.size()), canopy_lies])
	for i in 2 * MAX_PLANTS:
		values.append(Vector4(sizes[i], ROOM[i % 2], given.plants.values()[i / 2].get("seen", PLANT.seen), 0))
	var on_grounds := PackedVector4Array()
	on_grounds.resize(MAX_GROUNDS)
	var ids: Array = mix.painted.keys()
	for ground: String in given.grounds:
		on_grounds[ids.find(ground)] = Vector4(given.grounds[ground], 0, 0, 0)
	values.append_array(on_grounds)
	var shape := 0
	for id: String in given.plants:
		var plant := PLANT.merged(given.plants[id], true)
		var one := _linear(plant.colours[0])
		var other := _linear(plant.colours[1])
		values.append_array([
			Vector4(plant.each, plant.strays, GroundMix.normal_above(plant.cover), plant.field),
			Vector4(plant.size[0], plant.size[1], plant.patch, grid_of(plant.each)),
			Vector4(plant.over[0], plant.over[1], plant.wood[0], plant.wood[1]),
			Vector4(plant.damp, tan(deg_to_rad(plant.slope)), plant.varies, shape),
			one, other,
		])
		shape += 2
	return values.to_byte_array()


static func _linear(of: Array) -> Vector4:
	# Above 1 as well: it is times the colour of the texture.
	return Vector4(pow(of[0], 2.2), pow(of[1], 2.2), pow(of[2], 2.2), 0.0)


## The roof of the forest, as [member TreeField.canopy] and [member TreeField.canopy_lies] have it.
func cover(canopy: Texture2D, lies: Vector4) -> void:
	_canopy = canopy
	_canopy_lies = lies


## Whether there is a roof, without which there are no plants.
func is_covered() -> bool:
	return _canopy != null


## Lists the plants on [param terrain] from now on, in the [param quality] of the player's setting; none without a roof. The rest is
## as [method GpuLists.make] has it.
func start(terrain: Terrain3D, quality: String, maps: Dictionary[int, RID], field_bytes: int, code: RDShaderSPIRV) -> void:
	stop()
	if _canopy == null or _meshes.is_empty():
		return
	var how: Dictionary = QUALITY[quality]
	var sizes := PackedFloat32Array()
	var room := PackedInt32Array()
	var shadows: Array[int] = []
	for i in _meshes.size():
		# Of both its meshes the same, or it would change its place among them.
		sizes.append(maxf(_meshes[i - i % 2].get_aabb().get_longest_axis_size(), SMALLEST))
		room.append(ROOM[i % 2])
		if how.shadows and data.plants[ids()[i / 2]].get("shadow", PLANT.shadow):
			shadows.append(i)
	_grids.clear()
	for grid: Array in GRIDS:
		_grids.append(PackedFloat32Array([grid[0], grid[1] * how.reach]))
	maps = maps.duplicate()
	maps[8] = _canopy.get_rid()
	_lists.make(room, terrain.get_world_3d().scenario, shadows, maps, numbers(quality, sizes, _canopy_lies, data), field_bytes, code)


func stop() -> void:
	_lists.free_all()


## Lists what is seen now. [param field] are the numbers that the grass has too, and [param feet] where those are that push it aside.
func fill(field: PackedByteArray, eye: Vector3, feet: Vector3, random_seed: int) -> void:
	if _lists.is_empty():
		return
	MATERIAL.set_shader_parameter(&"feet", feet)
	var grids: Array[PackedFloat32Array] = []
	for level in _grids.size():
		grids.append(GpuLists.grid(eye, _grids[level][0], _grids[level][1], level))
	_lists.fill(field, grids, random_seed)


## The ids of the plants, in the order of [method count] and [method drawn].
func ids() -> Array:
	return data.get("plants", {}).keys()


## How many were drawn in the last frame, of each mesh: of each plant the one near by and the one farther away. It waits for the
## GPU: for tools and tests.
func count() -> PackedInt32Array:
	return _lists.count()


## Where each stands that was drawn in the last frame, for each mesh: for tests.
func drawn() -> Array[Array]:
	var found: Array[Array] = []
	for of_mesh in _lists.drawn():
		var places := []
		for i in range(0, of_mesh.size(), GpuLists.NUMBERS):
			places.append(BrookStones.transform_of(of_mesh, i))
		found.append(places)
	return found
