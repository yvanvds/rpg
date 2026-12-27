class_name LowClouds
extends Node3D
## The clouds that lie low, between the land (#386; docs/design/sky-and-weather.md): those that fill the valleys on some mornings,
## which are a lake to who looks down on them and mist to who stands in them, and the brass-coloured smog over Gearhaven. How much
## there is of each says the [SkyWeather].
##
## Which valleys there are it works out from the ground, once: low land with much higher land round it.

## The group of these nodes, for GraphicsApplier.
const GROUP := &"low_clouds"
const VALLEY_SHADER := preload("res://scenes/env/valley_cloud.gdshader")
const SMOG_SHADER := preload("res://scenes/env/smog.gdshader")
## Metres between the places at which it looks at the ground, and how many of those from a place on it looks for the bottom of the
## valley and for the hills round it.
const STEP := 128.0
const BOTTOM := 4
const HILLS := 6
## Metres above the bottom to which a valley is full.
const DEEP := 42.0
## How high the hills round it are at least, in metres, for a cloud to stay, and for a whole one.
const HIGH_ENOUGH := Vector2(75.0, 150.0)
## How much its bottom rises at most, in metres a metre: on a slope a cloud runs away.
const TOO_STEEP := Vector2(0.06, 0.12)
## So high above the sea at least: nothing holds a cloud at the coast.
const ABOVE_SEA := 12.0
## The haze of who is in one.
const MIST := 0.02
## The player's graphics setting "clouds" -> the places along a line of sight through the smog.
const SMOG_STEPS := {"low": 8, "medium": 14, "high": 20, "ultra": 28}

var weather: SkyWeather
var environment: WorldEnvironment
var sun: DirectionalLight3D
## The weather, whose haze this lays over the land; without one there is the usual.
var now: Weather
## A key of [constant SMOG_STEPS].
var quality := "medium"
## How far into a cloud the camera is, 0 to 1.
var inside := 0.0

## The cloud's surface at each place, in metres, and how much of a cloud there is.
var _levels: Image
var _land := Rect2()
var _valleys: MeshInstance3D
var _smog: MeshInstance3D
var _fog := 0.0
var _terrain: Terrain3D


func _init() -> void:
	name = "LowClouds"
	add_to_group(GROUP)
	# After what lights the world in a frame (SunCycle).
	process_priority = 5


## Puts them over [param terrain], which is in the tree. [param smog_at] is the middle of the settlement with the smog, as x and z,
## or Vector2.INF.
func begin(terrain: Terrain3D, sea_level: float, smog_at: Vector2) -> void:
	_fog = environment.environment.fog_density
	_terrain = terrain
	var size := terrain.region_size * terrain.vertex_spacing
	var box := Rect2(Vector2(terrain.data.region_locations[0]) * size, Vector2.ZERO) if not terrain.data.region_locations.is_empty() else Rect2()
	for region in terrain.data.region_locations:
		box = box.merge(Rect2(Vector2(region) * size, Vector2.ONE * size))
	_look_for_valleys(terrain, box, sea_level)
	_valleys = _show(PlaneMesh.new(), VALLEY_SHADER)
	var surface: PlaneMesh = _valleys.mesh
	surface.size = _land.size
	surface.subdivide_width = _levels.get_width() - 1
	surface.subdivide_depth = _levels.get_height() - 1
	_valleys.position = Vector3(_land.get_center().x, 0.0, _land.get_center().y)
	_valleys.custom_aabb = AABB(Vector3(-_land.size.x / 2.0, sea_level - 10.0, -_land.size.y / 2.0), Vector3(_land.size.x, 2000.0, _land.size.y))
	_tell(_valleys, "levels", ImageTexture.create_from_image(_levels))
	_tell(_valleys, "land", Vector4(_land.position.x, _land.position.y, _land.size.x, _land.size.y))
	_tell(_valleys, "billows", load(CloudCover.BILLOWS))
	if smog_at == Vector2.INF or not GroundHeight.exists(terrain, Vector3(smog_at.x, 0.0, smog_at.y)):
		return
	var about: Dictionary = SkyWeather.read().smog
	_smog = _show(BoxMesh.new(), SMOG_SHADER)
	var reach: float = about.reach
	var high: float = about.high
	(_smog.mesh as BoxMesh).size = Vector3(reach * 2.0, high, reach * 2.0)
	_smog.position = GroundHeight.on_ground(terrain, Vector3(smog_at.x, 0.0, smog_at.y)) + Vector3.UP * (high / 2.0 - 20.0)
	_tell(_smog, "size", Vector3(reach, high, reach))
	_tell(_smog, "billows", load(CloudCover.BILLOWS))


## How high the cloud over [param place] would stand, or NAN where there is no valley.
func level_at(place: Vector3) -> float:
	var there := _at(place)
	return there.r if there.g > 0.5 else NAN


func _process(_delta: float) -> void:
	if weather == null or _valleys == null:
		return
	var look := environment.environment
	var ambient := look.ambient_light_color.srgb_to_linear() * look.ambient_light_energy
	var shine := sun.light_color.srgb_to_linear() * sun.light_energy
	var up := maxf(sun.global_basis.z.y, 0.15)
	_valleys.visible = weather.valleys > 0.01
	var camera := get_viewport().get_camera_3d()
	inside = 0.0
	if _valleys.visible:
		if camera != null:
			var there := _at(camera.global_position)
			inside = smoothstep(there.r + 2.0, there.r - 14.0, camera.global_position.y) * there.g * weather.valleys
		var light := ambient * 0.75 + shine * lerpf(0.35, 0.75, up)
		_tell(_valleys, "light", Vector3(light.r, light.g, light.b))
		_tell(_valleys, "to_sun", sun.global_basis.z)
		_tell(_valleys, "sun_light", Vector3(shine.r, shine.g, shine.b))
		_tell(_valleys, "much", weather.valleys)
		_tell(_valleys, "inside", inside)
		_tell(_valleys, "drifted", weather.drifted)
		if inside > 0.0:
			look.fog_light_color = Color(look.fog_light_color.srgb_to_linear().lerp(light, inside), 1.0).linear_to_srgb()
	var haze := _fog
	var hides := 0.0
	if is_instance_valid(now) and camera != null:
		var high := camera.global_position.y - GroundHeight.at(_terrain, camera.global_position, 0.0)
		# In a cave there is hardly any.
		var open := 1.0 if high > 0.0 or not GroundHeight.is_under(_terrain, camera.global_position) else 0.25
		haze = lerpf(_fog, now.haze(_fog, high), open)
		hides = now.hides_sky(high) * open
	look.fog_density = maxf(haze, lerpf(_fog, MIST, inside * inside))
	look.fog_sky_affect = maxf(hides, 0.9 * inside)
	if _smog != null:
		var light := ambient * 0.8 + shine * 0.7
		_tell(_smog, "light", Vector3(light.r, light.g, light.b))
		_tell(_smog, "sun_light", Vector3(shine.r, shine.g, shine.b))
		_tell(_smog, "to_sun", sun.global_basis.z)
		_tell(_smog, "much", weather.smog)
		_tell(_smog, "drifted", weather.drifted)
		_tell(_smog, "steps", SMOG_STEPS[quality])


func _show(mesh: PrimitiveMesh, shader: Shader) -> MeshInstance3D:
	var shown := MeshInstance3D.new()
	var material := ShaderMaterial.new()
	material.shader = shader
	# Over the water, which knows nothing of them.
	material.render_priority = 20
	mesh.material = material
	shown.mesh = mesh
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shown.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(shown)
	return shown


func _tell(shown: MeshInstance3D, what: String, value: Variant) -> void:
	((shown.mesh as PrimitiveMesh).material as ShaderMaterial).set_shader_parameter(what, value)


func _at(place: Vector3) -> Color:
	var at := (Vector2(place.x, place.z) - _land.position) / STEP - Vector2(0.5, 0.5)
	var from := Vector2i(at.floor())
	var part := at - at.floor()
	return _pixel(from).lerp(_pixel(from + Vector2i(1, 0)), part.x).lerp(_pixel(from + Vector2i(0, 1)).lerp(_pixel(from + Vector2i(1, 1)), part.x), part.y)


func _pixel(at: Vector2i) -> Color:
	at = at.clamp(Vector2i.ZERO, _levels.get_size() - Vector2i.ONE)
	return _levels.get_pixelv(at)


func _look_for_valleys(terrain: Terrain3D, box: Rect2, sea_level: float) -> void:
	var count := Vector2i((box.size / STEP).ceil()).max(Vector2i.ONE * 2)
	_land = Rect2(box.position, Vector2(count) * STEP)
	var ground := PackedFloat32Array()
	for z in count.y:
		for x in count.x:
			var at := _land.position + (Vector2(x, z) + Vector2(0.5, 0.5)) * STEP
			ground.append(GroundHeight.at(terrain, Vector3(at.x, 0.0, at.y), sea_level))
	_levels = valleys_of(ground, count, sea_level)


## Where low cloud lies on land with this height at each of [param count] places, row by row, [constant STEP] apart: a picture with
## how high its surface is, in metres, and how much of a cloud there is.
static func valleys_of(ground: PackedFloat32Array, count: Vector2i, sea_level: float) -> Image:
	var bottom := _wide(ground, count, BOTTOM, func(one: float, other: float) -> float: return minf(one, other))
	var hills := _wide(ground, count, HILLS, func(one: float, other: float) -> float: return maxf(one, other))
	for time in 2:
		bottom = _blurred(bottom, count, 3)
	hills = _blurred(hills, count, 2)
	var levels := Image.create_empty(count.x, count.y, false, Image.FORMAT_RGF)
	var much := PackedFloat32Array()
	for z in count.y:
		for x in count.x:
			var here := bottom[z * count.x + x]
			var rises := Vector2(bottom[z * count.x + mini(x + 1, count.x - 1)] - bottom[z * count.x + maxi(x - 1, 0)],
					bottom[mini(z + 1, count.y - 1) * count.x + x] - bottom[maxi(z - 1, 0) * count.x + x]).length() / (2.0 * STEP)
			much.append(smoothstep(HIGH_ENOUGH.x, HIGH_ENOUGH.y, hills[z * count.x + x] - here) * (1.0 - smoothstep(TOO_STEEP.x, TOO_STEEP.y, rises))
					* smoothstep(sea_level + ABOVE_SEA, sea_level + 2.0 * ABOVE_SEA, here))
	much = _blurred(much, count, 1)
	for z in count.y:
		for x in count.x:
			levels.set_pixel(x, z, Color(bottom[z * count.x + x] + DEEP, much[z * count.x + x], 0.0))
	return levels


## The lowest or the highest of [param values] within [param reach] places, as [param which] says.
static func _wide(values: PackedFloat32Array, count: Vector2i, reach: int, which: Callable) -> PackedFloat32Array:
	for way: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
		var found := values.duplicate()
		for z in count.y:
			for x in count.x:
				var best := values[z * count.x + x]
				for off in range(-reach, reach + 1):
					var at := (Vector2i(x, z) + way * off).clamp(Vector2i.ZERO, count - Vector2i.ONE)
					best = which.call(best, values[at.y * count.x + at.x])
				found[z * count.x + x] = best
		values = found
	return values


static func _blurred(values: PackedFloat32Array, count: Vector2i, reach: int) -> PackedFloat32Array:
	for way: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
		var found := values.duplicate()
		for z in count.y:
			for x in count.x:
				var sum := 0.0
				for off in range(-reach, reach + 1):
					var at := (Vector2i(x, z) + way * off).clamp(Vector2i.ZERO, count - Vector2i.ONE)
					sum += values[at.y * count.x + at.x]
				found[z * count.x + x] = sum / (2 * reach + 1)
		values = found
	return values
