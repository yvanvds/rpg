extends GutTest
## Every procedural hairstyle and beard tools/blender/build_hair.py wrote to
## assets/hair/ (#43, #203; docs/DESIGN.md, "Hair and beards"), as a whole.
## An asset test (#237): tests/test_character_hair.gd tests how the game
## wears a style, on one or two. Covered here:
##
## - Every style with a data file in tools/blender/hair/ is in assets/hair/
##   with a valid sidecar, and nothing else is.
## - Each loads and attaches to a base body, skinned with the unshaped
##   body's skin, as it rides the joints (#215), drawn in strands, with
##   body shapes, and its skin binds the body's bones in their order.
## - No hairstyle comes in front of the throat (#170; kept when #206
##   retired the bust cut's own tests).

const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
## The procedural styles' data files (tools/blender/build_hair.py).
const PROCEDURAL_DIR := "res://tools/blender/hair/"
## The height of the neutral body's chin (y, metres).
const CHIN := 1.54
## In front of the throat: below the chin, in front of the neck's middle
## and this close to the middle (metres). The ends of long strands lie on
## the collarbones beside it.
const THROAT_FRONT := 0.03
const THROAT_HALF_WIDTH := 0.03

var _model: Node3D


func before_each() -> void:
	_model = BASE_BODY.instantiate()
	add_child_autofree(_model)


func _skeleton(model: Node3D = _model) -> Skeleton3D:
	return model.find_children("*", "Skeleton3D", true, false)[0]


## Every style the tool builds: build_hair.py's data files, as {id, name,
## kind}.
func _catalogue() -> Array:
	var styles := []
	for file in DirAccess.get_files_at(PROCEDURAL_DIR):
		if file.ends_with(".json"):
			var style: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PROCEDURAL_DIR + file))
			styles.append({"id": style.id, "name": style.name, "kind": style.get("kind", "hair")})
	return styles


func test_the_catalogue_and_assets_hair_hold_the_same_styles() -> void:
	var listed := {}
	for style: Dictionary in _catalogue():
		listed[style.id] = style
	assert_gt(listed.size(), 0, "%s lists styles" % PROCEDURAL_DIR)
	var found := HairStyle.ids()
	assert_eq(found.size(), listed.size(), "assets/hair/ holds every listed style and no other")
	for id: String in listed:
		assert_true(id in found, "%s is in assets/hair/" % id)
		var text := FileAccess.get_file_as_string(HairStyle.HAIR_DIR + id + ".json")
		assert_eq(HairStyle.dict_problem(JSON.parse_string(text)), "", "%s.json is valid" % id)
		var style := HairStyle.find(id)
		if style == null:
			continue
		assert_eq(style.kind, listed[id].kind, "%s's kind" % id)
		assert_eq(style.name, listed[id].name, "%s's name" % id)
		assert_true(ResourceLoader.exists(style.albedo), "%s's albedo %s exists" % [id, style.albedo])
	assert_eq(HairStyle.ids("hair").size() + HairStyle.ids("beard").size(), found.size())
	assert_gt(HairStyle.ids("beard").size(), 0)


func test_every_style_loads_and_attaches() -> void:
	CharacterAppearance.preset("human").apply(_model)
	var skeleton := _skeleton()
	var body: MeshInstance3D = skeleton.find_child("Body", true, false)
	for id in HairStyle.ids():
		var style := HairStyle.find(id)
		assert_not_null(style.get_mesh(), "%s has a mesh" % id)
		assert_true(CharacterHair.wear(_model, style), "%s is worn" % id)
		var node := CharacterHair.style_node(_model, style.kind)
		var mesh := CharacterHair.style_mesh(_model, style.kind)
		assert_not_null(mesh, "%s has its mesh on the model" % id)
		if mesh == null:
			continue
		assert_eq(node.get_parent(), skeleton, "%s is under the skeleton" % id)
		assert_eq(CharacterHair.worn(_model)[style.kind], style)
		var material := mesh.mesh.surface_get_material(0) as ShaderMaterial
		assert_eq(material.shader.resource_path, "res://scenes/characters/painterly_hair_strands.gdshader", "%s's material" % id)
		assert_eq(material.get_shader_parameter(&"shade"), style.shade)
		assert_false(node is BoneAttachment3D, "%s is not on a bone" % id)
		assert_eq(mesh.skin, CharacterAppearance.original_skin(_model),
				"%s takes the unshaped body's skin, to ride the joints" % id)
		assert_true(mesh.get_meta(CharacterAppearance.META_RIDES_JOINTS, false), "%s is marked as riding the joints" % id)
		assert_true(CharacterGear._same_binds(body.skin, style.get_skin()), "%s's skin follows the body's" % id)
		assert_gt(mesh.mesh.get_blend_shape_count(), 0, "%s carries body shapes" % id)
	assert_eq(CharacterHair.worn(_model).size(), 2, "one hairstyle and one beard at a time")
	assert_eq(_skeleton().get_children().filter(func(n: Node) -> bool: return n.name == "Hair").size(), 1)


func test_no_hairstyle_comes_in_front_of_the_throat() -> void:
	for id: String in HairStyle.ids("hair"):
		var found := 0
		for point in _style_points(id):
			if point.y < CHIN and point.z > THROAT_FRONT and absf(point.x) < THROAT_HALF_WIDTH:
				found += 1
		assert_eq(found, 0, "%s has %d vertices in front of the throat" % [id, found])


## The vertices of every level of [param id]'s committed mesh, in the
## body's space (Godot's y up, +z the front).
func _style_points(id: String) -> PackedVector3Array:
	var scene: Node = (load(HairStyle.HAIR_DIR + id + ".glb") as PackedScene).instantiate()
	var points := PackedVector3Array()
	for mesh_instance: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var placed := Transform3D.IDENTITY
		var node: Node = mesh_instance
		while node != scene:
			placed = (node as Node3D).transform * placed
			node = node.get_parent()
		for surface in mesh_instance.mesh.get_surface_count():
			for vertex: Vector3 in mesh_instance.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
				points.append(placed * vertex)
	scene.free()
	return points
