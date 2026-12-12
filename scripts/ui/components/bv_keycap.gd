class_name BvKeycap
extends PanelContainer
## A typewriter key, a dark face in a brass ring
## (design_system/components/Keycap): "E", "Esc", "Shift", or a gamepad
## button ("A", "LB"). Show the binding of the device in use.

## .bv-key: at least 26 px square.
const MIN_SIZE := 26

## The key's name as it is printed on the key.
@export var key := "":
	set(value):
		key = value
		_label.text = value

var _label := Label.new()


func _init() -> void:
	theme_type_variation = UiTokens.TYPE_KEYCAP
	custom_minimum_size = Vector2(MIN_SIZE, MIN_SIZE)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_label.name = "Key"
	_label.theme_type_variation = UiTokens.TYPE_KEYCAP_LABEL
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_label)


## A key labelled [param key_name].
static func create(key_name: String) -> BvKeycap:
	var keycap := BvKeycap.new()
	keycap.key = key_name
	return keycap
