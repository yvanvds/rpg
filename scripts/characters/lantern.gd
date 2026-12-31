class_name Lantern
extends Node3D
## A lantern that hangs from a hand by its handle (docs/design/gear.md, "The lantern"; #507): its model and its light.
## CharacterGear puts one under the left hand for a piece of the kind "hung", and [LanternHold] has it hang there
## ([method hang]) once it has posed the arm: upright whatever the arm does, and swaying a little with each step.
##
## Set [member burning] to light it and to put it out. The flame in the glass and the light come on together.
##
## The light stays where the flame is in each frame. It can be a child of another node ([method house_light]): what hides
## the player from a camera that is too near doesn't put out the light round them.

## The render layer of the lantern and of who carries it, which its light casts no shadow of ([method spare]): the flame is
## inside the one, and so near to the other that their shadow would be a whole side of a cave, and that of the arm all over its roof.
const RENDER_LAYER := 1 << 17
const COLOR := Color(1.0, 0.7, 0.4)
const REACH := 13.0
const STRENGTH := 2.6
## What is left of it in full daylight, where one hardly sees a flame. In a cave there is none ([member SunCycle.fill_share]).
const BY_DAY := 0.3
## Slower than light fades by itself, so that the ground far off gets some and what is near isn't glaring.
const FADES := 0.9
## What comes back from all round of its light, to who carries it: one looks at their back, where the flame doesn't shine. It is
## a light for them alone, so far above the hand and behind it, in metres.
const COMES_BACK := 0.55
const COMES_FROM := Vector3(-0.3, 1.5, -1.3)
const COMES_WITHIN := 4.0
## How bright the flame in the glass is (painterly_glass.gdshader).
const FLAME := 6.0
const BURNING_PARAMETER := &"burning"
## Seconds in which it comes on and goes out.
const LIGHTS_IN := 0.3
## It hangs as a weight on a thread this long, in metres: longer than it is, so that it sways slowly, and how soon it comes to rest.
const THREAD := 0.45
const CALMS := 5.0
## The most that it leans, in radians.
const LEANS := deg_to_rad(11.0)
## A hand that is this far away at once, in metres, was put there, and nothing sways by that.
const PUT := 0.6

var burning := false
var light := OmniLight3D.new()
var back_light := OmniLight3D.new()

var _model := MeshInstance3D.new()
var _flame := Vector3.ZERO
var _lit := 0.0
## Where the weight is and how fast it goes, in the world and level: it hangs below the hand.
var _weight := Vector2.INF
var _speed := Vector2.ZERO
var _hand := Vector2.ZERO


## The lantern of [param piece], a piece of the kind "hung".
func _init(piece: GearPiece = null) -> void:
	name = "Lantern"
	# The hand moves in each frame, and not with the physics (#354).
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	light.name = "LanternLight"
	light.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	light.top_level = true
	light.light_color = COLOR
	light.omni_range = REACH
	light.omni_attenuation = FADES
	light.light_specular = 0.3
	light.light_size = 0.03
	light.shadow_enabled = true
	light.shadow_bias = 0.05
	light.shadow_caster_mask = 0xFFFFFFFF & ~RENDER_LAYER
	ListShadows.have_near(light)
	# Global illumination follows a light only after a while: it would leave a trail.
	light.light_bake_mode = Light3D.BAKE_DISABLED
	light.light_volumetric_fog_energy = 0.4
	light.hide()
	add_child(light)
	back_light.name = "BackLight"
	back_light.light_color = COLOR
	back_light.omni_range = COMES_WITHIN
	back_light.light_specular = 0.0
	back_light.light_cull_mask = RENDER_LAYER
	back_light.light_bake_mode = Light3D.BAKE_DISABLED
	back_light.light_volumetric_fog_energy = 0.0
	back_light.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	back_light.top_level = true
	back_light.hide()
	add_child(back_light)
	_model.name = "Piece"
	_model.layers = RENDER_LAYER
	add_child(_model)
	if piece != null:
		_model.mesh = piece.get_mesh()
		_model.position = -piece.hangs_at
		_flame = piece.flame - piece.hangs_at


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(light) and light.get_parent() != self:
		light.queue_free()


## Has [param node] keep the light, which goes away with the lantern all the same.
func house_light(node: Node) -> void:
	light.reparent(node, false)


## Has what is drawn of [param model] cast no shadow by a lantern's light, and get what comes back of it.
static func spare(model: Node) -> void:
	for part: GeometryInstance3D in model.find_children("*", "GeometryInstance3D", true, false):
		part.layers = RENDER_LAYER


## How much of its light it gives now, 0 to 1.
func get_lit() -> float:
	return _lit


func _process(delta: float) -> void:
	_lit = move_toward(_lit, 1.0 if burning else 0.0, delta / LIGHTS_IN)
	light.visible = _lit > 0.0
	var strong := _lit * lerpf(1.0, BY_DAY, _daylight())
	light.light_energy = STRENGTH * strong
	back_light.visible = light.visible
	back_light.light_energy = COMES_BACK * strong
	_model.set_instance_shader_parameter(BURNING_PARAMETER, FLAME * _lit)


## How much daylight there is here, 0 to 1.
func _daylight() -> float:
	var cycle := get_tree().get_first_node_in_group(SunCycle.GROUP) as SunCycle
	return SunCycle.shown_twilight * cycle.fill_share if cycle != null else 0.0


## Hangs it in a hand that is at [param hand] in the world as this frame shows it, its handle along [param along], and
## [param held] is where the node above this one is. Who carries it faces the way of [param facing]'s +Z.
func hang(delta: float, hand: Vector3, along: Vector3, held: Transform3D, size: float, facing: Basis) -> void:
	_sway(delta, Vector2(hand.x, hand.z))
	var leans := (_weight - _hand) / THREAD
	leans = leans.limit_length(tan(LEANS))
	var up := Vector3(-leans.x, 1.0, -leans.y).normalized()
	var side := along - up * along.dot(up)
	side = side.normalized() if side.length_squared() > 0.0001 else up.cross(Vector3.BACK).normalized()
	var hangs := Transform3D(Basis(side, up, side.cross(up)).scaled(Vector3.ONE * size), hand)
	transform = held.affine_inverse() * hangs
	light.global_position = hangs * _flame
	back_light.global_position = hand + facing * COMES_FROM


func _sway(delta: float, hand: Vector2) -> void:
	if not _weight.is_finite() or hand.distance_to(_hand) > PUT:
		_weight = hand
		_speed = Vector2.ZERO
		_hand = hand
		return
	if delta <= 0.0:
		return
	var from := _hand
	var goes := (hand - from) / delta
	var steps := ceili(minf(delta, 0.1) * 120.0)
	var each := minf(delta, 0.1) / steps
	for i in steps:
		var at := from.lerp(hand, float(i + 1) / steps)
		_speed += ((at - _weight) * 9.8 / THREAD + (goes - _speed) * CALMS) * each
		_weight += _speed * each
	_hand = hand
