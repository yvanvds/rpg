extends GutTest
## No raw values in UI code (CLAUDE.md, "UI"): the UI files listed here use
## the theme and UiTokens, never a colour literal (Color(...), Color8(...),
## Color.RED, Color.html(...), a "#rrggbb" string) or a colour or font-size
## theme override. Color(UiTokens.X, alpha), a token at another opacity, is
## allowed.
##
## Every UI screen that has moved to the Brass & Vellum theme is added to
## [constant UI_FILES].

const UI_FILES: Array[String] = [
	"res://scenes/debug/ui_showcase.tscn",
	"res://scripts/debug/ui_showcase.gd",
	"res://scripts/debug/ui_state_swatch.gd",
	"res://scripts/ui/ui_motion.gd",
	"res://scripts/ui/ui_glyphs.gd",
	"res://scripts/ui/ui_settings.gd",
	"res://scripts/debug/ui_components_page.gd",
	"res://scripts/items/item_rarity.gd",
	"res://scripts/ui/components/bv_divider.gd",
	"res://scripts/ui/components/bv_grid.gd",
	"res://scripts/ui/components/bv_keycap.gd",
	"res://scripts/ui/components/bv_keyhint.gd",
	"res://scripts/ui/components/bv_list.gd",
	"res://scripts/ui/components/bv_list_row.gd",
	"res://scripts/ui/components/bv_menu.gd",
	"res://scripts/ui/components/bv_objective.gd",
	"res://scripts/ui/components/bv_parchment.gd",
	"res://scripts/ui/components/bv_porthole.gd",
	"res://scripts/ui/components/bv_slot.gd",
	"res://scripts/ui/components/bv_tabs.gd",
	"res://scripts/ui/components/bv_thinking.gd",
	"res://scripts/ui/components/bv_toasts.gd",
	"res://scripts/ui/components/bv_tooltip.gd",
	"res://scripts/ui/components/bv_window.gd",
	"res://scenes/ui/components/bv_divider.tscn",
	"res://scenes/ui/components/bv_grid.tscn",
	"res://scenes/ui/components/bv_keycap.tscn",
	"res://scenes/ui/components/bv_keyhint.tscn",
	"res://scenes/ui/components/bv_list.tscn",
	"res://scenes/ui/components/bv_menu.tscn",
	"res://scenes/ui/components/bv_parchment.tscn",
	"res://scenes/ui/components/bv_porthole.tscn",
	"res://scenes/ui/components/bv_slot.tscn",
	"res://scenes/ui/components/bv_tabs.tscn",
	"res://scenes/ui/components/bv_thinking.tscn",
	"res://scenes/ui/components/bv_toasts.tscn",
	"res://scenes/ui/components/bv_tooltip.tscn",
	"res://scenes/ui/components/bv_window.tscn",
	"res://scenes/ui/main_menu.tscn",
	"res://scripts/ui/main_menu.gd",
	"res://scenes/ui/hud.tscn",
	"res://scripts/ui/hud.gd",
	"res://scripts/ui/npc_nameplate.gd",
	"res://scenes/player/player.tscn",
	"res://scripts/player/player.gd",
	"res://scenes/npc/npc.tscn",
	"res://scenes/ui/conversation.tscn",
	"res://scripts/ui/conversation.gd",
	"res://scripts/npc/npc_portrait.gd",
	"res://scenes/ui/inventory_screen.tscn",
	"res://scripts/ui/inventory_screen.gd",
	"res://scenes/ui/recipe_book_screen.tscn",
	"res://scripts/ui/recipe_book_screen.gd",
	"res://scenes/ui/crafting_panel.tscn",
	"res://scripts/ui/crafting_panel.gd",
]
## Every component (scripts/ui/components/, scenes/ui/components/) must be
## in [constant UI_FILES].
const COMPONENT_DIRS: Array[String] = ["res://scripts/ui/components/", "res://scenes/ui/components/"]
const FIXTURES := "res://tests/fixtures/ui_lint/"

const RULES := {
	"colour literal": "\\bColor8?\\s*\\(",
	"engine colour": "\\bColor\\.[A-Za-z_]+",
	"hex colour": "[\"']#[0-9a-fA-F]{3,8}[\"']",
	"colour override": "theme_override_colors/|add_theme_color_override\\s*\\(",
	"font-size override": "theme_override_font_sizes/|add_theme_font_size_override\\s*\\(",
}
## A token at another opacity.
const ALLOWED := "\\bColor\\s*\\(\\s*UiTokens\\."


## The raw values in the file at [param path], as "line N: rule" strings.
static func violations(path: String) -> PackedStringArray:
	var found := PackedStringArray()
	var allowed := RegEx.create_from_string(ALLOWED)
	var rules := {}
	for rule in RULES:
		rules[rule] = RegEx.create_from_string(RULES[rule])
	var lines := FileAccess.get_file_as_string(path).split("\n")
	for i in lines.size():
		var line := lines[i]
		if path.get_extension() == "gd":
			line = _strip_comment(line)
		line = allowed.sub(line, "", true)
		for rule in rules:
			if rules[rule].search(line):
				found.append("line %d: %s" % [i + 1, rule])
	return found


## [param line] without its GDScript comment.
static func _strip_comment(line: String) -> String:
	var quote := ""
	for i in line.length():
		var c := line[i]
		if quote != "":
			if c == "\\":
				continue
			if c == quote:
				quote = ""
		elif c == "\"" or c == "'":
			quote = c
		elif c == "#":
			return line.substr(0, i)
	return line


func test_ui_files_have_no_raw_values() -> void:
	for path in UI_FILES:
		assert_true(FileAccess.file_exists(path), "%s exists" % path)
		assert_eq(violations(path), PackedStringArray(), path)


func test_every_component_file_is_linted() -> void:
	for dir in COMPONENT_DIRS:
		for file in DirAccess.get_files_at(dir):
			if file.get_extension() in ["gd", "tscn"]:
				assert_has(UI_FILES, dir + file, "%s%s is in UI_FILES" % [dir, file])


func test_catches_a_colour_literal() -> void:
	assert_eq(violations(FIXTURES + "raw_color.gd"), PackedStringArray(["line 6: colour literal"]))


func test_catches_a_hex_colour_and_a_colour_override() -> void:
	assert_eq(violations(FIXTURES + "hex_color.gd"), PackedStringArray(["line 6: hex colour", "line 6: colour override"]))


func test_catches_an_engine_colour() -> void:
	assert_eq(violations(FIXTURES + "named_color.gd"), PackedStringArray(["line 6: engine colour"]))


func test_catches_a_font_size_override_in_a_scene() -> void:
	assert_eq(violations(FIXTURES + "font_size_override.tscn"), PackedStringArray(["line 4: font-size override"]))


func test_passes_tokens_and_ignores_comments() -> void:
	assert_eq(violations(FIXTURES + "clean.gd"), PackedStringArray())
