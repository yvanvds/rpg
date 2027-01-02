class_name TownHouse
extends Node3D
## A house that stands in the world (#493; docs/design/houses.md, "In the world"), of which there is only what one can see from where one is. From afar it has a sixth of its triangles; nearer it has all of its
## outside; and near by it is the [House] itself, with its rooms, its doors and its fires, and solid. Its files are those of tools/worldgen/build_towns.py, and [Towns] tells it where the player is.
##
## What comes is read by other threads long before one sees it, and what is heavy comes a piece in a frame. The panes hide that the rooms are not there (house_pane.gdshader).

## Metres from the walls of the house within which its outside and its rooms are shown. The panes are dark from 30 m from the eye on.
const OUTSIDE := 85.0
const INSIDE := 34.0
## And within which they are there: the rooms are solid then. They go when one is farther than that by a part [constant STAYS].
const OUTSIDE_THERE := 120.0
const INSIDE_THERE := 64.0
const STAYS := 1.2
## Within which its rooms light who is in them.
const LIGHTS := 14.0
## Metres over which its fires stop lighting anything, up to [constant INSIDE].
const FIRES_FADE := 8.0
## Milliseconds of a frame in which the shapes of its walls are built, before the rooms are there. The first time that one is solid takes up to 1 ms, and the largest house has 260.
const BUILDS := 1.5
## Whoever is so little under a floor is on it.
const SUNK := 0.25
## Metres to both sides of the middle of a stair that are on it.
const STAIR := 0.7

## The kinds of parts that come and go.
enum {OUTER, ROOMS}


## What all houses of one kind share: what build_towns.py knows of it, and its parts, which are kept as long as one of them has them.
class Kind:
	var id := ""
	var facts := {}
	var afar: PackedScene
	var _folder := ""
	var _users := [0, 0]
	var _scenes: Array[PackedScene] = [null, null]
	var _asked := [false, false]

	func _init(folder: String, id_: String, facts_: Dictionary) -> void:
		id = id_
		facts = facts_
		_folder = folder
		afar = load(folder.path_join(id + "_afar.scn"))

	func _path(part: int) -> String:
		return _folder.path_join("%s_%s.scn" % [id, ["outside", "inside"][part]])

	## The scene of that part, or null while it is being read; with [param now] it waits for it.
	func scene(part: int, now := false) -> PackedScene:
		if _scenes[part] != null:
			return _scenes[part]
		if not _asked[part]:
			if now:
				_scenes[part] = load(_path(part))
				return _scenes[part]
			_asked[part] = ResourceLoader.load_threaded_request(_path(part)) == OK
			return null
		if now or ResourceLoader.load_threaded_get_status(_path(part)) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_asked[part] = false
			_scenes[part] = ResourceLoader.load_threaded_get(_path(part))
		return _scenes[part]

	func take(part: int) -> void:
		_users[part] += 1

	func leave(part: int) -> void:
		_users[part] -= 1
		if _users[part] == 0:
			_scenes[part] = null

	## Nothing may be read any more when the game ends.
	func stop() -> void:
		for part in 2:
			if _asked[part]:
				ResourceLoader.load_threaded_get(_path(part))
				_asked[part] = false


## Its id in the file of its town, the town, and what people call it.
var id := ""
var town := ""
var called := ""
var kind: Kind
## The rooms, when they are there.
var house: House
## Who lights it: see [method House.light_by].
var towns: Towns

var _outline: Array[PackedVector2Array] = []
## Where the ground is left out for its cellars, in the world: of each its corners.
var _cellars: Array[PackedVector2Array] = []
var _box := AABB()
## From the world into the house: these are asked for before it is in the tree, too.
var _into := Transform3D.IDENTITY
var _afar: Node3D
var _walls: MeshInstance3D
var _outside: Node3D
## The rooms, before they are in the tree, and the task that makes them.
var _made: House
var _making := -1
## The shapes of its walls that are not built yet.
var _unbuilt: Array[Shape3D] = []
var _glow := -1.0


func _init(standing: Dictionary, town_: String, kind_: Kind, folder: String) -> void:
	id = standing.id
	town = town_
	kind = kind_
	called = kind.facts.called
	name = id.to_pascal_case()
	position = Vector3(standing.at[0], standing.at[1], standing.at[2])
	rotation.y = standing.turn
	_into = transform.affine_inverse()
	var low := Vector2.INF
	var high := -Vector2.INF
	for polygon: Array in kind.facts.outline:
		var line := PackedVector2Array(polygon.map(func(at: Array) -> Vector2: return Vector2(at[0], at[1])))
		_outline.append(line)
		for at in line:
			low = low.min(at)
			high = high.max(at)
	_box = AABB(Vector3(low.x, -1.0, low.y), Vector3(high.x - low.x, 12.0, high.y - low.y))
	for cellar: Array in kind.facts.get("cellars", []):
		var corners := PackedVector2Array()
		for at: Vector2 in [Vector2(cellar[0], cellar[1]), Vector2(cellar[2], cellar[1]), Vector2(cellar[2], cellar[3]), Vector2(cellar[0], cellar[3])]:
			var there := transform * Vector3(at.x, 0.0, at.y)
			corners.append(Vector2(there.x, there.z))
		_cellars.append(corners)
	for room: Dictionary in kind.facts.rooms:
		if not room.has("polygon"):
			room.polygon = PackedVector2Array(room.outline.map(func(at: Array) -> Vector2: return Vector2(at[0], at[1])))
	_afar = kind.afar.instantiate()
	add_child(_afar)
	_walls = _afar.get_node(^"Walls")
	var foot := folder.path_join(id + "_foot.scn")
	if ResourceLoader.exists(foot):
		add_child((load(foot) as PackedScene).instantiate())


## Where the ground has to be left out for its cellars: of each its corners, x and z in the world.
func cellars() -> Array[PackedVector2Array]:
	return _cellars


## Metres from [param at] to its walls, on the ground, or less: to the box round it.
func away(at: Vector3) -> float:
	var here := _into * (at)
	return Vector2(maxf(absf(here.x - _box.get_center().x) - _box.size.x / 2.0, 0.0), maxf(absf(here.z - _box.get_center().z) - _box.size.z / 2.0, 0.0)).length()


## Metres from a place on the ground ([param x], [param z]) to its walls, below 0 in them; INF from [param far] metres on.
func away_from(x: float, z: float, far := 4.0) -> float:
	var there := _into * (Vector3(x, position.y, z))
	if not _box.grow(far).has_point(Vector3(there.x, 0.0, there.z)):
		return INF
	var here := Vector2(there.x, there.z)
	var nearest := INF
	var is_in := false
	for line in _outline:
		is_in = is_in or Geometry2D.is_point_in_polygon(here, line)
		for i in line.size():
			nearest = minf(nearest, here.distance_to(Geometry2D.get_closest_point_to_segment(here, line[i - 1], line[i])))
	return -nearest if is_in else nearest


## The height of the floor of its that is under [param at], or of its stairs: NAN when that is in none of its rooms.
func floor_at(at: Vector3) -> float:
	var here := _into * (at)
	if not _box.grow(0.1).has_point(Vector3(here.x, 0.0, here.z)):
		return NAN
	var flat := Vector2(here.x, here.z)
	var found: float = _room_under(here).get("floor", -INF)
	for stair: Dictionary in kind.facts.stairs if is_finite(found) else []:
		if stair.get("climbs", false):
			continue
		var foot := Vector2(stair.foot[0], stair.foot[2])
		var top := Vector2(stair.top[0], stair.top[2])
		var along := (flat - foot).dot(top - foot) / foot.distance_squared_to(top)
		if along < 0.0 or along > 1.0 or flat.distance_to(foot.lerp(top, along)) > STAIR:
			continue
		var high := lerpf(stair.foot[1], stair.top[1], along)
		if here.y > high - SUNK * 2.0:
			found = maxf(found, high)
	return position.y + found if is_finite(found) else NAN


## The id of its room that [param at] is in, or "".
func room_at(at: Vector3) -> String:
	return _room_under(_into * at).get("id", "")


## What build_towns.py knows of the highest room that [param here], as seen from the house, is in; or {}.
func _room_under(here: Vector3) -> Dictionary:
	var found := {}
	for room: Dictionary in kind.facts.rooms:
		if here.y > room.floor - SUNK and here.y < room.floor + room.high + SUNK and (found.is_empty() or room.floor > found.floor) and Geometry2D.is_point_in_polygon(Vector2(here.x, here.z), room.polygon):
			found = room
	return found


## Where somebody stands who comes to look at it: before its front door, and which way they look then: [the place, the way], both as x and z.
func before_door(metres := 6.0) -> Array[Vector2]:
	var exits: Array = kind.facts.exits
	for exit: Dictionary in exits:
		if exit.is_front or exit == exits[-1] and not exits.any(func(one: Dictionary) -> bool: return one.is_front):
			var from := transform * (Vector3(exit.at[0], 0.0, exit.at[1]))
			var way := basis * Vector3(exit.way[0], 0.0, exit.way[1])
			return [Vector2(from.x + way.x * metres, from.z + way.z * metres), Vector2(-way.x, -way.z)]
	return [Vector2(position.x, position.z), Vector2.UP]


## Where one stands in its room [param room], or Vector3.INF when it has none of that id.
func stand_in(room: String) -> Vector3:
	for one: Dictionary in kind.facts.rooms:
		if one.id == room:
			return transform * (Vector3(one.stands[0], one.stands[1], one.stands[2]))
	return Vector3.INF


## Goes by where the player is, [param away_] metres from its walls. Returns whether something came or went that takes time: then nothing else should in this frame, and with [param may_not] nothing does.
## With [param is_nearest] its rooms may light who is in them, and without [param may_show] they are not shown: [Towns] sees to it that there are not too many of either.
func go_by(away_: float, may_not := false, is_nearest := false, may_show := true) -> bool:
	var did := false
	if not may_not:
		did = _go_by_outside(away_) or _go_by_rooms(away_)
	if _outside != null:
		_outside.visible = away_ < OUTSIDE
		_walls.visible = not _outside.visible
	if house != null:
		var shows := may_show and (away_ < INSIDE or _is_open())
		if house.visible != shows:
			_show_rooms(shows)
		var lights := is_nearest and away_ < LIGHTS
		if house.lights_who_is_in != lights:
			house.lights_who_is_in = lights
	return did


## Has its rooms there now.
func solidify() -> void:
	if house != null:
		return
	if _making >= 0:
		WorkerThreadPool.wait_for_task_completion(_making)
		_making = -1
	elif _made == null:
		kind.take(ROOMS)
		_make(kind.scene(ROOMS, true))
	_add_rooms()


func is_solid() -> bool:
	return house != null


## What its fires give at this hour.
func burn(hour: float) -> void:
	var glow := House.burns_at(kind.facts.hearths, hour)
	if absf(glow - _glow) < 0.002:
		return
	_glow = glow
	for name_: NodePath in [^"Walls", ^"Panes", ^"Dark"]:
		if _afar.has_node(name_):
			(_afar.get_node(name_) as GeometryInstance3D).set_instance_shader_parameter(&"fire", glow)
	if _afar.has_node(^"Smoke"):
		(_afar.get_node(^"Smoke") as Node3D).visible = glow > 0.0
		for puffs: GeometryInstance3D in _afar.get_node(^"Smoke").get_children():
			puffs.set_instance_shader_parameter(&"smokes", glow)


func _exit_tree() -> void:
	if _making >= 0:
		WorkerThreadPool.wait_for_task_completion(_making)
		_making = -1
	if _made != null:
		_made.free()
		_made = null


func _go_by_outside(away_: float) -> bool:
	if _outside == null and away_ < OUTSIDE_THERE:
		var scene := kind.scene(OUTER)
		if scene == null:
			return false
		kind.take(OUTER)
		_outside = scene.instantiate()
		_outside.visible = false
		add_child(_outside)
		_show_leaves()
		return true
	if _outside != null and away_ > OUTSIDE_THERE * STAYS:
		_outside.queue_free()
		_outside = null
		_walls.visible = true
		kind.leave(OUTER)
		return true
	return false


func _go_by_rooms(away_: float) -> bool:
	if house == null and _made == null and _making < 0 and away_ < INSIDE_THERE:
		var scene := kind.scene(ROOMS)
		if scene != null:
			kind.take(ROOMS)
			_making = WorkerThreadPool.add_task(_make.bind(scene))
		return false
	if _making >= 0:
		if not WorkerThreadPool.is_task_completed(_making):
			return false
		WorkerThreadPool.wait_for_task_completion(_making)
		_making = -1
	if _made != null:
		if _unbuilt.is_empty():
			_add_rooms()
		else:
			_build_shapes()
		return true
	if house != null and away_ > INSIDE_THERE * STAYS:
		house.queue_free()
		house = null
		_show_leaves()
		kind.leave(ROOMS)
		towns.changed.emit()
		return true
	return false


## On another thread: nothing of it is in the tree yet. There may be no Label3D in it ([Plot]).
func _make(scene: PackedScene) -> void:
	_made = scene.instantiate()
	for solid: CollisionShape3D in _made.find_children("*", "CollisionShape3D", true, false):
		if not solid.shape in _unbuilt:
			_unbuilt.append(solid.shape)


## The physics builds a shape when it is in the world for the first time, and keeps it. So each is there for a moment, in a body that touches nothing, for [constant BUILDS] at a time.
func _build_shapes() -> void:
	var since := Time.get_ticks_usec()
	while not _unbuilt.is_empty() and Time.get_ticks_usec() - since < BUILDS * 1000.0:
		var body := PhysicsServer3D.body_create()
		PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
		PhysicsServer3D.body_set_collision_layer(body, 0)
		PhysicsServer3D.body_set_collision_mask(body, 0)
		PhysicsServer3D.body_add_shape(body, _unbuilt.pop_back().get_rid())
		PhysicsServer3D.body_set_space(body, get_world_3d().space)
		PhysicsServer3D.free_rid(body)


func _add_rooms() -> void:
	house = _made
	_made = null
	_unbuilt.clear()
	towns.light(house)
	for node in house.get_node(^"Fires").get_children() if house.has_node(^"Fires") else []:
		var fire := node as HearthFire
		if fire != null:
			fire.gone = INSIDE
			fire.fades = FIRES_FADE
	house.is_lit = false
	house.lights_who_is_in = false
	add_child(house)
	_show_rooms(false)
	towns.changed.emit()


func _show_rooms(shows: bool) -> void:
	house.visible = shows
	house.is_lit = shows
	house.set_process(shows)
	for node in house.get_node(^"Fires").get_children() if house.has_node(^"Fires") else []:
		node.set_process(shows)
	_show_leaves()


## The doors as they are from afar are there only when the real ones are not, and so is the dark behind the windows.
func _show_leaves() -> void:
	if _afar.has_node(^"Dark"):
		(_afar.get_node(^"Dark") as Node3D).visible = house == null or not house.visible
	if _outside != null and _outside.has_node(^"Leaves"):
		(_outside.get_node(^"Leaves") as Node3D).visible = house == null or not house.visible


## Whether one can look in through a door, or where a shop sells from.
func _is_open() -> bool:
	if kind.facts.get("is_open", false):
		return true
	for door in house.doors():
		if door.is_open and "" in door.leads:
			return true
	return false
