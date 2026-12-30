class_name GuardTree
extends Node3D
## A guard tree (#460; docs/design/trees-and-foliage.md, "The guard trees"): it sways as any tree, wakes when somebody comes near, turns its limbs to them and lifts one, and brings it down where they
## stand when they come within its [member reach]. The limbs pass through whoever is there: what a blow does to them is for who listens to [signal struck] (#461).
##
## It is one of the kinds that tools/guard_shapes.gd makes, a mesh with a skeleton: the trunk is three bones, and each limb [constant PARTS] of them in a row. [method pose] lays those from the shoulder to
## where the club is, in one bow that is always as long as the limb; so all that moves here is where the clubs are. The tool lays the limbs with it too.
##
## [WonderField] has one of these for each that stands on the continent, and gives it the [member walker]. What is farther off than [constant MOVES_WITHIN] stands still, and costs nothing.

## It has noticed somebody, and lifts a limb.
signal woke(tree: GuardTree)
## A club came down at that place in the world, on the ground: within half a metre and a bit of it, one is under it.
signal struck(tree: GuardTree, place: Vector3)
## Nobody has been near for a while.
signal settled(tree: GuardTree)

## How a kind's scene says how far it reaches, for one of size 1, and what limbs it has: of each "shoulder", where it turns, in metres; "long", from there to the middle of its club; "rest", where that hangs
## by itself, as [method pose] has it; and "bone", the first of its bones.
const REACH := &"reach"
const LIMBS := &"limbs"
## Bones in a limb, and how much of its bend lies before each but the first: it has an elbow.
const PARTS := 9
const BENDS: Array[float] = [0.07, 0.17, 0.24, 0.2, 0.13, 0.09, 0.06, 0.04]
## The bones of the trunk, from the ground up: the limbs hang on the last.
const TRUNK: Array[StringName] = [&"foot", &"waist", &"shoulders"]
## How far from it one is noticed, and how far one has to be before it settles, in metres beyond its reach; and after how many seconds.
const WAKES := 5.5
const SETTLES := 9.0
const SETTLES_AFTER := 2.5
## Up to so many metres it sways and moves.
const MOVES_WITHIN := 70.0
## Metres from the middle of the trunk within which no club comes down: it would hit its own roots.
const NEAREST := 2.5
## How wide a club is to one side.
const CLUB := 0.55
## Seconds that a limb is held up at least before it comes down; and that it draws back, falls and lies there, from and to.
const WARNS := 1.1
const DRAWS_BACK := Vector2(0.65, 0.95)
const FALLS := Vector2(0.68, 0.8)
const LIES := Vector2(0.45, 1.0)
## The fall begins slowly and ends fast: the power of the time by which it goes.
const HEAVY := 2.5
## Seconds between two blows, from when the first lies on the ground.
const PAUSES := Vector2(0.9, 2.4)
## How far beside whom it is for a blow comes down at most, in metres.
const BESIDE := 0.9
## The ways to strike: straight down, across from one side or the other, and with two limbs.
enum Blow { DOWN, FROM_LEFT, FROM_RIGHT, BOTH }
## The player's graphics setting "lod" -> how many times as far the levels of detail reach.
const FARTHER := {"low": 0.6, "medium": 1.0, "high": 1.4, "ultra": 1.8}
## Metres up to which each level of detail goes, on Medium.
const LEVELS: Array[float] = [26.0, 65.0, 900.0]
## Metres from a blow within which the ground is felt to shake, and by how much the camera moves, in metres, right beside it.
const FELT := 16.0
const SHAKES := 0.075

## A limb, and what it does. "at" is where its club is from its shoulder, as in [method pose].
class Limb:
	enum Does { HANGS, LIFTED, DRAWS_BACK, FALLS, LIES }
	var shoulder: Vector3
	var long: float
	var rest: Vector3
	var bone: int
	## Which way it grows, as an angle.
	var out: float
	var at: Vector3
	var speed := Vector3.ZERO
	var whip := 0.0
	var does := Does.HANGS
	## Seconds since it does that, and how long it takes.
	var since := 0.0
	var takes := 0.0
	var from: Vector3
	var to: Vector3
	var place: Vector3
	## Where its blow comes from: how far aside, as an angle.
	var aside := 0.0
	## How far beside whom it is for it comes down.
	var beside := Vector2.ZERO
	var chance: float

## Who it watches, or null.
var walker: Node3D
## The camera that feels its blows, or null.
var camera: Camera3D
## A key of [constant FARTHER].
var quality := "medium":
	set(value):
		quality = value
		_set_levels()
## How high the ground is at a place in the world: float(Vector3). Without it, it is level.
var ground := Callable()
## Its name, and how far from its middle a club can come down, in metres.
var title := ""
var reach := 0.0
var awake := false

var _skeleton: Skeleton3D
var _limbs: Array[Limb] = []
var _trunk: Array[Transform3D] = []
var _was_posed := false
var _time := 0.0
var _alone := 0.0
## How awake it is, 0 to 1; and how long it has been, in seconds.
var _awakes := 0.0
var _awake_for := 0.0
## How far the trunk leans, along x and z, and is turned, as angles; and how fast that changes.
var _lean := Vector3.ZERO
var _lean_speed := Vector3.ZERO
## What the blows add to that lean.
var _push := Vector2.ZERO
## The limb that is up, that which struck last, how it did, and in how many seconds the next is lifted.
var _lifted: Limb
var _last: Limb
var _last_blow := Blow.DOWN
var _until_next := 0.0
var _shown_for := 0.0
var _chance := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()
var _dust: GuardDust
var _shaken := 0.0
var _shake := 0.0
var _shake_time := 0.0


## The guard tree of that [param scene], or null when it is of another kind.
static func of(scene: PackedScene, stands := Transform3D.IDENTITY) -> GuardTree:
	var shape: Node3D = scene.instantiate()
	if not shape.has_meta(LIMBS):
		shape.free()
		return null
	var tree := GuardTree.new()
	tree.transform = stands
	tree._take(shape)
	return tree


func _take(shape: Node3D) -> void:
	name = "Guard"
	reach = shape.get_meta(REACH) * transform.basis.get_scale().x
	# What is solid of it is of who puts it there.
	for body in shape.find_children("*", "StaticBody3D", false, false):
		body.free()
	_skeleton = shape.get_node(^"Skeleton")
	add_child(shape)
	_chance.seed = hash(position)
	_noise.seed = _chance.randi() % 10000
	_noise.frequency = 1.0
	for bone in TRUNK:
		_trunk.append(_skeleton.get_bone_rest(_skeleton.find_bone(bone)))
	for about: Dictionary in shape.get_meta(LIMBS):
		var limb := Limb.new()
		limb.shoulder = about.shoulder
		limb.long = about.long
		limb.rest = about.rest
		limb.bone = about.bone
		limb.out = atan2(limb.shoulder.z, limb.shoulder.x)
		limb.at = limb.rest
		limb.chance = _chance.randf()
		_limbs.append(limb)
	_set_levels()


func _set_levels() -> void:
	if get_child_count() == 0:
		return
	var from := 0.0
	for level in LEVELS.size():
		var part: MeshInstance3D = get_child(0).find_children("*_LOD%d" % level, "MeshInstance3D", false, false)[0]
		part.visible = true
		part.visibility_range_begin = from
		from = LEVELS[level] * FARTHER[quality]
		part.visibility_range_end = from


# -- How a limb lies ---------------------------------------------------------------

## The bones of a limb that is [param long] metres from its [param shoulder] to the middle of its club, when that is at [param at] from there: x is the way to it, as an angle from x over z, y how
## many metres it is off, and z how many higher. The y of each bone goes along it. With a [param whip] the end of the limb stays behind, as an angle, upwards.
static func pose(shoulder: Vector3, at: Vector3, long: float, whip := 0.0) -> Array[Transform3D]:
	var to := Vector2(at.y, at.z).limit_length(0.995 * long)
	var angles := PackedFloat32Array()
	angles.resize(PARTS)
	var part := long / PARTS
	# The more it bends, the nearer is its end: how much it has to.
	var low := 0.0
	var high := 5.2
	var end := Vector2.ZERO
	for i in 15:
		var bend := (low + high) / 2.0
		end = _bow(bend, whip, part, angles)
		if end.length() > to.length():
			low = bend
		else:
			high = bend
	var turn := to.angle() - end.angle()
	var way := Vector3(cos(at.x), 0.0, sin(at.x))
	var side := way.cross(Vector3.UP)
	var found: Array[Transform3D] = []
	var place := shoulder
	for angle in angles:
		var along := way * cos(turn + angle) + Vector3.UP * sin(turn + angle)
		found.append(Transform3D(Basis(side, along, side.cross(along)), place))
		place += along * part
	return found


static func _bow(bend: float, whip: float, part: float, angles: PackedFloat32Array) -> Vector2:
	var end := Vector2.ZERO
	var bent := 0.0
	for i in PARTS:
		if i > 0:
			bent += BENDS[i - 1]
		var along := float(i) / (PARTS - 1)
		angles[i] = whip * along * along - bend * bent
		end += Vector2.from_angle(angles[i]) * part
	return end


## Where the club of a limb with that [param shoulder] is, in the tree, when it is at [param at].
static func club_at(shoulder: Vector3, at: Vector3) -> Vector3:
	return shoulder + Vector3(cos(at.x) * at.y, at.z, sin(at.x) * at.y)


static func _from_shoulder(shoulder: Vector3, place: Vector3) -> Vector3:
	var off := place - shoulder
	return Vector3(atan2(off.z, off.x), Vector2(off.x, off.z).length(), off.y)


# -- What it does ------------------------------------------------------------------

func _process(delta: float) -> void:
	_shake_camera(delta)
	var there := Vector3.INF
	if is_instance_valid(walker) and walker.is_inside_tree():
		there = global_transform.affine_inverse() * walker.global_position
	var size := global_transform.basis.get_scale().x
	var away := Vector2(there.x, there.z).length() * size if there.is_finite() and absf(there.y) < reach else INF
	if away > MOVES_WITHIN and not awake and _awakes <= 0.0:
		if _was_posed:
			_was_posed = false
			_skeleton.reset_bone_poses()
		return
	_time += delta
	_watch(away, delta)
	var yaw := atan2(there.z, there.x) if there.is_finite() else 0.0
	if awake:
		_choose(yaw, away, delta)
	for limb in _limbs:
		_move(limb, there, yaw, away, size, delta)
	_bend_trunk(yaw, delta)
	_pose()


func _watch(away: float, delta: float) -> void:
	if not awake and away < reach + WAKES:
		awake = true
		_alone = 0.0
		_awake_for = 0.0
		_until_next = _chance.randf_range(0.15, 0.4)
		woke.emit(self)
		_crumble()
	elif awake:
		_awake_for += delta
		_alone = 0.0 if away < reach + SETTLES else _alone + delta
		if _alone > SETTLES_AFTER and _limbs.all(func(limb: Limb) -> bool: return limb.does in [Limb.Does.HANGS, Limb.Does.LIFTED]):
			awake = false
			_put_down()
			settled.emit(self)
	_awakes = move_toward(_awakes, float(awake), delta / (1.3 if awake else 4.5))


## Lifts a limb, and has it come down when one is within reach and was warned.
func _choose(yaw: float, away: float, delta: float) -> void:
	if _lifted == null:
		_until_next -= delta
		if _until_next <= 0.0:
			_lifted = _nearest_to(yaw)
			if _lifted != null:
				_do(_lifted, Limb.Does.LIFTED, 0.0)
				_lifted.aside = _chance.randf_range(-0.25, 0.25)
				_shown_for = _chance.randf_range(3.5, 7.0)
		return
	if away > reach:
		# It shakes one, and then another, at who stays outside.
		if _lifted.since > _shown_for or absf(angle_difference(_lifted.out, yaw)) > 1.9:
			_put_down()
			_until_next = _chance.randf_range(0.2, 0.8)
		return
	if _lifted.since < WARNS or _awakes < 0.95:
		return
	var limb := _lifted
	_lifted = null
	_last = limb
	var other := _nearest_to(yaw)
	var ways: Array = Blow.values().filter(func(way: Blow) -> bool: return way != _last_blow and (way != Blow.BOTH or other != null))
	var blow: Blow = ways[_chance.randi() % ways.size()]
	if blow != Blow.BOTH:
		other = null
	_last_blow = blow
	limb.beside = Vector2.from_angle(_chance.randf() * TAU) * BESIDE * sqrt(_chance.randf())
	limb.aside = {Blow.DOWN: 0.0, Blow.FROM_LEFT: -0.85, Blow.FROM_RIGHT: 0.85, Blow.BOTH: 0.0}[blow] + _chance.randf_range(-0.12, 0.12)
	_do(limb, Limb.Does.DRAWS_BACK, _chance.randf_range(DRAWS_BACK.x, DRAWS_BACK.y))
	if other != null:
		# To the other side of whom it is for.
		other.beside = -limb.beside.normalized() * 1.5
		other.aside = _chance.randf_range(-0.15, 0.15)
		_do(other, Limb.Does.DRAWS_BACK, limb.takes + _chance.randf_range(0.1, 0.25))
	_until_next = limb.takes + FALLS.y + _chance.randf_range(PAUSES.x, PAUSES.y)


## The free limb that can best reach that way, and rather not the one that struck last; or null.
func _nearest_to(yaw: float) -> Limb:
	var best: Limb = null
	var least := 1.95
	for limb in _limbs:
		if limb.does != Limb.Does.HANGS or limb.since < 0.8 and _awake_for > 1.0:
			continue
		var off := absf(angle_difference(limb.out, yaw)) + _chance.randf() * 0.3 + (0.7 if limb == _last else 0.0)
		if off < least:
			least = off
			best = limb
	return best


func _put_down() -> void:
	if _lifted != null:
		_do(_lifted, Limb.Does.HANGS, 0.0)
		_lifted = null


func _do(limb: Limb, does: Limb.Does, takes: float) -> void:
	limb.does = does
	limb.since = 0.0
	limb.takes = takes
	limb.from = limb.at
	limb.speed = Vector3.ZERO if does != Limb.Does.HANGS and does != Limb.Does.LIFTED else limb.speed


func _move(limb: Limb, there: Vector3, yaw: float, away: float, size: float, delta: float) -> void:
	limb.since += delta
	var toward := limb.out + clampf(angle_difference(limb.out, yaw), -1.75, 1.75)
	var done := clampf(limb.since / maxf(limb.takes, 0.001), 0.0, 1.0)
	match limb.does:
		Limb.Does.HANGS:
			var wanted := limb.rest + _sway(limb)
			# Awake, it hangs as an arm that is about to do something.
			var ready := Vector3(limb.rest.x + clampf(angle_difference(limb.rest.x, yaw), -1.0, 1.0) * 0.65, lerpf(limb.rest.y, 0.5 * limb.long, 0.55), limb.rest.z + 0.12 * limb.long + 0.12 * sin(_time * 1.7 + limb.chance * TAU))
			_spring(limb, _toward(wanted, ready, _awakes), (1.5 if awake else 1.0) * smoothstep(0.0, 2.2, limb.since + 0.25), delta)
			limb.whip = move_toward(limb.whip, 0.0, delta)
		Limb.Does.LIFTED:
			var up := Vector3(toward + limb.aside, 0.27 * limb.long, 0.6 * limb.long)
			# It trembles with the effort.
			up += Vector3(0.035 * sin(_time * 3.1), 0.05 * sin(_time * 7.3), 0.09 * sin(_time * 5.3 + 1.0)) * smoothstep(0.6, 1.4, limb.since)
			_spring(limb, up, 3.0, delta)
		Limb.Does.DRAWS_BACK:
			if there.is_finite():
				limb.place = _aim(limb, there, size)
			var turn := lerpf(1.95, 1.35, absf(limb.aside) / 0.9)
			var back := Vector3(limb.out + clampf(angle_difference(limb.out, _from_shoulder(limb.shoulder, limb.place).x), -1.75, 1.75) + limb.aside, 0.64 * limb.long * cos(turn), 0.64 * limb.long * sin(turn))
			limb.at = _toward(limb.from, back, smoothstep(0.0, 1.0, done))
			limb.whip = lerpf(limb.whip, 0.25, 1.0 - exp(-4.0 * delta))
			if done >= 1.0:
				if away > reach:
					# Who is out of its reach by now is let go.
					_do(limb, Limb.Does.HANGS, 0.0)
					return
				_do(limb, Limb.Does.FALLS, _chance.randf_range(FALLS.x, FALLS.y))
				limb.to = _from_shoulder(_shoulder_of(limb), limb.place)
		Limb.Does.FALLS:
			var fallen := pow(done, HEAVY)
			# Round its shoulder, and longer on the way.
			var start := Vector2(limb.from.y, limb.from.z)
			var end := Vector2(limb.to.y, limb.to.z)
			var turned := lerpf(start.angle(), end.angle(), fallen)
			var long := lerpf(start.length(), end.length(), smoothstep(0.0, 1.0, fallen))
			long = maxf(long, minf(start.length(), end.length())) + 0.1 * limb.long * sin(PI * fallen)
			limb.at = Vector3(limb.from.x + angle_difference(limb.from.x, limb.to.x) * smoothstep(0.0, 0.9, fallen), long * cos(turned), long * sin(turned))
			limb.whip = 0.25 + 0.75 * sin(PI * clampf(fallen * 0.85, 0.0, 1.0)) - 0.25 * fallen
			if done >= 1.0:
				_land(limb, size)
		Limb.Does.LIES:
			# It bounces, once and a little.
			limb.at = limb.to + Vector3(0.0, 0.0, 0.3 * exp(-7.0 * limb.since) * absf(sin(12.0 * limb.since)))
			limb.whip = lerpf(limb.whip, -0.12 * exp(-6.0 * limb.since), 1.0 - exp(-16.0 * delta))
			if done >= 1.0:
				_do(limb, Limb.Does.HANGS, 0.0)


## Between two places of a club, round by the shorter way.
static func _toward(from: Vector3, to: Vector3, share: float) -> Vector3:
	return Vector3(from.x + angle_difference(from.x, to.x) * share, lerpf(from.y, to.y, share), lerpf(from.z, to.z, share))


## Has the limb go to where it is wanted, without swinging past it; it goes by jerks, as wood that creaks.
func _spring(limb: Limb, wanted: Vector3, quick: float, delta: float) -> void:
	var off := Vector3(angle_difference(limb.at.x, wanted.x), wanted.y - limb.at.y, wanted.z - limb.at.z)
	var jerks := lerpf(1.0, 0.3 + 1.2 * smoothstep(-0.25, 0.35, _noise.get_noise_2d(_time * 2.6, 40.0 * limb.chance)), _awakes)
	var step := minf(delta, 0.05) * jerks
	limb.speed += (off * quick * quick - limb.speed * 2.0 * quick) * step
	limb.at += limb.speed * step


func _sway(limb: Limb) -> Vector3:
	var wind: Wind = get_tree().get_first_node_in_group(Wind.GROUP)
	var strong := Wind.on(Wind.BENDS, wind.strength) if wind != null else 1.0
	var at := 60.0 * limb.chance
	return Vector3(0.05 * _noise.get_noise_2d(_time * 0.35, at), 0.35 * _noise.get_noise_2d(_time * 0.4, at + 9.0), 0.45 * _noise.get_noise_2d(_time * 0.45, at + 18.0)) * strong


## Where the blow of that limb is to come down, in the tree: near who is [param there], and never where it can't reach.
func _aim(limb: Limb, there: Vector3, size: float) -> Vector3:
	var to := Vector2(there.x, there.z) + limb.beside / size
	var far := to.length()
	to = to.normalized() * clampf(far, NEAREST, reach / size - CLUB) if far > 0.01 else Vector2.from_angle(limb.out) * NEAREST
	var place := Vector3(to.x, 0.0, to.y)
	place.y = _ground_at(place) + 0.55 * CLUB
	var shoulder := _shoulder_of(limb)
	var off := place - shoulder
	var most := 0.985 * limb.long
	if off.length() > most:
		# As far that way as it is long.
		var level := sqrt(maxf(most * most - off.y * off.y, 0.0))
		off = Vector3(off.x, 0.0, off.z).normalized() * level + Vector3.UP * off.y
		place = shoulder + off
	return place


## How high the ground is at a place in the tree, there.
func _ground_at(place: Vector3) -> float:
	if not ground.is_valid():
		return 0.0
	var high: float = ground.call(global_transform * place)
	return (high - global_position.y) / global_transform.basis.get_scale().y if is_finite(high) else 0.0


func _land(limb: Limb, size: float) -> void:
	limb.at = limb.to
	_do(limb, Limb.Does.LIES, _chance.randf_range(LIES.x, LIES.y))
	limb.speed = Vector3.ZERO
	_push += Vector2(cos(limb.to.x), sin(limb.to.x)) * 0.9
	var place := global_transform * (limb.place + Vector3.DOWN * 0.55 * CLUB)
	_raise_dust().burst(place, size)
	if is_instance_valid(camera):
		_shake = maxf(_shake, SHAKES * pow(1.0 - clampf(camera.global_position.distance_to(place) / FELT, 0.0, 1.0), 1.5))
		_shake_time = 0.0
	struck.emit(self, place)


func _raise_dust() -> GuardDust:
	if _dust == null:
		_dust = GuardDust.new()
		add_child(_dust)
	return _dust


## Bark that comes off where the limbs begin to move.
func _crumble() -> void:
	for limb in _limbs:
		_raise_dust().crumble(global_transform * (limb.shoulder * Vector3(1.6, 1.0, 1.6)))


func _shake_camera(delta: float) -> void:
	if not is_instance_valid(camera) or _shake <= 0.0 and _shaken == 0.0:
		return
	_shake_time += delta
	var now := _shake * exp(-7.0 * _shake_time) * cos(52.0 * _shake_time) if _shake_time < 0.8 else 0.0
	camera.v_offset += now - _shaken
	_shaken = now
	if _shake_time >= 0.8:
		_shake = 0.0


# -- The trunk ---------------------------------------------------------------------

func _bend_trunk(yaw: float, delta: float) -> void:
	var leans := Vector2.from_angle(yaw) * 0.055 * _awakes
	for limb in _limbs:
		if limb.does == Limb.Does.DRAWS_BACK:
			leans -= Vector2.from_angle(_from_shoulder(limb.shoulder, limb.place).x) * 0.11
		elif limb.does == Limb.Does.FALLS:
			leans += Vector2.from_angle(limb.to.x) * 0.13
		elif limb.does == Limb.Does.LIES:
			leans += Vector2.from_angle(limb.to.x) * 0.1
	var wanted := Vector3(leans.x + 0.012 * _noise.get_noise_2d(_time * 0.3, 71.0), clampf(angle_difference(PI / 2.0, yaw), -1.0, 1.0) * 0.16 * _awakes, leans.y + 0.012 * _noise.get_noise_2d(_time * 0.3, 93.0))
	var step := minf(delta, 0.05)
	# Stiff, and it swings on a little when a club hits the ground.
	_lean_speed += Vector3(_push.x, 0.0, _push.y) * 0.45
	_push = Vector2.ZERO
	_lean_speed += ((wanted - _lean) * 30.0 - _lean_speed * 6.5) * step
	_lean += _lean_speed * step


## How the trunk is bent at that bone: each takes a share.
func _bent(bone: int) -> Transform3D:
	var share: float = [0.0, 0.45, 0.55][bone]
	var axis := Vector3(_lean.z, 0.0, -_lean.x) * share
	var turned := Basis(Vector3.UP, -_lean.y * share)
	if axis.length() > 1e-6:
		turned = Basis(axis.normalized(), axis.length()) * turned
	return _trunk[bone] * Transform3D(turned, Vector3.ZERO)


## Where the last bone of the trunk is, and as it was made.
func _shoulders(bent: bool) -> Transform3D:
	var found := Transform3D.IDENTITY
	for bone in TRUNK.size():
		found *= _bent(bone) if bent else _trunk[bone]
	return found


func _shoulder_of(limb: Limb) -> Vector3:
	return _shoulders(true) * (_shoulders(false).affine_inverse() * limb.shoulder)


func _pose() -> void:
	_was_posed = true
	for bone in TRUNK.size():
		var bent := _bent(bone)
		_skeleton.set_bone_pose_rotation(bone, bent.basis.get_rotation_quaternion())
	var hangs := _shoulders(true)
	var to_bone := hangs.affine_inverse()
	for limb in _limbs:
		var shoulder := hangs * (_shoulders(false).affine_inverse() * limb.shoulder)
		var parts := pose(shoulder, limb.at, limb.long, limb.whip)
		for i in PARTS:
			var part := to_bone * parts[i]
			_skeleton.set_bone_pose_position(limb.bone + i, part.origin)
			_skeleton.set_bone_pose_rotation(limb.bone + i, part.basis.get_rotation_quaternion())


## Where the club of the limb with that number is in the world, now: for tests and tools.
func club(number: int) -> Vector3:
	var limb := _limbs[number]
	return global_transform * club_at(_shoulder_of(limb), limb.at)


func limbs() -> int:
	return _limbs.size()


## Whether a limb is up, or on its way down.
func threatens() -> bool:
	return _limbs.any(func(limb: Limb) -> bool: return limb.does in [Limb.Does.LIFTED, Limb.Does.DRAWS_BACK, Limb.Does.FALLS])


func _exit_tree() -> void:
	if is_instance_valid(camera):
		camera.v_offset -= _shaken
	_shaken = 0.0
	_shake = 0.0
