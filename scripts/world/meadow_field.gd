class_name MeadowField
extends Node
## The flowers of the open land, round the camera (#416; docs/design/world-building.md, "The meadows"). Which grows where is data, [constant Meadows.PATH]: the
## land is laid out in parts ([Meadows]), and in each only those grow that it names, in drifts.
##
## It is drawn as [PlantField] is, and [GrassField], whose child it is, starts it, gives it its maps and has it filled: the GPU goes through the cells of three
## grids that lie still in the world (scenes/world/grass_tufts.glsl, "meadow"), and lists what the camera sees. One walks through them, and pushes them aside.
## The bushes are placed beforehand, and drawn by a [TreeField].

const MATERIAL := PlantField.MATERIAL
## Every setting of a flower, with what it is when the file does not say. What each means is in docs/design/world-building.md, "The meadows".
const FLOWER := {"each": 1.0, "cover": 0.3, "strays": 0.03, "field": 0, "patch": 0.5, "size": [0.75, 1.15], "damp": 0.0, "slope": 34.0, "varies": 0.2, "seen": 1.6,
	"shadow": false, "road": [0.0, 0.0], "colours": [[1.0, 1.0, 1.0], [1.0, 1.0, 1.0]]}
## What a part can say of a flower, each instead of what [constant FLOWER] has; how many times larger it is there; and how much of it grows on ground that bears nothing else.
const IN_PART := {"each": 1.0, "cover": 0.3, "strays": 0.03, "larger": 1.0, "bare_too": 0.0}
## As [constant PlantField.GRIDS], but out here one sees farther.
const GRIDS := [[1.0, 170.0], [0.5, 150.0], [0.3, 110.0]]
## For how many the shader has lists. There can be fewer: the lists of the others stay empty.
const MAX_FLOWERS := 24
## How many of them one part can have.
const IN_ONE_PART := 8
## For how many of each mesh there is room, near by and farther away. What is over is left out.
const ROOM: Array[int] = [3500, 26000]

## What grows where, as [constant Meadows.PATH] has it. It counts from the next [method start] on.
var data := Meadows.read()
## False for none, for tools that measure what they cost.
var shown := true

var _lists: GpuLists
var _meshes: Array[ArrayMesh] = []
var _grids: Array[PackedFloat32Array] = []
var _meadows: Meadows
var _canopy: Texture2D
var _canopy_lies := Vector4.ZERO


func _init() -> void:
	name = "Meadows"
	for id: String in ids():
		_meshes.append(load(PlantField.MESH % id))
		_meshes.append(load(PlantField.FAR_MESH % id))
	while not _meshes.is_empty() and _meshes.size() < 2 * MAX_FLOWERS:
		_meshes.append(_meshes[0])
	_lists = GpuLists.new(_meshes)


func _exit_tree() -> void:
	stop()


## What is wrong with [param given] on the grounds of [param mix], a line for each; empty when it is all right. tools/worldgen/meadows.py looks at the rest of it.
static func problems(given: Dictionary, mix := GroundMix.read()) -> PackedStringArray:
	var found := PackedStringArray()
	var flowers: Dictionary = given.get("flowers", {})
	for id: String in flowers:
		GroundMix._check(flowers[id], FLOWER, "flower " + id, found)
		for path: String in [PlantField.MESH % id, PlantField.FAR_MESH % id]:
			if not ResourceLoader.exists(path):
				found.append("flower %s has no mesh: %s" % [id, path])
	if flowers.size() > MAX_FLOWERS:
		found.append("there are %d flowers, and the shader has lists for %d" % [flowers.size(), MAX_FLOWERS])
	for region: String in given.get("regions", {}):
		var about: Dictionary = given.regions[region]
		for part: String in about.get("parts", {}):
			var what := " in %s of %s" % [part, region]
			var named: Dictionary = about.get("everywhere", {}).duplicate()
			named.merge(about.parts[part].get("flowers", {}), true)
			if named.size() > IN_ONE_PART:
				found.append("there are more than %d flowers%s" % [IN_ONE_PART, what])
			for colour: String in about.parts[part].get("small", about.get("small", {})):
				if colour != "much" and colour not in Meadows.SMALL:
					found.append("the small flowers%s can't be %s" % [what, colour])
			var full := PackedFloat32Array([0.0, 0.0, 0.0])
			for id: String in named:
				if not flowers.has(id):
					found.append("there is no flower %s%s" % [id, what])
					continue
				GroundMix._check(named[id], IN_PART, "flower %s%s" % [id, what], found)
				var grid := PlantField.grid_of(flowers[id].get("each", FLOWER.each))
				full[grid] += named[id].get("each", flowers[id].get("each", FLOWER.each)) * GRIDS[grid][0] * GRIDS[grid][0]
			for grid in GRIDS.size():
				if full[grid] > 1.0:
					found.append("there are more flowers than there are cells for, one every %.2f m%s" % [GRIDS[grid][0], what])
	for ground: String in given.get("grounds", {}):
		if not mix.painted.has(ground):
			found.append("no such ground: " + ground)
	return found


## The flowers, as the Undergrowth of the version "meadow" in grass_tufts.glsl. [param sizes] is how large each mesh is, and [param in_parts] has for each number
## of a part what that says of the flowers, and whether it has a "sharp" edge: the first, where there is no part, has nothing.
static func numbers(quality: String, sizes: PackedFloat32Array, canopy_lies: Vector4, given: Dictionary, mix: Dictionary, in_parts: Array[Dictionary]) -> PackedByteArray:
	var how: Dictionary = PlantField.QUALITY[quality]
	var flowers: Dictionary = given.flowers
	var keys: Array = flowers.keys()
	var values := PackedVector4Array([Vector4(PlantField.FAR * how.reach, PlantField.FINE * how.finer, how.amount, 0),
			Vector4(GRIDS[0][1] * how.reach, GRIDS[1][1] * how.reach, GRIDS[2][1] * how.reach, flowers.size()), canopy_lies, Vector4(given.get("tones", 0.0), 0, 0, 0)])
	for i in 2 * MAX_FLOWERS:
		values.append(Vector4(sizes[i], ROOM[i % 2], flowers[keys[i / 2]].get("seen", FLOWER.seen), 0) if i / 2 < keys.size() else Vector4.ZERO)
	var on_grounds := PackedVector4Array()
	on_grounds.resize(PlantField.MAX_GROUNDS)
	var ids_of_grounds: Array = mix.painted.keys()
	for ground: String in given.grounds:
		on_grounds[ids_of_grounds.find(ground)] = Vector4(given.grounds[ground], 0, 0, 0)
	values.append_array(on_grounds)
	for number in Meadows.MAX_PARTS:
		var part: Dictionary = in_parts[number] if number < in_parts.size() else {}
		var named: Dictionary = part.get("flowers", {})
		for i in IN_ONE_PART:
			if i >= named.size() or not flowers.has(named.keys()[i]):
				values.append_array([Vector4.ZERO, Vector4(-1, float(part.get("sharp", false)), 0, 0)])
				continue
			var id: String = named.keys()[i]
			var here := FLOWER.merged(IN_PART, true).merged(flowers[id], true).merged(named[id], true)
			values.append(Vector4(here.each if here.cover > 0.0 or here.strays > 0.0 else 0.0, here.strays, GroundMix.normal_above(here.cover), here.larger))
			values.append(Vector4(keys.find(id), float(part.get("sharp", false)), here.bare_too, 0))
	for i in MAX_FLOWERS:
		if i >= keys.size():
			values.append_array([Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO])
			continue
		var flower := FLOWER.merged(flowers[keys[i]], true)
		var one := PlantField._linear(flower.colours[0])
		values.append_array([
			Vector4(flower.size[0], flower.size[1], flower.patch, PlantField.grid_of(flower.each)),
			Vector4(flower.damp, tan(deg_to_rad(flower.slope)), flower.varies, 2 * i),
			Vector4(one.x, one.y, one.z, flower.field), PlantField._linear(flower.colours[1]),
			Vector4(flower.road[0], flower.road[1], 0, 0),
		])
	return values.to_byte_array()


## The parts that say what grows where, and the roof of the forest, under which there is less of it: as [method PlantField.cover] has that, or null.
func lay_out(meadows: Meadows, canopy: Texture2D = null, lies := Vector4.ZERO) -> void:
	_meadows = meadows
	_canopy = canopy if canopy != null else ImageTexture.create_from_image(Image.create_empty(4, 4, false, Image.FORMAT_RGH))
	_canopy_lies = lies


## Lists the flowers on [param terrain] from now on; none without parts. The rest is as [method PlantField.start] has it.
func start(terrain: Terrain3D, quality: String, maps: Dictionary[int, RID], field_bytes: int, code: RDShaderSPIRV) -> void:
	stop()
	if _meadows == null or _meshes.is_empty():
		return
	var how: Dictionary = PlantField.QUALITY[quality]
	var sizes := PackedFloat32Array()
	var room := PackedInt32Array()
	var shadows: Array[int] = []
	for i in _meshes.size():
		if i >= 2 * ids().size():
			sizes.append(0.0)
			room.append(1)
			continue
		sizes.append(maxf(_meshes[i - i % 2].get_aabb().get_longest_axis_size(), PlantField.SMALLEST))
		room.append(ROOM[i % 2])
		if how.shadows and i % 2 == 0 and data.flowers[ids()[i / 2]].get("shadow", FLOWER.shadow):
			shadows.append(i)
	_grids.clear()
	for grid: Array in GRIDS:
		_grids.append(PackedFloat32Array([grid[0], grid[1] * how.reach]))
	var in_parts: Array[Dictionary] = [{}]
	for number in range(1, _meadows.count() + 1):
		in_parts.append(_meadows.settings_of(number, data).merged({"sharp": _meadows.is_by_hand(number, data)}))
	maps = maps.duplicate()
	maps[8] = _canopy.get_rid()
	_lists.make(room, terrain.get_world_3d().scenario, shadows, maps, numbers(quality, sizes, _canopy_lies, data, GroundMix.read(), in_parts), field_bytes, code)


func stop() -> void:
	_lists.free_all()


## As [method PlantField.fill], which pushes them aside too.
func fill(field: PackedByteArray, eye: Vector3, feet: Vector3, random_seed: int) -> void:
	if _lists.is_empty():
		return
	MATERIAL.set_shader_parameter(&"feet", feet)
	var grids: Array[PackedFloat32Array] = []
	for level in _grids.size() if shown else 0:
		# Not farther than the map reaches.
		grids.append(GpuLists.grid(eye, _grids[level][0], minf(_grids[level][1], 172.0), level))
	_lists.fill(field, grids, random_seed)


## The ids of the flowers, in the order of [method count] and [method drawn].
func ids() -> Array:
	return data.get("flowers", {}).keys()


## As [method PlantField.count].
func count() -> PackedInt32Array:
	return _lists.count().slice(0, 2 * ids().size())


## As [method PlantField.drawn].
func drawn() -> Array[Array]:
	var found: Array[Array] = []
	for of_mesh: PackedFloat32Array in _lists.drawn().slice(0, 2 * ids().size()):
		var places := []
		for i in range(0, of_mesh.size(), GpuLists.NUMBERS):
			places.append(BrookStones.transform_of(of_mesh, i))
		found.append(places)
	return found
