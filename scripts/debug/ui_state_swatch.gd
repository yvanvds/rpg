@tool
class_name UiStateSwatch
extends Control
## Shows one state of a button style from the theme, held still: the
## showcase (scenes/debug/ui_showcase.tscn) can't keep a real button hovered
## or pressed. It draws the theme's own stylebox and font colour for
## [member state]; "focus" draws the normal plate with the focus ring on top.

## The theme type: Button or one of its variations.
@export var button_type: StringName = &"Button":
	set(value):
		button_type = value
		_refresh()
## normal, hover, pressed, disabled or focus.
@export var state: StringName = &"normal":
	set(value):
		state = value
		_refresh()
@export var text := "":
	set(value):
		text = value
		_refresh()


func _refresh() -> void:
	update_minimum_size()
	queue_redraw()


func _font() -> Font:
	return get_theme_font(&"font", button_type)


func _font_size() -> int:
	return get_theme_font_size(&"font_size", button_type)


func _style(name: StringName) -> StyleBox:
	return get_theme_stylebox(name, button_type)


func _plate_state() -> StringName:
	return &"normal" if state == &"focus" else state


func _get_minimum_size() -> Vector2:
	var sb := _style(_plate_state())
	var text_size := _font().get_string_size(text.to_upper() if _upper() else text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size())
	return sb.get_minimum_size() + Vector2(text_size.x, _font().get_height(_font_size()))


func _upper() -> bool:
	return button_type != &"ListRow"


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var sb := _style(_plate_state())
	draw_style_box(sb, rect)
	if state == &"focus":
		draw_style_box(_style(&"focus"), rect)
	var color_name := &"font_color" if state in [&"normal", &"focus"] else StringName("font_%s_color" % state)
	var font := _font()
	var font_size := _font_size()
	var shown := text.to_upper() if _upper() else text
	var content := rect.grow_individual(-sb.get_margin(SIDE_LEFT), -sb.get_margin(SIDE_TOP), -sb.get_margin(SIDE_RIGHT), -sb.get_margin(SIDE_BOTTOM))
	var baseline := content.position.y + (content.size.y - font.get_height(font_size)) * 0.5 + font.get_ascent(font_size)
	var align := HORIZONTAL_ALIGNMENT_LEFT if button_type == &"ListRow" else HORIZONTAL_ALIGNMENT_CENTER
	draw_string(font, Vector2(content.position.x, baseline), shown, align, content.size.x, font_size, get_theme_color(color_name, button_type))
