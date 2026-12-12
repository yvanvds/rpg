class_name NpcNameplate
extends Node3D
## The nameplate over an NPC's head: the name in Cinzel (the title-md type
## style) in accent-text, and under it the NPC's role, when it has one, in
## the flavour style (EB Garamond italic, ink-muted). Both face the camera
## and have a dark outline, to read over the world. The text is sized in
## the world: [constant METRES_PER_PX] metres per pixel of the type style.
##
## Put it where the name's baseline goes; the role hangs below that.

## How many metres a pixel of the type styles takes up in the world.
const METRES_PER_PX := 0.01
## Font pixels drawn per type-style pixel, so the text stays sharp up close.
const OVERSAMPLE := 4
## The outline's width, in type-style pixels, and its opacity.
const OUTLINE_PX := 3
const OUTLINE_ALPHA := 0.85

## The name, and the role under it.
var name_label := Label3D.new()
var role_label := Label3D.new()


func _init() -> void:
	name_label.name = "Name"
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_style(name_label, UiTokens.TYPE_TITLE_MD, UiTokens.ACCENT_TEXT)
	add_child(name_label)
	role_label.name = "Role"
	role_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_style(role_label, UiTokens.TYPE_FLAVOR, UiTokens.INK_MUTED)
	role_label.visible = false
	add_child(role_label)


## Shows [param npc_name], and [param role] under it ("" for none). The
## role is written with a capital first letter.
func setup(npc_name: String, role := "") -> void:
	name_label.text = npc_name
	role = role.strip_edges()
	role_label.text = role.left(1).to_upper() + role.substr(1)
	role_label.visible = role != ""


func _style(label: Label3D, type: StringName, color: Color) -> void:
	var theme := ThemeDB.get_project_theme()
	if theme == null or not theme.has_font(&"font", type):
		theme = ThemeDB.get_default_theme()
	label.font = theme.get_font(&"font", type)
	label.font_size = theme.get_font_size(&"font_size", type) * OVERSAMPLE
	label.pixel_size = METRES_PER_PX / OVERSAMPLE
	label.outline_size = OUTLINE_PX * OVERSAMPLE
	label.modulate = color
	label.outline_modulate = Color(UiTokens.SURFACE_0, OUTLINE_ALPHA)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
