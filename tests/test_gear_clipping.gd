extends GutTest
## The clipping checks the gear tests and tools/check_asset.gd use
## (tools/gear_clipping.gd), against
## clipping made on purpose, so it is known where it is (#210). Covered
## here:
##
## - A segment GearClipping.cross casts meets the face it crosses, however
##   short: 1 cm segments, and segments as long as find's rays (INWARD,
##   OUTWARD), from just off the posed body's 5 mm faces, all meet the face
##   under their start. Godot's own segment-triangle test, at the faces'
##   size, took most of them for parallel to the face and missed them.
## - GearClipping.find reports a sleeve sunk under the skin of the upper
##   arms at every upper-arm vertex over it, as deep as it was sunk.
## - GearClipping.weapon_through reports a rod with 1 cm edges pushed
##   through the chest, front to back, at every long edge that crosses the
##   skin.

const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
## How far from a face the segments start (metres).
const OFF := 0.0005
## How many points of the body's faces the segments are cast at, per length.
const SAMPLES := 400
## How far the sleeve is sunk under the skin (metres), and how far off that
## its depth may be measured: the sunk surface is moved a little sideways
## (JITTER), so the rays do not pass exactly through its corners, and the
## skin curves.
const SLEEVE_DEPTH := 0.005
const DEPTH_TOLERANCE := 0.001
const JITTER := Vector3(0.0003, 0.0002, -0.0001)
## The rod: its length, its radius, how many long edges run along it and how
## long its pieces are, between the rings (metres).
const ROD_LENGTH := 0.4
const ROD_RADIUS := 0.01
const ROD_SIDES := 8
const ROD_STEP := 0.01

var _model: Node3D


func before_each() -> void:
	_model = BASE_BODY.instantiate()
	add_child_autofree(_model)
	CharacterAppearance.preset("human").bake(_model)


func _skeleton() -> Skeleton3D:
	return _model.find_children("*", "Skeleton3D", true, false)[0]


func _body() -> MeshInstance3D:
	return _skeleton().find_child("Body", true, false)


func test_a_short_segment_meets_the_face_it_crosses() -> void:
	var skin := GearClipping.posed_skin(_skeleton())
	var faces := PackedVector3Array()
	for i: int in skin.indices:
		faces.append(skin.positions[i])
	var surface := GearClipping.surface(faces)
	var rng := RandomNumberGenerator.new()
	rng.seed = 210
	for length: float in [0.01, GearClipping.INWARD, GearClipping.OUTWARD]:
		var met := 0
		var cast := 0
		while cast < SAMPLES:
			var face := rng.randi_range(0, faces.size() / 3 - 1)
			var a := faces[face * 3]
			var b := faces[face * 3 + 1]
			var c := faces[face * 3 + 2]
			var across := (b - a).cross(c - a)
			if across.length() < 1e-9:
				continue
			cast += 1
			# A point well inside the face, so that no segment passes along
			# an edge or through a corner.
			var point := a + (b - a) * rng.randf_range(0.1, 0.45) + (c - a) * rng.randf_range(0.1, 0.45)
			var normal := across.normalized()
			var start := point + normal * OFF
			var hit := GearClipping.cross(surface, start, point + normal * (OFF - length))
			# Between two toes or fingers the skin of the next one can be nearer than the face itself; which faces are
			# drawn changes with the body's expression shapes, by which the bake splits it (#345).
			if not hit.is_empty() and hit.position.distance_to(start) < OFF + 0.0001:
				met += 1
		assert_eq(met, SAMPLES, "%.1f cm segments meet the face under their start: %d of %d" % [
				length * 100.0, met, SAMPLES])


func test_find_reports_a_sleeve_sunk_under_the_upper_arms() -> void:
	# The jerkin hides the torso and the shoulders, not the upper arms. Its
	# mesh is swapped for the sleeve: the faces of the body's upper arms,
	# skinned as the body is, moved in along their normals.
	assert_true(CharacterGear.wear(_model, GearPiece.find("leather_jerkin")))
	var body := _body()
	var source := body.mesh.surface_get_arrays(0)
	var colors: PackedColorArray = source[Mesh.ARRAY_COLOR]
	var arm := GearPiece.zone_names().find("upper_arms")
	var on_arm := PackedByteArray()
	on_arm.resize(colors.size())
	for i in colors.size():
		on_arm[i] = 1 if int(floor(colors[i].a * 16.0)) == arm else 0
	var rest: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
	var rest_normals: PackedVector3Array = source[Mesh.ARRAY_NORMAL]
	var sunk := PackedVector3Array()
	sunk.resize(rest.size())
	for i in rest.size():
		sunk[i] = rest[i] - rest_normals[i] * SLEEVE_DEPTH + JITTER
	# The sleeve's faces; an upper-arm vertex is over the sleeve when all
	# its faces are the sleeve's (not at its rims).
	var all: PackedInt32Array = source[Mesh.ARRAY_INDEX]
	var indices := PackedInt32Array()
	var at_rim := PackedByteArray()
	at_rim.resize(rest.size())
	for i in range(0, all.size(), 3):
		var corners := [all[i], all[i + 1], all[i + 2]]
		if on_arm[corners[0]] and on_arm[corners[1]] and on_arm[corners[2]]:
			indices.append_array(corners)
		else:
			for corner: int in corners:
				at_rim[corner] = 1
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = sunk
	arrays[Mesh.ARRAY_NORMAL] = rest_normals
	arrays[Mesh.ARRAY_BONES] = source[Mesh.ARRAY_BONES]
	arrays[Mesh.ARRAY_WEIGHTS] = source[Mesh.ARRAY_WEIGHTS]
	arrays[Mesh.ARRAY_INDEX] = indices
	var sleeve := ArrayMesh.new()
	var eight := (source[Mesh.ARRAY_BONES] as PackedInt32Array).size() == rest.size() * 8
	sleeve.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
			Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if eight else 0)
	var piece := CharacterGear.piece_mesh(_model, "chest")
	assert_eq(piece.skin, body.skin, "the sleeve is skinned as the body is")
	piece.mesh = sleeve

	var hits := GearClipping.find(_model, "chest")
	var found := {}
	for k in hits.size():
		found[hits[k]] = GearClipping.last_depths[k]
	var skin := GearClipping.posed(body, _skeleton())
	var over := 0
	var missed := 0
	var off_depth := 0
	for i in rest.size():
		if not on_arm[i] or at_rim[i]:
			continue
		over += 1
		if not found.has(skin.positions[i]):
			missed += 1
		elif absf(found[skin.positions[i]] - SLEEVE_DEPTH) > DEPTH_TOLERANCE:
			off_depth += 1
	assert_gt(over, 200, "most of the upper arms' vertices are over the sleeve")
	assert_eq(missed, 0, "the body shows through the sleeve at every one of the %d vertices over it" % over)
	assert_eq(off_depth, 0, "%.0f mm deep" % (SLEEVE_DEPTH * 1000.0))
	var zones := {}
	for zone in GearClipping.last_zones:
		zones[zone] = true
	assert_eq(zones.keys(), ["upper_arms"], "and only where the sleeve is")


func test_weapon_through_reports_a_rod_through_the_chest() -> void:
	assert_true(CharacterGear.wear(_model, GearPiece.find("sword")))
	var skeleton := _skeleton()
	var weapon := CharacterGear.piece_mesh(_model, "weapon")
	# Once the hand holds it: weapon_through places the weapon by the hand's
	# pose in the skeleton's update.
	await skeleton.skeleton_updated
	weapon.mesh = _rod()
	# Its +Y (along the rod) from back to front through the upper chest, a
	# little off the body's middle line.
	var chest := skeleton.get_bone_global_pose(skeleton.find_bone("UpperChest")).origin
	var through := Transform3D(Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN),
			chest + Vector3(0.003, 0.0, -ROD_LENGTH / 2.0))
	var hand := skeleton.get_bone_global_pose(skeleton.find_bone(CharacterGear.HAND_BONE))
	weapon.transform = (hand * (weapon.get_parent() as Node3D).transform).affine_inverse() * through

	var hits: Dictionary = await GearClipping.weapon_through(_model, PackedStringArray(["hands"]))
	assert_almost_eq(GearClipping.last_weapon_axis, Vector3.BACK, Vector3.ONE * 0.001, "the rod runs front to back")
	assert_eq(hits.keys(), ["torso"], "it passes through the torso")
	# Each long edge crosses the skin at the front and at the back, each
	# time in one 1 cm piece, which two faces share and both cast.
	assert_gte(int(hits.get("torso", 0)), ROD_SIDES * 2 * 2,
			"every long edge's crossings are found: %d edges cross the skin" % hits.get("torso", 0))
	# Out of the skeleton's update, which weapon_through resumed in, before
	# the model is freed.
	await wait_process_frames(1)


## A closed tube along +Y from 0 to ROD_LENGTH, with a ring of ROD_SIDES
## corners every ROD_STEP.
func _rod() -> ArrayMesh:
	var rings := int(round(ROD_LENGTH / ROD_STEP)) + 1
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	for ring in rings:
		for k in ROD_SIDES:
			var angle := TAU * k / ROD_SIDES
			normals.append(Vector3(cos(angle), 0.0, sin(angle)))
			vertices.append(normals[-1] * ROD_RADIUS + Vector3.UP * ring * ROD_STEP)
	var indices := PackedInt32Array()
	for ring in rings - 1:
		for k in ROD_SIDES:
			var a := ring * ROD_SIDES + k
			var b := ring * ROD_SIDES + (k + 1) % ROD_SIDES
			indices.append_array([a, a + ROD_SIDES, b, b, a + ROD_SIDES, b + ROD_SIDES])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
