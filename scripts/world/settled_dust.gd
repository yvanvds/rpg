class_name SettledDust
extends Node3D
## The magic dust that one can gather (#388; docs/design/sky-and-weather.md, "Magical weather"): where a dust fall has laid enough, small
## heaps of it lie here and there round the player, each a [MaterialPickup]. When the dust is gone, so are they.
##
## Where they lie follows from the place and the day of the fall, so they are at the same places after loading. What was gathered of this
## fall is kept ([method save_state]), and does not come back.

## The material, in data/items/materials.json.
const MATERIAL := "glimmerdust"
const PICKUP := preload("res://scenes/items/material_pickup.tscn")
## The land is divided in squares of so many metres, of which this share has a heap.
const SQUARE := 16.0
const SHARE := 0.4
## Metres round the player within which they are there.
const REACH := 44.0
## How much dust has to lie, as [member Weather.settled].
const LEAST := 0.25
## The normal of the ground goes up at least so much where one lies.
const LEVEL := 0.85
## A heap's largest side, in metres.
const SIZE := 0.3
## Seconds between looks round.
const LOOKS_EVERY := 0.5

var weather: Weather
var terrain: Terrain3D
var water: WaterLevel
var player: Node3D

## Square -> its heap.
var _heaps: Dictionary[Vector2i, MaterialPickup] = {}
## The squares of which it was gathered -> true.
var _gathered: Dictionary[Vector2i, bool] = {}
## The day on which this dust fell, or -1 when it was set by hand.
var _day := -1
var _due := 0.0


func _init() -> void:
	name = "SettledDust"


func _physics_process(delta: float) -> void:
	_due -= delta
	if _due <= 0.0:
		_due = LOOKS_EVERY
		look()


## Lays the heaps that are missing round the player, and takes away those that are far off or gone.
func look() -> void:
	if not is_instance_valid(weather) or not is_instance_valid(player):
		return
	var day := weather.dust_day()
	# Who walks out of the wood and back finds it as they left it, as long as it is the dust of the same fall.
	if day != _day and (day >= 0 or weather.settled <= 0.0):
		_gathered.clear()
		_day = day
	elif day < 0 and weather.settled <= 0.0:
		_gathered.clear()
	var at := player.global_position
	var there := weather.settled >= LEAST
	for square: Vector2i in _heaps.keys():
		if not there or _place_of(square).distance_to(Vector2(at.x, at.z)) > REACH + SQUARE:
			_heaps[square].queue_free()
			_heaps.erase(square)
	if not there:
		return
	var first := Vector2i(floori((at.x - REACH) / SQUARE), floori((at.z - REACH) / SQUARE))
	for z in range(first.y, first.y + ceili(2.0 * REACH / SQUARE) + 1):
		for x in range(first.x, first.x + ceili(2.0 * REACH / SQUARE) + 1):
			var square := Vector2i(x, z)
			if not _heaps.has(square) and not _gathered.has(square) and _chance(square, 0) < SHARE:
				_lay(square)


## The heaps that lie there now.
func heaps() -> Array[MaterialPickup]:
	return _heaps.values()


## What was gathered of the dust that lies there, for the save; {} when that doesn't matter.
func save_state() -> Dictionary:
	if _day < 0 or _gathered.is_empty():
		return {}
	return {"day": _day, "gathered": _gathered.keys().map(func(square: Vector2i) -> Array: return [square.x, square.y])}


## Goes on with what [method save_state] gave; of another fall it is forgotten.
func load_state(data: Variant) -> void:
	_gathered.clear()
	_day = -1
	if not data is Dictionary or not (data.get("day") is float or data.get("day") is int) or not data.get("gathered") is Array:
		return
	_day = int(data.day)
	for square: Variant in data.gathered:
		if square is Array and square.size() == 2:
			_gathered[Vector2i(int(square[0]), int(square[1]))] = true


func _lay(square: Vector2i) -> void:
	var place := _place_of(square)
	var at := Vector3(place.x, player.global_position.y, place.y)
	at.y = GroundHeight.at(terrain, at, NAN)
	if is_nan(at.y) or not weather.is_open(at + Vector3.UP * 0.2) or (is_instance_valid(water) and water.at(at) != null):
		return
	var up := terrain.data.get_normal(at)
	if not up.is_finite() or up.y < LEVEL:
		return
	var heap: MaterialPickup = PICKUP.instantiate()
	heap.material_id = MATERIAL
	heap.model_size = SIZE
	heap.spin_speed = 0.0
	heap.basis = Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, _chance(square, 3) * TAU)
	heap.position = at
	add_child(heap)
	_glow(heap)
	heap.interacted.connect(func(_player: Node) -> void:
		_gathered[square] = true
		_heaps.erase(square)
		heap.queue_free())
	_heaps[square] = heap


## It gives a little light, so that one finds it.
func _glow(heap: MaterialPickup) -> void:
	if heap.item == null:
		return
	for mesh: MeshInstance3D in heap.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var tinted := mesh.get_surface_override_material(i) as BaseMaterial3D
			if tinted != null:
				tinted.emission_enabled = true
				tinted.emission = heap.item.tint
				tinted.emission_energy_multiplier = 0.9
	var light := OmniLight3D.new()
	light.light_color = heap.item.tint
	light.light_energy = 0.35
	light.omni_range = 1.4
	light.position = Vector3.UP * 0.35
	light.distance_fade_enabled = true
	light.distance_fade_begin = 25.0
	heap.add_child(light)


func _place_of(square: Vector2i) -> Vector2:
	return (Vector2(square) + Vector2(0.15 + 0.7 * _chance(square, 1), 0.15 + 0.7 * _chance(square, 2))) * SQUARE


func _chance(square: Vector2i, number: int) -> float:
	var random := RandomNumberGenerator.new()
	random.seed = hash([square, number, _day])
	return random.randf()
