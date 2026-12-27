@tool
class_name Scatter
extends Node3D
## Scatters copies of models over an area of a [Terrain]: grass, rocks,
## trees. Each model is drawn with MultiMeshInstance3Ds, one per mesh and per
## [member chunk_size] tile (so tiles out of view are culled), and, with a
## [member collision_radius], gets a cylinder collider per copy (tree trunks).
##
## A model whose meshes have visibility ranges (LODs, such as the trees'
## [code]*_LOD0[/code] to [code]_LOD2[/code]) keeps them: each mesh's
## MultiMeshInstance3D gets its range, cut at [member visibility_range], so
## only the LOD for the distance is drawn. A MultiMeshInstance3D's range is
## measured from the centre of its tile, so all the copies in a tile swap LOD
## at once; such models are tiled by the smaller [member lod_chunk_size], and
## all the meshes of a tile share its bounds, so they swap together.
##
## Copies of a [ProceduralTree] whose species varies its bark each get their
## own brightness, by their place, the same in every LOD. With a
## [member leaf_palette], those of a species that takes one get the colour of
## their leaves in the same way.
##
## Placement is deterministic: the same [member random_seed] gives the same layout.
## Copies keep off paths, painted pads and river banks (see
## [method Terrain.is_clear]), and at least [member min_distance] apart.
## The copies are placed in world space, wherever this node is. They are
## built when the node enters the tree and are not saved with the scene.

## The models to scatter; each copy picks one at random.
@export var models: Array[PackedScene] = []
## The ground to scatter on.
@export var terrain: Terrain
## The area to scatter over: x and z, in metres.
@export var area := Rect2(-10, -10, 20, 20)
## How many copies to place. Fewer are placed when the area is too crowded.
@export var count := 50
@export var random_seed := 1
## Least distance between copies, in metres.
@export var min_distance := 2.0
## Distance kept from paths, painted pads and river banks, in metres.
@export var clearance := 1.0
## Only inside the walkable area (true), or anywhere in [member area].
@export var playable_only := false
## Least distance inside the walkable area's edge, when [member playable_only].
@export var edge_margin := 0.0
## Copies are not placed on slopes steeper than this.
@export_range(0.0, 90.0) var max_slope_deg := 40.0
## Random uniform scale range.
@export var scale_range := Vector2(0.85, 1.15)
## How far copies sink into the ground, in metres, so they never float.
@export var sink := 0.1
## Radius of a cylinder collider per copy, in metres. Zero: no collision.
@export var collision_radius := 0.0
@export var collision_height := 4.0
@export var cast_shadow := true
## Tiles of this size, in metres, are drawn and culled separately.
@export var chunk_size := 64.0
## Tile size, in metres, for models with LODs: the copies in a tile swap LOD
## at the distance of the tile's centre, at most half a diagonal off theirs.
@export var lod_chunk_size := 16.0
## Beyond this distance, in metres, from the camera copies are not drawn.
## Zero: always drawn.
@export var visibility_range := 0.0

## The leaf colours of the forest that this is (data/world/leaf_palettes.json;
## [LeafPalette]), for the species that take them. None: every tree has its
## species' own leaves.
@export var leaf_palette := &""

@export_tool_button("Rebuild") var _rebuild_button := build

## The world-space transforms of the copies, after [method build].
var transforms: Array[Transform3D] = []
## Each copy's bark brightness, in the order of [member transforms]: 1 for a
## model that doesn't vary it.
var bark_brightness := PackedFloat32Array()
## The colour of each copy's leaves, in the order of [member transforms], as
## the foliage shader takes it: zero for one with its species' own.
var leaf_colors := PackedVector3Array()


func _ready() -> void:
	if terrain != null and not terrain.is_built():
		await terrain.built
	build()


## (Re)places the copies.
func build() -> void:
	# Freed now, not queued: a removed, queued child stays an orphan until the
	# end of the frame, so a rebuild would leave the old layout dangling.
	for child in get_children():
		if child.has_meta(&"scatter_generated"):
			child.free()
	transforms.clear()
	bark_brightness.clear()
	leaf_colors.clear()
	if terrain == null or models.is_empty():
		return

	var meshes := []  # Per model: [[mesh, local transform], ...]
	var brightness_ranges: Array[Vector2] = []  # Per model.
	var palettes: Array[StringName] = []  # Per model.
	for model in models:
		meshes.append(_model_meshes(model))
		var root := model.instantiate()
		var tree := root as ProceduralTree
		brightness_ranges.append(tree.bark_brightness if tree != null else Vector2.ONE)
		palettes.append(leaf_palette if tree != null and tree.takes_leaf_palette else &"")
		root.free()

	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed
	var placed: Array[Vector2] = []
	var picks: Array[int] = []
	var cell := maxf(min_distance, 0.5)
	var grid := {}
	var min_up := cos(deg_to_rad(max_slope_deg))
	var attempts := count * 12
	while placed.size() < count and attempts > 0:
		attempts -= 1
		var point := Vector2(rng.randf_range(area.position.x, area.end.x),
				rng.randf_range(area.position.y, area.end.y))
		var yaw := rng.randf() * TAU
		var scale_factor := rng.randf_range(scale_range.x, scale_range.y)
		var pick := rng.randi() % models.size()
		if playable_only and terrain.playable_distance(point.x, point.y) > -edge_margin:
			continue
		if not terrain.is_clear(point.x, point.y, clearance):
			continue
		if _slope_up(point) < min_up:
			continue
		var key := Vector2i(floori(point.x / cell), floori(point.y / cell))
		if _crowded(grid, key, point):
			continue
		grid[key] = grid.get(key, []) + [point]
		placed.append(point)
		picks.append(pick)
		var origin := Vector3(point.x, terrain.get_height(point.x, point.y) - sink, point.y)
		transforms.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale_factor), origin))
		bark_brightness.append(ProceduralTree.brightness_at(origin, brightness_ranges[pick]))
		leaf_colors.append(ProceduralTree.leaf_color_at(origin, palettes[pick]))

	# Group the copies, by their index, by model and tile.
	var groups := {}
	for i in transforms.size():
		var size := lod_chunk_size if _has_lods(meshes[picks[i]]) else chunk_size
		var tile := Vector2i(floori(placed[i].x / size), floori(placed[i].y / size)) \
				if size > 0.0 else Vector2i.ZERO
		var key := [picks[i], tile]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(i)
	for key in groups:
		var lods := _has_lods(meshes[key[0]])
		var tile_instances: Array[GeometryInstance3D] = []
		for entry in meshes[key[0]]:
			var span := _combined_range(entry[2], visibility_range)
			if span.y > 0.0 and span.x >= span.y:
				continue  # This LOD starts beyond the scatter's own range.
			var multimesh := MultiMesh.new()
			multimesh.transform_format = MultiMesh.TRANSFORM_3D
			multimesh.use_custom_data = brightness_ranges[key[0]] != Vector2.ONE \
					or not palettes[key[0]].is_empty()
			multimesh.mesh = entry[0]
			multimesh.instance_count = groups[key].size()
			for i in groups[key].size():
				var copy: int = groups[key][i]
				multimesh.set_instance_transform(i, transforms[copy] * entry[1])
				if multimesh.use_custom_data:
					var leaves := leaf_colors[copy]
					multimesh.set_instance_custom_data(i, Color(bark_brightness[copy], leaves.x, leaves.y, leaves.z))
			var instance := MultiMeshInstance3D.new()
			# They never move, and with it the renderer keeps their places three times (#354).
			instance.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			instance.multimesh = multimesh
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow \
					else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			instance.visibility_range_begin = span.x
			instance.visibility_range_end = span.y
			instance.set_meta(&"scatter_generated", true)
			instance.top_level = true
			add_child(instance)
			tile_instances.append(instance)
		if lods and not tile_instances.is_empty():
			# One shared box: the range is measured from its centre, so the
			# trunk and the leaves of a tile swap LOD together, and one LOD is
			# always drawn (LodLevels).
			# (From the transforms, not the MultiMeshes: without a renderer
			# a MultiMesh keeps no transforms.)
			var bounds := AABB()
			for entry in meshes[key[0]]:
				var mesh_box: AABB = (entry[1] as Transform3D) * (entry[0] as Mesh).get_aabb()
				for copy: int in groups[key]:
					var box := transforms[copy] * mesh_box
					bounds = box if bounds.size == Vector3.ZERO else bounds.merge(box)
			LodLevels.share(tile_instances, bounds)

	if collision_radius > 0.0:
		var body := StaticBody3D.new()
		body.name = "Colliders"
		body.set_meta(&"scatter_generated", true)
		body.top_level = true
		var shape := CylinderShape3D.new()
		shape.radius = collision_radius
		shape.height = collision_height
		for xform in transforms:
			var collision := CollisionShape3D.new()
			collision.shape = shape
			collision.position = xform.origin + Vector3.UP * collision_height * 0.5
			body.add_child(collision)
		add_child(body)


func _crowded(grid: Dictionary, key: Vector2i, point: Vector2) -> bool:
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for other in grid.get(key + Vector2i(dx, dz), []):
				if point.distance_to(other) < min_distance:
					return true
	return false


## The up component of the ground's normal around [param point].
func _slope_up(point: Vector2) -> float:
	var step := 1.0
	var dx := terrain.get_height(point.x + step, point.y) - terrain.get_height(point.x - step, point.y)
	var dz := terrain.get_height(point.x, point.y + step) - terrain.get_height(point.x, point.y - step)
	return Vector3(-dx, 2.0 * step, -dz).normalized().y


## Whether any of [param entries] (from [method _model_meshes]) has a
## visibility range: the model has LODs.
static func _has_lods(entries: Array) -> bool:
	for entry in entries:
		if entry[2] != Vector2.ZERO:
			return true
	return false


## A mesh's visibility range [param span] (begin, end; an end of zero is no
## end) cut at [param limit] (zero: no limit).
static func _combined_range(span: Vector2, limit: float) -> Vector2:
	if limit > 0.0 and (span.y <= 0.0 or limit < span.y):
		return Vector2(span.x, limit)
	return span


## The meshes of [param model], each as [mesh, transform relative to the
## model's root, visibility range (begin, end)].
static func _model_meshes(model: PackedScene) -> Array:
	var result := []
	var root := model.instantiate()
	var stack: Array = [[root, (root as Node3D).transform if root is Node3D else Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var node: Node = item[0]
		var xform: Transform3D = item[1]
		if node is Node3D and node != root:
			xform = xform * (node as Node3D).transform
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			var mi := node as MeshInstance3D
			var span := Vector2(mi.visibility_range_begin, mi.visibility_range_end)
			result.append([mi.mesh, xform, span])
		for child in node.get_children():
			stack.append([child, xform])
	root.free()
	return result
