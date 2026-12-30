# Items

Materials and items: the base types, rarity, models and icons, the player's
pack, and what is worn.

Crafting and quests both need items. Every item gets its visuals from a fixed
set of stock models and icons, so the runtime AI can never invent an item the
game cannot draw.

**Data** (`data/items/`, loaded and validated by `WorldData` with the rest of
the [world data](world-building.md#world-data)):

- `base_types.json`: the **base item types**, a fixed list: blade, spear,
  hammer, staff, gauntlet, goggles, amulet, potion, gadget, tool, trinket, food,
  jerkin, breastplate, cap, headscarf, helmet, great helm and lantern.
  Each has a `name`, a `description`, a `usage` hint (`main_hand`, `off_hand`, `hands`,
  `head`, `body`, `neck`, `pocket` or `consumable`, listed with their
  meanings under `usages`), the `stats` keys its items may carry (from the
  file's `stats` list: damage, reach, speed, defense, insight, warding,
  luck, efficiency, healing, potency, nourishment), a stock `mesh`, an
  `icon` and a default `tint`. Food was added to the issue's list for the
  tavern's stew and bread.
  - A **worn** base type also has a `slot` (`chest`, `head`, `weapon`, `off_hand`, `under_top` or `under_bottom`)
    and a `gear` piece from `assets/gear/` ([Gear](gear.md)) for that slot:
    blade (the sword), hammer, staff (#70), jerkin (the leather jerkin),
    breastplate (the iron breastplate), chest band and drawers (the linen
    [underwear](gear.md#underwear), #299), one for each piece of the other sets of underwear (#300), cap, headscarf (#41), helmet (the
    open helmet) and great helm (the full helm). Its `mesh` is the piece's model, its icon is rendered from
    the piece, and its `tint` is the piece's primary colour. The lantern's model is a prop, and it takes no tint.
  - One with `"crafted": false` can't be [crafted](crafting.md), nor promised as the work of an NPC: the lantern.
- `materials.json`: 15 **materials** fitting the lore (oak branch, river reed,
  river clay, flint, dried herbs, copper pipe, iron ingot, brass cog, spider
  silk, glowcap, glowmoss, owl feather, ember shard, spirit amber, and glimmerdust, #388), each with a
  **tier** (1 to 3; `WorldData.MAX_TIER`), **properties** from the file's
  `properties` list (sturdy, flexible, light, sharp, malleable, conductive,
  mechanical, flammable, fiery, alchemical, luminous, arcane), a description,
  a `mesh`, an `icon` and a `tint`. These are what the crafting
  [power budget](crafting.md) weighs.
- `items.json`: **ready-made items**, the NPCs' goods (healing salve, spirit
  charm, horseshoe, glowcap stew, ale, bread) and ready-made gear (a leather
  jerkin, an iron breastplate, a felt cap, an open helmet, a full helm, an
  iron sword and a smith's hammer, the six sets of underwear, and what the NPCs wear (#41): Marta's
  homespun tunic and red headscarf, Elowen's warden's jerkin and
  leaf-carved staff (#70) and Brannoc's smith's jerkin): a base type, a name, a tier, a tint,
  stats (only the base type's keys) and a description. Gear gives
  **`tints`** instead of `tint`: up to three colours, `primary`,
  `secondary` and `trim` (the primary is required).

Validation reports unknown usages, stats, properties and base types, tiers
out of range, colours that are not `#rrggbb`, missing meshes, icons and icon
masks, and ids used twice: materials and items share one id space, which is
also what an NPC sheet's `inventory` names. It also reports a worn base type
with a `slot` but no `gear` (or the other way round), an unknown slot or
gear piece, a piece for another slot, an item with both or neither of `tint`
and `tints`, `tints` with an unknown channel or no primary, and `tints` on
an item that is not worn.

**Instances** (`Item`, `scripts/items/item.gd`): a material or an item of a
base type: `id`, `kind` (`material` or `item`), name, base type, tier, tint,
stats, properties and description. A gear item also has `tints`, its
secondary and trim colours; its `tint` is the primary (`gear_tints()` gives
all three). An item with a single tint keeps working: the tint is its
primary colour, and the gear piece's own colours fill the channels it leaves
out. An instance holds all of it and is saved whole (`to_dict`/`from_dict`:
a gear item's colours as `"tints": {"primary", "secondary", "trim"}` beside
its `"tint"`; a channel that is not a colour is dropped on load), so an item
crafted at run time needs no entry in the data files. Items with the same id
are the same kind of thing.

**Owner** (`Item.owner`, #119): an NPC's id while somebody else holds what is
that NPC's, else empty: the item belongs to whoever holds it. Only theft sets it
([Witnesses and evidence](law.md#witnesses-and-evidence)). A stolen item keeps its
owner in the pack, when worn, in another NPC's hands and through a save, and its
item card says "Belongs to Brannoc Ironvein". Back in its owner's hands it is
simply theirs. What an NPC gives away is the player's. Something crafted from
stolen materials is the player's own.

**Rarity** (`ItemRarity`, `scripts/items/item_rarity.gd`): items have a
tier, and the UI shows a rarity (slot edges, item name colours, the
tooltip's type line). This is the one place that maps them: tier 1 is
common, 2 uncommon, 3 rare, and an unknown tier is common. Epic and
legendary are in the design system but no tier maps to them yet.

**Inventory** (`Inventory`, `scripts/items/inventory.gd`): a list of stacks.
Items with the same id and owner stack, up to 99 to a slot, so stolen goods stay
apart from the player's own; what a craft or a quest takes is the player's own
first. The player's pack has 24
slots (`Player.inventory_slots`), an NPC's stores have no cap. Adding and
removing are all or nothing, so a full pack never takes half a gift. The
village saves the pack as the `inventory` section of `world.json`.

**Equipment** (`Equipment`, `scripts/items/equipment.gd`; the player's
`equipment`): four slots, chest, head, weapon and left hand (`off_hand`), and two for
[underwear](gear.md#underwear), top and bottom, each holding one item of
a worn base type. Everyone starts with the plain underwear on, the top only [with a bust or by choice](gear.md#underwear); an NPC cannot take it off. Equipping takes one of the item out of the pack and puts
it in its base type's slot; unequipping puts it back. Both are all or
nothing:

- equipping into a filled slot swaps the two items, and is refused when the
  pack has no room for the one taken off (taking the last of a stack frees
  its slot, so a full pack can still swap);
- unequipping into a full pack is refused;
- a refusal comes back as the reason ("Your pack is full: make room to take
  off the Leather jerkin."), which the player sees in a "Pack full" toast;
- an item that is not gear cannot be equipped ("Bread cannot be worn.").

`Player.equip` and `Player.unequip` do this, and the model **shows what is
worn at once**: each slot's gear piece through `CharacterGear`, in the
item's colours, hiding the body zones it covers, and the hair, ears and face
as the piece says. A new look (`set_appearance`) keeps the gear on. The
village saves the equipment as the `equipment` section of `world.json`.

**What everybody has** (`Player.KIT`, #507): the [brass lantern](gear.md#the-lantern). A new game starts with it in
the pack. A save from before there were lanterns gets one when it is opened, once: the save then remembers in `kit` that it was
given. When the pack is full, it goes in the left hand, which is still empty then.

**Inventory screen** (`scenes/ui/inventory_screen.tscn`, `InventoryScreen`): a
[`BvWindow`](ui.md) titled "Inventory". I opens and closes it, and Esc and the
close knob close it too; it does not open while something else has the
player's controls (a conversation, the recipe book), so only one of the two
is open at a time. On the left, under a "Worn" heading, the four worn
slots (large `BvSlot`s named Chest, Head, Weapon and Left hand under them), and beside
them, under "Underwear", the Top and the Bottom; on the
right, under "Pack", a `BvGrid` of the pack's 24 `BvSlot`s, 6 by 4, empty
ones included as the empty variant, each with the item's tinted icon, its
count and its rarity's edge. A `BvTooltip`, on hover and at once on focus,
gives the name in its rarity's colour, the type line (the base type, or
"Material", and the rarity in words), the stats with their signs, the tier
and a material's properties (or, for gear, how it is worn: "Worn on the
body", "Worn on the head", "Held in the hand", "Held in the left hand", "Underwear, on the hips") in `body-sm`, and the
description in quotes. A lantern's card also says which key lights it. The arrow keys and the d-pad move the selection (the
focused slot, with the brass outline) through the slots, and the tooltip
follows it. The footer counts the used slots ("17 / 24") and has one
action: **Equip** for a selected pack item that can be worn, **Unequip**
for a selected worn slot that holds something, disabled otherwise.
Double-clicking a slot does the same. There is no drop yet. The player's
controls are taken while it is open.

![The inventory: the jerkin, helmet and sword in the worn slots](../images/equipment_inventory.jpg)

**Gathering**: 20 `MaterialPickup`s (`scenes/items/material_pickup.tscn`, an
[interactable](player-character.md#camera-and-controls)) under each area's `Pickups` node, placed
by x and z and put on the ground by the terrain (`snap_to_ground`), with no
collider, so the navigation mesh is not changed. They show the material's
model, turning slowly, and offer "Gather" and the material's name; using one
adds it (one, or two or three of the common ones) to the pack, with an "Item
acquired" toast, and it disappears, or a "Pack full" toast says to make room
and it stays. A gathered pickup **grows back at the start
of the next in-game day** (`GameClock.day_changed`); which ones are gathered,
and on what day, is the `pickups` section of `world.json`. Where they lie is
in [`WORLD.md`](../WORLD.md#materials-and-goods): glowcaps in the ring of
standing stones, reeds and clay on the riverbank, flint at the rockslide, an
ember shard behind the survey stakes, and so on.

On the continent there is little to gather so far: **glimmerdust**, in heaps that lie
round the player during and after a [dust fall](sky-and-weather.md#magical-weather)
(`SettledDust`, #388). They are `MaterialPickup`s too, but don't grow back. And in a few of
[the hollow trees](world-building.md#hollow-trees) lies an owl feather, glowmoss or a glowcap (`HollowFinds`, #426), which do.

**Owned goods** (`OwnedGoods`, `scenes/items/owned_goods.tscn`, #119): things in
the world that belong to an NPC. They offer "Take", with the name and whose it
is ("Iron sword (Brannoc Ironvein's)"); taking them puts them in the pack, still
the owner's, and is a [theft](law.md#witnesses-and-evidence). In Mossbrook there are
six, on a goods rack (`assets/mossbrook_props/goods_rack.glb`): Brannoc's by the
smithy (a sword, horseshoes, ingots) and Marta's by the tavern (bread, ale,
stew). What is taken stays gone; nothing is restocked. They are not what the NPC
carries, and it cannot give them.

**NPC inventories**: each `Npc` carries an `Inventory` filled from its
sheet's `inventory`, saved with the NPC (the `npcs` section), and shown in its
prompt as it is now. `give_item` is the second real NPC action (after
`walk_to`): it is checked against what the NPC carries and the room in the
pack, and moves the items (see [NPC turn protocol](runtime-ai.md#npc-turn-protocol)).

**Visuals** (`ItemVisuals`, `scripts/items/item_visuals.gd`): a material is
drawn with its own model and icon, an item with its base type's. The models
are in `assets/mossbrook_items/` (CC BY-NC-SA 4.0), generated by
[`tools/generate_props.gd`](../../tools/generate_props.gd), except the tool,
which is the Kenney Survival Kit's pickaxe, and the worn base types, which
are their gear pieces (below). Each generated model has
one surface in white with a material named `tint`, which the item's tint
replaces at run time; a model without one (the Kenney one) is multiplied by
the tint all over. The icons (`assets/mossbrook_items/icons/`, 128 px) are
rendered from the models by
[`tools/render_item_icons.gd`](../../tools/render_item_icons.gd) in an offscreen
viewport (it needs a renderer: `xvfb-run -a godot --path . -s
tools/render_item_icons.gd -- --only <icon name>`), each with a tint mask (`<icon>_mask.png`, white
where the tint goes); `scenes/items/item_icon.gdshader` multiplies the tint
in. The tool renders each icon in a Godot process of its own, so an icon
depends only on its own model: adding a base type or material rewrites only
its own icon, not the others' (#66). That byte-identical output is a
convenience while iterating on one icon, not a requirement: an approved icon
is not re-rendered unless its model changes (see
[Asset lifecycle](assets.md)). So a tinted crafted item shows its
tint both in the world and in its icon, from one model and one icon per base
type.

A **gear** item is drawn as its gear piece, in its three colours. Its icon
(`assets/gear/icons/<piece>.png`) is rendered by the same tool from the
piece with its tints white, and its mask is the piece's own tint mask
rendered unshaded: R, G and B where the primary, secondary and trim go. The
icon shader then multiplies each channel by its own colour
(`three_channels`); a one-channel icon is tinted as before.

![Glowcaps in the ring of standing stones](../images/items_pickup.jpg)
![The inventory: crafted goggles with their tooltip](../images/items_inventory.jpg)
![Elowen gives the player a healing salve](../images/items_give.jpg)
