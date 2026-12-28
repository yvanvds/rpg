class_name HollowFinds
extends Node3D
## What one can gather in the hollow trees (#426; docs/design/world-building.md, "Hollow trees"): in a few of them lies a material, a [MaterialPickup], by
## [constant PATH]. Most are empty. Which ones have something, and what, follows from their ids, so it is the same in every game.
##
## They are there while the player is near. What was gathered grows back on the next day, as everywhere, and is kept ([method save_state]).

const PATH := "res://data/world/hollow_finds.json"
const PICKUP := preload("res://scenes/items/material_pickup.tscn")
## Metres round the player within which they are there.
const REACH := 60.0
## The largest side of what lies there, in metres.
const SIZE := 0.32
## Seconds between looks round.
const LOOKS_EVERY := 0.25

var hollows: HollowTrees
var terrain: Terrain3D
var player: Node3D
## Forest -> as in [constant PATH].
var settings: Dictionary = {}

## The id of a hollow tree -> what lies in it.
var _finds: Dictionary[String, MaterialPickup] = {}
## The id of a hollow tree -> the day on which it was gathered.
var _gathered: Dictionary[String, int] = {}
var _due := 0.0


func _init() -> void:
	name = "HollowFinds"
	var found: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	settings = found if found is Dictionary else {}


func _physics_process(delta: float) -> void:
	_due -= delta
	if _due <= 0.0:
		_due = LOOKS_EVERY
		look()


## The id of the material in [param hollow], or "" when it is empty.
func material_in(hollow: HollowTrees.Hollow) -> String:
	var here: Dictionary = settings.get(hollow.forest, {})
	var some: Dictionary = here.get(hollow.holds, {})
	var random := RandomNumberGenerator.new()
	random.seed = hash([hollow.id, 426])
	if some.is_empty() or random.randf() >= here.share:
		return ""
	return some.keys()[random.rand_weighted(PackedFloat32Array(some.values()))]


## Lays what is missing round the player, and takes away what is far off.
func look() -> void:
	if hollows == null or not is_instance_valid(player):
		return
	var at := player.global_position
	var near := {}
	for hollow in hollows.near(at, REACH):
		near[hollow.id] = hollow
	for id: String in _finds.keys():
		var find := _finds[id]
		if find.taken_day > 0:
			_gathered[id] = find.taken_day
		else:
			_gathered.erase(id)
		if near.has(id):
			# Not through the wood.
			find.enabled = find.is_available() and near[id].is_open_to(at)
		else:
			find.free()
			_finds.erase(id)
	for id: String in near:
		if not _finds.has(id) and not material_in(near[id]).is_empty():
			_lay(near[id])
			_finds[id].enabled = _finds[id].is_available() and near[id].is_open_to(at)


## What lies there now: the id of the hollow tree -> it.
func finds() -> Dictionary[String, MaterialPickup]:
	return _finds


## What was gathered, for the save: the id of the hollow tree -> the day.
func save_state() -> Dictionary:
	look()
	return _gathered.duplicate()


## Goes on with what [method save_state] gave.
func load_state(data: Variant) -> void:
	_gathered.clear()
	for find: MaterialPickup in _finds.values():
		find.queue_free()
	_finds.clear()
	if data is Dictionary:
		for id: Variant in data:
			if id is String and (data[id] is float or data[id] is int) and data[id] > 0:
				_gathered[id] = int(data[id])


func _lay(hollow: HollowTrees.Hollow) -> void:
	var find: MaterialPickup = PICKUP.instantiate()
	find.material_id = material_in(hollow)
	find.model_size = SIZE
	find.spin_speed = 0.0
	find.taken_day = _gathered.get(hollow.id, 0)
	# At the back; in front where one can't go in, so that one reaches it from outside; and in the middle of one that is open on two sides.
	var towards := 1.0 if hollow.holds == HollowTrees.SMALL else -1.0 if hollow.looks.size() == 1 else 0.0
	find.position = hollow.place + hollow.looks[0] * towards * maxf(hollow.wide - SIZE / 2.0, 0.0)
	find.rotation.y = deg_to_rad(hash(hollow.id) % 360)
	if is_instance_valid(terrain):
		var ground := GroundHeight.at(terrain, find.position, NAN)
		if not is_nan(ground):
			find.position.y = ground
	add_child(find)
	if find.item != null and "luminous" in find.item.properties:
		find.glow()
	_finds[hollow.id] = find
