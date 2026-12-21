extends GutTest
## The cut of the hairstyles tools/blender/fit_hair.py writes to assets/hair/
## (#170; docs/DESIGN.md, "Hair and beards"), checked on the committed
## meshes, at the neutral body (they are in its space: Godot's y is up, +z
## the front). The receding long hair it cut (#172) is procedural since
## #203 (tests/test_long_hair.gd), and the beards since #205
## (tests/test_beards.gd, which keeps their checks of the moustache, the
## nose, the long beard and the chest). Since #221 it cuts no style at all
## (tools/blender/hair_styles.json lists none; #206 retires it), so the
## edges have nothing left to check, and the throat holds the procedural
## styles.
##
## - The edges are smooth: the cut runs along a line through the bust's
##   faces, so the edge of a style turns little from one vertex to the
##   next. Cut by whole faces, it zigzagged along the triangles' edges.
## - No hairstyle keeps anything in front of the throat (nor do the
##   procedural ones, tools/blender/build_hair.py, which are not cut).

## The turn (degrees) between one edge of a style's outline and the next,
## on average over the styles, at most, and on average over any one
## style. Cut by whole faces, the outlines turned 86 degrees a vertex on
## average (68 to 96 a style); cut through the faces, 51 (31 to 69). The
## strands' tips and the shells' own open edges turn sharply either way.
const SMOOTH_TURN := 60.0
const ANY_TURN := 75.0
## Vertices closer than this (metres) are one: glTF splits them along UV
## seams.
const WELD := 0.0001
## The height of the neutral body's chin (y, metres).
const CHIN := 1.54
## In front of the throat: below the chin, in front of the neck's middle
## and this close to the middle (metres). The ends of long strands lie on
## the collarbones beside it.
const THROAT_FRONT := 0.03
const THROAT_HALF_WIDTH := 0.03
## The styles fit_hair.py cuts.
const STYLES_JSON := "res://tools/blender/hair_styles.json"


## The vertices of [param id]'s mesh in the body's space, and its triangles
## as indices into them, welded.
func _mesh(id: String) -> Dictionary:
	var scene: Node = (load("res://assets/hair/%s.glb" % id) as PackedScene).instantiate()
	var points := PackedVector3Array()
	var triangles := PackedInt32Array()
	var index := {}
	for mesh_instance: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var placed := Transform3D.IDENTITY
		var node: Node = mesh_instance
		while node != scene:
			placed = (node as Node3D).transform * placed
			node = node.get_parent()
		for surface in mesh_instance.mesh.get_surface_count():
			var arrays := mesh_instance.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var welded := PackedInt32Array()
			for vertex in vertices:
				var point := placed * vertex
				var key := Vector3i((point / WELD).round())
				if not index.has(key):
					index[key] = points.size()
					points.append(point)
				welded.append(index[key])
			for i in indices:
				triangles.append(welded[i])
	scene.free()
	return {"points": points, "triangles": triangles}


## The mean turn (degrees) of [param mesh]'s outline: at each vertex on it
## (on exactly two of its edges that only one triangle has), the angle
## between the one edge and the next.
func _outline_turn(mesh: Dictionary) -> float:
	var points: PackedVector3Array = mesh.points
	var triangles: PackedInt32Array = mesh.triangles
	var uses := {}
	for t in range(0, triangles.size(), 3):
		for k in 3:
			var a := triangles[t + k]
			var b := triangles[t + (k + 1) % 3]
			var key := Vector2i(mini(a, b), maxi(a, b))
			uses[key] = uses.get(key, 0) + 1
	var around := {}
	for key: Vector2i in uses:
		if uses[key] == 1:
			around[key.x] = around.get(key.x, []) + [key.y]
			around[key.y] = around.get(key.y, []) + [key.x]
	var total := 0.0
	var count := 0
	for vertex: int in around:
		var ends: Array = around[vertex]
		if ends.size() != 2:
			continue
		var into := points[vertex] - points[ends[0]]
		var out := points[ends[1]] - points[vertex]
		if into.length() < WELD or out.length() < WELD:
			continue
		total += rad_to_deg(into.angle_to(out))
		count += 1
	return total / maxi(count, 1)


func test_the_cut_edges_are_smooth() -> void:
	var total := 0.0
	var ids := cut_ids()
	if ids.is_empty():
		pass_test("fit_hair.py cuts no style any more (#221)")
		return
	for id: String in ids:
		var turn := _outline_turn(_mesh(id))
		total += turn
		assert_lt(turn, ANY_TURN, "%s's outline turns %.0f degrees a vertex on average" % [id, turn])
	var mean := total / maxi(ids.size(), 1)
	assert_lt(mean, SMOOTH_TURN, "the styles' outlines turn %.0f degrees a vertex on average" % mean)


func test_no_hairstyle_comes_in_front_of_the_throat() -> void:
	for id: String in HairStyle.ids("hair"):
		var found := 0
		for point in _mesh(id).points:
			if point.y < CHIN and point.z > THROAT_FRONT and absf(point.x) < THROAT_HALF_WIDTH:
				found += 1
		assert_eq(found, 0, "%s has %d vertices in front of the throat" % [id, found])


## The ids of the styles fit_hair.py cuts, in tools/blender/hair_styles.json.
static func cut_ids() -> PackedStringArray:
	var found := PackedStringArray()
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(STYLES_JSON))
	if data is Dictionary:
		for style: Dictionary in data.get("styles", []):
			found.append(style.id)
	return found
