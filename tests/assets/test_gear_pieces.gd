extends GutTest
## The gear pieces tools/blender/build_placeholder_gear.py and fit_gear.py
## wrote to assets/gear/ (#39; docs/DESIGN.md, "Gear"), measured. An asset
## test (#237): how the game fits and wears a piece is in
## tests/test_character_gear.gd. Covered here:
##
## - Every piece is there and loads, with a valid sidecar, and every soft
##   piece's skin matches the body's.
## - At the three race presets, standing and mid-walk, no body shows through
##   a chest piece (GearClipping).
## - The chest pieces' belt and hem bands end along a level line, not a
##   staircase of whole faces (#57).
## - The open helmet and full helm have their rim all along their lower
##   edge, however far the wrap onto the head lifted it (#60).

const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
const PIECES := ["leather_jerkin", "iron_breastplate", "cap", "headscarf", "open_helmet", "full_helm", "sword", "hammer",
	"staff"]
const CHEST_PIECES := ["leather_jerkin", "iron_breastplate"]
const RACES := ["human", "elf", "dwarf"]
## The heights the edge between a chest piece's body and its bottom band
## (the breastplate's belt, the jerkin's hem band) may span, in metres. The
## band is cut along a level plane, so only the thickness, pushed out along
## the sloping normals, spreads it (2 to 3 mm). A band painted by whole
## faces spans about a face (15 to 18 mm).
const BAND_EDGE_SPREAD := 0.006
## The head pieces with a rim (secondary) along their lower edge.
const RIMMED_HEAD_PIECES := ["open_helmet", "full_helm"]
## How many slices round its vertical axis a head piece's lower edge is
## checked in, and how far up from a slice's lowest face centre (metres) its
## faces count as the edge's: well within the 15 mm rim.
const RIM_SLICES := 24
const RIM_DEPTH := 0.006
## Body zones whose contact with a piece is the arm meeting a sleeve's cuff
## or an armhole's rim as it moves. Those hits are reported, not failed.
const OPENING_ZONES := ["shoulders", "upper_arms"]

var _model: Node3D


func before_each() -> void:
	_model = BASE_BODY.instantiate()
	add_child_autofree(_model)


func _skeleton(model: Node3D = _model) -> Skeleton3D:
	return model.find_children("*", "Skeleton3D", true, false)[0]


func _mesh(part: String, model: Node3D = _model) -> MeshInstance3D:
	return _skeleton(model).find_child(part, true, false)


func test_every_piece_loads_with_a_valid_sidecar() -> void:
	var ids := GearPiece.ids()
	for id in PIECES:
		assert_true(id in ids, "%s is in assets/gear/" % id)
		var piece := GearPiece.find(id)
		assert_not_null(piece, id)
		if piece == null:
			continue
		var text := FileAccess.get_file_as_string("res://assets/gear/%s.json" % id)
		assert_eq(GearPiece.dict_problem(JSON.parse_string(text)), "", "%s.json is valid" % id)
		assert_not_null(piece.get_mesh(), "%s has a mesh" % id)
		for zone in piece.zones:
			assert_true(zone in GearPiece.zone_names(), "%s: %s is a body zone" % [id, zone])
	assert_eq(GearPiece.find("leather_jerkin").slot, "chest")
	assert_eq(GearPiece.find("full_helm").kind, "rigid")
	assert_eq(GearPiece.find("sword").kind, "weapon")


func test_every_soft_piece_skin_matches_the_body() -> void:
	var body_skin := _mesh("Body").skin
	for id in CHEST_PIECES:
		var piece := GearPiece.find(id)
		assert_true(CharacterGear._same_binds(body_skin, piece.get_skin()), "%s binds the body's bones in its order" % id)


func test_the_chest_pieces_bottom_bands_end_along_a_level_line() -> void:
	for id: String in CHEST_PIECES:
		var heights := _band_edge_heights(GearPiece.find(id))
		assert_gt(heights.size(), 50, "%s: the primary meets its bottom band" % id)
		if heights.is_empty():
			continue
		heights.sort()
		# The few slivers the cut leaves too thin to be told apart in the
		# mask's texels are let off: 2% at each end.
		var trim := heights.size() / 50
		var spread := heights[heights.size() - 1 - trim] - heights[trim]
		assert_lt(spread, BAND_EDGE_SPREAD, "%s: the bottom band's edge spans %.1f mm" % [id, spread * 1000.0])


func test_the_rimmed_head_pieces_have_their_rim_all_along_their_lower_edge() -> void:
	for id: String in RIMMED_HEAD_PIECES:
		var slices := _lowest_faces_channels(GearPiece.find(id))
		assert_gt(slices.size(), RIM_SLICES / 2, "%s: its lower edge runs round the head" % id)
		var bare := []
		for slice: int in slices:
			var channels: Array = slices[slice]
			# Primary, or the rim (secondary) or a trim piece (the open
			# helmet's nasal) at the front: the edge is bare where most of
			# its faces are primary.
			if channels.count(0) * 2 > channels.size():
				bare.append(slice)
		assert_eq(bare, [], "%s: the slices round the head where its lower edge has no rim" % id)


## The channels (0 primary, 1 secondary, 2 trim, -1 none; read from the
## tint mask at each face's centre) of the faces along the lower edge of
## [param piece], by slice round its vertical axis: the faces whose centres
## lie less than RIM_DEPTH above the slice's lowest face centre.
func _lowest_faces_channels(piece: GearPiece) -> Dictionary:
	var mask: Image = load(GearPiece.GEAR_DIR + piece.id + "_mask.png").get_image()
	var arrays := piece.get_mesh().surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var bounds := AABB(vertices[0], Vector3.ZERO)
	for vertex in vertices:
		bounds = bounds.expand(vertex)
	var axis := bounds.get_center()
	var faces := {}
	for i in range(0, indices.size(), 3):
		var centre := (vertices[indices[i]] + vertices[indices[i + 1]] + vertices[indices[i + 2]]) / 3.0
		var uv := (uvs[indices[i]] + uvs[indices[i + 1]] + uvs[indices[i + 2]]) / 3.0
		var texel := Vector2i((uv * Vector2(mask.get_size())).floor()).clamp(Vector2i.ZERO, mask.get_size() - Vector2i.ONE)
		var colour := mask.get_pixelv(texel)
		var channel := 0 if colour.r > 0.5 else 1 if colour.g > 0.5 else 2 if colour.b > 0.5 else -1
		var angle := atan2(centre.z - axis.z, centre.x - axis.x)
		var slice := posmod(int(floor((angle + PI) / TAU * RIM_SLICES)), RIM_SLICES)
		if not faces.has(slice):
			faces[slice] = []
		faces[slice].append([centre.y, channel])
	var slices := {}
	for slice: int in faces:
		var lowest := INF
		for face: Array in faces[slice]:
			lowest = minf(lowest, face[0])
		slices[slice] = []
		for face: Array in faces[slice]:
			if face[0] < lowest + RIM_DEPTH:
				slices[slice].append(face[1])
	return slices


## The heights of the mesh edges between a primary face and a secondary
## face in the lower third of [param piece] (the channel read from its tint
## mask at each face's centre): where its body meets its bottom band.
func _band_edge_heights(piece: GearPiece) -> PackedFloat32Array:
	var mask: Image = load(GearPiece.GEAR_DIR + piece.id + "_mask.png").get_image()
	var arrays := piece.get_mesh().surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var bounds := AABB(vertices[0], Vector3.ZERO)
	for vertex in vertices:
		bounds = bounds.expand(vertex)
	var low := bounds.position.y + bounds.size.y / 3.0
	# Each edge, by its ends' positions (the file splits vertices along UV
	# seams), and the channels of the faces on it.
	var edges := {}
	for i in range(0, indices.size(), 3):
		var uv := (uvs[indices[i]] + uvs[indices[i + 1]] + uvs[indices[i + 2]]) / 3.0
		var texel := Vector2i((uv * Vector2(mask.get_size())).floor()).clamp(Vector2i.ZERO, mask.get_size() - Vector2i.ONE)
		var colour := mask.get_pixelv(texel)
		var channel := 0 if colour.r > 0.5 else 1 if colour.g > 0.5 else -1
		for k in 3:
			var a := vertices[indices[i + k]]
			var b := vertices[indices[i + (k + 1) % 3]]
			var key := [a.snappedf(1e-5), b.snappedf(1e-5)]
			if key[1] < key[0]:
				key.reverse()
			if not edges.has(key):
				edges[key] = {}
			edges[key][channel] = true
	var heights := PackedFloat32Array()
	for key: Array in edges:
		var height: float = (key[0].y + key[1].y) / 2.0
		if edges[key].has(0) and edges[key].has(1) and height < low:
			heights.append(height)
	return heights


func test_no_body_shows_through_the_chest_pieces_at_the_presets() -> void:
	for race in RACES:
		# A fresh model per race: bake shapes the unshaped body.
		var model: Node3D = BASE_BODY.instantiate()
		add_child_autofree(model)
		_model.visible = false
		CharacterAppearance.preset(race).bake(model)
		var player := CharacterAnimations.find_player(model)
		for id in CHEST_PIECES:
			CharacterGear.wear(model, GearPiece.find(id))
			for clip: StringName in [&"idle", &"walk"]:
				CharacterAnimations.play(player, clip)
				player.pause()
				for share in [0.0, 0.25, 0.5, 0.75]:
					player.seek(player.current_animation_length * share, true)
					var hits := GearClipping.find(model, "chest")
					var through := PackedStringArray()
					var at_openings := 0
					for i in hits.size():
						if GearClipping.last_zones[i] in OPENING_ZONES:
							at_openings += 1
						else:
							through.append(GearClipping.last_zones[i])
					assert_eq(through.size(), 0, "%s in %s, %s at %d%%: no body shows through (%s)" % [
							race, id, clip, share * 100, ", ".join(through)])
					if at_openings > 0:
						gut.p("%s in %s, %s at %d%%: the arm meets the opening at %d vertices (up to %.1f mm)" % [
								race, id, clip, share * 100, at_openings, Array(GearClipping.last_depths).max() * 1000.0])
		model.visible = false
