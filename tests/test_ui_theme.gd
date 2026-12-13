extends GutTest
## The project's default theme (ui/theme/brass_vellum.tres): set in
## project.godot, with every type style as a Label variation at its token
## size, in the vendored fonts, and every material.

const THEME_PATH := "res://ui/theme/brass_vellum.tres"
const VARIATIONS := {
	"title-xl": "TitleXL", "title-lg": "TitleLG", "title-md": "TitleMD",
	"label": "UiLabel", "body-lg": "BodyLG", "body": "Body",
	"body-sm": "BodySm", "flavor": "Flavor", "caption": "Caption",
}
const FONT_NAMES := {"display": "Cinzel", "body": "EB Garamond"}

var _theme: Theme
var _styles := {}
var _families := {}


func before_all() -> void:
	_theme = load(THEME_PATH)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://design_system/tokens.json"))
	for group in data.type.groups:
		for style in group.styles:
			style.family = group.family
			_styles[style.name] = style


func test_is_the_project_default_theme() -> void:
	assert_eq(ProjectSettings.get_setting("gui/theme/custom"), THEME_PATH)
	assert_eq(ThemeDB.get_project_theme(), _theme)


func test_every_type_style_is_a_label_variation_with_its_token_size() -> void:
	for style_name in VARIATIONS:
		var type: StringName = VARIATIONS[style_name]
		assert_eq(_theme.get_type_variation_base(type), &"Label", "%s is a Label variation" % type)
		assert_eq(_theme.get_font_size(&"font_size", type), int(str(_styles[style_name].fontSize).trim_suffix("px")), "%s size" % type)


func test_every_type_style_uses_its_vendored_font_and_weight() -> void:
	var wght := TextServerManager.get_primary_interface().name_to_tag("wght")
	for style_name in VARIATIONS:
		var type: StringName = VARIATIONS[style_name]
		var font := _theme.get_font(&"font", type) as FontVariation
		assert_not_null(font, "%s has a font variation" % type)
		var file := font.base_font as FontFile
		assert_true(file.resource_path.begins_with("res://assets/fonts/"), "%s uses a vendored font" % type)
		assert_eq(file.get_font_name(), FONT_NAMES[_styles[style_name].family], "%s family" % type)
		assert_eq(font.variation_opentype.get(wght), int(_styles[style_name].fontWeight), "%s weight" % type)
		var italic: bool = _styles[style_name].get("fontStyle", "") == "italic"
		assert_eq(file.font_style & TextServer.FONT_ITALIC != 0, italic, "%s italic" % type)


func test_type_styles_keep_their_line_height() -> void:
	for style_name in VARIATIONS:
		var type: StringName = VARIATIONS[style_name]
		var size := _theme.get_font_size(&"font_size", type)
		var height := _theme.get_font(&"font", type).get_height(size) + _theme.get_constant(&"line_spacing", type)
		assert_almost_eq(height, float(str(_styles[style_name].lineHeight).trim_suffix("px")), 1.0, "%s line height" % type)


func test_fonts_are_bundled_and_load_offline() -> void:
	for path in ["res://assets/fonts/Cinzel-Variable.ttf", "res://assets/fonts/EBGaramond-Variable.ttf", "res://assets/fonts/EBGaramond-Italic-Variable.ttf"]:
		var font: FontFile = load(path)
		assert_gt(font.data.size(), 10000, "%s holds its font data" % path)
	var credits := FileAccess.get_file_as_string("res://CREDITS.md")
	for name in ["Cinzel", "EB Garamond"]:
		assert_string_contains(credits, name)
	assert_string_contains(credits, "OFL")


func test_body_text_uses_lining_tabular_figures() -> void:
	var ts := TextServerManager.get_primary_interface()
	var body := _theme.get_font(&"font", &"Body") as FontVariation
	assert_eq(body.opentype_features.get(ts.name_to_tag("lnum")), 1)
	assert_eq(body.opentype_features.get(ts.name_to_tag("tnum")), 1)
	assert_eq(_theme.default_font, body, "body is the default font")


func test_buttons_have_every_state_and_variant() -> void:
	for type in [&"Button", &"IronButton", &"GhostButton", &"ListRow"]:
		for state in [&"normal", &"hover", &"pressed", &"disabled", &"focus"]:
			assert_true(_theme.has_stylebox(state, type), "%s has a %s style" % [type, state])
	var normal: BvStyleBox = _theme.get_stylebox(&"normal", &"Button")
	var pressed: BvStyleBox = _theme.get_stylebox(&"pressed", &"Button")
	assert_eq(normal.fill_top, UiTokens.BRASS_300, "lit from above")
	assert_eq(normal.fill_bottom, UiTokens.BRASS_500)
	assert_gt(pressed.offset_y, 0, "a pressed plate moves down")
	assert_eq(pressed.lip_height, 0, "and loses its lip")
	assert_gt(pressed.inset_size, 0, "its bevel turns into an inset shadow")
	var focus: StyleBoxFlat = _theme.get_stylebox(&"focus", &"Button")
	assert_eq(focus.border_color, UiTokens.AETHER_400)
	assert_eq(focus.border_width_top, 2)
	assert_eq(focus.expand_margin_top, 4.0, "2 px ring, 2 px away")


func test_disabled_plate_is_desaturated_and_darker() -> void:
	var normal: BvStyleBox = _theme.get_stylebox(&"normal", &"Button")
	var disabled: BvStyleBox = _theme.get_stylebox(&"disabled", &"Button")
	assert_lt(disabled.fill_top.s, normal.fill_top.s)
	assert_lt(disabled.fill_top.v, normal.fill_top.v)


func test_materials() -> void:
	var panel: BvStyleBox = _theme.get_stylebox(&"panel", &"PanelContainer")
	assert_eq(panel.border_width, UiTokens.STROKE_FRAME, "panels have a brass frame")
	assert_eq(panel.fill_bottom, UiTokens.SURFACE_100, "on dark wood")
	assert_not_null(panel.grain_wood, "with wood grain")
	assert_gt(panel.shadow_blur, 0, "and a drop shadow")
	for type in [&"LineEdit", &"TextEdit"]:
		var well: BvStyleBox = _theme.get_stylebox(&"normal", type)
		assert_eq(well.fill_top, UiTokens.SURFACE_WELL, "%s is a well" % type)
		assert_gt(well.inset_size, 0, "%s has an inset shadow" % type)
	var row_hover: BvStyleBox = _theme.get_stylebox(&"hover", &"ListRow")
	assert_eq(row_hover.fill_top, UiTokens.SURFACE_300)
	var row_selected: BvStyleBox = _theme.get_stylebox(&"pressed", &"ListRow")
	assert_eq(row_selected.diamond_color, UiTokens.BRASS_300, "a selected row has a brass diamond")
	assert_eq(row_selected.border_width, 0, "not a coloured border")
	assert_true(_theme.has_stylebox(&"panel", &"TooltipPanel"))
	assert_true(_theme.has_stylebox(&"grabber", &"VScrollBar"))


func test_every_component_variation_is_in_the_theme() -> void:
	for entry in UiThemeBuilder.COMPONENT_TYPES:
		assert_eq(_theme.get_type_variation_base(entry[1]), entry[2], "%s is a %s variation" % [entry[1], entry[2]])


func test_component_materials_follow_the_tokens() -> void:
	var bar: BvStyleBox = _theme.get_stylebox(&"panel", &"WindowTitleBar")
	assert_eq(bar.fill_top, UiTokens.IRON_500, "an iron title bar")
	assert_gt(bar.rivet_size, 0, "with rivets")
	assert_eq(_theme.get_color(&"font_color", &"WindowTitle"), UiTokens.ACCENT_TEXT)
	assert_eq(_theme.get_constant(&"margin_left", &"WindowBody"), UiTokens.SPACE_5)
	var knob: BvStyleBox = _theme.get_stylebox(&"normal", &"CloseKnob")
	assert_gt(knob.radial_colors.size(), 0, "a round brass knob")
	assert_eq((_theme.get_stylebox(&"focus", &"CloseKnob") as StyleBoxFlat).border_color, UiTokens.AETHER_400)
	var page: BvStyleBox = _theme.get_stylebox(&"panel", &"Parchment")
	assert_eq(page.radial_colors[0], UiTokens.VELLUM_100)
	assert_eq(page.corner_radius, UiTokens.RADIUS_0, "vellum is cut, not cast")
	var rarities := {"Uncommon": UiTokens.RARITY_UNCOMMON, "Rare": UiTokens.RARITY_RARE, "Epic": UiTokens.RARITY_EPIC, "Legendary": UiTokens.RARITY_LEGENDARY}
	for rarity in rarities:
		var colour: Color = rarities[rarity]
		assert_eq(_theme.get_color(&"font_color", StringName("ItemName" + rarity)), colour, "%s names" % rarity)
		assert_eq((_theme.get_stylebox(&"normal", StringName("Slot" + rarity)) as BvStyleBox).border_color, colour, "%s slot edges" % rarity)
	assert_eq(_theme.get_color(&"font_color", &"StatUp"), UiTokens.SUCCESS_TEXT)
	assert_eq(_theme.get_color(&"font_color", &"StatDown"), UiTokens.DANGER_TEXT)
	var card: BvStyleBox = _theme.get_stylebox(&"panel", &"TooltipCard")
	assert_eq(card.bracket_top_color, UiTokens.BRASS_300, "brass corner brackets")
	for type in [&"Slot", &"ListItem", &"MenuItem", &"Tab", &"TabSelected", &"CloseKnob"]:
		assert_true(_theme.has_stylebox(&"focus", type), "%s has a focus ring" % type)


func test_dialogue_materials_follow_the_tokens() -> void:
	var panel: BvStyleBox = _theme.get_stylebox(&"panel", &"Dialogue")
	assert_eq(panel.corner_radius, UiTokens.RADIUS_3, "the dialogue box has the large corners")
	assert_eq(panel.border_width, UiTokens.STROKE_FRAME, "and the brass frame")
	var plate: BvStyleBox = _theme.get_stylebox(&"panel", &"Nameplate")
	assert_eq([plate.fill_top, plate.fill_bottom], [UiTokens.BRASS_300, UiTokens.BRASS_500], "a brass nameplate")
	assert_eq(_theme.get_color(&"font_color", &"NameplateName"), UiTokens.ON_BRASS)
	assert_eq(_theme.get_color(&"font_color", &"NameplateRole"), UiTokens.ON_BRASS)
	assert_eq(_theme.get_font_size(&"font_size", &"NameplateRole"), UiThemeBuilder.NAMEPLATE_ROLE_SIZE)
	for type in [&"SmallButton", &"SmallIronButton"]:
		var button := Button.new()
		button.theme_type_variation = type
		button.text = "SPEAK"
		add_child_autofree(button)
		assert_almost_eq(button.get_combined_minimum_size().y, float(UiThemeBuilder.BUTTON_SM_HEIGHT), 1.0, "%s is 32 px high" % type)
		assert_eq(button.get_theme_font_size(&"font_size"), UiThemeBuilder.BUTTON_SM_FONT_SIZE)
	assert_eq((_theme.get_stylebox(&"normal", &"SmallIronButton") as BvStyleBox).fill_top, UiTokens.IRON_500)
	assert_eq(_theme.get_type_variation_base(&"SmallIronButton"), &"IronButton")
	assert_eq((_theme.get_stylebox(&"panel", &"ThinkingDot") as StyleBoxFlat).bg_color, UiTokens.ACCENT_TEXT)
