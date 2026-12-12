class_name Inventory
extends RefCounted
## What the player or an NPC carries (docs/DESIGN.md, "Items"): a list of
## stacks, each an Item and a count.
##
## Items with the same id stack, up to [constant STACK_LIMIT] to a slot; a
## bigger count takes more slots. [member max_slots] caps the slots (the
## player's pack); 0 means no cap (an NPC's stores). Adding and removing are
## all or nothing: [method add] adds every one or none, so a full pack never
## takes half a gift.
##
## [method to_dict] and [method load_dict] save and load it (SaveSystem).

## Emitted whenever what is in the inventory changes.
signal changed
## Emitted after [method add] put [param count] of [param item] in, unless
## it was told to keep quiet (a craft putting materials back). Loading a
## save does not emit it. The player's HUD shows an "Item acquired" toast.
signal added(item: Item, count: int)

## The most of one item a slot holds.
const STACK_LIMIT := 99

## The most slots; 0 for no cap.
var max_slots := 0

## [code][{"item": Item, "count": int}][/code], in the order they were added.
var _stacks: Array[Dictionary] = []


func _init(slots := 0) -> void:
	max_slots = slots


## An inventory holding [param entries] ([code][{"item_id", "count"}][/code],
## as an NPC sheet's "inventory"), with the items from [param world]. Unknown
## items are left out, with an error.
static func from_entries(world: Object, entries: Array, slots := 0) -> Inventory:
	var inventory := Inventory.new(slots)
	for entry in entries:
		if not entry is Dictionary:
			continue
		var item := Item.from_data(world, str(entry.get("item_id", "")))
		if item == null:
			push_error("Inventory: unknown item \"%s\"" % entry.get("item_id", ""))
			continue
		inventory.add(item, int(entry.get("count", 1)))
	return inventory


## The stacks, oldest first: [code][{"item": Item, "count": int}][/code].
## Read only.
func stacks() -> Array[Dictionary]:
	return _stacks


func is_empty() -> bool:
	return _stacks.is_empty()


## How many slots are in use.
func used_slots() -> int:
	return _stacks.size()


## How many of [param item_id] there are.
func count_of(item_id: String) -> int:
	var total := 0
	for stack in _stacks:
		if stack.item.id == item_id:
			total += stack.count
	return total


## Whether there are at least [param count] of [param item_id].
func has(item_id: String, count := 1) -> bool:
	return count_of(item_id) >= count


## The Item [param item_id] as held here, or null when there is none.
func get_item(item_id: String) -> Item:
	for stack in _stacks:
		if stack.item.id == item_id:
			return stack.item
	return null


## How many more of [param item] fit; -1 for no limit.
func room_for(item: Item) -> int:
	if max_slots <= 0:
		return -1
	var room := (max_slots - _stacks.size()) * STACK_LIMIT
	for stack in _stacks:
		if stack.item.id == item.id:
			room += STACK_LIMIT - stack.count
	return room


## Whether [param count] of [param item] fit.
func can_add(item: Item, count := 1) -> bool:
	var room := room_for(item)
	return room < 0 or room >= count


## Adds [param count] of [param item]: to its stacks first, then to new
## slots. Adds nothing and returns false when they do not all fit. With
## [param announce] false, [signal added] is not emitted.
func add(item: Item, count := 1, announce := true) -> bool:
	if item == null or count < 1 or not can_add(item, count):
		return false
	var left := count
	for stack in _stacks:
		if left == 0:
			break
		if stack.item.id == item.id and stack.count < STACK_LIMIT:
			var moved := mini(left, STACK_LIMIT - stack.count)
			stack.count += moved
			left -= moved
	while left > 0:
		var moved := mini(left, STACK_LIMIT)
		_stacks.append({"item": item, "count": moved})
		left -= moved
	changed.emit()
	if announce:
		added.emit(item, count)
	return true


## Takes [param count] of [param item_id] out, from its newest stacks first.
## Takes nothing and returns false when there are not that many.
func remove(item_id: String, count := 1) -> bool:
	if count < 1 or not has(item_id, count):
		return false
	var left := count
	for i in range(_stacks.size() - 1, -1, -1):
		if left == 0:
			break
		var stack: Dictionary = _stacks[i]
		if stack.item.id != item_id:
			continue
		var taken := mini(left, stack.count)
		stack.count -= taken
		left -= taken
		if stack.count == 0:
			_stacks.remove_at(i)
	changed.emit()
	return true


## Empties the inventory.
func clear() -> void:
	_stacks.clear()
	changed.emit()


## The inventory for a save: [code]{"stacks": [{"item": Item.to_dict(), "count": n}]}[/code].
func to_dict() -> Dictionary:
	var saved := []
	for stack in _stacks:
		saved.append({"item": stack.item.to_dict(), "count": stack.count})
	return {"stacks": saved}


## Replaces what is here with what [method to_dict] saved. Stacks that
## cannot be read are skipped, with an error; the slot cap is not applied,
## so a load never loses anything.
func load_dict(data: Dictionary) -> void:
	_stacks.clear()
	var saved: Variant = data.get("stacks", [])
	if saved is Array:
		for entry in saved:
			if not entry is Dictionary:
				continue
			var item := Item.from_dict(entry.get("item"))
			var count := int(entry.get("count", 0)) if entry.get("count") is float or entry.get("count") is int else 0
			if item != null and count > 0:
				_stacks.append({"item": item, "count": count})
	changed.emit()
