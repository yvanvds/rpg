extends GutTest
## The generated props in res://assets/mossbrook_props/ (made by
## tools/generate_props.gd): every face is wound to face out, so none is
## culled from the outside, and each model stands on y = 0 at metre scale.
## The showcase test (test_asset_showcase.gd) checks they are shown.

const DIR := "res://assets/mossbrook_props/"
## Expected height of each model in metres, within HEIGHT_TOLERANCE.
const HEIGHTS := {
	"gear_small": 0.6, "gear_medium": 1.0, "gear_large": 1.6,
	"pipe_straight": 0.32, "pipe_elbow": 1.16, "pipe_valve": 0.75,
	"boiler": 2.58, "goods_rack": 1.3, "bush_small": 0.7, "bush_large": 1.45, "bush_berries": 0.95,
}
const HEIGHT_TOLERANCE := 0.15


func _model_names() -> PackedStringArray:
	var names := PackedStringArray()
	for file in DirAccess.get_files_at(DIR):
		if file.get_extension() == "glb":
			names.append(file.get_basename())
	return names


func _meshes(model: Node) -> Array[MeshInstance3D]:
	var found: Array[MeshInstance3D] = []
	for node in model.find_children("*", "MeshInstance3D", true, false):
		found.append(node)
	return found


func test_the_expected_models_are_there() -> void:
	var names := _model_names()
	for model_name in HEIGHTS:
		assert_has(names, model_name)
	assert_eq(names.size(), HEIGHTS.size(), "no unexpected models")


func test_every_face_faces_out() -> void:
	for model_name in _model_names():
		var model: Node3D = load(DIR + model_name + ".glb").instantiate()
		var meshes := _meshes(model)
		assert_gt(meshes.size(), 0, "%s has a mesh" % model_name)
		var inward := 0
		var faces := 0
		for instance in meshes:
			var mesh := instance.mesh
			for surface in mesh.get_surface_count():
				var arrays := mesh.surface_get_arrays(surface)
				var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
				var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				for i in range(0, indices.size(), 3):
					var a := vertices[indices[i]]
					var b := vertices[indices[i + 1]]
					var c := vertices[indices[i + 2]]
					# Godot's front faces wind clockwise.
					var front := (c - a).cross(b - a)
					faces += 1
					if front.dot(normals[indices[i]]) <= 0.0:
						inward += 1
		assert_gt(faces, 0, "%s has faces" % model_name)
		assert_eq(inward, 0, "%s: faces wound against their normals" % model_name)
		model.free()


func test_models_stand_on_the_ground_at_metre_scale() -> void:
	for model_name in _model_names():
		var model: Node3D = load(DIR + model_name + ".glb").instantiate()
		add_child(model)
		var box := AABB()
		var first := true
		for instance in _meshes(model):
			var part := instance.global_transform * instance.get_aabb()
			box = part if first else box.merge(part)
			first = false
		# Bushes may sink a little into the ground; nothing may float.
		var sink := 0.1 if model_name.begins_with("bush") else 0.0
		assert_between(box.position.y, -sink - 0.01, 0.01, "%s stands on y = 0" % model_name)
		assert_almost_eq(box.size.y, HEIGHTS.get(model_name, 0.0), HEIGHT_TOLERANCE,
				"%s is %s m tall" % [model_name, HEIGHTS.get(model_name)])
		model.free()
