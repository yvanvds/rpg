class_name HouseVane
extends MeshInstance3D
## The brass hood on a chimney that turns away from the wind by itself (#494; docs/design/houses.md): its mouth, along +X, looks where the wind goes. The harder it blows, the less it keeps still.

## How fast it comes round, and how far it swings, in radians, in a wind of strength 1.
const TURNS := 1.6
const SWINGS := 0.5

var _wind: Wind
var _time := 0.0
var _noise := FastNoiseLite.new()


func _ready() -> void:
	_noise.seed = hash(global_position.snappedf(0.1))
	_noise.frequency = 0.35
	_wind = get_tree().get_first_node_in_group(Wind.GROUP) as Wind


func _process(delta: float) -> void:
	_time += delta
	if _wind == null:
		return
	var way := atan2(-Wind.WAY.y, Wind.WAY.x) + SWINGS * sqrt(_wind.strength) * _noise.get_noise_1d(_time) * 2.0
	global_rotation.y = lerp_angle(global_rotation.y, way, 1.0 - exp(-delta * TURNS))
