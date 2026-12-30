class_name RestPlant
extends Node3D
## A plant at a resting place that moves, so that it is drawn by itself (#465; docs/design/trees-and-foliage.md, "The resting places"): a [BedBush], a [KettleGourd] or a [WindThistle].
##
## Those of the Nearly Garden (#466) are drawn so too: the [DayLamp], the [WildHedge], and what has a [BrassLabel].
##
## tools/rest_shapes.gd and tools/failed_shapes.gd make them. [WonderField] has one of these for each that stands on the continent; each has an [member id], by which what comes later (sleeping in the bush, tea from the gourd) finds it.

const SCENES := "res://assets/wonders/%s.scn"
const GROUP := &"rest_plants"
## Metres from the camera up to which each level of detail is seen, on Medium.
const LEVELS: Array[float] = [13.0, 34.0, 190.0]
## Farther than this from the camera nothing of it moves.
const SEEN_MOVING := 90.0

## The resting place where it is, and "_2" and so on for the second of its kind there.
var id := ""
## What it is, as its scene is called.
var kind := ""
var camera: Camera3D
var quality := "medium":
	set(value):
		quality = value
		_set_levels()

var _shape: Node3D
## Its chance: each has its own.
var _chance := RandomNumberGenerator.new()


## The plant of that [param of_kind] at [param stands], or null when that is none of these. In [param how] is what its place says of it: "boils" of a gourd, "says" of a label.
static func of(of_kind: String, stands := Transform3D.IDENTITY, how := {}) -> RestPlant:
	if not is_one(of_kind) or not ResourceLoader.exists(SCENES % of_kind):
		return null
	var plant: RestPlant = _new(of_kind)
	plant.kind = of_kind
	plant.name = of_kind.to_pascal_case()
	plant.transform = stands
	plant._chance.seed = hash(stands.origin)
	plant._shape = (load(SCENES % of_kind) as PackedScene).instantiate()
	# The field makes it solid, as it does all that it has.
	for body in plant._shape.find_children("*", "StaticBody3D", false, false):
		body.free()
	plant.add_child(plant._shape)
	plant.add_to_group(GROUP)
	plant._begin(how)
	plant._set_levels()
	return plant


static func is_one(of_kind: String) -> bool:
	return ([BedBush.BEGINS, KettleGourd.BEGINS, WindThistle.BEGINS, WildHedge.BEGINS, DayLamp.KIND] + BrassLabel.KINDS).any(func(begins: String) -> bool: return of_kind.begins_with(begins))


static func _new(of_kind: String) -> RestPlant:
	if of_kind.begins_with(BedBush.BEGINS):
		return BedBush.new()
	if of_kind.begins_with(KettleGourd.BEGINS):
		return KettleGourd.new()
	if of_kind.begins_with(WildHedge.BEGINS):
		return WildHedge.new()
	if of_kind in BrassLabel.KINDS:
		return BrassLabel.new()
	return DayLamp.new() if of_kind == DayLamp.KIND else WindThistle.new()


## What each has of its own to do before it is there.
func _begin(_how: Dictionary) -> void:
	pass


func _set_levels() -> void:
	if _shape == null:
		return
	for level in LEVELS.size():
		for part: MeshInstance3D in _shape.find_children("*_LOD%d" % level, "MeshInstance3D", true, false):
			part.visible = true
			# What moves throws no light of its own.
			part.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			part.custom_aabb = part.mesh.get_aabb().grow(0.5)
			part.visibility_range_begin = 0.0 if level == 0 else LEVELS[level - 1] * GuardTree.FARTHER[quality]
			part.visibility_range_end = LEVELS[level] * GuardTree.FARTHER[quality]


## Whether the camera is so near that one sees it move; without a camera it is.
func _is_seen() -> bool:
	return not is_instance_valid(camera) or not camera.is_inside_tree() or camera.global_position.distance_to(global_position) < SEEN_MOVING


## The part of its scene with that name, which moves by itself.
func _part(part: String) -> Node3D:
	return _shape.get_node(part)


func _tell(what: StringName, value: Variant, under: Node = _shape) -> void:
	for mesh: MeshInstance3D in under.find_children("*_LOD?", "MeshInstance3D", true, false):
		mesh.set_instance_shader_parameter(what, value)
