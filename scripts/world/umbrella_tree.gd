class_name UmbrellaTree
extends Node3D
## An umbrella tree (#463; docs/design/trees-and-foliage.md, "The trees by the roads"): its broad leaves hang folded along its trunk while it is dry. When it begins to rain it waits a moment, each tree its
## own, and opens them to a wide roof; and some time after the rain it folds them again. One that [member opens] when it is "dry" does it the other way round.
##
## Under an open one it is dry: the roof is solid to what looks up for rain ([OpenSky], [method Weather.is_open]), on a layer of its own ([constant ROOF]), so that nobody bumps into it; and the nearest of them
## tell the ground where it stays dry, in the shaders' dry_spots (scenes/shaders/rain.gdshaderinc). It goes by the [Weather] that is in the tree, or by [member rains] when that is set.
##
## tools/roadside_shapes.gd makes them, and scenes/world/umbrella_leaf.gdshader moves the leaves. [WonderField] has one of these for each that stands on the continent.

## It began to open, or to fold.
signal turned(opening: bool)

const BEGINS := "umbrella_tree_"
const SCENES := "res://assets/wonders/%s.scn"
const GROUP := &"umbrella_trees"
## What the scene says of its lowest roof: where the middle of that is, and in w how far it goes out.
const ROOF_OF := &"roof"
## What it opens for.
const RAIN := "rain"
const DRY := "dry"
## How much it has to rain before it feels it.
const FEELS := 0.08
## Seconds from when it begins to rain until it opens, how long that takes, and the same for when it is over: each tree has its own.
const WAITS := Vector2(1.0, 7.5)
const OPENS_IN := Vector2(6.0, 9.0)
const FOLDS_AFTER := Vector2(35.0, 90.0)
const FOLDS_IN := Vector2(9.0, 13.0)
## The collision layer of the roofs: only rain falls on those.
const ROOF := 1 << 19
## From how far open on it keeps the rain off.
const COVERS := 0.7
## Metres from the camera up to which each level of detail is seen, on Medium.
const LEVELS: Array[float] = [18.0, 48.0, 260.0]
## Farther than this from the camera it changes at once.
const SEEN_MOVING := 160.0
## How many places the shaders know that stay dry, and how much farther than the roof those go at their edge, in metres.
const SPOTS := 4
const DRIP := 0.3

## What the shaders know now: of each place that stays dry x, z, how far it goes and how dry it is.
static var spots: Array[Vector4] = []

var camera: Camera3D
var quality := "medium":
	set(value):
		quality = value
		_set_levels()
## [constant RAIN] or [constant DRY].
var opens := RAIN
## How hard it rains, 0 to 1, in place of what the [Weather] says; below 0 that counts.
var rains := -1.0
## How far it is open, 0 to 1.
var open := 0.0
## How dry the ground below it is, 0 to 1, when it is wet round it.
var keeps_dry := 0.0
## Where its roof is and how far that goes out, in the world.
var roof: Vector4

var _shape: Node3D
var _body: StaticBody3D
var _wants := false
var _until := 0.0
var _began := false
var _takes := Vector2.ONE
var _waits := Vector2.ZERO


## The umbrella tree of that kind, or null when [param kind] is none.
static func of(kind: String, stands := Transform3D.IDENTITY, opens_when := RAIN) -> UmbrellaTree:
	if not kind.begins_with(BEGINS) or not ResourceLoader.exists(SCENES % kind):
		return null
	var tree := UmbrellaTree.new()
	tree.name = "Umbrella"
	tree.transform = stands
	tree.opens = opens_when
	tree._take((load(SCENES % kind) as PackedScene).instantiate())
	return tree


func _take(shape: Node3D) -> void:
	_shape = shape
	for body in shape.find_children("*", "StaticBody3D", false, false):
		body.free()
	add_child(shape)
	var about: Vector4 = shape.get_meta(ROOF_OF)
	var at := transform * Vector3(about.x, about.y, about.z)
	roof = Vector4(at.x, at.y, at.z, about.w * transform.basis.get_scale().x)
	# Those beside each other don't do it together.
	var chance := RandomNumberGenerator.new()
	chance.seed = hash(transform.origin)
	_waits = Vector2(chance.randf_range(WAITS.x, WAITS.y), chance.randf_range(FOLDS_AFTER.x, FOLDS_AFTER.y))
	_takes = Vector2(chance.randf_range(OPENS_IN.x, OPENS_IN.y), chance.randf_range(FOLDS_IN.x, FOLDS_IN.y))
	_body = StaticBody3D.new()
	_body.name = "Roof"
	_body.collision_layer = 0
	_body.collision_mask = 0
	var cover := CollisionShape3D.new()
	var disc := CylinderShape3D.new()
	disc.radius = about.w * 0.97
	disc.height = 0.2
	cover.shape = disc
	cover.position = Vector3(about.x, about.y, about.z)
	_body.add_child(cover)
	add_child(_body)
	_set_levels()


func _set_levels() -> void:
	if _shape == null:
		return
	var from := 0.0
	for level in LEVELS.size():
		var part: MeshInstance3D = _shape.find_children("*_LOD%d" % level, "MeshInstance3D", false, false)[0]
		part.visible = true
		# It moves, and what moves throws no light of its own; and it is seen however its leaves are.
		part.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		part.custom_aabb = part.mesh.get_aabb().grow(0.6)
		part.visibility_range_begin = from
		from = LEVELS[level] * GuardTree.FARTHER[quality]
		part.visibility_range_end = from


func _enter_tree() -> void:
	add_to_group(GROUP)
	_began = false


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"dry_spots", Projection(Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO))


## How hard it rains here, 0 to 1.
func rain() -> float:
	if rains >= 0.0:
		return rains
	var weather := get_tree().get_first_node_in_group(Weather.GROUP) as Weather
	return weather.now.rain if weather != null else 0.0


func _wet() -> float:
	var weather := get_tree().get_first_node_in_group(Weather.GROUP) as Weather
	return weather.wet if weather != null else maxf(rains, 0.0)


func _process(delta: float) -> void:
	var raining := rain() > FEELS
	var wants := raining == (opens == RAIN)
	if not _began:
		# As it is when one comes there.
		_began = true
		_wants = wants
		_until = 0.0
		_open_to(float(wants))
		keeps_dry = open
	elif wants != _wants:
		_wants = wants
		_until = _waits.x if wants else _waits.y
		if opens == DRY:
			# It minds the first drops, and takes its time to believe that they are over.
			_until = _waits.y if wants else _waits.x
	if _until > 0.0:
		_until -= delta
		if _until <= 0.0 and open != float(_wants):
			turned.emit(_wants)
	elif open != float(_wants):
		var far: bool = is_instance_valid(camera) and camera.is_inside_tree() and camera.global_position.distance_to(global_position) > SEEN_MOVING
		_open_to(float(_wants) if far else move_toward(open, float(_wants), delta / (_takes.x if _wants else _takes.y)))
	# What fell there while it was folded stays wet; what stayed dry gets wet only when it rains again.
	if open >= COVERS:
		keeps_dry = move_toward(keeps_dry, 1.0, delta / 12.0)
	elif raining:
		keeps_dry = move_toward(keeps_dry, 0.0, delta / 25.0)
	elif _wet() < 0.02:
		keeps_dry = open
	if get_tree().get_first_node_in_group(GROUP) == self:
		_tell_ground()


func _open_to(much: float) -> void:
	open = much
	for part: MeshInstance3D in _shape.find_children("*_LOD?", "MeshInstance3D", false, false):
		part.set_instance_shader_parameter(&"open", open)
	var layer := ROOF if open >= COVERS else 0
	if _body.collision_layer != layer:
		_body.collision_layer = layer
		_look_again()


## What falls has to find out anew what it falls on, when the roof is there.
func _look_again() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var falling := get_tree().get_first_node_in_group(FallingWeather.GROUP) as FallingWeather if is_inside_tree() else null
	if falling != null:
		falling.open_sky.forget()


## The nearest to the camera tell the ground where it stays dry: one of them does it for all.
func _tell_ground() -> void:
	var eye := camera.global_position if is_instance_valid(camera) and camera.is_inside_tree() else global_position
	var nearest := get_tree().get_nodes_in_group(GROUP).filter(func(tree: UmbrellaTree) -> bool: return tree.keeps_dry > 0.0)
	nearest.sort_custom(func(a: UmbrellaTree, b: UmbrellaTree) -> bool: return a.global_position.distance_squared_to(eye) < b.global_position.distance_squared_to(eye))
	spots.clear()
	for i in SPOTS:
		spots.append(Vector4(nearest[i].roof.x, nearest[i].roof.z, nearest[i].roof.w + DRIP, nearest[i].keeps_dry) if i < nearest.size() else Vector4.ZERO)
	RenderingServer.global_shader_parameter_set(&"dry_spots", Projection(spots[0], spots[1], spots[2], spots[3]))
