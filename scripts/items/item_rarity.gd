class_name ItemRarity
extends RefCounted
## How rare an item looks in the UI (docs/DESIGN.md, "Items"). Items have a
## tier (1 to WorldData.MAX_TIER), not a rarity; this is the one place that
## maps one to the other: tier 1 is common, 2 uncommon, 3 rare. Epic and
## legendary exist in the design system but no tier maps to them yet.
##
## The UI shows the rarity by colour (slot edges, item names) and always in
## words too (a tooltip's type line), never by colour alone.

const COMMON := &"common"
const UNCOMMON := &"uncommon"
const RARE := &"rare"
const EPIC := &"epic"
const LEGENDARY := &"legendary"
## Every rarity, from the most common.
const ALL: Array[StringName] = [COMMON, UNCOMMON, RARE, EPIC, LEGENDARY]

const _BY_TIER := {1: COMMON, 2: UNCOMMON, 3: RARE}


## The rarity of an item of [param tier]; an unknown tier is common.
static func for_tier(tier: int) -> StringName:
	return _BY_TIER.get(tier, COMMON)


## The rarity of [param item].
static func of(item: Item) -> StringName:
	return for_tier(item.tier)


## The rarity's name as the player reads it: "Uncommon".
static func label(rarity: StringName) -> String:
	return String(rarity if rarity in ALL else COMMON).capitalize()


## [param rarity], or common when it isn't one.
static func normalized(rarity: StringName) -> StringName:
	return rarity if rarity in ALL else COMMON
