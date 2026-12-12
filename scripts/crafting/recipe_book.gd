class_name RecipeBook
extends RefCounted
## The player's recipe book: the inventions they made at the crafting bench
## (docs/DESIGN.md, "Crafting").
##
## A recipe is what one successful craft made, kept so it can be made again
## without asking the AI:
## [codeblock]
## {
##     "key": "brass_cog,glowmoss",          # CraftingRules.recipe_key of "materials"
##     "materials": {"brass_cog": 1, "glowmoss": 1},  # what was chosen
##     "consumed": {"brass_cog": 1, "glowmoss": 1},   # what making it uses up
##     "item": {...},                         # Item.to_dict() of what it makes
##     "intent": "wrap the cog in glowmoss…", # what the player asked for
## }
## [/codeblock]
## Recipes are found by their key, the sorted multiset of the chosen
## material ids. One key can hold more than one recipe (the same materials,
## a different intent). A crafted item's id is unique in the book: two
## different inventions never stack together.
##
## [method to_dict] and [method load_dict] save and load it (SaveSystem,
## the "recipes" section of world.json).

## Emitted when a recipe is added or the book is loaded or cleared.
signal changed

## The recipes, oldest first.
var _recipes: Array[Dictionary] = []


## Every recipe, oldest first. Read only.
func recipes() -> Array[Dictionary]:
	return _recipes


func size() -> int:
	return _recipes.size()


func is_empty() -> bool:
	return _recipes.is_empty()


## The recipes for the materials [param counts]
## ([code]{material id: count}[/code]), oldest first.
func find(counts: Dictionary) -> Array[Dictionary]:
	var key := CraftingRules.recipe_key(counts)
	var result: Array[Dictionary] = []
	for recipe in _recipes:
		if recipe.key == key:
			result.append(recipe)
	return result


## The recipe that makes the item [param item_id], or {}.
func find_item(item_id: String) -> Dictionary:
	for recipe in _recipes:
		if recipe.item.id == item_id:
			return recipe
	return {}


## Records what a successful craft made: [param item], from [param materials]
## (chosen), using up [param consumed]. The item's id is made unique in the
## book first ([method unique_item_id]); an item just like one the book
## has is not added twice. Returns the recipe.
func add(materials: Dictionary, consumed: Dictionary, item: Item, intent := "") -> Dictionary:
	item.id = unique_item_id(item)
	var existing := find_item(item.id)
	if not existing.is_empty():
		return existing
	var recipe := {
		"key": CraftingRules.recipe_key(materials),
		"materials": CraftingRules.clean_counts(materials),
		"consumed": CraftingRules.clean_counts(consumed),
		"item": item.to_dict(),
		"intent": intent,
	}
	_recipes.append(recipe)
	changed.emit()
	return recipe


## The id [param item] should have in the book: its own, unless another
## recipe makes a different item with that id; then with "_2", "_3"… added.
func unique_item_id(item: Item) -> String:
	var base := item.id
	var candidate := base
	var n := 1
	while true:
		var other := find_item(candidate)
		if other.is_empty() or _same_item(other.item, item, candidate):
			break
		n += 1
		candidate = "%s_%d" % [base, n]
	return candidate


## A new Item from [param recipe]'s template.
static func make_item(recipe: Dictionary) -> Item:
	return Item.from_dict(recipe.get("item"))


## "1 × Brass cog, 2 × Glowmoss": [param counts] by name, from [param world].
static func describe_counts(counts: Dictionary, world: Object) -> String:
	var parts := PackedStringArray()
	for id in counts:
		parts.append("%d × %s" % [int(counts[id]), world.item_name(str(id))])
	return ", ".join(parts)


func clear() -> void:
	_recipes.clear()
	changed.emit()


## The book for a save: [code]{"recipes": [{"materials", "consumed", "item", "intent"}]}[/code].
func to_dict() -> Dictionary:
	var saved := []
	for recipe in _recipes:
		saved.append({
			"materials": recipe.materials.duplicate(),
			"consumed": recipe.consumed.duplicate(),
			"item": recipe.item.duplicate(true),
			"intent": recipe.intent,
		})
	return {"recipes": saved}


## Replaces the book with what [method to_dict] saved. Recipes that cannot
## be read are skipped, with an error.
func load_dict(data: Dictionary) -> void:
	_recipes.clear()
	var saved: Variant = data.get("recipes", [])
	if saved is Array:
		for entry in saved:
			var recipe := _read_recipe(entry)
			if recipe.is_empty():
				push_error("RecipeBook: cannot read %s" % JSON.stringify(entry))
				continue
			_recipes.append(recipe)
	changed.emit()


static func _read_recipe(entry: Variant) -> Dictionary:
	if not entry is Dictionary:
		return {}
	var item := Item.from_dict(entry.get("item"))
	if item == null or item.kind != Item.KIND_ITEM:
		return {}
	var materials := _read_counts(entry.get("materials"))
	var consumed := _read_counts(entry.get("consumed"))
	if materials.is_empty() or consumed.is_empty():
		return {}
	return {
		"key": CraftingRules.recipe_key(materials),
		"materials": materials,
		"consumed": consumed,
		"item": item.to_dict(),
		"intent": str(entry.get("intent", "")),
	}


static func _read_counts(value: Variant) -> Dictionary:
	var result := {}
	if value is Dictionary:
		for id in value:
			if (value[id] is float or value[id] is int) and int(value[id]) > 0:
				result[str(id)] = int(value[id])
	return result


## Whether the saved item [param saved] is [param item] (given the id
## [param id]).
static func _same_item(saved: Dictionary, item: Item, id: String) -> bool:
	var data := item.to_dict()
	data.id = id
	return JSON.stringify(data, "", true) == JSON.stringify(saved, "", true)
