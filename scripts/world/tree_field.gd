class_name TreeField
extends Node3D
## The trees of the forests on the continent (#408; docs/design/world-building.md, "The trees"): those that
## tools/worldgen/build_trees.py placed, by data/world/forests.json.
##
## All of them are on the GPU, which works out each frame which the camera sees and with how much detail ([TreeLists],
## scenes/world/trees.glsl): near by the meshes of its kind (assets/trees/), and farther away a picture of it
## (scenes/world/tree_far.gdshader). Those throw shadows, also when they are behind the camera.
##
## The trunks near the [member walker] are solid: each is made a second or more before one can be there, and what is
## near at once, before the walker's own step. One walks through a kind without a collider, such as a sapling.
##
## [method open], then add it, then [method begin]. GraphicsApplier sets [member quality]. Without a display (--headless)
## there are only the trunks.

## The group of these nodes, for GraphicsApplier.
const GROUP := &"trees"
const TREES := "res://assets/trees/%s.scn"
const SPECIES := "res://data/trees/%s.json"
## The pictures of a kind from afar, which tools/render_tree_pictures.gd takes: what it looks like, and the way it faces.
const LOOKS := "res://assets/trees/far/%s_looks.webp"
const FACES := "res://assets/trees/far/%s_faces.webp"
const FAR_SHADER := preload("res://scenes/world/tree_far.gdshader")
const GLOWING_BARK := preload("res://scenes/world/glowing_bark.gdshader")
const LANTERN_BARK := preload("res://scenes/world/lantern_bark.gdshader")
const DROPS := preload("res://scenes/world/drops.gdshader")
const COMPUTE := preload("res://scenes/world/trees.glsl")
## In the file: the numbers of a square of trees of one kind (its column and row, the kind, the forest, its first tree and how
## many there are), and those of a tree (x, y, z, turn; width, height, bark, a chance; the colour of its leaves, 0).
const ROW := 6
const NUMBERS := 12
## The player's graphics setting "lod" -> how far away, in metres, a tree of 22 m goes over from one level of detail to
## the next, and into a picture; smaller ones do so nearer by. And how far away its shadow becomes a picture's; and from
## where on there are fewer trees, wider ones, down to which share.
const QUALITY := {
	"low": {"ends": Vector4(18.0, 40.0, 75.0, 40.0), "thin": Vector2(350.0, 0.2)},
	"medium": {"ends": Vector4(28.0, 62.0, 115.0, 70.0), "thin": Vector2(700.0, 0.3)},
	"high": {"ends": Vector4(42.0, 90.0, 160.0, 110.0), "thin": Vector2(1100.0, 0.4)},
	"ultra": {"ends": Vector4(60.0, 120.0, 220.0, 160.0), "thin": Vector2(1800.0, 0.5)},
}
## A kind that is lower than this, in metres, is gone from so many times its height away on, on Medium: it would be a speck.
const LOW := 2.5
const GONE := 75.0
## How large the Field in trees.glsl is: 9 times four numbers.
const FIELD_BYTES := 9 * 16
## Room for the shadows that pictures throw, as in trees.glsl.
const MOST_FAR_SHADOWS := 8192
## The height in metres from which on a tree has its levels of detail farther away; up to which it has them nearer by, and what the smallest has of that; and how much of its distance
## it takes to go over. All as in trees.glsl.
const TALL := 36.0
const HIGH := 22.0
const LEAST := 0.42
const OVER := 0.07
## Metres from the walker up to which a trunk is solid: at most so many more in each step, and near by always.
const SOLID_WITHIN := 24.0
const SOLID_AT_ONCE := 5.0
const SOLID_A_STEP := 2
## At these heights of a trunk its solid shape has corners, up to the last.
const SLICES: Array[float] = [0.05, 0.6, 1.2, 2.0]

## A key of [constant QUALITY].
var quality := "medium":
	set(value):
		if value != quality:
			quality = value
			_set_quality()
## Who can bump against the trunks, or null.
var walker: Node3D
## The ground that they were placed on.
var ground := ""
## That ground as it is drawn, or null: far away that is coarser than it is, and they go up and down with it ([TreeLists]). Set it before [method begin].
var terrain: Terrain3D
## Where the crowns cover the sky, as scenes/shaders/canopy.gdshaderinc has it, and where that map lies: x, z, and 1 / metres across.
var canopy: ImageTexture
var canopy_lies := Vector4.ZERO
## Whether these are the crowns that cover the sky for all that is under them. There is one map of those: bushes in the open land (#416) don't.
var covers_sky := true
## The dead wood and the boulders between them (#400), or null where there are none.
var fallen: FallenField
## Which part of a forest is where (#424): "beech_halls" and so on, from [method ForestParts.at]; and the glades (#423).
var parts: ForestParts
## The hollow ones, in which something can hide (#426).
var hollows: HollowTrees
## What the glowing ones light (#410).
var embers: EmberLights
## The shine of the lamp trees (#458), or null where there are none.
var lamps: LampGlow

var _camera: Camera3D
var _sun: DirectionalLight3D
var _cell := 32.0
## The ids of the kinds that there are, and for each: [its first tree, how many there are].
var _kinds: Array[String] = []
var _ranges: Array[Vector2i] = []
## Of each kind, the square (column, row) -> how many of it there are.
var _crowds: Array[Dictionary] = []
## The square (column, row) -> [the kind, the first tree and how many] of each of its kinds, one after another.
var _squares: Dictionary[Vector2i, PackedInt32Array] = {}
var _trees := PackedFloat32Array()
var _lists := TreeLists.new()
var _constants: Array[PackedByteArray] = []
var _far_material: ShaderMaterial
## Of each kind, how wide and how high the largest is, against its model; and how far from its foot that one reaches, over the ground.
var _largest := PackedVector2Array()
var _wide := PackedFloat32Array()
## The lights in which their shadows are, but for the sun.
var _shadow_lights := ListShadows.new()
## Which of the lists something can be in; and how far away the sun's shadows end, by which that was worked out: less than 0 before it is.
var _near := ListsNear.new()
var _shadows_end := -1.0
## Of each kind: its meshes, from the most to the least detail; and as [method picture_of] and [method own_leaves] have it.
var _levels: Array[Array] = []
var _pictures := PackedVector2Array()
## Of each kind, the one whose pictures it has: a tree with ivy has those of the tree.
var _pictured: Array[String] = []
var _own_leaves := PackedVector3Array()
## Of each kind, as [method glow_of] has it.
var _glows := PackedVector3Array()
## Of each kind, 1 when what glows on it is moss, which one sees by day too (#413).
var _mossy := PackedFloat32Array()
## Of each kind, 1 when what glows on it are drops, which do so only after dark (#455), and 2 when it is a lamp tree (#458).
var _dewy := PackedFloat32Array()
## Of each kind: the corners of its trunk; or, of one that is solid as it is drawn, its faces.
var _trunks: Array[PackedVector3Array] = []
var _as_drawn: Array[bool] = []
## The number of a tree -> its solid trunk.
var _solid: Dictionary[int, StaticBody3D] = {}
var _was_at := Vector2.INF
var _all_solid := false


func _init() -> void:
	name = "Trees"
	add_to_group(GROUP)
	# After whatever moves the camera.
	process_priority = 1000
	visibility_changed.connect(_set_quality)


## The trees that are built in the folder [param world], or null if there are none. Without [param with_roof] their crowns cover no sky ([member covers_sky]).
static func open(world: String, with_roof := true) -> TreeField:
	var folder := world.path_join("trees")
	var facts: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("trees.json"))) \
			if FileAccess.file_exists(folder.path_join("trees.json")) else null
	if not facts is Dictionary:
		return null
	var bytes := FileAccess.get_file_as_bytes(folder.path_join("trees.bin"))
	var table_bytes := 4 * int(facts.squares) * ROW
	if int(facts.count) == 0 or bytes.size() != table_bytes + 4 * int(facts.count) * NUMBERS:
		return null
	var field := TreeField.new()
	field.ground = facts.ground
	field._cell = facts.cell
	field.covers_sky = with_roof
	if with_roof:
		var lies: Dictionary = facts.canopy
		var roof := FileAccess.get_file_as_bytes(folder.path_join("canopy.bin"))
		if roof.size() != 4 * int(lies.columns) * int(lies.rows):
			return null
		field.canopy = ImageTexture.create_from_image(Image.create_from_data(int(lies.columns), int(lies.rows), false, Image.FORMAT_RGH, roof))
		field.canopy_lies = Vector4(lies.x, lies.z, 1.0 / (lies.cell * lies.columns), 1.0 / (lies.cell * lies.rows))
	field.parts = ForestParts.of(facts, FileAccess.get_file_as_bytes(folder.path_join("parts.bin")) if facts.has("parts") else PackedByteArray(),
			FileAccess.get_file_as_bytes(folder.path_join("glades.bin")) if facts.has("glade_kinds") else PackedByteArray())
	if field.parts == null:
		return null
	field.hollows = HollowTrees.of(facts)
	field.fallen = FallenField.of(facts, folder)
	if field.fallen != null:
		field.add_child(field.fallen)
	field._read(facts.kinds, bytes.slice(0, table_bytes).to_int32_array(), bytes.slice(table_bytes).to_float32_array())
	return field


func _read(kinds: Array, table: PackedInt32Array, trees: PackedFloat32Array) -> void:
	_trees = trees
	# The kind in the file -> here, where there are only those that stand somewhere. The file goes kind by kind.
	var numbers := {}
	for i in range(0, table.size(), ROW):
		var square := Vector2i(table[i], table[i + 1])
		if table[i + 2] not in numbers:
			numbers[table[i + 2]] = _kinds.size()
			_kinds.append(kinds[table[i + 2]])
			_ranges.append(Vector2i(table[i + 4], 0))
			_crowds.append({})
		var kind: int = numbers[table[i + 2]]
		_ranges[kind].y += table[i + 5]
		_crowds[kind][square] = _crowds[kind].get(square, 0) + table[i + 5]
		if square not in _squares:
			_squares[square] = PackedInt32Array()
		_squares[square].append_array([kind, table[i + 4], table[i + 5]])


## How many trees there are.
func count() -> int:
	return _trees.size() / NUMBERS


## The numbers of the trees of [param kind], or of all, within [param reach] metres of [param place].
func near(place: Vector3, reach: float, kind := "") -> PackedInt32Array:
	var here := Vector2(place.x, place.z)
	var found := PackedInt32Array()
	var first := Vector2i(((here - Vector2.ONE * reach) / _cell).floor())
	var last := Vector2i(((here + Vector2.ONE * reach) / _cell).floor())
	for row in range(first.y, last.y + 1):
		for column in range(first.x, last.x + 1):
			var some: PackedInt32Array = _squares.get(Vector2i(column, row), PackedInt32Array())
			for i in range(0, some.size(), 3):
				if not kind.is_empty() and _kinds[some[i]] != kind:
					continue
				for tree in range(some[i + 1], some[i + 1] + some[i + 2]):
					if here.distance_to(Vector2(_trees[tree * NUMBERS], _trees[tree * NUMBERS + 2])) < reach:
						found.append(tree)
	return found


## Where the tree of that number stands, how it is turned and how large it is.
func transform_of(tree: int) -> Transform3D:
	var at := tree * NUMBERS
	return Transform3D(Basis(Vector3.UP, _trees[at + 3]).scaled_local(Vector3(_trees[at + 4], _trees[at + 5], _trees[at + 4])),
			Vector3(_trees[at], _trees[at + 1], _trees[at + 2]))


## The id of the kind that the tree of that number is.
func kind_of(tree: int) -> String:
	return _kinds[_number_of_kind(tree)]


## The colour of its leaves, linear, or nothing for those that its kind has.
func leaves_of(tree: int) -> Vector3:
	var at := tree * NUMBERS
	return Vector3(_trees[at + 8], _trees[at + 9], _trees[at + 10])


## Whether one can bump against the tree of that number, once [method begin] has been: not against a sapling.
func is_solid(tree: int) -> bool:
	return not _trunks[_number_of_kind(tree)].is_empty()


func _number_of_kind(tree: int) -> int:
	for kind in _ranges.size():
		if tree < _ranges[kind].x + _ranges[kind].y:
			return kind
	return -1


## Draws them for [param camera], with shadows from [param sun], and has them solid round [param who].
func begin(camera: Camera3D, sun: DirectionalLight3D, who: Node3D) -> void:
	_camera = camera
	_sun = sun
	walker = who
	if who != null:
		# Before the walker's own step.
		process_physics_priority = who.process_physics_priority - 1
	var knots: Dictionary[String, Vector3] = {}
	for id in _kinds:
		_as_drawn.append(is_as_drawn(id))
		_pictured.append(pictured(id))
		var tree: ProceduralTree = (load(TREES % id) as PackedScene).instantiate()
		_levels.append(meshes_of(tree))
		_largest.append(_largest_of(_ranges[_kinds.find(id)]))
		_wide.append(_largest[-1].x * width_of(_levels[-1][0]))
		_pictures.append(picture_of(_levels[-1][0]))
		_own_leaves.append(Vector3.ZERO if tree.takes_leaf_palette else own_leaves(_levels[-1][0]))
		_glows.append(glow_of(_levels[-1][0]))
		_mossy.append(float(is_mossy(_levels[-1][0])))
		var knot := LampGlow.knot_of(_levels[-1][0])
		_dewy.append(2.0 if knot.is_finite() else float(has_drops(_levels[-1][0])))
		if knot.is_finite():
			knots[id] = knot
		var faces := PackedVector3Array()
		for shape: CollisionShape3D in tree.find_children("*", "CollisionShape3D", true, false):
			faces.append_array((shape.shape as ConcavePolygonShape3D).get_faces())
		tree.free()
		_trunks.append(faces if _as_drawn[-1] or faces.is_empty() else trunk(faces))
	if fallen != null:
		fallen.terrain = terrain
		fallen.begin()
	var glows: Dictionary[String, Vector3] = {}
	for i in _kinds.size():
		glows[_kinds[i]] = _glows[i]
	embers = EmberLights.new()
	add_child(embers)
	embers.begin(self, glows, camera, _kinds_that(_mossy), _kinds_that(_dewy), knots)
	_light_lamps(knots)
	_set_quality()


## Gives all lamp trees their shine; [param knots] has where the knot of each kind is.
func _light_lamps(knots: Dictionary[String, Vector3]) -> void:
	var places := PackedVector3Array()
	var sizes := PackedFloat32Array()
	for kind in _kinds.size():
		for tree in range(_ranges[kind].x, _ranges[kind].x + _ranges[kind].y) if _kinds[kind] in knots else []:
			var stands := transform_of(tree)
			places.append(stands * knots[_kinds[kind]])
			sizes.append(stands.basis.get_scale().y)
	if not places.is_empty():
		lamps = LampGlow.of(places, sizes)
		add_child(lamps)


## The kinds that have something, by a number for each.
func _kinds_that(have: PackedFloat32Array) -> Array[String]:
	var found: Array[String] = []
	for i in have.size():
		if have[i] > 0.0:
			found.append(_kinds[i])
	return found


## The kind whose pictures the kind [param id] has: its own, or those of the one that it is like.
static func pictured(id: String) -> String:
	var species: Variant = JSON.parse_string(FileAccess.get_file_as_string(SPECIES % id))
	return species.get("like", id) if species is Dictionary else id


## Whether the kind [param id], or the one that it is like, is solid as it is drawn: one that one can go into (#426), or between or below whose roots one can (#412, #455).
static func is_as_drawn(id: String) -> bool:
	for one: String in [id, pictured(id)]:
		var species: Variant = JSON.parse_string(FileAccess.get_file_as_string(SPECIES % one))
		if species is Dictionary and (species.has("hollow") or species.has("buttresses") or species.has("legs") or species.get("solid_as_drawn", false)):
			return true
	return false


## The camera that sees them.
func set_camera(camera: Camera3D) -> void:
	_camera = camera
	if embers != null:
		embers.camera = camera


## The corners of a solid trunk round those [param faces]: without the branches that leave it lower than it goes.
static func trunk(faces: PackedVector3Array) -> PackedVector3Array:
	var corners := PackedVector3Array()
	var widest := INF
	var before := PackedVector3Array()
	for height in SLICES:
		var slice := PackedVector3Array()
		for i in range(0, faces.size(), 3):
			for k in 3:
				var one := faces[i + k]
				var other := faces[i + (k + 1) % 3]
				if (one.y < height) != (other.y < height):
					var at := one.lerp(other, (height - one.y) / (other.y - one.y))
					if Vector2(at.x, at.z).length() <= widest:
						slice.append(at)
		if slice.size() < 3:
			for at in before:
				slice.append(Vector3(at.x, height, at.z))
		corners.append_array(slice)
		before = slice
		if height > SLICES[0]:
			widest = 0.0
			for at in slice:
				widest = maxf(widest, Vector2(at.x, at.z).length())
	return corners


func _exit_tree() -> void:
	_lists.free_all()
	_cover_sky(false)


func _enter_tree() -> void:
	_set_quality.call_deferred()


func _process(_delta: float) -> void:
	if not _lists.is_empty() and is_instance_valid(_camera) and _camera.is_inside_tree():
		if covers_sky:
			RenderingServer.global_shader_parameter_set(&"canopy_shades_from", _shadows_reach())
		var numbers := seen_by(_camera, _sun, quality, terrain)
		if _shadows_end != shadows_end(_sun):
			_shadows_end = shadows_end(_sun)
			_near.lay_out(_squares, _cell, _kinds.size(), reaches.bind(_shadows_end))
		_near.look(_camera.global_position, _lists)
		_lists.fill(numbers, _constants, PackedInt32Array(_ranges.map(func(some: Vector2i) -> int: return some.y)))
		if _shadow_lights.look(get_tree()):
			_lists.let_lights_have(kinds_in_light(_shadow_lights.lights))
		if fallen != null:
			fallen.fill(numbers, _camera.global_position, _shadows_end)


## The kinds, by their numbers, of which a tree can be in one of these [param lights], as [member ListShadows.lights] has them.
func kinds_in_light(lights: Array[Vector4]) -> Dictionary[int, bool]:
	var found: Dictionary[int, bool] = {}
	var widest := 0.0
	for wide in _wide:
		widest = maxf(widest, wide)
	for light in lights:
		var here := Vector2(light.x, light.z)
		var first := Vector2i(((here - Vector2.ONE * (light.w + widest)) / _cell).floor())
		var last := Vector2i(((here + Vector2.ONE * (light.w + widest)) / _cell).floor())
		for row in range(first.y, last.y + 1):
			for column in range(first.x, last.x + 1):
				var some: PackedInt32Array = _squares.get(Vector2i(column, row), PackedInt32Array())
				for i in range(0, some.size(), 3):
					if some[i] in found:
						continue
					var reach := light.w + _wide[some[i]]
					for tree in range(some[i + 1], some[i + 1] + some[i + 2]):
						if here.distance_squared_to(Vector2(_trees[tree * NUMBERS], _trees[tree * NUMBERS + 2])) < reach * reach:
							found[some[i]] = true
							break
	return found


## How many were drawn in the last frame: [with each level of detail, shadows, pictures, shadows of pictures]. It waits
## for the GPU: for tools and tests.
func drawn() -> PackedInt32Array:
	var found := PackedInt32Array([0, 0, 0, 0, 0, 0])
	var counts := _lists.count()
	for i in counts.size():
		found[i % TreeLists.OF_KIND if i < counts.size() - 2 else TreeLists.OF_KIND + i - counts.size() + 2] += counts[i]
	return found


## Has everything under the crowns get less of the sky's light, or no longer.
func _cover_sky(covers: bool) -> void:
	if not covers_sky:
		return
	if covers and canopy != null:
		RenderingServer.global_shader_parameter_set(&"canopy", canopy)
	RenderingServer.global_shader_parameter_set(&"canopy_lies", canopy_lies if covers else Vector4.ZERO)


func _set_quality() -> void:
	_lists.free_all()
	_shadow_lights.forget()
	_shadows_end = -1.0
	if fallen != null:
		fallen.quality = quality
	_cover_sky(_camera != null and is_inside_tree() and is_visible_in_tree())
	if _camera != null and is_inside_tree() and is_visible_in_tree() and RenderingServer.get_rendering_device() != null:
		_make_lists()


func _make_lists() -> void:
	if _far_material == null:
		_far_material = _pictures_material()
	var scenario := get_world_3d().scenario
	_constants.clear()
	for kind in _kinds.size():
		var box: AABB = _levels[kind][0].get_aabb()
		var room := mini(_room(kind), 0xffff)
		var surfaces := 0
		for level in 3:
			_lists.add(_levels[kind][level], room, scenario, false)
			surfaces |= _levels[kind][level].get_surface_count() << (4 * level)
		_lists.add(_levels[kind][-1], room, scenario, true)
		_constants.append(PackedInt32Array([_ranges[kind].x, _ranges[kind].y]).to_byte_array()
				+ PackedFloat32Array([box.end.y, _pictures[kind].x / 2.0]).to_byte_array()
				+ PackedInt32Array([kind, surfaces, room | room << 16, count()]).to_byte_array()
				+ PackedFloat32Array([_gone(kind), 0.0, 0.0, 0.0]).to_byte_array())
	var shadow := _far_material.duplicate()
	shadow.set_shader_parameter(&"for_shadow", true)
	_lists.add(_quad(_far_material), count(), scenario, false)
	_lists.add(_quad(shadow), mini(count(), MOST_FAR_SHADOWS), scenario, true)
	_lists.terrain = terrain
	_lists.start(_trees.to_byte_array(), FIELD_BYTES, COMPUTE.get_spirv(&"trees"))


## How far away the largest of that kind is gone, in metres, or 0 for one that is always there.
func _gone(kind: int) -> float:
	var high: float = _levels[kind][0].get_aabb().end.y
	return GONE * high * QUALITY[quality].ends.z / QUALITY.medium.ends.z if high < LOW else 0.0


## How far from the camera a tree of that kind can be in each of its lists, in metres: what trees.glsl puts there, for the largest that there is. The last is that of its shadows, and the sun's end after
## [param shadows].
func reaches(kind: int, shadows: float) -> PackedFloat32Array:
	var high: float = _levels[kind][0].get_aabb().end.y * _largest[kind].y
	var ends: Vector4 = QUALITY[quality].ends * (1.0 + OVER) * clampf(high / HIGH, LEAST, 1.0) * maxf(high / TALL, 1.0)
	var gone := _gone(kind) if _gone(kind) > 0.0 else INF
	return PackedFloat32Array([minf(ends.x, gone), minf(ends.y, gone), minf(ends.z, gone), minf(minf(ends.w, shadows), gone)])


## The most trees of a kind that can be near enough to be more than a picture: those of three by three squares as large as that is far.
func _room(kind: int) -> int:
	var reach: float = QUALITY[quality].ends.z * 1.1 * maxf(_largest[kind].y * _levels[kind][0].get_aabb().end.y / TALL, 1.0)
	var side := ceilf(reach / _cell) * _cell
	var crowds := {}
	for square: Vector2i in _crowds[kind]:
		var large := Vector2i((Vector2(square) * _cell / side).floor())
		crowds[large] = crowds.get(large, 0) + _crowds[kind][square]
	var most := 0
	for large: Vector2i in crowds:
		var all := 0
		for row in range(-1, 2):
			for column in range(-1, 2):
				all += crowds.get(large + Vector2i(column, row), 0)
		most = maxi(most, all)
	return most


## How wide the widest and how high the highest of these trees is, against their model: [param some] has the first of them and how many there are.
func _largest_of(some: Vector2i) -> Vector2:
	var largest := Vector2.ZERO
	for tree in range(some.x, some.x + some.y):
		largest = largest.max(Vector2(_trees[tree * NUMBERS + 4], _trees[tree * NUMBERS + 5]))
	return largest


static func _quad(material: Material) -> Mesh:
	var quad := QuadMesh.new()
	quad.material = material
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, quad.get_mesh_arrays())
	mesh.surface_set_material(0, material)
	return mesh


## The meshes of a tree, from the most to the least detail.
static func meshes_of(tree: Node) -> Array[Mesh]:
	var found: Array[Mesh] = []
	for level in 3:
		found.append((tree.find_children("*_LOD%d" % level, "MeshInstance3D", false, false)[0] as MeshInstance3D).mesh)
	return found


## How far a tree with that [param mesh] reaches from its foot, over the ground, whichever way it is turned.
static func width_of(mesh: Mesh) -> float:
	var box := mesh.get_aabb()
	return Vector2(maxf(box.end.x, -box.position.x), maxf(box.end.z, -box.position.z)).length()


## The pictures of a tree with that [param mesh], in metres: how wide and high each is, so that it is all on it from any side, and
## how high above the foot of the tree its middle is.
static func picture_of(mesh: Mesh) -> Vector2:
	var box := mesh.get_aabb()
	var wide := maxf(maxf(box.end.x, -box.position.x), maxf(box.end.z, -box.position.z))
	return Vector2(2.0 * Vector2(wide, box.end.y / 2.0).length(), box.end.y / 2.0)


## The colour, linear, that the leaves on [param mesh] have on their own, without a forest's: the mean of their texture.
static func own_leaves(mesh: Mesh) -> Vector3:
	for surface in mesh.get_surface_count():
		var material := mesh.surface_get_material(surface) as ShaderMaterial
		if material == null or not material.get_shader_parameter(&"leaf_light") is float:
			continue
		var image := (material.get_shader_parameter(&"albedo_texture") as Texture2D).get_image()
		if image.is_compressed():
			image.decompress()
		image.clear_mipmaps()
		image.resize(64, 64, Image.INTERPOLATE_LANCZOS)
		var sum := Color(0, 0, 0, 0)
		for at in 64 * 64:
			var color := image.get_pixel(at % 64, at / 64)
			sum += Color(color.srgb_to_linear(), 1.0) * color.a
		var tint: Variant = material.get_shader_parameter(&"tint")
		sum *= (tint as Color).srgb_to_linear() if tint is Color else Color.WHITE
		return Vector3(sum.r, sum.g, sum.b) / maxf(sum.a, 0.001)
	return Vector3.ONE * 0.1


## The light, linear, that the bark on [param mesh] gives where it glows (#410), as a mean over time, or its drops (#455), or the knot of a lamp tree (#458); black for a tree that does not.
static func glow_of(mesh: Mesh) -> Vector3:
	for surface in mesh.get_surface_count():
		var material := mesh.surface_get_material(surface) as ShaderMaterial
		if material != null and material.shader == DROPS:
			var drops: Color = (material.get_shader_parameter(&"glow_color") as Color).srgb_to_linear() * float(material.get_shader_parameter(&"glow_strength"))
			return Vector3(drops.r, drops.g, drops.b)
		if material != null and material.shader == LampGlow.KNOT:
			var knot: Color = (material.get_shader_parameter(&"glow_color") as Color).srgb_to_linear() * float(material.get_shader_parameter(&"glow_strength"))
			return Vector3(knot.r, knot.g, knot.b)
		if material == null or material.shader not in [GLOWING_BARK, LANTERN_BARK]:
			continue
		var numbers := {}
		for named: StringName in [&"glow_color", &"glow_deep", &"glow_strength", &"glow_sinks"]:
			numbers[named] = material.get_shader_parameter(named)
			assert(numbers[named] != null, "%s has to set %s itself: a shader's defaults can't be read without a display" % [material.resource_path, named])
		var color: Color = (numbers.glow_color as Color).srgb_to_linear().lerp((numbers.glow_deep as Color).srgb_to_linear(), 0.5) * (numbers.glow_strength * (1.0 - 0.5 * numbers.glow_sinks))
		return Vector3(color.r, color.g, color.b)
	return Vector3.ZERO


## Whether what glows on [param mesh] is the moss of a lantern oak (#413).
static func is_mossy(mesh: Mesh) -> bool:
	return range(mesh.get_surface_count()).any(func(surface: int) -> bool:
		var material := mesh.surface_get_material(surface) as ShaderMaterial
		return material != null and material.shader == LANTERN_BARK)


## Whether drops hang from [param mesh] that glow, as from a dewlight (#455).
static func has_drops(mesh: Mesh) -> bool:
	return range(mesh.get_surface_count()).any(func(surface: int) -> bool:
		var material := mesh.surface_get_material(surface) as ShaderMaterial
		return material != null and material.shader == DROPS)


## What the pictures are drawn with.
func _pictures_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = FAR_SHADER
	for given: Array in [[&"looks", LOOKS], [&"faces", FACES]]:
		var layers: Array[Image] = []
		for id in _pictured:
			layers.append((load(given[1] % id) as Texture2D).get_image())
		var all := Texture2DArray.new()
		all.create_from_images(layers)
		material.set_shader_parameter(given[0], all)
	material.set_shader_parameter(&"sizes", _pictures)
	material.set_shader_parameter(&"own_leaves", _own_leaves)
	material.set_shader_parameter(&"glows", _glows)
	material.set_shader_parameter(&"mossy", _mossy)
	material.set_shader_parameter(&"dewy", _dewy)
	return material


func _shadows_reach() -> float:
	return shadows_reach(_sun)


## How far away [param sun] throws shadows, or 0 where it throws none.
static func shadows_reach(sun: DirectionalLight3D) -> float:
	return sun.directional_shadow_max_distance if is_instance_valid(sun) and sun.is_visible_in_tree() and sun.shadow_enabled else 0.0


## How far away the shadows of [param sun] end when it throws some, whether it does so now or not: or all would have to be looked up as it rises.
static func shadows_end(sun: DirectionalLight3D) -> float:
	return sun.directional_shadow_max_distance if is_instance_valid(sun) else 0.0


## The numbers of the Field in trees.glsl, for what [param camera] sees, with that [param sun], a key of [constant QUALITY] and the ground
## [param on], or null.
static func seen_by(camera: Camera3D, sun: DirectionalLight3D, how_well: String, on: Terrain3D) -> PackedByteArray:
	var numbers := PackedVector4Array()
	# Left, top, right and bottom.
	for plane: Plane in camera.get_frustum().slice(2, 6):
		numbers.append(Vector4(plane.normal.x, plane.normal.y, plane.normal.z, plane.d))
	var eye := camera.global_position
	var shadows := shadows_reach(sun)
	var to_sun := sun.global_basis.z.normalized() if shadows > 0.0 else Vector3.UP
	var how: Dictionary = QUALITY[how_well]
	numbers.append_array([Vector4(eye.x, eye.y, eye.z, 0.0), Vector4(to_sun.x, to_sun.y, to_sun.z, shadows), how.ends, Vector4(how.thin.x, how.thin.y, 0.0, 0.0)])
	var middle := on.get_clipmap_target_position() if is_instance_valid(on) else Vector3.ZERO
	numbers.append(Vector4(middle.x, middle.z, on.mesh_size, on.vertex_spacing) if is_instance_valid(on) else Vector4.ZERO)
	return numbers.to_byte_array()


# -- The trunks --------------------------------------------------------------------

func _physics_process(_delta: float) -> void:
	if is_instance_valid(walker):
		solidify_near(walker.global_position, SOLID_A_STEP)


## Has the trunks round [param place] solid, and the dead wood and the boulders there: at once those that one could soon reach, and of the others at most
## [param most] more. Forgets those far from it.
func solidify_near(place: Vector3, most := 1 << 30) -> void:
	if fallen != null:
		fallen.solidify_near(place, most)
	var here := Vector2(place.x, place.z)
	if _trunks.is_empty() or _all_solid and here.distance_to(_was_at) < 1.0:
		return
	_was_at = here
	for tree: int in _solid.keys():
		var stands := _solid[tree].position
		if here.distance_to(Vector2(stands.x, stands.z)) > SOLID_WITHIN + 4.0:
			_solid[tree].queue_free()
			_solid.erase(tree)
	var missing := []
	for tree in near(place, SOLID_WITHIN):
		if tree not in _solid and is_solid(tree):
			missing.append([here.distance_to(Vector2(_trees[tree * NUMBERS], _trees[tree * NUMBERS + 2])), tree])
	missing.sort()
	_all_solid = true
	for found: Array in missing:
		if found[0] > SOLID_AT_ONCE:
			most -= 1
			if most < 0:
				_all_solid = false
				break
		_solid[found[1]] = _solid_trunk(found[1])


func _solid_trunk(tree: int) -> StaticBody3D:
	var stands := transform_of(tree)
	var kind := _number_of_kind(tree)
	var corners := Transform3D(stands.basis, Vector3.ZERO) * _trunks[kind]
	var shape: Shape3D
	if _as_drawn[kind]:
		shape = ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(corners)
	else:
		shape = ConvexPolygonShape3D.new()
		shape.points = corners
	var body := StaticBody3D.new()
	body.position = stands.origin
	body.shape_owner_add_shape(body.create_shape_owner(body), shape)
	add_child(body)
	return body
