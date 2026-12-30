class_name CharacterGear
extends RefCounted
## Puts gear pieces (GearPiece) on a base-body character (docs/design/gear.md),
## one per slot (chest, head, weapon, off_hand, and the underwear's top and bottom).
##
## [codeblock]
## CharacterGear.wear(model, GearPiece.find("leather_jerkin"), [Color.BROWN])
## CharacterGear.take_off(model, "chest")
## [/codeblock]
##
## - A [b]soft[/b] piece (chest, underwear) goes on the character's skeleton with the
##   body's skin, so it bends with the body; its blend shapes take the
##   weights CharacterAppearance applies to the body, and
##   CharacterAppearance.bake bakes it with the body. Put on a baked model,
##   it is shaped and baked at once.
## - A [b]rigid[/b] piece (head) goes on the head bone (a BoneAttachment3D),
##   placed by the unshaped body's bind pose, so it follows the head joint,
##   the head-size bone scale and, through CharacterAppearance.head_fit, the
##   way the body shapes grow or shrink the cranium.
## - A [b]weapon[/b] goes on the right-hand bone (a BoneAttachment3D) with its
##   grip at the attachment's grip point: in the palm, between the wrist and
##   the knuckles, with the weapon's long axis across the palm from the
##   little finger to the index finger, slanted towards the fingers, and its
##   widest direction along the hand ([method grip_transform],
##   [method held_transform]). A WeaponHold on the skeleton closes the hand
##   round it and turns the wrist so it points down along the leg
##   ([method carry_direction]). A weapon carried upright (a staff, #70) is
##   held like a walking staff instead, and slides in the fist so its foot
##   is just off the ground ([method upright_slide]).
## - A [b]hung[/b] piece (off_hand) is a [Lantern] on the left-hand bone, and a LanternHold on the skeleton lifts that arm
##   and has it hang there. [method lantern_of] is the lantern, to light it.
##
## Wearing a piece hides the body zones it declares (and for a head piece
## the ears, the face and the hair, as it says); the painterly shader cuts
## them away through the Body's hidden_zones, and the underwear with them: its
## vertices have the zones of the skin under it, and a long top is tucked in ([constant TUCKED_ZONE]). Hiding the
## face also hides the eyes, brows and lashes, and the beard
## (CharacterHair); hiding the hair hides any node under the skeleton whose
## name begins with "Hair" (the hairstyle). Taking the piece off shows them
## again. Up to three tints (primary, secondary, trim) are
## per-instance shader parameters, so they cost no material of their own.
##
## The base body has no clothes of its own. Whoever shows a character that wears
## no underwear by its equipment puts the plain set on ([method wear_underwear]), its top only on
## a body with a bust (CharacterBust) unless somebody chose.
##
## Wear gear after CharacterAppearance.apply (or bake) or before: apply
## calls [method refit], so the gear follows a new look either way.

const SLOTS := GearPiece.SLOTS
## The meshes the body zones are cut from.
const ZONE_MESHES: Array[StringName] = [&"Body", &"Face"]
## The plain underwear characters start with: slot -> gear piece.
const UNDERWEAR := {"under_top": "linen_chest_band", "under_bottom": "linen_drawers"}
const TOP_SLOT := "under_top"
## The meshes hiding the face hides.
const FACE_MESHES: Array[StringName] = [&"Eyes", &"Eyebrows", &"Eyelashes"]
## Nodes under the skeleton whose name begins with this are hair
## (CharacterHair's hairstyle).
const HAIR_PREFIX := "Hair"
## The node under the skeleton that is the beard (CharacterHair): hiding
## the face hides it.
const BEARD_NODE := "Beard"
const HIDDEN_ZONES_PARAMETER := &"hidden_zones"
## The zone of what a long top tucks in at the waist (tools/blender/build_underwear_sets.py), after the body's
## own: hidden under what is worn on the hips, and under a chest piece.
const TUCKED_ZONE := 13
const TORSO_ZONE := "torso"
const TINT_PARAMETERS := {"primary": &"tint_primary", "secondary": &"tint_secondary", "trim": &"tint_trim"}
const HEAD_BONE := &"Head"
const HAND_BONE := &"RightHand"
## Where the grip lies from the wrist to the middle knuckle (a share), and
## how far towards the palm (metres): where a closed hand holds a handle.
const GRIP_ALONG_HAND := 0.85
const GRIP_INTO_PALM := 0.025
## How far a held weapon's handle slants across the fist, from square
## across the palm towards the fingers (degrees): a closed hand holds a
## handle diagonally, from the heel of the hand to the index finger's root.
const HANDLE_SLANT := 40.0
## How much of a race's size (CharacterRaces.size_of) a weapon has: a gnome's staff is a
## short one, but not as thin as a gnome's would be if all of it were made smaller.
const WEAPON_SIZE_SHARE := 0.75
## The WeaponHold that closes the hand on a worn weapon, on the skeleton.
const HOLD_NODE := "WeaponHold"
## And the LanternHold that carries a worn lantern.
const LANTERN_HOLD_NODE := "LanternHold"
## Slot -> what holds the piece in it.
const HOLDS := {"weapon": HOLD_NODE, "off_hand": LANTERN_HOLD_NODE}
## A weapon carried upright (#70): how far its lowest point stays above the
## soles, standing in the hold, and how far below the end of its handle
## the fist's middle stays (metres; about half a fist).
const UPRIGHT_CLEARANCE := 0.04
const UPRIGHT_FIST_ROOM := 0.05
## How thick what the fingers close round is of a lantern's handle, a wire (metres).
const LANTERN_WIRE := 0.004
## The node each slot's piece is put under the skeleton as.
const NODE_PREFIX := "Gear_"
## Meta on a piece's node: its GearPiece and its tints.
const META_PIECE := &"gear_piece"
const META_TINTS := &"gear_tints"


## Puts [param piece] on [param model] (a base-body instance), in place of
## whatever its slot held, tinted [param tints] (up to three Colors, or a
## Dictionary by channel; the piece's defaults fill the rest). Returns
## false (with an error) if the model has no skeleton or the piece no mesh.
static func wear(model: Node, piece: GearPiece, tints: Variant = []) -> bool:
	var skeleton := _skeleton(model)
	if skeleton == null or piece == null:
		push_error("CharacterGear: nothing to wear, or %s has no Skeleton3D" % model)
		return false
	var mesh := piece.get_mesh()
	if mesh == null:
		return false
	take_off(model, piece.slot)
	if piece.kind == "hung":
		_hang(skeleton, piece)
		set_tints(model, piece.slot, tints)
		return true
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = mesh
	var holder: Node3D = mesh_instance
	match piece.kind:
		"soft":
			var body := skeleton.find_child(ZONE_MESHES[0], true, false) as MeshInstance3D
			if body == null or not _same_binds(body.skin, piece.get_skin()):
				push_error("CharacterGear: %s's skin does not follow %s's" % [piece.id, model.name])
				mesh_instance.free()
				return false
			mesh_instance.skin = body.skin
			# A new MeshInstance3D names no skeleton, and without one it draws
			# unskinned, in the rest pose.
			mesh_instance.skeleton = NodePath("..")
			var weights := CharacterAppearance.applied_weights(model)
			for shape: String in weights:
				var index := mesh_instance.find_blend_shape_by_name(shape)
				if index >= 0:
					mesh_instance.set_blend_shape_value(index, weights[shape])
			# The shapes move it away from its bounds; see CharacterAppearance.cull_margin.
			mesh_instance.extra_cull_margin = CharacterAppearance.cull_margin(mesh, weights)
		"rigid", "weapon":
			var attachment := BoneAttachment3D.new()
			attachment.bone_name = piece.bone
			mesh_instance.name = "Piece"
			if piece.kind == "weapon":
				var grip := Node3D.new()
				grip.name = "Grip"
				grip.add_child(mesh_instance)
				attachment.add_child(grip)
				var hold := WeaponHold.new()
				hold.name = HOLD_NODE
				skeleton.add_child(hold)
			else:
				attachment.add_child(mesh_instance)
			holder = attachment
	holder.name = NODE_PREFIX + piece.slot
	holder.set_meta(META_PIECE, piece)
	skeleton.add_child(holder)
	if piece.kind == "soft" and CharacterAppearance.is_baked(model):
		CharacterAppearance.bake_mesh(mesh_instance)
	set_tints(model, piece.slot, tints)
	_place(skeleton, holder, piece)
	_update_hidden(skeleton)
	return true


## Hangs [param piece] in the left hand. It takes no tints.
static func _hang(skeleton: Skeleton3D, piece: GearPiece) -> void:
	var attachment := BoneAttachment3D.new()
	attachment.name = NODE_PREFIX + piece.slot
	attachment.bone_name = piece.bone
	attachment.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	attachment.set_meta(META_PIECE, piece)
	var lantern := Lantern.new(piece)
	attachment.add_child(lantern)
	var hold := LanternHold.new()
	hold.name = LANTERN_HOLD_NODE
	hold.lantern = lantern
	skeleton.add_child(hold)
	skeleton.add_child(attachment)
	_place(skeleton, attachment, piece)


## The lantern that [param model] carries, or null.
static func lantern_of(model: Node) -> Lantern:
	var node := piece_node(model, "off_hand")
	return node.get_node(^"Lantern") as Lantern if node != null else null


## Puts the plain underwear ([constant UNDERWEAR]) on [param model] in the slots that hold none; the top
## only if [param top].
static func wear_underwear(model: Node, top := true) -> void:
	var on := worn(model)
	for slot: String in UNDERWEAR:
		if not on.has(slot) and (top or slot != TOP_SLOT):
			wear(model, GearPiece.find(UNDERWEAR[slot]))


## Puts the plain top on [param model], unless it wears one, or takes off what it wears there.
static func show_top(model: Node, on: bool) -> void:
	if not on:
		take_off(model, TOP_SLOT)
	elif not worn(model).has(TOP_SLOT):
		wear(model, GearPiece.find(UNDERWEAR[TOP_SLOT]))


## Takes the piece in [param slot] off [param model], if any, and shows
## what it hid.
static func take_off(model: Node, slot: String) -> void:
	var skeleton := _skeleton(model)
	if skeleton == null:
		return
	var node := skeleton.get_node_or_null(NODE_PREFIX + slot)
	if node == null:
		return
	skeleton.remove_child(node)
	node.free()
	if HOLDS.has(slot):
		var hold := skeleton.get_node_or_null(HOLDS[slot])
		if hold != null:
			skeleton.remove_child(hold)
			hold.free()
	_update_hidden(skeleton)


## Hides the weapon in [param model]'s hand, or with [param slot] "off_hand" the lantern, and lets the hand go
## ([param away]), or takes it up again. It is still worn. What is put on is in the hand.
static func put_weapon_away(model: Node, away: bool, slot := "weapon") -> void:
	var node := piece_node(model, slot)
	if node == null:
		return
	node.visible = not away
	(_skeleton(model).get_node(HOLDS[slot]) as WeaponHold).active = not away


## Slot -> the GearPiece [param model] wears there.
static func worn(model: Node) -> Dictionary:
	var result := {}
	var skeleton := _skeleton(model)
	if skeleton == null:
		return result
	for slot in SLOTS:
		var node := skeleton.get_node_or_null(NODE_PREFIX + slot)
		if node != null:
			result[slot] = node.get_meta(META_PIECE)
	return result


## The node of the piece in [param slot] (a MeshInstance3D for a soft piece,
## a BoneAttachment3D otherwise), or null.
static func piece_node(model: Node, slot: String) -> Node3D:
	var skeleton := _skeleton(model)
	return skeleton.get_node_or_null(NODE_PREFIX + slot) as Node3D if skeleton != null else null


## The MeshInstance3D of the piece in [param slot], or null.
static func piece_mesh(model: Node, slot: String) -> MeshInstance3D:
	var node := piece_node(model, slot)
	if node == null or node is MeshInstance3D:
		return node as MeshInstance3D
	var found := node.find_children("Piece", "MeshInstance3D", true, false)
	return found[0] if not found.is_empty() else null


## Tints the piece in [param slot] (see [method wear] for [param tints]).
static func set_tints(model: Node, slot: String, tints: Variant) -> void:
	var node := piece_node(model, slot)
	var mesh_instance := piece_mesh(model, slot)
	if node == null or mesh_instance == null:
		return
	var piece: GearPiece = node.get_meta(META_PIECE)
	var colors := piece.tints_from(tints)
	node.set_meta(META_TINTS, colors)
	for channel: String in colors:
		mesh_instance.set_instance_shader_parameter(TINT_PARAMETERS[channel], colors[channel])


## The tints of the piece in [param slot]: channel -> Color; {} if none.
static func get_tints(model: Node, slot: String) -> Dictionary:
	var node := piece_node(model, slot)
	return node.get_meta(META_TINTS, {}) if node != null else {}


## The body zones [param model]'s gear hides, by name: the pieces' own,
## plus "ears" and "face" for a head piece that hides them. Without [param under], only those that
## the underwear doesn't hide itself: a long-sleeved shirt hides the arm in it, but not its own sleeve.
static func hidden_zones(model: Node, under := true) -> PackedStringArray:
	var zones := PackedStringArray()
	for piece: GearPiece in worn(model).values():
		if not under and piece.slot in GearPiece.UNDER_SLOTS:
			continue
		var own := piece.zones.duplicate()
		for part in ["ears", "face"]:
			if part in piece.hides:
				own.append(part)
		for zone in own:
			if not zone in zones:
				zones.append(zone)
	return zones


## Whether [param model]'s gear hides [param part]: "hair", "ears" or
## "face".
static func hides(model: Node, part: String) -> bool:
	for piece: GearPiece in worn(model).values():
		if part in piece.hides:
			return true
	return false


## The shader's bit mask for [param zones] (names, GearPiece.zone_names()).
static func zone_mask(zones: PackedStringArray) -> int:
	var names := GearPiece.zone_names()
	var mask := 0
	for zone in zones:
		var index := names.find(zone)
		if index >= 0:
			mask |= 1 << index
	return mask


## Places [param model]'s head piece and weapon again for its current look
## (CharacterAppearance.apply calls it): the head piece by the head fit, the
## weapon's grip by the hand's joints.
static func refit(model: Node) -> void:
	var skeleton := _skeleton(model)
	if skeleton == null:
		return
	for slot in SLOTS:
		var node := skeleton.get_node_or_null(NODE_PREFIX + slot)
		if node != null:
			_place(skeleton, node, node.get_meta(META_PIECE))


## Where a weapon's grip goes in the hand bone's space, for the hand's
## joints as [param skeleton]'s rests have them: in the palm,
## [constant GRIP_ALONG_HAND] of the way from the wrist to the middle
## knuckle and [constant GRIP_INTO_PALM] towards the palm. Its +Y runs
## across the palm from the little to the index knuckle (the weapon's long
## axis), its +Z along the hand towards the fingers (the weapon's widest
## direction, so a blade's edge leads). [param side] is the hand.
static func grip_transform(skeleton: Skeleton3D, side := "Right") -> Transform3D:
	var hand := skeleton.find_bone(side + "Hand")
	if hand < 0:
		return Transform3D.IDENTITY
	var wrist := skeleton.get_bone_global_rest(hand)
	var index := _rest_origin(skeleton, side + "IndexProximal")
	var middle := _rest_origin(skeleton, side + "MiddleProximal")
	var little := _rest_origin(skeleton, side + "LittleProximal")
	var tip := _rest_origin(skeleton, side + "MiddleDistal")
	var along := (middle - wrist.origin).normalized()
	var across := (index - little)
	across = (across - along * across.dot(along)).normalized()
	var palm := along.cross(across).normalized()
	# The fingers curl towards the palm.
	if palm.dot(tip - middle) < 0.0:
		palm = -palm
	var point := wrist.origin.lerp(middle, GRIP_ALONG_HAND) + palm * GRIP_INTO_PALM * CharacterAppearance.size_of(skeleton)
	var basis := Basis(across.cross(along), across, along)
	return wrist.affine_inverse() * Transform3D(basis, point)


## Where a weapon lies in the hand bone's space: at the grip point
## ([method grip_transform]), its long axis slanted by
## [constant HANDLE_SLANT] from across the palm towards the fingers, as large as
## [method weapon_size] has it.
static func held_transform(skeleton: Skeleton3D) -> Transform3D:
	# The grip's X is out of the back of the hand, Y across the palm (from
	# the little finger to the index), Z along the hand to the fingers.
	var slanted := Basis(Vector3.RIGHT, deg_to_rad(HANDLE_SLANT)).scaled(Vector3.ONE * weapon_size(skeleton))
	return grip_transform(skeleton) * Transform3D(slanted, Vector3.ZERO)


## How large a weapon is in the hand of [param skeleton]'s character, next to its model.
static func weapon_size(skeleton: Skeleton3D) -> float:
	return lerpf(1.0, CharacterAppearance.size_of(skeleton), WEAPON_SIZE_SHARE)


## Where [param piece] points when carried, in the skeleton's space (the
## character faces +Z): forwards, GearPiece.carry_down below the
## horizontal. The WeaponHold's wrist turns the weapon towards it. A weapon
## carried upright points up, its head GearPiece.carry_lean forwards of
## the vertical.
static func carry_direction(piece: GearPiece) -> Vector3:
	if piece.carry_upright:
		var lean := deg_to_rad(piece.carry_lean)
		return Vector3(0.0, cos(lean), sin(lean))
	var down := deg_to_rad(piece.carry_down)
	return Vector3(0.0, -sin(down), cos(down))


## How far a weapon carried upright slides in the fist (#70), along its
## long axis from its own grip towards its head, so that in [param hold]'s
## upright hold, for [param skeleton]'s rests, its lowest point is
## [constant UPRIGHT_CLEARANCE] above the soles; and how far the hold must
## lower the wrist for that when the fist would slide past the handle
## ([constant UPRIGHT_FIST_ROOM] short of its end). Returns
## {"slide": metres of the model, "drop": metres}. [param grip] is the Grip node's
## transform in the hand bone's space.
static func upright_slide(piece: GearPiece, skeleton: Skeleton3D, hold: WeaponHold, grip: Transform3D) -> Dictionary:
	var placed := hold.upright_hand(skeleton) * grip
	var rise := placed.basis.y.y
	var lowest := INF
	var mesh := piece.get_mesh()
	if mesh == null or rise <= 0.0:
		return {"slide": 0.0, "drop": 0.0}
	for vertex: Vector3 in mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		lowest = minf(lowest, (placed * vertex).y)
	var slide := maxf((lowest - UPRIGHT_CLEARANCE) / rise, 0.0)
	var most := piece.handle_length - piece.grip_from_end - UPRIGHT_FIST_ROOM
	if piece.handle_length <= 0.0 or slide <= most:
		return {"slide": slide, "drop": 0.0}
	most = maxf(most, 0.0)
	return {"slide": most, "drop": (slide - most) * rise}


## [param piece]'s extent placed by [param placed]: the corners of its
## mesh's convex hull, which the WeaponHold keeps off the ground (#74).
static func weapon_extent(piece: GearPiece, placed: Transform3D) -> PackedVector3Array:
	var points := PackedVector3Array()
	var mesh := piece.get_mesh()
	if mesh == null:
		return points
	var hull := mesh.create_convex_shape(true, false) as ConvexPolygonShape3D
	for point in hull.points:
		points.append(placed * point)
	return points


## Where a rigid head piece goes in the head bone's space: the unshaped
## body's bind pose for the head (so the piece follows the head joint as the
## shapes move it), scaled and moved by the head fit of [param weights]
## (CharacterAppearance.head_fit) about the neutral head joint, at the race's size.
static func head_transform(model: Node, weights: Dictionary) -> Transform3D:
	var skin := CharacterAppearance.original_skin(model)
	var bind := Transform3D.IDENTITY
	if skin != null:
		for i in skin.get_bind_count():
			if skin.get_bind_name(i) == HEAD_BONE:
				bind = skin.get_bind_pose(i)
	var joint := bind.affine_inverse() * Vector3.ZERO
	var fit := CharacterAppearance.head_fit(weights)
	var shaped := Transform3D(Basis.from_scale(Vector3.ONE * fit.scale), joint + fit.offset) \
			* Transform3D(Basis.IDENTITY, -joint)
	return (bind * shaped).scaled(Vector3.ONE * CharacterAppearance.size_of(model))


static func _place(skeleton: Skeleton3D, node: Node, piece: GearPiece) -> void:
	match piece.kind:
		"rigid":
			var mesh_instance: MeshInstance3D = node.get_node("Piece")
			mesh_instance.transform = head_transform(skeleton, CharacterAppearance.applied_weights(skeleton))
		"weapon":
			var grip: Node3D = node.get_node("Grip")
			grip.transform = held_transform(skeleton)
			var hold := skeleton.get_node_or_null(HOLD_NODE) as WeaponHold
			if hold != null:
				var size := weapon_size(skeleton)
				hold.handle_point = grip.transform.origin
				hold.handle_axis = grip.transform.basis.y.normalized()
				hold.handle_radius = piece.handle_radius() * size
				hold.carry_direction = carry_direction(piece)
				hold.reach = (piece.length - piece.grip_from_end) * size
				hold.upright = piece.carry_upright
				hold.upright_drop = 0.0
				hold.fit()
				if piece.carry_upright:
					var slide := upright_slide(piece, skeleton, hold, grip.transform)
					grip.get_node("Piece").position = Vector3(0.0, -slide.slide, 0.0)
					hold.upright_drop = slide.drop
					hold.handle_radius = piece.handle_radius_at(slide.slide) * size
					hold.reach = (piece.length - piece.grip_from_end - slide.slide) * size
					hold.fit()
				var mesh_instance: MeshInstance3D = grip.get_node("Piece")
				hold.extent = weapon_extent(piece, grip.transform * mesh_instance.transform)
		"hung":
			var hold := skeleton.get_node(LANTERN_HOLD_NODE) as LanternHold
			var grip := grip_transform(skeleton, "Left")
			hold.handle_point = grip.origin
			hold.handle_axis = grip.basis.y.normalized()
			hold.handle_radius = LANTERN_WIRE
			hold.size = weapon_size(skeleton) * piece.size
			hold.fit()


## Hides what [param model]'s gear covers and shows the rest: the body
## zones, the face, the hair and the beard. Wearing and taking off a piece
## does it; CharacterHair calls it when it puts a style on.
static func update_hidden(model: Node) -> void:
	var skeleton := _skeleton(model)
	if skeleton != null:
		_update_hidden(skeleton)


static func _update_hidden(skeleton: Skeleton3D) -> void:
	var mask := zone_mask(hidden_zones(skeleton))
	for mesh_name in ZONE_MESHES:
		var mesh := skeleton.find_child(mesh_name, true, false) as GeometryInstance3D
		if mesh != null:
			mesh.set_instance_shader_parameter(HIDDEN_ZONES_PARAMETER, mask)
	var over := zone_mask(hidden_zones(skeleton, false))
	var tucked := 0
	if skeleton.has_node(NODE_PREFIX + "under_bottom") or over & zone_mask([TORSO_ZONE]):
		tucked = 1 << TUCKED_ZONE
	for slot in GearPiece.UNDER_SLOTS:
		var under := skeleton.get_node_or_null(NODE_PREFIX + slot) as GeometryInstance3D
		if under != null:
			under.set_instance_shader_parameter(HIDDEN_ZONES_PARAMETER, over | tucked)
	var face := hides(skeleton, "face")
	for mesh_name in FACE_MESHES:
		var mesh := skeleton.find_child(mesh_name, true, false) as Node3D
		if mesh != null:
			mesh.visible = not face
	CharacterFace.show_mouth(skeleton)
	var hair := hides(skeleton, "hair")
	for node in skeleton.get_children():
		if node is Node3D and String(node.name).begins_with(HAIR_PREFIX):
			node.visible = not hair
	var beard := skeleton.get_node_or_null(BEARD_NODE) as Node3D
	if beard != null:
		beard.visible = not face


## Whether [param skin]'s binds name the same bones, in the same order, as
## [param body]'s (the gear's names may be the build script's; the bone map
## turns them into the skeleton's).
static func _same_binds(body: Skin, skin: Skin) -> bool:
	if body == null or skin == null or body.get_bind_count() != skin.get_bind_count():
		return false
	var bone_map: BoneMap = load(GearPiece.BONE_MAP_PATH)
	for i in body.get_bind_count():
		var name := skin.get_bind_name(i)
		var mapped := bone_map.find_profile_bone_name(name)
		if body.get_bind_name(i) != (mapped if mapped != &"" else name):
			return false
	return true


static func _rest_origin(skeleton: Skeleton3D, bone_name: StringName) -> Vector3:
	var bone := skeleton.find_bone(bone_name)
	return skeleton.get_bone_global_rest(bone).origin if bone >= 0 else Vector3.ZERO


static func _skeleton(model: Node) -> Skeleton3D:
	return CharacterAppearance._skeleton(model)
