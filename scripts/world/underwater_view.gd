class_name UnderwaterView
extends Node3D
## The view of a camera that is under water (#296; docs/design/world-building.md, "Under
## water"). It follows whichever camera is current: while that is below the surface of the
## sea, a lake or a river, it shows scenes/world/underwater.gdshader over the whole picture and
## specks that drift in the water, and has the camera leave out the water's own meshes, whose
## surface that shader draws from below. All of that changes in one frame, and above water it
## does nothing.
##
## Player keeps the camera far enough from the surface that it never cuts through the view
## (Player.CAMERA_CUT).

## The group of every view under water, for [GraphicsApplier].
const GROUP := &"underwater_view"
const SCENE := "res://scenes/world/underwater_view.tscn"
const MOTE: QuadMesh = preload("res://scenes/world/mote.tres")
const SEA_MATERIAL := "res://scenes/world/sea_material.tres"
## Lower than this below the bed there is ground over the camera, and not the water.
const UNDER_BED := 0.5
## Seconds in which one kind of water goes over into another.
const TURN_SEC := 0.6
## Metres before the sea where a river begins to become it: mouth_from of water.gdshader.
const MOUTH := 55.0
## Or over so many times its width, for a wide one (mouth_wide there).
const MOUTH_WIDE := 1.2
const MOTES := 500

## The colour that each water scatters, and what a metre of it takes of the light: red, green,
## blue, in linear light. The sea's come from [constant SEA_COLOUR]. A lake is as clear as it
## lies high above the sea: [constant TARN] from [constant CLEAR_FROM] metres up, and
## [constant POND] at the sea.
const TARN := {"colour": Vector3(0.035, 0.155, 0.19), "takes": Vector3(0.26, 0.10, 0.11)}
## And [constant BLACK] in the blackest of the small ones.
const BLACK := {"colour": Vector3(0.030, 0.026, 0.016), "takes": Vector3(0.85, 1.05, 1.5)}
const POND := {"colour": Vector3(0.09, 0.16, 0.10), "takes": Vector3(0.50, 0.28, 0.40)}
const RIVER := {"colour": Vector3(0.085, 0.115, 0.07), "takes": Vector3(0.62, 0.42, 0.58)}
const CLEAR_FROM := 65.0
## The sea's colours, and where it gets colder, stand in this shader and nowhere else (#294).
const SEA_COLOUR := "res://scenes/world/sea_colour.gdshaderinc"
## They are for an eye above it: the part of what a metre of water takes there that it takes
## here, and how much brighter its colour is from within, where it is warm and where it is cold.
const SEA_CLEAR := 0.2
const SEA_BRIGHT := 1.25
const SEA_COLD_BRIGHT := 2.1
## How much darker it gets with each metre down, as a part of what a metre takes away.
const DARKER_DOWN := 0.32

## Where the water is. Set it before the node enters the tree.
var water: WaterLevel
## The light that comes from the sun or the moon.
var sun: DirectionalLight3D
## How finely the beams are drawn: [GraphicsApplier] sets it.
var beam_steps := 8
## The water the camera is in, or null above water.
var here: WaterLevel.Water = null
## What it last told the shaders of see-through things: what a metre of water takes, and its
## light. The renderer has no getter for them.
var see_through: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]

var _camera: Camera3D = null
var _drift := Vector3.ZERO
## The numbers of [constant SEA_COLOUR], by their names: float, or Vector3 in linear light.
var _sea := {}
## What the shader has now, by the name of its uniform.
var _look := {}
var _view: ShaderMaterial
var _specks: ShaderMaterial


static func create(in_water: WaterLevel, lit_by: DirectionalLight3D) -> UnderwaterView:
	var view: UnderwaterView = load(SCENE).instantiate()
	view.water = in_water
	view.sun = lit_by
	return view


func _ready() -> void:
	add_to_group(GROUP)
	_view = ((%Water as MeshInstance3D).mesh as QuadMesh).material
	_sea = _read_sea()
	# The sea's own noise, so that the lines of light are the ones seen from above.
	var sea: ShaderMaterial = load(SEA_MATERIAL)
	_view.set_shader_parameter("ripples", sea.get_shader_parameter("ripples"))
	_view.set_shader_parameter("cells", sea.get_shader_parameter("foam_noise_texture"))
	_view.set_shader_parameter("swell", sea.get_shader_parameter("swell"))
	var motes := MultiMesh.new()
	motes.transform_format = MultiMesh.TRANSFORM_3D
	motes.mesh = MOTE
	motes.instance_count = MOTES
	for i in MOTES:
		motes.set_instance_transform(i, Transform3D.IDENTITY)
	(%Motes as MultiMeshInstance3D).multimesh = motes
	_specks = MOTE.material
	_view.set_shader_parameter("darker_down", DARKER_DOWN)
	hide()


func _exit_tree() -> void:
	_leave()


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var eye := camera.get_camera_transform().origin if camera != null else Vector3.INF
	here = water_round(eye) if camera != null else null
	if here == null:
		_leave()
		return
	if camera != _camera:
		_leave()
		_camera = camera
		_camera.cull_mask &= ~WaterLevel.RENDER_LAYER
	_drift += here.current * delta
	_show_water(eye, 1.0 - exp(-delta * 3.0 / TURN_SEC) if visible else 1.0)
	show()


## The water that [param eye] is under, or null when it is above the water, on dry land, or in
## the ground.
func water_round(eye: Vector3) -> WaterLevel.Water:
	var found := water.at(eye)
	return found if found != null and eye.y < found.surface and eye.y > found.ground - UNDER_BED else null


func _leave() -> void:
	hide()
	if _camera == null:
		return
	if is_instance_valid(_camera):
		_camera.cull_mask |= WaterLevel.RENDER_LAYER
	_camera = null
	_tell_see_through(Vector3.ZERO, Vector3.ZERO)


## Gives the shaders of what is see-through the water before it (in_water.gdshaderinc).
func _tell_see_through(takes: Vector3, light: Vector3) -> void:
	see_through = [takes, light]
	RenderingServer.global_shader_parameter_set(&"water_takes", takes)
	RenderingServer.global_shader_parameter_set(&"water_light", light)


## Tells the shaders about the water round [param eye]. What differs from place to place goes
## over by [param share].
func _show_water(eye: Vector3, share: float) -> void:
	var look := look_of(here, eye.z)
	look["surface_normal"] = here.normal
	for id: String in look:
		_look[id] = lerp(_look[id], look[id], share) if _look.has(id) else look[id]
		_view.set_shader_parameter(id, _look[id])
	var up := here.surface - eye.y
	_view.set_shader_parameter("to_surface", up)
	_view.set_shader_parameter("waves", here.waves)
	_view.set_shader_parameter("swell_time", water.time)
	_view.set_shader_parameter("drift", Vector2(_drift.x, _drift.z))
	_view.set_shader_parameter("beam_steps", beam_steps)

	var environment := get_world_3d().environment
	var sky := Vector3.ZERO
	if environment != null:
		sky = _linear(environment.ambient_light_color) * environment.ambient_light_energy
	var sunny := _linear(sun.light_color) * sun.light_energy
	# And for what is see-through, as the shader counts it.
	var down := DARKER_DOWN * up
	var takes: Vector3 = _look.takes
	var dimmed := Vector3(exp(-takes.x * down), exp(-takes.y * down), exp(-takes.z * down))
	_tell_see_through(takes, _look.colour * (sky + sunny * maxf(sun.global_basis.z.y, 0.0)) * dimmed)
	_view.set_shader_parameter("sky_light", sky)
	_view.set_shader_parameter("sun_light", sunny)
	_view.set_shader_parameter("to_sun", sun.global_basis.z)

	_specks.set_shader_parameter("surface", here.surface)
	_specks.set_shader_parameter("drift", _drift)
	_specks.set_shader_parameter("colour", (sky + sunny) * exp(-0.05 * up) * 0.5)


## The look of [param of] at the z [param south]: the shader's colour and takes.
func look_of(of: WaterLevel.Water, south: float) -> Dictionary:
	if of.kind == WaterLevel.LAKE:
		var clear := smoothstep(0.0, CLEAR_FROM, of.level - (water.sea_level if is_finite(water.sea_level) else 0.0))
		return _between(_between(POND, TARN, maxf(clear * (1.0 - of.dark), of.clear)), BLACK, of.dark)
	var salt := 1.0 if of.kind == WaterLevel.SEA else 1.0 - smoothstep(0.0, maxf(MOUTH, MOUTH_WIDE * of.width), of.to_sea)
	return _between(RIVER, _look_of_sea(of.depth(), south), salt) if salt > 0.0 else RIVER.duplicate()


## sea_cold() and sea_water() of [constant SEA_COLOUR], over a bed [param bed] metres deep.
func _look_of_sea(bed: float, south: float) -> Dictionary:
	var cold := smoothstep(0.0, 1.0, (south - _sea.sea_warm_until) / (_sea.sea_cold_from - _sea.sea_warm_until))
	var shallow: Vector3 = _sea.sea_warm_shallow.lerp(_sea.sea_cold_shallow, cold)
	var deep: Vector3 = _sea.sea_warm_deep.lerp(_sea.sea_cold_deep, cold)
	return {"colour": shallow.lerp(deep, 1.0 - exp(-bed / _sea.sea_deep_at)) * lerpf(SEA_BRIGHT, SEA_COLD_BRIGHT, cold),
			"takes": (_sea.sea_warm_absorbs.lerp(_sea.sea_cold_absorbs, cold) + Vector3.ONE * lerpf(_sea.sea_warm_murk, _sea.sea_cold_murk, cold)) * SEA_CLEAR}


static func _between(one: Dictionary, other: Dictionary, share: float) -> Dictionary:
	return {"colour": (one.colour as Vector3).lerp(other.colour, share), "takes": (one.takes as Vector3).lerp(other.takes, share)}


static func _read_sea() -> Dictionary:
	var numbers := {}
	var code: String = (load(SEA_COLOUR) as ShaderInclude).code
	for found in RegEx.create_from_string("(?m)^uniform (float|vec3) (\\w+)([^=;]*)= (?:vec3\\()?([^;)]+)\\)?;").search_all(code):
		var values := found.get_string(4).split_floats(",")
		if found.get_string(1) == "float":
			numbers[found.get_string(2)] = values[0]
		elif found.get_string(3).contains("source_color"):
			numbers[found.get_string(2)] = _linear(Color(values[0], values[1], values[2]))
		else:
			numbers[found.get_string(2)] = Vector3(values[0], values[1], values[2])
	return numbers


static func _linear(colour: Color) -> Vector3:
	var light := colour.srgb_to_linear()
	return Vector3(light.r, light.g, light.b)
