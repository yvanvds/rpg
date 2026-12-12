class_name UiGlyphs
extends RefCounted
## The interface glyphs (design_system/README.md, "Iconography and art"):
## white 24 px line icons in assets/ui/icons/, written by
## tools/build_ui_theme.gd from design_system/components/bundle.js. Tint one
## with a token colour when you show it, e.g.
## [code]rect.self_modulate = UiTokens.ACCENT_TEXT[/code]; a Button tints its
## icon with the theme's icon colours.

const DIR := "res://assets/ui/icons/"


## The names of every glyph, sorted.
static func names() -> PackedStringArray:
	var result := PackedStringArray()
	for file in ResourceLoader.list_directory(DIR):
		if file.get_extension() == "svg":
			result.append(file.get_basename())
	result.sort()
	return result


## The glyph called [param glyph_name] ("close", "chevron-down"…), or null.
static func texture(glyph_name: String) -> Texture2D:
	var path := DIR + glyph_name + ".svg"
	return load(path) if ResourceLoader.exists(path) else null
