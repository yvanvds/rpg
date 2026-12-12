extends GutTest
## tools/build_ui_theme.gd's builder (UiThemeBuilder): the same tokens give
## the same files, the committed files are up to date, and a changed token
## reaches its constant and the theme's styles.

const TOKENS_PATH := "res://design_system/tokens.json"
const TMP_DIR := "user://test_ui_theme_builder/"


func before_each() -> void:
	DirAccess.make_dir_recursive_absolute(TMP_DIR)


func after_all() -> void:
	for file in DirAccess.get_files_at(TMP_DIR):
		DirAccess.remove_absolute(TMP_DIR + file)
	DirAccess.remove_absolute(TMP_DIR)


## Tokens from a copy of tokens.json with [param from] replaced by
## [param to].
func _changed_tokens(from: String, to: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(TOKENS_PATH)
	assert_true(text.contains(from), "tokens.json contains %s" % from)
	var path := TMP_DIR + "tokens.json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text.replace(from, to))
	file.close()
	return UiThemeBuilder.load_tokens(path)


func _saved_text(theme: Theme, path: String) -> String:
	assert_eq(UiThemeBuilder.save_theme(theme, path), OK)
	return FileAccess.get_file_as_string(path)


func test_building_twice_gives_the_same_files() -> void:
	var tokens := UiThemeBuilder.load_tokens(TOKENS_PATH)
	assert_eq(UiThemeBuilder.tokens_script(tokens), UiThemeBuilder.tokens_script(UiThemeBuilder.load_tokens(TOKENS_PATH)))
	var path := TMP_DIR + "theme.tres"
	var first := _saved_text(UiThemeBuilder.build_theme(tokens), path)
	var second := _saved_text(UiThemeBuilder.build_theme(tokens), path)
	assert_gt(first.length(), 1000)
	assert_eq(first, second, "the theme file is byte-identical")


func test_committed_theme_is_up_to_date() -> void:
	var fresh := _saved_text(UiThemeBuilder.build_theme(UiThemeBuilder.load_tokens(TOKENS_PATH)), TMP_DIR + "brass_vellum.tres")
	assert_eq(fresh, FileAccess.get_file_as_string(UiThemeBuilder.THEME_PATH),
		"ui/theme/brass_vellum.tres matches tokens.json; run tools/build_ui_theme.gd")


func test_committed_glyphs_are_up_to_date() -> void:
	var glyphs := UiThemeBuilder.glyphs_from_bundle(FileAccess.get_file_as_string(UiThemeBuilder.BUNDLE_JS_PATH))
	for name in ["close", "check", "chevron-down", "chevron-right", "gear", "quill", "scroll", "map", "bag", "hourglass"]:
		assert_has(glyphs, name, "bundle.js has the %s glyph" % name)
	for name in glyphs:
		assert_eq(FileAccess.get_file_as_string(UiThemeBuilder.ICONS_DIR + name + ".svg"), UiThemeBuilder.glyph_svg(glyphs[name]), "%s.svg is up to date" % name)
	assert_eq(UiGlyphs.names().size(), glyphs.size(), "no other glyphs")


func test_glyphs_keep_the_grid_and_stroke() -> void:
	var svg := FileAccess.get_file_as_string(UiThemeBuilder.ICONS_DIR + "close.svg")
	assert_string_contains(svg, "viewBox=\"0 0 24 24\"")
	assert_string_contains(svg, "stroke-width=\"1.75\"")
	assert_string_contains(svg, "stroke-linecap=\"round\"")
	var texture := UiGlyphs.texture("close")
	assert_not_null(texture)
	assert_eq(texture.get_size(), Vector2(24, 24))


func test_a_changed_colour_reaches_its_constant_and_styles() -> void:
	var tokens := _changed_tokens("\"#e3c27a\"", "\"#ff0000\"")
	var red := Color("#ff0000")
	var script := UiThemeBuilder.tokens_script(tokens)
	assert_string_contains(script, "const BRASS_300 := Color(\"#ff0000\")")
	assert_string_contains(script, "const ACCENT_TEXT := BRASS_300")
	var theme := UiThemeBuilder.build_theme(tokens)
	var normal: BvStyleBox = theme.get_stylebox(&"normal", &"Button")
	assert_eq(normal.fill_top, red, "the brass plate is lit with brass-300")
	assert_eq(theme.get_color(&"font_color", &"IronButton"), red, "iron buttons write in accent-text")
	var selected: BvStyleBox = theme.get_stylebox(&"pressed", &"ListRow")
	assert_eq(selected.diamond_color, red, "the selected-row diamond is brass-300")


func test_a_changed_spacing_reaches_its_constant_and_styles() -> void:
	var tokens := _changed_tokens("\"value\": \"24px\"", "\"value\": \"30px\"")
	assert_string_contains(UiThemeBuilder.tokens_script(tokens), "const SPACE_5 := 30")
	var theme := UiThemeBuilder.build_theme(tokens)
	assert_eq(theme.get_stylebox(&"normal", &"Button").content_margin_left, 30.0)
	var frame: int = tokens.stroke["stroke-frame"]
	assert_eq(theme.get_stylebox(&"panel", &"PanelContainer").content_margin_left, float(frame + 30))


func test_a_changed_type_size_reaches_the_theme() -> void:
	var tokens := _changed_tokens("\"fontSize\": \"44px\"", "\"fontSize\": \"50px\"")
	assert_eq(UiThemeBuilder.build_theme(tokens).get_font_size(&"font_size", &"TitleXL"), 50)


func test_a_broken_reference_is_reported() -> void:
	var tokens := _changed_tokens("\"{brass-300}\"", "\"{brass-301}\"")
	assert_push_error("doesn't resolve")
	assert_eq(tokens, {})


func test_shadow_tokens_are_parsed() -> void:
	var layers := UiThemeBuilder.parse_shadows("0 2px 0 rgba(0, 0, 0, 0.85), inset 0 14px 36px rgba(0, 0, 0, 0.65)")
	assert_eq(layers.size(), 2)
	assert_eq(layers[0].y, 2)
	assert_false(layers[0].inset)
	assert_almost_eq(layers[0].color.a, 0.85, 0.001)
	assert_true(layers[1].inset)
	assert_eq(layers[1].blur, 36)
