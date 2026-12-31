class_name Caves
extends Node3D
## The caves under the ground of a Terrain3D (#383; docs/design/world-building.md, "A cave"): those
## of data/world/caves.json that have ground at their mouth. It cuts their holes in the ground in
## memory, never in the world's files, and puts their rock, light and collision under it.
##
## The ground is a map of heights, so whoever asks only for the height at a place gets the hill over a cave. What
## can be underground asks [method GroundHeight.floor_under] and [method GroundHeight.is_under].
##
## The light of the sky, the fill lights of global illumination and the quarter of the sun that its
## shadows let through know nothing of a roof. The rock leaves them out by itself (cave_rock.gdshader), and what
## stands in a cave gets the light of the rooms ([Cave]). The lights go out for all while [member walker] is deep in.

const FILE := "res://data/world/caves.json"
## The name that a terrain's caves have in it.
const NAME := ^"Caves"

## Who the lights go by.
var walker: Node3D
var environment: WorldEnvironment
## What lights the world by the hour; without one the light stays as [member environment] has it.
var sun_cycle: SunCycle
## What is wrong with those that are not there.
var problems := PackedStringArray()

var _sun: DirectionalLight3D
## How much of the sun its shadows take away, outside.
var _shadow := 1.0
## The lights that fill the shade with SDFGI on -> their energy.
var _fills: Dictionary[DirectionalLight3D, float] = {}
var _light_from_above := Color.BLACK
## Of each cave that is not there yet: its task, its shape and its data.
var _digging: Array[Array] = []
var _daylight := 1.0


## The caves of [param terrain], or null.
static func of(terrain: Terrain3D) -> Caves:
	return terrain.get_node_or_null(NAME) as Caves


## Digs the caves of [param file] under [param terrain], which is in the tree and has no holes there yet. Their rock is worked
## out on other threads: they are there after [method finish].
static func dig(terrain: Terrain3D, light: WorldEnvironment, who: Node3D, file := FILE) -> Caves:
	var caves := Caves.new()
	caves.name = String(NAME)
	# After what lights the world in a frame (SunCycle).
	caves.process_priority = 10
	caves.walker = who
	caves.environment = light
	caves._sun = light.get_node(^"Sun")
	caves._shadow = caves._sun.shadow_opacity
	for node in light.get_children():
		var fill := node as DirectionalLight3D
		if fill != null and fill.is_in_group(GraphicsApplier.FILL_LIGHT_GROUP):
			caves._fills[fill] = fill.light_energy
	var look := light.environment
	caves._light_from_above = Color(look.ambient_light_color.srgb_to_linear() * look.ambient_light_energy, 1.0).linear_to_srgb()
	terrain.add_child(caves)
	var shapes: Array[CaveShape] = []
	for data in read(file):
		var shape := CaveShape.new(data)
		shape.look_at_ground(func(at: Vector3) -> float: return GroundHeight.at(terrain, at))
		if not shape.problem.is_empty():
			caves.problems.append("%s: %s" % [data.id, shape.problem])
			continue
		shapes.append(shape)
		caves._digging.append([WorkerThreadPool.add_task(shape.build), shape, data])
	var holes := PackedVector3Array()
	for shape in shapes:
		holes.append_array(shape.holes)
	open_ground(terrain, holes)
	return caves


## Puts the caves there, as soon as their rock is.
func finish() -> void:
	for cave: Array in _digging:
		WorkerThreadPool.wait_for_task_completion(cave[0])
		add_child(Cave.new(cave[1], cave[2]))
	_digging.clear()


static func read(file := FILE) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if FileAccess.file_exists(file):
		found.assign(JSON.parse_string(FileAccess.get_file_as_string(file)).caves)
	return found


func get_caves() -> Array[Cave]:
	var found: Array[Cave] = []
	found.assign(get_children())
	return found


## The vertices that the ground has no more.
func get_holes() -> PackedVector3Array:
	var found := PackedVector3Array()
	for cave in get_caves():
		found.append_array(cave.shape.holes)
	return found


## The height of the floor of the cave that [param at] is in, NAN when it is in none.
func floor_at(at: Vector3) -> float:
	for cave in get_caves():
		var height := cave.shape.floor_at(cave.to_local(at))
		if is_finite(height):
			return cave.global_position.y + height
	return NAN


## How much of the light from outside comes to [param at]: 1 in the open.
func daylight_at(at: Vector3) -> float:
	for cave in get_caves():
		var here := cave.to_local(at)
		if is_finite(cave.shape.floor_at(here)):
			return cave.shape.daylight_at(here)
	return 1.0


func _process(_delta: float) -> void:
	var light := sun_cycle.light_from_above() if sun_cycle != null else _light_from_above
	for cave in get_caves():
		cave.light_rooms(light)
	var before := _daylight
	_daylight = daylight_at(walker.global_position) if walker != null and GroundHeight.is_under(get_parent(), walker.global_position) else 1.0
	if _daylight < 1.0 or before < 1.0:
		_dim(_daylight)


func _exit_tree() -> void:
	for cave: Array in _digging:
		WorkerThreadPool.wait_for_task_completion(cave[0])
	_digging.clear()
	# The rest is gone with the world.
	if _daylight < 1.0 and environment.environment.sdfgi_enabled:
		RenderingServer.global_shader_parameter_set(&"gi_fill", 1.0)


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


## Takes the vertices at [param holes] out of the ground of [param terrain], in memory, and gives them those [param marks] in the control map ([CellarGround]).
static func open_ground(terrain: Terrain3D, holes: PackedVector3Array, marks := 0) -> void:
	var opened: Array[Terrain3DRegion] = []
	for hole in holes:
		if marks != 0:
			terrain.data.set_control(hole, terrain.data.get_control(hole) | marks)
		terrain.data.set_control_hole(hole, true)
		var region := terrain.data.get_regionp(hole)
		if region not in opened:
			opened.append(region)
	for region in opened:
		region.edited = true
	if not opened.is_empty():
		terrain.data.update_maps(Terrain3DRegion.TYPE_CONTROL, false)
		# What was solid round the middle of the world before still is.
		terrain.collision.update(Vector2i.MAX, true)
	for region in opened:
		region.edited = false
		# It is not for the world's files.
		region.modified = false
