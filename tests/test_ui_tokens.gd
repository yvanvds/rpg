extends GutTest
## UiTokens (scripts/ui/ui_tokens.gd) holds every token of
## design_system/tokens.json with the same value, and is what
## tools/build_ui_theme.gd writes for the tokens as they are now.

const TOKENS_PATH := "res://design_system/tokens.json"

var _data: Dictionary
var _constants: Dictionary


func before_all() -> void:
	_data = JSON.parse_string(FileAccess.get_file_as_string(TOKENS_PATH))
	_constants = load("res://scripts/ui/ui_tokens.gd").get_script_constant_map()


func _constant(token: String) -> Variant:
	return _constants.get(token.to_upper().replace("-", "_"))


## A colour token's value, read here independently of the builder.
func _expected_color(value: String) -> Color:
	while value.begins_with("{"):
		var ref := value.trim_prefix("{").trim_suffix("}")
		for entry in _data.color.tokens:
			if entry.name == ref:
				value = entry.value
	if value.begins_with("rgba("):
		var p := value.trim_prefix("rgba(").trim_suffix(")").split(",")
		return Color(float(p[0]) / 255.0, float(p[1]) / 255.0, float(p[2]) / 255.0, float(p[3]))
	return Color(value)


func test_tokens_file_has_tokens() -> void:
	assert_gt(_data.color.tokens.size(), 40)
	assert_eq(_data.spacing.tokens.size(), 7)


func test_every_colour_token_has_a_constant_with_its_value() -> void:
	for entry in _data.color.tokens:
		var value: Variant = _constant(entry.name)
		assert_true(value is Color, "UiTokens has a colour %s" % entry.name)
		if value is Color:
			assert_true(value.is_equal_approx(_expected_color(entry.value)), "%s is %s (got %s)" % [entry.name, entry.value, value])


func test_references_are_resolved() -> void:
	assert_eq(UiTokens.ACCENT_TEXT, UiTokens.BRASS_300)
	assert_eq(UiTokens.ON_BRASS, UiTokens.BRASS_900)


func test_every_spacing_radius_and_stroke_token_has_a_constant_with_its_value() -> void:
	for group in ["spacing", "radius", "stroke", "layer"]:
		for entry in _data[group].tokens:
			var raw: String = str(entry.value)
			var expected: Variant = float(raw.trim_suffix("%")) / 100.0 if raw.ends_with("%") else int(raw.trim_suffix("px"))
			var value: Variant = _constant(entry.name)
			assert_not_null(value, "UiTokens has %s" % entry.name)
			assert_eq(typeof(value), typeof(expected), "%s has the right type" % entry.name)
			assert_almost_eq(float(value), float(expected), 0.0001, "%s is %s" % [entry.name, raw])


func test_committed_constants_are_up_to_date() -> void:
	var generated := UiThemeBuilder.tokens_script(UiThemeBuilder.load_tokens(TOKENS_PATH))
	assert_eq(generated, FileAccess.get_file_as_string("res://scripts/ui/ui_tokens.gd"),
		"scripts/ui/ui_tokens.gd matches tokens.json; run tools/build_ui_theme.gd")
