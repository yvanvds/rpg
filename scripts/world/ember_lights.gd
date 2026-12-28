class_name EmberLights
extends Node3D
## The light that trees with glowing bark throw round their foot (#410; docs/design/trees-and-foliage.md, "The rare trees"): the few nearest to the
## camera each have a light, in the colour of their glow. By day one doesn't see it.

const MOST := 4
## Metres from the camera within which one has a light; it comes and goes over the last [constant FADES] of them.
const WITHIN := 55.0
const FADES := 15.0
const EACH := 0.4  # Seconds from one look at which are near to the next.
## Metres over the ground, and how far it reaches, both for a tree as large as its kind.
const HIGH := 1.5
const REACH := 11.0
const STRENGTH := 1.5
## A kind that gives less than this, as the palewood does, lights nothing.
const LEAST := 0.1

var trees: TreeField
var camera: Camera3D
var _kinds: Array[String] = []
var _lights: Array[OmniLight3D] = []
var _next := 0.0


## Gives light to those of [param field] whose kind is a key of [param glows], which has the light of each ([method TreeField.glow_of]).
func begin(field: TreeField, glows: Dictionary[String, Vector3], from: Camera3D) -> void:
	trees = field
	camera = from
	var color := Vector3.ZERO
	for kind in glows:
		if glows[kind].x + glows[kind].y + glows[kind].z >= LEAST:
			_kinds.append(kind)
			color += glows[kind]
	if _kinds.is_empty():
		set_process(false)
		return
	color /= maxf(color[color.max_axis_index()], 0.001)
	for i in MOST:
		var light := OmniLight3D.new()
		light.light_color = Color(color.x, color.y, color.z).linear_to_srgb()
		light.light_specular = 0.2
		light.omni_attenuation = 1.3
		light.hide()
		add_child(light)
		_lights.append(light)


func _process(delta: float) -> void:
	if not is_instance_valid(camera) or not camera.is_inside_tree():
		return
	_next -= delta
	if _next <= 0.0:
		_next = EACH
		_share_out()
	for light in _lights:
		if light.visible:
			var near := 1.0 - smoothstep(WITHIN - FADES, WITHIN, light.global_position.distance_to(camera.global_position))
			light.light_energy = STRENGTH * near * (0.85 + 0.15 * sin(Time.get_ticks_msec() * 0.00055 + light.global_position.x))


## The lights that are on.
func lit() -> Array[OmniLight3D]:
	return _lights.filter(func(light: OmniLight3D) -> bool: return light.visible)


func _share_out() -> void:
	var here := camera.global_position
	var found: Array[Transform3D] = []
	for kind in _kinds:
		for tree in trees.near(here, WITHIN, kind):
			found.append(trees.transform_of(tree))
	found.sort_custom(func(one: Transform3D, other: Transform3D) -> bool: return one.origin.distance_squared_to(here) < other.origin.distance_squared_to(here))
	for i in _lights.size():
		_lights[i].visible = i < found.size()
		if i < found.size():
			var size := found[i].basis.get_scale().y
			_lights[i].global_position = found[i].origin + Vector3.UP * HIGH * size
			_lights[i].omni_range = REACH * size
