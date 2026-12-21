extends GutTest
## The item models tools/generate_props.gd wrote to
## res://assets/mossbrook_items/ and the gear icons
## tools/render_item_icons.gd rendered (docs/DESIGN.md, "Items"), measured.
## An asset test (#237): how the game draws and tints them is in
## tests/test_items.gd.
##
## - Every item model faces out, has one tinted surface, stands on y = 0
##   and is hand-sized.
## - No item model has overlapping coplanar faces of different colours.
## - Every gear icon's mask has more than one channel.

const WorldDataScript := preload("res://scripts/world/world_data.gd")
const ITEMS_DIR := "res://assets/mossbrook_items/"
## The worn base types (tests/test_items.gd).
const WORN: Array[String] = ["blade", "hammer", "staff", "jerkin", "breastplate", "cap", "headscarf", "helmet",
	"great_helm"]

var _world: WorldDataScript


func before_each() -> void:
	_world = autofree(WorldDataScript.new())
	_world.load_dir(WorldDataScript.DEFAULT_DIR)


func test_every_item_model_faces_out_and_stands_on_the_ground() -> void:
	var names := PackedStringArray()
	for file in DirAccess.get_files_at(ITEMS_DIR):
		if file.get_extension() == "glb":
			names.append(file.get_basename())
	assert_eq(names.size(), 21, "the item models generate_props.gd writes")
	for model_name in names:
		var model: Node3D = load(ITEMS_DIR + model_name + ".glb").instantiate()
		var inward := 0
		var faces := 0
		var tint_surfaces := 0
		for instance: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			var mesh := instance.mesh
			for surface in mesh.get_surface_count():
				if mesh.surface_get_material(surface).resource_name == ItemVisuals.TINT_MATERIAL:
					tint_surfaces += 1
				var arrays := mesh.surface_get_arrays(surface)
				var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
				var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				for i in range(0, indices.size(), 3):
					var a := vertices[indices[i]]
					var b := vertices[indices[i + 1]]
					var c := vertices[indices[i + 2]]
					faces += 1
					# Godot's front faces wind clockwise.
					if (c - a).cross(b - a).dot(normals[indices[i]]) <= 0.0:
						inward += 1
		assert_gt(faces, 0, "%s has faces" % model_name)
		assert_eq(inward, 0, "%s: faces wound against their normals" % model_name)
		assert_eq(tint_surfaces, 1, "%s has one tinted surface" % model_name)
		var box := ItemVisuals.local_aabb(model)
		assert_almost_eq(box.position.y, 0.0, 0.01, "%s stands on y = 0" % model_name)
		assert_lt(maxf(box.size.x, maxf(box.size.y, box.size.z)), 2.1, "%s is hand-sized" % model_name)
		model.free()


## Two faces of different colours lying in the same plane, facing the same
## way and overlapping z-fight: in the game, and in the icon and its mask
## (#67, the gauntlet's open end; #71, the amulet's underside).
func test_no_item_model_has_overlapping_coplanar_faces_of_different_colours() -> void:
	for file in DirAccess.get_files_at(ITEMS_DIR):
		if file.get_extension() != "glb":
			continue
		var model: Node3D = load(ITEMS_DIR + file).instantiate()
		var surfaces: Array[PackedVector3Array] = []
		for instance: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			var at := Transform3D()
			var node: Node = instance
			while node != model:
				at = (node as Node3D).transform * at
				node = node.get_parent()
			for surface in instance.mesh.get_surface_count():
				var arrays := instance.mesh.surface_get_arrays(surface)
				var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var triangles := PackedVector3Array()
				for index: int in arrays[Mesh.ARRAY_INDEX]:
					triangles.append(at * vertices[index])
				surfaces.append(triangles)
		var clashes := 0
		for s in surfaces.size():
			for t in range(s + 1, surfaces.size()):
				for i in range(0, surfaces[s].size(), 3):
					for j in range(0, surfaces[t].size(), 3):
						if _faces_overlap(surfaces[s].slice(i, i + 3), surfaces[t].slice(j, j + 3)):
							clashes += 1
		assert_eq(clashes, 0, "%s: overlapping coplanar faces of different colours" % file)
		model.free()


## Whether two triangles lie in one plane, face the same way and share some
## area (not just an edge or a corner).
func _faces_overlap(a: PackedVector3Array, b: PackedVector3Array) -> bool:
	var normal_a := (a[2] - a[0]).cross(a[1] - a[0])
	var normal_b := (b[2] - b[0]).cross(b[1] - b[0])
	if normal_a.length() < 1e-9 or normal_b.length() < 1e-9:
		return false
	normal_a = normal_a.normalized()
	if normal_a.dot(normal_b.normalized()) < 0.999:
		return false
	for p in b:
		if absf(normal_a.dot(p - a[0])) > 1e-4:
			return false
	# Separating axes in the plane: one across each edge.
	for triangle in [a, b]:
		for k in 3:
			var axis := normal_a.cross(triangle[(k + 1) % 3] - triangle[k])
			var min_a := INF
			var max_a := -INF
			var min_b := INF
			var max_b := -INF
			for p in a:
				min_a = minf(min_a, axis.dot(p))
				max_a = maxf(max_a, axis.dot(p))
			for p in b:
				min_b = minf(min_b, axis.dot(p))
				max_b = maxf(max_b, axis.dot(p))
			if minf(max_a, max_b) - maxf(min_a, min_b) < 1e-6:
				return false
	return true


func test_every_gear_icon_has_a_three_channel_mask() -> void:
	for id in WORN:
		var icon: String = _world.get_base_type(id).icon
		var mask: Image = load(WorldDataScript.icon_mask_path(icon)).get_image()
		var coloured := false
		for y in range(0, mask.get_height(), 2):
			for x in range(0, mask.get_width(), 2):
				var c := mask.get_pixel(x, y)
				coloured = coloured or absf(c.r - c.g) > 0.5 or absf(c.g - c.b) > 0.5
		assert_true(coloured, "%s's mask has more than one channel" % id)
