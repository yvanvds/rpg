class_name BvKeyhint
extends HBoxContainer
## One or more keys and the action they do, "E  Talk"
## (design_system/components/Keycap): world prompts and window footers. The
## action is one or two words, verb first.

## The most words an action label should have.
const MAX_WORDS := 2

## The keys, each shown as a BvKeycap.
@export var keys := PackedStringArray():
	set(value):
		keys = value
		_rebuild()
## What the keys do, e.g. "Talk".
@export var action := "":
	set(value):
		action = value
		if value.split(" ", false).size() > MAX_WORDS:
			push_warning("BvKeyhint: \"%s\" is more than %d words" % [value, MAX_WORDS])
		_label.text = value

var _keys := HBoxContainer.new()
var _label := Label.new()


func _init() -> void:
	theme_type_variation = UiTokens.TYPE_TIGHT_ROW
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_keys.name = "Keys"
	_keys.theme_type_variation = UiTokens.TYPE_TIGHT_ROW
	_keys.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_keys)
	_label.name = "Action"
	_label.theme_type_variation = UiTokens.TYPE_KEYHINT_LABEL
	_label.uppercase = true
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_label)


## A hint: [param key_names] (one key, or several) then [param action_text].
static func create(key_names: Variant, action_text: String) -> BvKeyhint:
	var hint := BvKeyhint.new()
	hint.keys = PackedStringArray([key_names]) if key_names is String else PackedStringArray(key_names)
	hint.action = action_text
	return hint


## The keycaps, in order.
func get_keycaps() -> Array[BvKeycap]:
	var result: Array[BvKeycap] = []
	for child in _keys.get_children():
		if child is BvKeycap and not child.is_queued_for_deletion():
			result.append(child)
	return result


func _rebuild() -> void:
	for child in _keys.get_children():
		_keys.remove_child(child)
		child.queue_free()
	for key_name in keys:
		_keys.add_child(BvKeycap.create(key_name))
