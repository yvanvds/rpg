class_name StrewnField
extends Node
## What lies on the ground of the open world, round the camera (#337; docs/design/world-building.md, "What lies on the
## ground"): shells, driftwood and weed along the high-water line of the beach and the shingle coast, and pebbles.
## What lies on which ground, how much, how large and where is data: [constant PATH].
##
## It is drawn as the grass is, and [GrassField], whose child it is, starts it, gives it its maps and has it filled: the GPU
## goes through the cells of three grids that lie still in the world (scenes/world/grass_tufts.glsl, "strewn"), and lists what the
## camera sees. So the same things lie there whenever one comes back. They are small and one walks over them: nothing of it is solid.

const PATH := "res://data/world/strewn.json"
const SHADER := preload("res://scenes/world/strewn.gdshader")
## Every setting of a kind of thing, with what it is when the file does not say. What each means is in
## docs/design/world-building.md, "What lies on the ground".
const THING := {"shape": "", "each": 1.0, "cover": 0.3, "strays": 0.05, "field": 0.0, "size": [0.05, 0.1], "flat": [1.0, 1.0], "sink": [0.1, 0.3],
	"tilt": 0.1, "along": 0.0, "flips": 0.0, "colours": [[1.0, 1.0, 1.0], [1.0, 1.0, 1.0]], "dusty": 0.3, "stones": 0.0,
	"slope": 35.0, "line": [0.0, 1.0, 0.0], "up_to": 0.0}
## Metres from cell to cell of each of the grids, and how far away the last things of each lie, at most. A kind
## goes in the widest of which it needs no more than [constant FULL] of the cells.
const GRIDS := [[1.6, 125.0], [0.4, 50.0], [0.16, 18.0]]
const FULL := 0.6
## The player's graphics setting "lod" -> how far away a thing is gone, against its size, how many of
## them there are, and whether they throw shadows.
const QUALITY := {
	"low": {"reach": 0.6, "amount": 0.5, "shadows": false},
	"medium": {"reach": 1.0, "amount": 1.0, "shadows": true},
	"high": {"reach": 1.25, "amount": 1.2, "shadows": true},
	"ultra": {"reach": 1.4, "amount": 1.35, "shadows": true},
}
## A thing is gone when it is so many times its size away: about 3 pixels then.
const FAR := 330.0
## As in the shader.
const MAX_THINGS := 48
## Four numbers so many times for each thing.
const THING_SIZE := 8
## For how many of each shape there is room, on Medium. What is over is left out.
const ROOM: Array[int] = [4000, 4000, 1500, 1000, 1000, 3000, 8000]

var _material := ShaderMaterial.new()
var _lists: GpuLists
var _meshes: Array[ArrayMesh] = []
var _grids: Array[PackedFloat32Array] = []


func _init() -> void:
	name = "Strewn"
	_material.shader = SHADER
	_meshes = StrewnMeshes.all()
	for mesh in _meshes:
		mesh.surface_set_material(0, _material)
	_lists = GpuLists.new(_meshes)


func _exit_tree() -> void:
	stop()


static func read(path := PATH) -> Dictionary:
	var found: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return found if found is Dictionary else {}


## What is wrong with [param strewn] on the grounds of [param mix], a line for each; empty when it is all right. There must be
## cells enough for the amounts of Medium: on High and Ultra, which have more, the last kinds of a ground come short where all lie thickest.
static func problems(strewn: Dictionary, mix := GroundMix.read()) -> PackedStringArray:
	var found := PackedStringArray()
	var things: Dictionary = strewn.get("things", {})
	for id: String in things:
		GroundMix._check(things[id], THING, "thing " + id, found)
		if not StrewnMeshes.SHAPES.has(things[id].get("shape", "")):
			found.append("thing %s has no known shape: \"%s\"" % [id, things[id].get("shape", "")])
	var count := 0
	for ground: String in strewn.get("grounds", {}):
		if not mix.painted.has(ground):
			found.append("no such ground: " + ground)
		var full := PackedFloat32Array([0.0, 0.0, 0.0])
		for id: String in strewn.grounds[ground]:
			count += 1
			if not things.has(id):
				found.append("on %s lies something unknown: \"%s\"" % [ground, id])
				continue
			var each: float = things[id].get("each", THING.each)
			var grid := grid_of(things[id].get("each", THING.each))
			full[grid] += each * GRIDS[grid][0] * GRIDS[grid][0]
		for grid in GRIDS.size():
			if full[grid] > 1.0:
				found.append("on %s lies more than there are cells for, one every %.2f m" % [ground, GRIDS[grid][0]])
	if count > MAX_THINGS:
		found.append("there are %d things on all the grounds together, and can be %d" % [count, MAX_THINGS])
	return found


## The number of the grid in which a kind goes of which so many lie [param each] square metre.
static func grid_of(each: float) -> int:
	for grid in GRIDS.size():
		if each * GRIDS[grid][0] * GRIDS[grid][0] <= FULL:
			return grid
	return GRIDS.size() - 1


## What lies on the grounds, as the Strewn in grass_tufts.glsl. [param heights] is how high each mesh is.
static func numbers(quality: String, sea_level: float, heights: PackedFloat32Array, room: PackedInt32Array, strewn := read(), mix := GroundMix.read(),
		assets: Terrain3DAssets = load(GroundMix.TEXTURES)) -> PackedByteArray:
	var textures := GroundMix._names(assets)
	var how: Dictionary = QUALITY[quality]
	var values := PackedVector4Array([Vector4(sea_level, FAR * how.reach, how.amount, 0.0),
			Vector4(GRIDS[0][1], GRIDS[1][1], GRIDS[2][1], 0.0) * minf(how.reach, 1.25)])
	var meshes := PackedVector4Array()
	for i in StrewnMeshes.COUNT:
		meshes.append(Vector4(heights[i], room[i], 0, 0))
	var grounds := PackedVector4Array()
	grounds.resize(GroundMix.MAX_PAINTED)
	var things := PackedVector4Array()
	var ids: Array = mix.painted.keys()
	for i in ids.size():
		var on_it: Array = strewn.get("grounds", {}).get(ids[i], [])
		var family: Dictionary = mix.families[mix.painted[ids[i]].family]
		grounds[i] = Vector4(things.size() / THING_SIZE, on_it.size(), textures[family.layers[0].texture], 0)
		for id: String in on_it:
			var thing := THING.merged(strewn.things[id], true)
			var shape: Array = StrewnMeshes.SHAPES[thing.shape]
			var one := Color(thing.colours[0][0], thing.colours[0][1], thing.colours[0][2]).srgb_to_linear()
			var other := Color(thing.colours[1][0], thing.colours[1][1], thing.colours[1][2]).srgb_to_linear()
			things.append_array([
				Vector4(thing.each, thing.strays, GroundMix.normal_above(thing.cover), thing.field),
				Vector4(thing.size[0], thing.size[1], thing.flat[0], thing.flat[1]),
				Vector4(thing.sink[0], thing.sink[1], thing.tilt, thing.along),
				Vector4(one.r, one.g, one.b, shape[0]),
				Vector4(other.r, other.g, other.b, shape[1]),
				Vector4(thing.stones, tan(deg_to_rad(thing.slope)), 0, 0),
				Vector4(thing.line[0], thing.line[1], thing.line[2], thing.up_to),
				Vector4(grid_of(thing.each), thing.flips, thing.dusty, 0),
			])
	things.resize(MAX_THINGS * THING_SIZE)
	return (values + meshes + grounds + things).to_byte_array()


## Lists what lies on [param terrain] from now on, in the [param quality] of the player's setting. The rest is as [method GpuLists.make] has it.
func start(terrain: Terrain3D, sea_level: float, quality: String, maps: Dictionary[int, RID], field_bytes: int, code: RDShaderSPIRV) -> void:
	stop()
	var how: Dictionary = QUALITY[quality]
	var heights := PackedFloat32Array()
	var room := PackedInt32Array()
	for i in _meshes.size():
		heights.append(_meshes[i].get_aabb().size.y)
		room.append(int(ROOM[i] * how.amount * maxf(how.reach, 1.0)))
	_grids.clear()
	for grid: Array in GRIDS:
		_grids.append(PackedFloat32Array([grid[0], grid[1] * minf(how.reach, 1.25)]))
	_material.set_shader_parameter("ground_albedo", terrain.assets.get_albedo_array_rid())
	_material.set_shader_parameter("variation", terrain.material.get(&"_shader_parameters").variation)
	var shadows: Array[int] = []
	if how.shadows:
		shadows = StrewnMeshes.SHADOWS
	_lists.make(room, terrain.get_world_3d().scenario, shadows, maps, numbers(quality, sea_level, heights, room), field_bytes, code)


func stop() -> void:
	_lists.free_all()


## Lists what is seen now. [param field] are the numbers that the grass has too.
func fill(field: PackedByteArray, eye: Vector3, random_seed: int) -> void:
	var grids: Array[PackedFloat32Array] = []
	for level in _grids.size():
		grids.append(GpuLists.grid(eye, _grids[level][0], _grids[level][1], level))
	_lists.fill(field, grids, random_seed)


## How many were drawn in the last frame, of each mesh. It waits for the GPU: for tools and tests.
func count() -> PackedInt32Array:
	return _lists.count()


## Where each lies that was drawn in the last frame, for each mesh: for tests.
func drawn() -> Array[Array]:
	var found: Array[Array] = []
	for of_mesh in _lists.drawn():
		var places := []
		for i in range(0, of_mesh.size(), GpuLists.NUMBERS):
			places.append(BrookStones.transform_of(of_mesh, i))
		found.append(places)
	return found
