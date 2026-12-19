class_name OwnedGoods
extends Interactable
## Something lying in the world that belongs to an NPC: a sword on the smith's
## rack, a loaf on the tavern's shelf (scenes/items/owned_goods.tscn;
## docs/DESIGN.md, "Items").
##
## It shows the item's model and offers "Take", with the item's name and whose
## it is. Using it puts [member count] of the item in the player's pack, still
## the owner's (Item.owner), and the place is empty from then on: that is a
## theft, which the Village's [Witnesses] record ([signal
## Interactable.interacted] tells them). When the pack is full it says so and
## stays.
##
## Put it where it lies, on a rack or shelf: it has no collider of its own. The
## Village saves which goods are taken.

## Every OwnedGoods in the tree is in this group.
const GOODS_GROUP := &"owned_goods"
## What the toast says to do when the pack is full.
const PACK_FULL_BODY := "Make room, then take it."

## The item's id (data/items/items.json or materials.json).
@export var item_id := ""
## The id of the NPC it belongs to.
@export var owner_id := ""
## How many are taken at once.
@export_range(1, 99) var count := 1
## The model's largest side, in metres.
@export var model_size := 0.4

## Whether somebody took it.
var taken := false:
	set(value):
		taken = value
		_refresh()
## The world data the item comes from; the WorldData autoload when null at
## ready.
var world: Node
## The item, its owner's, or null when the item or the owner is unknown.
var item: Item


func _enter_tree() -> void:
	super()
	add_to_group(GOODS_GROUP)


func _ready() -> void:
	if world == null:
		world = get_node_or_null("/root/WorldData")
	var plain: Item = Item.from_data(world, item_id) if world != null else null
	if plain == null or world.get_npc(owner_id).is_empty():
		push_error("OwnedGoods %s: unknown item \"%s\" or owner \"%s\"" % [name, item_id, owner_id])
	else:
		item = plain.owned_by(owner_id)
		var model := ItemVisuals.make_model(item, world, model_size)
		if model != null:
			add_child(model)
	_refresh()


func _refresh() -> void:
	enabled = item != null and not taken
	visible = enabled


## "Iron sword (Brannoc Ironvein's)".
func get_prompt_name() -> String:
	if item == null:
		return prompt_name
	return "%s (%s's)" % [item.display_name, NpcPromptBuilder.npc_display_name(world.get_npc(owner_id))]


## Puts the item in [param player]'s pack (whose added signal tells the
## player), or tells the player their pack is full.
func interact(player: Node) -> void:
	if not enabled:
		return
	var inventory: Variant = player.get(&"inventory")
	if not inventory is Inventory:
		return
	if not inventory.add(item, count):
		if player.has_method(&"show_message"):
			player.show_message(MaterialPickup.PACK_FULL_EYEBROW, item.display_name, PACK_FULL_BODY,
					BvToasts.KIND_WARNING)
		return
	taken = true
	super(player)


## Every OwnedGoods under [param root] (in the tree), in tree order.
static func all(root: Node) -> Array[OwnedGoods]:
	var result: Array[OwnedGoods] = []
	for node in root.get_tree().get_nodes_in_group(GOODS_GROUP):
		if node is OwnedGoods and root.is_ancestor_of(node):
			result.append(node)
	return result
