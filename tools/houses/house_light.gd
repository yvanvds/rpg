extends RefCounted
## The light in a house (#492; docs/design/houses.md, "The light in the rooms"): how much of the daylight comes in through the windows to each place of a HouseShape, and how much of the light of
## its fires the walls and the ceiling throw back. It follows rays through the plan once, while the house is built, and leaves the answer in the colors of the vertices.
##
## The engine's own light from all round knows no roof, and what a lamp lights lights nothing else; so the game takes both from here (house_inside.gdshader).

const HouseShape := preload("res://tools/houses/house_shape.gd")
const HouseSkin := preload("res://tools/houses/house_skin.gd")
const RAYS := 192
const RAYS_OUTSIDE := 24
const BOUNCES := 4
## What of the light a surface throws back.
const THROWS_BACK := {"limewash": 0.72, "ochre": 0.55, "ashlar": 0.72, "cut": 0.35, "timber": 0.16, "boards": 0.28, "mortar": 0.35, "brick": 0.25, "rope": 0.3, "flags": 0.3, "thatch": 0.25, "slate": 0.2, "turf": 0.2, "brass": 0.3, "paint": 0.3, "iron": 0.1, "clay": 0.45, "tar": 0.06, "reed": 0.28,
		"enamel": 0.72, "blue": 0.45, "green": 0.42, "rose": 0.48, "marble": 0.55, "red": 0.25, "grey": 0.3, "gold": 0.5}
## What comes in from the land before a window, and from another wall of the house, where the sky is 1.
const FROM_LAND := 0.4
const FROM_WALLS := 0.35
## Eyes get used to the dark of a room: so much of a little light is made (1 - e^(-x * this)).
const OPENS_EYES := 17.0
## The light of a fire at a metre, and how high over its hearth it is, and how far before it.
const FIRE := 2.6
const FIRE_AT := Vector2(0.55, 0.3)

var _shape: HouseShape
var _mesh := TriangleMesh.new()
var _rays := RAYS
var _ways := PackedVector3Array()
var _centres := PackedVector3Array()
var _normals := PackedVector3Array()
var _inside := PackedByteArray()
var _back := PackedFloat32Array()
var _hits: Array[PackedInt32Array] = []
var _sky := PackedFloat32Array()
var _day := PackedFloat32Array()
var _fire := PackedFloat32Array()
var _fires := PackedVector3Array()
## Of each cellar [its room on the plan, the well of its stair, how high its floor and its ceiling are]: there is earth round it, which is in no mesh.
var _cellars: Array[Array] = []


static func bake(shape: HouseShape, rays := RAYS) -> RefCounted:
	var light: RefCounted = load("res://tools/houses/house_light.gd").new()
	light._shape = shape
	light._rays = rays
	for stair in shape.plan.stairs:
		if stair.to.floor_number < 0 or stair.from.floor_number < 0:
			var room: HouseShape.HousePlan.Room = stair.to if stair.to.floor_number < 0 else stair.from
			light._cellars.append([room.rect, stair.well, room.y, room.y + room.high])
	for room in shape.plan.rooms:
		# One behind another cellar has no stair.
		if room.floor_number < 0 and not shape.plan.stairs.any(func(stair: HouseShape.HousePlan.Stair) -> bool: return room in [stair.from, stair.to]):
			light._cellars.append([room.rect, Rect2(), room.y, room.y + room.high])
	light._look_round()
	for name in shape.skin.surfaces:
		light._paint(shape.skin.surfaces[name], name.begins_with("inside"))
	for leaf in shape.leaves():
		for name: String in leaf[0].surfaces:
			light._paint(leaf[0].surfaces[name], true)
	return light


## Where the light of a fire comes from.
static func fire_at(fire: Transform3D) -> Vector3:
	return fire * Vector3(0.0, FIRE_AT.x, FIRE_AT.y)


## [how much daylight there is in the box, how much light of the fires is thrown back there].
func in_room(box: AABB) -> Vector2:
	var sum := Vector2.ZERO
	var count := 0
	for i in 3:
		for j in 3:
			var at := box.position + box.size * Vector3((i + 0.5) / 3.0, 0.0, (j + 0.5) / 3.0) + Vector3.UP * 1.3
			var hit := _mesh.intersect_ray(at, Vector3.DOWN)
			if hit.is_empty():
				continue
			for way: Vector3 in [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.BACK, Vector3.FORWARD]:
				sum += _gather(at, way)
				count += 1
	return Vector2(_seen(sum.x / maxi(count, 1)), sum.y / maxi(count, 1))


static func _seen(light: float) -> float:
	return 1.0 - exp(-light * OPENS_EYES)


func _look_round() -> void:
	var faces := _shape.skin.shade.duplicate()
	var names := _shape.skin.shade_of.duplicate()
	for leaf in _shape.leaves():
		if leaf[1]:
			faces.append_array(leaf[0].shade)
			names.append_array(leaf[0].shade_of)
	_mesh.create_from_faces(faces)
	for i in _rays:
		# Evenly over the half of the sky that a face sees, the more the straighter it looks there.
		var up := sqrt(1.0 - (i + 0.5) / _rays)
		var turn := i * 2.39996
		_ways.append(Vector3(cos(turn) * sqrt(1.0 - up * up), up, sin(turn) * sqrt(1.0 - up * up)))
	for fire in _shape.fires:
		_fires.append(_shape.skin.bend(fire_at(fire)))
	var count := names.size()
	for i in count:
		var a := faces[i * 3]
		var b := faces[i * 3 + 1]
		var c := faces[i * 3 + 2]
		_centres.append((a + b + c) / 3.0)
		_normals.append((c - a).cross(b - a).normalized())
		_inside.append(int(names[i].begins_with("inside")))
		_back.append(THROWS_BACK.get(names[i].get_file(), 0.3))
	_hits.resize(count)
	_sky.resize(count)
	_fire.resize(count)
	_sky.fill(0.0)
	_each(count, _look_from)
	_day = _sky.duplicate()
	var fire_first := _fire.duplicate()
	for bounce in BOUNCES:
		var day := _sky.duplicate()
		var fire := fire_first.duplicate()
		for i in count:
			if _inside[i] == 0:
				continue
			for hit in _hits[i]:
				if _inside[hit] == 1:
					day[i] += _back[hit] * _day[hit] / _rays
					fire[i] += _back[hit] * _fire[hit] / _rays
		_day = day
		_fire = fire


## The cellar that a place is in, or nothing. The corners of its walls, floor and ceiling are too.
func _cellar_of(at: Vector3) -> Array:
	if _cellars.is_empty():
		return []
	var there := _shape.skin.bender.back(at)
	for cellar in _cellars:
		if there.y < cellar[3] + 0.005 and (cellar[0] as Rect2).grow(0.05).has_point(Vector2(there.x, there.z)):
			return cellar
	return []


## Whether a ray from [param at] in [param cellar] that finds no wall goes into the earth. In the very corner of two walls it can start behind one of them. It only gets out by the well of the stair.
func _ends_in_earth(cellar: Array, at: Vector3, to: Vector3) -> bool:
	if cellar.is_empty():
		return false
	if to.y <= 0.0:
		return true
	var there := _shape.skin.bender.back(at)
	var out := _shape.skin.bender.back(at + to * maxf(cellar[3] - there.y, 0.0) / to.y)
	return not (cellar[1] as Rect2).grow(0.05).has_point(Vector2(out.x, out.z))


func _each(count: int, does: Callable) -> void:
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(does, count))


func _look_from(i: int) -> void:
	if _inside[i] == 0:
		return
	var at := _centres[i] + _normals[i] * 0.01
	var hits := PackedInt32Array()
	var sky := 0.0
	var turned := _turned(_normals[i])
	var cellar := _cellar_of(at)
	for way in _ways:
		var to := turned * way
		var hit := _mesh.intersect_ray(at, to)
		if (hit.is_empty() or _inside[hit.face_index] == 0) and _ends_in_earth(cellar, at, to):
			continue
		if hit.is_empty():
			sky += 1.0 if to.y > 0.0 else FROM_LAND
		elif _normals[hit.face_index].dot(to) < 0.0:
			if _inside[hit.face_index] == 1:
				hits.append(hit.face_index)
			else:
				sky += FROM_WALLS
	_hits[i] = hits
	_sky[i] = sky / _rays
	for j in _fires.size():
		_fire[i] += _shape.strengths[j] * _from_fire(at, _normals[i], _fires[j])


func _from_fire(at: Vector3, normal: Vector3, fire: Vector3) -> float:
	var to := fire - at
	var far := maxf(to.length(), 0.3)
	var straight := normal.dot(to / far)
	if straight <= 0.0:
		return 0.0
	var hit := _mesh.intersect_ray(at, to / far)
	if not hit.is_empty() and at.distance_to(hit.position) < far - 0.05:
		return 0.0
	return FIRE * straight / (far * far)


## The same for all that look the same way: so what the rays miss is missed by the next vertex too, and there are no blotches.
static func _turned(normal: Vector3) -> Basis:
	var aside := normal.cross(Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT).normalized()
	return Basis(aside, normal, aside.cross(normal))


## (daylight, light of the fires that comes by way of something else) at a place that looks along [param normal].
func _gather(at: Vector3, normal: Vector3) -> Vector2:
	var sum := Vector2.ZERO
	var turned := _turned(normal)
	var cellar := _cellar_of(at)
	for way in _ways:
		var to := turned * way
		var hit := _mesh.intersect_ray(at, to)
		if (hit.is_empty() or _inside[hit.face_index] == 0) and _ends_in_earth(cellar, at, to):
			continue
		if hit.is_empty():
			sum.x += 1.0 if to.y > 0.0 else FROM_LAND
		elif _normals[hit.face_index].dot(to) < 0.0:
			if _inside[hit.face_index] == 1:
				sum += _back[hit.face_index] * Vector2(_day[hit.face_index], _fire[hit.face_index])
			else:
				sum.x += FROM_WALLS
	return sum / _rays


func _paint(surface: HouseSkin.Surface, is_inside: bool) -> void:
	var count := surface.vertices.size()
	var found := PackedVector2Array()
	found.resize(count)
	_each(count, func(i: int) -> void:
		var normal := surface.normals[i]
		var at := surface.vertices[i] + normal * 0.02
		if is_inside:
			found[i] = _gather(at, normal)
			return
		var open := 0.0
		var turned := _turned(normal)
		for off: float in [0.0, 0.1]:
			open = 0.0
			for j in RAYS_OUTSIDE:
				var hit := _mesh.intersect_ray(at + normal * off, turned * _ways[j * _rays / RAYS_OUTSIDE])
				open += 1.0 if hit.is_empty() else 0.2
			# In a fold of the thatch, or just under a stone, it is dark all round only that close by.
			if open > RAYS_OUTSIDE * 0.25:
				break
		found[i] = Vector2(open / RAYS_OUTSIDE, 0.0))
	for i in count:
		var color := surface.colors[i]
		# Its root, so that there are enough steps in the dark; the shaders square it.
		color.r = sqrt(clampf(_seen(found[i].x) if is_inside else found[i].x, 0.0, 1.0))
		color.g = sqrt(clampf(found[i].y, 0.0, 1.0))
		surface.colors[i] = color
