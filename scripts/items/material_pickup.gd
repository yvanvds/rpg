class_name MaterialPickup
extends Interactable
## A material lying in the world for the player to gather
## (scenes/items/material_pickup.tscn; docs/design/items.md).
##
## It shows the material's model, turning slowly, and offers "Gather" and
## the material's name. Using it puts [member count] of the material in the
## player's inventory (Player.inventory) and the pickup disappears; when the
## pack is full it says so and stays. A gathered pickup grows back at the
## start of the next in-game day (GameClock.day_changed).
##
## Place it with x and z only: in the "snap_to_ground" group, the area's
## Terrain puts it on the ground. It has no collider, so it is not baked
## into the navigation mesh. The Village saves which pickups are gathered,
## and on what day.

## Every MaterialPickup in the tree is in this group.
const PICKUP_GROUP := &"material_pickup"
## The toast when the pack is full: what happened, and what to do.
const PACK_FULL_EYEBROW := "Pack full"
const PACK_FULL_BODY := "Make room, then gather it."

## The material's id (data/items/materials.json).
@export var material_id := ""
## How many are picked up at once.
@export_range(1, 99) var count := 1
## The model's largest side, in metres.
@export var model_size := 0.5
## How fast the model turns, in radians per second.
@export var spin_speed := 0.6

## The in-game day it was gathered on (GameClock.day), or 0 while it is
## there to pick up.
var taken_day := 0
## The world data the material comes from; the WorldData autoload when null
## at ready.
var world: Node
## The clock it grows back by; the GameClock autoload when null at ready.
var clock: Node
## The material, or null when the id is unknown.
var item: Item

var _model: Node3D


func _enter_tree() -> void:
	super()
	add_to_group(PICKUP_GROUP)


func _ready() -> void:
	if world == null:
		world = get_node_or_null("/root/WorldData")
	if clock == null:
		clock = get_node_or_null("/root/GameClock")
	if world != null:
		item = Item.from_data(world, material_id)
	if item == null:
		push_error("MaterialPickup %s: unknown material \"%s\"" % [name, material_id])
		enabled = false
		return
	_model = ItemVisuals.make_model(item, world, model_size)
	if _model != null:
		# It turns in each frame, and not with the physics (#354).
		_model.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(_model)
	if clock != null and clock.has_signal(&"day_changed"):
		clock.day_changed.connect(func(_day: int) -> void: refresh())
	refresh()


func _process(delta: float) -> void:
	if _model != null and visible:
		_model.rotate_y(spin_speed * delta)


## Whether it is there to pick up: never gathered, or gathered on an
## earlier day.
func is_available() -> bool:
	if item == null:
		return false
	return taken_day == 0 or (clock != null and int(clock.day) > taken_day)


## Shows or hides it by [method is_available]; one that has grown back
## forgets the day it was gathered.
func refresh() -> void:
	var available := is_available()
	if available:
		taken_day = 0
	enabled = available
	visible = available


func get_prompt_name() -> String:
	return item.display_name if item != null else prompt_name


## Puts the material in [param player]'s inventory (whose added signal tells
## the player) and disappears, or tells the player their pack is full.
func interact(player: Node) -> void:
	if not is_available():
		return
	var inventory: Variant = player.get(&"inventory")
	if not inventory is Inventory:
		return
	if not inventory.add(item, count):
		if player.has_method(&"show_message"):
			player.show_message(PACK_FULL_EYEBROW, item.display_name, PACK_FULL_BODY, BvToasts.KIND_WARNING)
		return
	taken_day = int(clock.day) if clock != null else 1
	refresh()
	super(player)


## Has it give a little light in the material's colour, so that one finds it. Once it is in the tree.
func glow() -> void:
	if item == null:
		return
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var tinted := mesh.get_surface_override_material(i) as BaseMaterial3D
			if tinted != null:
				tinted.emission_enabled = true
				tinted.emission = item.tint
				tinted.emission_energy_multiplier = 0.9
	var light := OmniLight3D.new()
	light.light_color = item.tint
	light.light_energy = 0.35
	light.omni_range = 1.4
	light.position = Vector3.UP * 0.35
	light.distance_fade_enabled = true
	light.distance_fade_begin = 25.0
	add_child(light)


## Every MaterialPickup under [param root].
static func all(root: Node) -> Array[MaterialPickup]:
	var result: Array[MaterialPickup] = []
	for node in root.find_children("*", "", true, false):
		if node is MaterialPickup:
			result.append(node)
	return result
