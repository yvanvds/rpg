class_name PlantField
extends Node
## The undergrowth of the woods, round the camera (#409; docs/design/world-building.md, "The undergrowth"): ferns, nettles and
## the flowers of the forest floor. Which plant grows where is data: [constant PATH], and for the parts of a forest (#424)
## [constant ForestParts.PATH]: in a part, and in a glade (#423), only those grow that it names. Bushes and young trees are not in it: those are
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
## What a part can say of a plant, each instead of what [constant PLANT] has, and "larger": how many times larger it is there.
const IN_PART := {"each": 0.3, "cover": 0.3, "strays": 0.05, "over": [0.0, 1.0], "wood": [0.0, 1.0], "larger": 1.0}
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
## For how many the shader has lists. There can be fewer: the lists of the others stay empty.
const MAX_PLANTS := 16
## The parts of all forests and their kinds of glades, with that of none.
const MAX_PARTS := 96
const MAX_GROUNDS := 32
## For how many of each mesh there is room, near by and farther away. What is over is left out.
const ROOM: Array[int] = [2500, 20000]

## What grows where, as [constant PATH] has it, and what the parts say of it, as [constant ForestParts.PATH]. They count from the next [method start] on.
var data := read()
var forests := ForestParts.read()

var _lists: GpuLists
var _meshes: Array[ArrayMesh] = []
var _grids: Array[PackedFloat32Array] = []
var _canopy: Texture2D
var _canopy_lies := Vector4.ZERO
var _parts: ForestParts


func _init() -> void:
	name = "Undergrowth"
	for id: String in ids():
		_meshes.append(load(MESH % id))
		_meshes.append(load(FAR_MESH % id))
	while not _meshes.is_empty() and _meshes.size() < 2 * MAX_PLANTS:
		_meshes.append(_meshes[0])
	_lists = GpuLists.new(_meshes)


func _exit_tree() -> void:
	stop()


static func read(path := PATH) -> Dictionary:
	var found: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return found if found is Dictionary else {}


## What is wrong with [param given] on the grounds of [param mix], a line for each; empty when it is all right.
static func problems(given: Dictionary, mix := GroundMix.read(), of_forests := {}) -> PackedStringArray:
	var found := PackedStringArray()
	var plants: Dictionary = given.get("plants", {})
	for id: String in plants:
		GroundMix._check(plants[id], PLANT, "plant " + id, found)
		for path: String in [MESH % id, FAR_MESH % id]:
			if not ResourceLoader.exists(path):
				found.append("plant %s has no mesh: %s" % [id, path])
	if plants.size() > MAX_PLANTS:
		found.append("there are %d plants, and the shader has lists for %d" % [plants.size(), MAX_PLANTS])
	_check_room(plants, {}, "", found)
	for forest: String in of_forests.get("forests", {}):
		var parts: Dictionary = of_forests.forests[forest].get("parts", {})
		var glades: Dictionary = of_forests.forests[forest].get("glades", {}).get("kinds", {})
		for part: String in parts.keys() + glades.keys():
			var what := " in %s of %s" % [part, forest]
			var named: Dictionary = (parts[part] if parts.has(part) else glades[part]).get("plants", {})
			for id: String in named:
				GroundMix._check(named[id], IN_PART, "plant %s%s" % [id, what], found)
				if not plants.has(id):
					found.append("there is no plant %s%s" % [id, what])
			_check_room(plants, named, what, found)
	for ground: String in given.get("grounds", {}):
		if not mix.painted.has(ground):
			found.append("no such ground: " + ground)
	return found


## Says when there are no cells for all those of [param plants] that stand at the thickest, or for those that a part names if it does.
static func _check_room(plants: Dictionary, named: Dictionary, what: String, found: PackedStringArray) -> void:
	var full := PackedFloat32Array([0.0, 0.0, 0.0])
	for id: String in plants:
		var nowhere: bool = plants[id].get("cover", PLANT.cover) <= 0.0 and plants[id].get("strays", PLANT.strays) <= 0.0
		if named.has(id) or what.is_empty() and not nowhere:
			var each: float = plants[id].get("each", PLANT.each)
			var grid := grid_of(each)
			full[grid] += named.get(id, {}).get("each", each) * GRIDS[grid][0] * GRIDS[grid][0]
	for grid in GRIDS.size():
		if full[grid] > 1.0:
			found.append("there are more plants than there are cells for, one every %.2f m%s" % [GRIDS[grid][0], what])


## The number of the grid in which a plant goes of which so many stand on [param each] square metre.
static func grid_of(each: float) -> int:
	for grid in GRIDS.size():
		if each * GRIDS[grid][0] * GRIDS[grid][0] <= FULL:
			return grid
	return GRIDS.size() - 1


## The plants, as the Undergrowth in grass_tufts.glsl. [param sizes] is how large each mesh is, and [param in_parts] has for each number of a part
## or a kind of glade what that says of the plants: the first where there is no part. The glades begin at [param glades_from]; in those a plant needs no trees round it.
static func numbers(quality: String, sizes: PackedFloat32Array, canopy_lies: Vector4, given := read(), mix := GroundMix.read(), in_parts: Array[Dictionary] = [], glades_from := MAX_PARTS) -> PackedByteArray:
	var how: Dictionary = QUALITY[quality]
	var values := PackedVector4Array([Vector4(FAR * how.reach, FINE * how.finer, how.amount, glades_from),
			Vector4(GRIDS[0][1] * how.reach, GRIDS[1][1] * how.reach, GRIDS[2][1] * how.reach, given.plants.size()), canopy_lies, Vector4(given.get("tones", 0.0), 0, 0, 0)])
	for i in 2 * MAX_PLANTS:
		values.append(Vector4(sizes[i], ROOM[i % 2], given.plants.values()[i / 2].get("seen", PLANT.seen), 0) if i / 2 < given.plants.size() else Vector4.ZERO)
	var on_grounds := PackedVector4Array()
	on_grounds.resize(MAX_GROUNDS)
	var ids: Array = mix.painted.keys()
	for ground: String in given.grounds:
		on_grounds[ids.find(ground)] = Vector4(given.grounds[ground], 0, 0, 0)
	values.append_array(on_grounds)
	for number in MAX_PARTS:
		for i in MAX_PLANTS:
			if i >= given.plants.size():
				values.append_array([Vector4.ZERO, Vector4.ZERO])
				continue
			var id: String = given.plants.keys()[i]
			var plant := PLANT.merged(given.plants[id], true)
			if number > 0 and number < in_parts.size():
				if not in_parts[number].has(id):
					plant.each = 0.0
				if number >= glades_from:
					# Under the open sky, unless the glade says otherwise.
					plant.over = PLANT.over
					plant.wood = PLANT.wood
				plant.merge(in_parts[number].get(id, {}), true)
			# One that stands nowhere takes no cells from the others.
			if plant.cover <= 0.0 and plant.strays <= 0.0:
				plant.each = 0.0
			values.append(Vector4(plant.each, plant.strays, GroundMix.normal_above(plant.cover), plant.get("larger", 1.0)))
			values.append(Vector4(plant.over[0], plant.over[1], plant.wood[0], plant.wood[1]))
	var shape := 0
	for id: String in given.plants:
		var plant := PLANT.merged(given.plants[id], true)
		var one := _linear(plant.colours[0])
		var other := _linear(plant.colours[1])
		values.append_array([
			Vector4(plant.size[0], plant.size[1], plant.patch, grid_of(plant.each)),
			Vector4(plant.damp, tan(deg_to_rad(plant.slope)), plant.varies, shape),
			Vector4(one.x, one.y, one.z, plant.field), other,
		])
		shape += 2
	for i in MAX_PLANTS - given.plants.size():
		values.append_array([Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO])
	return values.to_byte_array()


static func _linear(of: Array) -> Vector4:
	# Above 1 as well: it is times the colour of the texture.
	return Vector4(pow(of[0], 2.2), pow(of[1], 2.2), pow(of[2], 2.2), 0.0)


## The roof of the forest, as [member TreeField.canopy] and [member TreeField.canopy_lies] have it, and its parts, if it has any.
func cover(canopy: Texture2D, lies: Vector4, parts: ForestParts = null) -> void:
	_canopy = canopy
	_canopy_lies = lies
	_parts = parts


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
		if i >= 2 * data.plants.size():
			sizes.append(0.0)
			room.append(1)
			continue
		# Of both its meshes the same, or it would change its place among them.
		sizes.append(maxf(_meshes[i - i % 2].get_aabb().get_longest_axis_size(), SMALLEST))
		room.append(ROOM[i % 2])
		if how.shadows and data.plants[ids()[i / 2]].get("shadow", PLANT.shadow):
			shadows.append(i)
	_grids.clear()
	for grid: Array in GRIDS:
		_grids.append(PackedFloat32Array([grid[0], grid[1] * how.reach]))
	var in_parts: Array[Dictionary] = [{}]
	for number in range(1, _parts.count_all() + 1 if _parts != null else 1):
		in_parts.append(_parts.settings_of(number, forests).get("plants", {}))
	maps = maps.duplicate()
	maps[8] = _canopy.get_rid()
	_lists.make(room, terrain.get_world_3d().scenario, shadows, maps, numbers(quality, sizes, _canopy_lies, data, GroundMix.read(), in_parts,
			_parts.count() + 1 if _parts != null else MAX_PARTS), field_bytes, code)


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
	return _lists.count().slice(0, 2 * ids().size())


## Where each stands that was drawn in the last frame, for each mesh: for tests.
func drawn() -> Array[Array]:
	var found: Array[Array] = []
	for of_mesh: PackedFloat32Array in _lists.drawn().slice(0, 2 * ids().size()):
		var places := []
		for i in range(0, of_mesh.size(), GpuLists.NUMBERS):
			places.append(BrookStones.transform_of(of_mesh, i))
		found.append(places)
	return found
