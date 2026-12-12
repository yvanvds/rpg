class_name UiThemeBuilder
extends RefCounted
## Builds the Brass & Vellum UI from design_system/tokens.json (docs/DESIGN.md,
## "UI"): the UiTokens constants script, the project's default Theme and the
## interface glyph SVGs. tools/build_ui_theme.gd runs it and writes the
## results; tests run it on altered copies of the tokens.
##
## The tokens are the source of truth. The material recipes here (which
## token goes on which layer, the grain sizes, the button lip) follow
## design_system/components/bundle.css; every colour, size and shadow they use
## comes from the tokens.

const BvStyleBoxScript := preload("res://scripts/ui/bv_style_box.gd")

const TOKENS_PATH := "res://design_system/tokens.json"
const BUNDLE_JS_PATH := "res://design_system/components/bundle.js"
const TOKENS_SCRIPT_PATH := "res://scripts/ui/ui_tokens.gd"
const THEME_PATH := "res://ui/theme/brass_vellum.tres"
const ICONS_DIR := "res://assets/ui/icons/"

## The vendored font files, by the first family name of a token font stack.
const FONT_FILES := {
	"Cinzel": {"normal": "res://assets/fonts/Cinzel-Variable.ttf"},
	"EB Garamond": {
		"normal": "res://assets/fonts/EBGaramond-Variable.ttf",
		"italic": "res://assets/fonts/EBGaramond-Italic-Variable.ttf",
	},
}

## Theme type variation (of Label) for each type style token.
const STYLE_VARIATIONS := {
	"title-xl": &"TitleXL",
	"title-lg": &"TitleLG",
	"title-md": &"TitleMD",
	"label": &"UiLabel",
	"body-lg": &"BodyLG",
	"body": &"Body",
	"body-sm": &"BodySm",
	"flavor": &"Flavor",
	"caption": &"Caption",
}

## Text colour token of each type style. The design system's type classes
## carry no colour of their own; these follow its README ("Colour").
const STYLE_COLORS := {
	"title-xl": "ink",
	"title-lg": "ink",
	"title-md": "ink",
	"label": "ink-muted",
	"body-lg": "ink",
	"body": "ink",
	"body-sm": "ink",
	"flavor": "ink-muted",
	"caption": "ink-muted",
}

## Button variations besides the default brass plate.
const IRON_BUTTON := &"IronButton"
const GHOST_BUTTON := &"GhostButton"
## A selectable list row (a toggle Button): hover wash, brass diamond when
## selected.
const LIST_ROW := &"ListRow"
## A recessed well (PanelContainer): slots and other things that hold items.
const WELL := &"Well"
## A VBoxContainer of list rows, a hairline apart.
const LIST_COLUMN := &"ListColumn"

## bundle.css --bv-grain: fine noise, 180 px tiles, at 8 % opacity. The
## SVG turbulence there is noisy in its alpha too, which halves its
## strength; the opaque noise here is drawn at half the opacity to match.
const GRAIN_SIZE := 180
const GRAIN_OPACITY := 0.08 * 0.5
## bundle.css --bv-grain-wood: long streaks (base frequency 0.004 across,
## 0.16 down), at 7 % opacity (halved, as above). The noise is drawn narrow
## and stretched across.
const WOOD_SIZE := Vector2i(16, 240)
const WOOD_STRETCH := Vector2(40, 1)
const WOOD_OPACITY := 0.07 * 0.5
## bundle.css --bv-brass-frame: the 145° frame gradient, as colour tokens
## and offsets.
const FRAME_STOPS := [["brass-100", 0.0], ["brass-500", 0.22], ["brass-700", 0.5], ["brass-300", 0.78], ["brass-700", 1.0]]
## bundle.css .bv-panel: the inner vignette (inset 0 0 28px rgba(0,0,0,.55)).
const PANEL_VIGNETTE_SIZE := 28
const PANEL_VIGNETTE_ALPHA := 0.55
## bundle.css .bv-panel body: surface-200 to surface-100 by 45 %.
const PANEL_FILL_SPLIT := 0.45
## bundle.css .bv-btn: the hard lip under a plate and its soft shadow.
const BUTTON_LIP := 2
const BUTTON_SHADOW_OFFSET := 4
const BUTTON_SHADOW_BLUR := 10
const BUTTON_SHADOW_ALPHA := 0.5
const BUTTON_MIN_HEIGHT := 40
## How far a pressed plate moves down, and its inset shadow
## (inset 0 2px 5px rgba(0,0,0,.4)).
const BUTTON_PRESS := 2
const BUTTON_PRESS_INSET := 7
const BUTTON_PRESS_ALPHA := 0.4
## .bv-btn--iron's own top highlight.
const IRON_BEVEL_ALPHA := 0.14
## :hover brightness(1.08); :disabled grayscale(0.85) brightness(0.65).
const HOVER_BRIGHTNESS := 1.08
const DISABLED_GRAYSCALE := 0.85
const DISABLED_BRIGHTNESS := 0.65
## .bv-btn--ghost:hover wash and .bv-list__item selected wash (brass-300 at
## these alphas).
const GHOST_HOVER_ALPHA := 0.08
const ROW_WASH_ALPHAS := [0.16, 0.02]
## The focus ring: 2 px, 2 px away from the box.
const FOCUS_WIDTH := 2
const FOCUS_OFFSET := 2
## Selected-row diamond: 8 px, 10 px from the left edge.
const DIAMOND_SIZE := 8
const DIAMOND_X := 10
const ROW_MIN_HEIGHT := 48
## Text selection in inputs (brass-300 at this alpha).
const SELECTION_ALPHA := 0.3
## Scroll bar track and grabber thickness.
const SCROLL_THICKNESS := 10


# ---------------------------------------------------------------- Tokens

## Reads a tokens file. Returns {} (and reports why) when it can't be read
## or a reference doesn't resolve. Otherwise:
## [code]colors[/code] name → Color, [code]color_values[/code] name → the
## raw value, [code]usage[/code] name → usage text, [code]spacing[/code],
## [code]radius[/code], [code]stroke[/code], [code]layer[/code] name → int
## pixels (a radius in % is a float fraction), [code]shadows[/code] name →
## Array of layers, [code]families[/code] family → first font name and
## [code]styles[/code] name → {family, size, line_height, weight,
## letter_spacing (em), italic}.
static func load_tokens(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary:
		push_error("UiThemeBuilder: can't read tokens from %s" % path)
		return {}
	var tokens := {
		"colors": {}, "color_values": {}, "usage": {},
		"spacing": {}, "radius": {}, "stroke": {}, "layer": {},
		"shadows": {}, "families": {}, "styles": {},
	}
	for entry in data.get("color", {}).get("tokens", []):
		tokens.color_values[entry.name] = str(entry.value)
		tokens.usage[entry.name] = str(entry.get("usage", ""))
	for name in tokens.color_values:
		var color: Variant = _resolve_color(name, tokens.color_values, [])
		if color == null:
			return {}
		tokens.colors[name] = color
	for group in ["spacing", "radius", "stroke", "layer"]:
		for entry in data.get(group, {}).get("tokens", []):
			tokens[group][entry.name] = parse_length(str(entry.value))
			tokens.usage[entry.name] = str(entry.get("usage", ""))
	for entry in data.get("shadow", {}).get("tokens", []):
		tokens.shadows[entry.name] = parse_shadows(str(entry.value), tokens.colors)
		tokens.usage[entry.name] = str(entry.get("usage", ""))
	var families: Dictionary = data.get("type", {}).get("families", {})
	for family in families:
		tokens.families[family] = str(families[family]).split(",")[0].strip_edges().trim_prefix("\"").trim_suffix("\"")
	for group in data.get("type", {}).get("groups", []):
		for style in group.get("styles", []):
			tokens.styles[style.name] = {
				"family": str(group.family),
				"size": parse_length(str(style.fontSize)),
				"line_height": parse_length(str(style.lineHeight)),
				"weight": int(style.get("fontWeight", 400)),
				"letter_spacing": float(str(style.get("letterSpacing", "0em")).trim_suffix("em")),
				"italic": str(style.get("fontStyle", "normal")) == "italic",
			}
			tokens.usage[style.name] = str(style.get("usage", ""))
	return tokens


static func _resolve_color(name: String, values: Dictionary, seen: Array) -> Variant:
	if name in seen or not values.has(name):
		push_error("UiThemeBuilder: colour token reference {%s} doesn't resolve" % name)
		return null
	var value: String = values[name]
	if value.begins_with("{") and value.ends_with("}"):
		return _resolve_color(value.substr(1, value.length() - 2), values, seen + [name])
	var color: Variant = parse_color(value)
	if color == null:
		push_error("UiThemeBuilder: can't read colour %s = %s" % [name, value])
	return color


## A CSS colour: #rgb, #rrggbb, #rrggbbaa, rgb() or rgba(). Null when it is
## none of those.
static func parse_color(value: String) -> Variant:
	value = value.strip_edges()
	if value.begins_with("#") and Color.html_is_valid(value):
		return Color.html(value)
	if value.begins_with("rgb"):
		var inner := value.get_slice("(", 1).get_slice(")", 0)
		var parts := inner.split(",")
		if parts.size() < 3:
			return null
		var alpha := float(parts[3]) if parts.size() > 3 else 1.0
		return Color(float(parts[0]) / 255.0, float(parts[1]) / 255.0, float(parts[2]) / 255.0, alpha)
	return null


## A CSS length: "4px" → 4, "0" → 0, "50%" → 0.5, a bare number → int.
static func parse_length(value: String) -> Variant:
	value = value.strip_edges()
	if value.ends_with("%"):
		return float(value.trim_suffix("%")) / 100.0
	return int(round(float(value.trim_suffix("px"))))


## A CSS box-shadow list: each layer is {inset, x, y, blur, spread, color}.
static func parse_shadows(value: String, colors: Dictionary = {}) -> Array:
	var layers := []
	for part in _split_top_level(value, ","):
		var words := _split_top_level(part.strip_edges(), " ")
		var layer := {"inset": false, "x": 0, "y": 0, "blur": 0, "spread": 0, "color": Color(0, 0, 0, 0)}
		var lengths := []
		for word in words:
			if word == "":
				continue
			if word == "inset":
				layer.inset = true
			elif word.begins_with("rgb") or word.begins_with("#"):
				layer.color = parse_color(word)
			elif word.begins_with("var(--"):
				layer.color = colors.get(word.trim_prefix("var(--").trim_suffix(")"), Color(0, 0, 0, 0))
			else:
				lengths.append(parse_length(word))
		for i in mini(lengths.size(), 4):
			layer[["x", "y", "blur", "spread"][i]] = lengths[i]
		layers.append(layer)
	return layers


static func _split_top_level(text: String, separator: String) -> PackedStringArray:
	var parts := PackedStringArray()
	var depth := 0
	var current := ""
	for c in text:
		if c == "(":
			depth += 1
		elif c == ")":
			depth -= 1
		if c == separator and depth == 0:
			parts.append(current)
			current = ""
		else:
			current += c
	parts.append(current)
	return parts


## The constant name of a token: "surface-well" → "SURFACE_WELL".
static func constant_name(token: String) -> String:
	return token.to_upper().replace("-", "_")


# ---------------------------------------------------------------- UiTokens

## The source of scripts/ui/ui_tokens.gd for [param tokens].
static func tokens_script(tokens: Dictionary) -> String:
	var lines := PackedStringArray([
		"# @generated by tools/build_ui_theme.gd from design_system/tokens.json. Do not edit:",
		"# change the tokens and run the tool (docs/DESIGN.md, \"UI\").",
		"class_name UiTokens",
		"extends RefCounted",
		"## The Brass & Vellum design tokens as constants, named after the tokens",
		"## (surface-100 → SURFACE_100). UI code uses these, or the theme, and",
		"## never writes a colour or size of its own.",
	])
	lines.append("")
	lines.append("# Colour")
	for name in tokens.colors:
		_doc(lines, tokens.usage.get(name, ""))
		var raw: String = tokens.color_values[name]
		var value := ""
		if raw.begins_with("{"):
			value = constant_name(raw.substr(1, raw.length() - 2))
		elif raw.begins_with("#"):
			value = "Color(\"%s\")" % raw
		else:
			var parts := raw.get_slice("(", 1).get_slice(")", 0).split(",")
			var alpha := parts[3].strip_edges() if parts.size() > 3 else "1.0"
			value = "Color(%s.0 / 255.0, %s.0 / 255.0, %s.0 / 255.0, %s)" % [parts[0].strip_edges(), parts[1].strip_edges(), parts[2].strip_edges(), alpha]
		lines.append("const %s := %s" % [constant_name(name), value])
	for group in [["spacing", "Spacing, in pixels"], ["radius", "Radius, in pixels; a percentage is a fraction of the box"], ["stroke", "Stroke, in pixels"], ["layer", "Layer (z order)"]]:
		lines.append("")
		lines.append("# %s" % group[1])
		for name in tokens[group[0]]:
			_doc(lines, tokens.usage.get(name, ""))
			var v: Variant = tokens[group[0]][name]
			lines.append("const %s := %s" % [constant_name(name), _float_text(v) if v is float else str(v)])
	lines.append("")
	lines.append("# Type styles: the theme type variation (of Label) for each")
	for name in tokens.styles:
		if not STYLE_VARIATIONS.has(name):
			continue
		_doc(lines, tokens.usage.get(name, ""))
		lines.append("const TYPE_%s := &\"%s\"" % [String(STYLE_VARIATIONS[name]).to_snake_case().to_upper(), STYLE_VARIATIONS[name]])
	lines.append("")
	lines.append("# Component variations")
	lines.append("## A secondary action: iron plate, lit-brass text.")
	lines.append("const TYPE_IRON_BUTTON := &\"%s\"" % IRON_BUTTON)
	lines.append("## The lightest action: no plate.")
	lines.append("const TYPE_GHOST_BUTTON := &\"%s\"" % GHOST_BUTTON)
	lines.append("## A selectable list row (a toggle Button).")
	lines.append("const TYPE_LIST_ROW := &\"%s\"" % LIST_ROW)
	lines.append("## A recessed well (PanelContainer) for slots.")
	lines.append("const TYPE_WELL := &\"%s\"" % WELL)
	lines.append("## A VBoxContainer of list rows, a hairline apart.")
	lines.append("const TYPE_LIST_COLUMN := &\"%s\"" % LIST_COLUMN)
	return "\n".join(lines) + "\n"


static func _doc(lines: PackedStringArray, usage: String) -> void:
	if usage != "":
		lines.append("## %s" % usage)


static func _float_text(v: float) -> String:
	var s := str(v)
	return s if "." in s or "e" in s else s + ".0"


# ---------------------------------------------------------------- Glyphs

## The interface glyphs in a bundle.js text: name → SVG path markup.
static func glyphs_from_bundle(js: String) -> Dictionary:
	var glyphs := {}
	var start := js.find("var glyphs = {")
	var end := js.find("};", start)
	if start < 0 or end < 0:
		push_error("UiThemeBuilder: no glyphs in bundle.js")
		return glyphs
	var regex := RegEx.create_from_string("^\\s*\"?([a-z0-9-]+)\"?\\s*:\\s*'([^']*)'")
	for line in js.substr(start, end - start).split("\n"):
		var m := regex.search(line)
		if m:
			glyphs[m.get_string(1)] = m.get_string(2)
	return glyphs


## A glyph as a standalone SVG: the 24 px grid, 1.75 px round stroke, drawn
## white so it can be tinted with a token colour at run time.
static func glyph_svg(markup: String) -> String:
	return "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"24\" height=\"24\" viewBox=\"0 0 24 24\" fill=\"none\" stroke=\"#ffffff\" stroke-width=\"1.75\" stroke-linecap=\"round\" stroke-linejoin=\"round\">%s</svg>\n" % markup


# ---------------------------------------------------------------- Theme

## The Theme for [param tokens].
static func build_theme(tokens: Dictionary) -> Theme:
	return _ThemeBuild.new(tokens).build()


## Saves [param theme] at [param path] with stable resource ids, so the same
## tokens always give the same file.
static func save_theme(theme: Theme, path: String) -> Error:
	for font_path in _font_paths():
		var font: Resource = load(font_path)
		font.set_id_for_path(path, font_path.get_file().get_basename().to_snake_case())
	var script: Resource = BvStyleBoxScript
	script.set_id_for_path(path, "bv_style_box")
	return ResourceSaver.save(theme, path)


static func _font_paths() -> PackedStringArray:
	var paths := PackedStringArray()
	for family in FONT_FILES:
		for style in FONT_FILES[family]:
			paths.append(FONT_FILES[family][style])
	return paths


## One theme build: the tokens and the resources made so far.
class _ThemeBuild:
	var t: Dictionary
	var theme := Theme.new()
	var _fonts := {}
	var _grain: Texture2D
	var _wood: Texture2D
	var _focus: StyleBoxFlat
	var _empty_tex: Texture2D

	func _init(tokens: Dictionary) -> void:
		t = tokens

	func build() -> Theme:
		_grain = _noise_texture("grain", Vector2i(GRAIN_SIZE, GRAIN_SIZE), 0.6, 3)
		_wood = _noise_texture("grain_wood", WOOD_SIZE, 0.16, 2)
		_labels()
		_panels()
		_buttons()
		_inputs()
		_lists()
		_scroll_bars()
		_tooltips()
		_separators()
		_containers()
		return theme

	# ------------------------------------------------------------ helpers

	func c(name: String) -> Color:
		return t.colors[name]

	func space(n: int) -> int:
		return t.spacing["space-%d" % n]

	func radius(n: int) -> int:
		return t.radius["radius-%d" % n]

	func stroke(name: String) -> int:
		return t.stroke["stroke-" + name]

	func shadow(name: String) -> Array:
		return t.shadows.get(name, [])

	func _id(res: Resource, id: String) -> Resource:
		res.resource_scene_unique_id = id
		return res

	func _noise_texture(id: String, size: Vector2i, frequency: float, octaves: int) -> Texture2D:
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_PERLIN
		noise.seed = 1
		noise.frequency = frequency
		noise.fractal_octaves = octaves
		_id(noise, id + "_noise")
		var tex := NoiseTexture2D.new()
		tex.width = size.x
		tex.height = size.y
		tex.seamless = true
		tex.noise = noise
		return _id(tex, id)

	## The font for a type style, with its weight and tracking.
	func style_font(style_name: String) -> FontVariation:
		if _fonts.has(style_name):
			return _fonts[style_name]
		var style: Dictionary = t.styles[style_name]
		var family: String = t.families.get(style.family, "")
		var files: Dictionary = FONT_FILES.get(family, FONT_FILES["EB Garamond"])
		var file: FontFile = load(files.get("italic" if style.italic else "normal", files.normal))
		var ts := TextServerManager.get_primary_interface()
		var fv := FontVariation.new()
		fv.base_font = file
		fv.variation_opentype = {ts.name_to_tag("wght"): style.weight}
		fv.spacing_glyph = int(round(style.letter_spacing * style.size))
		var features := {}
		var supported := file.get_supported_feature_list()
		for feature in ["lnum", "tnum"]:
			if supported.has(ts.name_to_tag(feature)):
				features[ts.name_to_tag(feature)] = 1
		fv.opentype_features = features
		_fonts[style_name] = _id(fv, "font_" + style_name.replace("-", "_"))
		return fv

	## Extra space between lines so a style's lines are its token line
	## height apart.
	func line_spacing(style_name: String) -> int:
		var style: Dictionary = t.styles[style_name]
		return style.line_height - int(round(style_font(style_name).get_height(style.size)))

	func _text_style(type: StringName, style_name: String, color_name: String) -> void:
		theme.set_font(&"font", type, style_font(style_name))
		theme.set_font_size(&"font_size", type, t.styles[style_name].size)
		theme.set_color(&"font_color", type, c(color_name))
		theme.set_constant(&"line_spacing", type, line_spacing(style_name))

	func _margins(sb: StyleBox, h: int, v: int, top_shift := 0) -> StyleBox:
		sb.content_margin_left = h
		sb.content_margin_right = h
		sb.content_margin_top = v + top_shift
		sb.content_margin_bottom = v - top_shift
		return sb

	func _flat(id: String, color: Color) -> StyleBoxFlat:
		var sb := StyleBoxFlat.new()
		sb.bg_color = color
		return _id(sb, id)

	func _bv(id: String) -> BvStyleBox:
		return _id(BvStyleBoxScript.new(), id)

	func _grained(sb: BvStyleBox, wood := false) -> BvStyleBox:
		sb.grain = _grain
		sb.grain_opacity = GRAIN_OPACITY
		if wood:
			sb.grain_wood = _wood
			sb.grain_wood_opacity = WOOD_OPACITY
			sb.grain_wood_stretch = WOOD_STRETCH
		return sb

	## shadow-drop on [param sb]: its hard first layer as the lip, its soft
	## second layer as the shadow.
	func _drop(sb: BvStyleBox) -> void:
		var layers := shadow("shadow-drop")
		if layers.size() > 0:
			sb.lip_color = layers[0].color
			sb.lip_height = layers[0].y
		if layers.size() > 1:
			sb.shadow_color = layers[1].color
			sb.shadow_offset_y = layers[1].y
			sb.shadow_blur = floori(layers[1].blur / 2.0)

	## shadow-inset on [param sb]: the top shadow and the 1 px inner line.
	func _inset(sb: BvStyleBox) -> void:
		for layer in shadow("shadow-inset"):
			if layer.spread > 0:
				sb.inner_outline_color = layer.color
			else:
				sb.inset_color = layer.color
				sb.inset_size = layer.y + layer.blur

	## shadow-bevel on [param sb]: highlight on top, shade below.
	func _bevel(sb: BvStyleBox) -> void:
		for layer in shadow("shadow-bevel"):
			if layer.y > 0:
				sb.bevel_top_color = layer.color
			else:
				sb.bevel_bottom_color = layer.color

	func focus_ring() -> StyleBoxFlat:
		if _focus:
			return _focus
		var sb := _flat("focus_ring", Color(c("aether-400"), 0.0))
		sb.draw_center = false
		sb.set_border_width_all(FOCUS_WIDTH)
		sb.border_color = c("aether-400")
		sb.set_expand_margin_all(FOCUS_OFFSET + FOCUS_WIDTH)
		sb.set_corner_radius_all(radius(1) + FOCUS_OFFSET)
		sb.anti_aliasing = true
		_focus = sb
		return sb

	# ------------------------------------------------------------ parts

	func _labels() -> void:
		theme.default_font = style_font("body")
		theme.default_font_size = t.styles["body"].size
		_text_style(&"Label", "body", "ink")
		for style_name in STYLE_VARIATIONS:
			if not t.styles.has(style_name):
				continue
			var type: StringName = STYLE_VARIATIONS[style_name]
			theme.set_type_variation(type, &"Label")
			_text_style(type, style_name, STYLE_COLORS[style_name])
		theme.set_color(&"default_color", &"RichTextLabel", c("ink"))
		theme.set_font(&"normal_font", &"RichTextLabel", style_font("body"))
		theme.set_font(&"italics_font", &"RichTextLabel", style_font("flavor"))
		theme.set_font_size(&"normal_font_size", &"RichTextLabel", t.styles["body"].size)
		theme.set_font_size(&"italics_font_size", &"RichTextLabel", t.styles["body"].size)
		theme.set_constant(&"line_separation", &"RichTextLabel", line_spacing("body"))

	## A framed wood panel (bv-panel).
	func panel_style() -> BvStyleBox:
		var sb := _grained(_bv("panel"), true)
		sb.fill_top = c("surface-200")
		sb.fill_bottom = c("surface-100")
		sb.fill_split = PANEL_FILL_SPLIT
		sb.corner_radius = radius(2)
		sb.border_width = stroke("frame")
		var colors := PackedColorArray()
		var offsets := PackedFloat32Array()
		for stop in FRAME_STOPS:
			colors.append(c(stop[0]))
			offsets.append(stop[1])
		sb.frame_colors = colors
		sb.frame_offsets = offsets
		sb.inner_outline_color = c("brass-900")
		sb.vignette_color = Color(c("surface-0"), PANEL_VIGNETTE_ALPHA)
		sb.vignette_size = PANEL_VIGNETTE_SIZE
		_drop(sb)
		var m := stroke("frame") + space(5)
		_margins(sb, m, m)
		return sb

	## A recessed well (bv-well), with an iron border for inputs.
	func well_style(id: String, bordered: bool) -> BvStyleBox:
		var sb := _grained(_bv(id))
		sb.fill_top = c("surface-well")
		sb.fill_bottom = c("surface-well")
		sb.corner_radius = radius(1)
		if bordered:
			sb.border_width = stroke("hair")
			sb.border_color = c("iron-300")
		_inset(sb)
		_margins(sb, space(3), space(2))
		return sb

	func _panels() -> void:
		var panel := panel_style()
		theme.set_stylebox(&"panel", &"PanelContainer", panel)
		theme.set_stylebox(&"panel", &"Panel", panel)
		theme.set_type_variation(WELL, &"PanelContainer")
		var well := well_style("well", false)
		_margins(well, space(1), space(1))
		theme.set_stylebox(&"panel", WELL, well)

	## A metal plate button's styles: normal, hover, pressed and disabled.
	func _plate(prefix: String, top: Color, bottom: Color, border: Color, bevel_top: Color) -> Dictionary:
		var h := space(5)
		var v := floori((BUTTON_MIN_HEIGHT - t.styles["label"].line_height) / 2.0)
		var styles := {}
		for state in ["normal", "hover", "pressed", "disabled"]:
			var sb := _grained(_bv("%s_%s" % [prefix, state]))
			var tone := func(col: Color) -> Color: return _state_color(col, state)
			sb.fill_top = tone.call(top)
			sb.fill_bottom = tone.call(bottom)
			sb.corner_radius = radius(1)
			sb.border_width = stroke("hair")
			sb.border_color = tone.call(border)
			if state == "pressed":
				sb.offset_y = BUTTON_PRESS
				sb.inset_color = Color(c("surface-0"), BUTTON_PRESS_ALPHA)
				sb.inset_size = BUTTON_PRESS_INSET
				_margins(sb, h, v, BUTTON_PRESS)
			else:
				_bevel(sb)
				if bevel_top.a > 0.0:
					sb.bevel_top_color = bevel_top
				sb.lip_color = tone.call(c("brass-900"))
				sb.lip_height = BUTTON_LIP
				sb.shadow_color = Color(c("surface-0"), BUTTON_SHADOW_ALPHA)
				sb.shadow_offset_y = BUTTON_SHADOW_OFFSET
				sb.shadow_blur = floori(BUTTON_SHADOW_BLUR / 2.0)
				_margins(sb, h, v)
			styles[state] = sb
		return styles

	func _state_color(col: Color, state: String) -> Color:
		match state:
			"hover":
				return Color(minf(col.r * HOVER_BRIGHTNESS, 1.0), minf(col.g * HOVER_BRIGHTNESS, 1.0), minf(col.b * HOVER_BRIGHTNESS, 1.0), col.a)
			"disabled":
				var lum := 0.2126 * col.r + 0.7152 * col.g + 0.0722 * col.b
				var grey := Color(col.r, col.g, col.b).lerp(Color(lum, lum, lum), DISABLED_GRAYSCALE)
				return Color(grey.r * DISABLED_BRIGHTNESS, grey.g * DISABLED_BRIGHTNESS, grey.b * DISABLED_BRIGHTNESS, col.a)
		return col

	func _button_type(type: StringName, styles: Dictionary, text: Color, font_style := "label") -> void:
		for state in styles:
			theme.set_stylebox(StringName(state), type, styles[state])
		theme.set_stylebox(&"hover_pressed", type, styles.get("hover_pressed", styles.pressed))
		theme.set_stylebox(&"focus", type, focus_ring())
		theme.set_font(&"font", type, style_font(font_style))
		theme.set_font_size(&"font_size", type, t.styles[font_style].size)
		for state in ["", "hover_", "pressed_", "hover_pressed_", "focus_"]:
			theme.set_color(StringName("font_%scolor" % state), type, text)
			theme.set_color(StringName("icon_%scolor" % (state if state != "" else "normal_")), type, text)
		theme.set_color(&"font_disabled_color", type, _state_color(text, "disabled"))
		theme.set_color(&"icon_disabled_color", type, _state_color(text, "disabled"))
		theme.set_constant(&"h_separation", type, space(2))
		theme.set_constant(&"icon_max_width", type, space(4))

	func _buttons() -> void:
		var brass := _plate("button", c("brass-300"), c("brass-500"), c("brass-900"), Color(0, 0, 0, 0))
		_button_type(&"Button", brass, c("on-brass"))

		theme.set_type_variation(IRON_BUTTON, &"Button")
		var iron := _plate("iron_button", c("iron-500"), c("iron-700"), c("brass-700"), Color(c("brass-100"), IRON_BEVEL_ALPHA))
		_button_type(IRON_BUTTON, iron, c("accent-text"))

		theme.set_type_variation(GHOST_BUTTON, &"Button")
		var v := floori((BUTTON_MIN_HEIGHT - t.styles["label"].line_height) / 2.0)
		var ghost := {}
		for state in ["normal", "hover", "pressed", "disabled"]:
			var sb := _bv("ghost_button_" + state)
			sb.corner_radius = radius(1)
			if state in ["hover", "pressed"]:
				sb.fill_top = Color(c("brass-300"), GHOST_HOVER_ALPHA)
				sb.fill_bottom = sb.fill_top
			if state == "pressed":
				sb.offset_y = BUTTON_PRESS
				_margins(sb, space(5), v, BUTTON_PRESS)
			else:
				_margins(sb, space(5), v)
			ghost[state] = sb
		_button_type(GHOST_BUTTON, ghost, c("accent-text"))

		theme.set_type_variation(LIST_ROW, &"Button")
		var row_v := floori((ROW_MIN_HEIGHT - t.styles["body"].line_height) / 2.0)
		var rows := {}
		for state in ["normal", "hover", "pressed", "disabled"]:
			var sb := _bv("list_row_" + state)
			sb.corner_radius = radius(1)
			if state == "hover":
				sb.fill_top = c("surface-300")
				sb.fill_bottom = sb.fill_top
			elif state == "pressed":
				_selected_row(sb)
			sb.content_margin_left = space(6)
			sb.content_margin_right = space(3)
			sb.content_margin_top = row_v
			sb.content_margin_bottom = row_v
			rows[state] = sb
		_button_type(LIST_ROW, rows, c("ink"), "body")
		for state in ["pressed_", "hover_pressed_"]:
			theme.set_color(StringName("font_%scolor" % state), LIST_ROW, c("accent-text"))
		theme.set_color(&"font_disabled_color", LIST_ROW, c("ink-faint"))

	## The selected row: warm wash and brass diamond.
	func _selected_row(sb: BvStyleBox) -> void:
		sb.fill_top = Color(c("brass-300"), ROW_WASH_ALPHAS[0])
		sb.fill_bottom = Color(c("brass-300"), ROW_WASH_ALPHAS[1])
		sb.fill_horizontal = true
		sb.diamond_color = c("brass-300")
		sb.diamond_outline_color = c("brass-900")
		sb.diamond_size = DIAMOND_SIZE
		sb.diamond_x = DIAMOND_X

	func _inputs() -> void:
		var normal := well_style("input", true)
		var read_only := well_style("input_read_only", true)
		read_only.border_color = c("iron-500")
		for type in [&"LineEdit", &"TextEdit"]:
			theme.set_stylebox(&"normal", type, normal)
			theme.set_stylebox(&"focus", type, focus_ring())
			theme.set_stylebox(&"read_only", type, read_only)
			theme.set_font(&"font", type, style_font("body"))
			theme.set_font_size(&"font_size", type, t.styles["body"].size)
			theme.set_color(&"font_color", type, c("ink"))
			theme.set_color(&"font_placeholder_color", type, c("ink-faint"))
			theme.set_color(&"font_readonly_color", type, c("ink-muted"))
			theme.set_color(&"caret_color", type, c("ink"))
			theme.set_color(&"selection_color", type, Color(c("brass-300"), SELECTION_ALPHA))
			theme.set_color(&"font_selected_color", type, c("ink"))
		theme.set_color(&"font_uneditable_color", &"LineEdit", c("ink-muted"))
		theme.set_color(&"background_color", &"TextEdit", Color(c("surface-well"), 0.0))
		theme.set_constant(&"line_spacing", &"TextEdit", line_spacing("body"))

	func _lists() -> void:
		var hover := _bv("item_list_hovered")
		hover.fill_top = c("surface-300")
		hover.fill_bottom = hover.fill_top
		hover.corner_radius = radius(1)
		var selected := _bv("item_list_selected")
		selected.corner_radius = radius(1)
		_selected_row(selected)
		theme.set_stylebox(&"panel", &"ItemList", well_style("item_list_panel", false))
		theme.set_stylebox(&"focus", &"ItemList", focus_ring())
		theme.set_stylebox(&"hovered", &"ItemList", hover)
		theme.set_stylebox(&"hovered_selected", &"ItemList", selected)
		theme.set_stylebox(&"hovered_selected_focus", &"ItemList", selected)
		theme.set_stylebox(&"selected", &"ItemList", selected)
		theme.set_stylebox(&"selected_focus", &"ItemList", selected)
		var no_cursor := _id(StyleBoxEmpty.new(), "item_list_cursor")
		theme.set_stylebox(&"cursor", &"ItemList", no_cursor)
		theme.set_stylebox(&"cursor_unfocused", &"ItemList", no_cursor)
		theme.set_font(&"font", &"ItemList", style_font("body"))
		theme.set_font_size(&"font_size", &"ItemList", t.styles["body"].size)
		theme.set_color(&"font_color", &"ItemList", c("ink"))
		theme.set_color(&"font_hovered_color", &"ItemList", c("ink"))
		theme.set_color(&"font_selected_color", &"ItemList", c("accent-text"))
		theme.set_color(&"font_hovered_selected_color", &"ItemList", c("accent-text"))
		theme.set_constant(&"v_separation", &"ItemList", space(1))
		theme.set_constant(&"h_separation", &"ItemList", space(6) * 2)
		theme.set_constant(&"line_separation", &"ItemList", line_spacing("body"))

		var popup := tooltip_style("popup_panel")
		theme.set_stylebox(&"panel", &"PopupMenu", popup)
		theme.set_stylebox(&"hover", &"PopupMenu", hover)
		theme.set_font(&"font", &"PopupMenu", style_font("body"))
		theme.set_font_size(&"font_size", &"PopupMenu", t.styles["body"].size)
		theme.set_color(&"font_color", &"PopupMenu", c("ink"))
		theme.set_color(&"font_hover_color", &"PopupMenu", c("accent-text"))
		theme.set_color(&"font_disabled_color", &"PopupMenu", c("ink-faint"))

	func _scroll_bars() -> void:
		var track := _flat("scroll_track", c("surface-well"))
		track.set_border_width_all(stroke("hair"))
		track.border_color = c("iron-700")
		track.set_corner_radius_all(t.radius["radius-pill"])
		track.anti_aliasing = true
		var grabbers := {}
		for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
			var sb := _flat("scroll_" + state, c("brass-300") if state == "grabber_highlight" else c("brass-500"))
			if state == "grabber_pressed":
				sb.bg_color = c("brass-700")
			sb.set_border_width_all(stroke("hair"))
			sb.border_color = c("brass-900")
			sb.set_corner_radius_all(t.radius["radius-pill"])
			sb.anti_aliasing = true
			grabbers[state] = sb
		for type in [&"VScrollBar", &"HScrollBar"]:
			var vertical: bool = type == &"VScrollBar"
			var t_track: StyleBoxFlat = track.duplicate() if not vertical else track
			if not vertical:
				_id(t_track, "scroll_track_h")
			var m := floori(SCROLL_THICKNESS / 2.0)
			t_track.content_margin_left = m if vertical else 0
			t_track.content_margin_right = m if vertical else 0
			t_track.content_margin_top = 0 if vertical else m
			t_track.content_margin_bottom = 0 if vertical else m
			theme.set_stylebox(&"scroll", type, t_track)
			theme.set_stylebox(&"scroll_focus", type, t_track)
			for state in grabbers:
				theme.set_stylebox(StringName(state), type, grabbers[state])
			for icon in [&"increment", &"increment_highlight", &"increment_pressed", &"decrement", &"decrement_highlight", &"decrement_pressed"]:
				theme.set_icon(icon, type, _empty_icon())

	func _empty_icon() -> Texture2D:
		if not _empty_tex:
			_empty_tex = _id(ImageTexture.new(), "empty_icon")
		return _empty_tex

	## The tooltip card (bv-tooltip).
	func tooltip_style(id: String) -> BvStyleBox:
		var sb := _grained(_bv(id))
		sb.fill_top = c("surface-200")
		sb.fill_bottom = c("surface-100")
		sb.corner_radius = radius(2)
		sb.border_width = stroke("hair")
		sb.border_color = c("brass-700")
		sb.inner_outline_color = c("brass-900")
		_drop(sb)
		_margins(sb, space(4), space(4))
		return sb

	func _tooltips() -> void:
		theme.set_stylebox(&"panel", &"TooltipPanel", tooltip_style("tooltip"))
		theme.set_font(&"font", &"TooltipLabel", style_font("body-sm"))
		theme.set_font_size(&"font_size", &"TooltipLabel", t.styles["body-sm"].size)
		theme.set_color(&"font_color", &"TooltipLabel", c("ink"))

	func _separators() -> void:
		for type in [&"HSeparator", &"VSeparator"]:
			var line := StyleBoxLine.new()
			_id(line, "separator_" + ("h" if type == &"HSeparator" else "v"))
			line.color = c("brass-700")
			line.thickness = stroke("hair")
			line.vertical = type == &"VSeparator"
			theme.set_stylebox(&"separator", type, line)
			theme.set_constant(&"separation", type, space(3))

	## Gaps: space-3 between controls (bundle.css .bv-row, .bv-stack), a
	## hairline between list rows.
	func _containers() -> void:
		for type in [&"HBoxContainer", &"VBoxContainer", &"HFlowContainer", &"VFlowContainer"]:
			theme.set_constant(&"separation", type, space(3))
		for type in [&"HFlowContainer", &"VFlowContainer", &"GridContainer"]:
			theme.set_constant(&"h_separation", type, space(3))
			theme.set_constant(&"v_separation", type, space(3))
		theme.set_type_variation(LIST_COLUMN, &"VBoxContainer")
		theme.set_constant(&"separation", LIST_COLUMN, stroke("hair"))
