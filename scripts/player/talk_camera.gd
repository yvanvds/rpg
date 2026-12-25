class_name TalkCamera
extends Camera3D
## The camera of a talk (docs/design/conversation.md, "The camera"; #314): it shows the
## faces of the player and the NPC, both close, and the free part of the screen above the
## panel is theirs. A child of the [Player], whose own camera it takes over from.
##
## [codeblock]
## player.talk_camera.begin([npc], panel)   # Eases in from where the camera was.
## player.talk_camera.end()                 # And back to the player's own camera.
## [/codeblock]
##
## It stands beside the two, so that both faces are seen, a little on the player's side:
## the NPC's face more from the front. It looks for a place where nothing is before the
## faces or round itself ([SightBlockers]), on either side of them and at several angles,
## with a wider lens where there is little room. Only when none is free does it look past
## the player's shoulder at the NPC alone, and in the narrowest corner through the player's
## eyes. When something comes to stand in the way it goes to another place, and from a
## lesser place it goes back to a better one.
##
## With several NPCs, a hearing, it stands behind the player's shoulder and shows all of
## their faces, whoever speaks.
##
## Every change is one movement: it goes round the player, on the side where the NPC is
## not, and comes nearer where something is in its way, in one bend and at an even pace (#351). It
## follows who moves by a spring. When the player steps up to the NPC ([TalkStep]) it goes at once
## to where it has to be then.

## What a place shows: both faces, the NPC past the player's shoulder, or the NPC as the
## player sees it.
enum Kind { FACES, SHOULDER, EYES }

## How long it takes to go in, back, and to another place, in seconds.
const IN_SEC := 1.1
const OUT_SEC := 0.8
const MOVE_SEC := 1.2
## It takes longer than that where it has to go further round, in degrees per second.
const TURN_RATE := 150.0
## The most of the screen's height that the NPC's head takes, from chin to crown, and the
## player's; and both of them where they go on either side of a tall panel.
const HEAD_SIZE := 0.25
const PLAYER_HEAD_SIZE := 0.31
const BESIDE_HEAD_SIZE := 0.4
## The most for a judge's head at a hearing, where one may be much nearer than the other.
const HEARING_HEAD_SIZE := 0.33
## The lens, in degrees from top to bottom: the usual one, and a wide one that needs less room.
const LENS := 48.0
const WIDE_LENS := 64.0
## What the lens past the player's shoulder may be.
const SHOULDER_LENSES := Vector2(22.0, 75.0)
## The angle between the way from the middle to the player and the way to the camera, in
## degrees, the best first: 90 is right between them, less is on the player's side.
const ANGLES: Array[float] = [76.0, 66.0, 88.0, 56.0, 100.0]
## How high it looks down from, in degrees.
const LIFTS: Array[float] = [2.0, 16.0]
## Past the shoulder: how far behind the player's head, beside it and above it, in metres.
const SHOULDERS: Array[Vector3] = [Vector3(0.9, 0.56, 0.06), Vector3(0.9, 0.42, 0.06), Vector3(0.6, 0.4, 0.04),
		Vector3(0.3, 0.38, 0.02), Vector3(0.0, 0.36, 0.0)]
const HEARING_SHOULDERS: Array[Vector3] = [Vector3(1.2, 0.6, 0.12), Vector3(1.2, 0.95, 0.12), Vector3(1.2, 1.4, 0.2),
		Vector3(1.1, 0.4, 0.3), Vector3(0.7, 0.5, 0.06), Vector3(0.3, 0.38, 0.02), Vector3(0.0, 0.36, 0.0)]
## How much of half the screen is left to the player's shoulder then, from the middle.
const SHOULDER_PART := 0.4
## The part of the screen's width the faces may use, and how far they stay from the top and
## from the panel, all as shares of half the screen.
const USED_WIDTH := 0.93
const TOP_ROOM := 0.06
const PANEL_ROOM := 0.05
## Where the part of the screen for the faces begins, before the panel has been laid out.
const PANEL_GUESS := -0.5
## A panel that leaves less than this of the screen's height above it is not kept clear of
## as a whole: the faces then go on either side of it.
const LEAST_ABOVE := 0.5
## Nor when one is so much taller, in metres, that above the panel both would be small.
const TALLER := 0.4
## The room it needs round itself, and how close before it nothing may be, in metres.
const ROOM := 0.2
const BEFORE_LENS := 0.7
## How often it looks whether its view is still free, how long the view must be blocked before it
## leaves, and how long a better place must be free before it goes there, in seconds.
const CHECK_SEC := 0.25
const BLOCKED_SEC := 0.75
const BETTER_SEC := 1.5
## The rates it follows at, per second: a body that moves, the way the clip holds its head,
## and the panel.
const FOLLOW_RATE := 5.0
const SWAY_RATE := 0.8
const PANEL_RATE := 4.0
const GROUND_RATE := 8.0
## At how many steps of its way it looks what is there, and over which part of the way, twice
## before and twice after, it spreads coming nearer to get past something.
const WAY_STEPS := 48
const BEND := 0.15
## Then it goes at an even pace: turning by a radian counts as so many metres, and it looks at so
## many places how long its way is.
const TURN_AS_FAR := 1.5
const PACES := 192


## One of those whose faces it shows.
class Subject:
	extends RefCounted
	var who: Node3D
	var radius: float
	var place: Vector3
	var speed := Vector3.ZERO
	## From the body's place to the head.
	var head: Vector3

	func _init(person: Node3D) -> void:
		who = person
		radius = person.head_radius()
		place = _stands_at()
		head = _middle_of_head() - person.global_position

	func follow(delta: float) -> void:
		if not is_instance_valid(who) or not who.is_inside_tree():
			return
		# A critically damped spring, the same at any frame rate.
		var at := _stands_at()
		var offset := place - at
		var push := (speed + offset * FOLLOW_RATE) * delta
		var decay := exp(-FOLLOW_RATE * delta)
		place = at + (offset + push) * decay
		speed = (speed - push * FOLLOW_RATE) * decay
		head = head.lerp(_middle_of_head() - who.global_position, 1.0 - exp(-SWAY_RATE * delta))

	## Where they are, or, as the player steps up to the NPC, where they will be: one
	## movement of the camera for both.
	func _stands_at() -> Vector3:
		return (who as Player).get_talk_place() if who is Player else who.global_position

	func _middle_of_head() -> Vector3:
		return who.eye_position() - who.get_facing() * radius * 0.5

	func get_head() -> TalkFraming.Head:
		return TalkFraming.Head.new(place + head, radius)


## A place to stand, as seen from the people: it moves with them.
class Stand:
	extends RefCounted
	var kind: Kind
	## On which side of the way from the player to the NPC: 1 is the player's right.
	var side: float
	## For [constant Kind.FACES]: the angle and the lift, in degrees, and the lens.
	var angle := 0.0
	var lift := 0.0
	var lens := LENS
	## Whether the faces go on either side of the panel, and not above it.
	var beside := false
	## For [constant Kind.SHOULDER].
	var shoulder := Vector3.ZERO

	func _init(what: Kind, on_side: float) -> void:
		kind = what
		side = on_side

	func is_like(other: Stand) -> bool:
		return kind == other.kind and (kind == Kind.EYES or (side == other.side and angle == other.angle
				and lift == other.lift and beside == other.beside and lens == other.lens and shoulder == other.shoulder))


## A view as the movement goes through it: where the camera is round the player's head, and
## how it looks from there.
class Around:
	extends RefCounted
	var bearing: float
	var distance: float
	var height: float
	## How far it looks aside from the player's head.
	var aside: float
	var pitch: float
	var fov: float

	func _init(shot: TalkFraming.Shot, pivot: Vector3) -> void:
		var out := shot.position - pivot
		distance = Vector2(out.x, out.z).length()
		bearing = atan2(out.x, out.z) if distance > 0.01 else shot.yaw
		height = out.y
		aside = wrapf(shot.yaw - bearing, -PI, PI)
		pitch = shot.pitch
		fov = shot.fov

	func to_shot(pivot: Vector3) -> TalkFraming.Shot:
		return TalkFraming.Shot.new(pivot + Vector3(sin(bearing) * distance, height, cos(bearing) * distance),
				bearing + aside, pitch, fov)


## What it shows now. (In [method end] too, until it is back.)
var stand: Stand

var _player: Player
var _rig: Camera3D
var _me: Subject
var _them: Array[Subject] = []
var _panel: Control
## How far up the panel comes, from -1 to 1 (it goes there gently), and where it is.
var _panel_top := PANEL_GUESS
var _panel_part := Rect2()
## Whether the panel was tall when it last chose a place.
var _was_tall := false
var _blockers: SightBlockers
var _active := false
var _leaving := false
## The movement under way: where it began, how far it is (1: there), how long it takes, and
## how much nearer it comes at each of its steps to get past what is in the way.
var _from: Around
var _done := 1.0
var _takes := IN_SEC
var _nearer: PackedFloat32Array = []
## Then: how far it has gone at each of its paces, as a share of the whole way.
var _gone: PackedFloat32Array = []
## The player's place and that of their own camera, at the last physics step and the one before,
## and in between, as this frame shows them: those two move only with the physics.
var _steps: Array[PackedVector3Array] = []
var _here: Vector3
var _rig_at: Vector3
## The height the player stands at: it goes gently up a step.
var _ground := 0.0
## The bearing it goes to, without a jump where the circle closes.
var _bearing := 0.0
var _check_in := 0.0
var _blocked_for := 0.0
var _better: Stand
var _better_for := 0.0


func _ready() -> void:
	top_level = true
	set_process(false)
	set_physics_process(false)


## Shows [param npcs] and [param player], above [param panel], a control at the bottom of
## the screen. From another camera than [param rig], the player's own, it doesn't take over
## the screen.
func begin(player: Player, rig: Camera3D, npcs: Array[Npc], panel: Control) -> void:
	var before := _view_now(rig)
	var on_screen_now := get_viewport().get_camera_3d()
	_player = player
	_rig = rig
	_panel = panel
	_me = Subject.new(player)
	_ground = player.global_position.y
	_steps = [_places(), _places()]
	_between_steps(1.0)
	_them.clear()
	var people: Array[CollisionObject3D] = [player]
	for npc in npcs:
		_them.append(Subject.new(npc))
		people.append(npc)
	_panel_top = PANEL_GUESS
	_panel_part = Rect2(-0.5, -1.0, 1.0, PANEL_GUESS + 1.0)
	_blockers = SightBlockers.new(get_world_3d(), people)
	for property: StringName in [&"cull_mask", &"near", &"far", &"environment", &"attributes"]:
		set(property, rig.get(property))
	_active = true
	_leaving = false
	_check_in = CHECK_SEC
	_blocked_for = 0.0
	_better = null
	stand = _choose(before)
	_move(before, IN_SEC)
	_show(before)
	if on_screen_now == rig:
		current = true
	set_process(true)
	set_physics_process(true)


## Goes back to the player's own camera.
func end() -> void:
	if not _active or _leaving:
		return
	_leaving = true
	_move(_view_now(_rig), OUT_SEC)


## Whether it is showing a talk, or on its way back from one.
func is_active() -> bool:
	return _active


## Whether it stands still: it is where it wants to be.
func has_arrived() -> bool:
	return _active and not _leaving and _done >= 1.0


## Whether it is so close to the player's head that one would see the inside of it.
func is_in_player(within: float) -> bool:
	return _active and global_position.distance_to(_pivot()) < within


## The part of the screen the faces may be in, from -1 to 1: above the panel, or, on either
## side of it, all of it.
func get_free_part(beside := false) -> Rect2:
	var bottom := TOP_ROOM - 1.0 if beside else _panel_top + PANEL_ROOM
	return Rect2(-USED_WIDTH, bottom, USED_WIDTH * 2.0, 1.0 - TOP_ROOM - bottom)


func _physics_process(_delta: float) -> void:
	if is_instance_valid(_rig) and _rig.is_inside_tree():
		_steps = [_steps[1], _places()]


func _process(delta: float) -> void:
	_advance(delta, Engine.get_physics_interpolation_fraction())


## Goes on by [param delta] seconds, to a frame that is [param share] of the way from the last
## physics step to the next.
func _advance(delta: float, share: float) -> void:
	if not is_instance_valid(_rig) or not _rig.is_inside_tree():
		_stop()
		return
	_between_steps(share)
	_me.follow(delta)
	_ground = lerpf(_ground, _here.y, 1.0 - exp(-GROUND_RATE * delta))
	for one in _them:
		one.follow(delta)
	# It is laid out a frame after it opens.
	_follow_panel(1.0 if _done < 0.1 and not _leaving else 1.0 - exp(-PANEL_RATE * delta))
	if _done >= 1.0 and _leaving:
		_stop()
		return
	if _done >= 1.0:
		_look_for_better(delta)
	_done = minf(_done + delta / _takes, 1.0)
	var goal := _goal()
	if goal == null:
		return
	if _done >= 1.0:
		_show(goal)
		return
	var pivot := _pivot()
	var to := Around.new(goal, pivot)
	_bearing += wrapf(to.bearing - _bearing, -PI, PI)
	_show(_between(to, _share_of_way()).to_shot(pivot))


func _stop() -> void:
	if current and is_instance_valid(_rig) and _rig.is_inside_tree():
		_rig.current = true
	_active = false
	_leaving = false
	stand = null
	_blockers = null
	_better = null
	_them.clear()
	set_process(false)
	set_physics_process(false)


## Where it wants to be now.
func _goal() -> TalkFraming.Shot:
	if not _leaving:
		return _shot_from(stand)
	var shot := _view_of(_rig)
	# At the end it is where that camera is, which goes on by the physics.
	shot.position = _rig_at.lerp(shot.position, smoothstep(0.85, 1.0, _done))
	return shot


func _places() -> PackedVector3Array:
	return [_player.global_position, _rig.get_camera_transform().origin]


## Where the player and their camera are in this frame, [param share] of the way between the last
## two physics steps: at another frame rate than the physics' they would go on by one step in one
## frame, and by none or two in the next.
func _between_steps(share: float) -> void:
	_here = _steps[0][0].lerp(_steps[1][0], share)
	_rig_at = _steps[0][1].lerp(_steps[1][1], share)


## Where the picture on the screen comes from: this camera or [param rig].
func _view_now(rig: Camera3D) -> TalkFraming.Shot:
	return TalkFraming.Shot.new(global_position, global_rotation.y, global_rotation.x, fov) if _active else _view_of(rig)


static func _view_of(camera: Camera3D) -> TalkFraming.Shot:
	var at := camera.get_camera_transform()
	var angles := at.basis.get_euler()
	return TalkFraming.Shot.new(at.origin, angles.y, angles.x, camera.fov)


func _show(shot: TalkFraming.Shot) -> void:
	global_transform = Transform3D(shot.get_basis(), shot.position)
	fov = shot.fov


# --- Going from one view to another ---------------------------------------------


## What it goes round: the player's head.
func _pivot() -> Vector3:
	return Vector3(_here.x, _ground + _me.head.y, _here.z)


## Starts the movement from [param before] to where it wants to be.
func _move(before: TalkFraming.Shot, seconds: float) -> void:
	_done = 0.0
	_takes = seconds
	var pivot := _pivot()
	_from = Around.new(before, pivot)
	_nearer.clear()
	_gone.clear()
	var goal := _goal()
	if goal == null:
		return
	var to := Around.new(goal, pivot)
	# Round the side where the NPC isn't.
	var way := wrapf(to.bearing - _from.bearing, -PI, PI)
	var between := _middle_of_them() - pivot
	var npc := wrapf(atan2(between.x, between.z) - _from.bearing, -PI, PI)
	if signf(npc) == signf(way) and absf(npc) < absf(way):
		way -= signf(way) * TAU
	_bearing = _from.bearing + way
	_takes = maxf(seconds, absf(rad_to_deg(way)) / TURN_RATE)
	# How near it has to come on its way, from where the player is and from where they step to.
	var there := _player.get_talk_place() + Vector3.UP * _me.head.y
	var to_there := Around.new(goal, there)
	var there_bearing := _bearing + wrapf(to_there.bearing - _bearing, -PI, PI)
	var is_blocked := false
	var distances: PackedFloat32Array = []
	var free: PackedFloat32Array = []
	for step in WAY_STEPS + 1:
		var share := float(step) / WAY_STEPS
		var at := _between(to, share)
		var too_far := at.distance * (1.0 - _blockers.way_free(pivot, at.to_shot(pivot).position, ROOM * 0.75))
		if not there.is_equal_approx(pivot):
			var at_there := _between(to_there, share, there_bearing)
			too_far = maxf(too_far, at_there.distance * (1.0 - _blockers.way_free(there, at_there.to_shot(there).position, ROOM * 0.75)))
		# Where it starts and where it ends it is, whatever is there.
		too_far *= smoothstep(0.0, 0.1, share) * smoothstep(1.0, 0.9, share)
		is_blocked = is_blocked or too_far > 0.0
		distances.append(at.distance)
		free.append(at.distance - too_far)
	if not is_blocked:
		return
	free = smooth_under(free, BEND)
	for step in WAY_STEPS + 1:
		_nearer.append(distances[step] - free[step])
	var last := _between(to, 0.0).to_shot(pivot)
	_gone.append(0.0)
	for pace in range(1, PACES + 1):
		var next := _between(to, float(pace) / PACES).to_shot(pivot)
		var turned := last.get_basis().get_rotation_quaternion().angle_to(next.get_basis().get_rotation_quaternion())
		_gone.append(_gone[-1] + Vector2(last.position.distance_to(next.position), turned * TURN_AS_FAR).length())
		last = next
	var length := maxf(_gone[-1], 0.001)
	for pace in PACES + 1:
		_gone[pace] /= length


## Which part of its way the movement is at. Where it comes nearer to get past something, that part
## of the way is longer, and takes longer.
func _share_of_way() -> float:
	if _gone.is_empty():
		return _done
	var gone := smoothstep(0.0, 1.0, _done)
	var pace := clampi(_gone.bsearch(gone), 1, PACES)
	var from := _gone[pace - 1]
	var length := _gone[pace] - from
	if length <= 0.0:
		return float(pace) / PACES
	# As a curve: a straight line from pace to pace would change its speed at each.
	var before := maxi(pace - 2, 0)
	var after := mini(pace + 1, PACES)
	return clampf(cubic_interpolate_in_time(pace - 1, pace, before, after, (gone - from) / length,
			length, _gone[before] - from, _gone[after] - from), pace - 1, pace) / PACES


## A curve without corners that is nowhere above [param values], which are at even distances from
## 0 to 1, and is the same as they are at both ends. It sinks over up to twice [param bend] before
## a low value and rises over as much after it, and over less near the ends.
static func smooth_under(values: PackedFloat32Array, bend: float) -> PackedFloat32Array:
	var curve := values.duplicate()
	var last := values.size() - 1
	const PARTS := 8
	for i in range(1, last):
		# The mean, most of it from nearby, of the lowest within reach of each place within reach:
		# each of those is at most the value here.
		var reach := minf(bend * sin(PI * i / last), minf(i, last - i) / (2.0 * last)) * last
		var sum := 0.0
		var weights := 0.0
		for part in range(1 - PARTS, PARTS):
			var middle := i + reach * part / PARTS
			var lowest := minf(_value_at(values, middle - reach), _value_at(values, middle + reach))
			for j in range(ceili(middle - reach), floori(middle + reach) + 1):
				lowest = minf(lowest, values[j])
			var weight := 1.0 + cos(PI * part / PARTS)
			sum += lowest * weight
			weights += weight
		curve[i] = sum / weights
	return curve


static func _value_at(values: PackedFloat32Array, place: float) -> float:
	var i := clampi(floori(place), 0, values.size() - 2)
	return lerpf(values[i], values[i + 1], clampf(place - i, 0.0, 1.0))


## The view [param share] of the way to [param to], whose bearing is [param bearing] when one
## goes round to it.
func _between(to: Around, share: float, bearing := _bearing) -> Around:
	var eased := smoothstep(0.0, 1.0, share)
	var at := Around.new(to.to_shot(Vector3.ZERO), Vector3.ZERO)
	at.bearing = lerpf(_from.bearing, bearing, eased)
	at.distance = lerpf(_from.distance, to.distance, eased)
	at.height = lerpf(_from.height, to.height, eased)
	at.aside = lerpf(_from.aside, to.aside, eased)
	at.pitch = lerpf(_from.pitch, to.pitch, eased)
	at.fov = lerpf(_from.fov, to.fov, eased)
	if not _nearer.is_empty():
		var step := mini(int(share * WAY_STEPS), WAY_STEPS - 1)
		var nearer := cubic_interpolate(_nearer[step], _nearer[step + 1], _nearer[maxi(step - 1, 0)],
				_nearer[mini(step + 2, WAY_STEPS)], share * WAY_STEPS - step)
		at.distance = maxf(at.distance - nearer, 0.0)
	return at


# --- Finding a place ------------------------------------------------------------


## The best place that is free, and without a flaw ([method _has_flaw]) if there is one. The side
## that is nearest to [param before] goes first.
func _choose(before: TalkFraming.Shot, faces_only := false) -> Stand:
	_blockers.collect(get_tree().root, _region())
	if not faces_only:
		_was_tall = _is_panel_tall()
	var side := 1.0 if _side_of(before.position) >= 0.0 else -1.0
	var flawed: Stand
	for one in _stands(side, faces_only):
		var shot := _shot_from(one)
		if shot == null or not _is_free(one, shot):
			continue
		if not _has_flaw(one, shot):
			return one
		if flawed == null:
			flawed = one
	return flawed if flawed != null or faces_only else Stand.new(Kind.EYES, side)


## Every place it can try, the best first.
func _stands(side: float, faces_only: bool) -> Array[Stand]:
	var all: Array[Stand] = []
	var ways: Array[bool] = [false]
	if _is_panel_tall() or _is_one_much_taller():
		ways.push_front(true)
	for beside in ways:
		for lens: float in [LENS, WIDE_LENS]:
			for lift in LIFTS:
				for angle in ANGLES:
					for on_side: float in [side, -side]:
						var one := Stand.new(Kind.FACES, on_side)
						one.angle = angle
						one.lift = lift
						one.lens = lens
						one.beside = beside
						all.append(one)
	if faces_only:
		return all
	var past: Array[Stand] = []
	for shoulder in SHOULDERS if _them.size() == 1 else HEARING_SHOULDERS:
		for on_side: float in [side, -side]:
			var one := Stand.new(Kind.SHOULDER, on_side)
			one.shoulder = shoulder
			past.append(one)
	return all + past if _them.size() == 1 else past


## The view from [param from], or null when the faces don't fit in it.
func _shot_from(from: Stand) -> TalkFraming.Shot:
	var me := _me.get_head()
	var to_them := _way_to_them()
	var right := to_them.cross(Vector3.UP)
	var aspect := _aspect()
	var is_tall := _is_panel_tall()
	var free := get_free_part(from.beside or (from.kind != Kind.FACES and is_tall))
	if from.kind == Kind.FACES:
		var way := (-to_them).rotated(Vector3.UP, deg_to_rad(from.angle) * from.side)
		way = way.rotated(way.cross(Vector3.UP).normalized(), deg_to_rad(from.lift))
		return TalkFraming.fit(_heads(), way, TalkFraming.Lens.new(from.lens, aspect), free,
				PackedFloat32Array([BESIDE_HEAD_SIZE, BESIDE_HEAD_SIZE] if from.beside and is_tall else [HEAD_SIZE, PLAYER_HEAD_SIZE]))
	var them := _heads()
	them.pop_back()
	var at := me.at
	if from.kind == Kind.SHOULDER:
		at += -to_them * from.shoulder.x + right * from.shoulder.y * from.side + Vector3.UP * from.shoulder.z
		free.size.x -= USED_WIDTH - SHOULDER_PART
		if from.side > 0.0:
			free.position.x = -SHOULDER_PART
	if is_tall and from.side > 0.0:
		free = free.intersection(Rect2(_panel_part.end.x, -1.0, 2.0, 2.0))
	elif is_tall:
		free = free.intersection(Rect2(_panel_part.position.x - 2.0, -1.0, 2.0, 2.0))
	var sizes: PackedFloat32Array = []
	sizes.resize(them.size())
	sizes.fill(HEAD_SIZE if them.size() == 1 else HEARING_HEAD_SIZE)
	return TalkFraming.zoom(them, at, free, sizes, aspect, SHOULDER_LENSES)


## Whether nothing is in the way of [param shot], from [param from].
func _is_free(from: Stand, shot: TalkFraming.Shot) -> bool:
	if from.kind == Kind.EYES:
		return true
	var lens := TalkFraming.Lens.new(shot.fov, _aspect())
	var heads := _heads()
	if TalkFraming.overlap(heads, shot, lens):
		return false
	if not _blockers.has_room(shot.position, ROOM):
		return false
	var basis := shot.get_basis()
	if from.kind == Kind.SHOULDER:
		heads.pop_back()
	for head in heads:
		for off: Vector2 in [Vector2.ZERO, Vector2(0.0, 1.0), Vector2(0.0, -1.0), Vector2(0.8, 0.0), Vector2(-0.8, 0.0)]:
			if not _blockers.is_free(head.at + (basis.x * off.x + basis.y * off.y) * head.radius, shot.position):
				return false
	for x: float in [-0.9, -0.45, 0.0, 0.45, 0.9]:
		for y: float in [-0.5, 0.2, 0.9]:
			var way := basis * Vector3(x * lens.side, y * lens.up, -1.0)
			if not _blockers.is_free(shot.position + way * BEFORE_LENS, shot.position):
				return false
	return true


## Whether something is wrong with [param shot], from [param from], that a wall is not to blame for:
## the panel covers a part of a face, or at a hearing the player's head is between theirs.
func _has_flaw(from: Stand, shot: TalkFraming.Shot) -> bool:
	var lens := TalkFraming.Lens.new(shot.fov, _aspect())
	var heads := _heads()
	var mine := TalkFraming.on_screen(heads.pop_back(), shot, lens)
	for head: TalkFraming.Head in heads:
		var theirs := TalkFraming.on_screen(head, shot, lens)
		if theirs.intersects(_panel_part):
			return true
		if from.kind != Kind.FACES and mine.is_finite() \
				and (theirs.get_center().x - mine.get_center().x) * from.side < 0.0:
			return true
	return from.kind == Kind.FACES and mine.intersects(_panel_part)


## Whether the panel leaves too little of the screen above it for the faces.
func _is_panel_tall() -> bool:
	return _panel_part.end.y > 1.0 - 2.0 * LEAST_ABOVE


func _is_one_much_taller() -> bool:
	return _them.size() == 1 and absf(_them[0].get_head().at.y - _me.get_head().at.y) > TALLER


func _look_for_better(delta: float) -> void:
	if _was_tall != _is_panel_tall():
		_go_to(_choose(_view_now(_rig)))
		return
	_check_in -= delta
	if _check_in > 0.0:
		return
	_check_in += CHECK_SEC
	var shot := _shot_from(stand)
	var is_good := shot != null and _is_free(stand, shot) and not (stand.kind == Kind.FACES and _has_flaw(stand, shot))
	_blocked_for = 0.0 if is_good else _blocked_for + CHECK_SEC
	if _blocked_for >= BLOCKED_SEC:
		_go_to(_choose(_view_now(_rig)))
		return
	if stand.kind == Kind.FACES or _them.size() > 1:
		return
	# One place, and not another each time.
	if _better != null:
		shot = _shot_from(_better)
		if shot == null or not _is_free(_better, shot):
			_better = null
	_better_for += CHECK_SEC
	if _better_for < BETTER_SEC:
		return
	if _better != null:
		_go_to(_better)
	else:
		_better = _choose(_view_now(_rig), true)
	_better_for = 0.0


func _go_to(place: Stand) -> void:
	_blocked_for = 0.0
	_better = null
	if place.is_like(stand):
		return
	stand = place
	_move(_view_now(_rig), MOVE_SEC)


# --- The people and the screen --------------------------------------------------


## The heads to show, the player's last.
func _heads() -> Array[TalkFraming.Head]:
	var heads: Array[TalkFraming.Head] = []
	for one in _them:
		heads.append(one.get_head())
	heads.append(_me.get_head())
	return heads


func _middle_of_them() -> Vector3:
	var middle := Vector3.ZERO
	for one in _them:
		middle += (one.place + one.head) / _them.size()
	return middle


## The level way from the player to the NPC.
func _way_to_them() -> Vector3:
	var way := _middle_of_them() - _me.get_head().at
	way.y = 0.0
	return way.normalized() if way.length() > 0.05 else _player.get_facing()


## How far [param at] is to the player's right of the way to the NPC.
func _side_of(at: Vector3) -> float:
	return (at - _me.get_head().at).dot(_way_to_them().cross(Vector3.UP))


## Where the camera may come to stand, and what it looks through.
func _region() -> AABB:
	var region := AABB(_me.get_head().at, Vector3.ZERO)
	for head in _heads():
		region = region.expand(head.at)
	var reach := 1.5 + 1.5 * region.size.length()
	region = region.grow(reach)
	# Nothing low, such as the grass.
	var floor_height := region.position.y + reach - 0.6
	region.size.y -= floor_height - region.position.y
	region.position.y = floor_height
	return region


func _aspect() -> float:
	var size := get_viewport().get_visible_rect().size
	return size.x / maxf(size.y, 1.0)


func _follow_panel(share: float) -> void:
	if not is_instance_valid(_panel) or not _panel.is_visible_in_tree():
		return
	var screen := get_viewport().get_visible_rect().size.max(Vector2.ONE)
	var rect := _panel.get_global_rect()
	var top := 1.0 - 2.0 * rect.position.y / screen.y
	_panel_part = Rect2(2.0 * rect.position.x / screen.x - 1.0, 1.0 - 2.0 * rect.end.y / screen.y,
			2.0 * rect.size.x / screen.x, 2.0 * rect.size.y / screen.y)
	_panel_top = lerpf(_panel_top, top, share)
