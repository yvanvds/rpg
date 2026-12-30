class_name Equipment
extends RefCounted
## What the player wears (docs/design/items.md): one item in each gear
## slot, chest, head, weapon and off_hand (the left hand, for a lantern), and the underwear's two (GearPiece.SLOTS). An
## NPC wears what its sheet gives ([method from_entries]).
##
## Only an item of a worn base type (one with a "slot" and a "gear" piece in
## data/items/base_types.json) goes in, in its base type's slot. Equipping
## takes the item out of the pack and unequipping puts it back, all or
## nothing: equipping into a filled slot swaps the two (refused when the
## pack has no room for the one taken off), and unequipping into a full
## pack is refused. Each refusal comes back as the reason, to show the
## player.
##
## [codeblock]
## var equipment := Equipment.new(WorldData)
## equipment.equip(player.inventory, "leather_jerkin")
## equipment.unequip(player.inventory, "chest")
## [/codeblock]
##
## Everyone starts with plain underwear on ([constant UNDERWEAR],
## [method wear_underwear]; docs/design/gear.md, "Underwear"), the top only on a body with a bust
## (CharacterBust) or by choice (#373). The player may take
## it off; whoever [member keeps_underwear] may only change it for another.
##
## [method to_dict] and [method load_dict] save and load it (SaveSystem,
## the "equipment" section of world.json).

## Emitted when what is worn changes (equip, unequip, load, clear).
signal changed

const SLOTS := GearPiece.SLOTS
const UNDER_SLOTS := GearPiece.UNDER_SLOTS
## The underwear everyone starts with: slot -> item id (data/items/items.json).
const UNDERWEAR := {"under_top": "linen_chest_band", "under_bottom": "linen_drawers"}
## The slot that a body without a bust leaves empty.
const TOP_SLOT := "under_top"
## How a refusal for a full pack begins.
const PACK_FULL_PREFIX := "Your pack is full"
## The slots' names, as the player reads them.
const SLOT_NAMES := {"chest": "Chest", "head": "Head", "weapon": "Weapon", "off_hand": "Left hand",
	"under_top": "Underwear, top", "under_bottom": "Underwear, bottom"}
## How an item of each slot is worn, for its item card.
const WORN_TEXT := {"chest": "Worn on the body", "head": "Worn on the head", "weapon": "Held in the hand",
	"off_hand": "Held in the left hand",
	"under_top": "Underwear, on the chest", "under_bottom": "Underwear, on the hips"}

## The world data base types come from (the WorldData autoload or a loaded
## scripts/world/world_data.gd).
var world: Object
## Whether its wearer always has underwear on: every NPC, and any character that is not an adult.
var keeps_underwear := false

## slot -> Item.
var _worn := {}


func _init(world_data: Object = null) -> void:
	world = world_data


## Equipment wearing [param slots] ([code]{slot: item id}[/code], as an NPC
## sheet's "body.equipment"), with the items from [param world]. The items
## come from no pack: an NPC's worn gear is not in its inventory. The
## underwear the sheet leaves out is the plain set, without its top if [param top] is false
## (NpcBody.wears_top). A sheet may also say that there is no top: null. A slot
## that is not a gear slot, an unknown item, or an item that is not worn in
## that slot is left out, with an error (WorldData reports them in the data).
static func from_entries(world: Object, slots: Dictionary, top := true) -> Equipment:
	var equipment := Equipment.new(world)
	for slot: Variant in slots:
		if slot == TOP_SLOT and is_none(slots[slot]):
			continue
		var item := Item.from_data(world, str(slots[slot]))
		if item == null:
			push_error("Equipment: unknown item %s" % JSON.stringify(slots[slot]))
		elif not slot in SLOTS or equipment.slot_for(item) != slot:
			push_error("Equipment: %s is not worn in the %s slot" % [item.id, JSON.stringify(slot)])
		else:
			equipment._worn[slot] = item
	equipment.keeps_underwear = true
	equipment.wear_underwear(top)
	return equipment


## Whether [param entry], of a sheet's "body.equipment", says that the slot is empty.
static func is_none(entry: Variant) -> bool:
	return entry == null or (entry is String and entry == "")


## Puts underwear in the slots for it that are empty (from no pack); the top only if [param top]. It is the
## plain set, or [param chosen]: slot -> Item (UnderwearSets.items).
func wear_underwear(top := true, chosen := {}) -> void:
	var put_on := false
	for slot: String in UNDERWEAR:
		if (slot == TOP_SLOT and not top) or _worn.has(slot):
			continue
		if chosen.has(slot):
			_worn[slot] = chosen[slot]
			put_on = true
		elif world != null and world.has_item(UNDERWEAR[slot]):
			_worn[slot] = Item.from_data(world, UNDERWEAR[slot])
			put_on = true
	if put_on:
		changed.emit()


## The item worn in [param slot], or null.
func get_item(slot: String) -> Item:
	return _worn.get(slot)


## slot -> Item, for every filled slot. Read only.
func worn() -> Dictionary:
	return _worn


func is_empty() -> bool:
	return _worn.is_empty()


## The slot [param item] is worn in, or "" when it is not gear.
func slot_for(item: Item) -> String:
	var slot := ItemVisuals.slot_of(item, world) if world != null else ""
	return slot if slot in SLOTS else ""


## Why [param item_id] in [param inventory], belonging to [param owner]
## (Item.owner), cannot be equipped, or "".
func equip_problem(inventory: Inventory, item_id: String, owner := Inventory.ANY_OWNER) -> String:
	var item := inventory.get_item(item_id, owner)
	if item == null:
		return "It is not in your pack."
	var slot := slot_for(item)
	if slot == "":
		return "%s cannot be worn." % item.display_name
	var old := get_item(slot)
	if old != null and not _fits_after_taking(inventory, item, old):
		return PACK_FULL_PREFIX + ": make room to take off the %s." % old.display_name
	return ""


## Wears one [param item_id] of [param owner]'s from [param inventory]: it leaves the pack and
## goes in its slot; what the slot held goes back in the pack (quietly: it
## was not acquired). Returns "" when it did, else the reason, and changes
## nothing.
func equip(inventory: Inventory, item_id: String, owner := Inventory.ANY_OWNER) -> String:
	var problem := equip_problem(inventory, item_id, owner)
	if problem != "":
		return problem
	var item := inventory.get_item(item_id, owner)
	var slot := slot_for(item)
	var old := get_item(slot)
	inventory.remove(item_id, 1, item.owner)
	if old != null and not inventory.add(old, 1, false):
		inventory.add(item, 1, false)
		return PACK_FULL_PREFIX + ": make room to take off the %s." % old.display_name
	_worn[slot] = item
	changed.emit()
	return ""


## Puts [param item] in its slot, from no pack, when that is empty. Returns whether it did.
func take(item: Item) -> bool:
	var slot := slot_for(item)
	if slot == "" or _worn.has(slot):
		return false
	_worn[slot] = item
	changed.emit()
	return true


## Why the item in [param slot] cannot be taken off into [param inventory],
## or "".
func unequip_problem(inventory: Inventory, slot: String) -> String:
	var item := get_item(slot)
	if item == null:
		return "Nothing is worn there."
	if keeps_underwear and slot in UNDER_SLOTS:
		return "The %s stays on." % item.display_name
	if not inventory.can_add(item):
		return PACK_FULL_PREFIX + ": make room to take off the %s." % item.display_name
	return ""


## Takes the item in [param slot] off, into [param inventory] (quietly).
## Returns "" when it did, else the reason (a full pack), and changes
## nothing.
func unequip(inventory: Inventory, slot: String) -> String:
	var problem := unequip_problem(inventory, slot)
	if problem != "":
		return problem
	var item: Item = _worn[slot]
	if not inventory.add(item, 1, false):
		return PACK_FULL_PREFIX + ": make room to take off the %s." % item.display_name
	_worn.erase(slot)
	changed.emit()
	return ""


## Empties every slot (the items are gone, not put in a pack).
func clear() -> void:
	_worn.clear()
	changed.emit()


## The equipment for a save: [code]{"slots": {slot: Item.to_dict()}}[/code].
## Underwear that was taken off is null: a save from before there was any has
## no such slot.
func to_dict() -> Dictionary:
	var slots := {}
	for slot in SLOTS:
		if _worn.has(slot):
			slots[slot] = (_worn[slot] as Item).to_dict()
		elif slot in UNDER_SLOTS:
			slots[slot] = null
	return {"slots": slots}


## Replaces what is worn with what [method to_dict] saved. A slot that is
## not a gear slot, or an item that cannot be read, is skipped with an
## error; nothing else is checked, so a load never loses an item. A save that
## says nothing about the underwear has the plain set on.
func load_dict(data: Dictionary) -> void:
	_worn.clear()
	var taken_off: Array[String] = []
	var slots: Variant = data.get("slots", {})
	if slots is Dictionary:
		for slot: Variant in slots:
			if not slot in SLOTS:
				push_error("Equipment: unknown slot %s in the save" % JSON.stringify(slot))
				continue
			if slots[slot] == null and slot in UNDER_SLOTS:
				taken_off.append(slot)
				continue
			var item := Item.from_dict(slots[slot])
			if item != null:
				_worn[slot] = item
	for slot: String in UNDERWEAR:
		if not _worn.has(slot) and (keeps_underwear or not slot in taken_off) and world != null \
				and world.has_item(UNDERWEAR[slot]):
			_worn[slot] = Item.from_data(world, UNDERWEAR[slot])
	changed.emit()


## Whether [param old] fits in [param inventory] once the last
## [param item] has left it.
func _fits_after_taking(inventory: Inventory, item: Item, old: Item) -> bool:
	if inventory.can_add(old):
		return true
	var trial := Inventory.new(inventory.max_slots)
	trial.load_dict(inventory.to_dict())
	trial.remove(item.id, 1, item.owner)
	return trial.can_add(old)
