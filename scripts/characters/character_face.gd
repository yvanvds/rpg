class_name CharacterFace
extends RefCounted
## Moves the face of a character on the base body, live or baked: its expression
## shapes and its eyes (docs/design/player-character.md, "Faces that move"; #285).
## It only sets a face; what moves it over time (blinks, moods, talking) is up to
## the caller: in the game a [FaceLife].
##
## [codeblock]
## var face := CharacterFace.of(model)       # Null for a KayKit model.
## face.set_shapes(CharacterFace.mood("happy", 0.8))
## face.set_shape(&"blink_l", 1.0)
## face.turn_eyes(gaze.left_for_eyes)        # Yaw to the left and pitch up, in radians.
## [/codeblock]
##
## The shapes add up with the sliders and with each other. The lids are the
## exception: how far a lid has to go to close depends on the size of the eye and on
## what else narrows or widens it, so a blink of 1 closes the eye of any face, in
## any mood, and no more ([method _lids]).

## The shapes, as tools/blender/build_base_body.py makes them (EXPRESSIONS there):
## each from 0 (at rest) to 1. "_l" and "_r" are the character's left and right.
const SHAPES: Array[StringName] = [
	&"blink_l", &"blink_r", &"lids_narrow", &"lids_wide",
	&"brow_up_l", &"brow_up_r", &"brow_down", &"brow_worry", &"brow_anger",
	&"smile", &"frown", &"mouth_open", &"lips_press", &"lips_part", &"lips_round", &"lips_wide",
	&"cheeks_up", &"nose_wrinkle",
]
const BLINKS: Array[StringName] = [&"blink_l", &"blink_r"]
## Those that narrow or widen the eyes on purpose: they do it in proportion to the
## face's own eyes.
const LIDS: Array[StringName] = [&"lids_narrow", &"lids_wide"]
## The shapes that can part the lips: the Mouth is drawn only with one of them set.
const MOUTH_SHAPES: Array[StringName] = [&"smile", &"frown", &"mouth_open", &"lips_press", &"lips_part",
		&"lips_round", &"lips_wide", &"nose_wrinkle"]
const MOUTH_MESH := "Mouth"

## A face for each of the moods an NPC can answer with (NpcBrain.MOODS): shape ->
## weight at full strength.
const MOODS := {
	"neutral": {},
	"happy": {&"smile": 0.85, &"cheeks_up": 1.0, &"lids_narrow": 0.2, &"brow_up_l": 0.3, &"brow_up_r": 0.3,
			&"brow_worry": 0.35, &"lips_part": 0.3},
	"annoyed": {&"brow_down": 0.9, &"brow_anger": 0.5, &"lids_narrow": 0.5, &"lips_press": 1.0, &"frown": 0.25},
	"angry": {&"brow_anger": 1.0, &"brow_down": 0.5, &"nose_wrinkle": 1.0, &"lids_wide": 0.2, &"frown": 0.6,
			&"lips_part": 0.45},
	"sad": {&"brow_worry": 1.0, &"frown": 0.7, &"lids_narrow": 0.35},
	"afraid": {&"brow_up_l": 0.6, &"brow_up_r": 0.6, &"brow_worry": 1.0, &"lids_wide": 1.0, &"lips_wide": 0.3,
			&"frown": 0.4, &"mouth_open": 0.4},
	"curious": {&"brow_up_l": 1.0, &"brow_up_r": 0.5, &"brow_worry": 0.4, &"lids_wide": 0.4, &"smile": 0.25,
			&"lips_part": 0.2},
}

const EYE_BONES: Array[StringName] = [&"LeftEye", &"RightEye"]
## How far the eyes turn from straight ahead: to the side, up and down.
const MAX_YAW := deg_to_rad(30.0)
const MAX_UP := deg_to_rad(20.0)
const MAX_DOWN := deg_to_rad(24.0)
## The upper lids follow the eyes: how much of a blink goes with looking down, and
## how much of lids_wide with looking up, for each unit of the sine of the pitch.
const LID_DOWN := 0.8
const LID_UP := 2.4

## Meta on the skeleton: its CharacterFace. On the Mouth: whether the lips are apart.
const META_FACE := &"character_face"
const META_PARTED := &"character_face_parted"

var _skeleton: Skeleton3D
## Shape -> its weight, as asked; one at rest is left out.
var _weights := {}
var _eyes := Vector2.ZERO
var _eye_bones: Array[int] = []
## Shape -> [mesh instance, blend shape index, ...]: every mesh that has it.
var _targets := {}
## Shape -> the weight the meshes have now.
var _written := {}
var _mouth: MeshInstance3D
## How far the sliders have the lids apart, next to the base body's.
var _opening := 1.0


## The face of [param model], a base-body character, always the same one for the same
## model. Null for a model that has no such face (a KayKit character).
static func of(model: Node) -> CharacterFace:
	var skeleton := CharacterAppearance._skeleton(model)
	if skeleton == null:
		return null
	if skeleton.has_meta(META_FACE):
		var had: CharacterFace = skeleton.get_meta(META_FACE)
		# A duplicated model carries the first one's.
		if had._skeleton == skeleton:
			return had
	if skeleton.find_bone(EYE_BONES[0]) < 0:
		return null
	var face := CharacterFace.new()
	face._skeleton = skeleton
	for bone in EYE_BONES:
		face._eye_bones.append(skeleton.find_bone(bone))
	skeleton.set_meta(META_FACE, face)
	face._find_meshes()
	return face


## The weights of [param mood] (one of [constant MOODS]; the resting face for any
## other) at [param strength], for [method set_shapes].
static func mood(mood: String, strength := 1.0) -> Dictionary:
	var mix := {}
	for shape: StringName in MOODS.get(mood, {}):
		mix[shape] = MOODS[mood][shape] * strength
	return mix


## Sets every shape: [param weights] is shape -> weight, and one it leaves out goes to
## rest.
func set_shapes(weights: Dictionary) -> void:
	_weights.clear()
	for shape: StringName in weights:
		_keep(shape, weights[shape])
	_write()


## [method set_shapes] and [method turn_eyes] in one go, for a face that moves all the time.
func set_face(weights: Dictionary, eyes: Vector2) -> void:
	_weights.clear()
	for shape: StringName in weights:
		_keep(shape, weights[shape])
	turn_eyes(eyes)


## Sets one shape and leaves the others.
func set_shape(shape: StringName, weight: float) -> void:
	_keep(shape, weight)
	_write()


func get_shape(shape: StringName) -> float:
	return _weights.get(shape, 0.0)


## Turns both eyes to [param angles]: yaw (to the character's left) and pitch (up) from
## straight ahead, in radians, as Gaze.left_for_eyes. They go no further than
## [constant MAX_YAW], [constant MAX_UP] and [constant MAX_DOWN], and the lids go with
## them.
func turn_eyes(angles: Vector2) -> void:
	_eyes = Vector2(clampf(angles.x, -MAX_YAW, MAX_YAW), clampf(angles.y, -MAX_DOWN, MAX_UP))
	var turn := Basis(Vector3.UP, _eyes.x) * Basis(Vector3.RIGHT, -_eyes.y)
	for bone in _eye_bones:
		_skeleton.set_bone_pose_rotation(bone,
				(turn * _skeleton.get_bone_rest(bone).basis).get_rotation_quaternion())
	_write()


## Where the eyes are turned to ([method turn_eyes]).
func get_eyes() -> Vector2:
	return _eyes


## Finds [param skeleton]'s meshes again and gives them the face it has: for after a mesh
## was added, taken off or replaced (a beard, a bake), or the sliders were applied. A
## skeleton whose face was never asked for is at rest, and only gets its mouth hidden.
static func refresh(skeleton: Skeleton3D) -> void:
	if skeleton.has_meta(META_FACE):
		of(skeleton)._find_meshes()
	else:
		show_mouth(skeleton)


## Draws the inside of [param skeleton]'s mouth only when the lips are apart and no gear
## hides the face.
static func show_mouth(skeleton: Skeleton3D) -> void:
	var mouth := skeleton.get_node_or_null(MOUTH_MESH) as MeshInstance3D
	if mouth != null:
		mouth.visible = mouth.get_meta(META_PARTED, false) and not CharacterGear.hides(skeleton, "face")


func _keep(shape: StringName, weight: float) -> void:
	if not shape in SHAPES:
		push_error("CharacterFace: unknown shape \"%s\"" % shape)
	elif is_zero_approx(weight):
		_weights.erase(shape)
	else:
		_weights[shape] = weight


func _find_meshes() -> void:
	_targets.clear()
	_written.clear()
	_mouth = _skeleton.get_node_or_null(MOUTH_MESH) as MeshInstance3D
	for mesh in CharacterAppearance._meshes(_skeleton):
		for shape in SHAPES:
			var index := mesh.find_blend_shape_by_name(ExpressionBake.SHAPE_PREFIX + shape)
			if index >= 0:
				_targets.get_or_add(shape, []).append_array([mesh, index])
	_opening = 1.0
	var shapes := CharacterAppearance.manifest_shapes()
	var sliders := CharacterAppearance.applied_weights(_skeleton)
	for shape: String in sliders:
		_opening += shapes.get(shape, {}).get("lids", 0.0) * sliders[shape]
	_write()


## The weights the meshes take: the ones asked for, with the lids' worked out.
func _lids() -> Dictionary:
	var weights := _weights.duplicate()
	var up := sin(_eyes.y)
	if up > 0.0:
		weights[&"lids_wide"] = minf(weights.get(&"lids_wide", 0.0) + up * LID_UP, 1.0)
	var shapes := CharacterAppearance.manifest_shapes()
	var opening := _opening
	for shape in LIDS:
		if weights.has(shape):
			weights[shape] *= opening
	for shape: StringName in weights:
		opening += shapes[ExpressionBake.SHAPE_PREFIX + shape].get("lids", 0.0) * weights[shape]
	for shape in BLINKS:
		var closed: float = weights.get(shape, 0.0)
		if up < 0.0:
			closed = lerpf(-up * LID_DOWN, 1.0, clampf(closed, 0.0, 1.0))
		if closed != 0.0:
			weights[shape] = closed * maxf(opening, 0.0)
	return weights


func _write() -> void:
	var weights := _lids()
	for shape: StringName in _targets:
		var weight: float = weights.get(shape, 0.0)
		if _written.has(shape) and weight == _written[shape]:
			continue
		_written[shape] = weight
		var targets: Array = _targets[shape]
		for i in range(0, targets.size(), 2):
			targets[i].set_blend_shape_value(targets[i + 1], weight)
	if _mouth != null:
		_mouth.set_meta(META_PARTED, MOUTH_SHAPES.any(func(shape: StringName) -> bool: return weights.get(shape, 0.0) > 0.01))
		show_mouth(_skeleton)
