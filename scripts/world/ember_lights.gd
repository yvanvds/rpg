class_name EmberLights
extends Node3D
## The light that trees with glowing bark throw round their foot (#410; docs/design/trees-and-foliage.md, "The rare trees"), or that glowing moss does
## (#413; "The trees of the Southwood"), or drops do (#455), or a lamp tree on the road below it (#458): the few nearest to the camera each have a light, in the colour of their glow. By day one
## doesn't see it; that of moss, which is stronger, of drops and of lamps goes out.

## The player's graphics setting "lod" -> how many lights there are at the most, beside those of [WonderField].
const LIGHTS := {"low": 2, "medium": 6, "high": 6, "ultra": 6}
## Metres from the camera within which one has a light; it comes and goes over the last [constant FADES] of them.
const WITHIN := 55.0
const FADES := 15.0
## The farthest ones are dim before another tree gets their light, over this share of the way: or one sees it jump.
const DIMS := 0.25
const EACH := 0.4  # Seconds from one look at which are near to the next.
## Metres over the ground, how far it reaches, both for a tree as large as its kind, and how strong it is; and the same for one that glows with moss,
## up its trunk and on its boughs.
const HIGH := 1.5
const REACH := 11.0
const STRENGTH := 1.5
const OF_MOSS := Vector3(3.4, 19.0, 5.0)
## And for a small tree with drops that glow.
const OF_DROPS := Vector3(2.3, 9.0, 1.7)
## A lamp tree lights the road, from its knot: how far that reaches and how strong it is; and it is seen from farther away than the others, coming over the last metres of it, so that one sees
## no light come on where one is going.
const OF_LAMPS := Vector2(18.0, 11.0)
const LAMPS_WITHIN := 95.0
const LAMPS_FADE := 40.0
## A kind that gives less than this, as the palewood does, lights nothing.
const LEAST := 0.1

var trees: TreeField
var camera: Camera3D
## Of each kind that lights something, the colour of its light.
var _kinds: Dictionary[String, Color] = {}
var _mossy: Array[String] = []
var _dewy: Array[String] = []
## Of each kind of lamp tree, where its knot is.
var _lamps: Dictionary[String, Vector3] = {}
var _is_lamp: Array[bool] = []
var _strong := PackedFloat32Array()
var _only_at_night: Array[bool] = []
var _feet := PackedVector3Array()
var _lights: Array[OmniLight3D] = []
var _next := 0.0
## Metres from the camera to the nearest tree that gets no light, or INF.
var _up_to := INF


## Gives light to those of [param field] whose kind is a key of [param glows], which has the light of each ([method TreeField.glow_of]).
## Those in [param mossy] glow with moss, and those in [param dewy] with drops; of the lamp trees [param lamps] has where the knot is.
func begin(field: TreeField, glows: Dictionary[String, Vector3], from: Camera3D, mossy: Array[String] = [], dewy: Array[String] = [], lamps: Dictionary[String, Vector3] = {}) -> void:
	_lamps = lamps
	_mossy = mossy
	_dewy = dewy
	trees = field
	camera = from
	for kind in glows:
		if glows[kind].x + glows[kind].y + glows[kind].z >= LEAST:
			var color := glows[kind] / glows[kind][glows[kind].max_axis_index()]
			_kinds[kind] = Color(color.x, color.y, color.z).linear_to_srgb()
	if _kinds.is_empty():
		set_process(false)
		return
	for i: int in LIGHTS.values().max():
		var light := OmniLight3D.new()
		light.light_specular = 0.2
		light.omni_attenuation = 1.3
		light.hide()
		add_child(light)
		_lights.append(light)
		_strong.append(STRENGTH)
		_only_at_night.append(false)
		_is_lamp.append(false)
		_feet.append(Vector3.ZERO)


func _process(delta: float) -> void:
	if not is_instance_valid(camera) or not camera.is_inside_tree():
		return
	_next -= delta
	if _next <= 0.0:
		_next = EACH
		_share_out()
	for i in _lights.size():
		var light := _lights[i]
		if light.visible:
			var within := LAMPS_WITHIN if _is_lamp[i] else WITHIN
			var near := 1.0 - smoothstep(within - (LAMPS_FADE if _is_lamp[i] else FADES), within, light.global_position.distance_to(camera.global_position))
			if is_finite(_up_to):
				near *= 1.0 - smoothstep((1.0 - DIMS) * _up_to, _up_to, _feet[i].distance_to(camera.global_position))
			if _is_lamp[i]:
				# It burns steadily.
				light.light_energy = _strong[i] * near * LampGlow.lit(_feet[i], SunCycle.shown_twilight)
				continue
			if _only_at_night[i]:
				near *= 1.0 - SunCycle.shown_twilight
			light.light_energy = _strong[i] * near * (0.85 + 0.15 * sin(Time.get_ticks_msec() * 0.00055 + light.global_position.x))


## The lights that are on.
func lit() -> Array[OmniLight3D]:
	return _lights.filter(func(light: OmniLight3D) -> bool: return light.visible)


func _share_out() -> void:
	var here := camera.global_position
	# Of each tree: where it stands, and its kind.
	var found: Array[Array] = []
	for kind in _kinds:
		for tree in trees.near(here, LAMPS_WITHIN if kind in _lamps else WITHIN, kind):
			found.append([trees.transform_of(tree), kind])
	found.sort_custom(func(one: Array, other: Array) -> bool: return one[0].origin.distance_squared_to(here) < other[0].origin.distance_squared_to(here))
	var most: int = LIGHTS[trees.quality]
	_up_to = found[most][0].origin.distance_to(here) if found.size() > most else INF
	for i in _lights.size():
		_lights[i].visible = i < mini(found.size(), most)
		if _lights[i].visible:
			var stands: Transform3D = found[i][0]
			_feet[i] = stands.origin
			var size := stands.basis.get_scale().y
			_only_at_night[i] = found[i][1] in _mossy or found[i][1] in _dewy
			var how := OF_MOSS if found[i][1] in _mossy else OF_DROPS if found[i][1] in _dewy else Vector3(HIGH, REACH, STRENGTH)
			_is_lamp[i] = found[i][1] in _lamps
			if _is_lamp[i]:
				how = Vector3(_lamps[found[i][1]].y, OF_LAMPS.x, OF_LAMPS.y)
			_strong[i] = how.z
			_lights[i].light_color = _kinds[found[i][1]]
			_lights[i].global_position = stands * _lamps[found[i][1]] if _is_lamp[i] else stands.origin + Vector3.UP * how.x * size
			_lights[i].omni_range = how.y * size
