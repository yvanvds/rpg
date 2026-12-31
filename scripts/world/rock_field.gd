class_name RockField
extends FallenField
## The rocks of the continent outside the forests (#417; docs/design/world-building.md, "The rocks"), from stones to the size of a house, which
## tools/worldgen/build_rocks.py laid by data/world/rocks.json.
##
## The GPU lists what is seen of them, as for [FallenField]. A large one goes farther before it has less detail, and is seen from much farther away; an arch from
## more than a kilometre. Each is solid as its nearest mesh is, but for the stones that one steps over.
##
## [method open], then add it, then [method begin_for]. GraphicsApplier sets [member quality].

## The group of these nodes, for GraphicsApplier.
const GROUP := &"rocks"
const ROCKS := "res://assets/rocks/%s.scn"
## How far away a rock of a metre from its middle to its end is gone, in metres, on Medium; a larger one goes farther, but never farther than the last.
const ROCK_GONE := 105.0
const ROCK_GONE_LAST := 2800.0
## As [member FallenField._large].
const LARGE := 3.4
## The most of a kind in one list: more than can be near enough to be seen.
const ROOM := 6000
## One whose top is lower than this above the ground is stepped over, in metres.
const STEPPED_OVER := 0.16
## A rock that reaches so many metres from its place is looked for apart from the others, in squares so many metres wide.
const FAR_REACHING := 7.0
const FAR_CELL := 128.0
## Metres from the walker up to which a small one is solid, and how small that is, in metres.
const SMALL_SOLID_WITHIN := 7.0
const SMALL := 0.8
## Plants stay away from one that is wider than this to each side, in metres.
const KEEPS_FREE := 0.7

## The ground that they were placed on.
var ground := ""
## What can be seen from afar, put there by hand: each has an "id", a "name", a "from" [x, z] from where one sees it, and a "look", the compass degrees that it is in from there.
var landmarks: Array = []
## Who can bump against them, or null.
var walker: Node3D

## What the colour of the ground's rock is multiplied with, half of it, as scenes/world/ground.gdshader has it, and where that map lies: x, z, and 1 / metres across.
var tones: ImageTexture
var tones_lie := Vector4.ZERO

var _camera: Camera3D
var _sun: DirectionalLight3D
## The square, [constant FAR_CELL] wide -> the pieces that reach far and have their place in it, and how far the farthest reaches.
var _far: Dictionary[Vector2i, PackedInt32Array] = {}
var _far_reach := 0.0


func _init() -> void:
	super()
	name = "Rocks"
	add_to_group(GROUP)
	_room = ROOM
	_large = LARGE
	# After whatever moves the camera.
	process_priority = 1000


## The scene of the kind [param id]: the mossy ones are those of the woods.
static func scene_of(id: String) -> String:
	return ROCKS % id if ResourceLoader.exists(ROCKS % id) else PIECES % id


## The rocks that are built in the folder [param world], or null if there are none.
static func open(world: String) -> RockField:
	var field := RockField.new()
	var facts := field._open(world.path_join("rocks/rocks"))
	if facts.is_empty():
		field.free()
		return null
	var lies: Dictionary = facts.tones
	var colours := FileAccess.get_file_as_bytes(world.path_join("rocks/tones.bin"))
	if colours.size() != 3 * int(lies.count) ** 2:
		field.free()
		return null
	field.tones = ImageTexture.create_from_image(Image.create_from_data(int(lies.count), int(lies.count), false, Image.FORMAT_RGB8, colours))
	field.tones_lie = Vector4(lies.x, lies.z, 1.0 / (lies.cell * lies.count), 1.0 / (lies.cell * lies.count))
	return field


## Reads what is in the files [param path].json and .bin, and returns what the first says; empty if there is nothing.
func _open(path: String) -> Dictionary:
	var facts: Variant = JSON.parse_string(FileAccess.get_file_as_string(path + ".json")) if FileAccess.file_exists(path + ".json") else null
	if not facts is Dictionary or int(facts.count) == 0:
		return {}
	var bytes := FileAccess.get_file_as_bytes(path + ".bin")
	var table_bytes := 4 * int(facts.squares) * TreeField.ROW
	if bytes.size() != table_bytes + 4 * int(facts.count) * NUMBERS:
		return {}
	ground = facts.ground
	landmarks = facts.landmarks
	_cell = facts.cell
	_read(facts.kinds, bytes.slice(0, table_bytes).to_int32_array(), bytes.slice(table_bytes).to_float32_array())
	return facts


## Draws them for [param camera], with shadows from [param sun], and has them solid round [param who].
func begin_for(camera: Camera3D, sun: DirectionalLight3D, who: Node3D) -> void:
	_camera = camera
	_sun = sun
	walker = who
	if who != null:
		# Before the walker's own step.
		process_physics_priority = who.process_physics_priority - 1
	begin()
	_tint_ground(true)


func _exit_tree() -> void:
	super()
	_tint_ground(false)


## Has the ground's own rock be of the colour of the rocks that lie on it, or no longer.
func _tint_ground(tints: bool) -> void:
	if tones == null:
		return
	if tints:
		RenderingServer.global_shader_parameter_set(&"rock_tones", tones)
	RenderingServer.global_shader_parameter_set(&"rock_tones_lie", tones_lie if tints else Vector4.ZERO)


## The camera that sees them.
func set_camera(camera: Camera3D) -> void:
	_camera = camera


func _process(_delta: float) -> void:
	if not _lists.is_empty() and is_instance_valid(_camera) and _camera.is_inside_tree():
		fill(TreeField.seen_by(_camera, _sun, quality, terrain), _camera.global_position, TreeField.shadows_end(_sun))


func _physics_process(_delta: float) -> void:
	if is_instance_valid(walker):
		solidify_near(walker.global_position, TreeField.SOLID_A_STEP)


func _scene_of(id: String) -> String:
	return scene_of(id)


func _gone(kind: int) -> float:
	return minf(ROCK_GONE * _reaches[kind], ROCK_GONE_LAST)


func _load() -> void:
	if not _levels.is_empty():
		return
	super()
	for kind in _kinds.size():
		var reach := _middles[kind].length() + _reaches[kind]
		if reach * _largest[kind] <= FAR_REACHING:
			continue
		for piece in range(_ranges[kind].x, _ranges[kind].x + _ranges[kind].y):
			var far := reach * _pieces[piece * NUMBERS + 3]
			if far > FAR_REACHING:
				var square := Vector2i((Vector2(_pieces[piece * NUMBERS], _pieces[piece * NUMBERS + 2]) / FAR_CELL).floor())
				if square not in _far:
					_far[square] = PackedInt32Array()
				_far[square].append(piece)
				_far_reach = maxf(_far_reach, far)


func _reaching(place: Vector3, reach: float) -> PackedInt32Array:
	var found := near(place, reach + FAR_REACHING)
	var here := Vector2(place.x, place.z)
	var all := Vector2.ONE * (reach + _far_reach)
	var first := Vector2i(((here - all) / FAR_CELL).floor())
	var last := Vector2i(((here + all) / FAR_CELL).floor())
	for row in range(first.y, last.y + 1):
		for column in range(first.x, last.x + 1):
			for piece: int in _far.get(Vector2i(column, row), PackedInt32Array()):
				if here.distance_to(Vector2(_pieces[piece * NUMBERS], _pieces[piece * NUMBERS + 2])) >= reach + FAR_REACHING and _away(piece, here) < reach:
					found.append(piece)
	return found


## Whether one can bump against the piece of that number: not against a stone that one steps over.
func is_solid(piece: int) -> bool:
	var at := piece * NUMBERS
	return super(piece) and _boxes[_number_of_kind(piece)].end.y * _pieces[at + 3] * _pieces[at + 8] > STEPPED_OVER


## Whether a rock that one can bump against is within [param clear] metres of [param place].
func is_in_the_way(place: Vector3, clear: float) -> bool:
	_load()
	var here := Vector2(place.x, place.z)
	return Array(_reaching(place, clear)).any(func(piece: int) -> bool: return is_solid(piece) and _away(piece, here) < clear)


func _solid_within(piece: int) -> float:
	return SOLID_WITHIN if _reaches[_number_of_kind(piece)] * _pieces[piece * NUMBERS + 3] > SMALL else SMALL_SOLID_WITHIN


func _keeps_free(wide: float) -> bool:
	return wide > KEEPS_FREE
