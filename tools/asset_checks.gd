extends RefCounted
## What tools/check_asset.gd measures on an asset (docs/design/assets.md, "The
## check by hand"; #269): one function per kind, each on the asset it is given.
## The limits are the ones the approved assets were held to when they were
## made. It is neither a gate nor part of CI.
##
## Each function adds to a [Report]: a problem fails the check, a note only
## tells what was measured. The functions that dress a character put it under
## the [param stage] they are given, and take it away again.

const RenderHair := preload("res://tools/render_hair.gd")

const BASE_BODY_SCENE := "res://scenes/characters/base_body.tscn"
const RACES: Array[String] = ["human", "elf", "dwarf", "gnome", "goblin"]
## How far a model may stand above or below the ground (metres), and how far a
## bush may sink into it.
const GROUND := 0.01
const BUSH_SINK := 0.1
## The smallest face (square metres) of a farm thing of which the winding counts: at the worn end of a board the normals
## go smoothly round the edge, over faces smaller than this.
const SLIVER := 0.0001
## The longest side of an item's model (metres).
const ITEM_SIZE := 2.1

## The most triangles a gear piece may have: just above the heaviest approved
## one (the leather jerkin, 11,924).
const GEAR_TRIANGLES := 12000
## Body zones whose contact with a chest piece is the arm meeting a sleeve's
## cuff or an armhole's rim as it moves: noted, not a problem.
const OPENING_ZONES: Array[String] = ["shoulders", "upper_arms"]
## Body zones that a long top's end lies on, tucked in under the other clothes (CharacterGear.TUCKED_ZONE): noted too.
const TUCKED_IN: Array[String] = ["hips", "thighs"]
## The fist holds a weapon's handle, so the hand's own faces are not checked.
const HOLDING_ZONES: PackedStringArray = ["hands"]
const SHARES: Array[float] = [0.0, 0.25, 0.5, 0.75]
## The clips a chest piece is looked at in, and what is worn on the skin.
const CLIPS: Array[StringName] = [&"idle", &"walk"]
const UNDER_CLIPS: Array[StringName] = [&"idle", &"walk", &"run", &"swim"]

## The most triangles a hairstyle or beard may have at each level of detail
## (docs/design/hair.md).
const HAIR_TRIANGLES: Array[int] = [25000, 8000, 2500]
## The shapes that only move the joints, which a style leaves to them (#215).
const JOINT_SHAPES: Array[String] = ["leg_length_neg", "leg_length_pos", "foot_size_neg", "foot_size_pos"]
## In front of the throat: below the neutral body's chin (y), in front of the
## neck's middle (z) and this close to the middle (x), in metres (#170).
const CHIN := 1.54
const THROAT_FRONT := 0.03
const THROAT_HALF_WIDTH := 0.03
## How far (metres) a vertex may lie under the skin or a piece's surface before
## it counts as inside; how far out along the skin's normal a chest piece's
## surface may lie and still be over a vertex of hair; and how far in front of
## a beard's vertex a chest piece covers it.
const DEPTH := 0.003
const REACH := 0.03
const PIECE_REACH := 0.1
## What lies nearer to the skin of the arm than this (metres) is the lining of a sleeveless chest piece's armholes (#364):
## a sleeve goes over it.
const LINING := 0.0025
## The cell of the grid the nearest skin is looked up in (metres): a vertex
## further than this from every skin vertex is outside the body.
const CELL := 0.03
## The most of a level's vertices (LOD0, LOD1, LOD2) that may lie inside the
## body, and under a chest piece (docs/design/hair.md, #203; the beards #205,
## #230), in any of the poses.
const HAIR_LIMITS := {"body": [0.005, 0.005, 0.025], "piece": [0.05, 0.12, 0.15]}
const BEARD_LIMITS := {"body": [0.02, 0.02, 0.05], "piece": [0.02, 0.02, 0.05]}
const BEARD_TURNED_LIMITS := {"body": [0.01, 0.01, 0.02], "piece": [0.04, 0.05, 0.06]}
const HAIR_POSES: Array[Dictionary] = [
	{"name": "standing", "pose": &"idle", "share": 0.0, "head": 0.0},
	{"name": "head turned left", "pose": &"idle", "share": 0.0, "head": 45.0},
	{"name": "head turned right", "pose": &"idle", "share": 0.0, "head": -45.0},
	{"name": "walking, 25%", "pose": &"walk", "share": 0.25, "head": 0.0},
	{"name": "walking, 75%", "pose": &"walk", "share": 0.75, "head": 0.0},
]

## The AI pipeline's data (docs/ASSET_PIPELINE.md).
const KINDS := "res://tools/asset_pipeline/kinds.json"
const REVIEWS := "res://tools/asset_reviews.json"
const REVIEW_TAGS := "res://tools/asset_pipeline/review_tags.json"
const BATCHES_DIR := "res://asset_batches/"
const CLEANUP_SUFFIXES: Array[String] = [".glb", "_albedo.png", "_normal.png", "_condition.png"]
## The props that are built in more detail, and the files of each.
const DETAILED := "res://tools/blender/build_detailed_props.py"
const DETAILED_SUFFIXES: Array[String] = [".glb", "_albedo.webp", "_normal.webp", "_surface.webp", "_condition.webp"]
## How far a generated model's longest side may be off its batch's size_m, and
## its middle to the side of its origin, as a share of size_m: the cleanup drops
## loose fragments after it has scaled and placed the model.
const SIZE_OFF := 0.1
const ORIGIN_OFF := 0.15

## The smallest side of an NPC's portrait (pixels).
const PORTRAIT_SIZE := 264


## What was found on one asset.
class Report:
	var problems: Array[String] = []
	var notes: Array[String] = []

	## Adds [param problem] unless [param ok]; returns [param ok].
	func expect(ok: bool, problem: String) -> bool:
		if not ok:
			problems.append(problem)
		return ok

	func note(text: String) -> void:
		notes.append(text)


# --- Reading files ------------------------------------------------------------


## The object in the JSON file at [param path], or {} when there is none.
static func read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


## The JSON chunk of the .glb at [param path]; {} when it has none.
static func glb_json(path: String) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() < 20 or bytes.slice(0, 4).get_string_from_ascii() != "glTF":
		return {}
	var parsed: Variant = JSON.parse_string(bytes.slice(20, 20 + bytes.decode_u32(12)).get_string_from_utf8())
	return parsed if parsed is Dictionary else {}


## The model at [param path] as a new node: as Godot imported it, or read from
## the file itself when it is not imported (one outside the project). Null when
## it cannot be read.
static func load_model(path: String) -> Node3D:
	if ResourceLoader.exists(path):
		var scene := load(path) as PackedScene
		return scene.instantiate() as Node3D if scene != null else null
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(path, state) != OK:
		return null
	return document.generate_scene(state) as Node3D


static func _meshes(model: Node) -> Array[MeshInstance3D]:
	var found: Array[MeshInstance3D] = []
	for node in model.find_children("*", "MeshInstance3D", true, false):
		found.append(node)
	return found


## [param node]'s transform in [param root]'s space, in or out of the tree.
static func _placed(node: Node3D, root: Node) -> Transform3D:
	var at := Transform3D.IDENTITY
	var step: Node = node
	while step != root and step is Node3D:
		at = (step as Node3D).transform * at
		step = step.get_parent()
	return at


static func _triangles(mesh: Mesh) -> int:
	var count := 0
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var indices: Variant = arrays[Mesh.ARRAY_INDEX]
		count += (indices.size() if indices != null else arrays[Mesh.ARRAY_VERTEX].size()) / 3
	return count


## Whether the import gave [param mesh] levels of detail of its own.
static func _thinned(mesh: Mesh) -> bool:
	for surface in mesh.get_surface_count():
		if not RenderingServer.mesh_get_surface(mesh.get_rid(), surface).get("lods", []).is_empty():
			return true
	return false


# --- Props and items ------------------------------------------------------------


## A prop (tools/generate_props.gd): it has faces, all wound to face out, and
## stands on y = 0. With [param sinks], a bush, it may sink in a little. Of faces
## smaller than [param sliver] (square metres) the winding is only noted.
static func prop(model: Node3D, report: Report, sinks := false, sliver := 0.0) -> void:
	var faces := 0
	var slivers := 0
	var inward := 0
	for instance in _meshes(model):
		for surface in instance.mesh.get_surface_count():
			var arrays := instance.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for i in range(0, indices.size(), 3):
				var a := vertices[indices[i]]
				faces += 1
				# Godot's front faces wind clockwise.
				var out := (vertices[indices[i + 2]] - a).cross(vertices[indices[i + 1]] - a)
				if out.dot(normals[indices[i]]) <= 0.0:
					if out.length() / 2.0 < sliver:
						slivers += 1
					else:
						inward += 1
	if not report.expect(faces > 0, "it has no faces"):
		return
	report.expect(inward == 0, "%d of its %d faces are wound against their normals" % [inward, faces])
	if slivers > 0:
		report.note("%d faces under %.0f cm2 are wound against their normals" % [slivers, sliver * 10000.0])
	var box := ItemVisuals.local_aabb(model)
	report.note("%d triangles, %.2f x %.2f x %.2f m" % [faces, box.size.x, box.size.y, box.size.z])
	var low := -GROUND - (BUSH_SINK if sinks else 0.0)
	report.expect(box.position.y >= low and box.position.y <= GROUND,
			"it does not stand on the ground: its lowest point is at %.3f m" % box.position.y)


## An item's model: a [method prop], hand-sized, with one tinted surface and no
## faces of different colours lying in each other (they z-fight; #67, #71).
static func item(model: Node3D, report: Report) -> void:
	prop(model, report)
	var box := ItemVisuals.local_aabb(model)
	report.expect(box.get_longest_axis_size() < ITEM_SIZE,
			"it is %.2f m long; an item is under %.1f m" % [box.get_longest_axis_size(), ITEM_SIZE])
	var tinted := 0
	var surfaces: Array[PackedVector3Array] = []
	for instance in _meshes(model):
		var at := _placed(instance, model)
		for surface in instance.mesh.get_surface_count():
			var material := instance.mesh.surface_get_material(surface)
			tinted += int(material != null and material.resource_name == ItemVisuals.TINT_MATERIAL)
			var arrays := instance.mesh.surface_get_arrays(surface)
			var corners := PackedVector3Array()
			for index: int in arrays[Mesh.ARRAY_INDEX]:
				corners.append(at * arrays[Mesh.ARRAY_VERTEX][index])
			surfaces.append(corners)
	report.expect(tinted == 1, "it has %d surfaces named \"%s\"; an item has one" % [tinted, ItemVisuals.TINT_MATERIAL])
	var clashes := 0
	for s in surfaces.size():
		for t in range(s + 1, surfaces.size()):
			for i in range(0, surfaces[s].size(), 3):
				for j in range(0, surfaces[t].size(), 3):
					clashes += int(faces_overlap(surfaces[s].slice(i, i + 3), surfaces[t].slice(j, j + 3)))
	report.expect(clashes == 0, "%d pairs of faces of different colours lie in each other" % clashes)


## Whether two triangles lie in one plane, face the same way and share some
## area (not just an edge or a corner).
static func faces_overlap(a: PackedVector3Array, b: PackedVector3Array) -> bool:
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
	for triangle: PackedVector3Array in [a, b]:
		for k in 3:
			var axis := normal_a.cross(triangle[(k + 1) % 3] - triangle[k])
			var span_a := _span(a, axis)
			var span_b := _span(b, axis)
			if minf(span_a.y, span_b.y) - maxf(span_a.x, span_b.x) < 1e-6:
				return false
	return true


static func _span(points: PackedVector3Array, axis: Vector3) -> Vector2:
	var span := Vector2(INF, -INF)
	for p in points:
		span = Vector2(minf(span.x, axis.dot(p)), maxf(span.y, axis.dot(p)))
	return span


# --- What is worn on the base body --------------------------------------------------


## A base body under [param stage]; free it when done.
static func _body(stage: Node) -> Node3D:
	var model: Node3D = load(BASE_BODY_SCENE).instantiate()
	stage.add_child(model)
	return model


static func _skeleton(model: Node) -> Skeleton3D:
	return model.find_children("*", "Skeleton3D", true, false)[0]


## A gear piece: its sidecar, its triangles and, worn on the three race
## presets, that a chest piece lets no body through (standing and walking; underwear
## also running and swimming), nor the plain underwear, that underwear does not show through the
## chest pieces [param chests], and that a weapon is clear of the body and the ground. Await it.
static func gear(piece: GearPiece, sidecar: Variant, stage: Node, report: Report, chests: Array[GearPiece] = []) -> void:
	var problem := GearPiece.dict_problem(sidecar)
	if not report.expect(problem == "", "its sidecar is not valid: " + problem) \
			or not report.expect(piece != null and piece.get_mesh() != null, "its model does not load"):
		return
	var triangles := _triangles(piece.get_mesh())
	var box := piece.get_mesh().get_aabb()
	report.note("%s piece, %d triangles, %.2f x %.2f x %.2f m" % [piece.kind, triangles, box.size.x, box.size.y, box.size.z])
	report.expect(triangles <= GEAR_TRIANGLES, "%d triangles; a gear piece has at most %d" % [triangles, GEAR_TRIANGLES])
	if piece.kind == "soft":
		var model := _body(stage)
		var skin: Skin = _skeleton(model).find_child("Body", true, false).skin
		var bound := piece.get_skin() != null and CharacterGear._same_binds(skin, piece.get_skin())
		model.free()
		if report.expect(bound, "its skin does not bind the body's bones in their order"):
			_soft_gear(piece, chests, stage, report)
	elif piece.kind == "weapon":
		await _weapon(piece, stage, report)


static func _soft_gear(piece: GearPiece, chests: Array[GearPiece], stage: Node, report: Report) -> void:
	for race in RACES:
		for problem: String in _body_through(piece, CharacterAppearance.preset(race), chests, stage, report, race):
			report.problems.append(problem)
	# Extreme bodies are judged by eye, in scenes/debug/gear_fitting.tscn.
	var rng := RandomNumberGenerator.new()
	rng.seed = 39
	for race in RACES:
		for problem: String in _body_through(piece, extreme(rng, race), chests, stage, report, "an extreme " + race):
			report.note(problem)


## A look of [param race] with every slider at one end of its range.
static func extreme(rng: RandomNumberGenerator, race: String) -> CharacterAppearance:
	var looks := CharacterAppearance.random(rng, race)
	for slider in looks.definitions.sliders:
		if looks.races.applies(race, slider.id):
			var span := looks.races.slider_range(race, slider.id)
			looks.set_value(slider.id, span[0] if rng.randf() < 0.5 else span[1])
	return looks


## Where a body of [param looks] shows through [param piece], or the plain underwear
## through a chest piece, or [param piece], if it is underwear, through one of [param chests]: a line for each
## pose it does in. The arm at an opening is noted.
static func _body_through(piece: GearPiece, looks: CharacterAppearance, chests: Array[GearPiece], stage: Node,
		report: Report, who: String) -> Array[String]:
	var found: Array[String] = []
	var model := _body(stage)
	looks.bake(model)
	if piece.slot == "chest":
		CharacterGear.wear_underwear(model)
	CharacterGear.wear(model, piece)
	var openings := 0
	var deepest := 0.0
	var tucked := 0
	var sleeves: Array[float] = []
	for clip in UNDER_CLIPS if piece.slot in GearPiece.UNDER_SLOTS else CLIPS:
		for share in SHARES:
			RenderHair.pose_at(model, clip, share)
			if piece.slot == "chest":
				_note_underwear(model, "it", "on %s, %s at %d%%" % [who, clip, share * 100], found, sleeves)
			GearClipping.find(model, piece.slot)
			var zones := {}
			for i in GearClipping.last_zones.size():
				var zone := GearClipping.last_zones[i]
				if zone in OPENING_ZONES:
					openings += 1
					deepest = maxf(deepest, GearClipping.last_depths[i])
				elif piece.slot == "under_top" and zone in TUCKED_IN:
					tucked += 1
				else:
					zones[zone] = zones.get(zone, 0) + 1
			if not zones.is_empty():
				found.append("on %s, %s at %d%%, the body shows through it (vertices by zone: %s)" % [
						who, clip, share * 100, zones])
	if tucked > 0:
		report.note("on %s, the end that is tucked in lies in the skin of the hips and thighs at %d vertices" % [who, tucked])
	if openings > 0:
		report.note("on %s, the arm meets its openings at %d vertices, up to %.1f mm" % [who, openings, deepest * 1000.0])
	if piece.slot in GearPiece.UNDER_SLOTS:
		for over in chests:
			CharacterGear.wear(model, over)
			for clip in CLIPS:
				for share in SHARES:
					RenderHair.pose_at(model, clip, share)
					_note_underwear(model, over.id, "on %s, %s at %d%%" % [who, clip, share * 100], found, sleeves)
	if not sleeves.is_empty():
		report.note("on %s, a sleeve lies on the edge of a chest piece's armhole at %d vertices, up to %.1f mm" % [
				who, sleeves.size(), sleeves.max() * 1000.0])
	model.free()
	return found


## Adds to [param found] whether the underwear shows through the chest piece over it, [param what], in this pose
## ([param where]). Where a sleeve lies less than DEPTH over the edge of an armhole goes in [param sleeves] instead.
static func _note_underwear(model: Node3D, what: String, where: String, found: Array[String], sleeves: Array[float]) -> void:
	var through := _underwear_through(model, sleeves)
	if through > 0:
		found.append("%s, the underwear shows through %s (%d vertices)" % [where, what, through])


## How many vertices of the underwear of [param model], as it is posed, lie outside the chest piece over them,
## in a body zone that it does not hide. Those of a sleeve that lie less than DEPTH outside it are not counted: how far
## each does is added to [param sleeves].
static func _underwear_through(model: Node3D, sleeves: Array[float]) -> int:
	var skeleton := _skeleton(model)
	var skin := GearClipping.posed_skin(skeleton)
	var over := GearClipping.posed(CharacterGear.piece_mesh(model, "chest"), skeleton)
	var faces := PackedVector3Array()
	for index: int in over.indices:
		faces.append(over.positions[index])
	var surface := GearClipping.surface(faces)
	var through := 0
	var names := GearPiece.zone_names()
	for slot in GearPiece.UNDER_SLOTS:
		var mesh := CharacterGear.piece_mesh(model, slot)
		if mesh == null:
			continue
		var hidden: int = mesh.get_instance_shader_parameter(CharacterGear.HIDDEN_ZONES_PARAMETER)
		var points: PackedVector3Array = GearClipping.posed(mesh, skeleton).positions
		var colors: PackedColorArray = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		var nearest := _nearest(points, skin.positions)
		for n in points.size():
			var zone := int(floor(colors[n].a * 16.0))
			if nearest[n] < 0 or (hidden >> zone) & 1 != 0:
				continue
			var out: Vector3 = skin.normals[nearest[n]]
			var under := GearClipping.cross(surface, points[n] - out * 0.0005, points[n] - out * REACH)
			if under.is_empty() \
					or not GearClipping.cross(surface, points[n] + out * 0.0005, points[n] + out * REACH).is_empty():
				continue
			var at: Vector3 = under.position
			if zone < names.size() and names[zone] in OPENING_ZONES:
				if (at - skin.positions[nearest[n]]).dot(out) < LINING:
					continue
				if points[n].distance_to(at) < DEPTH:
					sleeves.append(points[n].distance_to(at))
					continue
			through += 1
	return through


static func _weapon(piece: GearPiece, stage: Node, report: Report) -> void:
	var lowest := INF
	for race in RACES:
		var model := _body(stage)
		CharacterAppearance.preset(race).bake(model)
		CharacterGear.wear(model, piece)
		for clip: StringName in [&"idle", &"walk", &"run"]:
			for share in SHARES:
				# weapon_through() returns inside the skeleton's update: pose
				# and free the model outside it.
				await stage.get_tree().process_frame
				RenderHair.pose_at(model, clip, share)
				var hits: Dictionary = await GearClipping.weapon_through(model, HOLDING_ZONES)
				var where := "on the %s, %s at %d%%" % [race, clip, share * 100]
				report.expect(hits.is_empty(), "%s, it goes through the body (edges by zone: %s)" % [where, hits])
				report.expect(GearClipping.last_weapon_low > 0.0,
						"%s, it goes into the ground (%.3f m)" % [where, GearClipping.last_weapon_low])
				lowest = minf(lowest, GearClipping.last_weapon_low)
		await stage.get_tree().process_frame
		model.free()
	report.note("held, its lowest point is %.3f m above the ground" % lowest)


## A hairstyle or beard: its sidecar, its levels of detail, its skin and
## shapes, and, on the three race presets, how much of it lies inside the body
## and under each of the chest pieces [param pieces].
static func hair(style: HairStyle, sidecar: Variant, pieces: Array[GearPiece], stage: Node, report: Report) -> void:
	var problem := HairStyle.dict_problem(sidecar)
	if not report.expect(problem == "", "its sidecar is not valid: " + problem) \
			or not report.expect(style != null and style.get_mesh() != null, "its model does not load"):
		return
	report.expect(style.lod_count() == HAIR_TRIANGLES.size(), "it has %d levels of detail, not %d" % [
			style.lod_count(), HAIR_TRIANGLES.size()])
	var counts: Array[int] = []
	for lod in mini(style.lod_count(), HAIR_TRIANGLES.size()):
		counts.append(_triangles(style.get_lod_mesh(lod)))
		report.expect(counts[lod] == style.lods[lod], "LOD%d has %d triangles, its sidecar says %d" % [
				lod, counts[lod], style.lods[lod]])
		report.expect(counts[lod] <= HAIR_TRIANGLES[lod], "LOD%d has %d triangles, at most %d" % [
				lod, counts[lod], HAIR_TRIANGLES[lod]])
		report.expect(lod == 0 or counts[lod] < counts[lod - 1], "LOD%d is not lighter than the one before" % lod)
		report.expect(not _thinned(style.get_lod_mesh(lod)),
				"LOD%d has levels of detail of Godot's own: its .import must say meshes/generate_lods=false" % lod)
	report.note("%s, triangles per level of detail: %s" % [style.kind, counts])
	var mesh := style.get_mesh()
	var shapes := range(mesh.get_blend_shape_count()).map(
			func(i: int) -> String: return String(mesh.get_blend_shape_name(i)))
	report.expect(not shapes.is_empty(), "it carries no body shapes")
	for shape in JOINT_SHAPES:
		report.expect(not shape in shapes, "it carries the shape %s, which the joints do" % shape)
	if style.kind == "hair":
		var throat := 0
		for lod in style.lod_count():
			for point: Vector3 in style.get_lod_mesh(lod).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				throat += int(point.y < CHIN and point.z > THROAT_FRONT and absf(point.x) < THROAT_HALF_WIDTH)
		report.expect(throat == 0, "%d of its vertices hang in front of the throat" % throat)

	var bare := _body(stage)
	var skin: Skin = _skeleton(bare).find_child("Body", true, false).skin
	var bound := style.get_skin() != null and CharacterGear._same_binds(skin, style.get_skin())
	bare.free()
	if not report.expect(bound, "its skin does not bind the body's bones in their order"):
		return
	# What it is worst in -> [share, where], for each level of detail.
	var worst := {}
	for race in RACES:
		var model := _body(stage)
		var looks := CharacterAppearance.preset(race)
		looks.hair = ""
		looks.beard = ""
		looks.apply(model)
		CharacterHair.wear(model, style)
		for pose in HAIR_POSES:
			RenderHair.pose_at(model, pose.pose, pose.share)
			if pose.head != 0.0:
				RenderHair.turn_head(model, pose.head)
			var limits := HAIR_LIMITS if style.kind == "hair" \
					else BEARD_TURNED_LIMITS if pose.head != 0.0 else BEARD_LIMITS
			var levels := _inside(model, style, pieces)
			for lod: int in levels:
				for what: String in levels[lod]:
					var share: float = levels[lod][what]
					var limit: float = limits["body" if what == "body" else "piece"][lod]
					report.expect(share <= limit, "on the %s, %s, %.2f%% of LOD%d lies inside the %s (at most %.1f%%)" % [
							race, pose.name, share * 100.0, lod, what, limit * 100.0])
					if share >= worst.get([what, lod], [-1.0])[0]:
						worst[[what, lod]] = [share, "%s, %s" % [race, pose.name]]
		model.free()
	for key: Array in worst:
		if key[1] == 0:
			report.note("at most %.2f%% of LOD0 inside the %s (%s)" % [worst[key][0] * 100.0, key[0], worst[key][1]]
					if worst[key][0] > 0.0 else "none of LOD0 inside the %s" % key[0])


## A style's file is quantized (glb_quantize.py; #211), a third of its size
## otherwise.
static func quantized(gltf: Dictionary, report: Report) -> void:
	report.expect("KHR_mesh_quantization" in gltf.get("extensionsRequired", []), "its file is not quantized")


## For each level of detail of the [param style] that [param model] wears: the
## share of its vertices inside the body ("body") and under each of the chest
## [param pieces], by id, in the pose the skeleton is in.
static func _inside(model: Node3D, style: HairStyle, pieces: Array[GearPiece]) -> Dictionary:
	var skeleton := _skeleton(model)
	var body := GearClipping.posed(skeleton.find_child("Body", true, false), skeleton)
	var levels := CharacterHair.style_meshes(model, style.kind)
	var points := {}
	var nearest := {}
	var found := {}
	for lod in levels.size():
		points[lod] = GearClipping.posed(levels[lod], skeleton).positions
		nearest[lod] = _nearest(points[lod], body.positions)
		var inside := 0
		for n: int in points[lod].size():
			var i: int = nearest[lod][n]
			inside += int(i >= 0 and (points[lod][n] - body.positions[i]).dot(body.normals[i]) < -DEPTH)
		found[lod] = {"body": float(inside) / points[lod].size()}
	for piece in pieces:
		CharacterGear.wear(model, piece)
		var worn := GearClipping.posed(CharacterGear.piece_mesh(model, "chest"), skeleton)
		var faces := PackedVector3Array()
		for index: int in worn.indices:
			faces.append(worn.positions[index])
		var surface := GearClipping.surface(faces)
		for lod: int in points:
			var under := 0
			for n: int in points[lod].size():
				var point: Vector3 = points[lod][n]
				if style.kind == "beard":
					# Under the chin the skin faces the collar, so a beard is
					# covered by what is in front of it (+Z).
					under += int(not GearClipping.cross(surface, point, point + Vector3.BACK * PIECE_REACH).is_empty())
				elif nearest[lod][n] >= 0:
					var normal: Vector3 = body.normals[nearest[lod][n]]
					under += int(not GearClipping.cross(surface, point + normal * DEPTH, point + normal * REACH).is_empty())
			found[lod][piece.id] = float(under) / points[lod].size()
	CharacterGear.take_off(model, "chest")
	return found


## For each of [param points], the index of the nearest of [param skin] within
## [constant CELL], or -1.
static func _nearest(points: PackedVector3Array, skin: PackedVector3Array) -> PackedInt32Array:
	var bounds := AABB(points[0], Vector3.ZERO)
	for point in points:
		bounds = bounds.expand(point)
	bounds = bounds.grow(CELL)
	var grid := {}
	for i in skin.size():
		if bounds.has_point(skin[i]):
			var key := Vector3i((skin[i] / CELL).floor())
			if not grid.has(key):
				grid[key] = PackedInt32Array()
			grid[key].append(i)
	var found := PackedInt32Array()
	found.resize(points.size())
	for n in points.size():
		var cell := Vector3i((points[n] / CELL).floor())
		var best := CELL * CELL
		found[n] = -1
		for x in range(-1, 2):
			for y in range(-1, 2):
				for z in range(-1, 2):
					for i: int in grid.get(cell + Vector3i(x, y, z), PackedInt32Array()):
						var distance := points[n].distance_squared_to(skin[i])
						if distance < best:
							best = distance
							found[n] = i
	return found


## The base body's file: every sparse accessor has a byteOffset, without which
## VTK's glTF loader crashes the file manager's thumbnailer (#48).
static func base_body(gltf: Dictionary, report: Report) -> void:
	var sparse := 0
	var missing := 0
	for accessor: Dictionary in gltf.get("accessors", []):
		if accessor.has("sparse"):
			sparse += 1
			for part: String in ["indices", "values"]:
				missing += int(not accessor.sparse[part].has("byteOffset"))
	report.expect(sparse > 0, "it has no sparse accessors, which hold the body shapes")
	report.expect(missing == 0, "%d sparse parts have no byteOffset" % missing)
	report.note("check what is worn on it too: --worn")


# --- The AI pipeline's models ------------------------------------------------------


## A model tools/blender/cleanup_generated.py wrote to [param path], with its
## manifest [param entry]: its four files, its textures beside it, its levels of
## detail within its batch's ceiling, its size and its origin.
static func generated(path: String, entry: Dictionary, report: Report) -> void:
	if entry.get("tool") == DETAILED:
		detailed(path, entry, report)
		return
	var stem := path.get_basename()
	for suffix in CLEANUP_SUFFIXES:
		report.expect(FileAccess.file_exists(stem + suffix), "%s is missing" % (stem + suffix).get_file())
	var uris: Array[String] = []
	for image: Dictionary in glb_json(path).get("images", []):
		report.expect(not image.has("bufferView"), "it embeds the image %s" % image.get("name", "?"))
		uris.append(image.get("uri", ""))
	uris.sort()
	var name := stem.get_file()
	report.expect(uris == ([name + "_albedo.png", name + "_normal.png"] as Array[String]),
			"it references the textures %s, not its albedo and its normal map" % [uris])

	var wanted := batch_asset(entry)
	if report.expect(not wanted.is_empty(), "its batch %s has no asset %s" % [entry.get("batch"), entry.get("id")]):
		var model := load_model(path)
		if report.expect(model != null, "its model does not load"):
			generated_model(model, wanted, report)
			model.free()
	if entry.get("status") == "approved":
		_kept(entry, report)


## A prop tools/blender/build_detailed_props.py wrote to [param path], with its
## manifest [param entry]: its files, its materials beside it, its size and its
## origin. Its triangles are noted: how many it has is for its tool to say, and
## Godot makes its levels of detail.
static func detailed(path: String, entry: Dictionary, report: Report) -> void:
	for suffix in DETAILED_SUFFIXES:
		report.expect(FileAccess.file_exists(path.get_basename() + suffix), "%s is missing" % (path.get_basename() + suffix).get_file())
	report.expect(glb_json(path).get("images", []).is_empty(), "it has textures of its own, not its material's")
	var wanted := batch_asset(entry)
	if not report.expect(not wanted.is_empty(), "its batch %s has no asset %s" % [entry.get("batch"), entry.get("id")]):
		return
	var model := load_model(path)
	if not report.expect(model != null, "its model does not load"):
		return
	var box := AABB()
	var triangles := 0
	for instance in _meshes(model):
		var own := _placed(instance, model) * instance.mesh.get_aabb()
		box = own if triangles == 0 else box.merge(own)
		triangles += _triangles(instance.mesh)
		for surface in instance.mesh.get_surface_count():
			var material := instance.mesh.surface_get_material(surface)
			report.expect(material is ShaderMaterial and material.resource_path.begins_with(path.get_basename()),
					"its material \"%s\" is not one beside it" % instance.mesh.surface_get_name(surface))
	report.note("%d triangles, %.2f x %.2f x %.2f m" % [triangles, box.size.x, box.size.y, box.size.z])
	_size_and_origin(box, wanted, report)
	model.free()


## The asset [param entry] (of the manifest) names in its batch file, with what
## its kind says where the batch gives nothing; {} when it is not there.
static func batch_asset(entry: Dictionary) -> Dictionary:
	for asset: Dictionary in read_json(BATCHES_DIR + String(entry.get("batch", "")) + ".json").get("assets", []):
		if asset.get("id") == entry.get("id"):
			var merged: Dictionary = read_json(KINDS).get("kinds", {}).get(asset.get("kind"), {}).duplicate()
			merged.merge(asset, true)
			return merged
	return {}


## The levels of detail, size and origin of a cleaned [param model], against
## [param wanted] ([method batch_asset]).
static func generated_model(model: Node3D, wanted: Dictionary, report: Report) -> void:
	var counts: Array[int] = []
	var box := AABB()
	for instance in _meshes(model):
		counts.append(_triangles(instance.mesh))
		if counts.size() == 1:
			box = _placed(instance, model) * instance.mesh.get_aabb()
	var ceiling := int(wanted.triangles)
	report.note("triangles per level of detail: %s (at most %d), %.2f x %.2f x %.2f m" % [
			counts, ceiling, box.size.x, box.size.y, box.size.z])
	if not report.expect(counts.size() == wanted.lod_ratios.size(), "it has %d levels of detail, not %d" % [
			counts.size(), wanted.lod_ratios.size()]):
		return
	report.expect(counts[0] <= ceiling, "LOD0 has %d triangles, at most %d" % [counts[0], ceiling])
	for lod in range(1, counts.size()):
		report.expect(counts[lod] < counts[lod - 1], "LOD%d is not lighter than the one before" % lod)
	_size_and_origin(box, wanted, report)


## The model whose bounds are [param box] has the size and the origin its batch gives it ([param wanted]).
static func _size_and_origin(box: AABB, wanted: Dictionary, report: Report) -> void:
	var size: float = wanted.size_m
	var longest := box.get_longest_axis_size()
	report.expect(absf(longest - size) <= size * SIZE_OFF, "its longest side is %.2f m, not %.2f m" % [longest, size])
	var middle := box.get_center()
	if wanted.origin == "base":
		report.expect(absf(box.position.y) <= GROUND + size * wanted.tolerance,
				"it does not stand on the ground: its lowest point is at %.3f m" % box.position.y)
		middle.y = 0.0
	report.expect(middle.length() <= size * ORIGIN_OFF, "its origin is %.3f m off its %s" % [middle.length(), wanted.origin])


## The owner's keep is what approves a pipeline asset (docs/design/assets.md).
static func _kept(entry: Dictionary, report: Report) -> void:
	var key := "%s/%s_%d" % [entry.get("batch"), entry.get("id"), int(entry.get("variant", 0))]
	var verdict: Dictionary = read_json(REVIEWS).get("verdicts", {}).get(key, {})
	var tag: Dictionary = read_json(REVIEW_TAGS).get("tags", {}).get(verdict.get("tag", ""), {})
	report.expect(tag.get("action") == "approve" and verdict.has("applied"),
			"it is approved, but %s has no applied keep in %s" % [key, REVIEWS.trim_prefix("res://")])


# --- Trees, textures and pictures ----------------------------------------------------


## A tree or bush [param tree] built from the species [param data]
## (species_data() in tools/generate_trees.gd): its levels of detail, its
## materials linked rather than copied, those it must have on LOD0, and a collider
## only when the species asks for one.
static func tree(tree_root: Node, data: Dictionary, report: Report) -> void:
	var materials: Array[String] = []
	var hanging: Array = data.get("hangs", []).map(func(hang: Dictionary) -> Variant: return hang.get("material"))
	for wanted: Variant in [data.get("bark_material"), data.get("leaf_material"),
			data.get("hollow", {}).get("material"), data.get("ivy", {}).get("material"),
			data.get("shimmer", {}).get("material"), data.get("drops", {}).get("material"), data.get("machine", {}).get("material"), data.get("lamp", {}).get("material")] + hanging:
		if wanted != null:
			materials.append(wanted)
	var missing := materials.duplicate()
	# A bush without a trunk is leaves alone: its stems are too thin to be there.
	if not data.get("create_trunk", true):
		missing.erase(data.get("bark_material"))
	if data.get("foliage", {}).get("type") == "none":
		missing.erase(data.get("leaf_material"))
	var counts: Array[int] = []
	for lod in 3:
		var found := tree_root.find_children("*_LOD%d" % lod, "MeshInstance3D", false, false)
		if not report.expect(found.size() == 1, "it has %d meshes for LOD%d" % [found.size(), lod]):
			return
		var mesh: Mesh = found[0].mesh
		counts.append(_triangles(mesh))
		report.expect(lod == 0 or counts[lod] < counts[lod - 1], "LOD%d is not lighter than the one before" % lod)
		for surface in mesh.get_surface_count():
			var material := mesh.surface_get_material(surface)
			var path := material.resource_path if material != null else ""
			if lod == 0:
				missing.erase(path)
			report.expect(path in materials, "LOD%d does not link its species' materials (\"%s\")" % [lod, path])
	report.note("triangles per level of detail: %s" % [counts])
	report.expect(missing.is_empty(), "LOD0 has nothing of %s" % ", ".join(missing))
	report.expect((tree_root.get_node_or_null("Collision") != null) == data.has("collision_max_height"),
			"it has a trunk collider only with collision_max_height")


## A tree's texture, by its [param import] settings: it has mipmaps, and a
## cut-out keeps its coverage in them (a tile has none to keep).
static func tree_texture(import: ConfigFile, cut_out: bool, report: Report) -> void:
	report.expect(import.get_value("params", "mipmaps/generate", false), "it is imported without mipmaps")
	report.expect(import.get_value("params", "mipmaps/preserve_alpha_test_coverage", false) == cut_out,
			"only a cut-out keeps its alpha-test coverage in its mipmaps")


## A texture of the ground (tools/generate_grounds.py), as Terrain3D wants
## it: its two tiles have one size and format, mipmaps, and something in their
## alpha (the height; the roughness), and the first runs on over its edges.
static func ground_texture(albedo: Image, normal: Image, report: Report) -> void:
	report.expect(albedo.get_size() == normal.get_size() and albedo.get_width() == albedo.get_height(),
			"its tiles are %s and %s, not square and of one size" % [albedo.get_size(), normal.get_size()])
	report.expect(albedo.get_format() == normal.get_format(), "its tiles are not compressed in the same way")
	report.expect(albedo.has_mipmaps() and normal.has_mipmaps(), "it is imported without mipmaps")
	var picture := albedo.duplicate() as Image
	if picture.is_compressed():
		picture.decompress()
	var last := picture.get_size() - Vector2i.ONE
	var heights := Vector2(1.0, 0.0)
	# How much a pixel differs from the next one, and over the edge of the tile. Both over the
	# border of two of the blocks of four pixels that it is compressed in, which adds a little:
	# in smooth snow that is more than what changes within a block.
	var inside := 0.0
	var over := 0.0
	for i in last.x:
		for line: Array in [[Vector2i(i, 4), Vector2i(i, 3), Vector2i(i, 0), Vector2i(i, last.y)],
				[Vector2i(4, i), Vector2i(3, i), Vector2i(0, i), Vector2i(last.x, i)]]:
			var pixels := line.map(func(at: Vector2i) -> Color: return picture.get_pixelv(at))
			inside += absf(pixels[0].v - pixels[1].v)
			over += absf(pixels[2].v - pixels[3].v)
			heights = Vector2(minf(heights.x, pixels[0].a), maxf(heights.y, pixels[0].a))
	report.expect(over <= 2.0 * inside + 0.01 * last.x, "it has a seam: its edges don't fit each other")
	report.expect(heights.y - heights.x > 0.2, "it has no heights in its alpha")
	report.note("%d x %d pixels; over its edge it changes %.1f times as much as inside" % [last.x + 1, last.y + 1, over / maxf(inside, 0.001)])


## An item's icon and its tint mask; a [param worn] piece's mask has a channel
## for each of its tints.
static func icon(image: Image, mask: Image, worn: bool, report: Report) -> void:
	report.expect(image.get_width() == image.get_height(), "it is not square: %s" % image.get_size())
	if not report.expect(mask != null and mask.get_size() == image.get_size(), "it has no mask of its size"):
		return
	var channels := 0
	for y in range(0, mask.get_height(), 2):
		for x in range(0, mask.get_width(), 2):
			var c := mask.get_pixel(x, y)
			channels += int(absf(c.r - c.g) > 0.5 or absf(c.g - c.b) > 0.5)
	report.expect(not worn or channels > 0, "its mask has one channel; a worn piece has three tints")


static func portrait(image: Image, report: Report) -> void:
	report.expect(image.get_width() == image.get_height(), "it is not square: %s" % image.get_size())
	report.expect(image.get_width() >= PORTRAIT_SIZE, "it is %d pixels wide, at least %d" % [image.get_width(), PORTRAIT_SIZE])
	report.note("%d x %d pixels" % [image.get_width(), image.get_height()])
