class_name Inventory
extends RefCounted
## What the player or an NPC carries (docs/DESIGN.md, "Items"): a list of
## stacks, each an Item and a count.
##
## Items with the same id and owner (Item.owner: stolen goods stay apart) stack,
## up to [constant STACK_LIMIT] to a slot; a bigger count takes more slots.
## [member max_slots] caps the slots (the player's pack); 0 means no cap (an
## NPC's stores). Adding and removing are all or nothing: [method add] adds
## every one or none, so a full pack never takes half a gift.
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
## For [method get_item], [method remove] and [method take]: whoever the item
## belongs to, the holder's own before somebody else's.
const ANY_OWNER := "*"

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


## The Item [param item_id] as held here, belonging to [param owner], or null
## when there is none.
func get_item(item_id: String, owner := ANY_OWNER) -> Item:
	var found: Item = null
	for stack in _stacks:
		if _is(stack.item, item_id, owner) and (found == null or (found.owner != "" and stack.item.owner == "")):
			found = stack.item
	return found


## How many more of [param item] fit; -1 for no limit.
func room_for(item: Item) -> int:
	if max_slots <= 0:
		return -1
	var room := (max_slots - _stacks.size()) * STACK_LIMIT
	for stack in _stacks:
		if item.stacks_with(stack.item):
			room += STACK_LIMIT - stack.count
	return room


## Whether [param count] of [param item] fit.
func can_add(item: Item, count := 1) -> bool:
	var room := room_for(item)
	return room < 0 or room >= count


## Whether all of [param entries] (as [method take] returns them) fit together.
func can_add_all(entries: Array[Dictionary]) -> bool:
	var trial := Inventory.new(max_slots)
	for stack in _stacks:
		trial._stacks.append(stack.duplicate())
	return entries.all(func(entry: Dictionary) -> bool: return trial.add(entry.item, entry.count))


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
		if item.stacks_with(stack.item) and stack.count < STACK_LIMIT:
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


## Takes [param count] of [param item_id] out, as [method take] does. Takes
## nothing and returns false when there are not that many.
func remove(item_id: String, count := 1, owner := ANY_OWNER) -> bool:
	return not take(item_id, count, owner).is_empty()


## Takes [param count] of [param item_id] belonging to [param owner] out, the
## holder's own before somebody else's, from the newest stacks first. Returns
## what was taken, [code][{"item": Item, "count": int}][/code], one entry for
## each owner; [] (and nothing is taken) when there are not that many.
func take(item_id: String, count := 1, owner := ANY_OWNER) -> Array[Dictionary]:
	var taken := peek(item_id, count, owner)
	for entry in taken:
		var left: int = entry.count
		for i in range(_stacks.size() - 1, -1, -1):
			var stack: Dictionary = _stacks[i]
			if left == 0 or not entry.item.stacks_with(stack.item):
				continue
			var moved := mini(left, stack.count)
			stack.count -= moved
			left -= moved
			if stack.count == 0:
				_stacks.remove_at(i)
	if not taken.is_empty():
		changed.emit()
	return taken


## What [method take] would take, without taking it.
func peek(item_id: String, count := 1, owner := ANY_OWNER) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var left := count
	for own: bool in [true, false]:
		for i in range(_stacks.size() - 1, -1, -1):
			var stack: Dictionary = _stacks[i]
			if left <= 0 or (stack.item.owner == "") != own or not _is(stack.item, item_id, owner):
				continue
			var moved := mini(left, stack.count)
			left -= moved
			var same := found.filter(func(entry: Dictionary) -> bool: return entry.item.stacks_with(stack.item))
			if same.is_empty():
				found.append({"item": stack.item, "count": moved})
			else:
				same[0].count += moved
	if count < 1 or left > 0:
		found.clear()
	return found


static func _is(item: Item, item_id: String, owner: String) -> bool:
	return item.id == item_id and (owner == ANY_OWNER or item.owner == owner)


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
