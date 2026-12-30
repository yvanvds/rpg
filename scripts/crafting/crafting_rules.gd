class_name CraftingRules
extends RefCounted
## The engine's half of AI-judged crafting: the power budget, and the checks
## that turn the AI's proposal into an item the game allows
## ("AI proposes, engine disposes"; docs/design/crafting.md).
##
## Pure functions over the world data (the WorldData autoload, or any loaded
## scripts/world/world_data.gd).
##
## [b]Power budget.[/b] Each material unit is worth [constant TIER_POINTS]
## by its tier; the budget is their sum, capped by [constant TIER_CAPS] for
## the highest tier among them. An item's stats may add up to the budget,
## and its tier may be at most that highest tier. A proposal over the budget
## is clamped (its stats scaled down, its tier capped), not refused.

## Points one unit of a material of each tier adds to the budget.
const TIER_POINTS := {1: 4, 2: 10, 3: 25}
## The most a budget can be, by the highest tier among the materials.
const TIER_CAPS := {1: 20, 2: 50, 3: 120}
## The longest item name; longer ones are cut.
const NAME_MAX := 40
## The longest item description; longer ones are cut.
const DESCRIPTION_MAX := 240
## The longest flavour text; longer is cut.
const FLAVOUR_MAX := 400
## Crafted items' ids start with this, so they never clash with the data
## files' materials and items.
const ID_PREFIX := "crafted_"
## The line shown when the AI's item cannot be made at all.
const UNUSABLE_LINE := "The bench whirs, clanks and falls silent. Nothing useful came of it."


## The power budget of [param counts] ([code]{material id: count}[/code]):
## see the class description. Unknown ids add nothing.
static func power_budget(counts: Dictionary, world: Object) -> int:
	var total := 0
	var top := highest_tier(counts, world)
	for id in counts:
		var material: Dictionary = world.get_material(str(id))
		if material.is_empty():
			continue
		total += int(TIER_POINTS.get(int(material.tier), 0)) * int(counts[id])
	return mini(total, int(TIER_CAPS.get(top, 0)))


## The highest tier among the materials in [param counts]; 0 when none is
## known.
static func highest_tier(counts: Dictionary, world: Object) -> int:
	var top := 0
	for id in counts:
		var material: Dictionary = world.get_material(str(id))
		if not material.is_empty() and int(counts[id]) > 0:
			top = maxi(top, int(material.tier))
	return top


## The recipe key of [param counts]: the sorted multiset of material ids,
## e.g. "brass_cog,glowmoss,glowmoss". Ids with a count below 1 are left out.
static func recipe_key(counts: Dictionary) -> String:
	var ids := PackedStringArray()
	for id in counts:
		for i in int(counts[id]):
			ids.append(str(id))
	ids.sort()
	return ",".join(ids)


## The counts of [param counts] without zeros, with whole-number values.
static func clean_counts(counts: Dictionary) -> Dictionary:
	var result := {}
	for id in counts:
		var n := int(counts[id])
		if n > 0:
			result[str(id)] = n
	return result


## Turns the AI's [param reply] for a craft from [param chosen]
## ([code]{material id: count}[/code]) into a CraftOutcome, without
## touching any inventory:
## - [code]success: false[/code]: a failure with the AI's flavour text.
## - An unknown [code]base_type[/code], or no item: a failure (the attempt
##   is refused; nothing is consumed).
## - [code]consumed[/code] must be a subset of [param chosen]; otherwise
##   everything chosen is consumed.
## - Stat keys the base type does not allow, and values that are not
##   positive numbers, are dropped. Stats over the budget of what is
##   consumed are scaled down to it; the tier is capped at the highest tier
##   consumed (default: that tier). Values are whole numbers.
## - The name and description are cut to [constant NAME_MAX] and
##   [constant DESCRIPTION_MAX]; a blank name becomes the base type's name;
##   a tint that is not "#rrggbb" becomes the base type's.
## - For a worn base type (gear), the proposal's "tints" (primary, secondary,
##   trim): a channel that is missing or not "#rrggbb" takes a consumed
##   material's tint instead ([method gear_tints]). Never a raw value.
## The outcome's item id is [method item_id_for] the name; the recipe book
## may change it to keep ids unique.
static func resolve_reply(reply: Dictionary, chosen: Dictionary, world: Object) -> CraftOutcome:
	var outcome := CraftOutcome.new()
	outcome.reply = reply
	outcome.flavour_text = _cut(str(reply.get("flavour_text", "")).strip_edges(), FLAVOUR_MAX)
	if not reply.get("success") is bool or not reply.success:
		if outcome.flavour_text == "":
			outcome.flavour_text = UNUSABLE_LINE
		return outcome

	var proposal: Variant = reply.get("item")
	if not proposal is Dictionary:
		return _refuse(outcome, "the reply says success but has no item")
	var base_type: Dictionary = world.get_base_type(str(proposal.get("base_type", "")))
	if not can_be_crafted(base_type):
		return _refuse(outcome, "unknown base type \"%s\"" % str(proposal.get("base_type", "")))

	outcome.consumed = _consumed(proposal.get("consumed"), chosen, outcome.notes)
	outcome.budget = power_budget(outcome.consumed, world)
	_build_item(proposal, base_type, highest_tier(outcome.consumed, world), outcome,
			material_tints(outcome.consumed, world))
	return outcome


## Whether an item of [param base_type] can come out of a craft, or be somebody's work for a reward: not of one that says
## "crafted": false (the lantern), nor of one that isn't there ({}).
static func can_be_crafted(base_type: Dictionary) -> bool:
	return not base_type.is_empty() and base_type.get("crafted", true)


## An item of the base type [param proposal] names, held to a fixed
## [param budget] and at most tier [param max_tier], as a CraftOutcome: what
## a quest reward "crafted" by an NPC is (docs/design/quests.md). The
## proposal is cleaned as a craft's item is (see [method resolve_reply]):
## stats the base type does not allow are dropped and the rest clamped to
## the budget; the name, description and tint are cut or replaced. An
## unknown base type is refused ([code]success: false[/code], the reason in
## [code]notes[/code]). Nothing is consumed.
static func item_within_budget(proposal: Variant, budget: int, max_tier: int, world: Object) -> CraftOutcome:
	var outcome := CraftOutcome.new()
	if not proposal is Dictionary:
		return _refuse(outcome, "the item is not an object")
	var base_type: Dictionary = world.get_base_type(str(proposal.get("base_type", "")))
	if not can_be_crafted(base_type):
		return _refuse(outcome, "unknown base type \"%s\"" % str(proposal.get("base_type", "")))
	outcome.budget = budget
	_build_item(proposal, base_type, max_tier, outcome)
	return outcome


## Whole-number stats within [param budget]: a total over it is scaled down
## (each value rounded down), and values that come to 0 are dropped. Returns
## [code][stats, clamped][/code].
static func clamp_stats(stats: Dictionary, budget: int) -> Array:
	var rounded := {}
	var total := 0
	for key in stats:
		var value := roundi(float(stats[key]))
		if value > 0:
			rounded[key] = value
			total += value
	if total <= budget:
		return [_as_floats(rounded), false]
	var scaled := {}
	for key in rounded:
		var value := floori(float(rounded[key]) * budget / total)
		if value > 0:
			scaled[key] = value
	return [_as_floats(scaled), true]


## The id of a crafted item named [param item_name]:
## [constant ID_PREFIX] and the name in snake case ("crafted_glow_goggles").
static func item_id_for(item_name: String) -> String:
	var slug := ""
	for c in item_name.to_lower():
		slug += c if (c >= "a" and c <= "z") or (c >= "0" and c <= "9") else "_"
	while slug.contains("__"):
		slug = slug.replace("__", "_")
	slug = slug.trim_prefix("_").trim_suffix("_")
	return ID_PREFIX + (slug if slug != "" else "item")


## The tints of the materials in [param counts], in its order (unknown ids
## left out).
static func material_tints(counts: Dictionary, world: Object) -> Array[Color]:
	var result: Array[Color] = []
	for id in counts:
		var material: Dictionary = world.get_material(str(id))
		if not material.is_empty():
			result.append(Color.html(str(material.tint)))
	return result


## The gear colours for [param item] (of a worn base type) from the AI's
## [param proposed] "tints" ({"primary", "secondary", "trim"}, each
## "#rrggbb"): a channel that is missing or not a colour takes the tint of
## a material in [param materials] instead: the primary the item's own
## [code]tint[/code] if the proposal gave a good one, else the first
## material's; the secondary the second material's (or the first's); the
## trim the third's (or the last's). With no materials, a missing secondary
## or trim is left to the gear piece. Sets [code]item.tint[/code] (the
## primary) and [code]item.tints[/code]; what it replaced goes in
## [param notes].
static func gear_tints(item: Item, proposed: Variant, tint_was_valid: bool, materials: Array[Color],
		notes: PackedStringArray) -> void:
	var channels: Dictionary = proposed if proposed is Dictionary else {}
	if proposed != null and not proposed is Dictionary:
		notes.append("tints %s is not an object: used the materials' tints" % JSON.stringify(proposed))
	item.tints = {}
	for i in Item.CHANNELS.size():
		var channel: String = Item.CHANNELS[i]
		var value: Variant = channels.get(channel)
		if value is String and _is_hex_colour(value):
			if channel == "primary":
				item.tint = Color.html(value)
			else:
				item.tints[channel] = Color.html(value)
			continue
		if value != null:
			notes.append("tint %s %s is not #rrggbb: replaced" % [channel, JSON.stringify(value)])
		if channel == "primary":
			if not tint_was_valid and not materials.is_empty():
				item.tint = materials[0]
				notes.append("no primary tint: used the first material's")
		elif not materials.is_empty():
			item.tints[channel] = materials[mini(i, materials.size() - 1)]


## Makes [param outcome]'s item from [param proposal], of [param base_type],
## within [code]outcome.budget[/code] and at most tier [param top_tier], and
## marks the outcome a success. [param materials] are the consumed
## materials' tints, for a gear item's channels the proposal leaves out.
static func _build_item(proposal: Dictionary, base_type: Dictionary, top_tier: int, outcome: CraftOutcome,
		materials: Array[Color] = []) -> void:
	var item := Item.new()
	item.kind = Item.KIND_ITEM
	item.base_type = str(base_type.id)
	item.display_name = _cut(str(proposal.get("name", "")).strip_edges(), NAME_MAX)
	if item.display_name == "":
		item.display_name = str(base_type.name)
		outcome.notes.append("blank name: named it \"%s\"" % item.display_name)
	item.description = _cut(str(proposal.get("description", "")).strip_edges(), DESCRIPTION_MAX)
	var tint := str(proposal.get("tint", ""))
	var worn := base_type.has("slot")
	if _is_hex_colour(tint):
		item.tint = Color.html(tint)
	else:
		item.tint = Color.html(str(base_type.tint))
		if not worn:
			outcome.notes.append("tint \"%s\" is not #rrggbb: used the base type's" % tint)
	if worn:
		gear_tints(item, proposal.get("tints"), _is_hex_colour(tint), materials, outcome.notes)
	elif proposal.has("tints"):
		outcome.notes.append("tints dropped: a %s is not worn" % base_type.id)

	item.tier = maxi(top_tier, 1)
	var proposed_tier: Variant = proposal.get("tier")
	if proposed_tier is float or proposed_tier is int:
		var wanted := int(proposed_tier)
		if wanted > top_tier:
			outcome.clamped = true
			outcome.notes.append("tier %d capped at %d" % [wanted, item.tier])
		else:
			item.tier = maxi(wanted, 1)

	item.stats = _stats(proposal.get("stats"), base_type.stats, outcome)
	item.id = item_id_for(item.display_name)
	outcome.item = item
	outcome.success = true


static func _refuse(outcome: CraftOutcome, reason: String) -> CraftOutcome:
	outcome.success = false
	outcome.notes.append(reason)
	outcome.flavour_text = UNUSABLE_LINE
	return outcome


## The consumed materials the AI proposed, if they are a subset of
## [param chosen]; otherwise all of [param chosen].
static func _consumed(proposed: Variant, chosen: Dictionary, notes: PackedStringArray) -> Dictionary:
	var everything := clean_counts(chosen)
	if not proposed is Array or proposed.is_empty():
		notes.append("no consumed list: consumed everything chosen")
		return everything
	var result := {}
	for entry in proposed:
		if not entry is Dictionary:
			notes.append("consumed entry %s is not an object: consumed everything chosen" % JSON.stringify(entry))
			return everything
		var id := str(entry.get("material_id", ""))
		var count: Variant = entry.get("count", 1)
		if not (count is float or count is int) or float(count) != floorf(float(count)) or count < 1:
			notes.append("consumed %s has a bad count: consumed everything chosen" % JSON.stringify(entry))
			return everything
		result[id] = int(result.get(id, 0)) + int(count)
	for id in result:
		if result[id] > int(everything.get(id, 0)):
			notes.append("consumed %d × \"%s\" but only %d chosen: consumed everything chosen"
					% [result[id], id, int(everything.get(id, 0))])
			return everything
	return result


static func _stats(proposed: Variant, allowed: Array, outcome: CraftOutcome) -> Dictionary:
	var kept := {}
	if proposed is Dictionary:
		for key in proposed:
			var value: Variant = proposed[key]
			if not allowed.has(key):
				outcome.notes.append("stat \"%s\" is not allowed (allowed: %s): dropped" % [key, ", ".join(allowed)])
			elif not (value is float or value is int) or value <= 0:
				outcome.notes.append("stat \"%s\" = %s is not a positive number: dropped" % [key, JSON.stringify(value)])
		# In the base type's order, whatever order the reply had.
		for key in allowed:
			var value: Variant = proposed.get(key)
			if (value is float or value is int) and value > 0:
				kept[str(key)] = value
	var result := clamp_stats(kept, outcome.budget)
	if result[1]:
		outcome.clamped = true
		outcome.notes.append("stats %s over the budget %d: scaled to %s"
				% [JSON.stringify(kept), outcome.budget, JSON.stringify(result[0])])
	return result[0]


static func _as_floats(stats: Dictionary) -> Dictionary:
	var result := {}
	for key in stats:
		result[key] = float(stats[key])
	return result


static func _cut(text: String, limit: int) -> String:
	return text if text.length() <= limit else text.left(limit - 1).strip_edges() + "…"


static func _is_hex_colour(text: String) -> bool:
	return RegEx.create_from_string("^#[0-9a-fA-F]{6}$").search(text) != null
