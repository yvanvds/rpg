extends SceneTree
## Builds the Brass & Vellum UI from design_system/tokens.json (docs/DESIGN.md,
## "UI"): scripts/ui/ui_tokens.gd (the UiTokens constants), the default theme
## ui/theme/brass_vellum.tres, and the interface glyphs in assets/ui/icons/
## (from design_system/components/bundle.js). Run it after changing a token,
## then import, and commit what it wrote. From the repo root:
##
##     godot --headless -s tools/build_ui_theme.gd
##     godot --headless --import
##
## The same tokens always give the same files, byte for byte.

const Builder := preload("res://scripts/ui/ui_theme_builder.gd")


func _init() -> void:
	quit(_build())


func _build() -> int:
	var tokens: Dictionary = Builder.load_tokens(Builder.TOKENS_PATH)
	if tokens.is_empty():
		return 1

	if not _write(Builder.TOKENS_SCRIPT_PATH, Builder.tokens_script(tokens)):
		return 1

	var glyphs: Dictionary = Builder.glyphs_from_bundle(FileAccess.get_file_as_string(Builder.BUNDLE_JS_PATH))
	if glyphs.is_empty():
		return 1
	DirAccess.make_dir_recursive_absolute(Builder.ICONS_DIR)
	for name in glyphs:
		if not _write(Builder.ICONS_DIR + name + ".svg", Builder.glyph_svg(glyphs[name])):
			return 1

	DirAccess.make_dir_recursive_absolute(Builder.THEME_PATH.get_base_dir())
	var err: Error = Builder.save_theme(Builder.build_theme(tokens), Builder.THEME_PATH)
	if err != OK:
		push_error("build_ui_theme: can't save %s (%s)" % [Builder.THEME_PATH, error_string(err)])
		return 1
	print("build_ui_theme: wrote %s, %s, %d glyphs" % [Builder.TOKENS_SCRIPT_PATH, Builder.THEME_PATH, glyphs.size()])
	return 0


func _write(path: String, text: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file:
		push_error("build_ui_theme: can't write %s" % path)
		return false
	file.store_string(text)
	return true
