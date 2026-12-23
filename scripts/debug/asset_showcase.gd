extends Node3D
## Debug scene that lays out every imported model under res://assets/ on a
## ground plane, under the shared world environment, so the mixed packs can be
## judged side by side (docs/design/art-direction.md).
##
## Models are found at run time, so a newly imported model shows up without
## editing this scene. Each pack gets its own rows: characters in front, then
## the other packs from the one with the lowest tallest model to the one with
## the highest, so small props are not hidden behind buildings. Characters
## cycle through CYCLE (idle, walk, run), each starting at a different step.

const ASSETS_ROOT := "res://assets/"
const MODEL_EXTENSIONS: Array[String] = ["glb", "gltf"]

## Animations the characters cycle through, as CharacterAnimations game names.
const CYCLE: Array[StringName] = [&"idle", &"walk", &"run"]

## Seconds each animation in CYCLE plays before the next one starts.
@export var cycle_sec := 2.5
## The pack folders under res://assets/ to show; every one when empty.
@export var only_packs: Array[String] = []
## Rows wrap when they would get wider than this, in metres.
@export var row_width := 40.0
## Gap between models and between rows, in metres.
@export var gap := 1.5
## Show each model's file name above it.
@export var show_labels := true
## Camera pitch below the horizon, in degrees. The camera is placed so the
## whole layout fits in view.
@export var camera_pitch_deg := 45.0

## Every model instance, in layout order.
var models: Array[Node3D] = []
## The AnimationPlayer of each character, in CharacterAnimations order.
var character_players: Array[AnimationPlayer] = []
## How many times the characters have moved on to the next CYCLE entry.
var cycle_step := 0

var _cycle_time := 0.0

@onready var _models_root: Node3D = %Models
@onready var _camera: Camera3D = %Camera3D


func _ready() -> void:
	_lay_out()
	_frame_camera()
	_play_cycle_step()


func _process(delta: float) -> void:
	_cycle_time += delta
	if _cycle_time >= cycle_sec:
		_cycle_time -= cycle_sec
		cycle_step += 1
		_play_cycle_step()


## The CYCLE entry that the character at [param index] plays right now.
func current_animation_for(index: int) -> StringName:
	return CYCLE[(cycle_step + index) % CYCLE.size()]


## Model paths under res://assets/, grouped by pack folder, sorted by name.
## Character models come first, as their own group. A model file imported as
## something other than a scene (an animation library) is not a model. With
## [param only], only the packs it names are looked in.
static func find_model_paths(only: Array[String] = []) -> Array[PackedStringArray]:
	var groups: Array[PackedStringArray] = [PackedStringArray(CharacterAnimations.CHARACTER_SCENES)]
	var packs := Array(ResourceLoader.list_directory(ASSETS_ROOT))
	packs.sort()
	for pack: String in packs:
		if not pack.ends_with("/") or not (only.is_empty() or pack.trim_suffix("/") in only):
			continue
		var group := PackedStringArray()
		var files := Array(ResourceLoader.list_directory(ASSETS_ROOT + pack))
		files.sort()
		for file: String in files:
			var path := ASSETS_ROOT + pack + file
			if file.get_extension().to_lower() in MODEL_EXTENSIONS \
					and load(path) is PackedScene \
					and path not in CharacterAnimations.CHARACTER_SCENES:
				group.append(path)
		if not group.is_empty():
			groups.append(group)
	return groups


func _lay_out() -> void:
	var groups: Array[Array] = []
	for paths in find_model_paths(only_packs):
		var group: Array[Node3D] = []
		for path in paths:
			group.append(_instantiate(path))
		groups.append(group)
	var packs := groups.slice(1)
	packs.sort_custom(func(a: Array, b: Array) -> bool: return _max_height(a) < _max_height(b))
	var z := 0.0
	for group: Array in [groups[0]] + packs:
		var row: Array[Node3D] = []
		var row_x := 0.0
		for model: Node3D in group:
			var size := _local_aabb(model).size
			if not row.is_empty() and row_x + size.x > row_width:
				z = _place_row(row, z)
				row = []
				row_x = 0.0
			row.append(model)
			row_x += size.x + gap
		if not row.is_empty():
			z = _place_row(row, z)
		z -= gap


## Points the camera at the middle of the layout from the front, far enough
## back that the layout's footprint fits in view.
func _frame_camera() -> void:
	var bounds := AABB()
	for i in models.size():
		var box := models[i].transform * _local_aabb(models[i])
		bounds = box if i == 0 else bounds.merge(box)
	var half_v := deg_to_rad(_camera.fov) / 2.0
	var viewport_size := get_viewport().get_visible_rect().size
	var aspect := viewport_size.x / maxf(viewport_size.y, 1.0)
	var half_h := atan(tan(half_v) * aspect)
	var pitch := deg_to_rad(camera_pitch_deg)
	var half_depth := bounds.size.z / 2.0
	# Far enough for the full width at the centre, and for the front edge to
	# stay above the bottom of the view.
	var distance := 1.15 * maxf(bounds.size.x / 2.0 / tan(half_h),
			half_depth * (cos(pitch) + sin(pitch) / tan(half_v)))
	var target := bounds.get_center()
	target.y = 0.0
	_camera.position = target + Vector3(0.0, sin(pitch), cos(pitch)) * distance
	_camera.look_at(target)


func _max_height(group: Array) -> float:
	var height := 0.0
	for model: Node3D in group:
		height = maxf(height, _local_aabb(model).size.y)
	return height


func _instantiate(path: String) -> Node3D:
	var model: Node3D = load(path).instantiate()
	model.name = path.get_file().get_basename()
	model.set_meta(&"source_path", path)
	_models_root.add_child(model)
	models.append(model)
	if path in CharacterAnimations.CHARACTER_SCENES:
		_hide_hand_props(model)
		var player := CharacterAnimations.find_player(model)
		if player:
			character_players.append(player)
	return model


## Places one row of models side by side, centred on x = 0, with their fronts
## at depth [param z]. Returns the depth where the next row starts.
func _place_row(row: Array[Node3D], z: float) -> float:
	var width := -gap
	var depth := 0.0
	for model in row:
		var size := _local_aabb(model).size
		width += size.x + gap
		depth = maxf(depth, size.z)
	var x := -width / 2.0
	for model in row:
		var box := _local_aabb(model)
		# Shift so the model's box sits on the ground, left edge at x.
		model.position = Vector3(x - box.position.x, -box.position.y, z - depth / 2.0 - box.get_center().z)
		x += box.size.x + gap
		if show_labels:
			_add_label(model, box)
	return z - depth - gap


func _add_label(model: Node3D, box: AABB) -> void:
	var label := Label3D.new()
	label.text = model.name
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 48
	label.outline_size = 12
	label.pixel_size = 0.008
	label.position = Vector3(box.get_center().x, box.end.y + 0.4, box.get_center().z)
	model.add_child(label)


## The bounding box of every visual under [param model], in the model's own
## space.
func _local_aabb(model: Node3D) -> AABB:
	var inverse := model.global_transform.affine_inverse()
	var box := AABB()
	var first := true
	for node in model.find_children("*", "VisualInstance3D", true, false):
		var visual := node as VisualInstance3D
		if not visual.is_visible_in_tree() or visual is Label3D:
			continue
		var visual_box := inverse * visual.global_transform * visual.get_aabb()
		box = visual_box if first else box.merge(visual_box)
		first = false
	return box


## Hides the weapons and tools the character models carry in their hand slots;
## the village does not hand them out yet.
func _hide_hand_props(model: Node) -> void:
	for slot in model.find_children("handslot*", "BoneAttachment3D", true, false):
		for child in slot.get_children():
			if child is Node3D:
				child.visible = false


func _play_cycle_step() -> void:
	for i in character_players.size():
		CharacterAnimations.play(character_players[i], current_animation_for(i), 0.2)
