# Crafting

Crafting at the bench: how the AI judges it, the rules the engine holds it to,
and the recipe book.

Crafting is **AI-judged**: the player describes what they try to make from the
materials they have; the runtime AI judges whether it works and what comes
out, and the engine holds the result to the game's rules
([AI proposes, engine disposes](runtime-ai.md#ai-proposes-engine-disposes)).

**At the bench**: using the village's crafting bench opens the crafting panel
(`CraftingPanel`, `scenes/ui/crafting_panel.tscn`), a `BvWindow` titled
"Workbench". On the left a `BvGrid` of the [materials](items.md) in the pack as
`BvSlot`s (count, rarity edge and item card on hover or focus). Choosing a
slot moves one of that material into the row of **chosen-material wells** on
the right (at least four, clear when empty), where small iron − and +
buttons set the count, up to what the pack holds; the grid's slot shows what
is left, and is empty when all of it is in a well. Under the wells, the power
budget of the choice. Then the intent: a labelled text area ("What are you
trying to make?", with an example as placeholder, never as the label; Enter
crafts, Shift+Enter is a new line). The footer has the brass **Craft** with
a ghost **Clear** left of it; Craft is disabled, with the reason in the
footer, while nothing is chosen or the intent is empty. While the AI judges,
"The bench whirs and clanks…" shows with a gear glyph and the `BvThinking`
dots (still with reduced motion), the inputs are disabled, and the game
never waits on it. The result, under the intent: on success the item in a
large slot beside its item card (a `BvTooltip`: name in its rarity's colour,
type line with the rarity, signed stats, its description in quotes), with
the AI's flavour text, "Its power was tempered by the materials." when the
engine clamped it to the budget (see the guardrails below), and what it used; on a failure
the flavour text and "Your materials are untouched.". While the panel is
open the player's controls are taken, the mouse is freed and the game clock
is paused, as in a [conversation](conversation.md); Esc and the close knob
leave. A craft still running when the panel closes still finishes: the item
made gets its "Item acquired" toast (as every craft does), and a failure a
"Nothing made" toast.

**Judgement** (`Crafter`, `scripts/crafting/crafter.gd`): one request on the
tier in `rpg/crafting/tier` (`smart` by default; `fast` works too), with its
own prompt, separate from the NPCs': the system prompt gives the lore, the
base item types (with their usage and allowed stats) and the stats' meanings,
and how to judge; the user message gives the chosen materials (tier,
properties, count, description), the power budget and the intent. Prompt and
message together stay under 12,000 characters (about 3,000 tokens) with
every material chosen and the longest intent (`Crafter.CHAR_BUDGET`; a test
holds the authored data to it). Each base type adds about 130 characters
to the system prompt, and each material about 170 to that worst case. **The
budget was 9,000 until #76**: the `staff` base type (#70) took the prompt
to 9,003, and the staff's description had to be cut to fit. The prompt
then stood at about 9,000 (6,240 system prompt, 2,770 user message with
all 14 materials), and a craft of two materials at about 7,000. The budget
was raised, rather than the lists made more compact or filtered: the
prompt is still a small fraction of what the model reads well, a judgement
takes about 4 s and most of that is writing the reply, so 3,000 more
characters cost little time or money; compacting would have won a few
hundred characters once; and the base types should not be filtered, because
the AI chooses among all of them (the materials already are: only the
chosen ones are listed). The 3,000 characters of headroom hold about 20
more base types or materials. When the world outgrows that, the next step
is to make the base-type list more compact (it repeats each usage's text
on every line) before raising the budget again. The reply schema:

```json
{
  "success": "bool",
  "flavour_text": "string",
  "item": { // or null
    "base_type": "string", "name": "string", "description": "string",
    "tint": "#rrggbb",
    "tints": { "primary": "#rrggbb", "secondary": "#rrggbb", "trim": "#rrggbb" },
    "tier": "number (optional)",
    "stats": { "<stat>": "number" },
    "consumed": [ { "material_id": "string", "count": "number" } ]
  }
}
```

`item` is required, and `null` on a failure. It used to be optional, and the
smart tier then left it out of 9 of 20 crafts it judged a success, which the
engine has to refuse (#190). Since it must be written, 15 of 15 successes had
a real item (12 of them for the request that failed 9 of 20 times), and 5 of 5
impossible crafts were still judged a failure, with `null`. A success with
`null` is refused like before, and not asked again: it was never seen, and the
materials are kept.

`tints` is left out when the item is not gear: the
system prompt marks the worn base types "Gear." and asks for their three
colours, following any the player names. Measured on the smart tier
(Sonnet): about 4 s a judgement.

**Power budget** (`CraftingRules`, `scripts/crafting/crafting_rules.gd`):
each unit of a material is worth points by its tier, **4** for tier 1, **10**
for tier 2 and **25** for tier 3; the budget is their sum, **capped at 20, 50
or 120** by the highest tier among them. So a flint and two oak branches give
12, a brass cog and a glowmoss 20, three iron ingots, two brass cogs and a
glowmoss 60 capped at 50, an ember shard and two iron ingots 45. The budget
is that of what the item **consumes**, not of everything chosen. An item's
stats may add up to the budget, and its tier may be at most the highest tier
consumed (by default it is that tier). The prompt states the budget; the
engine enforces it.

**Guardrails** (what the engine does with the AI's proposal):

- A `base_type` that is not one of the [base types](items.md), or is one that can't be crafted (the lantern, which the prompt leaves out), or a success
  with no item: the attempt is **refused**, as a failure ("The bench whirs,
  clanks and falls silent…"), and nothing is consumed.
- Stat keys the base type does not allow, and values that are not positive
  numbers, are dropped. Stats are rounded to whole numbers; a total **over
  the budget is clamped**, not refused: every stat is scaled down in
  proportion (rounded down), and one that comes to 0 is dropped. A tier above
  the highest consumed is capped. The flavour text is kept.
- `consumed` must be a subset of the chosen materials, in whole counts;
  otherwise **everything chosen is consumed**.
- The name is cut to 40 characters (blank: the base type's name), the
  description to 240, the flavour text to 400; a tint that is not `#rrggbb`
  becomes the base type's.
- For gear (a worn base type), each of `tints`' channels that is missing or
  not `#rrggbb` takes a consumed material's tint instead: the primary the
  item's `tint` if that was good, else the first material's; the secondary
  the second material's (or the first's); the trim the third's (or the
  last's). A colour is never applied raw. `tints` on an item that is not
  worn are dropped.
- What the engine changed is logged to the debug console.

**Failure rule**: on `success: false` the flavour text is shown and **the
materials are kept**. This is deliberately forgiving for now, so that
experimenting costs nothing but time; a provider error or an unusable reply
also keeps them, and says to try again. A craft that would not fit in a full
pack is undone, materials back in place.

**What comes out**: a new `Item` of the base type, with the AI's name,
description, tint (for gear, its three colours) and (clamped) stats, so it
is drawn with the base type's model and icon in its own tint; gear can be
[worn](items.md) at once. Its id is `crafted_` and the name in snake
case (`crafted_owlwatch_charm`); two different inventions with the same name
get `_2`, `_3`…, so they never stack together. Items are saved whole, so a
crafted item needs no entry in the data files.

**Canonization: the recipe book** (`RecipeBook`,
`scripts/crafting/recipe_book.gd`). A successful craft records a recipe: the
materials chosen, the materials consumed, the item made (whole) and the
intent. Recipes are found by their **key, the sorted multiset of the chosen
material ids** (`brass_cog,glowmoss,glowmoss`); one key can hold more than
one recipe (the same materials, another intent). When the chosen materials
match a known recipe, a `BvList` row "Make <name>" (the item's slot, its name
in its rarity's colour) above the intent crafts it at once **with no AI
call** (it uses the recipe's consumed materials); Craft still asks the AI, to
try another intent. The
recipe book screen (`RecipeBookScreen`, `scenes/ui/recipe_book_screen.tscn`)
is a `BvWindow` titled "Recipe Book": on the left a `BvList` of every recipe
(a slot with the item's icon, its name in its rarity's colour, its base type
and materials), on the right the selected recipe's item card (a `BvTooltip`)
and the materials it uses, each with how many the pack holds. Up and down
move the selection. B opens it anywhere, read only, and B, Esc and the close
knob close it; the Workbench's Recipe book button opens it at the bench, where
the footer's Make button makes the selected recipe (enabled when the pack
holds its materials, else the footer says what is missing). The book is the player's, saved per save slot as the `recipes`
section of `world.json`.

**Not yet**: crafting quality depending on player skill (see
[`PROGRESSION.md`](progression.md#crafting)) or the kind of bench;
crafted items as inputs to other crafts; more than one item from one craft.

![The Workbench while the AI judges: the bench whirs and clanks](../images/crafting_working.jpg)
![Crafting a charm at the Workbench: the AI's judgement, with the item's card](../images/crafting_result.jpg)
![The recipe book, a recipe selected: its card and its materials](../images/crafting_recipe_book.jpg)
![The crafted charm and spear in the pack, each in its own tint](../images/crafting_inventory.jpg)
![A jerkin crafted in the colours asked for: forge-red, laced in black, edged in gold](../images/equipment_crafted.jpg)
