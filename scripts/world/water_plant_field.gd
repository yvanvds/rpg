class_name WaterPlantField
extends Node
## The plants in and by slow water, round the camera (#418; docs/design/world-building.md, "The water plants"): reeds and bulrushes in the
## shallows, lilies on the water, and irises and starmallow on the banks. What grows along which kind of shore, and which of those are where, is data:
## [constant Shores.PATH].
##
## It is drawn as the undergrowth of the woods is ([PlantField]), and [GrassField], whose child it is, starts it, gives it its maps and has it
## filled: the GPU goes through the cells of grids that lie still in the world (scenes/world/grass_tufts.glsl, "water"), and lists what the camera
## sees. Beyond those, as far as a [ShoreMap] reaches, whole stands of reeds and bulrushes take over, for a lake is wide and one sees its other side.
## Nothing of it is solid: one wades and swims through.

const MATERIAL := preload("res://assets/plants/water_plants.tres")
## Of each plant the mesh for near by, the lighter one, and of some a whole stand.
const MESH := "res://assets/plants/%s.res"
const FAR_MESH := "res://assets/plants/%s_far.res"
const AFAR_MESH := "res://assets/plants/%s_afar.res"
## Every setting of a plant, with what it is when the file does not say. What each means is in
## docs/design/world-building.md, "The water plants".
const PLANT := {"size": [0.8, 1.1], "field": 0, "patch": 0.3, "current": 0.3, "slope": 30.0, "floats": false, "taller": 0.0, "edge": 1.0, "varies": 0.0, "shadow": false,
	"colours": [[1.0, 1.0, 1.0], [1.0, 1.0, 1.0]]}
## What a kind of shore says of a plant.
const ON_SHORE := {"each": 0.5, "cover": 0.3, "strays": 0.0, "depth": [0.0, 1.0], "larger": 1.0, "land": 0.0, "land_cover": 0.2}
## Metres from cell to cell of each of the grids, and how far away the last plants of each stand, at most; the last is that of the whole stands. A plant
## goes in the widest of which it needs no more than [constant FULL] of the cells.
const GRIDS := [[1.0, 165.0], [0.65, 120.0], [0.45, 60.0], [4.0, 470.0]]
const FULL := 0.9
## The player's graphics setting "lod" -> how far away a plant is gone and has its lighter mesh, how many of them there are, and
## whether they throw shadows. Not farther than [GrassMap] reaches.
const QUALITY := {
	"low": {"reach": 0.55, "finer": 0.6, "amount": 0.75, "shadows": false, "afar": 0.7},
	"medium": {"reach": 1.0, "finer": 1.0, "amount": 1.0, "shadows": true, "afar": 1.0},
	"high": {"reach": 1.0, "finer": 1.5, "amount": 1.0, "shadows": true, "afar": 1.0},
	"ultra": {"reach": 1.0, "finer": 2.2, "amount": 1.0, "shadows": true, "afar": 1.0},
}
## A plant is gone when it is so many times its size away, and has its lighter mesh from so many times on.
const FAR := 85.0
const FINE := 6.0
## In metres: one that is smaller goes as this one does.
const SMALLEST := 0.8
## As in the shader.
const MAX_PLANTS := 7
const SHAPES := 16
const MAX_SHORES := 16
const MAX_GROUNDS := 32
## For how many of each mesh there is room: near by, farther away, and of the whole stands. What is over is left out.
const ROOM: Array[int] = [2500, 24000, 12000]
## Milliseconds a frame for the map of what is far away, and at once after a jump.
const BUDGET := 0.7
const AT_ONCE := 250.0

## What grows where, as [constant Shores.PATH] has it. It counts from the next [method start] on.
var data := Shores.read()
## Where the stands are that are far away; null without water.
var map: ShoreMap

var _lists: GpuLists
var _meshes: Array[ArrayMesh] = []
## The number of the mesh of a stand of each plant, or -1.
var _stands := PackedInt32Array()
var _grids: Array[PackedFloat32Array] = []
var _wide: ImageTexture


func _init() -> void:
	name = "WaterPlants"
	for id: String in ids():
		_meshes.append(load(MESH % id))
		_meshes.append(load(FAR_MESH % id))
	for id: String in ids():
		var has_stand := ResourceLoader.exists(AFAR_MESH % id)
		_stands.append(_meshes.size() if has_stand else -1)
		if has_stand:
			_meshes.append(load(AFAR_MESH % id))
	_lists = GpuLists.new(_meshes)


func _exit_tree() -> void:
	stop()


## What is wrong with [param given] on the grounds of [param mix], a line for each; empty when it is all right.
static func problems(given: Dictionary, mix := GroundMix.read()) -> PackedStringArray:
	var found := Shores.problems(given)
	var plants: Dictionary = given.get("plants", {})
	var stands := 0
	for id: String in plants:
		GroundMix._check(plants[id], PLANT, "plant " + id, found)
		for path: String in [MESH % id, FAR_MESH % id]:
			if not ResourceLoader.exists(path):
				found.append("plant %s has no mesh: %s" % [id, path])
		stands += int(ResourceLoader.exists(AFAR_MESH % id))
	if plants.size() != MAX_PLANTS or 2 * plants.size() + stands != SHAPES:
		found.append("there are %d plants and %d stands, and the shader has lists for %d and %d" % [plants.size(), stands, MAX_PLANTS, SHAPES - 2 * MAX_PLANTS])
	var shores: Dictionary = given.get("shores", {})
	if shores.size() >= MAX_SHORES:
		found.append("there are %d kinds of shores, and there is room for %d" % [shores.size(), MAX_SHORES - 1])
	for shore: String in shores:
		for id: String in shores[shore]:
			GroundMix._check(shores[shore][id], ON_SHORE, "plant %s on %s" % [id, shore], found)
			if not plants.has(id):
				found.append("there is no plant %s on %s" % [id, shore])
				continue
			var grid := grid_of(id, given)
			# Where several want a cell, the first of the plants has it: so among dense reeds there are few lilies.
			if shores[shore][id].get("each", ON_SHORE.each) * GRIDS[grid][0] * GRIDS[grid][0] > 1.0:
				found.append("there are more plants than there are cells for, one every %.2f m: %s on %s" % [GRIDS[grid][0], id, shore])
	for ground: String in given.get("grounds", {}):
		if not mix.painted.has(ground):
			found.append("no such ground: " + ground)
	return found


## The number of the grid in which a plant goes: by the shore where it is densest.
static func grid_of(id: String, given: Dictionary) -> int:
	var each := 0.0
	for shore: Dictionary in given.get("shores", {}).values():
		each = maxf(each, shore.get(id, {"each": 0.0}).get("each", ON_SHORE.each))
	for grid in GRIDS.size() - 1:
		if each * GRIDS[grid][0] * GRIDS[grid][0] <= FULL:
			return grid
	return GRIDS.size() - 2


## The plants, as the WaterPlants in grass_tufts.glsl. [param sizes] is how large each mesh is, in [code]x[/code], and how high, and [param stands] the number of the
## mesh of a stand of each plant.
static func numbers(quality: String, sizes: PackedVector2Array, stands: PackedInt32Array, given := Shores.read(), mix := GroundMix.read()) -> PackedByteArray:
	var how: Dictionary = QUALITY[quality]
	var values := PackedVector4Array([Vector4(FAR * how.reach, FINE * how.finer, how.amount, ShoreMap.SPACING),
			Vector4(GRIDS[0][1] * how.reach, GRIDS[1][1] * how.reach, GRIDS[2][1] * how.reach, GRIDS[3][1] * how.afar)])
	for i in SHAPES:
		values.append(Vector4(sizes[i].x, _room_of(i), sizes[i].y, 0))
	var on_grounds := PackedVector4Array()
	on_grounds.resize(MAX_GROUNDS)
	var painted: Array = mix.painted.keys()
	for ground: String in given.grounds:
		on_grounds[painted.find(ground)] = Vector4(given.grounds[ground], 0, 0, 0)
	values.append_array(on_grounds)
	for number in MAX_SHORES:
		var shore: Dictionary = given.shores.values()[number - 1] if number > 0 and number <= given.shores.size() else {}
		for id: String in given.plants:
			var here := ON_SHORE.merged(shore.get(id, {"each": 0.0}), true)
			values.append(Vector4(here.each, here.strays, GroundMix.normal_above(here.cover), here.larger))
			values.append(Vector4(here.depth[0], here.depth[1], here.land, GroundMix.normal_above(here.land_cover)))
	for i in MAX_PLANTS:
		var id: String = given.plants.keys()[i]
		var plant := PLANT.merged(given.plants[id], true)
		var one := PlantField._linear(plant.colours[0])
		var other := PlantField._linear(plant.colours[1])
		values.append_array([
			Vector4(plant.size[0], plant.size[1], plant.patch, grid_of(id, given)),
			Vector4(plant.current, tan(deg_to_rad(plant.slope)), plant.varies, 2 * i),
			Vector4(one.x, one.y, one.z, plant.field),
			Vector4(other.x, other.y, other.z, stands[i]),
			Vector4(float(plant.floats), plant.taller, plant.edge, 0),
		])
	return values.to_byte_array()


static func _room_of(shape: int) -> int:
	return ROOM[2] if shape >= 2 * MAX_PLANTS else ROOM[shape % 2]


## Lists the plants on [param terrain] from now on, by the shores of [param near], in the [param quality] of the player's setting. The rest is
## as [method GpuLists.make] has it; [param waters] is the texture of [member GrassMap.waters].
func start(terrain: Terrain3D, near: GrassMap, waters: Texture2D, quality: String, maps: Dictionary[int, RID], field_bytes: int, code: RDShaderSPIRV) -> void:
	stop()
	if near.shores == null or _meshes.size() != SHAPES:
		return
	if map == null:
		map = ShoreMap.new(terrain, near.get_water(), near.shores, near.kept_free, near.kept_free_round, near.kept_open)
		_wide = ImageTexture.create_from_image(_wide_image())
	var how: Dictionary = QUALITY[quality]
	var sizes := PackedVector2Array()
	var room := PackedInt32Array()
	var shadows: Array[int] = []
	for i in _meshes.size():
		# Of both its meshes the same, or it would change its place among them.
		var box := _meshes[i - i % 2 if i < 2 * MAX_PLANTS else i].get_aabb()
		sizes.append(Vector2(maxf(maxf(box.size.x, box.end.y), SMALLEST), box.end.y))
		room.append(_room_of(i))
		if how.shadows and i < 2 * MAX_PLANTS and data.plants[ids()[i / 2]].get("shadow", PLANT.shadow):
			shadows.append(i)
	_grids.clear()
	for i in GRIDS.size():
		_grids.append(PackedFloat32Array([GRIDS[i][0], GRIDS[i][1] * (how.afar if i == GRIDS.size() - 1 else how.reach)]))
	maps = maps.duplicate()
	maps[8] = waters.get_rid()
	maps[9] = _wide.get_rid()
	_lists.make(room, terrain.get_world_3d().scenario, shadows, maps, numbers(quality, sizes, _stands, data), field_bytes, code)


func stop() -> void:
	_lists.free_all()


## Lists what is seen now, as [method PlantField.fill] does.
func fill(field: PackedByteArray, eye: Vector3, feet: Vector3, random_seed: int) -> void:
	if _lists.is_empty():
		return
	_look(eye, BUDGET)
	MATERIAL.set_shader_parameter(&"feet", feet)
	MATERIAL.set_shader_parameter(&"eye", eye)
	var grids: Array[PackedFloat32Array] = []
	for level in _grids.size():
		grids.append(GpuLists.grid(eye, _grids[level][0], _grids[level][1], level))
	_lists.fill(field, grids, random_seed)


## Has the most of what is far away there at once, round [param eye]: after a jump.
func snap(eye: Vector3) -> void:
	if map != null:
		_look(eye, AT_ONCE)


func _look(eye: Vector3, milliseconds: float) -> void:
	var moved := map.move_to(eye)
	if map.work(milliseconds) or moved:
		_wide.update(_wide_image())


func _wide_image() -> Image:
	return Image.create_from_data(ShoreMap.SIZE, ShoreMap.SIZE, false, Image.FORMAT_RGBAF, map.places.to_byte_array())


## The ids of the plants, in the order of [method count] and [method drawn].
func ids() -> Array:
	return data.get("plants", {}).keys()


## How many were drawn in the last frame, of each mesh: of each plant the one near by and the one farther away, and then the stands. It waits for the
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
