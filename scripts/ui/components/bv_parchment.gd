class_name BvParchment
extends PanelContainer
## Aged vellum for what the character reads in-world
## (design_system/components/Parchment): quest pages, letters, books,
## notes. A title, a meta line, the text, an objectives list and, for
## letters and official orders, a wax seal. Text on it is vellum ink. It
## holds no buttons: actions live in the surrounding BvWindow's footer.

## .bv-seal: 56 px, its centre space-5 in from the right edge, hanging
## 14 px below the page.
const SEAL_SIZE := 56
const SEAL_HANG := 14

@export var title := "":
	set(value):
		title = value
		_title.text = value
		_title.visible = value != ""
## Who gave it, where, when: "Given by Mirela Voss".
@export var meta := "":
	set(value):
		meta = value
		_meta.text = value
		_meta.visible = value != ""
@export_multiline var text := "":
	set(value):
		text = value
		_text.text = value
		_text.visible = value != ""
## Shows the wax seal (letters and official orders only).
@export var seal := false:
	set(value):
		seal = value
		queue_redraw()

var _column := VBoxContainer.new()
var _title := Label.new()
var _meta := Label.new()
var _text := Label.new()
var _objectives := VBoxContainer.new()


func _init() -> void:
	theme_type_variation = UiTokens.TYPE_PARCHMENT
	_column.name = "Page"
	add_child(_column)
	for entry in [[_title, "Title", UiTokens.TYPE_PARCHMENT_TITLE], [_meta, "Meta", UiTokens.TYPE_PARCHMENT_META], [_text, "Text", UiTokens.TYPE_PARCHMENT_BODY]]:
		var label: Label = entry[0]
		label.name = entry[1]
		label.theme_type_variation = entry[2]
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.visible = false
		_column.add_child(label)
	_objectives.name = "Objectives"
	_objectives.theme_type_variation = UiTokens.TYPE_FLUSH_COLUMN
	_objectives.visible = false
	_column.add_child(_objectives)


## Adds an objective, done or not, and returns it.
func add_objective(objective_text: String, done := false) -> BvObjective:
	var objective := BvObjective.create(objective_text, done)
	_objectives.add_child(objective)
	_objectives.visible = true
	return objective


## Replaces the objectives with [param list]: [{"text": …, "done": bool}, …].
func set_objectives(list: Array) -> void:
	for child in _objectives.get_children():
		_objectives.remove_child(child)
		child.queue_free()
	_objectives.visible = false
	for entry in list:
		add_objective(str(entry.get("text", "")), bool(entry.get("done", false)))


func get_objectives() -> Array[BvObjective]:
	var result: Array[BvObjective] = []
	for child in _objectives.get_children():
		if child is BvObjective and not child.is_queued_for_deletion():
			result.append(child)
	return result


## Adds [param control] under the text, before the objectives (a divider,
## a map, an illustration). Never a button.
func add_content(control: Control) -> void:
	_column.add_child(control)
	_column.move_child(control, _objectives.get_index())


## Adds [param control] after the objectives (a divider and a reward
## line). Never a button.
func add_footer(control: Control) -> void:
	_column.add_child(control)


## Where the seal is drawn, in local coordinates.
func get_seal_rect() -> Rect2:
	return Rect2(size.x - UiTokens.SPACE_5 - SEAL_SIZE, size.y - SEAL_SIZE + SEAL_HANG, SEAL_SIZE, SEAL_SIZE)


func _draw() -> void:
	if seal:
		draw_style_box(get_theme_stylebox(&"seal"), get_seal_rect())
