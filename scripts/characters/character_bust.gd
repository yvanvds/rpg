class_name CharacterBust
extends RefCounted
## Whether a body has a bust, and so wears a top unless somebody chose otherwise (docs/design/gear.md,
## "Underwear"; #373). It is a matter of the body's shape and of nothing else: not of one slider, nor of a
## beard, a race or a name.
##
## [codeblock]
## CharacterBust.has_bust(looks)
## [/codeblock]
##
## It measures the body itself: how far the chest stands out at its fullest ([method depth]). Every slider that moves
## the skin there counts, as much as it moves it. Broad chest muscles stand out over their whole height, so they
## count for little. From how much on it is a bust is one setting, "limit_mm" in data/characters/bust.json.

const SETTINGS_PATH := "res://data/characters/bust.json"
## Three places in a line down the chest of the unshaped body, on the left, in the mesh's space: at its
## fullest, above that where it begins, and in the fold under it. The nearest vertex to each is followed.
const FULLEST := Vector3(0.104, 1.318, 0.153)
const ABOVE := Vector3(0.101, 1.388, 0.127)
const BELOW := Vector3(0.103, 1.281, 0.133)

static var _settings := {}
## How far the unshaped chest stands out, and how much each blend shape at weight 1 adds, in metres.
static var _unshaped := 0.0
static var _shapes := {}


## How far the chest of a body with blend-shape weights [param weights] (CharacterAppearance.shape_weights) stands
## out at its fullest from halfway between where it begins and the fold under it, in metres.
static func depth(weights: Dictionary) -> float:
	_measure()
	var out := _unshaped
	for shape: String in weights:
		out += weights[shape] * _shapes.get(shape, 0.0)
	return out


## From which [method depth] on a chest is a bust, in metres.
static func limit() -> float:
	return _setting("limit_mm") / 1000.0


## Whether the body of [param looks] has a bust; the plain base body if null. Every top that nobody chose follows this.
static func has_bust(looks: CharacterAppearance) -> bool:
	return depth(looks.shape_weights() if looks != null else {}) >= limit()


## The same while a slider is being dragged: [param had] stays true or false until the chest is "margin_mm" past the
## limit, so that a hand that trembles there does not switch it on and off.
static func still_has_bust(looks: CharacterAppearance, had: bool) -> bool:
	var margin := _setting("margin_mm") / 1000.0
	return depth(looks.shape_weights()) >= limit() + (-margin if had else margin)


static func _setting(id: String) -> float:
	if _settings.is_empty():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
		if data is Dictionary:
			_settings = data
	var value: Variant = _settings.get(id)
	if not value is float:
		push_error("CharacterBust: %s has no number \"%s\"" % [SETTINGS_PATH, id])
		return 0.0
	return value


## Reads the three places off the base body's mesh, once.
static func _measure() -> void:
	if not _shapes.is_empty():
		return
	var model: Node = load(CharacterAnimations.BASE_BODY_SCENE).instantiate()
	var mesh: ArrayMesh = (model.find_child(CharacterAppearance.SKIN_MESH, true, false) as MeshInstance3D).mesh
	model.free()
	var points: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var at: Array[int] = []
	for place: Vector3 in [FULLEST, ABOVE, BELOW]:
		var nearest := 0
		for i in points.size():
			if points[i].distance_squared_to(place) < points[nearest].distance_squared_to(place):
				nearest = i
		at.append(nearest)
	_unshaped = _stands_out(points, at)
	# The shapes hold positions, not offsets.
	var shapes := mesh.surface_get_blend_shape_arrays(0)
	for i in shapes.size():
		_shapes[String(mesh.get_blend_shape_name(i))] = _stands_out(shapes[i][Mesh.ARRAY_VERTEX], at) - _unshaped


static func _stands_out(points: PackedVector3Array, at: Array[int]) -> float:
	return points[at[0]].z - (points[at[1]].z + points[at[2]].z) / 2.0
