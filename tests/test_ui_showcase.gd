extends GutTest
## End-to-end test of the UI showcase (scenes/debug/ui_showcase.tscn): it
## shows every type style, button variant and state, the fields, a scrolling
## list, panels, wells, a tooltip card and every glyph, all from the default
## theme, inside a 1920×1080 layout.

const SCENE := preload("res://scenes/debug/ui_showcase.tscn")
const TYPE_STYLES: Array[StringName] = [&"TitleXL", &"TitleLG", &"TitleMD", &"UiLabel", &"BodyLG", &"Body", &"BodySm", &"Flavor", &"Caption"]

var _scene: Control


func before_each() -> void:
	_scene = SCENE.instantiate()
	add_child_autofree(_scene)
	_scene.size = Vector2(1920, 1080)
	await wait_process_frames(3)


func _controls(node: Node = _scene) -> Array[Control]:
	var result: Array[Control] = []
	for child in node.get_children():
		if child is Control:
			result.append(child)
		result.append_array(_controls(child))
	return result


func _variations_of(cls: String) -> Array[StringName]:
	var found: Array[StringName] = []
	for control in _controls():
		if control.is_class(cls) and not found.has(control.theme_type_variation):
			found.append(control.theme_type_variation)
	return found


func test_shows_every_type_style() -> void:
	var used := _variations_of("Label")
	for style in TYPE_STYLES:
		assert_has(used, style, "a label in %s" % style)


func test_shows_every_button_variant() -> void:
	var used := _variations_of("Button")
	for variant in [&"", &"IronButton", &"GhostButton", &"ListRow"]:
		assert_has(used, variant, "a %s button" % (variant if variant != &"" else &"brass"))
	var disabled := 0
	for control in _controls():
		if control is Button and control.disabled:
			disabled += 1
	assert_gt(disabled, 0, "a disabled button")


func test_shows_every_state_of_every_button_style() -> void:
	for type in [&"Button", &"IronButton", &"GhostButton", &"ListRow"]:
		for state in [&"normal", &"hover", &"pressed", &"disabled", &"focus"]:
			var swatch := _scene.find_child("%s_%s" % [type, state], true, false) as UiStateSwatch
			assert_not_null(swatch, "%s %s is shown" % [type, state])
			if swatch:
				assert_gt(swatch.size.x, 0.0)


func test_shows_fields_lists_panels_wells_and_a_tooltip() -> void:
	var counts := {}
	for control in _controls():
		for cls in ["LineEdit", "TextEdit", "ScrollContainer", "PanelContainer"]:
			if control.is_class(cls):
				counts[cls] = counts.get(cls, 0) + 1
	for cls in ["LineEdit", "TextEdit", "ScrollContainer"]:
		assert_gt(counts.get(cls, 0), 0, "a %s" % cls)
	assert_has(_variations_of("PanelContainer"), &"Well")
	assert_has(_variations_of("PanelContainer"), &"TooltipPanel")
	var rows: VBoxContainer = _scene.find_child("QuestRows", true, false)
	var scroll: ScrollContainer = _scene.find_child("Quests", true, false)
	assert_gt(rows.size.y, scroll.size.y, "the list scrolls")
	var selected := 0
	for row in rows.get_children():
		selected += 1 if row.button_pressed else 0
	assert_eq(selected, 1, "one row is selected")


func test_shows_every_glyph_tinted_with_a_token() -> void:
	var glyphs: Node = _scene.find_child("Glyphs", true, false)
	var names := UiGlyphs.names()
	assert_eq(glyphs.get_child_count(), names.size())
	for glyph in names:
		var cell := glyphs.get_node_or_null(NodePath(glyph))
		assert_not_null(cell, "%s is shown" % glyph)
		if cell:
			var rect: TextureRect = cell.get_child(0)
			assert_not_null(rect.texture)
			assert_eq(rect.self_modulate, UiTokens.ACCENT_TEXT)


func test_nothing_overrides_the_theme() -> void:
	for control in _controls():
		assert_null(control.theme, "%s has no theme of its own" % control.name)
		for property in control.get_property_list():
			var name: String = property.name
			if not name.begins_with("theme_override_"):
				continue
			var item := name.get_slice("/", 1)
			var overridden := false
			match name.get_slice("/", 0):
				"theme_override_colors": overridden = control.has_theme_color_override(item)
				"theme_override_font_sizes": overridden = control.has_theme_font_size_override(item)
				"theme_override_fonts": overridden = control.has_theme_font_override(item)
				"theme_override_styles": overridden = control.has_theme_stylebox_override(item)
				"theme_override_constants": overridden = control.has_theme_constant_override(item)
				"theme_override_icons": overridden = control.has_theme_icon_override(item)
			assert_false(overridden, "%s overrides %s" % [control.name, name])


func test_controls_draw_with_the_brass_and_vellum_materials() -> void:
	var equip: Button = _scene.find_child("EquipButton", true, false)
	assert_true(equip.get_theme_stylebox(&"normal") is BvStyleBox)
	var label: Label = _scene.find_child("TitleXL", true, false)
	assert_eq((label.get_theme_font(&"font") as FontVariation).base_font.get_font_name(), "Cinzel")
	assert_eq(label.get_theme_font_size(&"font_size"), 44)


func test_panels_fit_the_1080p_layout() -> void:
	var screen := _scene.get_global_rect()
	assert_eq(screen.size, Vector2(1920, 1080))
	for panel in _scene.find_child("Columns", true, false).get_children():
		assert_true(screen.encloses(panel.get_global_rect()), "%s fits on screen" % panel.name)
		for control in _controls(panel):
			if control.is_visible_in_tree() and not control.get_parent() is ScrollContainer and not _in_scroll(control):
				assert_true(panel.get_global_rect().grow(1).encloses(control.get_global_rect()), "%s fits inside %s" % [control.name, panel.name])


func _in_scroll(node: Node) -> bool:
	while node:
		if node is ScrollContainer:
			return true
		node = node.get_parent()
	return false
