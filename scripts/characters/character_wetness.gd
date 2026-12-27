class_name CharacterWetness
extends RefCounted
## What water leaves on a character (docs/design/player-character.md, "Wet and dry"; #361): skin, hair, beard and gear
## get wet together, up to where the water came, and dry each in its own time.
##
## [codeblock]
## var wetness := CharacterWetness.new()
## wetness.step(delta, depth)      # each physics step: how deep they stand in the water; ALL_OVER for a swimmer
## wetness.show_on(model)
## [/codeblock]
##
## Water comes from below, so what is lower was in it last, and is as wet or wetter: [member _lines] are the
## heights up to which that is so, from low to high. The shaders get them, with how wet each still is
## (scenes/characters/wet.gdshaderinc). It is not saved.
##
## The heights are those of someone who stands with the arms down, whatever they do now: [method places] works them out
## for each vertex as a body is baked, and the shaders read them. A leg that is lifted stays wet up to its knee.

## The depth of water in which everything gets wet, in metres.
const ALL_OVER := 3.0
## How fast the wet goes up, in m/s, when somebody is suddenly in deep water.
const RISE := 4.0
## Water that sinks less than this, in metres, has not left yet: it laps.
const LAPS := 0.03
## Lines that the water left within so many seconds of each other are one.
const TOGETHER := 6.0
## Seconds in which hard rain wets somebody through who was dry.
const RAINED_THROUGH := 40.0
## The shaders know this many lines.
const MOST_LINES := 4

const SKIN := &"skin"
const HAIR := &"hair"
## What each material does: the seconds until it is dry, how much it soaks up (0 to 1; what takes none carries
## drops), its roughness when wet, and how far the wet creeps up in it, in metres. Skin and hair have shaders of their own.
const MATERIALS := {
	SKIN: {"dries": 60.0},
	HAIR: {"dries": 150.0},
	&"linen": {"dries": 110.0, "soaks": 1.0, "roughness": 0.55, "creeps": 0.05},
	&"cotton": {"dries": 130.0, "soaks": 1.0, "roughness": 0.55, "creeps": 0.05},
	&"wool": {"dries": 260.0, "soaks": 0.9, "roughness": 0.7, "creeps": 0.03},
	# Its clasps, the third channel, are of brass.
	&"silk": {"dries": 75.0, "soaks": 1.0, "roughness": 0.4, "creeps": 0.04, "clasps": 0.0},
	&"cloth": {"dries": 150.0, "soaks": 1.0, "roughness": 0.6, "creeps": 0.06},
	&"leather": {"dries": 120.0, "soaks": 0.8, "roughness": 0.5, "creeps": 0.02},
	&"wood": {"dries": 90.0, "soaks": 0.7, "roughness": 0.45, "creeps": 0.02},
	# Its straps, the second channel, are of leather.
	&"iron": {"dries": 45.0, "soaks": 0.0, "roughness": 0.36, "straps": 0.72},
}

const LINES_PARAMETER := &"wet_lines"
const AMOUNTS_PARAMETER := &"wet_amounts"
const HEIGHT_PARAMETER := &"wet_height"
## The format of what [method places] makes, as Mesh.ARRAY_CUSTOM0.
const PLACES_FORMAT := Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
## The parts of the body that don't show it.
const NEVER_WET: Array[StringName] = [&"Eyes", &"Eyebrows", &"Eyelashes", &"Mouth"]
## The way the arm of someone who stands there hangs, on their left.
const ARM_HANGS := Vector3(0.2, -0.97, 0.12)
const ARMS := {1.0: [&"LeftUpperArm", &"LeftHand"], -1.0: [&"RightUpperArm", &"RightHand"]}

# Mesh -> [the vertices of an arm, how much of each is arm], for each side: worked out once, as every character
# bakes the same meshes.
static var _arms := {}

# Heights, from low to high (x), and the seconds since each was in the water (y), which go up too.
var _lines: Array[Vector2] = []
var _shown: Array[Vector2] = []
var _shown_on: Node = null


## One physics step of [param delta] seconds in water that comes to [param depth] metres above the soles: 0 on land,
## [constant ALL_OVER] for a swimmer.
## [param rain] is how hard it rains on them, 0 to 1.
func step(delta: float, depth: float, rain := 0.0) -> void:
	for i in _lines.size():
		_lines[i].y += delta
	if rain > 0.0:
		_get_rained_on(delta, rain)
	if depth > 0.0:
		var before := _lines[0].x if not _lines.is_empty() and _lines[0].y <= TOGETHER else 0.0
		var up_to := minf(depth, before + RISE * delta)
		# What is covered again is as wet as the rest.
		while not _lines.is_empty() and _lines[0].x <= up_to + LAPS:
			up_to = maxf(up_to, _lines[0].x)
			_lines.pop_front()
		if _lines.is_empty() or _lines[0].y > TOGETHER:
			_lines.push_front(Vector2(up_to, 0.0))
	while not _lines.is_empty() and _lines[-1].y >= _longest():
		_lines.pop_back()
	while _lines.size() > MOST_LINES:
		_join_nearest()


## Rain comes down on all of them. It takes back the time since they were wet through, so what dries slowest, the wool and the hair,
## shows it first, and the skin and iron last.
func _get_rained_on(delta: float, rain: float) -> void:
	# A drizzle gets nobody wet through.
	var least := _longest() * (1.0 - smoothstep(0.0, 0.5, rain))
	if _lines.is_empty() or _lines[-1].x < ALL_OVER:
		_lines.append(Vector2(ALL_OVER, _longest()))
	var since := _lines[-1].y
	_lines[-1].y = maxf(minf(since, least), since - delta * (1.0 + rain * _longest() / RAINED_THROUGH))
	# What stood in water longer ago is as wet as the rest now.
	while _lines.size() > 1 and _lines[-2].y >= _lines[-1].y:
		_lines.remove_at(_lines.size() - 2)


## Dry at once.
func dry() -> void:
	_lines.clear()


func is_dry() -> bool:
	return _lines.is_empty()


## How wet something of [param material], a key of [constant MATERIALS], is at [param height] metres, 0 to 1.
func amount(material: StringName, height: float) -> float:
	for line in _lines:
		if height <= line.x:
			return _left(material, line.y)
	return 0.0


## Shows it on [param model], a base body, when that has changed enough to be seen, or [param anew] in any case:
## it wears something else now.
func show_on(model: Node3D, anew := false) -> void:
	if not anew and model == _shown_on and not _has_changed():
		return
	_shown = _lines.duplicate()
	_shown_on = model
	for mesh: MeshInstance3D in _wet_parts(model):
		var material := material_of(mesh)
		var heights := Vector4.ZERO
		var amounts := Vector4.ZERO
		for i in _lines.size():
			var creeps: float = MATERIALS[material].get("creeps", 0.0) * smoothstep(0.0, 25.0, _lines[i].y)
			heights[i] = _lines[i].x + creeps
			amounts[i] = _left(material, _lines[i].y)
		mesh.set_instance_shader_parameter(LINES_PARAMETER, heights)
		mesh.set_instance_shader_parameter(AMOUNTS_PARAMETER, amounts)
		if not _knows_places(mesh):
			mesh.set_instance_shader_parameter(HEIGHT_PARAMETER, _height_now(model, mesh))


## The material of [param mesh], a part of a character: a key of [constant MATERIALS].
static func material_of(mesh: MeshInstance3D) -> StringName:
	var node: Node = mesh
	while node != null and not node is Skeleton3D:
		if node.has_meta(CharacterGear.META_PIECE):
			return (node.get_meta(CharacterGear.META_PIECE) as GearPiece).material
		if node.has_meta(CharacterHair.META_STYLE):
			return HAIR
		node = node.get_parent()
	return SKIN


## Where each vertex of [param arrays], those of [param mesh] as it is shaped now, is on someone who stands with the arms
## down: three numbers each, for Mesh.ARRAY_CUSTOM0 ([constant PLACES_FORMAT]). [param source] is the mesh it was
## made of. Null for a part that doesn't get wet.
static func places(mesh: MeshInstance3D, source: Mesh, arrays: Array) -> Variant:
	var skeleton := mesh.get_node_or_null(mesh.skeleton) as Skeleton3D
	if mesh.name in NEVER_WET or skeleton == null or mesh.skin == null:
		return null
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if mesh.get_meta(CharacterAppearance.META_RIDES_JOINTS, false):
		# Hair: the head carries it to where it is.
		return (CharacterAppearance.on_head(skeleton, true) * points).to_byte_array().to_float32_array()
	points = points.duplicate()
	var arms := _arms_of(source, mesh.skin, skeleton, arrays)
	for side: float in ARMS:
		var shoulder := _joint(mesh.skin, ARMS[side][0])
		var way := (_joint(mesh.skin, ARMS[side][1]) - shoulder).normalized()
		var hangs := Vector3(ARM_HANGS.x * side, ARM_HANGS.y, ARM_HANGS.z).normalized()
		if way.is_zero_approx():
			continue
		var lowered := Transform3D(Basis(Quaternion(way, hangs)), Vector3.ZERO)
		lowered.origin = shoulder - lowered.basis * shoulder
		var vertices: PackedInt32Array = arms[side][0]
		var shares: PackedFloat32Array = arms[side][1]
		for i in vertices.size():
			var vertex := vertices[i]
			points[vertex] = points[vertex].lerp(lowered * points[vertex], shares[i])
	var size := Transform3D(Basis.from_scale(Vector3.ONE * CharacterAppearance.size_of(skeleton)), Vector3.ZERO)
	return (size * points).to_byte_array().to_float32_array()


static func _arms_of(source: Mesh, skin: Skin, skeleton: Skeleton3D, arrays: Array) -> Dictionary:
	if _arms.has(source):
		return _arms[source]
	var found := {}
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var count: int = arrays[Mesh.ARRAY_VERTEX].size()
	var each := bones.size() / count
	for side: float in ARMS:
		var is_arm := PackedByteArray()
		var arm := skeleton.find_bone(ARMS[side][0])
		for bind in skin.get_bind_count():
			var bone := CharacterAppearance._bind_bone(skeleton, skin, bind)
			while bone >= 0 and bone != arm:
				bone = skeleton.get_bone_parent(bone)
			is_arm.append(int(bone >= 0 and bone == arm))
		var vertices := PackedInt32Array()
		var shares := PackedFloat32Array()
		for vertex in count:
			var share := 0.0
			for i in range(vertex * each, (vertex + 1) * each):
				if is_arm[bones[i]] == 1:
					share += weights[i]
			if share > 0.0:
				vertices.append(vertex)
				shares.append(minf(share, 1.0))
		found[side] = [vertices, shares]
	_arms[source] = found
	return found


## Where the joint of [param bone] is in the space of a mesh with [param skin].
static func _joint(skin: Skin, bone: StringName) -> Vector3:
	for bind in skin.get_bind_count():
		if skin.get_bind_name(bind) == bone:
			return skin.get_bind_pose(bind).affine_inverse().origin
	return Vector3.ZERO


static func _wet_parts(model: Node) -> Array[MeshInstance3D]:
	var parts: Array[MeshInstance3D] = []
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if not mesh.name in NEVER_WET:
			parts.append(mesh)
	return parts


static func _knows_places(mesh: MeshInstance3D) -> bool:
	var array_mesh := mesh.mesh as ArrayMesh
	return array_mesh != null and array_mesh.get_surface_count() > 0 \
			and array_mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_CUSTOM0 != 0


## How high a vertex of [param mesh] is above [param model]'s soles, as it is held now: the shader's
## wet_height. For what hangs on a bone, and for a body that is not baked.
static func _height_now(model: Node3D, mesh: MeshInstance3D) -> Vector4:
	if not model.is_inside_tree():
		return Vector4(0.0, 1.0, 0.0, 0.0)
	var held := model.global_transform.affine_inverse() * mesh.global_transform
	return Vector4(held.basis.x.y, held.basis.y.y, held.basis.z.y, held.origin.y)


static func _left(material: StringName, since: float) -> float:
	return clampf(1.0 - since / MATERIALS[material].dries, 0.0, 1.0)


static func _longest() -> float:
	var longest := 0.0
	for material: StringName in MATERIALS:
		longest = maxf(longest, MATERIALS[material].dries)
	return longest


func _has_changed() -> bool:
	if _shown.size() != _lines.size():
		return true
	for i in _lines.size():
		# A hundredth of what dries first.
		if absf(_lines[i].x - _shown[i].x) > 0.004 or absf(_lines[i].y - _shown[i].y) > 0.4:
			return true
	return false


## Makes one of the two lines that the water left at nearly the same time.
func _join_nearest() -> void:
	var nearest := 1
	for i in range(1, _lines.size()):
		if _lines[i].y - _lines[i - 1].y < _lines[nearest].y - _lines[nearest - 1].y:
			nearest = i
	_lines[nearest].y = _lines[nearest - 1].y
	_lines.remove_at(nearest - 1)
