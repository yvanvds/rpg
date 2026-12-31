class_name FallenField
extends Node3D
## The dead wood and the boulders of the forests (#400; docs/design/world-building.md, "Dead wood and boulders"): fallen trunks,
## stumps, branches, exposed roots and mossy stones, which tools/worldgen/build_trees.py laid by data/world/fallen.json.
##
## A part of [TreeField], which opens it from the same folder, begins it, and passes on where the camera and the walker are. The GPU lists each
## frame what is seen ([TreeLists], scenes/world/trees.glsl); from some distance on, by its size, a piece is gone. The pieces near the walker are
## solid, all of them on any graphics setting: only branches and roots, which one steps over, are fewer on the lower ones.

const PIECES := "res://assets/fallen/%s.scn"
## Of each piece in the file: x, y, z, size; how it is turned, a quaternion; how high it is against its size, how light, how mossy and how damp.
const NUMBERS := 12
## How far away a piece of a metre from its middle to its end is gone, in metres, on Medium; one that is longer goes farther, but never farther than the last.
const GONE := 62.0
const GONE_LAST := 190.0
## The player's graphics setting "lod" -> the share of what is not solid that there is.
const LOOSE := {"low": 0.5, "medium": 0.8, "high": 1.0, "ultra": 1.0}
## Metres from the walker up to which a piece is solid, from where it ends: at most so many more in each step, and near by always.
const SOLID_WITHIN := 16.0
const SOLID_AT_ONCE := 4.0

## A key of [constant TreeField.QUALITY]; [TreeField] sets it.
var quality := "medium":
	set(value):
		quality = value
		_set_quality()

## The ground that they lie on, as [member TreeField.terrain].
var terrain: Terrain3D

var _cell := 32.0
var _kinds: Array[String] = []
## Of each kind: its first piece, and how many there are.
var _ranges: Array[Vector2i] = []
var _firsts := PackedInt32Array()
## The square (column, row) -> [the kind, the first piece and how many] of each of its kinds, one after another.
var _squares: Dictionary[Vector2i, PackedInt32Array] = {}
var _pieces := PackedFloat32Array()
var _lists := TreeLists.new()
var _constants: Array[PackedByteArray] = []
## The lights in which their shadows are, but for the sun.
var _shadow_lights := ListShadows.new()
## Which of the lists something can be in; and how far away the sun's shadows end, by which that was worked out: less than 0 before it is.
var _near := ListsNear.new()
var _shadows_end := -1.0
## Of each kind: its meshes, from the most to the least detail, the shapes that are solid of it, which all its pieces share, and the middle and the reach of all of it.
var _levels: Array[Array] = []
var _shapes: Array[Array] = []
## The box round those shapes.
var _boxes: Array[AABB] = []
var _middles := PackedVector3Array()
var _reaches := PackedFloat32Array()
## Of each kind, the size of its largest piece.
var _largest := PackedFloat32Array()
var _farthest := 0.0
## How many there can be of a kind in one of its lists.
var _room := 0xffff
## Up to how many times farther than a tall tree one goes to its next level of detail, by its size; 0 for the pieces of a wood (scenes/world/trees.glsl).
var _large := 0.0
## The number of a piece -> what is solid of it.
var _solid: Dictionary[int, StaticBody3D] = {}
var _was_at := Vector2.INF
var _all_solid := false
var _begun := false


func _init() -> void:
	name = "Fallen"
	_lists.shared = 0
	visibility_changed.connect(_set_quality)


## What lies in the forests whose [param facts] are in the trees.json of [param folder], or null if nothing does.
static func of(facts: Dictionary, folder: String) -> FallenField:
	var about: Dictionary = facts.get("fallen", {})
	if about.is_empty() or int(about.count) == 0:
		return null
	var bytes := FileAccess.get_file_as_bytes(folder.path_join("fallen.bin"))
	var table_bytes := 4 * int(about.squares) * TreeField.ROW
	if bytes.size() != table_bytes + 4 * int(about.count) * NUMBERS:
		return null
	var field := FallenField.new()
	field._cell = facts.cell
	field._read(about.kinds, bytes.slice(0, table_bytes).to_int32_array(), bytes.slice(table_bytes).to_float32_array())
	return field


func _read(kinds: Array, table: PackedInt32Array, pieces: PackedFloat32Array) -> void:
	_pieces = pieces
	for i in range(0, table.size(), TreeField.ROW):
		var square := Vector2i(table[i], table[i + 1])
		var id: String = kinds[table[i + 2]]
		if _kinds.is_empty() or _kinds[-1] != id:
			_kinds.append(id)
			_ranges.append(Vector2i(table[i + 4], 0))
			_firsts.append(table[i + 4])
		_ranges[-1].y += table[i + 5]
		if square not in _squares:
			_squares[square] = PackedInt32Array()
		_squares[square].append_array([_kinds.size() - 1, table[i + 4], table[i + 5]])


## How many pieces there are.
func count() -> int:
	return _pieces.size() / NUMBERS


## The numbers of the pieces whose origin is within [param reach] metres of [param place].
func near(place: Vector3, reach: float) -> PackedInt32Array:
	var here := Vector2(place.x, place.z)
	var found := PackedInt32Array()
	var first := Vector2i(((here - Vector2.ONE * reach) / _cell).floor())
	var last := Vector2i(((here + Vector2.ONE * reach) / _cell).floor())
	for row in range(first.y, last.y + 1):
		for column in range(first.x, last.x + 1):
			var some: PackedInt32Array = _squares.get(Vector2i(column, row), PackedInt32Array())
			for i in range(0, some.size(), 3):
				for piece in range(some[i + 1], some[i + 1] + some[i + 2]):
					if here.distance_to(Vector2(_pieces[piece * NUMBERS], _pieces[piece * NUMBERS + 2])) < reach:
						found.append(piece)
	return found


## Where the piece of that number lies, how it is turned and how large it is.
func transform_of(piece: int) -> Transform3D:
	var at := piece * NUMBERS
	var turned := Quaternion(_pieces[at + 4], _pieces[at + 5], _pieces[at + 6], _pieces[at + 7]).normalized()
	var size := _pieces[at + 3]
	return Transform3D(Basis(turned).scaled_local(Vector3(size, size * _pieces[at + 8], size)), Vector3(_pieces[at], _pieces[at + 1], _pieces[at + 2]))


## The id of the kind that the piece of that number is.
func kind_of(piece: int) -> String:
	return _kinds[_number_of_kind(piece)]


## Whether one can bump against the piece of that number, once [method begin] has been.
func is_solid(piece: int) -> bool:
	return not _shapes[_number_of_kind(piece)].is_empty()


## What is solid of the piece of that number now, or null while nobody is near.
func body_of(piece: int) -> StaticBody3D:
	return _solid.get(piece)


func _number_of_kind(piece: int) -> int:
	return _firsts.bsearch(piece, false) - 1


## The solid pieces that reach into [param area]: for each a line along it, on the map, and how far it reaches to both sides (x).
func lying_in(area: Rect2) -> Array[PackedVector2Array]:
	_load()
	var found: Array[PackedVector2Array] = []
	for piece in _reaching(Vector3(area.get_center().x, 0.0, area.get_center().y), area.size.length() / 2.0):
		var kind := _number_of_kind(piece)
		var box := _boxes[kind]
		if _shapes[kind].is_empty() or not _keeps_free(minf(box.size.x, box.size.z) / 2.0 * _pieces[piece * NUMBERS + 3]):
			continue
		found.append(_line_of(piece))
	return found


## A line along the piece of that number, on the map, and how far it reaches to both sides (x).
func _line_of(piece: int) -> PackedVector2Array:
	var box := _boxes[_number_of_kind(piece)]
	var wide := minf(box.size.x, box.size.z) / 2.0
	var lies := transform_of(piece)
	var middle := box.get_center()
	var along := Vector3.RIGHT if box.size.x >= box.size.z else Vector3.BACK
	var end := along * (maxf(box.size.x, box.size.z) / 2.0 - wide)
	var from := lies * (middle - end)
	var to := lies * (middle + end)
	return PackedVector2Array([Vector2(from.x, from.z), Vector2(to.x, to.z), Vector2(wide * lies.basis.x.length(), 0.0)])


## The numbers of the pieces of which some part can be within [param reach] metres of [param place].
func _reaching(place: Vector3, reach: float) -> PackedInt32Array:
	return near(place, reach + 1.5 * _farthest)


## Whether plants stay away from a piece that is so many metres wide, to each side.
func _keeps_free(_wide: float) -> bool:
	return true


## The share of the pieces of that kind that there is on the player's graphics setting.
func _share(kind: int) -> float:
	return LOOSE[quality] if _shapes[kind].is_empty() else 1.0


## Up to how far from where it ends that piece is solid.
func _solid_within(_piece: int) -> float:
	return SOLID_WITHIN


## Loads the pieces; from then on they are drawn and solid.
func begin() -> void:
	_load()
	_begun = true
	_set_quality()


func _scene_of(id: String) -> String:
	return PIECES % id


## How far away one of size 1 of that kind is gone, in metres, on Medium.
func _gone(kind: int) -> float:
	return minf(GONE * _reaches[kind], GONE_LAST)


func _load() -> void:
	if not _levels.is_empty():
		return
	for id in _kinds:
		var piece: Node3D = (load(_scene_of(id)) as PackedScene).instantiate()
		_levels.append(TreeField.meshes_of(piece))
		var box: AABB = _levels[-1][0].get_aabb()
		_middles.append(box.get_center())
		_reaches.append(box.size.length() / 2.0)
		_farthest = maxf(_farthest, box.get_center().length() + _reaches[-1])
		var some := _ranges[_largest.size()]
		var largest := 0.0
		for at in range(some.x * NUMBERS + 3, (some.x + some.y) * NUMBERS, NUMBERS):
			largest = maxf(largest, _pieces[at])
		_largest.append(largest)
		var shapes: Array[Shape3D] = []
		var solid := AABB()
		for part: CollisionShape3D in piece.find_children("*", "CollisionShape3D", true, false):
			shapes.append(part.shape)
			var corners: PackedVector3Array = part.shape.points if part.shape is ConvexPolygonShape3D else (part.shape as ConcavePolygonShape3D).get_faces()
			for corner in corners:
				solid = solid.expand(corner) if solid.has_surface() else AABB(corner, Vector3.ONE * 0.001)
		_shapes.append(shapes)
		_boxes.append(solid)
		piece.free()


## Lists anew what the camera sees, which is at [param eye]: [param numbers] are those of the Field in trees.glsl, and [param shadows_end] is how far away the sun's shadows end ([method TreeField.shadows_end]).
func fill(numbers: PackedByteArray, eye: Vector3, shadows_end: float) -> void:
	if _lists.is_empty():
		return
	if _shadows_end != shadows_end:
		_shadows_end = shadows_end
		_near.lay_out(_squares, _cell, _kinds.size(), reaches.bind(shadows_end))
	_near.look(eye, _lists)
	_lists.fill(numbers, _constants, PackedInt32Array(_ranges.map(func(some: Vector2i) -> int: return some.y)))
	if _shadow_lights.look(get_tree()):
		_lists.let_lights_have(kinds_in_light(_shadow_lights.lights))


## The kinds, by their numbers, of which a piece can be in one of these [param lights], as [member ListShadows.lights] has them. Not those that draw themselves.
func kinds_in_light(lights: Array[Vector4]) -> Dictionary[int, bool]:
	var found: Dictionary[int, bool] = {}
	for light in lights:
		var here := Vector2(light.x, light.z)
		for piece in _reaching(Vector3(light.x, light.y, light.z), light.w):
			var kind := _number_of_kind(piece)
			if kind in found:
				continue
			var at := piece * NUMBERS
			var reach := light.w + (_middles[kind].length() + _reaches[kind]) * _pieces[at + 3] * maxf(_pieces[at + 8], 1.0)
			if here.distance_to(Vector2(_pieces[at], _pieces[at + 2])) < reach and _share(kind) > 0.0:
				found[kind] = true
	return found


## How many were drawn in the last frame: [with each level of detail, shadows]. It waits for the GPU: for tools and tests.
func drawn() -> PackedInt32Array:
	var found := PackedInt32Array([0, 0, 0, 0])
	var counts := _lists.count()
	for i in counts.size():
		found[i % TreeLists.OF_KIND] += counts[i]
	return found


func _exit_tree() -> void:
	_lists.free_all()


func _enter_tree() -> void:
	_set_quality.call_deferred()


func _set_quality() -> void:
	_lists.free_all()
	_shadow_lights.forget()
	_shadows_end = -1.0
	if not _begun or not is_inside_tree() or not is_visible_in_tree() or RenderingServer.get_rendering_device() == null:
		return
	_constants.clear()
	var scenario := get_world_3d().scenario
	for kind in _kinds.size():
		var room := mini(_ranges[kind].y, _room)
		var surfaces := 0
		for level in 3:
			_lists.add(_levels[kind][level], room, scenario, false)
			surfaces |= _levels[kind][level].get_surface_count() << (4 * level)
		_lists.add(_levels[kind][1], room, scenario, true)
		var middle := _middles[kind]
		_constants.append(PackedInt32Array([_ranges[kind].x, _ranges[kind].y]).to_byte_array()
				+ PackedFloat32Array([0.0, _reaches[kind], _share(kind)]).to_byte_array()
				+ PackedInt32Array([surfaces, room | room << 16]).to_byte_array()
				+ PackedFloat32Array([_large, middle.x, middle.y, middle.z, _farther() * _gone(kind)]).to_byte_array())
	_lists.terrain = terrain
	_lists.start(_pieces.to_byte_array(), TreeField.FIELD_BYTES, TreeField.COMPUTE.get_spirv(&"fallen"))


## How far from the camera the place of a piece of that kind can be when it is in each of its lists, as [method TreeField.reaches] has it for the trees.
func reaches(kind: int, shadows: float) -> PackedFloat32Array:
	if _share(kind) <= 0.0:
		return PackedFloat32Array([-INF, -INF, -INF, -INF])
	var size := _largest[kind]
	var ends: Vector4 = TreeField.QUALITY[quality].ends * (1.0 + TreeField.OVER) \
			* clampf(2.0 * _reaches[kind] * size / TreeField.HIGH * maxf(_large, 1.0), TreeField.LEAST, maxf(1.5 * _large, 1.0))
	var gone := _farther() * _gone(kind) * size
	# From its middle, which is not where it has its place.
	var aside := _middles[kind].length() * size
	return PackedFloat32Array([minf(ends.x, gone) + aside, minf(ends.y, gone) + aside, gone + aside, minf(shadows, gone) + aside])


## How many times farther away than on Medium all of them are gone.
func _farther() -> float:
	return TreeField.QUALITY[quality].ends.z / TreeField.QUALITY.medium.ends.z


## Has the pieces round [param place] solid, as [method TreeField.solidify_near] has the trunks.
func solidify_near(place: Vector3, most := 1 << 30) -> void:
	var here := Vector2(place.x, place.z)
	if not _begun or _all_solid and here.distance_to(_was_at) < 1.0:
		return
	_was_at = here
	for piece: int in _solid.keys():
		if _away(piece, here) > SOLID_WITHIN + 4.0:
			_solid[piece].queue_free()
			_solid.erase(piece)
	var missing := []
	for piece in _reaching(place, SOLID_WITHIN):
		if piece not in _solid and is_solid(piece):
			var away := _away(piece, here)
			if away < _solid_within(piece):
				missing.append([away, piece])
	missing.sort()
	_all_solid = true
	for found: Array in missing:
		if found[0] > SOLID_AT_ONCE:
			most -= 1
			if most < 0:
				_all_solid = false
				break
		_solid[found[1]] = _body(found[1])


## How far [param here] is from where that piece can begin.
func _away(piece: int, here: Vector2) -> float:
	var kind := _number_of_kind(piece)
	var middle := transform_of(piece) * _middles[kind]
	return here.distance_to(Vector2(middle.x, middle.z)) - _reaches[kind] * _pieces[piece * NUMBERS + 3]


func _body(piece: int) -> StaticBody3D:
	var lies := transform_of(piece)
	var body := StaticBody3D.new()
	body.position = lies.origin
	for shape: Shape3D in _shapes[_number_of_kind(piece)]:
		var part := body.create_shape_owner(body)
		# As large as it is seen; its shape is worked out only once.
		body.shape_owner_set_transform(part, Transform3D(lies.basis, Vector3.ZERO))
		body.shape_owner_add_shape(part, shape)
	add_child(body)
	return body
