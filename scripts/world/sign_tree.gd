class_name SignTree
extends Node3D
## A signpost tree (#463; docs/design/trees-and-foliage.md, "The trees by the roads"): a small, sturdy tree whose few branches point along the roads, each with the name of where that leads grown into its wood,
## on both sides. tools/roadside_shapes.gd makes the trunks and the branches; this puts those together, one branch for each name.
##
##     var tree := SignTree.of("signpost_a", stands, [{"says": "Mossbrook", "points": 90.0}, {"says": "Stillmere", "points": 210.0}])
##
## "points" is in degrees from north over east, in the world, whichever way the tree is turned. An arm can have a shape of its own, "arm": one of assets/wonders/signpost_arm_*, and letters of another
## height, "letters", in metres. What is not given is chosen so that the name fits. [WonderField] has one of these for each that tools/worldgen/build_wonders.py placed.

const SCENES := "res://assets/wonders/%s.scn"
## The names of the trunks begin so, and those of the branches.
const BEGINS := "signpost_"
const ARM := "signpost_arm_"
## The branches to choose from, the shortest first.
const ARMS: Array[String] = ["signpost_arm_a", "signpost_arm_b", "signpost_arm_c"]
## What the scenes say of themselves: where on the trunk the branches grow, the highest first; and where on a branch its flat wood is, and how thick that is to one side.
const SOCKETS := &"arms"
const BOARD := &"board"
const FLAT := &"flat"
const FONT := "res://assets/fonts/EBGaramond-Variable.ttf"
const WEIGHT := 800
## The size at which the letters are drawn, how high a capital is against that, and how high they are on the wood, in metres; and what stays free at either end of a name.
const DRAWN := 96
const CAPITAL := 0.65
const LETTERS := 0.155
const MARGIN := 0.05
## How much thicker than in the font each stroke is, as drawn: or the thin ones are gone from a few metres.
const BOLDER := 7
## The wood healed dark where the letters are.
const SCAR := Color(0.085, 0.045, 0.025)
## Metres from the camera up to which each level of detail is seen, of the trunk and of the branches, on Medium; and the names.
const TRUNK_LEVELS: Array[float] = [16.0, 45.0, 210.0]
const ARM_LEVELS: Array[float] = [13.0, 38.0, 190.0]
const NAMES_SEEN := 48.0

static var _font: Font

## A key of [constant GuardTree.FARTHER].
var quality := "medium":
	set(value):
		quality = value
		_set_levels()
## What each branch says, and the degrees from north over east in which it points, from the top down.
var says := PackedStringArray()
var points := PackedFloat32Array()

## The meshes, each with its level and the levels that it goes by.
var _meshes: Array[Array] = []


## The signpost of that kind with those [param arms], which are written above; or null when [param kind] is none.
static func of(kind: String, stands: Transform3D, arms: Array) -> SignTree:
	if not kind.begins_with(BEGINS) or kind.begins_with(ARM) or not ResourceLoader.exists(SCENES % kind):
		return null
	var tree := SignTree.new()
	tree.name = "Signpost"
	tree.transform = stands
	var trunk: Node3D = (load(SCENES % kind) as PackedScene).instantiate()
	tree._take(trunk, TRUNK_LEVELS)
	var sockets: PackedVector3Array = trunk.get_meta(SOCKETS)
	for i in mini(arms.size(), sockets.size()):
		tree._grow(arms[i], sockets[i])
	if arms.size() > sockets.size():
		push_error("a %s has room for %d names, not for %d" % [kind, sockets.size(), arms.size()])
	tree._set_levels()
	return tree


## How wide [param text] is, in metres, with letters that are [param high].
static func width_of(text: String, high := LETTERS) -> float:
	return _letters().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, DRAWN).x * high / (DRAWN * CAPITAL)


static func _letters() -> Font:
	if _font == null:
		# With smaller pictures of it for farther away: or the letters fall apart there.
		var file: FontFile = (load(FONT) as FontFile).duplicate()
		file.generate_mipmaps = true
		var heavy := FontVariation.new()
		heavy.base_font = file
		heavy.variation_opentype = {"wght": WEIGHT}
		_font = heavy
	return _font


func _grow(about: Dictionary, socket: Vector3) -> void:
	var text: String = about.says
	var high: float = about.get("letters", LETTERS)
	var wide := width_of(text, high) + 2.0 * MARGIN
	var kind: String = about.get("arm", "")
	var arm: Node3D
	for one in ARMS if kind.is_empty() else [kind]:
		if arm != null:
			arm.free()
		arm = (load(SCENES % one) as PackedScene).instantiate()
		if (arm.get_meta(BOARD) as Rect2).size.x >= wide:
			break
	var board: Rect2 = arm.get_meta(BOARD)
	var points_to: float = about.points
	says.append(text)
	points.append(points_to)
	# It keeps its own size, on a tree of any.
	var size := transform.basis.get_scale().x
	var turn := Basis(Vector3.UP, PI / 2.0 - deg_to_rad(points_to))
	arm.transform = Transform3D(transform.basis.orthonormalized().inverse() * turn / size, socket)
	for side in 2:
		var name_ := Label3D.new()
		name_.name = "Name%d" % side
		name_.text = text
		name_.font = _letters()
		name_.font_size = DRAWN
		name_.outline_size = BOLDER
		name_.outline_modulate = SCAR
		name_.pixel_size = high * minf(board.size.x / wide, 1.0) / (DRAWN * CAPITAL)
		name_.modulate = SCAR
		name_.shaded = true
		name_.double_sided = false
		name_.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		name_.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		name_.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		name_.position = Vector3(board.get_center().x, board.get_center().y, (arm.get_meta(FLAT) + 0.006) * (1.0 - 2.0 * side))
		name_.rotation.y = PI * side
		arm.add_child(name_)
	_take(arm, ARM_LEVELS)


func _take(part: Node3D, levels: Array[float]) -> void:
	# What is solid of it is of who puts it there.
	for body in part.find_children("*", "StaticBody3D", false, false):
		body.free()
	for level in levels.size():
		for mesh in part.find_children("*_LOD%d" % level, "MeshInstance3D", false, false):
			_meshes.append([mesh, level, levels])
	add_child(part)


func _set_levels() -> void:
	var farther: float = GuardTree.FARTHER[quality]
	for one in _meshes:
		var mesh: MeshInstance3D = one[0]
		var levels: Array[float] = one[2]
		mesh.visible = true
		mesh.visibility_range_begin = levels[one[1] - 1] * farther if one[1] > 0 else 0.0
		mesh.visibility_range_end = levels[one[1]] * farther
	for name_: Label3D in find_children("Name?", "Label3D", true, false):
		name_.visibility_range_end = NAMES_SEEN * maxf(farther, 1.0)
		name_.visibility_range_end_margin = 8.0
		name_.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
