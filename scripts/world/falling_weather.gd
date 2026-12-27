class_name FallingWeather
extends Node3D
## What falls out of the sky round the camera (#387, #388; docs/design/sky-and-weather.md, "What falls"): rain and snow, magic dust and
## sparks, as much of each as the [Weather] says, with the one [Wind]. Near by each drop and flake is drawn, farther away sheets of them,
## and rain splashes on what it hits. Dust and sparks give light of their own: each of them is drawn, also farther away, and at night some
## light what is round them. Nothing falls under a roof, in a cave or below water: [OpenSky] knows where.
##
## The shaders move them by themselves; this only adds up how far they have fallen, so that nothing jumps when the wind changes.
## Something else that falls is an entry in [constant LOOKS], and in [constant Weather.FAIR] and [constant Weather.FALLS].

## The group of these nodes, for GraphicsApplier.
const GROUP := &"falling_weather"
const NEAR_SHADER := preload("res://scenes/env/falling.gdshader")
const FAR_SHADER := preload("res://scenes/env/falling_far.gdshader")
const SPLASH_SHADER := preload("res://scenes/env/splash.gdshader")
const GLOWING_SHADER := preload("res://scenes/env/glowing.gdshader")
## The player's graphics setting "weather" -> how many there are at most of the drops or flakes near by, of the sheets farther away, and
## of the splashes. For what glows, "far" is how many times [constant GLOWING_FAR] motes there are farther away, and "lights" how many light
## what is round them.
const QUALITY := {
	"low": {"near": 3000, "far": 160, "splashes": 0, "lights": 0},
	"medium": {"near": 9000, "far": 400, "splashes": 300, "lights": 4},
	"high": {"near": 15000, "far": 700, "splashes": 600, "lights": 6},
	"ultra": {"near": 24000, "far": 1100, "splashes": 1000, "lights": 8},
}
## What each looks like. "falls" is how fast it comes down and how much faster half of it does, "drifts" how fast it goes with a wind
## of strength 1, all in m/s; "box" the metres round the camera in which it is, near by and farther away; "size" and "longer" how wide
## and long it is in metres, in a calm and what a storm adds to that; "thick" how opaque, near by and farther away; "cell" the size of the
## squares in a sheet that have one each, and "drop" how much of its square that takes; "shine" how much of the light it has.
## What has "glows", the two colours that it goes between, gives light of its own, by day and at night as much as "bright"; "from" the metres
## before the eye within which it is left out, "halo" is how
## many times as wide as itself the light round it is, "sways_fast" how fast it goes to and fro, "flickers" 1 for sparks, and "lights" how
## strong the light is that some of it gives to what is round it. "rises" is the share of the sparks that warm air
## carries up, "up" at so many m/s, and "drawn_out" for how many seconds of their way one sees them at once. What is "even" is spread evenly, all
## of it goes down together, and no wind gathers it in curtains. "many" is the share of [constant QUALITY] that there is of it.
const LOOKS := {
	"rain": {"falls": Vector2(8.5, 1.2), "drifts": 7.5, "box": [Vector3(18, 12, 18), Vector3(100, 32, 100)], "size": Vector2(0.003, 0.3),
			"longer": 0.15, "thick": Vector2(0.4, 0.22), "cell": Vector2(0.1, 0.9), "drop": Vector2(0.13, 0.34), "sways": 0.0, "shine": 1.15, "splashes": true},
	"snow": {"falls": Vector2(1.25, 1.35), "drifts": 7.0, "box": [Vector3(16, 10, 16), Vector3(80, 32, 80)], "size": Vector2(0.017, 0.0),
			"longer": 0.05, "thick": Vector2(0.95, 0.55), "cell": Vector2(0.17, 0.17), "drop": Vector2(0.13, 0.13), "sways": 0.22, "shine": 1.35, "splashes": false},
	"dust": {"falls": Vector2(0.17, 0.13), "drifts": 2.5, "box": [Vector3(18, 10, 18), Vector3(72, 24, 72)], "size": Vector2(0.007, 0.0),
			"longer": 0.0, "many": 0.2, "glows": [Color(1.0, 0.8, 0.42), Color(0.72, 1.0, 0.6)], "bright": Vector2(3.4, 1.5), "halo": 7.0,
			"from": 0.8, "sways": 0.55, "sways_fast": 0.35, "flickers": 0.0, "lights": 0.33, "splashes": false},
	"embers": {"falls": Vector2(1.0, 1.1), "drifts": 5.0, "box": [Vector3(18, 12, 18), Vector3(72, 24, 72)], "size": Vector2(0.0062, 0.0),
			"longer": 0.0, "many": 0.34, "glows": [Color(1.0, 0.13, 0.02), Color(1.0, 0.5, 0.12)], "bright": Vector2(7.0, 4.2), "halo": 4.0,
			"from": 1.5, "sways": 0.16, "sways_fast": 3.4, "flickers": 1.0, "rises": 0.35, "up": 1.1, "drawn_out": 0.04, "lights": 0.45,
			"splashes": false},
	"quiet": {"falls": Vector2(0.17, 0.0), "drifts": 0.0, "box": [Vector3(16, 10, 16), Vector3(80, 32, 80)], "size": Vector2(0.032, 0.0),
			"longer": 0.0, "many": 0.6, "even": true, "thick": Vector2(0.95, 0.4), "cell": Vector2(0.21, 0.21), "drop": Vector2(0.13, 0.13), "sways": 0.0,
			"shine": 1.45, "splashes": false},
}
## What ember rain makes of the rain: a fine, slow drizzle, lit by the sparks. "falls", "size" and "cell" are as in [constant LOOKS], "amount" how
## much of it one sees, "tint" the colour of the light on it and "light" what it has of the sparks, in linear light.
const DRIZZLE := {"falls": Vector2(3.0, 0.8), "size": Vector2(0.0028, 0.17), "cell": Vector2(0.08, 0.4), "amount": 1.0, "tint": Vector3(2.1, 1.35, 0.75),
		"light": Vector3(0.2, 0.085, 0.028)}
const GLOWING_FAR := 7
## The motes that light what is round them: seconds from the sky to the ground, metres of the way that one sees, metres round the camera, and
## metres that their light reaches.
const LIGHT_LASTS := 9.0
const LIGHT_FROM := 2.6
const LIGHTS_ROUND := 7.0
const LIGHT_REACHES := 4.5
## In a stronger wind than this flakes are drawn out along their way.
const DRAWN_OUT := 0.6
## Metres after which the way it has fallen begins again: as often as the boxes of all fit in it.
const FAR := 14400.0
## The amount above which it is worth drawing.
const LEAST := 0.01

## A key of [constant QUALITY].
var quality := "medium":
	set(value):
		if value != quality:
			quality = value
			_make()
var weather: Weather
var wind: Wind
var sun_cycle: SunCycle
var water: WaterLevel
var open_sky := OpenSky.new()

## What falls -> its parts: "near", "far" and "splashes".
var _parts := {}
var _lights: Array[OmniLight3D] = []
## What falls -> how far it has fallen, and the faster half of it.
var _fallen := {}
## How far the sparks that go up have gone.
var _risen := Vector3.ZERO
var _time := 0.0


func _init() -> void:
	name = "FallingWeather"
	add_to_group(GROUP)
	# After the camera, the wind and what lights the world.
	process_priority = 1002
	for what: String in LOOKS:
		_fallen[what] = [Vector3.ZERO, Vector3.ZERO]
	_make()


## Has it fall on [param terrain] and on the water of [param on_water], either of which may be null. [param who] is no roof.
func begin(terrain: Terrain3D, on_water: WaterLevel, who: CollisionObject3D) -> void:
	open_sky.terrain = terrain
	open_sky.water = on_water
	open_sky.exclude = [who.get_rid()]
	water = on_water


## The meshes that show [param what] falls.
func parts_of(what: String) -> Dictionary:
	return _parts[what]


func _physics_process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera != null and is_instance_valid(weather) and LOOKS.keys().any(func(what: String) -> bool: return weather.now[what] > 0.0):
		open_sky.look(get_world_3d().direct_space_state, camera.global_position)


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not is_instance_valid(weather) or camera == null:
		return
	_time = fposmod(_time + delta, 1000.0)
	var strength := wind.strength if is_instance_valid(wind) else 0.3
	var there := water.at(camera.global_position) if is_instance_valid(water) else null
	var under := there != null and camera.global_position.y < there.surface
	var fine: float = weather.now.embers
	for what: String in LOOKS:
		var look: Dictionary = LOOKS[what]
		var falls: Vector2 = look.falls.lerp(DRIZZLE.falls, fine) if what == "rain" else look.falls
		var drifts := Vector3(Wind.WAY.x, 0.0, Wind.WAY.y) * float(look.drifts) * strength
		var fallen: Array = _fallen[what]
		for i in 2:
			fallen[i] = (fallen[i] + (drifts + Vector3.DOWN * (falls.x + i * falls.y)) * delta).posmod(FAR)
		var amount: float = 0.0 if under else weather.now[what]
		var all: Dictionary = _parts[what]
		for part: MeshInstance3D in all.values():
			part.visible = amount > LEAST
		if amount <= LEAST:
			continue
		var way: Vector3 = drifts + Vector3.DOWN * (falls.x + 0.5 * falls.y)
		var light: Vector3 = Vector3.ONE * lerpf(look.bright.y, look.bright.x, _daylight()) if look.has("glows") else _light() * float(look.shine)
		var size: Vector2 = look.size + Vector2(0.0, look.longer * smoothstep(DRAWN_OUT, 1.0, strength))
		if what == "rain" and fine > 0.0:
			amount = maxf(amount, DRIZZLE.amount * fine)
			light = light * Vector3.ONE.lerp(DRIZZLE.tint, fine) + DRIZZLE.light * fine
			size = size.lerp(DRIZZLE.size, fine)
		if what == "rain":
			_tell(all.far, "cell", look.cell.lerp(DRIZZLE.cell, fine))
		if look.has("rises"):
			var up := drifts + Vector3.UP * float(look.up)
			_risen = (_risen + up * delta).posmod(FAR)
			for i in 2:
				_tell([all.near, all.far][i], "way_up", up)
				_tell([all.near, all.far][i], "risen", _risen.posmodv(look.box[i]))
		for part: String in all:
			_tell(all[part], "amount", amount)
			_tell(all[part], "light", light)
			_tell(all[part], "time", _time)
		_tell(all.near, "size", size)
		for i in 2:
			var shown: MeshInstance3D = [all.near, all.far][i]
			_tell(shown, "way", way)
			_tell(shown, "fallen", fallen[0].posmodv(look.box[i]))
			_tell(shown, "fallen_fast", fallen[1].posmodv(look.box[i]))
		_tell(all.far, "blown", Vector2(fallen[0].x, fallen[0].z))
		if look.has("glows"):
			_tell(all.far, "size", look.size)
	_shine_round(camera.global_position, not under)


## Has some of the motes light what is round them, each on its way down to the ground, and then another one elsewhere. By day one doesn't
## see it.
func _shine_round(eye: Vector3, falls: bool) -> void:
	var much := 0.0
	var look := {}
	for what: String in LOOKS:
		if LOOKS[what].has("lights") and weather.now[what] > much:
			much = weather.now[what]
			look = LOOKS[what]
	much *= (1.0 - _daylight()) * float(falls)
	for i in _lights.size():
		var light := _lights[i]
		light.visible = much > LEAST
		if not light.visible:
			continue
		var turn := _time / LIGHT_LASTS + float(i) / _lights.size()
		var lot := Vector2(_chance(i, floori(turn)), _chance(i + 50, floori(turn)))
		var age := turn - floorf(turn)
		if age < light.get_meta(&"age", 2.0):
			var at := eye + Vector3(lot.x - 0.5, 0.0, lot.y - 0.5) * 2.0 * LIGHTS_ROUND
			var top := open_sky.top_at(at)
			light.set_meta(&"at", Vector3(at.x, top, at.z))
		light.set_meta(&"age", age)
		var place: Vector3 = light.get_meta(&"at")
		light.visible = place.y > OpenSky.NOTHING
		light.global_position = place + Vector3(0.3 * sin(0.7 * _time + i), lerpf(LIGHT_FROM, 0.15, age), 0.3 * cos(0.5 * _time + i))
		light.light_color = look.glows[0].lerp(look.glows[1], lot.x)
		light.light_energy = much * float(look.lights) * smoothstep(0.0, 0.25, age) * (1.0 - smoothstep(0.75, 1.0, age))


static func _chance(number: int, turn: int) -> float:
	return fposmod(sin(number * 12.9898 + turn * 78.233) * 43758.5453, 1.0)


## 1 by day, and 0 at night.
func _daylight() -> float:
	return clampf(4.0 * sun_cycle.light_in_air().get_luminance(), 0.0, 1.0) if is_instance_valid(sun_cycle) else 1.0


func _light() -> Vector3:
	if not is_instance_valid(sun_cycle):
		return Vector3.ONE * 0.7
	var light := sun_cycle.light_in_air()
	# At night one sees it only by the little light that it catches.
	light *= lerpf(2.4, 1.0, clampf(4.0 * light.get_luminance(), 0.0, 1.0))
	return Vector3(light.r, light.g, light.b)


func _make() -> void:
	_lights.clear()
	for part in get_children():
		remove_child(part)
		part.queue_free()
	var most: Dictionary = QUALITY[quality]
	for i: int in most.lights:
		var light := OmniLight3D.new()
		light.omni_range = LIGHT_REACHES
		light.light_specular = 0.2
		light.visible = false
		light.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(light)
		_lights.append(light)
	for what: String in LOOKS:
		var look: Dictionary = LOOKS[what]
		var many: float = look.get("many", 1.0)
		if look.has("glows"):
			_parts[what] = _make_glowing(look, int(many * most.near), GLOWING_FAR * most.far)
			continue
		var all := {"near": _show(NEAR_SHADER, int(many * most.near), look.has("even")), "far": _show(FAR_SHADER, most.far, look.has("even"))}
		_tell(all.far, "curtains", 0.0 if look.has("even") else 1.0)
		_tell(all.near, "box", look.box[0])
		_tell(all.near, "thick", look.thick.x)
		_tell(all.near, "sways", look.sways)
		_tell(all.far, "box", look.box[1])
		_tell(all.far, "thick", look.thick.y)
		_tell(all.far, "cell", look.cell)
		_tell(all.far, "drop", look.drop)
		if look.splashes and most.splashes > 0:
			all.splashes = _show(SPLASH_SHADER, most.splashes)
		_parts[what] = all


func _make_glowing(look: Dictionary, near: int, far: int) -> Dictionary:
	var all := {"near": _show(GLOWING_SHADER, near), "far": _show(GLOWING_SHADER, far)}
	for i in 2:
		var shown: MeshInstance3D = all.values()[i]
		_tell(shown, "box", look.box[i])
		_tell(shown, "colour", look.glows[0])
		_tell(shown, "other_colour", look.glows[1])
		for about: String in ["halo", "from", "sways", "sways_fast", "flickers"]:
			_tell(shown, about, look[about])
		if look.has("rises"):
			_tell(shown, "rises", look.rises)
			_tell(shown, "drawn_out", look.drawn_out)
	# There the near ones end.
	_tell(all.far, "from", 0.4 * look.box[0].x)
	return all


func _show(shader: Shader, count: int, even := false) -> MeshInstance3D:
	var shown := MeshInstance3D.new()
	shown.mesh = _mesh(count, even)
	var material := ShaderMaterial.new()
	material.shader = shader
	# Over the water and what else one sees through.
	material.render_priority = 30
	material.set_shader_parameter(&"tops", open_sky.picture)
	shown.material_override = material
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shown.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# It is wherever the camera is.
	shown.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	shown.visible = false
	add_child(shown)
	return shown


static func _tell(shown: MeshInstance3D, what: StringName, value: Variant) -> void:
	(shown.material_override as ShaderMaterial).set_shader_parameter(what, value)


## So many squares: in VERTEX the place of each in the box, 0 to 1, in UV its corner and in UV2 its chance. If [param even], the first
## ones of it are as evenly spread as all are, however many one takes.
static func _mesh(count: int, even := false) -> ArrayMesh:
	var random := RandomNumberGenerator.new()
	random.seed = 387
	var places := PackedVector3Array()
	var corners := PackedVector2Array()
	var chances := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in count:
		var place := Vector3(random.randf(), random.randf(), random.randf())
		if even:
			# Steps through the box that never come near to where one was, and a little aside from there.
			place = ((i + 1) * Vector3(0.8191725, 0.6710436, 0.5497005) + 0.02 * place).posmod(1.0)
		var chance := Vector2((i + 0.5) / count, random.randf())
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			places.append(place)
			corners.append(corner)
			chances.append(chance)
		for corner: int in [0, 1, 2, 0, 2, 3]:
			indices.append(4 * i + corner)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = places
	arrays[Mesh.ARRAY_TEX_UV] = corners
	arrays[Mesh.ARRAY_TEX_UV2] = chances
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
