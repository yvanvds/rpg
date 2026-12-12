class_name BvObjective
extends HBoxContainer
## One objective on a BvParchment: a box and its text. A done objective is
## crossed in its box AND struck through in wax red, so it reads without
## colour.

## .bv-objectives li::before: a 13 px box with a 1.5 px border; the cross
## is 16 % of the box thick.
const BOX := 13
const BOX_BORDER := 1.5
const CROSS_WIDTH := 2.0

@export var text := "":
	set(value):
		text = value
		_label.text = value
@export var done := false:
	set(value):
		done = value
		_label.theme_type_variation = UiTokens.TYPE_OBJECTIVE_DONE if value else UiTokens.TYPE_OBJECTIVE
		_strike.visible = value
		_box.queue_redraw()
		_strike.queue_redraw()

var _box := Control.new()
var _label := Label.new()
var _strike := Control.new()


func _init() -> void:
	theme_type_variation = UiTokens.TYPE_TIGHT_ROW
	_box.name = "Box"
	_box.custom_minimum_size = Vector2(BOX, BOX)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.draw.connect(_draw_box)
	add_child(_box)
	_label.name = "Text"
	_label.theme_type_variation = UiTokens.TYPE_OBJECTIVE
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_label)
	_strike.name = "Strike"
	_strike.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strike.set_anchors_preset(Control.PRESET_FULL_RECT)
	_strike.visible = false
	_strike.draw.connect(_draw_strike)
	_label.add_child(_strike)
	_label.resized.connect(_strike.queue_redraw)


static func create(objective_text: String, is_done := false) -> BvObjective:
	var objective := BvObjective.new()
	objective.text = objective_text
	objective.done = is_done
	return objective


## Whether the box is crossed.
func is_crossed() -> bool:
	return done and _box.get_theme_color(&"cross_color", _label.theme_type_variation).a > 0.0


## Whether the text is struck through.
func is_struck() -> bool:
	return _strike.visible and _label.get_theme_color(&"strike_color", _label.theme_type_variation).a > 0.0


## The strike-through line.
func get_strike() -> Control:
	return _strike


## Height of one line of the text.
func _line_height() -> float:
	var font := _label.get_theme_font(&"font")
	return font.get_height(_label.get_theme_font_size(&"font_size")) + _label.get_theme_constant(&"line_spacing")


func _draw_box() -> void:
	var type := _label.theme_type_variation
	var top := floorf((_line_height() - BOX) * 0.5) + 1.0
	var rect := Rect2(Vector2(0, top), Vector2(BOX, BOX))
	_box.draw_rect(rect.grow(-BOX_BORDER * 0.5), _label.get_theme_color(&"box_color", type), false, BOX_BORDER)
	var cross := _label.get_theme_color(&"cross_color", type)
	if done and cross.a > 0.0:
		_box.draw_line(rect.position, rect.end, cross, CROSS_WIDTH, true)
		_box.draw_line(Vector2(rect.end.x, rect.position.y), Vector2(rect.position.x, rect.end.y), cross, CROSS_WIDTH, true)


func _draw_strike() -> void:
	var color := _label.get_theme_color(&"strike_color", _label.theme_type_variation)
	var line_h := _line_height()
	var lines := maxi(_label.get_line_count(), 1)
	var font := _label.get_theme_font(&"font")
	var text_width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _label.get_theme_font_size(&"font_size")).x
	for i in lines:
		var width := _label.size.x if i < lines - 1 or lines > 1 else minf(text_width, _label.size.x)
		var y := roundf(i * line_h + line_h * 0.55)
		_strike.draw_line(Vector2(0, y), Vector2(width, y), color, 1.5)
