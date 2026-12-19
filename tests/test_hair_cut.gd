extends GutTest
## The cut of the hairstyles and beards tools/blender/fit_hair.py writes to
## assets/hair/ (#170; docs/DESIGN.md, "Hair and beards"), checked on the
## committed meshes, at the neutral body (they are in its space: Godot's y
## is up, +z the front):
##
## - The edges are smooth: the cut runs along a line through the bust's
##   faces, so the edge of a style turns little from one vertex to the
##   next. Cut by whole faces, it zigzagged along the triangles' edges.
## - The long wild beard keeps its length: it hangs well down the chest,
##   not just to the collar.
## - No beard keeps flaps of the bust's chest out by the shoulders.
## - No hairstyle keeps anything in front of the throat.
## - The receding long hair keeps the hair lying flat on the back of the
##   cranium, which neither its colour nor its shape tells from the scalp
##   (#172), and its front stays bald.
## - A beard that gives a "moustache" in tools/blender/hair_styles.json
##   (every beard since #176) keeps it whole, across the middle of the upper
##   lip, and wears it there: up to under the nose, not over it (#173).
## - No beard, moustache or not, lies over the nose in the middle of the
##   face (#176).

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
## The long wild beard's lowest point lies at least this far (metres) below
## the base of the neck.
const LONG_BEARD := "beard_wild_long_2"
const LONG_BEARD_REACH := 0.07
## The neutral body's neck: its base and the height of the chin (y,
## metres).
const NECK_BASE := 1.514
const CHIN := 1.54
## Below the base of the neck, a beard (braids included) lies within this
## far of the middle (x, metres); the bust's shoulders lie further out.
const BEARD_HALF_WIDTH := 0.115
## In front of the throat: below the chin, in front of the neck's middle
## and this close to the middle (metres). The ends of long strands lie on
## the collarbones beside it.
const THROAT_FRONT := 0.03
const THROAT_HALF_WIDTH := 0.03
## The receding long hair: on the back of its cranium, above the ears and
## behind the head's middle (y and z, metres), it covers at least
## RECEDING_BACK_AREA (square metres; before #172 it kept none, cut off
## at the ears, and 0.009 since), and above the ears in front of
## RECEDING_FRONT it has nothing.
const RECEDING := "hair_receding_long_3"
const ABOVE_EARS := 1.72
const BEHIND := -0.02
const RECEDING_BACK_AREA := 0.006
const RECEDING_FRONT := 0.05
## The styles' list, which marks the beards with a "moustache".
const STYLES_JSON := "res://tools/blender/hair_styles.json"
## The neutral body's upper lip, under the nose and above the mouth, in the
## middle: no further to either side than MIDDLE, from UPPER_LIP_LOW to
## UPPER_LIP_HIGH high, in front of FACE_FRONT (x, y, z, metres). A
## moustache covers at least MOUSTACHE_AREA of it (square metres; the
## handlebar moustache kept 0 before #173, only its curled tips, and the
## braided beard 0, no moustache at all; since, 9.5 and 4 cm²). The full
## beard's moustache parts under the nose, as on its bust: 1.8 cm² (0
## before #176).
const MIDDLE := 0.012
const UPPER_LIP_LOW := 1.60
const UPPER_LIP_HIGH := 1.63
const FACE_FRONT := 0.12
const MOUSTACHE_AREA := 0.00015
## In the middle, a moustache reaches up to SUBNASALE (the neutral body's
## upper lip's top, under its nose), give or take UNDER_NOSE, and stays
## below the tip of its nose, NOSE_TIP (y, metres). Fitted by the bust's
## face alone, the braided beard's moustache lay over the nose; before
## #176, the boxed, long wild and spade beards reached 4.6, 2.5 and 2.1 cm
## above the base of the nose, the boxed beard keeping its bust's nose.
const SUBNASALE := 1.625
const UNDER_NOSE := 0.01
const NOSE_TIP := 1.637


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
	var ids := HairStyle.ids()
	assert_gt(ids.size(), 0, "there are styles")
	for id: String in ids:
		var turn := _outline_turn(_mesh(id))
		total += turn
		assert_lt(turn, ANY_TURN, "%s's outline turns %.0f degrees a vertex on average" % [id, turn])
	var mean := total / maxi(ids.size(), 1)
	assert_lt(mean, SMOOTH_TURN, "the styles' outlines turn %.0f degrees a vertex on average" % mean)


func test_the_long_wild_beard_hangs_down_the_chest() -> void:
	var low := INF
	for point in _mesh(LONG_BEARD).points:
		low = minf(low, point.y)
	assert_lt(low, NECK_BASE - LONG_BEARD_REACH,
			"%s reaches %.0f cm below the base of the neck" % [LONG_BEARD, (NECK_BASE - low) * 100.0])


func test_no_beard_keeps_flaps_of_the_chest() -> void:
	for id: String in HairStyle.ids("beard"):
		var wide := 0.0
		for point in _mesh(id).points:
			if point.y < NECK_BASE:
				wide = maxf(wide, absf(point.x))
		assert_lt(wide, BEARD_HALF_WIDTH, "%s reaches %.0f cm to the side below the neck" % [id, wide * 100.0])


func test_no_hairstyle_comes_in_front_of_the_throat() -> void:
	for id: String in HairStyle.ids("hair"):
		var found := 0
		for point in _mesh(id).points:
			if point.y < CHIN and point.z > THROAT_FRONT and absf(point.x) < THROAT_HALF_WIDTH:
				found += 1
		assert_eq(found, 0, "%s has %d vertices in front of the throat" % [id, found])


func test_the_receding_hair_covers_the_back_of_the_cranium() -> void:
	var mesh := _mesh(RECEDING)
	var points: PackedVector3Array = mesh.points
	var triangles: PackedInt32Array = mesh.triangles
	var area := 0.0
	for t in range(0, triangles.size(), 3):
		var a := points[triangles[t]]
		var b := points[triangles[t + 1]]
		var c := points[triangles[t + 2]]
		var middle := (a + b + c) / 3.0
		if middle.y > ABOVE_EARS and middle.z < BEHIND:
			area += (b - a).cross(c - a).length() / 2.0
	assert_gt(area, RECEDING_BACK_AREA,
			"%s covers %.0f cm² of the back of the cranium" % [RECEDING, area * 10000.0])
	var front := 0
	for point in points:
		if point.y > ABOVE_EARS and point.z > RECEDING_FRONT:
			front += 1
	assert_eq(front, 0, "%s has %d vertices on the front of the scalp" % [RECEDING, front])


## The ids of the beards in tools/blender/hair_styles.json that give a
## "moustache".
static func moustache_ids() -> PackedStringArray:
	var found := PackedStringArray()
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(STYLES_JSON))
	if data is Dictionary:
		for style: Dictionary in data.get("styles", []):
			if style.get("kind") == "beard" and style.has("moustache"):
				found.append(style.id)
	return found


func test_a_moustache_is_whole_and_on_the_upper_lip() -> void:
	var ids := moustache_ids()
	assert_gt(ids.size(), 0, "some beards give a moustache")
	for id: String in ids:
		var mesh := _mesh(id)
		var points: PackedVector3Array = mesh.points
		var triangles: PackedInt32Array = mesh.triangles
		var area := 0.0
		for t in range(0, triangles.size(), 3):
			var a := points[triangles[t]]
			var b := points[triangles[t + 1]]
			var c := points[triangles[t + 2]]
			var middle := (a + b + c) / 3.0
			if absf(middle.x) < MIDDLE and middle.y > UPPER_LIP_LOW and middle.y < UPPER_LIP_HIGH \
					and middle.z > FACE_FRONT:
				area += (b - a).cross(c - a).length() / 2.0
		assert_gt(area, MOUSTACHE_AREA,
				"%s covers %.1f cm² of the middle of the upper lip" % [id, area * 10000.0])
		var top := _middle_top(points)
		assert_between(top, SUBNASALE - UNDER_NOSE, NOSE_TIP,
				"%s reaches %.1f cm above the base of the nose in the middle" % [id, (top - SUBNASALE) * 100.0])


## The highest point of [param points] in the middle of the face, in front
## of FACE_FRONT.
static func _middle_top(points: PackedVector3Array) -> float:
	var top := -INF
	for point in points:
		if absf(point.x) < MIDDLE and point.z > FACE_FRONT:
			top = maxf(top, point.y)
	return top


func test_no_beard_lies_over_the_nose() -> void:
	for id: String in HairStyle.ids("beard"):
		var top := _middle_top(_mesh(id).points)
		assert_lt(top, NOSE_TIP,
				"%s reaches %.1f cm above the base of the nose in the middle" % [id, (top - SUBNASALE) * 100.0])
