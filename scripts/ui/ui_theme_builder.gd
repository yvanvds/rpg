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

## The component variations (scripts/ui/components/), as [UiTokens constant
## suffix, variation, base type, doc]. A variation's base comes before it.
const COMPONENT_TYPES := [
	["WINDOW_FRAME", &"WindowFrame", &"PanelContainer", "BvWindow: the brass frame, with no padding of its own."],
	["WINDOW_TITLE_BAR", &"WindowTitleBar", &"PanelContainer", "BvWindow: the iron title bar with its rivets."],
	["WINDOW_TITLE", &"WindowTitle", &"Label", "BvWindow: the title (title-md, accent text). Also a plain toast's title."],
	["WINDOW_BODY", &"WindowBody", &"MarginContainer", "BvWindow: the body, space-5 padding."],
	["WINDOW_FOOTER", &"WindowFooter", &"PanelContainer", "BvWindow: the footer strip under the body."],
	["CLOSE_KNOB", &"CloseKnob", &"Button", "The round brass knob that closes a window."],
	["FLUSH_COLUMN", &"FlushColumn", &"VBoxContainer", "A VBoxContainer with no gap."],
	["TIGHT_ROW", &"TightRow", &"HBoxContainer", "An HBoxContainer with a space-2 gap (icon and text, key and label)."],
	["STAT_ROWS", &"StatRows", &"VBoxContainer", "Tooltip stats, 2 px apart."],
	["KEYCAP", &"Keycap", &"PanelContainer", "BvKeycap: the typewriter key."],
	["KEYCAP_LABEL", &"KeycapLabel", &"Label", "BvKeycap: the key's name."],
	["KEYHINT_LABEL", &"KeyhintLabel", &"Label", "BvKeyhint: the action beside the key."],
	["PROMPT_NAME", &"PromptName", &"Label", "The HUD's world prompt: what the keyhint acts on, under it (body-sm, with the keyhint's outline)."],
	["SLOT", &"Slot", &"Button", "BvSlot: a common item's well, iron edge."],
	["SLOT_UNCOMMON", &"SlotUncommon", &"Slot", "BvSlot: an uncommon item's well."],
	["SLOT_RARE", &"SlotRare", &"Slot", "BvSlot: a rare item's well."],
	["SLOT_EPIC", &"SlotEpic", &"Slot", "BvSlot: an epic item's well."],
	["SLOT_LEGENDARY", &"SlotLegendary", &"Slot", "BvSlot: a legendary item's well."],
	["SLOT_EMPTY", &"SlotEmpty", &"Slot", "BvSlot: an empty well."],
	["SLOT_COUNT", &"SlotCount", &"Label", "BvSlot: the stack count."],
	["SLOT_GRID", &"SlotGrid", &"GridContainer", "BvGrid: slots space-1 apart."],
	["TOOLTIP_CARD", &"TooltipCard", &"PanelContainer", "BvTooltip: the card, with brass corner brackets."],
	["ITEM_NAME_COMMON", &"ItemNameCommon", &"Label", "A common item's name (title-md)."],
	["ITEM_NAME_UNCOMMON", &"ItemNameUncommon", &"Label", "An uncommon item's name."],
	["ITEM_NAME_RARE", &"ItemNameRare", &"Label", "A rare item's name."],
	["ITEM_NAME_EPIC", &"ItemNameEpic", &"Label", "An epic item's name."],
	["ITEM_NAME_LEGENDARY", &"ItemNameLegendary", &"Label", "A legendary item's name."],
	["TITLE_WARNING", &"TitleWarning", &"Label", "A warning toast's title (title-md, warning text)."],
	["TITLE_DANGER", &"TitleDanger", &"Label", "A failure toast's title (title-md, danger text)."],
	["BODY_MUTED", &"BodyMuted", &"Label", "Secondary text: body-sm in ink-muted (stat names, toast bodies, list asides)."],
	["STAT_UP", &"StatUp", &"Label", "A bonus, always with a + sign."],
	["STAT_DOWN", &"StatDown", &"Label", "A penalty, always with a − sign."],
	["TOAST", &"Toast", &"PanelContainer", "BvToasts: a toast card."],
	["TOAST_UNCOMMON", &"ToastUncommon", &"Toast", "BvToasts: an uncommon item's toast."],
	["TOAST_RARE", &"ToastRare", &"Toast", "BvToasts: a rare item's toast."],
	["TOAST_EPIC", &"ToastEpic", &"Toast", "BvToasts: an epic item's toast."],
	["TOAST_LEGENDARY", &"ToastLegendary", &"Toast", "BvToasts: a legendary item's toast."],
	["DIVIDER", &"Divider", &"Control", "BvDivider: brass line and diamond."],
	["DIVIDER_VELLUM", &"DividerVellum", &"Divider", "BvDivider on parchment: ink-brown line, wax-red diamond."],
	["PARCHMENT", &"Parchment", &"PanelContainer", "BvParchment: the vellum page (and its seal)."],
	["PARCHMENT_TITLE", &"ParchmentTitle", &"Label", "BvParchment: the heading."],
	["PARCHMENT_META", &"ParchmentMeta", &"Label", "BvParchment: who gave it, where, when."],
	["PARCHMENT_BODY", &"ParchmentBody", &"Label", "BvParchment: the text."],
	["OBJECTIVE", &"Objective", &"Label", "BvParchment: an open objective and its box."],
	["OBJECTIVE_DONE", &"ObjectiveDone", &"Objective", "BvParchment: a done objective, struck through and crossed."],
	["LIST_ITEM", &"ListItem", &"Button", "BvList: a row."],
	["LIST_ITEM_SELECTED", &"ListItemSelected", &"ListItem", "BvList: the selected row's warm wash."],
	["LIST_DIAMOND", &"ListDiamond", &"Panel", "BvList: the selected row's brass diamond."],
	["LIST_TITLE", &"ListTitle", &"Label", "BvList: a row's title."],
	["LIST_TITLE_SELECTED", &"ListTitleSelected", &"ListTitle", "BvList: the selected row's title."],
	["LIST_TITLE_COMMON", &"ListTitleCommon", &"ListTitle", "BvList: a row's title naming a common item, in its rarity colour."],
	["LIST_TITLE_UNCOMMON", &"ListTitleUncommon", &"ListTitle", "BvList: a row's title naming an uncommon item."],
	["LIST_TITLE_RARE", &"ListTitleRare", &"ListTitle", "BvList: a row's title naming a rare item."],
	["LIST_TITLE_EPIC", &"ListTitleEpic", &"ListTitle", "BvList: a row's title naming an epic item."],
	["LIST_TITLE_LEGENDARY", &"ListTitleLegendary", &"ListTitle", "BvList: a row's title naming a legendary item."],
	["MENU", &"Menu", &"VBoxContainer", "BvMenu: the centred stack, space-2 apart."],
	["MENU_ITEM", &"MenuItem", &"Button", "BvMenu: an item; diamonds on both sides when active."],
	["TAB_STRIP", &"TabStrip", &"PanelContainer", "BvTabs: the strip and its brass base line."],
	["TAB_ROW", &"TabRow", &"HBoxContainer", "BvTabs: tabs 2 px apart."],
	["TAB", &"Tab", &"Button", "BvTabs: a folder tab."],
	["TAB_SELECTED", &"TabSelected", &"Tab", "BvTabs: the selected tab, joined to the body below."],
	["SMALL_BUTTON", &"SmallButton", &"Button", "A small brass plate (bv-btn--sm), 32 px high."],
	["SMALL_IRON_BUTTON", &"SmallIronButton", &"IronButton", "A small iron plate, 32 px high."],
	["DIALOGUE", &"Dialogue", &"PanelContainer", "The conversation panel (Dialogue): a framed panel with large corners."],
	["PORTHOLE", &"Porthole", &"Control", "BvPorthole: the riveted brass bezel round a portrait."],
	["NAMEPLATE", &"Nameplate", &"PanelContainer", "The brass nameplate over an NPC's line."],
	["NAMEPLATE_NAME", &"NameplateName", &"Label", "The nameplate's name (label, on brass)."],
	["NAMEPLATE_ROLE", &"NameplateRole", &"Label", "The nameplate's role (italic, on brass)."],
	["THINKING", &"Thinking", &"HBoxContainer", "BvThinking: the three dots, 6 px apart."],
	["THINKING_DOT", &"ThinkingDot", &"Panel", "BvThinking: one dot."],
	["FIELD", &"Field", &"VBoxContainer", "BvField: the label, the control and the hint, space-1 apart."],
]

## The rarities, from the most common (ItemRarity).
const RARITIES: Array[String] = ["common", "uncommon", "rare", "epic", "legendary"]
## bundle.css --bv-rivet, as colour tokens and offsets; it fades out after
## the last stop.
const RIVET_STOPS := [["brass-100", 0.0], ["brass-300", 0.18], ["brass-500", 0.42], ["brass-900", 0.66]]
const RIVET_FADE := 0.72
const RIVET_SIZE := 9
const RIVET_X := 11
## .bv-window__titlebar: its own top highlight, its drop shadow
## (0 3px 8px rgba(0,0,0,.5)) and its height.
const TITLE_BAR_BEVEL_ALPHA := 0.10
const TITLE_BAR_SHADOW_OFFSET := 3
const TITLE_BAR_SHADOW_BLUR := 4
const TITLE_BAR_SHADOW_ALPHA := 0.5
const TITLE_BAR_HEIGHT := 46
## .bv-window__title text-shadow (0 1px 0 rgba(0,0,0,.85)).
const TITLE_SHADOW_ALPHA := 0.85
## .bv-window__footer: an rgba(0,0,0,.22) ground, an rgba(0,0,0,.6) top
## line and a brass-300 highlight at 12 %.
const FOOTER_ALPHA := 0.22
const FOOTER_LINE_ALPHA := 0.6
const FOOTER_BEVEL_ALPHA := 0.12
## .bv-iconbtn: a 30 px brass knob with a 14 px glyph, and its shadow
## (0 2px 3px rgba(0,0,0,.6)).
const KNOB_STOPS := [["brass-100", 0.0], ["brass-300", 0.25], ["brass-500", 0.62], ["brass-700", 1.0]]
const KNOB_SIZE := 30
const KNOB_GLYPH := 14
const KNOB_SHADOW_OFFSET := 2
const KNOB_SHADOW_BLUR := 2
const KNOB_SHADOW_ALPHA := 0.6
const KNOB_PRESS := 1
## .bv-key: 26 px high, 7 px side padding, a 2 px brass ring, a face lit at
## 50 % 35 %, its shadow (0 3px 4px rgba(0,0,0,.6)) and a highlight at
## 12 %.
const KEY_HEIGHT := 26
const KEY_PADDING := 7
const KEY_RING := 2
const KEY_FACE := [["surface-300", 0.0], ["surface-well", 0.8]]
const KEY_FACE_CENTER := Vector2(0.5, 0.35)
const KEY_SHADOW_OFFSET := 3
const KEY_SHADOW_BLUR := 2
const KEY_SHADOW_ALPHA := 0.6
const KEY_BEVEL_ALPHA := 0.12
## .bv-keyhint text-shadow (0 1px 3px surface-0), as a soft outline.
const KEYHINT_OUTLINE := 4
const KEYHINT_OUTLINE_ALPHA := 0.6
## .bv-slot: a 2 px edge, a face lit at 50 % 40 %, the rarity glow
## (inset 0 0 14px -4px) and the selected outline (2 px, 2 px away).
const SLOT_EDGE := 2
const SLOT_FACE := [["surface-200", 0.0], ["surface-well", 0.75]]
const SLOT_FACE_CENTER := Vector2(0.5, 0.4)
const SLOT_GLOW := 10
const SLOT_GLOW_ALPHA := 0.55
const SLOT_SELECTED_WIDTH := 2
const SLOT_SELECTED_OFFSET := 2
## .bv-slot__count text-shadow: a dark halo.
const SLOT_COUNT_OUTLINE := 4
const SLOT_COUNT_OUTLINE_ALPHA := 0.9
## .bv-cornered: 12 px brackets, 2 px thick, 3 px outside the box.
const BRACKET_LENGTH := 12
const BRACKET_WIDTH := 2
const BRACKET_OUTSET := 3
## .bv-divider__gem: an 8 px diamond.
const DIVIDER_GEM := 8
## .bv-parchment: lit at 50 % 45 %, vellum-100 to 55 %, its edge shade
## (inset 0 0 40px) and inner line (inset 0 0 3px), both in ink-brown.
const PARCHMENT_FACE := [["vellum-100", 0.55], ["vellum-300", 1.0]]
const PARCHMENT_FACE_CENTER := Vector2(0.5, 0.45)
const PARCHMENT_VIGNETTE := 40
const PARCHMENT_VIGNETTE_ALPHA := 0.35
const PARCHMENT_LINE_ALPHA := 0.5
## .bv-seal: wax lit at 40 % 35 %, and its shadow (0 3px 6px rgba(0,0,0,.5)).
const SEAL_STOPS := [["health-300", 0.0], ["wax-red", 0.45], ["health-700", 0.8]]
const SEAL_CENTER := Vector2(0.4, 0.35)
const SEAL_SHADOW_OFFSET := 3
const SEAL_SHADOW_BLUR := 3
const SEAL_SHADOW_ALPHA := 0.5
## .bv-tab: 38 px high, 2 px apart; selected with a 2 px brass-300 top edge.
const TAB_HEIGHT := 38
const TAB_TOP_EDGE := 2
const TAB_GAP := 2
## .bv-stats rows are 2 px apart.
const STAT_GAP := 2
## .bv-menu__item: diamonds 8 px, space-4 from the text.
const MENU_DIAMOND := 8
## .bv-btn--sm: 32 px high, 12 px text.
const BUTTON_SM_HEIGHT := 32
const BUTTON_SM_FONT_SIZE := 12
## .bv-dialogue: the large framed panel's corners.
const DIALOGUE_RADIUS := 3
## .bv-portrait: a 10 px brass bezel, its 1 px brass-900 inner line, and
## the well lit at 50 % 30 %. .bv-portrait::after: a gloss lit at 35 % 20 %,
## gone by 45 %. .bv-porthole::after: 6 px rivets, their stops in px of
## their 3 px radius.
const PORTHOLE_BEZEL := 10
const PORTHOLE_WELL := [["iron-700", 0.0], ["surface-well", 1.0]]
const PORTHOLE_WELL_CENTER := Vector2(0.5, 0.3)
const PORTHOLE_GLOSS_CENTER := Vector2(0.35, 0.2)
const PORTHOLE_GLOSS_REACH := 0.45
const PORTHOLE_GLOSS_ALPHA := 0.22
const PORTHOLE_RIVET := 6
const PORTHOLE_RIVET_STOPS := [["brass-100", 1.0 / 3.0], ["brass-500", 1.6 / 3.0], ["brass-900", 2.6 / 3.0]]
## Pixels of the gradient textures the porthole is drawn with.
const PORTHOLE_TEXTURE := 64
## .bv-nameplate: 5 px above and below the text, its shadow
## (0 2px 4px rgba(0,0,0,.5)) and its text shadow (brass-100 at 45 %).
## .bv-nameplate__role is 15 px.
const NAMEPLATE_PAD_V := 5
const NAMEPLATE_SHADOW_OFFSET := 2
const NAMEPLATE_SHADOW_BLUR := 2
const NAMEPLATE_SHADOW_ALPHA := 0.5
const NAMEPLATE_TEXT_SHADOW_ALPHA := 0.45
const NAMEPLATE_ROLE_SIZE := 15
## .bv-thinking: 6 px dots, 6 px apart, in a 30 px line.
const THINKING_DOT := 6
const THINKING_HEIGHT := 30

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
## .bv-range: an 8 px pill track in a bordered well, filled with brass-500
## up to the value, and a 20 px brass knob lit at 35 % 30 % (the close
## knob's stops) with a hairline brass-900 edge and its shadow
## (0 2px 3px rgba(0,0,0,.6)).
const RANGE_TRACK := 8
const RANGE_KNOB := 20
const RANGE_KNOB_CENTER := Vector2(0.35, 0.3)
## The knob's texture: the knob, centred across and RANGE_KNOB_TOP from the
## top, with room for its shadow below.
const RANGE_TEXTURE := Vector2i(24, 26)
const RANGE_KNOB_TOP := 2
## .bv-select: a bordered well, 40 px high, with a brass chevron on the right.
const SELECT_MIN_HEIGHT := 40
const SELECT_CHEVRON := 18
## .bv-toggle: a 46 × 24 px lever track, verdigris when on, with an 18 px
## brass knob 2 px inside its edge.
const TOGGLE_TRACK := Vector2i(46, 24)
const TOGGLE_KNOB := 18
const TOGGLE_KNOB_INSET := 3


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
	for entry in COMPONENT_TYPES:
		lines.append("## %s" % entry[3])
		lines.append("const TYPE_%s := &\"%s\"" % [entry[0], entry[1]])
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
		_sliders()
		_selects()
		_toggles()
		_tooltips()
		_separators()
		_containers()
		_components()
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
	func panel_style(id := "panel") -> BvStyleBox:
		var sb := _grained(_bv(id), true)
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

	## The range slider (.bv-range) on HSlider.
	func _sliders() -> void:
		var track := well_style("range_track", true)
		track.corner_radius = t.radius["radius-pill"]
		_margins(track, 0, floori(RANGE_TRACK / 2.0))
		var fill := _flat("range_fill", c("brass-500"))
		fill.set_corner_radius_all(t.radius["radius-pill"])
		fill.set_border_width_all(stroke("hair"))
		fill.border_color = c("brass-700")
		fill.anti_aliasing = true
		theme.set_stylebox(&"slider", &"HSlider", track)
		theme.set_stylebox(&"grabber_area", &"HSlider", fill)
		theme.set_stylebox(&"grabber_area_highlight", &"HSlider", fill)
		theme.set_stylebox(&"focus", &"HSlider", focus_ring())
		theme.set_icon(&"grabber", &"HSlider", _range_knob("normal"))
		theme.set_icon(&"grabber_highlight", &"HSlider", _range_knob("hover"))
		theme.set_icon(&"grabber_disabled", &"HSlider", _range_knob("disabled"))
		theme.set_constant(&"center_grabber", &"HSlider", 0)
		# The knob sits above its shadow: move the texture down so the knob,
		# not the texture, is centred on the track.
		theme.set_constant(&"grabber_offset", &"HSlider", floori(RANGE_TEXTURE.y / 2.0) - RANGE_KNOB_TOP - floori(RANGE_KNOB / 2.0))

	## The range knob in [param state] ("normal", "hover" or "disabled"): an
	## SVG of the knob's radial face, edge and shadow, from the tokens.
	func _range_knob(state: String) -> DPITexture:
		var tone := func(col: Color) -> Color: return _state_color(col, state)
		var r := RANGE_KNOB / 2.0
		var centre := Vector2(RANGE_TEXTURE.x / 2.0, RANGE_KNOB_TOP + r)
		# radial-gradient(circle at 35% 30%) reaches the box's farthest corner.
		var light := centre - Vector2(r, r) + RANGE_KNOB_CENTER * RANGE_KNOB
		var reach := light.distance_to(centre + Vector2(r, r))
		var stops := ""
		for stop in KNOB_STOPS:
			stops += "<stop offset=\"%s\" stop-color=\"#%s\"/>" % [_svg_number(stop[1]), tone.call(c(stop[0])).to_html(false)]
		var hair := stroke("hair")
		var blur := KNOB_SHADOW_BLUR * 1.5
		var shadow_r := r + blur
		var svg := "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"%d\" height=\"%d\" viewBox=\"0 0 %d %d\">" \
				% [RANGE_TEXTURE.x, RANGE_TEXTURE.y, RANGE_TEXTURE.x, RANGE_TEXTURE.y] \
				+ "<defs><radialGradient id=\"shadow\" cx=\"%s\" cy=\"%s\" r=\"%s\" gradientUnits=\"userSpaceOnUse\">" \
				% [_svg_number(centre.x), _svg_number(centre.y + KNOB_SHADOW_OFFSET), _svg_number(shadow_r)] \
				+ "<stop offset=\"%s\" stop-color=\"#000000\" stop-opacity=\"%s\"/><stop offset=\"1\" stop-color=\"#000000\" stop-opacity=\"0\"/></radialGradient>" \
				% [_svg_number((r - blur) / shadow_r), _svg_number(KNOB_SHADOW_ALPHA)] \
				+ "<radialGradient id=\"face\" cx=\"%s\" cy=\"%s\" r=\"%s\" gradientUnits=\"userSpaceOnUse\">%s</radialGradient></defs>" \
				% [_svg_number(light.x), _svg_number(light.y), _svg_number(reach), stops] \
				+ "<circle cx=\"%s\" cy=\"%s\" r=\"%s\" fill=\"url(#shadow)\"/>" \
				% [_svg_number(centre.x), _svg_number(centre.y + KNOB_SHADOW_OFFSET), _svg_number(shadow_r)] \
				+ "<circle cx=\"%s\" cy=\"%s\" r=\"%s\" fill=\"url(#face)\" stroke=\"#%s\" stroke-width=\"%d\"/></svg>" \
				% [_svg_number(centre.x), _svg_number(centre.y), _svg_number(r - hair / 2.0), tone.call(c("brass-900")).to_html(false), hair]
		var tex := DPITexture.create_from_string(svg)
		return _id(tex, "range_knob_" + state)

	## The select (.bv-select) on OptionButton: a well with the value in body
	## text and a brass chevron; hovering lights its border.
	func _selects() -> void:
		var styles := {}
		var margin := floori((SELECT_MIN_HEIGHT - style_font("body").get_height(t.styles["body"].size)) / 2.0)
		for state in ["normal", "hover", "pressed", "disabled"]:
			var sb := well_style("select_" + state, true)
			sb.border_color = {"hover": c("brass-500"), "pressed": c("brass-300"), "disabled": c("iron-500")}.get(state, c("iron-300"))
			_margins(sb, space(3), margin)
			styles[state] = sb
		_button_type(&"OptionButton", styles, c("ink"), "body")
		theme.set_color(&"font_disabled_color", &"OptionButton", c("ink-faint"))
		theme.set_constant(&"arrow_margin", &"OptionButton", space(3))
		theme.set_constant(&"modulate_arrow", &"OptionButton", 0)
		theme.set_icon(&"arrow", &"OptionButton", _id(DPITexture.create_from_string(
				"<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"%d\" height=\"%d\" viewBox=\"0 0 24 24\" fill=\"none\" stroke=\"#%s\" stroke-width=\"2.5\"><path d=\"M6 9l6 6 6-6\"/></svg>"
				% [SELECT_CHEVRON, SELECT_CHEVRON, c("brass-300").to_html(false)]), "select_chevron"))
		# The popup's rows: a brass dot marks the value in use.
		for on in [true, false]:
			var dot := "<circle cx=\"8\" cy=\"8\" r=\"4\" fill=\"#%s\"/>" % c("brass-300").to_html(false) if on else ""
			theme.set_icon(&"radio_checked" if on else &"radio_unchecked", &"PopupMenu", _id(DPITexture.create_from_string(
					"<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"16\" height=\"16\" viewBox=\"0 0 16 16\">%s</svg>" % dot),
					"popup_radio_" + ("on" if on else "off")))

	## The lever toggle (.bv-toggle) on CheckButton: body text with the
	## track after it; its state is the knob's side and the track's colour.
	func _toggles() -> void:
		var styles := {}
		for state in ["normal", "hover", "pressed", "disabled"]:
			var sb := _bv("toggle_" + state)
			sb.corner_radius = radius(1)
			_margins(sb, 0, space(1))
			styles[state] = sb
		_button_type(&"CheckButton", styles, c("ink"), "body")
		theme.set_color(&"font_disabled_color", &"CheckButton", c("ink-faint"))
		theme.set_constant(&"icon_max_width", &"CheckButton", 0)
		for on in [true, false]:
			for state in ["normal", "disabled"]:
				var icon := ("checked" if on else "unchecked") + ("_disabled" if state == "disabled" else "")
				var texture := _toggle_track(on, state)
				theme.set_icon(StringName(icon), &"CheckButton", texture)
				theme.set_icon(StringName(icon + "_mirrored"), &"CheckButton", texture)

	## The toggle's track with its knob, [param on] or off, in [param state]
	## ("normal" or "disabled"): an SVG from the tokens.
	func _toggle_track(on: bool, state: String) -> DPITexture:
		var tone := func(name: String) -> String: return _state_color(c(name), state).to_html(false)
		var hair := stroke("hair")
		var r := TOGGLE_KNOB / 2.0
		var x := TOGGLE_TRACK.x - TOGGLE_KNOB_INSET - r if on else TOGGLE_KNOB_INSET + r
		var stops := ""
		for stop in KNOB_STOPS:
			stops += "<stop offset=\"%s\" stop-color=\"#%s\"/>" % [_svg_number(stop[1]), tone.call(stop[0])]
		var top: String = tone.call("verdigris-500" if on else "surface-well")
		var bottom: String = tone.call("iron-700" if on else "surface-well")
		var svg := "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"%d\" height=\"%d\" viewBox=\"0 0 %d %d\">" \
				% [TOGGLE_TRACK.x, TOGGLE_TRACK.y, TOGGLE_TRACK.x, TOGGLE_TRACK.y] \
				+ "<defs><linearGradient id=\"track\" x1=\"0\" y1=\"0\" x2=\"0\" y2=\"1\"><stop offset=\"0\" stop-color=\"#%s\"/><stop offset=\"1\" stop-color=\"#%s\"/></linearGradient>" % [top, bottom] \
				+ "<radialGradient id=\"face\" cx=\"0.35\" cy=\"0.3\" r=\"0.95\">%s</radialGradient></defs>" % stops \
				+ "<rect x=\"%s\" y=\"%s\" width=\"%d\" height=\"%d\" rx=\"%s\" fill=\"url(#track)\" stroke=\"#%s\" stroke-width=\"%d\"/>" \
				% [_svg_number(hair / 2.0), _svg_number(hair / 2.0), TOGGLE_TRACK.x - hair, TOGGLE_TRACK.y - hair,
					_svg_number((TOGGLE_TRACK.y - hair) / 2.0), tone.call("verdigris-500" if on else "iron-300"), hair] \
				+ "<circle cx=\"%s\" cy=\"%s\" r=\"%s\" fill=\"url(#face)\"/></svg>" \
				% [_svg_number(x), _svg_number(TOGGLE_TRACK.y / 2.0), _svg_number(r)]
		return _id(DPITexture.create_from_string(svg), "toggle_%s_%s" % ["on" if on else "off", state])

	## [param v] for an SVG attribute, to a thousandth.
	static func _svg_number(v: float) -> String:
		return String.num(v, 3)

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

	# ------------------------------------------------------------ components

	func _components() -> void:
		for entry in COMPONENT_TYPES:
			theme.set_type_variation(entry[1], entry[2])
		theme.set_constant(&"separation", &"FlushColumn", 0)
		theme.set_constant(&"separation", &"TightRow", space(2))
		theme.set_constant(&"separation", &"StatRows", STAT_GAP)
		theme.set_constant(&"separation", &"Field", space(1))
		_component_text()
		_window()
		_keycap()
		_slots()
		_cards()
		_divider()
		_parchment()
		_list_items()
		_menu()
		_tabs()
		_small_buttons()
		_dialogue()

	## A gradient's [colours, offsets] from [[token, offset], …], each colour
	## passed through [param tone].
	func _stops(stops: Array, tone := Callable()) -> Array:
		var colors := PackedColorArray()
		var offsets := PackedFloat32Array()
		for stop in stops:
			var col := c(stop[0])
			colors.append(tone.call(col) if tone.is_valid() else col)
			offsets.append(stop[1])
		return [colors, offsets]

	func _radial(sb: BvStyleBox, stops: Array, center: Vector2, tone := Callable()) -> void:
		var gradient := _stops(stops, tone)
		sb.radial_colors = gradient[0]
		sb.radial_offsets = gradient[1]
		sb.radial_center = center

	func _brackets(sb: BvStyleBox) -> void:
		sb.bracket_top_color = c("brass-300")
		sb.bracket_bottom_color = c("brass-500")
		sb.bracket_length = BRACKET_LENGTH
		sb.bracket_width = BRACKET_WIDTH
		sb.bracket_outset = BRACKET_OUTSET

	func _shadow_below(sb: BvStyleBox, alpha: float, offset: int, blur: int) -> void:
		sb.shadow_color = Color(c("surface-0"), alpha)
		sb.shadow_offset_y = offset
		sb.shadow_blur = blur

	## The focus ring for round controls.
	func focus_ring_round() -> StyleBoxFlat:
		var sb: StyleBoxFlat = focus_ring().duplicate()
		_id(sb, "focus_ring_round")
		sb.set_corner_radius_all(t.radius["radius-pill"])
		return sb

	func _rarity_type(prefix: String, rarity: String) -> StringName:
		return StringName(prefix + ("" if rarity == "common" else rarity.capitalize()))

	func _component_text() -> void:
		_text_style(&"WindowTitle", "title-md", "accent-text")
		theme.set_color(&"font_shadow_color", &"WindowTitle", Color(c("surface-0"), TITLE_SHADOW_ALPHA))
		theme.set_constant(&"shadow_offset_x", &"WindowTitle", 0)
		theme.set_constant(&"shadow_offset_y", &"WindowTitle", 1)
		for rarity in RARITIES:
			_text_style(StringName("ItemName" + rarity.capitalize()), "title-md", "rarity-" + rarity)
		_text_style(&"TitleWarning", "title-md", "warning-text")
		_text_style(&"TitleDanger", "title-md", "danger-text")
		_text_style(&"BodyMuted", "body-sm", "ink-muted")
		_text_style(&"StatUp", "body-sm", "success-text")
		_text_style(&"StatDown", "body-sm", "danger-text")
		_text_style(&"KeycapLabel", "label", "ink")
		_text_style(&"KeyhintLabel", "label", "ink")
		theme.set_color(&"font_outline_color", &"KeyhintLabel", Color(c("surface-0"), KEYHINT_OUTLINE_ALPHA))
		theme.set_constant(&"outline_size", &"KeyhintLabel", KEYHINT_OUTLINE)
		_text_style(&"PromptName", "body-sm", "ink-muted")
		theme.set_color(&"font_outline_color", &"PromptName", Color(c("surface-0"), KEYHINT_OUTLINE_ALPHA))
		theme.set_constant(&"outline_size", &"PromptName", KEYHINT_OUTLINE)
		_text_style(&"SlotCount", "caption", "ink")
		theme.set_color(&"font_outline_color", &"SlotCount", Color(c("surface-0"), SLOT_COUNT_OUTLINE_ALPHA))
		theme.set_constant(&"outline_size", &"SlotCount", SLOT_COUNT_OUTLINE)
		_text_style(&"ListTitle", "body", "ink")
		_text_style(&"ListTitleSelected", "body", "accent-text")
		for rarity in RARITIES:
			_text_style(StringName("ListTitle" + rarity.capitalize()), "body", "rarity-" + rarity)
		_text_style(&"ParchmentTitle", "title-md", "vellum-ink")
		_text_style(&"ParchmentMeta", "flavor", "vellum-ink-muted")
		_text_style(&"ParchmentBody", "body-lg", "vellum-ink")
		_text_style(&"Objective", "body", "vellum-ink")
		theme.set_color(&"box_color", &"Objective", c("vellum-ink"))
		theme.set_color(&"cross_color", &"Objective", Color(c("wax-red"), 0.0))
		theme.set_color(&"strike_color", &"Objective", Color(c("wax-red"), 0.0))
		_text_style(&"ObjectiveDone", "body", "vellum-ink-muted")
		theme.set_color(&"box_color", &"ObjectiveDone", c("vellum-ink-muted"))
		theme.set_color(&"cross_color", &"ObjectiveDone", c("wax-red"))
		theme.set_color(&"strike_color", &"ObjectiveDone", c("wax-red"))

	func _window() -> void:
		var frame := panel_style("window_frame")
		_margins(frame, stroke("frame"), stroke("frame"))
		theme.set_stylebox(&"panel", &"WindowFrame", frame)

		var bar := _grained(_bv("window_title_bar"))
		bar.fill_top = c("iron-500")
		bar.fill_bottom = c("iron-700")
		bar.edge_bottom_color = c("brass-700")
		bar.bevel_top_color = Color(c("brass-100"), TITLE_BAR_BEVEL_ALPHA)
		_shadow_below(bar, TITLE_BAR_SHADOW_ALPHA, TITLE_BAR_SHADOW_OFFSET, TITLE_BAR_SHADOW_BLUR)
		var rivet := _stops(RIVET_STOPS)
		rivet[0].append(Color(c("brass-900"), 0.0))
		rivet[1].append(RIVET_FADE)
		bar.rivet_colors = rivet[0]
		bar.rivet_offsets = rivet[1]
		bar.rivet_size = RIVET_SIZE
		bar.rivet_x = RIVET_X
		_margins(bar, space(6), space(2))
		theme.set_stylebox(&"panel", &"WindowTitleBar", bar)

		for side in ["left", "top", "right", "bottom"]:
			theme.set_constant(StringName("margin_" + side), &"WindowBody", space(5))

		var footer := _bv("window_footer")
		footer.fill_top = Color(c("surface-0"), FOOTER_ALPHA)
		footer.fill_bottom = footer.fill_top
		footer.edge_top_color = Color(c("surface-0"), FOOTER_LINE_ALPHA)
		footer.bevel_top_color = Color(c("brass-300"), FOOTER_BEVEL_ALPHA)
		_margins(footer, space(5), space(3))
		theme.set_stylebox(&"panel", &"WindowFooter", footer)

		var knob := {}
		var m := floori((KNOB_SIZE - KNOB_GLYPH) / 2.0)
		for state in ["normal", "hover", "pressed", "disabled"]:
			var sb := _bv("close_knob_" + state)
			_radial(sb, KNOB_STOPS, BvStyleBoxScript.RIVET_CENTER, func(col: Color) -> Color: return _state_color(col, state))
			sb.corner_radius = t.radius["radius-pill"]
			sb.border_width = stroke("hair")
			sb.border_color = c("brass-900")
			if state == "pressed":
				sb.offset_y = KNOB_PRESS
				sb.inset_color = Color(c("surface-0"), BUTTON_PRESS_ALPHA)
				sb.inset_size = BUTTON_PRESS_INSET
				_margins(sb, m, m, KNOB_PRESS)
			else:
				_shadow_below(sb, KNOB_SHADOW_ALPHA, KNOB_SHADOW_OFFSET, KNOB_SHADOW_BLUR)
				_margins(sb, m, m)
			knob[state] = sb
		_button_type(&"CloseKnob", knob, c("on-brass"))
		theme.set_stylebox(&"focus", &"CloseKnob", focus_ring_round())
		theme.set_constant(&"icon_max_width", &"CloseKnob", KNOB_GLYPH)

	func _keycap() -> void:
		var key := _bv("keycap")
		_radial(key, KEY_FACE, KEY_FACE_CENTER)
		key.corner_radius = t.radius["radius-pill"]
		key.border_width = KEY_RING
		key.border_color = c("brass-500")
		key.lip_color = c("brass-900")
		key.lip_height = BUTTON_LIP
		_shadow_below(key, KEY_SHADOW_ALPHA, KEY_SHADOW_OFFSET, KEY_SHADOW_BLUR)
		key.bevel_top_color = Color(c("brass-100"), KEY_BEVEL_ALPHA)
		key.content_margin_left = KEY_PADDING
		key.content_margin_right = KEY_PADDING
		theme.set_stylebox(&"panel", &"Keycap", key)

	func _slots() -> void:
		for rarity in RARITIES + ["empty"]:
			var type := _rarity_type("Slot", rarity)
			var edge := c("iron-500")
			if rarity == "empty":
				edge = c("iron-700")
			elif rarity != "common":
				edge = c("rarity-" + rarity)
			var styles := {}
			for state in ["normal", "hover", "pressed", "disabled"]:
				var sb := _grained(_bv("slot_%s_%s" % [rarity, state]))
				_radial(sb, SLOT_FACE, SLOT_FACE_CENTER)
				sb.corner_radius = radius(1)
				sb.border_width = SLOT_EDGE
				sb.border_color = c("brass-300") if state in ["hover", "pressed"] and rarity != "empty" else edge
				_inset(sb)
				sb.ring_color = c("brass-900")
				sb.ring_width = stroke("hair")
				if not rarity in ["common", "empty"]:
					sb.vignette_color = Color(edge, SLOT_GLOW_ALPHA)
					sb.vignette_size = SLOT_GLOW
				_margins(sb, SLOT_EDGE + space(1), SLOT_EDGE + space(1))
				styles[state] = sb
			_button_type(type, styles, c("ink"), "caption")
		var selected := _flat("slot_selected", Color(c("brass-300"), 0.0))
		selected.draw_center = false
		selected.set_border_width_all(SLOT_SELECTED_WIDTH)
		selected.border_color = c("brass-300")
		selected.set_expand_margin_all(SLOT_SELECTED_OFFSET + SLOT_SELECTED_WIDTH)
		selected.set_corner_radius_all(radius(1) + SLOT_SELECTED_OFFSET)
		selected.anti_aliasing = true
		theme.set_stylebox(&"selected", &"Slot", selected)
		theme.set_constant(&"h_separation", &"SlotGrid", space(1))
		theme.set_constant(&"v_separation", &"SlotGrid", space(1))

	func _cards() -> void:
		var card := tooltip_style("tooltip_card")
		_brackets(card)
		theme.set_stylebox(&"panel", &"TooltipCard", card)
		for rarity in RARITIES:
			var toast := tooltip_style("toast_" + rarity)
			_brackets(toast)
			if rarity != "common":
				toast.border_color = c("rarity-" + rarity)
			_margins(toast, space(4), space(3))
			theme.set_stylebox(&"panel", _rarity_type("Toast", rarity), toast)

	func _divider() -> void:
		theme.set_constant(&"gem_size", &"Divider", DIVIDER_GEM)
		var brass := {"line_color": "brass-700", "line_peak_color": "brass-500", "gem_light_color": "brass-100", "gem_color": "brass-500", "gem_shade_color": "brass-700", "gem_outline_color": "brass-900"}
		for item in brass:
			theme.set_color(StringName(item), &"Divider", c(brass[item]))
		var vellum := {"line_color": "vellum-ink-muted", "line_peak_color": "vellum-ink-muted", "gem_light_color": "wax-red", "gem_color": "wax-red", "gem_shade_color": "wax-red"}
		for item in vellum:
			theme.set_color(StringName(item), &"DividerVellum", c(vellum[item]))
		theme.set_color(&"gem_outline_color", &"DividerVellum", Color(c("wax-red"), 0.0))

	func _parchment() -> void:
		var page := _grained(_bv("parchment"))
		_radial(page, PARCHMENT_FACE, PARCHMENT_FACE_CENTER)
		page.corner_radius = radius(0)
		_drop(page)
		page.vignette_color = Color(c("vellum-ink-muted"), PARCHMENT_VIGNETTE_ALPHA)
		page.vignette_size = PARCHMENT_VIGNETTE
		page.inner_outline_color = Color(c("vellum-ink-muted"), PARCHMENT_LINE_ALPHA)
		_margins(page, space(6), space(6))
		page.content_margin_bottom = space(5)
		theme.set_stylebox(&"panel", &"Parchment", page)
		var seal := _bv("seal")
		_radial(seal, SEAL_STOPS, SEAL_CENTER)
		seal.corner_radius = t.radius["radius-pill"]
		_shadow_below(seal, SEAL_SHADOW_ALPHA, SEAL_SHADOW_OFFSET, SEAL_SHADOW_BLUR)
		theme.set_stylebox(&"seal", &"Parchment", seal)

	func _list_items() -> void:
		for selected in [false, true]:
			var type := &"ListItemSelected" if selected else &"ListItem"
			var styles := {}
			for state in ["normal", "hover", "pressed", "disabled"]:
				var sb := _bv("list_item_%s%s" % ["selected_" if selected else "", state])
				sb.corner_radius = radius(1)
				if selected:
					sb.fill_top = Color(c("brass-300"), ROW_WASH_ALPHAS[0])
					sb.fill_bottom = Color(c("brass-300"), ROW_WASH_ALPHAS[1])
					sb.fill_horizontal = true
				elif state in ["hover", "pressed"]:
					sb.fill_top = c("surface-300")
					sb.fill_bottom = sb.fill_top
				sb.content_margin_left = space(6)
				sb.content_margin_right = space(3)
				sb.content_margin_top = space(2)
				sb.content_margin_bottom = space(2)
				styles[state] = sb
			_button_type(type, styles, c("ink"), "body")
		var diamond := _bv("list_diamond")
		diamond.diamond_color = c("brass-300")
		diamond.diamond_outline_color = c("brass-900")
		diamond.diamond_size = DIAMOND_SIZE
		theme.set_stylebox(&"panel", &"ListDiamond", diamond)

	func _menu() -> void:
		theme.set_constant(&"separation", &"Menu", space(2))
		var pad := space(4) * 2 + MENU_DIAMOND
		var styles := {}
		for state in ["normal", "hover", "pressed", "disabled", "focus"]:
			var sb := _bv("menu_item_" + state)
			if state in ["hover", "pressed", "focus"]:
				sb.diamond_color = c("brass-300")
				sb.diamond_size = MENU_DIAMOND
				sb.diamond_x = space(4) - floori(MENU_DIAMOND * (sqrt(2.0) - 1.0) / 2.0)
				sb.diamond_mirror = true
			if state == "focus":
				sb.ring_color = c("aether-400")
				sb.ring_width = FOCUS_WIDTH
				sb.ring_offset = FOCUS_OFFSET
				sb.corner_radius = radius(1)
			_margins(sb, pad, space(2))
			styles[state] = sb
		_button_type(&"MenuItem", styles, c("ink-muted"), "title-md")
		theme.set_stylebox(&"focus", &"MenuItem", styles.focus)
		for state in ["hover_", "pressed_", "hover_pressed_", "focus_"]:
			theme.set_color(StringName("font_%scolor" % state), &"MenuItem", c("accent-text"))
		theme.set_color(&"font_disabled_color", &"MenuItem", c("ink-faint"))

	func _tabs() -> void:
		var strip := _bv("tab_strip")
		strip.edge_bottom_color = c("brass-700")
		_margins(strip, space(3), 0)
		theme.set_stylebox(&"panel", &"TabStrip", strip)
		theme.set_constant(&"separation", &"TabRow", TAB_GAP)
		var v := floori((TAB_HEIGHT - t.styles["label"].line_height) / 2.0)
		for selected in [false, true]:
			var type := &"TabSelected" if selected else &"Tab"
			var styles := {}
			for state in ["normal", "hover", "pressed", "disabled"]:
				var sb := _grained(_bv("tab_%s%s" % ["selected_" if selected else "", state]))
				sb.fill_top = c("surface-100" if selected else "surface-200")
				sb.fill_bottom = sb.fill_top
				sb.corner_radius = radius(2)
				sb.round_bottom = false
				sb.border_width = stroke("hair")
				sb.border_color = c("brass-700" if selected else "iron-500")
				sb.edge_bottom_color = c("surface-100" if selected else "brass-700")
				if selected:
					sb.bevel_top_color = c("brass-300")
					sb.bevel_top_width = TAB_TOP_EDGE
				_margins(sb, space(4), v)
				styles[state] = sb
			_button_type(type, styles, c("accent-text" if selected else "ink-muted"))
			if not selected:
				for state in ["hover_", "hover_pressed_"]:
					theme.set_color(StringName("font_%scolor" % state), type, c("ink"))

	func _small_buttons() -> void:
		var v := floori((BUTTON_SM_HEIGHT - t.styles["label"].line_height) / 2.0)
		var plates := {
			&"SmallButton": _plate("small_button", c("brass-300"), c("brass-500"), c("brass-900"), Color(0, 0, 0, 0)),
			&"SmallIronButton": _plate("small_iron_button", c("iron-500"), c("iron-700"), c("brass-700"), Color(c("brass-100"), IRON_BEVEL_ALPHA)),
		}
		for type in plates:
			for state in plates[type]:
				var sb: BvStyleBox = plates[type][state]
				_margins(sb, space(4), v, BUTTON_PRESS if state == "pressed" else 0)
				theme.set_stylebox(StringName(state), type, sb)
			theme.set_stylebox(&"hover_pressed", type, plates[type].pressed)
			theme.set_font_size(&"font_size", type, BUTTON_SM_FONT_SIZE)

	## A gradient texture of [param stops] ([[token, offset], …]),
	## [constant PORTHOLE_TEXTURE] pixels square.
	func _gradient_texture(id: String, stops: Array) -> GradientTexture2D:
		var gradient := Gradient.new()
		var colors := PackedColorArray()
		var offsets := PackedFloat32Array()
		for stop in stops:
			colors.append(stop[0] if stop[0] is Color else c(stop[0]))
			offsets.append(stop[1])
		gradient.colors = colors
		gradient.offsets = offsets
		_id(gradient, id + "_gradient")
		var tex := GradientTexture2D.new()
		tex.gradient = gradient
		tex.width = PORTHOLE_TEXTURE
		tex.height = PORTHOLE_TEXTURE
		return _id(tex, id)

	## A radial gradient texture lit at [param center], reaching the
	## farthest corner (radial-gradient(circle at …)) times [param reach].
	func _radial_texture(id: String, stops: Array, center: Vector2, reach := 1.0) -> GradientTexture2D:
		var tex := _gradient_texture(id, stops)
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = center
		var far := 0.0
		for corner in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
			far = maxf(far, center.distance_to(corner))
		tex.fill_to = center + Vector2(far * reach, 0)
		return tex

	func _dialogue() -> void:
		var panel := panel_style("dialogue")
		panel.corner_radius = radius(DIALOGUE_RADIUS)
		theme.set_stylebox(&"panel", &"Dialogue", panel)

		# The porthole: the bezel is the brass frame's 145° gradient across
		# the disc, the well and gloss radial gradients inside it.
		var bezel := _gradient_texture("porthole_bezel", FRAME_STOPS)
		var angle := deg_to_rad(145.0)
		var dir := Vector2(sin(angle), -cos(angle))
		var half := (absf(dir.x) + absf(dir.y)) * 0.5
		bezel.fill_from = Vector2(0.5, 0.5) - dir * half
		bezel.fill_to = Vector2(0.5, 0.5) + dir * half
		theme.set_icon(&"bezel", &"Porthole", bezel)
		theme.set_icon(&"well", &"Porthole", _radial_texture("porthole_well", PORTHOLE_WELL, PORTHOLE_WELL_CENTER))
		var gloss := Color(c("vellum-100"), PORTHOLE_GLOSS_ALPHA)
		theme.set_icon(&"gloss", &"Porthole", _radial_texture("porthole_gloss", [[gloss, 0.0], [Color(gloss, 0.0), 1.0]], PORTHOLE_GLOSS_CENTER, PORTHOLE_GLOSS_REACH))
		var rivet_stops: Array = PORTHOLE_RIVET_STOPS.duplicate()
		rivet_stops.append([Color(c("brass-900"), 0.0), 1.0])
		theme.set_icon(&"rivet", &"Porthole", _radial_texture("porthole_rivet", rivet_stops, Vector2(0.5, 0.5), 0.5 / Vector2(0.5, 0.5).length()))
		theme.set_color(&"line_color", &"Porthole", c("brass-900"))
		theme.set_constant(&"bezel", &"Porthole", PORTHOLE_BEZEL)
		theme.set_constant(&"rivet_size", &"Porthole", PORTHOLE_RIVET)
		var shadow := _bv("porthole_shadow")
		shadow.fill_top = c("brass-700")
		shadow.fill_bottom = shadow.fill_top
		shadow.corner_radius = t.radius["radius-pill"]
		_drop(shadow)
		theme.set_stylebox(&"shadow", &"Porthole", shadow)

		var plate := _grained(_bv("nameplate"))
		plate.fill_top = c("brass-300")
		plate.fill_bottom = c("brass-500")
		plate.corner_radius = radius(1)
		plate.border_width = stroke("hair")
		plate.border_color = c("brass-900")
		_bevel(plate)
		_shadow_below(plate, NAMEPLATE_SHADOW_ALPHA, NAMEPLATE_SHADOW_OFFSET, NAMEPLATE_SHADOW_BLUR)
		_margins(plate, space(3), NAMEPLATE_PAD_V)
		theme.set_stylebox(&"panel", &"Nameplate", plate)
		for type in [&"NameplateName", &"NameplateRole"]:
			_text_style(type, "label" if type == &"NameplateName" else "flavor", "on-brass")
			theme.set_color(&"font_shadow_color", type, Color(c("brass-100"), NAMEPLATE_TEXT_SHADOW_ALPHA))
			theme.set_constant(&"shadow_offset_x", type, 0)
			theme.set_constant(&"shadow_offset_y", type, 1)
		theme.set_font_size(&"font_size", &"NameplateRole", NAMEPLATE_ROLE_SIZE)

		theme.set_constant(&"separation", &"Thinking", THINKING_DOT)
		theme.set_constant(&"dot_size", &"Thinking", THINKING_DOT)
		theme.set_constant(&"line_height", &"Thinking", THINKING_HEIGHT)
		var dot := _flat("thinking_dot", c("accent-text"))
		dot.set_corner_radius_all(t.radius["radius-pill"])
		dot.anti_aliasing = true
		theme.set_stylebox(&"panel", &"ThinkingDot", dot)

