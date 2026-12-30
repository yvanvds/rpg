class_name TalkFraming
extends RefCounted
## Where the camera has to be to show some heads in a part of the screen
## (docs/design/conversation.md, "The camera"; #314). Only the arithmetic: it knows no
## scene and no walls. [TalkCamera] asks it for one place after the other.
##
## [codeblock]
## var lens := TalkFraming.Lens.new(48.0, 16.0 / 9.0)
## var shot := TalkFraming.fit([marta, player], from, lens, free, [0.25, 0.3])
## if shot != null: camera.position = shot.position ...
## [/codeblock]
##
## A place on the screen goes from -1 to 1, to the right and up, as [param free] does.

## The share of a head's radius that is kept free round it: to its sides, above it and
## under it, for its hair and beard.
const ROOM_SIDE := 1.15
const ROOM_ABOVE := 1.3
const ROOM_BELOW := 1.15
## The nearest and the furthest the camera goes from the middle of the heads, in metres.
const NEAREST := 0.45
const FURTHEST := 9.0


## One head to show: its middle in the world, and half its height, in metres.
class Head:
	extends RefCounted
	var at: Vector3
	var radius: float

	func _init(middle: Vector3, half_height: float) -> void:
		at = middle
		radius = half_height


## How wide the camera sees: the tangents of half its angles, for a [param fov_deg] from top
## to bottom.
class Lens:
	extends RefCounted
	var fov: float
	var up: float
	var side: float

	func _init(fov_deg: float, aspect: float) -> void:
		fov = fov_deg
		up = tan(deg_to_rad(fov_deg) * 0.5)
		side = up * aspect


## A place for the camera, and which way it looks, in radians as a Camera3D's rotation.
class Shot:
	extends RefCounted
	var position: Vector3
	var yaw: float
	var pitch: float
	var fov: float

	func _init(at: Vector3, to_yaw: float, to_pitch: float, fov_deg: float) -> void:
		position = at
		yaw = to_yaw
		pitch = to_pitch
		fov = fov_deg

	func get_basis() -> Basis:
		return Basis.from_euler(Vector3(pitch, yaw, 0.0))


## The nearest place in the direction [param from] (from the middle of [param heads] to the
## camera) where they all fit in [param free], with none taller than its own of
## [param largest], in shares of the screen's height. Null when they don't fit from there at all.
static func fit(heads: Array[Head], from: Vector3, lens: Lens, free: Rect2, largest: PackedFloat32Array) -> Shot:
	var middle := middle_of(heads)
	from = from.normalized()
	var near := NEAREST
	var far := FURTHEST
	if not _fits(heads, aim(heads, middle + from * far, lens, free), lens, free, largest):
		return null
	for step in 14:
		var between := (near + far) * 0.5
		if _fits(heads, aim(heads, middle + from * between, lens, free), lens, free, largest):
			far = between
		else:
			near = between
	return aim(heads, middle + from * far, lens, free)


## From [param at], with the narrowest lens within [param fovs] (least and most, in degrees)
## that shows all of [param heads] in [param free], with none taller than its own of
## [param largest].
static func zoom(heads: Array[Head], at: Vector3, free: Rect2, largest: PackedFloat32Array, aspect: float, fovs: Vector2) -> Shot:
	for step in 12:
		var between := (fovs.x + fovs.y) * 0.5
		var lens := Lens.new(between, aspect)
		if _fits(heads, aim(heads, at, lens, free), lens, free, largest):
			fovs.y = between
		else:
			fovs.x = between
	return aim(heads, at, Lens.new(fovs.y, aspect), free)


## Looks from [param at] so that [param heads] together are in the middle of [param free].
static func aim(heads: Array[Head], at: Vector3, lens: Lens, free: Rect2) -> Shot:
	var look := _look_at(at, middle_of(heads))
	var wanted := free.get_center()
	var shot := Shot.new(at, look.x, look.y, lens.fov)
	for turn in 10:
		var seen := bounds(heads, shot, lens)
		var off := seen.get_center() - wanted
		if not seen.is_finite() or off.length_squared() < 1e-8:
			break
		shot.yaw -= atan(off.x * lens.side)
		shot.pitch = clampf(shot.pitch + atan(off.y * lens.up), -1.5, 1.5)
	return shot


## [param shot], turned aside until the head [param which] of [param heads], which is beside [param panel], is
## [param room] metres clear of it, or as far as all of them stay in [param free].
static func clear_of(panel: Rect2, which: int, heads: Array[Head], shot: Shot, lens: Lens, free: Rect2, room: float) -> Shot:
	for turn in 3:  # A head grows a little as it comes nearer to the edge.
		var seen := on_screen(heads[which], shot, lens, room)
		var all := bounds(heads, shot, lens)
		if not all.is_finite():
			break
		var by := clampf(panel.end.x - seen.position.x, 0.0, maxf(free.end.x - all.end.x, 0.0))
		if seen.get_center().x < panel.get_center().x:
			by = -clampf(seen.end.x - panel.position.x, 0.0, maxf(all.position.x - free.position.x, 0.0))
		if absf(by) < 0.0005:
			break
		shot = aim(heads, shot.position, lens, Rect2(all.get_center() + Vector2(by, 0.0), Vector2.ZERO))
	return shot


## The room [param head] takes on the screen, with [param sway] metres more to its sides; infinite when it is behind
## the camera.
static func on_screen(head: Head, shot: Shot, lens: Lens, sway := 0.0) -> Rect2:
	var to_head := shot.get_basis().inverse() * (head.at - shot.position)
	var ahead := -to_head.z
	if ahead < 0.05:
		return Rect2(-INF, -INF, INF, INF)
	var width := (head.radius * ROOM_SIDE + sway) / (ahead * lens.side)
	var bottom := (to_head.y - head.radius * ROOM_BELOW) / (ahead * lens.up)
	var top := (to_head.y + head.radius * ROOM_ABOVE) / (ahead * lens.up)
	return Rect2(to_head.x / (ahead * lens.side) - width, bottom, width * 2.0, top - bottom)


## The room all of [param heads] take together.
static func bounds(heads: Array[Head], shot: Shot, lens: Lens) -> Rect2:
	var all := on_screen(heads[0], shot, lens)
	for head in heads:
		all = all.merge(on_screen(head, shot, lens))
	return all


## How tall [param head] is, from chin to crown, as a share of the screen's height.
static func size_of(head: Head, shot: Shot, lens: Lens) -> float:
	var ahead := -(shot.get_basis().inverse() * (head.at - shot.position)).z
	return head.radius / (ahead * lens.up) if ahead > 0.05 else INF


## Whether one of [param heads] is before another, as seen in [param shot]. One behind the
## camera is not.
static func overlap(heads: Array[Head], shot: Shot, lens: Lens) -> bool:
	for i in heads.size():
		for j in i:
			var one := on_screen(heads[i], shot, lens)
			var other := on_screen(heads[j], shot, lens)
			if one.is_finite() and other.is_finite() and one.intersects(other):
				return true
	return false


static func middle_of(heads: Array[Head]) -> Vector3:
	var middle := Vector3.ZERO
	for head in heads:
		middle += head.at / heads.size()
	return middle


static func _fits(heads: Array[Head], shot: Shot, lens: Lens, free: Rect2, largest: PackedFloat32Array) -> bool:
	for i in heads.size():
		if size_of(heads[i], shot, lens) > largest[i]:
			return false
	return free.encloses(bounds(heads, shot, lens))


## The yaw and pitch of a camera at [param at] that looks at [param to].
static func _look_at(at: Vector3, to: Vector3) -> Vector2:
	var way := to - at
	return Vector2(atan2(-way.x, -way.z), atan2(way.y, Vector2(way.x, way.z).length()))
