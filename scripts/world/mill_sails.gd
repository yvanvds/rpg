class_name MillSails
extends Node3D
## The sails of a windmill, which go round as hard as the wind blows (#505; docs/design/plots.md, "A town of wheat and horses"). Its "Sails" turn round its +Z, which is the way the mill looks. In a calm they stand still, but
## where they stopped is never the same.

## Turns in a second in a wind of strength 1, and the strength below which they stand.
const FAST := 0.2
const CALM := 0.06
## How slowly something so heavy gets going and stops, in shares of a second.
const HEAVY := 0.22

## The wind (or a stand-in with a "strength").
var wind: Node
## Turns in a second, now.
var speed := 0.0

var _sails: Node3D


func _ready() -> void:
	_sails = get_node(^"Sails")
	if wind == null:
		wind = get_tree().get_first_node_in_group(Wind.GROUP)
	speed = wants()
	_sails.rotation.z += fposmod(global_position.x * 0.37 + global_position.z * 0.53, TAU)


## How fast they would go in this wind.
func wants() -> float:
	var strength: float = wind.strength if wind != null else 0.5
	return FAST * smoothstep(CALM, 1.0, strength) + FAST * 0.18 * smoothstep(CALM, CALM * 2.0, strength)


func _process(delta: float) -> void:
	speed = lerpf(speed, wants(), 1.0 - exp(-delta * HEAVY))
	# From the front they go round against the clock, as those of most mills do.
	_sails.rotation.z = fposmod(_sails.rotation.z + TAU * speed * delta, TAU)
