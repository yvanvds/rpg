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


## Stands in for the import of the prop that [method write] made at [param path]:
## a scene that [method ResourceLoader.load] finds there, with one mesh of two
## spheres, in the prop's materials, whose levels of detail Godot makes as its
## importer does; none for [param levels] false. Hold on to what it returns: the
## scene is gone with its last reference.
static func import(path: String, levels := true) -> PackedScene:
	var importer := ImporterMesh.new()
	for surface in 2:
		var shape := SphereMesh.new()
		shape.radius = 0.4 - 0.2 * surface
		shape.height = 2.0 * shape.radius
		shape.radial_segments = 48 - 24 * surface
		shape.rings = 24 - 12 * surface
		var material: Material = load(path.get_basename() + ("_glass" if surface == 1 else "") + ".tres")
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, shape.get_mesh_arrays(), [], {}, material)
	if levels:
		importer.generate_lods(60.0, 25.0, [])
	var scene := Node3D.new()
	var instance := MeshInstance3D.new()
	instance.mesh = importer.get_mesh()
	scene.add_child(instance)
	instance.owner = scene
	var packed := PackedScene.new()
	packed.pack(scene)
	scene.free()
	packed.take_over_path(ProjectSettings.localize_path(path))
	return packed


static func _texture(colour: Color) -> ImageTexture:
	var image := Image.create(4, 4, false, Image.FORMAT_RGB8)
	image.fill(colour)
	return ImageTexture.create_from_image(image)
