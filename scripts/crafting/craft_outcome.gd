class_name CraftOutcome
extends RefCounted
## What came of one attempt at the crafting bench (Crafter.craft or
## Crafter.craft_known; docs/DESIGN.md, "Crafting").
##
## A failed attempt never raises: it comes back with [member success] false
## and a [member flavour_text] to show; the materials are kept.

## True when an item was made and is in the pack.
var success := false
## What happened at the bench, to show the player (the AI's words, or the
## engine's on an error).
var flavour_text := ""
## The item made, or null.
var item: Item
## The materials used up: [code]{material id: count}[/code] ({} on a failure).
var consumed := {}
## The power budget of [member consumed] (CraftingRules.power_budget).
var budget := 0
## True when the engine scaled the AI's stats or tier down to the budget.
var clamped := false
## What the engine changed in or refused of the AI's proposal, one line each,
## for the debug console.
var notes: PackedStringArray = []
## Why the attempt could not be judged (provider error, a material no longer
## in the pack, a full pack), or "".
var error := ""
## True when the item was made from a known recipe, without asking the AI.
var from_recipe := false
## The AI's reply as it came ({} for a known recipe or a provider error).
var reply := {}
## Seconds the AI took.
var duration_sec := 0.0


func _to_string() -> String:
	if success:
		return "CraftOutcome(made %s%s)" % [item.display_name, ", clamped" if clamped else ""]
	return "CraftOutcome(failed: %s)" % (error if error != "" else flavour_text.left(60))
