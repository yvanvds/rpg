class_name UiComponentsPage
extends Control
## The UI showcase's components page (scenes/debug/ui_showcase.tscn,
## PageDown): every Brass & Vellum component (scripts/ui/components/) with
## example content, from real items where there are some. It is the visual
## check against design_system/components/*/preview.html.

const PACK := [
	["ember_shard", 1], ["healing_salve", 3], ["spirit_charm", 1], ["glowcap", 12],
	["iron_ingot", 4], ["owl_feather", 2], ["bread", 5], ["oak_branch", 20],
	["spirit_amber", 1], ["copper_pipe", 2], ["", 0], ["", 0],
]
const QUESTS := [
	["The missing escapement", "Main quest · Mossbrook", "1/3"],
	["Ash on the mill wheel", "Errand · Riverside", "0/2"],
	["A letter for the smith", "Errand · Mossbrook", "Done"],
]
const SHOP := [["healing_salve", "Potion · Elowen's stall", "12 coin"], ["spirit_charm", "Amulet · Elowen's stall", "40 coin"]]

var inventory: BvWindow
var grid: BvGrid
var tabs: BvTabs
var tooltip: BvTooltip
var floating_tooltip: BvTooltip
var parchment: BvParchment
var list: BvList
var menu: BvMenu
var toasts: BvToasts
var modal: BvWindow


func _ready() -> void:
	var columns := HBoxContainer.new()
	columns.name = "ComponentColumns"
	columns.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in [SIDE_LEFT, SIDE_TOP]:
		columns.set_offset(side, UiTokens.SPACE_7)
	for side in [SIDE_RIGHT, SIDE_BOTTOM]:
		columns.set_offset(side, -UiTokens.SPACE_7)
	add_child(columns)
	columns.add_child(_column("Windows", [_inventory(), _section("Keycaps"), _keys()]))
	columns.add_child(_column("Tooltip", [_tooltip(), _section("Dividers"), _dividers()]))
	columns.add_child(_column("Parchment", [_parchment(), _section("List"), _list()]))
	columns.add_child(_column("Toasts", [_toasts(), _section("Menu"), _menu(), _modal_button()]))
	modal = BvWindow.create("Drop Item", true)
	modal.name = "Modal"
	var question := Label.new()
	question.text = "Drop the ember shard? It stays where it falls."
	question.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	question.custom_minimum_size.x = 360
	modal.body.add_child(question)
	modal.set_actions("Drop", "Keep")
	modal.primary_pressed.connect(modal.close)
	modal.safe_pressed.connect(modal.close)
	modal.hide()
	add_child(modal)
	floating_tooltip = BvTooltip.new()
	floating_tooltip.name = "FloatingTooltip"
	add_child(floating_tooltip)
	for i in grid.get_slots().size():
		var slot := grid.get_slots()[i]
		if not slot.is_empty():
			floating_tooltip.bind(slot, _fill_tooltip.bind(PACK[i][0]))


func _column(heading: String, children: Array) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.name = heading.to_pascal_case() + "Column"
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(_section(heading))
	for child in children:
		column.add_child(child)
	return column


func _section(text: String) -> Label:
	var label := Label.new()
	label.name = text.to_pascal_case() + "Heading"
	label.theme_type_variation = UiTokens.TYPE_UI_LABEL
	label.uppercase = true
	label.text = text
	return label


func _world() -> Node:
	return get_node(^"/root/WorldData")


func _item(id: String) -> Item:
	return Item.from_data(_world(), id) if id != "" else null


func _inventory() -> BvWindow:
	inventory = BvWindow.create("Inventory")
	inventory.name = "Inventory"
	inventory.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var pages := VBoxContainer.new()
	pages.name = "Pages"
	inventory.body.add_child(pages)
	var pack := VBoxContainer.new()
	pack.name = "PackPage"
	pages.add_child(pack)
	grid = BvGrid.create(6)
	grid.name = "PackGrid"
	pack.add_child(grid)
	for entry in PACK:
		var slot := BvSlot.new()
		var item := _item(entry[0])
		if item:
			slot.set_item(item, entry[1], _world())
		grid.add_child(slot)
	grid.get_slots()[0].selected = true
	# Equipment: a real item, an empty slot, and the two rarities no tier
	# maps to yet, on stock icons.
	var gear := HBoxContainer.new()
	gear.name = "Gear"
	gear.theme_type_variation = UiTokens.TYPE_TIGHT_ROW
	var charm := BvSlot.create(null, 1, ItemRarity.COMMON, true)
	charm.set_item(_item("spirit_charm"), 1, _world())
	gear.add_child(charm)
	gear.add_child(BvSlot.create(null, 1, ItemRarity.COMMON, true))
	gear.add_child(BvSlot.create(load("res://assets/mossbrook_items/icons/gadget.png"), 1, ItemRarity.EPIC, true))
	gear.add_child(BvSlot.create(load("res://assets/mossbrook_items/icons/crystal.png"), 1, ItemRarity.LEGENDARY, true))
	pack.add_child(gear)
	var notes := Label.new()
	notes.name = "NotesPage"
	notes.text = "Nothing written down yet."
	pages.add_child(notes)
	tabs = BvTabs.new()
	tabs.name = "InventoryTabs"
	tabs.add_tab("Pack", pack, PACK.size() - 2)
	tabs.add_tab("Notes", notes)
	inventory.set_tabs(tabs)
	inventory.set_actions("Equip", "Drop")
	return inventory


func _keys() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = "Keys"
	var caps := HBoxContainer.new()
	caps.name = "Keycaps"
	for key in ["E", "Esc", "Shift", "Tab", "A", "LB"]:
		caps.add_child(BvKeycap.create(key))
	box.add_child(caps)
	var hints := HFlowContainer.new()
	hints.name = "Keyhints"
	hints.add_child(BvKeyhint.create("E", "Talk"))
	hints.add_child(BvKeyhint.create("Esc", "Close"))
	hints.add_child(BvKeyhint.create(["Shift", "W"], "Run"))
	box.add_child(hints)
	return box


func _fill_tooltip(tip: BvTooltip, id: String) -> void:
	var item := _item(id)
	var stats := []
	for key in item.stats:
		stats.append([str(key).capitalize(), item.stats[key]])
	var kind := "Material" if item.kind == Item.KIND_MATERIAL else str(item.base_type).capitalize()
	tip.set_item(item.display_name, kind, ItemRarity.of(item), stats, item.description, "Tier %d" % item.tier)


func _tooltip() -> BvTooltip:
	tooltip = BvTooltip.new()
	tooltip.name = "Tooltip"
	tooltip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tooltip.set_item("Ember-forged blade", "One-handed blade", ItemRarity.RARE,
		[["Damage", "12–18"], ["Speed", 2], ["Reach", -1]],
		"It hums like a kettle about to boil, and it is never quite cold.",
		"Requires tier 3 smithing", "240 coin")
	return tooltip


func _dividers() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = "Dividers"
	var ornate := BvDivider.new()
	ornate.name = "Divider"
	box.add_child(ornate)
	var plain := BvDivider.new()
	plain.name = "PlainDivider"
	plain.plain = true
	box.add_child(plain)
	return box


func _parchment() -> BvParchment:
	parchment = BvParchment.new()
	parchment.name = "Parchment"
	parchment.title = "The Missing Escapement"
	parchment.meta = "Given by Fizzwick · Mossbrook"
	parchment.text = "The clock in the square has stopped at a quarter past nine. Fizzwick swears a magpie took the escapement."
	var divider := BvDivider.new()
	divider.name = "Divider"
	parchment.add_content(divider)
	parchment.add_objective("Ask Fizzwick about the clock", true)
	parchment.add_objective("Find the magpie's nest")
	parchment.add_objective("Bring the escapement back")
	parchment.seal = true
	return parchment


func _list() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "ListPanel"
	list = BvList.new()
	list.name = "Quests"
	for quest in QUESTS:
		list.add_row(quest[0], quest[1], quest[2])
	for entry in SHOP:
		var item := _item(entry[0])
		var row := list.add_row(item.display_name, entry[1], entry[2])
		row.set_slot(null).set_item(item, 1, _world())
	list.select(0)
	panel.add_child(list)
	return panel


func _toasts() -> BvToasts:
	toasts = BvToasts.new()
	toasts.name = "Toasts"
	toasts.lifetime_sec = 0.0
	toasts.legendary_lifetime_sec = 0.0
	toasts.z_index = 0
	toasts.custom_minimum_size = Vector2(BvToasts.MAX_WIDTH, 260)
	var warning := toasts.push("Pack full", "Too heavy to carry", "Drop or sell items to move freely.", UiGlyphs.texture("bag"), &"", BvToasts.KIND_WARNING)
	warning.name = "WarningToast"
	var quest := toasts.push("Quest updated", "The missing escapement", "Find the magpie's nest.", UiGlyphs.texture("scroll"))
	quest.name = "QuestToast"
	var loot := toasts.push("Item acquired", "Ember shard", "", load("res://assets/mossbrook_items/icons/crystal.png"), ItemRarity.LEGENDARY)
	loot.name = "LootToast"
	return toasts


func _menu() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "MenuPanel"
	menu = BvMenu.new()
	menu.name = "Menu"
	menu.add_item("Continue", &"continue")
	menu.add_item("New game", &"new_game")
	menu.add_item("Settings", &"settings", true)
	menu.add_item("Quit", &"quit")
	panel.add_child(menu)
	return panel


func _modal_button() -> Button:
	var button := Button.new()
	button.name = "OpenModal"
	button.theme_type_variation = UiTokens.TYPE_IRON_BUTTON
	button.text = "OPEN A MODAL"
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.pressed.connect(func() -> void: modal.open())
	return button
