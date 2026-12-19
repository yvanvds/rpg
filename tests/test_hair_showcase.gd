extends GutTest
## End-to-end: every hairstyle and beard (#43; docs/DESIGN.md, "Hair and
## beards") on the human, elf and dwarf presets, drawn in the shared world
## environment, and a dwarf with a long beard over the iron breastplate
## mid-walk.
##
## - Each style goes on each preset through CharacterAppearance.apply, as
##   the creator puts it on, in a hair colour of the preset's: it is worn,
##   shows, sits on the head (a hairstyle round the head bone, a beard
##   below the eyes and in front of the neck) and is in the colour.
## - A dwarf wearing a long beard and the breastplate, baked, walks: the
##   beard shows over the breastplate (the breastplate is not in front of
##   it) at every quarter of the cycle.
##
## Run with a display (xvfb-run at 1920×1080, not --headless) to also save
## screenshots to user://screenshots/hair_*.png: a grid of every hairstyle
## and one of every beard (a row per style: the human, the elf and the
## dwarf, each from the front and the side), and the walking dwarf.

const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
const ENVIRONMENT := preload("res://scenes/env/world_environment.tscn")
const RACES: Array[String] = ["human", "elf", "dwarf"]
## A hair colour for each race's row: dark brown, flaxen and grey.
const COLOURS: Array[String] = ["#3b2a1c", "#d8c08e", "#8c8782"]
const LONG_BEARD := "beard_wild_long_2"
## A grid tile's size, in pixels, and the views of each preset in a row
## (degrees the model turns).
const TILE := 160
const VIEWS: Array[float] = [0.0, 70.0]
## How far the camera stands from a head, and the field of view.
const HEAD_DISTANCE := 1.1
const FOV := 28.0
## The head joint lies at about the height of the mouth, behind it. A
## hairstyle's middle lies within HAIR_REACH of it (a topknot's high above
## it), and no lower than HAIR_DROP below it; a beard's middle no higher
## than BEARD_RISE above it (a moustache) and no lower than BEARD_DROP
## below (metres).
const HAIR_REACH := 0.22
const HAIR_DROP := 0.05
const BEARD_RISE := 0.03
const BEARD_DROP := 0.3
## The styles' list, which marks the beards with a "moustache".
const STYLES_JSON := "res://tools/blender/hair_styles.json"
## The neutral body's middle under its nose (the base of the nose, where
## the upper lip begins) and the tip of its nose: the body vertices there
## (Godot's y up, +z the front, metres), found again on each preset by
## index, as the presets shape the one mesh.
const SUBNASALE := Vector3(0.0, 1.625, 0.1605)
const NOSE_TIP := Vector3(0.0, 1.637, 0.169)
## A moustache, in front of the face (no further back than BEHIND_LIP
## behind the base of the nose) and no further to either side than MIDDLE,
## reaches up to the base of the nose, give or take UNDER_NOSE, and stays
## below the tip of the nose (metres). Fitted by the bust's face alone, the
## braided beard's moustache lay over the nose.
const MIDDLE := 0.012
const BEHIND_LIP := 0.04
const UNDER_NOSE := 0.01

var _stage: Node3D
var _camera: Camera3D
var _models: Array[Node3D] = []
## The ids of the beards that give a "moustache".
var _moustaches := PackedStringArray()
## The body vertices at SUBNASALE and NOSE_TIP.
var _subnasale := -1
var _nose_tip := -1


func before_all() -> void:
	_stage = Node3D.new()
	add_child(_stage)
	_stage.add_child(ENVIRONMENT.instantiate())
	_camera = Camera3D.new()
	_camera.fov = FOV
	_stage.add_child(_camera)
	_camera.current = true
	for i in RACES.size():
		var model: Node3D = BASE_BODY.instantiate()
		model.position = Vector3(i * 3.0, 0.0, 0.0)
		_stage.add_child(model)
		_models.append(model)
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(STYLES_JSON))
	for style: Dictionary in data.styles:
		if style.kind == "beard" and style.has("moustache"):
			_moustaches.append(style.id)
	var rest: PackedVector3Array = _body_mesh(_models[0]).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	_subnasale = _nearest(rest, SUBNASALE)
	_nose_tip = _nearest(rest, NOSE_TIP)


func after_all() -> void:
	_stage.free()


func _skeleton(model: Node3D) -> Skeleton3D:
	return model.find_children("*", "Skeleton3D", true, false)[0]


func _body_mesh(model: Node3D) -> MeshInstance3D:
	return model.find_child(CharacterAppearance.SKIN_MESH, true, false)


## The index of the vertex of [param points] nearest [param to].
func _nearest(points: PackedVector3Array, to: Vector3) -> int:
	var found := -1
	var best := INF
	for i in points.size():
		if points[i].distance_to(to) < best:
			best = points[i].distance_to(to)
			found = i
	return found


func _head(model: Node3D) -> Vector3:
	var skeleton := _skeleton(model)
	return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(&"Head")).origin


func test_every_hairstyle_and_beard_on_each_race() -> void:
	for kind in ["hair", "beard"]:
		var ids := HairStyle.ids(kind)
		assert_gt(ids.size(), 0, "there are %s styles" % kind)
		var grid := Image.create(TILE * RACES.size() * VIEWS.size(), TILE * ids.size(), false, Image.FORMAT_RGBA8)
		for row in ids.size():
			for i in RACES.size():
				var looks := CharacterAppearance.preset(RACES[i])
				looks.hair = ids[row] if kind == "hair" else ""
				looks.beard = ids[row] if kind == "beard" else ""
				looks.hair_color = Color.html(COLOURS[i])
				assert_true(looks.apply(_models[i]), "%s on the %s" % [ids[row], RACES[i]])
				_assert_on_the_head(_models[i], kind, ids[row], RACES[i], looks.hair_color)
				for v in VIEWS.size():
					var tile := await _tile(_models[i], VIEWS[v])
					if tile != null:
						grid.blit_rect(tile, Rect2i(Vector2i.ZERO, tile.get_size()),
								Vector2i((i * VIEWS.size() + v) * TILE, row * TILE))
		_save(grid, "hair_%s_grid" % kind)


func test_a_dwarf_walks_with_a_long_beard_over_the_breastplate() -> void:
	var model: Node3D = BASE_BODY.instantiate()
	_stage.add_child(model)
	model.position = Vector3(0.0, 0.0, 6.0)
	var looks := CharacterAppearance.preset("dwarf")
	looks.hair = "hair_braided_crown_1"
	looks.beard = LONG_BEARD
	looks.hair_color = Color.html("#8c8782")
	CharacterGear.wear(model, GearPiece.find("iron_breastplate"), [Color.html("#9aa0a6")])
	assert_true(looks.bake(model))
	var beard := CharacterHair.style_mesh(model, "beard")
	assert_true(beard.is_visible_in_tree(), "the beard shows over a breastplate")
	var player := CharacterAnimations.find_player(model)
	CharacterAnimations.play(player, &"walk")
	var skeleton := _skeleton(model)
	for share in [0.0, 0.25, 0.5, 0.75]:
		player.seek(player.current_animation_length * share, true)
		var plate := GearClipping.posed(CharacterGear.piece_mesh(model, "chest"), skeleton)
		var hair := GearClipping.posed(beard, skeleton)
		var plate_front := -INF
		var below_chin := 0
		for point: Vector3 in plate.positions:
			plate_front = maxf(plate_front, point.z)
		for point: Vector3 in hair.positions:
			below_chin += 1 if point.z > plate_front else 0
		assert_gt(below_chin, 0, "at %d%% of the walk the beard reaches in front of the breastplate" % int(share * 100))
		if share == 0.5:
			player.pause()
			_camera.global_position = _head(model) + Vector3(1.2, -0.15, 1.6)
			_camera.look_at(_head(model) + Vector3(0.0, -0.25, 0.0))
			await _shot("hair_dwarf_walk")
			player.play()
	model.free()


## [param model] wears [param style_id] (of [param kind]) on its head, in
## [param color], and it shows.
func _assert_on_the_head(model: Node3D, kind: String, style_id: String, race: String, color: Color) -> void:
	var what := "%s on the %s" % [style_id, race]
	var worn := CharacterHair.worn(model)
	assert_true(worn.has(kind) and worn[kind].id == style_id, "%s is worn" % what)
	var mesh := CharacterHair.style_mesh(model, kind)
	if mesh == null:
		return
	assert_true(mesh.is_visible_in_tree(), "%s shows" % what)
	assert_eq(mesh.get_instance_shader_parameter(&"hair_color"), color, "%s is in the hair colour" % what)
	var skeleton := _skeleton(model)
	var posed := GearClipping.posed(mesh, skeleton)
	var middle := Vector3.ZERO
	for point: Vector3 in posed.positions:
		middle += point
	middle /= posed.positions.size()
	var head := skeleton.get_bone_global_pose(skeleton.find_bone(&"Head")).origin
	if kind == "hair":
		assert_lt(middle.distance_to(head), HAIR_REACH, "%s sits round the head (%.2f m off)" % [what, middle.distance_to(head)])
		assert_gt(middle.y, head.y - HAIR_DROP, "%s is on the head, not below it" % what)
	else:
		assert_between(head.y - middle.y, -BEARD_RISE, BEARD_DROP, "%s hangs from the jaw" % what)
		assert_gt(middle.z, head.z, "%s is in front of the neck" % what)
		if style_id in _moustaches:
			_assert_on_the_upper_lip(model, posed, what)


## The moustache of [param posed] (a beard on [param model], posed) lies on
## the upper lip: in the middle, it reaches up to the base of the nose and
## stays below its tip.
func _assert_on_the_upper_lip(model: Node3D, posed: Dictionary, what: String) -> void:
	var body := GearClipping.posed(_body_mesh(model), _skeleton(model))
	var base: Vector3 = body.positions[_subnasale]
	var tip: Vector3 = body.positions[_nose_tip]
	var top := -INF
	for point: Vector3 in posed.positions:
		if absf(point.x - base.x) < MIDDLE and point.z > base.z - BEHIND_LIP:
			top = maxf(top, point.y)
	assert_between(top, base.y - UNDER_NOSE, tip.y,
			"%s's moustache reaches %.1f cm above the base of the nose, below its tip (%.1f cm)"
			% [what, (top - base.y) * 100.0, (tip.y - base.y) * 100.0])


## A tile of [param model]'s head, turned [param turn] degrees, or null
## without a display.
func _tile(model: Node3D, turn: float) -> Image:
	if DisplayServer.get_name() == "headless":
		return null
	model.rotation_degrees = Vector3(0.0, turn, 0.0)
	var head := _head(model) + Vector3(0.0, 0.03, 0.0)
	_camera.global_position = head + Vector3(0.0, 0.02, HEAD_DISTANCE)
	_camera.look_at(head)
	var gut_layers := _hide_gut()
	await wait_process_frames(3)
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	_show_gut(gut_layers)
	model.rotation_degrees = Vector3.ZERO
	var side := mini(image.get_width(), image.get_height())
	var square := image.get_region(Rect2i((image.get_width() - side) / 2, (image.get_height() - side) / 2, side, side))
	square.resize(TILE, TILE)
	square.convert(Image.FORMAT_RGBA8)
	return square


func _shot(file: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var gut_layers := _hide_gut()
	await wait_process_frames(4)
	await RenderingServer.frame_post_draw
	_save(get_viewport().get_texture().get_image(), file)
	_show_gut(gut_layers)


func _save(image: Image, file: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	var path := "user://screenshots/%s.png" % file
	image.save_png(path)
	gut.p("screenshot: %s" % ProjectSettings.globalize_path(path))


func _hide_gut() -> Array[Node]:
	var layers := get_tree().root.find_children("GutLayer", "CanvasLayer", true, false)
	for layer: CanvasLayer in layers:
		layer.visible = false
	return layers


func _show_gut(layers: Array[Node]) -> void:
	for layer: CanvasLayer in layers:
		layer.visible = true
