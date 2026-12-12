class_name BvTabs
extends PanelContainer
## Folder tabs that switch sections inside one BvWindow
## (design_system/components/Tabs), placed right under its title bar. The
## selected tab joins the body and has a brass top edge. Left and right
## (keys or d-pad) move between tabs, Home and End go to the first and last;
## the tab's panel shows and the others hide. 2 to 6 tabs, one or two words
## each, optionally with a count ("Quests 3").

## The selected tab is now [param index].
signal tab_changed(index: int)

const MAX_TABS := 6

## The selected tab's index, or -1.
var current := -1

var _row := HBoxContainer.new()
var _panels: Array[Control] = []
var _titles: Array[String] = []


func _init() -> void:
	theme_type_variation = UiTokens.TYPE_TAB_STRIP
	_row.name = "Tabs"
	_row.theme_type_variation = UiTokens.TYPE_TAB_ROW
	add_child(_row)


## Adds a tab that shows [param panel] (any control, e.g. in the window's
## body) and returns the tab. A [param count] of 0 or more is shown after
## the title.
func add_tab(title: String, panel: Control = null, count := -1) -> Button:
	if _panels.size() >= MAX_TABS:
		push_warning("BvTabs: more than %d tabs" % MAX_TABS)
	var tab := Button.new()
	tab.name = title.to_pascal_case() + "Tab"
	tab.theme_type_variation = UiTokens.TYPE_TAB
	tab.focus_mode = Control.FOCUS_ALL
	_row.add_child(tab)
	_panels.append(panel)
	_titles.append(title)
	var index := _panels.size() - 1
	tab.pressed.connect(func() -> void: select(index, true))
	tab.gui_input.connect(_on_tab_input.bind(tab))
	set_count(index, count)
	if current < 0:
		select(0)
	elif panel:
		panel.visible = false
	return tab


func get_tabs() -> Array[Button]:
	var result: Array[Button] = []
	for child in _row.get_children():
		if child is Button:
			result.append(child)
	return result


func get_panel(index: int) -> Control:
	return _panels[index] if index >= 0 and index < _panels.size() else null


func tab_count() -> int:
	return _panels.size()


## Shows [param count] after tab [param index]'s title; below 0 shows none.
func set_count(index: int, count: int) -> void:
	var title := _titles[index]
	get_tabs()[index].text = (title if count < 0 else "%s %d" % [title, count]).to_upper()


## Selects tab [param index] and shows its panel; with [param grab] the tab
## takes the focus.
func select(index: int, grab := false) -> void:
	if _panels.is_empty():
		return
	index = clampi(index, 0, _panels.size() - 1)
	var tabs := get_tabs()
	for i in tabs.size():
		tabs[i].theme_type_variation = UiTokens.TYPE_TAB_SELECTED if i == index else UiTokens.TYPE_TAB
		if _panels[i]:
			_panels[i].visible = i == index
	if grab:
		tabs[index].grab_focus()
	if index != current:
		current = index
		tab_changed.emit(index)


func _on_tab_input(event: InputEvent, tab: Button) -> void:
	var index := get_tabs().find(tab)
	var last := _panels.size() - 1
	if event.is_action_pressed(&"ui_right", true):
		select(0 if index >= last else index + 1, true)
	elif event.is_action_pressed(&"ui_left", true):
		select(last if index <= 0 else index - 1, true)
	elif event.is_action_pressed(&"ui_home"):
		select(0, true)
	elif event.is_action_pressed(&"ui_end"):
		select(last, true)
	else:
		return
	tab.accept_event()
