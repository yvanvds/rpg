class_name Item
extends RefCounted
## One kind of thing the player or an NPC can carry (docs/DESIGN.md, "Items"):
## a material, or an item of a base type (a ready-made item from
## data/items/items.json, or one crafted at the bench).
##
## An Item holds everything it is, so it is saved whole ([method to_dict])
## and an item crafted at run time needs no entry in the data files. Items
## with the same [member id] are the same kind of thing, and stack in an
## Inventory when they have the same [member owner] too.
##
## [codeblock]
## var glowcap := Item.from_data(WorldData, "glowcap")
## var saved := glowcap.to_dict()
## var again := Item.from_dict(saved)
## [/codeblock]

const KIND_MATERIAL := "material"
const KIND_ITEM := "item"
const KINDS: Array[String] = [KIND_MATERIAL, KIND_ITEM]
## A gear item's tint channels (GearPiece.CHANNELS): the primary is
## [member tint]; the others are [member tints].
const CHANNELS: Array[String] = ["primary", "secondary", "trim"]

## What it is, e.g. "glowcap" or "healing_salve"; the stacking key.
var id := ""
## [constant KIND_MATERIAL] or [constant KIND_ITEM].
var kind := KIND_MATERIAL
## The name shown to the player.
var display_name := ""
## The base type's id (data/items/base_types.json); "" for a material.
var base_type := ""
## 1 to WorldData.MAX_TIER.
var tier := 1
## The colour its model and icon are tinted with; for gear, the primary
## channel.
var tint := Color.WHITE
## A gear item's other tint channels: "secondary" and "trim" -> Color. A
## channel left out takes the gear piece's own colour. Empty for an item
## with a single tint. [method gear_tints] gives all of them.
var tints := {}
## Stat key -> number (a float, as JSON gives it); only an item's base
## type's stats (none for materials).
var stats := {}
## A material's property tags (data/items/materials.json); [] for an item.
var properties: Array[String] = []
var description := ""
## The id of the NPC it belongs to, while somebody else has it: a stolen item
## stays its owner's. "" when it belongs to whoever holds it.
var owner := ""


## The material or ready-made item [param item_id] of [param world] (the
## WorldData autoload or a loaded scripts/world/world_data.gd), or null when
## there is none.
static func from_data(world: Object, item_id: String) -> Item:
	var item := Item.new()
	item.id = item_id
	var material: Dictionary = world.get_material(item_id)
	var data: Dictionary = material if not material.is_empty() else world.get_item(item_id)
	if data.is_empty():
		return null
	item.kind = KIND_MATERIAL if not material.is_empty() else KIND_ITEM
	item.display_name = str(data.name)
	item.base_type = str(data.get("base_type", ""))
	item.tier = int(data.tier)
	item.read_tints(data)
	for key in data.get("stats", {}):
		item.stats[str(key)] = float(data.stats[key])
	for property in data.get("properties", []):
		item.properties.append(str(property))
	item.description = str(data.description)
	return item


## The same item, belonging to [param npc_id] ("": to whoever holds it).
func owned_by(npc_id: String) -> Item:
	if owner == npc_id:
		return self
	var copy := Item.from_dict(to_dict())
	copy.owner = npc_id
	return copy


## The item once [param npc_id] holds it: back with its owner, it is no longer
## somebody else's.
func handed_to(npc_id: String) -> Item:
	return owned_by("") if owner == npc_id else self


## Whether [param other] is the same kind of thing and the same NPC's.
func stacks_with(other: Item) -> bool:
	return id == other.id and owner == other.owner


## The item as plain JSON data, for a save. [method from_dict] reads it back.
func to_dict() -> Dictionary:
	var data := {
		"id": id,
		"kind": kind,
		"name": display_name,
		"tier": tier,
		"tint": "#" + tint.to_html(false),
		"description": description,
	}
	if kind == KIND_MATERIAL:
		data.properties = properties.duplicate()
	else:
		data.base_type = base_type
		data.stats = stats.duplicate()
	if not tints.is_empty():
		var channels := {}
		var colours := gear_tints()
		for channel: String in colours:
			channels[channel] = "#" + (colours[channel] as Color).to_html(false)
		data.tints = channels
	if owner != "":
		data.owner = owner
	return data


## The item [method to_dict] saved, or null (with an error) when
## [param data] is not one.
static func from_dict(data: Variant) -> Item:
	var problem := dict_problem(data)
	if problem != "":
		push_error("Item: cannot read %s: %s" % [JSON.stringify(data), problem])
		return null
	var item := Item.new()
	item.id = data.id
	item.kind = data.kind
	item.display_name = data.name
	item.tier = int(data.tier)
	item.read_tints(data)
	item.description = str(data.get("description", ""))
	item.base_type = str(data.get("base_type", ""))
	item.owner = str(data.get("owner", ""))
	var saved_stats: Variant = data.get("stats", {})
	if saved_stats is Dictionary:
		for key in saved_stats:
			if saved_stats[key] is int or saved_stats[key] is float:
				item.stats[str(key)] = float(saved_stats[key])
	var saved_properties: Variant = data.get("properties", [])
	if saved_properties is Array:
		for property in saved_properties:
			item.properties.append(str(property))
	return item


## Why [param data] is not an item [method to_dict] made, or "".
static func dict_problem(data: Variant) -> String:
	if not data is Dictionary:
		return "not an object"
	for key in ["id", "name"]:
		if not data.get(key) is String or data[key].strip_edges() == "":
			return "no \"%s\"" % key
	if not data.get("kind") in KINDS:
		return "\"kind\" must be one of %s" % ", ".join(KINDS)
	if not (data.get("tier") is int or data.get("tier") is float):
		return "no \"tier\""
	if not data.get("tint") is String or not Color.html_is_valid(data.tint):
		if tints_problem(data.get("tints")) != "" or not data.tints.has("primary"):
			return "no \"tint\""
	if data.kind == KIND_ITEM and (not data.get("base_type") is String or data.base_type == ""):
		return "an item needs a \"base_type\""
	return ""


## The colours of a gear item, by channel: "primary" ([member tint]) and
## the [member tints] it has.
func gear_tints() -> Dictionary:
	var result := {"primary": tint}
	for channel in CHANNELS:
		if tints.has(channel) and channel != "primary":
			result[channel] = tints[channel]
	return result


## Sets the tints from [param data] (a data file's item or a saved item):
## its "tints" object ({"primary", "secondary", "trim"}, each "#rrggbb")
## where it has one, else its single "tint", which becomes the primary.
## A channel that is not a colour is left out.
func read_tints(data: Dictionary) -> void:
	tints = {}
	var single: Variant = data.get("tint")
	if single is String and Color.html_is_valid(single):
		tint = Color.html(single)
	var channels: Variant = data.get("tints")
	if not channels is Dictionary:
		return
	for channel: Variant in channels:
		var colour: Variant = channels[channel]
		if not channel in CHANNELS or not colour is String or not Color.html_is_valid(colour):
			continue
		if channel == "primary":
			tint = Color.html(colour)
		else:
			tints[channel] = Color.html(colour)


## Why [param channels] is not a "tints" object (channel -> "#rrggbb"), or
## "".
static func tints_problem(channels: Variant) -> String:
	if not channels is Dictionary:
		return "must be an object of %s colours" % ", ".join(CHANNELS)
	for channel: Variant in channels:
		if not channel in CHANNELS:
			return "has unknown channel %s (expected %s)" % [JSON.stringify(channel), ", ".join(CHANNELS)]
		if not channels[channel] is String or not Color.html_is_valid(channels[channel]):
			return "\"%s\" must be a colour such as \"#a8603e\"" % channel
	return ""


## "Glowcap (tier 2)\nluminous, alchemical\nA pale mushroom…": the
## tooltip text.
func tooltip_text() -> String:
	var lines := PackedStringArray(["%s (tier %d)" % [display_name, tier]])
	var details := detail_text()
	if details != "":
		lines.append(details)
	if description != "":
		lines.append(description)
	return "\n".join(lines)


## A material's properties, or an item's stats ("healing 15"), as one line.
func detail_text() -> String:
	if kind == KIND_MATERIAL:
		return ", ".join(properties)
	var parts := PackedStringArray()
	for key in stats:
		var value: Variant = stats[key]
		parts.append("%s %s" % [key, str(int(value)) if float(value) == floorf(float(value)) else str(value)])
	return ", ".join(parts)
