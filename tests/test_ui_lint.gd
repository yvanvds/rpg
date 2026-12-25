extends GutTest
## No raw values in UI code (CLAUDE.md, "UI"): every UI file uses the theme
## and UiTokens, never a colour literal (Color(...), Color8(...), Color.RED,
## Color.html(...), a "#rrggbb" string) or a colour or font-size theme
## override. Color(UiTokens.X, alpha), a token at another opacity, is
## allowed.
##
## The lint scans every script and scene under [constant SCAN_DIRS] (new UI
## files are covered by being there), plus the UI files that live elsewhere
## ([constant EXTRA_FILES]), less the [constant EXCEPTIONS].

## Scanned recursively for .gd and .tscn files.
const SCAN_DIRS: Array[String] = [
	"res://scenes/ui/",
	"res://scripts/ui/",
	"res://scenes/debug/",
	"res://scripts/debug/",
]
## UI files outside [constant SCAN_DIRS].
const EXTRA_FILES: Array[String] = [
	# The HUD's host and the NPC nameplate (#28).
	"res://scenes/player/player.tscn",
	"res://scripts/player/player.gd",
	"res://scenes/npc/npc.tscn",
	# The Dialogue's portrait (#29).
	"res://scripts/npc/npc_portrait.gd",
	# Rarity colours come from the tokens.
	"res://scripts/items/item_rarity.gd",
]
## Files under [constant SCAN_DIRS] that may hold raw values. Each says why.
const EXCEPTIONS: Array[String] = [
	# The theme machinery, where the tokens become colours: the generated
	# token constants (never hand-edited), the theme builder that writes
	# them and the theme, and the StyleBox it fills (its colours default to
	# transparent until the builder sets them).
	"res://scripts/ui/ui_tokens.gd",
	"res://scripts/ui/ui_theme_builder.gd",
	"res://scripts/ui/bv_style_box.gd",
	# Debug tools that are not game UI. The asset showcase and the player
	# test scene are 3D stages whose ground and wall materials have albedo
	# colours.
	"res://scenes/debug/asset_showcase.tscn",
	"res://scenes/debug/player_test.tscn",
	# The trial of a smoother light (#284) is one too: its people's skin, eyes and
	# hair, and its lamp's light.
	"res://scripts/debug/light_trial.gd",
	# The NPC chat debug tool (#9) predates the design system: a plain
	# backdrop and a spinner of its own.
	"res://scenes/debug/npc_chat_debug.tscn",
	"res://scripts/debug/spinner.gd",
]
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


## A file the scan test writes under scripts/ui/, and removes again.
const PROBE := "res://scripts/ui/zz_ui_lint_probe.gd"


## The files the lint covers: the .gd and .tscn files under
## [param dirs] (recursively) and [param extra], less [param exceptions].
static func ui_files(dirs := SCAN_DIRS, extra := EXTRA_FILES, exceptions := EXCEPTIONS) -> Array[String]:
	var found: Array[String] = []
	for dir in dirs:
		_collect(dir, found)
	for path in extra:
		if not found.has(path):
			found.append(path)
	var result: Array[String] = []
	result.assign(found.filter(func(path: String) -> bool: return not exceptions.has(path)))
	return result


static func _collect(dir: String, found: Array[String]) -> void:
	for file in DirAccess.get_files_at(dir):
		if file.get_extension() in ["gd", "tscn"]:
			found.append(dir + file)
	for sub in DirAccess.get_directories_at(dir):
		_collect(dir + sub + "/", found)


## Every file the lint covers with its raw values, as "path: line N: rule".
static func scan(files: Array[String]) -> PackedStringArray:
	var found := PackedStringArray()
	for path in files:
		for violation in violations(path):
			found.append("%s: %s" % [path, violation])
	return found


func after_each() -> void:
	if FileAccess.file_exists(PROBE):
		DirAccess.remove_absolute(PROBE)


func test_ui_files_have_no_raw_values() -> void:
	var files := ui_files()
	for path in EXTRA_FILES + EXCEPTIONS:
		assert_true(FileAccess.file_exists(path), "%s exists" % path)
	assert_eq(scan(files), PackedStringArray())


func test_the_scan_covers_every_ui_script_and_scene() -> void:
	var files := ui_files()
	for path in ["res://scenes/ui/quest_log_screen.tscn", "res://scripts/ui/quest_log_screen.gd",
			"res://scenes/ui/hud.tscn", "res://scripts/ui/npc_nameplate.gd", "res://scripts/ui/components/bv_parchment.gd",
			"res://scenes/ui/components/bv_tabs.tscn", "res://scenes/debug/ui_showcase.tscn", "res://scenes/player/player.tscn",
			"res://scenes/ui/character_creator.tscn", "res://scripts/ui/character_creator.gd"]:
		assert_has(files, path)
	for dir in ["res://scenes/ui/", "res://scripts/ui/", "res://scripts/ui/components/", "res://scenes/ui/components/"]:
		for file in DirAccess.get_files_at(dir):
			if file.get_extension() in ["gd", "tscn"] and not EXCEPTIONS.has(dir + file):
				assert_has(files, dir + file)
	for path in EXCEPTIONS:
		assert_does_not_have(files, path)


func test_a_new_ui_file_with_a_raw_colour_fails_the_scan() -> void:
	var file := FileAccess.open(PROBE, FileAccess.WRITE)
	file.store_string(FileAccess.get_file_as_string(FIXTURES + "raw_color.gd"))
	file.close()
	var files := ui_files()
	assert_has(files, PROBE, "a new file under scripts/ui/ is scanned without being listed")
	assert_eq(scan(files), PackedStringArray([PROBE + ": line 6: colour literal"]))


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
