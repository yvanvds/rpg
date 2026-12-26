extends Control
## The triage app (#135; docs/ASSET_PIPELINE.md, "Queue and triage"): steps
## through every cleaned AI-generated model not yet approved and lets the
## owner tag it, from the vocabulary in
## tools/asset_pipeline/review_tags.json, with a note. Run it with
##
##     godot --path . res://scenes/debug/asset_triage.tscn
##
## - The models: every generated model under assets/generated/ whose files
##   are draft in tools/asset_manifest.json and that has no verdict yet, or
##   was built again since it was kept ("Show triaged" lists the others that
##   have one too, to change it before it is applied; "Show approved" lists
##   the approved ones, to look at only: they take no verdict, #353).
## - The view: the model's LOD0 in the painterly prop shader (a detailed
##   prop's one mesh in its own materials, #334) under the review light, set
##   up by tools/render_cleanup_review.gd's own code. Drag
##   to turn, scroll to zoom; F, S and T show the front, side and top,
##   orthographic, and O goes back to turning it; L steps through the LODs:
##   the _LOD meshes of a cleaned model, or, of a detailed prop, the levels
##   of detail that Godot made of its one mesh at import, from the full mesh
##   to the coarsest (#352). Run godot --headless --import first, as
##   ./triage does.
## - Beside it: the source image, if it is in $RPG_ASSET_DATA; the
##   cleanup's report, each value past its bound flagged; the tags (a
##   cleanup: tag picks its defect from a list); the note (required for
##   some tags, reprompt); "already visible in the source image"; Previous
##   and Next (P and N). Each verdict is written to tools/asset_reviews.json
##   at once.
## - The queue's estimate (asset_queue.py estimate --json), refreshed after
##   each verdict: how long the laptop must stay on, the GPU hours, the
##   cost, and what the verdicts not applied yet would add.
##
## It only triages: it never starts, stops or contacts a GPU session, and
## never applies the verdicts (asset_queue.py apply-reviews does, which
## Claude runs).

## A verdict was written (or refused: [param problem] says why).
signal verdict_given(key: String, tag: String, problem: String)

const REVIEW := preload("res://tools/render_cleanup_review.gd")

## The views: turning it in perspective, or straight on.
const ORBIT := &"orbit"
const FRONT := &"front"
const SIDE := &"side"
const TOP := &"top"
## The straight views' directions (from the model towards the camera).
const STRAIGHT := {&"front": 0, &"side": 1, &"top": 2}
## The perspective camera's field of view, and how far it starts, in the
## model's sizes.
const FOV := 35.0
const START_DISTANCE := 2.2
const START_YAW := 0.55
const START_PITCH := -0.3
const TURN_SPEED := 0.01
const ZOOM_STEP := 1.1
## How far the orbit can tilt (radians), short of straight above or below.
const PITCH_LIMIT := 1.45
## How the window's width is shared (#142): the Models list, the model
## view and the side column (Verdict over Queue Estimate). Nothing has a
## fixed size: each takes its share of whatever window the app gets.
const LIST_SHARE := 2.0
const VIEW_SHARE := 5.0
const SIDE_SHARE := 3.0
## How the side column's height is shared: Verdict over Queue Estimate.
const VERDICT_SHARE := 3.0
const ESTIMATE_SHARE := 1.0
## How the verdict's top row is shared: the source image beside the numbers.
const SOURCE_SHARE := 2.0
const NUMBERS_SHARE := 3.0
## The defect picker's text while no defect is picked.
const PICK_DEFECT := "Pick a defect…"

## The files it reads and writes; set it before the scene enters the tree
## to point it elsewhere (the tests do).
var data: AssetTriageData
## Whether models with a verdict are listed too.
var show_triaged := false
## Whether approved models are listed too (#353).
var show_approved := false
## The key of each listed row.
var keys: Array[String] = []
## Plain tag name -> its Button.
var tag_buttons := {}
## The tally tags' defects; the "Cleanup" button gives the one picked.
var defect_picker: OptionButton
var cleanup_button: Button
var note_field: LineEdit
var in_source_toggle: CheckBox
var view := ORBIT
## The LOD shown, and how many the model has.
var lod := 0
var lod_count := 0
## Whether the model shown is a prop of build_detailed_props.py: it has one
## mesh, and its LODs are the levels of detail that Godot made at import.
var detailed := false
## Whether the detailed prop shown is imported; if not, its levels are unknown.
var imported := false
## The last estimate: {estimate} or {error}.
var last_estimate := {}

var _list: BvList
var _list_window: BvWindow
var _triaged_toggle: CheckButton
var _approved_toggle: CheckButton
var _verdict_window: BvWindow
var _heading: Label
var _current: Label
var _problem: Label
var _source: TextureRect
var _source_note: Label
var _numbers: GridContainer
var _estimate_window: BvWindow
var _laptop: Label
var _gpu: Label
var _counts: Label
var _triage_line: Label
var _estimate_error: Label
var _status: Label
var _tags_row: HFlowContainer

var _viewport: SubViewport
var _view_box: SubViewportContainer
var _camera: Camera3D
var _model: Node3D
var _meshes := {}
var _box := AABB()
var _yaw := START_YAW
var _pitch := START_PITCH
var _distance := 1.0


func _ready() -> void:
	if data == null:
		data = AssetTriageData.new()
	_build()
	reload()


## Reads the files again and lists the models; the first is shown.
func reload() -> void:
	var problem := data.reload()
	_build_tags()
	_refresh_list(0)
	if problem != "":
		_problem.text = problem
	refresh_estimate()


## The key of the model shown, or "".
func current_key() -> String:
	return keys[_list.selected] if _list.selected >= 0 and _list.selected < keys.size() else ""


## Lists the triaged models too, or not.
func set_show_triaged(on: bool) -> void:
	show_triaged = on
	_triaged_toggle.set_pressed_no_signal(on)
	_refresh_list(maxi(_listed().find(current_key()), 0))


## Lists the approved models too, or not.
func set_show_approved(on: bool) -> void:
	show_approved = on
	_approved_toggle.set_pressed_no_signal(on)
	_refresh_list(maxi(_listed().find(current_key()), 0))


## Shows listed model [param index].
func select_model(index: int) -> void:
	if keys.is_empty():
		_show_model("")
		return
	_list.select(clampi(index, 0, keys.size() - 1))


func next() -> void:
	select_model(_list.selected + 1)


func previous() -> void:
	select_model(_list.selected - 1)


## Gives the model shown the verdict [param tag], with the note field and
## the "already visible in the source image" toggle, writes it, and moves
## on (a model with a verdict leaves the list unless triaged ones are
## shown). Returns "" or why it was refused.
func give_verdict(tag: String) -> String:
	var key := current_key()
	var problem := "no model to triage" if key == "" else data.set_verdict(key, tag, note_field.text,
		in_source_toggle.button_pressed)
	_problem.text = problem
	verdict_given.emit(key, tag, problem)
	if problem != "":
		return problem
	note_field.text = ""
	in_source_toggle.button_pressed = false
	var index := _list.selected
	_refresh_list(index + 1 if show_triaged else index)
	refresh_estimate()
	return ""


## Gives the defect picked in [member defect_picker] (a cleanup: tag).
## Nothing is written while no defect is picked (#142).
func give_defect() -> String:
	if defect_picker.selected < 0:
		_problem.text = "Pick a defect first."
		return "no defect picked"
	return give_verdict(defect_picker.get_item_metadata(defect_picker.selected))


## Runs the estimate again and shows it, or its error.
func refresh_estimate() -> void:
	last_estimate = data.estimate()
	var failed := last_estimate.has("error")
	_estimate_error.visible = failed
	for label: Label in [_laptop, _gpu, _counts, _triage_line]:
		label.visible = not failed
	if failed:
		_estimate_error.text = "The estimate failed: %s" % last_estimate.error
		return
	var estimate: Dictionary = last_estimate.estimate
	_laptop.text = "Laptop on " + AssetTriageData.hours_text(estimate.laptop_hours)
	_gpu.text = "GPU %s, %s" % [AssetTriageData.hours_text(estimate.gpu_hours),
		AssetTriageData.cost_text(estimate.cost_usd)]
	var counts: Dictionary = estimate.get("counts", {})
	_counts.text = "%s, %s%s" % [_count(estimate.get("ready", 0), "ready request"),
		_count(counts.get("images", 0), "image"),
		(", %d waiting for a prompt" % int(estimate.need_prompt)) if estimate.get("need_prompt", 0) > 0 else ""]
	var triage: Dictionary = estimate.get("triage", {})
	if triage.get("verdicts", 0) > 0:
		var then: Dictionary = triage.then
		var withdrawals := int(triage.get("withdrawals", 0))
		_triage_line.text = ("This triage adds %s and %s%s: then laptop on %s, GPU %s, %s"
			% [_count(triage.rerolls, "reroll"), _count(triage.reprompts, "reprompt"),
				(", and withdraws %s" % _count(withdrawals, "waiting request")) if withdrawals > 0 else "",
				AssetTriageData.hours_text(then.laptop_hours), AssetTriageData.hours_text(then.gpu_hours),
				AssetTriageData.cost_text(then.cost_usd)])
		for error: String in triage.get("errors", []):
			_triage_line.text += "\nApplying would stop: " + error
	else:
		_triage_line.text = "No verdicts waiting to be applied."


## "1 reroll", "2 rerolls".
static func _count(amount: Variant, noun: String) -> String:
	return "%d %s%s" % [int(amount), noun, "" if int(amount) == 1 else "s"]


## Shows the view [param which] (ORBIT, FRONT, SIDE or TOP).
func set_view(which: StringName) -> void:
	view = which
	_place_camera()


## Shows LOD [param index] (wrapping round the model's LODs).
func show_lod(index: int) -> void:
	if lod_count == 0:
		return
	lod = posmod(index, lod_count)
	for other: int in _meshes:
		(_meshes[other] as MeshInstance3D).visible = other == lod
	_update_status()


func get_list() -> BvList:
	return _list


func get_laptop_label() -> Label:
	return _laptop


func get_estimate_error_label() -> Label:
	return _estimate_error


func get_list_window() -> BvWindow:
	return _list_window


func get_verdict_window() -> BvWindow:
	return _verdict_window


func get_estimate_window() -> BvWindow:
	return _estimate_window


func get_problem_label() -> Label:
	return _problem


func get_source_note() -> Label:
	return _source_note


## The report's rows as shown: {label, text, flagged}.
func get_number_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var children := _numbers.get_children()
	for i in range(0, children.size() - 1, 2):
		var value: Label = children[i + 1]
		rows.append({label = (children[i] as Label).text, text = value.text,
			flagged = value.theme_type_variation == UiTokens.TYPE_STAT_DOWN})
	return rows


func get_model() -> Node3D:
	return _model


func get_camera() -> Camera3D:
	return _camera


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_F:
			set_view(FRONT)
		KEY_S:
			set_view(SIDE)
		KEY_T:
			set_view(TOP)
		KEY_O:
			set_view(ORBIT)
		KEY_L:
			show_lod(lod + 1)
		KEY_N:
			next()
		KEY_P:
			previous()
		_:
			return
	get_viewport().set_input_as_handled()


# --- Building -----------------------------------------------------------------


func _build() -> void:
	var background := ColorRect.new()
	background.name = "Background"
	background.color = UiTokens.SURFACE_0
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	var margin := MarginContainer.new()
	margin.name = "Margin"
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, UiTokens.SPACE_4)
	add_child(margin)
	var columns := HBoxContainer.new()
	columns.name = "Columns"
	margin.add_child(columns)
	columns.add_child(_share(_build_list_window(), LIST_SHARE, true))
	columns.add_child(_share(_build_view(), VIEW_SHARE, true))
	var side_column := VBoxContainer.new()
	side_column.name = "Side"
	columns.add_child(_share(side_column, SIDE_SHARE, true))
	side_column.add_child(_share(_build_verdict_window(), VERDICT_SHARE, false))
	side_column.add_child(_share(_build_estimate_window(), ESTIMATE_SHARE, false))


## Lets [param control] fill its share [param ratio] of its box's width
## ([param across]) or height.
static func _share(control: Control, ratio: float, across: bool) -> Control:
	if across:
		control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		control.size_flags_vertical = Control.SIZE_EXPAND_FILL
	control.size_flags_stretch_ratio = ratio
	return control


## [param content] in a scroll box that fills a window's body: it scrolls
## when the window is shorter than it, and is never wider than the window.
static func _scrolling(content: Control) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	return scroll


## A label that wraps at word boundaries (or anywhere, for a path).
static func _wrapping(label: Label, anywhere := false) -> Label:
	label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY if anywhere else TextServer.AUTOWRAP_WORD_SMART
	return label


func _build_list_window() -> BvWindow:
	_list_window = BvWindow.create("Models")
	_list_window.name = "ModelsWindow"
	_list_window.get_close_button().hide()
	var column := VBoxContainer.new()
	_triaged_toggle = CheckButton.new()
	_triaged_toggle.name = "ShowTriaged"
	_triaged_toggle.text = "Show triaged"
	_triaged_toggle.toggled.connect(set_show_triaged)
	column.add_child(_triaged_toggle)
	_approved_toggle = CheckButton.new()
	_approved_toggle.name = "ShowApproved"
	_approved_toggle.text = "Show approved"
	_approved_toggle.tooltip_text = "To look at them: an approved model takes no verdict."
	_approved_toggle.toggled.connect(set_show_approved)
	column.add_child(_approved_toggle)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_list = BvList.new()
	_list.name = "List"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.selection_changed.connect(func(index: int) -> void:
		_show_model(keys[index] if index >= 0 and index < keys.size() else ""))
	scroll.add_child(_list)
	_list_window.body.add_child(column)
	_list_window.open()
	return _list_window


func _build_view() -> Control:
	var column := VBoxContainer.new()
	column.name = "ViewColumn"
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_view_box = SubViewportContainer.new()
	_view_box.name = "View"
	_view_box.stretch = true
	_view_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_view_box.focus_mode = Control.FOCUS_CLICK
	_view_box.gui_input.connect(_on_view_input)
	column.add_child(_view_box)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	# The camera moves in each frame, and not with the physics.
	_viewport.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_viewport.msaa_3d = Viewport.MSAA_4X
	_view_box.add_child(_viewport)
	REVIEW.add_stage(_viewport)
	_camera = Camera3D.new()
	_camera.fov = FOV
	_viewport.add_child(_camera)
	_camera.current = true

	_status = Label.new()
	_status.name = "Status"
	_status.theme_type_variation = UiTokens.TYPE_BODY_MUTED
	column.add_child(_status)
	var hints := HFlowContainer.new()
	hints.name = "Keys"
	for hint: Array in [[["Drag"], "Turn"], [["Wheel"], "Zoom"], [["F", "S", "T"], "Straight views"],
			[["O"], "Orbit"], [["L"], "Next LOD"], [["P", "N"], "Previous, next"]]:
		hints.add_child(BvKeyhint.create(hint[0], hint[1]))
	column.add_child(hints)
	return column


func _build_verdict_window() -> BvWindow:
	_verdict_window = BvWindow.create("Verdict")
	_verdict_window.name = "VerdictWindow"
	_verdict_window.get_close_button().hide()
	var column := VBoxContainer.new()
	column.name = "Column"
	_heading = Label.new()
	_heading.name = "Heading"
	_heading.theme_type_variation = UiTokens.TYPE_TITLE_MD
	column.add_child(_wrapping(_heading, true))
	_current = Label.new()
	_current.name = "Current"
	_current.theme_type_variation = UiTokens.TYPE_BODY_MUTED
	column.add_child(_wrapping(_current))

	var row := HBoxContainer.new()
	row.name = "SourceAndNumbers"
	var source_column := VBoxContainer.new()
	_share(source_column, SOURCE_SHARE, true)
	_source = TextureRect.new()
	_source.name = "Source"
	# As tall as its share of the width makes it, in the image's proportions.
	_source.expand_mode = TextureRect.EXPAND_FIT_HEIGHT_PROPORTIONAL
	_source.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	source_column.add_child(_source)
	_source_note = Label.new()
	_source_note.name = "SourceNote"
	_source_note.theme_type_variation = UiTokens.TYPE_CAPTION
	source_column.add_child(_wrapping(_source_note, true))
	row.add_child(source_column)
	_numbers = GridContainer.new()
	_numbers.name = "Numbers"
	_numbers.columns = 2
	_share(_numbers, NUMBERS_SHARE, true)
	row.add_child(_numbers)
	column.add_child(row)
	column.add_child(BvDivider.new())

	_tags_row = HFlowContainer.new()
	_tags_row.name = "Tags"
	column.add_child(_tags_row)
	var defects := HBoxContainer.new()
	defects.name = "Defects"
	defect_picker = OptionButton.new()
	defect_picker.name = "DefectPicker"
	defect_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	defect_picker.item_selected.connect(func(index: int) -> void:
		defect_picker.tooltip_text = data.describe(defect_picker.get_item_metadata(index))
		cleanup_button.disabled = not _takes_verdict(current_key()))
	defects.add_child(defect_picker)
	cleanup_button = Button.new()
	cleanup_button.name = "Cleanup"
	cleanup_button.text = "CLEANUP"
	cleanup_button.theme_type_variation = UiTokens.TYPE_IRON_BUTTON
	cleanup_button.tooltip_text = "Tag the defect picked beside it."
	cleanup_button.disabled = true
	cleanup_button.pressed.connect(give_defect)
	defects.add_child(cleanup_button)
	column.add_child(defects)
	note_field = LineEdit.new()
	note_field.name = "Note"
	note_field.placeholder_text = "Note (required for some tags)"
	note_field.text_submitted.connect(func(_text: String) -> void: note_field.release_focus())
	column.add_child(note_field)
	in_source_toggle = CheckBox.new()
	in_source_toggle.name = "InSourceImage"
	in_source_toggle.text = "Already visible in the source image"
	column.add_child(in_source_toggle)
	_problem = Label.new()
	_problem.name = "Problem"
	_problem.theme_type_variation = UiTokens.TYPE_STAT_DOWN
	column.add_child(_wrapping(_problem))
	_verdict_window.body.add_child(_scrolling(column))
	var actions := _verdict_window.set_actions("NEXT", "PREVIOUS")
	actions[0].pressed.connect(next)
	actions[1].pressed.connect(previous)
	_verdict_window.open()
	return _verdict_window


func _build_estimate_window() -> BvWindow:
	_estimate_window = BvWindow.create("Queue Estimate")
	_estimate_window.name = "EstimateWindow"
	_estimate_window.get_close_button().hide()
	var column := VBoxContainer.new()
	column.name = "Column"
	_laptop = Label.new()
	_laptop.name = "Laptop"
	_laptop.theme_type_variation = UiTokens.TYPE_TITLE_LG
	column.add_child(_wrapping(_laptop))
	_gpu = Label.new()
	_gpu.name = "Gpu"
	_gpu.theme_type_variation = UiTokens.TYPE_BODY
	column.add_child(_wrapping(_gpu))
	_counts = Label.new()
	_counts.name = "Counts"
	_counts.theme_type_variation = UiTokens.TYPE_BODY_MUTED
	column.add_child(_wrapping(_counts))
	_triage_line = Label.new()
	_triage_line.name = "Triage"
	_triage_line.theme_type_variation = UiTokens.TYPE_BODY
	column.add_child(_wrapping(_triage_line))
	_estimate_error = Label.new()
	_estimate_error.name = "Error"
	_estimate_error.theme_type_variation = UiTokens.TYPE_STAT_DOWN
	_estimate_error.visible = false
	column.add_child(_wrapping(_estimate_error))
	_estimate_window.body.add_child(_scrolling(column))
	_estimate_window.open()
	return _estimate_window


## One button per plain tag and one picker entry per tally tag, from the
## vocabulary.
func _build_tags() -> void:
	for child in _tags_row.get_children():
		child.free()
	tag_buttons.clear()
	for tag in data.plain_tags():
		var button := Button.new()
		button.name = tag.capitalize().replace(" ", "")
		button.text = tag.to_upper()
		button.tooltip_text = data.describe(tag) + (" A note is required." if data.note_required(tag) else "")
		button.pressed.connect(give_verdict.bind(tag))
		_tags_row.add_child(button)
		tag_buttons[tag] = button
	defect_picker.clear()
	for tag in data.tally_tags():
		defect_picker.add_item(tag.trim_prefix(AssetTriageData.TALLY_PREFIX))
		defect_picker.set_item_metadata(defect_picker.item_count - 1, tag)
	defect_picker.get_parent().visible = defect_picker.item_count > 0
	_clear_defect()


## No defect picked, and Cleanup off until one is (#142): a default would
## tag a defect the owner never chose, and skew the tally.
func _clear_defect() -> void:
	defect_picker.select(-1)
	defect_picker.text = PICK_DEFECT
	defect_picker.tooltip_text = "The cleanup defect Cleanup tags."
	cleanup_button.disabled = true


# --- Showing a model ----------------------------------------------------------


## The models the list holds, by the two switches.
func _listed() -> Array[String]:
	return data.models(show_triaged, show_approved)


## Whether model [param key] can be tagged: there is one, and it isn't approved.
func _takes_verdict(key: String) -> bool:
	return data.model(key).get("draft", false)


## Lists the models again and selects row [param index] (clamped).
func _refresh_list(index: int) -> void:
	keys = _listed()
	_list.clear()
	for key in keys:
		var model := data.model(key)
		var aside := ""
		if model.approved:
			aside = "approved"
		elif data.verdicts.has(key):
			var verdict: Dictionary = data.verdicts[key]
			aside = "rebuilt" if data.was_rebuilt(key) else (str(verdict.tag)
				+ (" · applied" if verdict.has("applied") else ""))
		_list.add_row(model.stem, model.batch, aside)
	_list_window.set_footer_note("%d to triage" % data.models(false).size())
	if keys.is_empty():
		_show_model("")
	else:
		select_model(index)


func _show_model(key: String) -> void:
	if _model != null:
		_model.queue_free()
		_model = null
	_meshes = {}
	lod = 0
	lod_count = 0
	var enabled := key != ""
	var taggable := _takes_verdict(key)
	for button: Button in tag_buttons.values():
		button.disabled = not taggable
	defect_picker.disabled = not taggable
	note_field.editable = taggable
	in_source_toggle.visible = taggable
	_clear_defect()
	_heading.text = key if enabled else "Nothing to triage"
	_current.text = ""
	_show_numbers(key)
	_show_source(key)
	if not enabled:
		_status.text = ""
		return
	if data.verdicts.has(key):
		var verdict: Dictionary = data.verdicts[key]
		_current.text = "%s: %s, %s%s%s" % ["Rebuilt since its verdict" if data.was_rebuilt(key) else "Verdict",
			verdict.tag, verdict.date,
			(", applied " + str(verdict.applied)) if verdict.has("applied") else "",
			(": " + str(verdict.note)) if str(verdict.get("note", "")) != "" else ""]
	if data.model(key).approved:
		_current.text = "Approved, so it takes no verdict. " + _current.text
	var loaded := REVIEW.load_model(data.model(key).glb)
	if loaded.has("error"):
		_status.text = "Can't show it: %s" % loaded.error
		return
	_model = loaded.model
	_meshes = loaded.meshes
	_box = loaded.box
	detailed = loaded.detailed
	if detailed:
		_add_import_levels(data.import_levels(key))
	_viewport.add_child(_model)
	for i in range(_meshes.size()):
		if _meshes.has(i):
			lod_count = i + 1
	_yaw = START_YAW
	_pitch = START_PITCH
	_distance = _box.size.length() * START_DISTANCE
	show_lod(0)
	_place_camera()


## Makes [param levels], the levels of detail of the detailed prop shown (see
## [method AssetTriageData.import_levels]), its LODs, in place of its mesh as
## the .glb has it. With none, that mesh stays the only one.
func _add_import_levels(levels: Array[ArrayMesh]) -> void:
	imported = not levels.is_empty()
	var full: MeshInstance3D = _meshes[0]
	for i in levels.size():
		var instance := full
		if i > 0:
			instance = MeshInstance3D.new()
			instance.name = "Level%d" % (i + 1)
			instance.transform = full.transform
			instance.visible = false
			full.get_parent().add_child(instance)
		instance.mesh = levels[i]
		for surface in levels[i].get_surface_count():
			# The imported mesh's own materials, on every level.
			instance.set_surface_override_material(surface, null)
		_meshes[i] = instance


func _show_numbers(key: String) -> void:
	for child in _numbers.get_children():
		child.free()
	if key == "":
		return
	for row in data.numbers(key):
		var name_label := Label.new()
		name_label.text = row.label
		name_label.theme_type_variation = UiTokens.TYPE_UI_LABEL
		name_label.uppercase = true
		_numbers.add_child(name_label)
		var value := Label.new()
		value.text = row.text + ("  (past its bound)" if row.flagged else "")
		value.theme_type_variation = UiTokens.TYPE_STAT_DOWN if row.flagged else UiTokens.TYPE_BODY
		value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_numbers.add_child(value)


func _show_source(key: String) -> void:
	_source.texture = null
	_source_note.text = ""
	if key == "":
		return
	var path := data.source_image_path(key)
	var image := Image.load_from_file(path) if FileAccess.file_exists(path) else null
	if image == null:
		_source_note.text = "No source image at %s" % path
		return
	_source.texture = ImageTexture.create_from_image(image)
	_source_note.text = "Source image"


func _update_status() -> void:
	if lod_count == 0:
		return
	var mesh := (_meshes[lod] as MeshInstance3D).mesh as ArrayMesh
	var triangles := 0
	for surface in mesh.get_surface_count():
		var indices := mesh.surface_get_array_index_len(surface)
		triangles += (indices if indices > 0 else mesh.surface_get_array_len(surface)) / 3
	var which := "LOD%d of %d" % [lod, lod_count]
	if detailed and not imported:
		which = "Full mesh (not imported, so its levels are unknown)"
	elif detailed and lod_count == 1:
		which = "Full mesh (Godot made no levels at import)"
	elif detailed:
		which = "Level %d of %d%s" % [lod + 1, lod_count, " (full mesh)" if lod == 0 else ""]
	_status.text = "%s, %d triangles. %s view." % [which, triangles, String(view).capitalize()]


func _place_camera() -> void:
	if _model == null:
		return
	var center := _box.get_center()
	var size := maxf(_box.size.length(), 0.001)
	_camera.far = size * 50.0
	_camera.near = size * 0.01
	if view == ORBIT:
		_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		var direction := Vector3(sin(_yaw) * cos(_pitch), -sin(_pitch), cos(_yaw) * cos(_pitch))
		_camera.position = center + direction * _distance
		_camera.look_at(center, Vector3.UP)
	else:
		var direction: Vector3 = REVIEW.ORTHO_VIEWS[STRAIGHT[view]]
		_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		_camera.size = size * (1.0 + REVIEW.MARGIN) * _distance / (size * START_DISTANCE)
		_camera.position = center + direction * size * 5.0
		_camera.look_at(center, REVIEW.camera_up(direction))
	_update_status()


func _on_view_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion != null and motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
		view = ORBIT
		_yaw -= motion.relative.x * TURN_SPEED
		_pitch = clampf(_pitch + motion.relative.y * TURN_SPEED, -PITCH_LIMIT, PITCH_LIMIT)
		_place_camera()
		accept_event()
		return
	var button := event as InputEventMouseButton
	if button != null and button.pressed:
		if button.button_index == MOUSE_BUTTON_WHEEL_UP:
			_distance /= ZOOM_STEP
		elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_distance *= ZOOM_STEP
		else:
			return
		_place_camera()
		accept_event()
