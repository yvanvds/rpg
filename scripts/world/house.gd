class_name House
extends Node3D
## A house that one can walk through (#492; docs/design/houses.md), as tools/generate_houses.gd built it (assets/houses/<id>.scn): its rooms, the light in them, and the fires in its hearths.
##
## Light: what one sees in the rooms has its share of the daylight in its vertices (house_inside.gdshader), and is on a render layer of its own, for which one probe has all of the light from outside.
## Who stands in a room gets that room's light from a [ReflectionProbe], in place of the light of the sky, or of SDFGI. The lights that no roof stops go out for all while [member walker] is in the
## house, as in a cave ([Caves]).
##
## The hearths burn by [member hearths], whether anybody is home or not.

## The render layers of what is in the rooms, as the rock of a cave has it, and of the panes.
const RENDER_LAYER := Cave.RENDER_LAYER
## Of what is outside although it hangs in a room, such as the outer side of a door: the light of the rooms doesn't change it. Not 1 << 17, on which characters are ([Lantern]).
const OUTER_LAYER := 1 << 16
const PANES_LAYER := OUTER_LAYER
## When the hearths burn, by the hour: from when, and until when the next day.
const BURN := {"evening": Vector2(17.0, 7.5), "always": Vector2(0.0, 24.0), "never": Vector2.ZERO}
## Hours that a fire takes to come up and to die down.
const KINDLES := 0.4
## How much of the colour of the light from outside is gone inside, and what one sees by where there is none.
const GREYER := 0.6
## What the land before the windows throws in of the sun's light.
const FROM_LAND := 0.32
const LEAST_LIGHT := Color(0.2, 0.2, 0.21)
## The light that the walls throw back at who stands in a room with a fire of strength 1.
const FIRELIGHT := Color(1.0, 0.62, 0.34)
## How far the light of a room goes over into the next, and how fast the outside comes and goes for who walks in.
const BLEND := 0.35
## So many rooms at most light who is in them, those nearest to [member walker], and one goes out only for another that is so many metres nearer: Godot has room for 64 probes in the whole world,
## and the mansion has 36 rooms (#504).
const MOST_LIT := 16
const STAYS_LIT := 0.5
## One is in a room as soon as one stands so far in its doorway.
const SILL := 0.12
const DIMS := 2.5
## So far into the walls of a cellar, in metres, the ground is left out: the edge of that is seen from nowhere.
const INTO_CELLAR_WALLS := 0.12

## Of each room: "id", "name", "use", "box" (an AABB from its floor), "outline" (where its walls are, in x and z, for no house is square), "daylight", the share of the light from outside, "firelight",
## "furniture": what has its place where ("for" and an AABB), and "stands", a free place on its floor.
@export var rooms: Array[Dictionary] = []
## Of each stair: the ids of the rooms "from" and "to", and where its "foot" and its "top" are, a step before and after it. One with "climbs" is a [Ladder], under
## "Ladders", which one climbs instead of walking up (#585).
@export var stairs: Array[Dictionary] = []
## The same of each stair on the outside, which leads "to" the door of a room.
@export var outside_stairs: Array[Dictionary] = []
## What a porch was built to look at: "of" what, as the town's records call it, "from" where somebody sits there, and the "way" to look. Who lays out the yard puts it there.
@export var views: Array[Dictionary] = []
## A key of [constant BURN].
@export var hearths := "evening"

## Who the lights go by, and what lights the world. Without them the rooms have their light, but nothing outside goes dim.
var walker: Node3D
var environment: WorldEnvironment
var sun_cycle: SunCycle
## The GameClock (or a stand-in with an "hour").
var clock: Node
## How high the fires burn now, 0 to 1.
var burns := 0.0
## Whether anything in it is lit as in a house, and whether its rooms light who is in them. Without these it has no probes: Godot has room for 64, and crashes past that. One that was drawn keeps its place
## for as long as it is in the world, also when it is hidden, so they are freed.
var is_lit := true:
	set(value):
		is_lit = value
		_set_probes()
var lights_who_is_in := true:
	set(value):
		lights_who_is_in = value
		_set_probes()

var _sun: DirectionalLight3D
var _shadow := 1.0
var _fills: Dictionary[DirectionalLight3D, float] = {}
var _outside := Color(0.5, 0.55, 0.6)
## By the index of the room.
var _probes: Dictionary[int, ReflectionProbe] = {}
var _whole: ReflectionProbe
var _daylight := 1.0
var _lit: Array[GeometryInstance3D] = []


func _ready() -> void:
	# After what lights the world in a frame (SunCycle).
	process_priority = 10
	if clock == null:
		clock = get_node_or_null(^"/root/GameClock")
	leave_outside(self)
	for node: GeometryInstance3D in find_children("*", "GeometryInstance3D", true, false):
		if node.layers == RENDER_LAYER:
			_lit.append(node)
	_set_probes()


## Goes by this [param look], the world's environment with its "Sun", by [param cycle] if there is one, and by where [param who] is. A house that comes while somebody
## may be in another needs [param before], what [method undimmed] found when nobody was in any.
func light_by(look: WorldEnvironment, cycle: SunCycle, who: Node3D, before := undimmed(look)) -> void:
	environment = look
	sun_cycle = cycle
	walker = who
	_sun = look.get_node(^"Sun")
	_shadow = before.shadow
	_fills.assign(before.fills)
	var sky := look.environment
	_outside = Color(sky.ambient_light_color.srgb_to_linear() * sky.ambient_light_energy, 1.0).linear_to_srgb()


## Has the light of the rooms leave out all in [param part] of a house that has no layer of its own: it is outside, or shines by itself. The Hobdays' house was built without that layer for its walls and panes (#492),
## and what grows or turns on a roof never has it.
static func leave_outside(part: Node) -> void:
	for node: GeometryInstance3D in part.find_children("*", "GeometryInstance3D", true, false):
		if node.layers == 1:
			node.layers = OUTER_LAYER


## How strong the lights of [param look] are that no roof stops, while nobody is under one.
static func undimmed(look: WorldEnvironment) -> Dictionary:
	var fills: Dictionary[DirectionalLight3D, float] = {}
	for node in look.get_children():
		var fill := node as DirectionalLight3D
		if fill != null and fill.is_in_group(GraphicsApplier.FILL_LIGHT_GROUP):
			fills[fill] = fill.light_energy
	return {"shadow": (look.get_node(^"Sun") as DirectionalLight3D).shadow_opacity, "fills": fills}


func doors() -> Array[HouseDoor]:
	var found: Array[HouseDoor] = []
	found.assign(get_node(^"Doors").get_children())
	return found


## The index in [member rooms] of the room that [param at] is in, or -1.
func room_at(at: Vector3) -> int:
	var here := to_local(at) + Vector3.UP * 0.1
	for i in rooms.size():
		var box: AABB = rooms[i].box
		if here.y > box.position.y - 0.25 and here.y < box.end.y + 0.12 and Geometry2D.is_point_in_polygon(Vector2(here.x, here.z), rooms[i].outline):
			return i
	return -1


## The rooms under the ground, from their floors: whoever puts the house down leaves the ground out there, and [constant INTO_CELLAR_WALLS] farther, or it would lie in them.
func cellars() -> Array[AABB]:
	var found: Array[AABB] = []
	for room in rooms:
		if (room.box as AABB).position.y < -1.0:
			found.append(room.box)
	return found


## Where the floor of the room [param id] is free, for who is put there.
func middle_of(id: String) -> Vector3:
	for room in rooms:
		if room.id == id:
			return to_global(room.stands)
	return Vector3.INF


## How high fires burn at that [param hour] that burn by that [param when].
static func burns_at(when: String, hour: float) -> float:
	var span: Vector2 = BURN.get(when, Vector2.ZERO)
	if span.y - span.x >= 24.0:
		return 1.0
	var long := fposmod(span.y - span.x, 24.0)
	if long == 0.0:
		return 0.0
	var since := fposmod(hour - span.x, 24.0)
	return clampf(since / KINDLES, 0.0, 1.0) * clampf((long - since) / KINDLES, 0.0, 1.0)


func _process(delta: float) -> void:
	if rooms.size() > MOST_LIT and not _probes.is_empty():
		_light_nearest()
	light()
	var target := 1.0
	if walker != null:
		var room := room_at(walker.global_position)
		target = rooms[room].daylight if room >= 0 else 1.0
	var before := _daylight
	_daylight = move_toward(_daylight, target, delta * DIMS)
	if _sun != null and (_daylight < 1.0 or before < 1.0):
		_dim(_daylight)


## Gives the rooms and the fires what they have at this hour.
func light() -> void:
	burns = burns_at(hearths, clock.hour) if clock != null else 0.0
	var flickers := 0.0
	var fires := 0
	for node in get_node(^"Fires").get_children() if has_node(^"Fires") else []:
		var fire := node as HearthFire
		fire.burns = burns
		flickers += fire.flickers()
		fires += 1
	var glow := burns * (flickers / fires if fires > 0 else 0.0)
	for part in _lit:
		part.set_instance_shader_parameter(&"fire", glow)
	if has_node(^"Smoke"):
		(get_node(^"Smoke") as Node3D).visible = burns > 0.0
		for puffs: GeometryInstance3D in get_node(^"Smoke").get_children():
			puffs.set_instance_shader_parameter(&"smokes", burns)
	var sky := sun_cycle.light_from_above() if sun_cycle != null else _outside
	var grey := sky.get_luminance()
	sky = sky.lerp(Color(grey, grey, grey), GREYER)
	if _sun != null:
		sky = (sky.srgb_to_linear() + _sun.light_color.srgb_to_linear() * _sun.light_energy * FROM_LAND).linear_to_srgb()
		sky.a = 1.0
	if _whole != null:
		_whole.ambient_color = sky
	for i in _probes:
		var color := sky.srgb_to_linear() * float(rooms[i].daylight) + LEAST_LIGHT.srgb_to_linear() + FIRELIGHT.srgb_to_linear() * (float(rooms[i].firelight) * glow)
		color.a = 1.0
		_probes[i].ambient_color = color.linear_to_srgb()


func _exit_tree() -> void:
	if _daylight < 1.0 and _sun != null:
		_dim(1.0)
		_daylight = 1.0


## Leaves [param share] of the light that no roof stops.
func _dim(share: float) -> void:
	if sun_cycle != null:
		sun_cycle.fill_share = share
	else:
		for fill in _fills:
			fill.light_energy = _fills[fill] * share
	_sun.shadow_opacity = lerpf(1.0, _shadow, share)
	if environment.environment.sdfgi_enabled:
		RenderingServer.global_shader_parameter_set(&"gi_fill", share)


## One for all that is of the rooms, and one for each room, for who is in it.
func _set_probes() -> void:
	if not is_inside_tree():
		return
	if is_lit and _whole == null and not rooms.is_empty():
		var all: AABB = rooms[0].box
		for room in rooms:
			all = all.merge(room.box)
		_whole = _add_probe(all.grow(1.5), RENDER_LAYER)
	elif not is_lit and _whole != null:
		_whole.free()
		_whole = null
	if is_lit and lights_who_is_in and _probes.is_empty():
		_light_nearest()
	elif not (is_lit and lights_who_is_in):
		for i in _probes:
			_probes[i].free()
		_probes.clear()
	light()


## Gives a probe to the [constant MOST_LIT] rooms nearest to [member walker], and takes it from the others first, so that there are never more.
func _light_nearest() -> void:
	var nearest: Array = range(rooms.size())
	if rooms.size() > MOST_LIT:
		var here := to_local(walker.global_position) if walker != null else Vector3.ZERO
		var away := nearest.map(func(i: int) -> float:
			var box: AABB = rooms[i].box
			return here.distance_to(here.clamp(box.position, box.end)) - (STAYS_LIT if _probes.has(i) else 0.0))
		nearest.sort_custom(func(a: int, b: int) -> bool: return away[a] < away[b] or away[a] == away[b] and a < b)
		nearest.resize(MOST_LIT)
	for i: int in _probes.keys():
		if i not in nearest:
			_probes[i].free()
			_probes.erase(i)
	for i: int in nearest:
		if not _probes.has(i):
			_probes[i] = _add_probe((rooms[i].box as AABB).grow(BLEND), ~(RENDER_LAYER | OUTER_LAYER | WaterLevel.RENDER_LAYER) & 0xFFFFF)


## A probe with nothing in it: no light comes from there but the ambient.
func _add_probe(box: AABB, layers: int) -> ReflectionProbe:
	var probe := ReflectionProbe.new()
	probe.position = box.get_center()
	probe.size = box.size
	probe.blend_distance = BLEND
	probe.interior = true
	probe.cull_mask = 0
	probe.reflection_mask = layers
	probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	add_child(probe)
	return probe
