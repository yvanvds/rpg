extends RefCounted
## Writes a small stand-in for a prop of tools/blender/build_detailed_props.py
## (#334): a .glb with one mesh and no levels of detail, and beside it a
## material for each of its surfaces, <id>.tres and <id>_glass.tres.

const PROP_SHADER := preload("res://scenes/world/painterly_prop.gdshader")
const GLASS_SHADER := preload("res://scenes/world/painterly_glass.gdshader")
const ALBEDO_COLOUR := Color(0.2, 0.4, 0.8)
const NORMAL_STRENGTH := 0.7


## Writes the prop at [param path], an absolute path of a .glb, with
## [param meshes] meshes (a real one has one).
static func write(path: String, meshes := 1) -> void:
	var stem := path.get_file().get_basename()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var scene := Node3D.new()
	for i in meshes:
		var mesh := ArrayMesh.new()
		for surface in 2:
			var shape := BoxMesh.new()
			shape.size = Vector3(0.8, 0.6, 0.5) * (1.0 - 0.5 * surface)
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, shape.get_mesh_arrays())
			var slot := StandardMaterial3D.new()
			slot.resource_name = stem + ("_glass" if surface == 1 else "")
			mesh.surface_set_material(surface, slot)
		var instance := MeshInstance3D.new()
		# Not the prop's name: Godot's writer would then number the material of that name.
		instance.name = "mesh_%d" % i
		instance.mesh = mesh
		scene.add_child(instance)
		instance.owner = scene
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	document.append_from_scene(scene, state)
	document.write_to_filesystem(state, path)
	scene.free()

	var prop := ShaderMaterial.new()
	prop.shader = PROP_SHADER
	prop.set_shader_parameter(&"albedo_texture", _texture(ALBEDO_COLOUR))
	prop.set_shader_parameter(&"normal_texture", _texture(Color(0.5, 0.5, 1.0)))
	prop.set_shader_parameter(&"normal_strength", NORMAL_STRENGTH)
	ResourceSaver.save(prop, path.get_basename() + ".tres")
	var glass := ShaderMaterial.new()
	glass.shader = GLASS_SHADER
	ResourceSaver.save(glass, path.get_basename() + "_glass.tres")


static func _texture(colour: Color) -> ImageTexture:
	var image := Image.create(4, 4, false, Image.FORMAT_RGB8)
	image.fill(colour)
	return ImageTexture.create_from_image(image)
