class_name FarmThings
extends RockField
## What people put on the fields and between them (#496; docs/design/world-building.md, "The farmland"): the hurdles and the gates, the stiles and the bridges of the footpaths, haystacks,
## barns and a scarecrow. Where each stands is laid out by tools/worldgen/build_fields.py ([Farmland]); which model it is, and how it stands on the slope there, is worked out here.
##
## They are listed, drawn and solid as the rocks are. The models are those of tools/generate_farm_things.gd.

const THINGS := "res://assets/farm/%s.scn"
## Of what a thing is, its models.
const MODELS := {
	"hurdle": ["hurdle_a", "hurdle_b", "hurdle_c"], "gate": ["gate"], "gate_open": ["gate_open"], "stile": ["stile"], "plank": ["plank"], "bridge": ["bridge_a", "bridge_b"],
	"scarecrow": ["scarecrow"], "haystack": ["haystack"], "haycock": ["haycock_a", "haycock_b"], "barn": ["barn"], "trough": ["trough"],
}
## Metres that those are long which lie as the ground does from their one end to the other, and a piece of a bridge.
const LONG := {"hurdle": 2.05, "gate": 3.3, "gate_open": 3.3, "plank": 3.7, "stile": 2.4}
const PIECE := 2.4
## How far a bridge rises in its middle, against its length, and how high its ends are above the banks, in metres.
const RISES := 0.024
const ON_BANK := 0.07
## Metres that one stands in the ground, where that is uneven.
const SUNK := {"haystack": 0.12, "haycock": 0.06, "barn": 0.05, "trough": 0.05}
const CELL := 32.0

## Of each bridge its floor, from end to end.
var _bridges: Array[PackedVector3Array] = []


func _init() -> void:
	super()
	name = "FarmThings"


## What stands on the fields of [param farmland], or null if nothing does.
static func on_fields(farmland: Farmland) -> FarmThings:
	var field := FarmThings.new()
	# The model -> the square -> the numbers of each that stands there.
	var all := {}
	for farm in farmland.farms:
		for i in farm.things.size():
			field._put(farm, farm.things[i], i, all)
	if all.is_empty():
		field.free()
		return null
	var pieces := PackedFloat32Array()
	var table := PackedInt32Array()
	var kinds := all.keys()
	for kind in kinds.size():
		for square: Vector2i in all[kinds[kind]]:
			var some: PackedFloat32Array = all[kinds[kind]][square]
			var row := PackedInt32Array()
			row.resize(TreeField.ROW)
			row[0] = square.x
			row[1] = square.y
			row[2] = kind
			row[4] = pieces.size() / NUMBERS
			row[5] = some.size() / NUMBERS
			table.append_array(row)
			pieces.append_array(some)
	field._cell = CELL
	field.ground = farmland.ground
	field._read(kinds, table, pieces)
	return field


## Has the floors of the bridges be what is under somebody on them ([method GroundHeight.floor_under]), on [param terrain].
func bridge(terrain_: Terrain3D) -> void:
	var others := RootBridges.of(terrain_)
	if others == null:
		return
	for line in _bridges:
		var floor_ := Node3D.new()
		floor_.set_meta(RootBridges.FLOOR, line)
		others.put(floor_, Transform3D.IDENTITY)


## How high the ground of [param farm] is there, with what was dug.
static func height_at(farm: Dictionary, x: float, z: float) -> float:
	var image: Image = farm.ground_map
	var at: Vector2 = (Vector2(x - farm.map.x, z - farm.map.z) / farm.cell_of_ground).clamp(Vector2.ZERO, Vector2.ONE * (image.get_width() - 1.001))
	var cell := Vector2i(at.floor())
	var share := at - Vector2(cell)
	var upper := lerpf(image.get_pixelv(cell).r, image.get_pixelv(cell + Vector2i(1, 0)).r, share.x)
	return lerpf(upper, lerpf(image.get_pixelv(cell + Vector2i(0, 1)).r, image.get_pixelv(cell + Vector2i(1, 1)).r, share.x), share.y)


func _put(farm: Dictionary, thing: Dictionary, number: int, all: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([farm.id, number])
	var kind: String = thing.kind + ("_open" if thing.get("open", false) else "")
	var models: Array = MODELS[kind]
	var at := Vector3(thing.at[0], thing.at[1], thing.at[2])
	var way := Vector3(cos(thing.turn), 0, sin(thing.turn))
	if kind == "bridge":
		_span(thing.banks, at, way, thing.long, rng, all)
		return
	if LONG.has(kind):
		var half: float = thing.get("long", LONG[kind]) / 2.0
		var from := at - way * half
		var to := at + way * half
		from.y = height_at(farm, from.x, from.z)
		to.y = height_at(farm, to.x, to.z)
		if kind == "stile":
			# Its middle is on the ground too: on the bank of a hedge, or in a hollow, that is not halfway between its ends.
			var over := height_at(farm, at.x, at.z) - (from.y + to.y) / 2.0
			from.y += over
			to.y += over
		if rng.randf() < 0.5 and kind != "gate_open":
			# As well the other way round.
			var other := from
			from = to
			to = other
		_add(models[rng.randi() % models.size()], from, to, LONG[kind], rng, all)
		return
	var size: float = thing.get("size", 1.0)
	at.y -= SUNK.get(kind, 0.0) * size
	_list(models[rng.randi() % models.size()], Transform3D(Basis(way, Vector3.UP, way.cross(Vector3.UP)), at), size, 1.0, rng, all)


## A bridge of pieces, from the one bank to the other.
func _span(banks: Array, at: Vector3, way: Vector3, long: float, rng: RandomNumberGenerator, all: Dictionary) -> void:
	var count := maxi(roundi(long / PIECE), 1)
	var line := PackedVector3Array()
	for end in 2:
		var bank := at + way * long * (end - 0.5)
		bank.y = banks[end] + ON_BANK
		line.append(bank)
	var from := line[0]
	var to := line[1]
	line.clear()
	for i in count + 1:
		var t := float(i) / count
		line.append(from.lerp(to, t) + Vector3.UP * RISES * long * sin(PI * t))
	for i in count:
		_add(MODELS.bridge[(i + rng.randi() % 2) % 2], line[i], line[i + 1], PIECE, rng, all)
	_bridges.append(line)


## One that reaches from [param from] to [param to], of a model that is [param long] metres.
func _add(model: String, from: Vector3, to: Vector3, long: float, rng: RandomNumberGenerator, all: Dictionary) -> void:
	var ahead := (to - from).normalized()
	var aside := ahead.cross(Vector3.UP).normalized()
	var size := from.distance_to(to) / long
	_list(model, Transform3D(Basis(ahead, aside.cross(ahead), aside), (from + to) / 2.0), size, 1.0 / size, rng, all)


func _list(model: String, stands: Transform3D, size: float, high: float, rng: RandomNumberGenerator, all: Dictionary) -> void:
	var turned := stands.basis.get_rotation_quaternion()
	var square := Vector2i((Vector2(stands.origin.x, stands.origin.z) / CELL).floor())
	var of_model: Dictionary = all.get_or_add(model, {})
	var some: PackedFloat32Array = of_model.get(square, PackedFloat32Array())
	# How light, how mossy and how damp it is: some are old, and some of last winter.
	var old := rng.randf()
	some.append_array([stands.origin.x, stands.origin.y, stands.origin.z, size, turned.x, turned.y, turned.z, turned.w, high, lerpf(1.08, 0.78, old), lerpf(0.05, 0.62, old * old), 0.25])
	of_model[square] = some


## A plank is lower than a stone that one steps over, but it carries one.
func is_solid(piece: int) -> bool:
	return not _shapes[_number_of_kind(piece)].is_empty()


func _solid_within(_piece: int) -> float:
	return SOLID_WITHIN


func _scene_of(id: String) -> String:
	return THINGS % id
