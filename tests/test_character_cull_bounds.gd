extends GutTest
## The base body's parts stay inside the boxes the renderer culls them by,
## for any look (#53). The renderer culls a skinned mesh by its bones'
## bounds: per bone, the box round the vertices it moves, as the mesh has
## them unshaped, carried by the bone's pose and bind pose, then grown by
## the instance's extra_cull_margin. Blend shapes do not move those bounds,
## so on a short body the eyes, brows and lashes were culled in a face
## close-up and the sockets showed red. Here every vertex of every part,
## skinned on the CPU for its current shape and pose, must lie inside that
## box (CullBox), live and baked.

const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
## How far outside the box a vertex may lie, in metres: rounding only.
const TOLERANCE := 0.001
## The head parts, which the bug made vanish.
const HEAD_PARTS: Array[String] = ["Eyes", "Eyebrows", "Eyelashes"]

var _model: Node3D


func before_each() -> void:
	_model = BASE_BODY.instantiate()
	add_child_autofree(_model)


func _skeleton() -> Skeleton3D:
	return _model.find_children("*", "Skeleton3D", true, false)[0]


func _mesh(part: String) -> MeshInstance3D:
	return _model.find_child(part, true, false)


## How far [param part]'s furthest vertex lies outside its cull box.
func _overshoot(part: String) -> float:
	return CullBox.overshoot(_mesh(part), _skeleton())


func _overshoot_of(mesh_instance: MeshInstance3D) -> float:
	return CullBox.overshoot(mesh_instance, _skeleton())


func _looks(values: Dictionary, race := "human") -> CharacterAppearance:
	var looks := CharacterAppearance.preset(race)
	for id: String in values:
		assert_eq(looks.set_value(id, values[id]), "", id)
	return looks


func test_a_short_body_keeps_its_eyes_brows_and_lashes_in_their_cull_boxes() -> void:
	assert_true(_looks({"height": -0.6}).apply(_model))
	for part in HEAD_PARTS:
		assert_lt(_overshoot(part), TOLERANCE, part)


func test_the_dwarf_preset_keeps_every_part_in_its_cull_box() -> void:
	assert_true(CharacterAppearance.preset("dwarf").apply(_model))
	for part in HEAD_PARTS + ["Body"]:
		assert_lt(_overshoot(part), TOLERANCE, part)


func test_extreme_looks_keep_the_head_parts_in_their_cull_boxes() -> void:
	var cases: Array[Array] = [
		["human", {"height": 1.0}],
		["human", {"height": -1.0}],
		["human", {"height": -1.0, "head_size": 1.2, "neck_length": 1.0}],
		["gnome", {"head_size": 1.1, "gnome_ears": 1.0, "gnome_nose": 1.0}],
		["goblin", {"goblin_ears": 1.0, "goblin_ear_lift": 1.0}],
		["dwarf", {"height": -1.0, "head_size": 1.2, "dwarf_build": 1.0, "neck_length": -1.0}],
		["elf", {"height": 1.0, "leg_length": 1.0}],
	]
	for case in cases:
		assert_true(_looks(case[1], case[0]).apply(_model))
		for part in HEAD_PARTS:
			assert_lt(_overshoot(part), TOLERANCE, "%s %s %s" % [part, case[0], case[1]])


func test_the_margin_follows_the_look() -> void:
	assert_true(CharacterAppearance.preset("human").apply(_model))
	var human := _mesh("Eyes").extra_cull_margin
	assert_true(_looks({"height": -0.6}).apply(_model))
	var short := _mesh("Eyes").extra_cull_margin
	assert_gt(short, human, "a shape that moves the eyes far grows their cull box")
	assert_eq(CharacterAppearance.cull_margin(_mesh("Eyes").mesh, {}), 0.0, "no shapes, no margin")


func test_a_baked_short_body_needs_no_margin() -> void:
	var source := _mesh("Eyes").mesh
	assert_true(_looks({"height": -0.6}).bake(_model))
	assert_ne(_mesh("Eyes").mesh, source, "baked")
	for part in HEAD_PARTS:
		assert_eq(_mesh(part).extra_cull_margin, 0.0, part)
		assert_lt(_overshoot(part), TOLERANCE, part)


func test_a_chest_piece_on_a_short_body_stays_in_its_cull_box() -> void:
	var looks := CharacterAppearance.preset("dwarf")
	assert_true(looks.apply(_model))
	for id in ["leather_jerkin", "iron_breastplate"]:
		# Put on after the look, then re-shaped with it on.
		assert_true(CharacterGear.wear(_model, GearPiece.find(id)), id)
		var piece := CharacterGear.piece_mesh(_model, "chest")
		assert_lt(_overshoot_of(piece), TOLERANCE, "%s worn" % id)
		assert_true(looks.apply(_model))
		assert_lt(_overshoot_of(piece), TOLERANCE, "%s re-shaped" % id)
