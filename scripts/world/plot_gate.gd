class_name PlotGate
extends HouseDoor
## A gate in what stands round a [Plot] (#495; docs/design/plots.md, "Gates"): a door as those of a house are. One can close by itself.

## After so many seconds it closes by itself when nobody stands in it; 0 leaves it to people.
@export var closes_after := 0.0
@export var starts_open := false

var _since := 0.0


func _ready() -> void:
	super()
	if starts_open:
		swing(true, true)


func _physics_process(delta: float) -> void:
	super(delta)
	if closes_after > 0.0 and is_open:
		# HouseDoor stops when it is where it goes; this one goes on counting.
		set_physics_process(true)
		_since += delta
		if _since > closes_after and not _is_somebody_near():
			swing(false)
	else:
		_since = 0.0


func _is_somebody_near() -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = size.x + 0.4
	query.shape = ball
	query.transform.origin = threshold() + Vector3.UP * 0.9
	return get_world_3d().direct_space_state.intersect_shape(query, 64).any(func(hit: Dictionary) -> bool: return hit.collider is CharacterBody3D)
