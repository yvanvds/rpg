class_name BvGrid
extends GridContainer
## A grid of BvSlots, space-1 apart (design_system/components/Slot,
## .bv-grid): inventories, shops, loot. Empty slots stay in the grid so it
## keeps its shape.


func _init() -> void:
	theme_type_variation = UiTokens.TYPE_SLOT_GRID
	columns = 6


## A grid of [param cols] columns.
static func create(cols: int) -> BvGrid:
	var grid := BvGrid.new()
	grid.columns = cols
	return grid


## Adds [param amount] empty slots and returns them.
func add_slots(amount: int, is_large := false) -> Array[BvSlot]:
	var added: Array[BvSlot] = []
	for i in amount:
		var slot := BvSlot.create(null, 1, ItemRarity.COMMON, is_large)
		add_child(slot)
		added.append(slot)
	return added


## The slots, in order.
func get_slots() -> Array[BvSlot]:
	var result: Array[BvSlot] = []
	for child in get_children():
		if child is BvSlot and not child.is_queued_for_deletion():
			result.append(child)
	return result
