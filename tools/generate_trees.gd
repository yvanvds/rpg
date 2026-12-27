extends SceneTree
## Builds the procedural trees and bushes (docs/design/trees-and-foliage.md)
## with Cosmo Tree Gen (addons/cosmo_tree_gen/): one species per data file in
## res://data/trees/, written to res://assets/trees/<id>.scn.
##
## A species file names the generator's parameters (the addon's
## CosmoTrunkParams, CosmoBranchLevel and CosmoFoliageParams properties, by
## name) and the two materials: the bark in the prop shader
## (scenes/world/painterly_prop.gdshader) and the leaf cards in the foliage
## shader (scenes/world/painterly_foliage.gdshader). Its keys:
##
## - [code]name[/code]: the root node's name.
## - [code]seed[/code]: the generator's noise seed; the same file and seed
##   always make the same tree.
## - [code]bark_material[/code], [code]leaf_material[/code]: res:// paths.
## - [code]texel_density[/code]: bark texels per metre.
## - [code]bark_brightness[/code] (optional): [darkest, brightest], how far
##   the bark differs from tree to tree, times its texture's colour; each
##   placed tree gets its own value between them
##   (scripts/world/procedural_tree.gd). Without it every tree is alike.
## - [code]takes_leaf_palette[/code] (default false): true for a tree whose
##   leaves take the colours of the forest it stands in
##   (scripts/world/leaf_palette.gd). Its leaf material's [code]leaf_light[/code]
##   must then say how light the leaves of its texture are.
## - [code]create_trunk[/code] (default true): false for a bush of leaves
##   only.
## - [code]lod_trunk_share[/code] (optional): the trunk's share of each
##   LOD's triangles.
## - [code]trunk[/code]: CosmoTrunkParams; its [code]roots[/code] is a
##   branch level.
## - [code]branch_levels[/code]: CosmoBranchLevel each, from the trunk out.
## - [code]foliage[/code]: CosmoFoliageParams; [code]type[/code] is
##   "none", "icospheres" or "leaves".
## - [code]collision_max_height[/code] (optional): a trimesh collider on
##   the trunk and roots up to this height, in metres; none without it.
##
## After the generator, the tool maps the bark round each trunk and branch in
## whole repeats, and tapers each branch's underside into its parent.
##
## The tree has three LODs (<Part>_LOD0 to _LOD2, from the addon's LOD
## ratios), whose visibility ranges swap them at 50 and 100 m. The addon's
## own export (export_gltf) runs only in the editor, and a .glb can't keep
## our shader materials, so the tree is saved as a Godot scene with its
## meshes in it and the materials linked. The same species always makes
## the same meshes, but the file's bytes differ from build to build: Godot
## gives a saved scene's nodes and links random ids. No impostor is baked:
## that needs a renderer, and the trees' last LOD stays in view.
##
## Each species is an asset of its own (tools/asset_manifest.json), named
## by its data file: a run builds the species named with --only, every one
## with --all, or else those missing or draft; it refuses to overwrite an
## approved one without --force. The materials' textures must be imported
## first. Run from the repo root:
##
##     godot --headless -s tools/generate_trees.gd -- --only oak
##     godot --headless --import

const AssetManifest := preload("res://tools/asset_manifest.gd")
const MeshUtils := preload("res://addons/cosmo_tree_gen/core/mesh_utils.gd")

const DATA_DIR := "res://data/trees/"
const OUT_DIR := "res://assets/trees/"
const LOD_COUNT := 3

## How far down its parent a branch's underside starts, in radii of the
## branch (_taper_joins), and how close under the parent's bark a first ring
## may come: the share of the way from the parent's axis to its surface.
const HEEL_DROP := 2.0
const HEEL_DEPTH := 0.9

## How far a leaf material's leaf_light may be off, as a share of what its texture has.
const LEAF_LIGHT_OFF := 0.05

const FOLIAGE_TYPES := {"none": 0, "icospheres": 1, "leaves": 2}
## The top-level keys of a species file, and whether each is required.
const KEYS := {
	"_comment": false, "name": true, "seed": true, "bark_material": true, "leaf_material": true,
	"texel_density": true, "bark_brightness": false, "takes_leaf_palette": false,
	"create_trunk": false, "lod_trunk_share": false, "trunk": true,
	"branch_levels": true, "foliage": true, "collision_max_height": false,
}


func _init() -> void:
	var owned := species()
	var manifest: RefCounted = AssetManifest.open()
	var build_ids: Variant = manifest.select("generate_trees.gd", owned, OS.get_cmdline_user_args())
	if build_ids == null:
		quit(1)
		return
	var written: Array = []
	for id: String in build_ids:
		var data := read_species(DATA_DIR + id + ".json")
		if not data.errors.is_empty():
			for error: String in data.errors:
				printerr("generate_trees.gd: %s: %s" % [id, error])
			quit(1)
			return
		var started := Time.get_ticks_msec()
		var tree := build(data.species)
		var path: String = owned[id][0]
		var scene := PackedScene.new()
		var err := scene.pack(tree)
		if err == OK:
			err = ResourceSaver.save(scene, path, ResourceSaver.FLAG_COMPRESS)
		var triangles := lod_triangles(tree)
		tree.free()
		if err != OK:
			printerr("generate_trees.gd: could not write %s: %s" % [path, error_string(err)])
			quit(1)
			return
		print("generate_trees.gd: wrote %s in %d ms, triangles per LOD %s" % [
			path, Time.get_ticks_msec() - started, triangles])
		written.append(path)
	manifest.record(written, "res://tools/generate_trees.gd")
	quit()


## Every species, by id (its data file's name), to its one file.
static func species() -> Dictionary:
	var out := {}
	var files := Array(DirAccess.get_files_at(DATA_DIR))
	files.sort()
	for file: String in files:
		if file.get_extension() == "json":
			out[file.get_basename()] = [OUT_DIR + file.get_basename() + ".scn"]
	return out


## The species file at [param path] as {"species": a CosmoTreePreset with
## the file's "name", "seed", "bark_brightness", "takes_leaf_palette" and
## "collision_max_height" as metadata,
## "errors": what is wrong with the file}.
static func read_species(path: String) -> Dictionary:
	var errors: Array[String] = []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		return {"species": null, "errors": ["%s is not a JSON object" % path] as Array[String]}
	var data: Dictionary = parsed
	for key: String in KEYS:
		if KEYS[key] and not data.has(key):
			errors.append("missing \"%s\"" % key)
	for key: String in data:
		if not KEYS.has(key):
			errors.append("unknown key \"%s\"" % key)
	if not errors.is_empty():
		return {"species": null, "errors": errors}

	var preset := CosmoTreePreset.new()
	preset.set_meta(&"name", str(data.name))
	preset.set_meta(&"seed", int(data.seed))
	preset.set_meta(&"collision_max_height", float(data.get("collision_max_height", 0.0)))
	preset.set_meta(&"bark_brightness", _brightness_range(data.get("bark_brightness", [1.0, 1.0]), errors))
	preset.set_meta(&"takes_leaf_palette", data.get("takes_leaf_palette", false) == true)
	preset.texel_density = float(data.texel_density)
	preset.create_trunk = bool(data.get("create_trunk", true))
	if data.has("lod_trunk_share"):
		preset.lod_trunk_share = float(data.lod_trunk_share)
	for key: String in ["bark_material", "leaf_material"]:
		var material: Variant = load(data[key]) if ResourceLoader.exists(data[key]) else null
		if not material is ShaderMaterial or (material as ShaderMaterial).get_shader_parameter(&"albedo_texture") == null:
			errors.append("%s: %s is not a shader material with an albedo_texture (import the textures first)" % [
				key, data[key]])
		elif key == "bark_material":
			preset.trunk_material = material
		else:
			preset.foliage_material = material
			if preset.get_meta(&"takes_leaf_palette"):
				_check_leaf_light(material, errors)

	var trunk_data: Dictionary = data.trunk if data.trunk is Dictionary else {}
	preset.trunk_params = CosmoTrunkParams.new()
	if trunk_data.has("roots"):
		preset.trunk_params.roots = _branch_level(trunk_data.roots, "trunk.roots", errors)
	_set_properties(preset.trunk_params, trunk_data, "trunk", errors, ["roots"])

	var levels: Array[CosmoBranchLevel] = []
	var level_data: Array = data.branch_levels if data.branch_levels is Array else []
	for i in level_data.size():
		levels.append(_branch_level(level_data[i], "branch_levels[%d]" % i, errors))
	preset.branch_levels = levels

	var foliage_data: Dictionary = data.foliage if data.foliage is Dictionary else {}
	preset.foliage_params = CosmoFoliageParams.new()
	if foliage_data.has("type"):
		if not FOLIAGE_TYPES.has(foliage_data.type):
			errors.append("foliage.type: \"%s\" is not one of %s" % [foliage_data.type, FOLIAGE_TYPES.keys()])
		else:
			preset.foliage_params.type = FOLIAGE_TYPES[foliage_data.type]
	_set_properties(preset.foliage_params, foliage_data, "foliage", errors, ["type"])
	return {"species": preset if errors.is_empty() else null, "errors": errors}


## [param value], [darkest, brightest], as a Vector2.
static func _brightness_range(value: Variant, errors: Array[String]) -> Vector2:
	if value is Array and value.size() == 2 and value[0] is float and value[1] is float \
			and 0.0 < value[0] and value[0] <= value[1]:
		return Vector2(value[0], value[1])
	errors.append("bark_brightness: %s is not [darkest, brightest], two numbers above 0" % JSON.stringify(value))
	return Vector2.ONE


## Reports a leaf [param material] whose [code]leaf_light[/code] is not that of its texture.
static func _check_leaf_light(material: ShaderMaterial, errors: Array[String]) -> void:
	var is_light := leaf_light(material)
	var says: Variant = material.get_shader_parameter(&"leaf_light")
	if not says is float or absf(says - is_light) > LEAF_LIGHT_OFF * is_light:
		errors.append("leaf_material: %s needs leaf_light %.3f, not %s, for takes_leaf_palette" % [
			material.resource_path, is_light, says])


## The mean luminance, linear, of the leaves in the texture of [param material] times its tint.
static func leaf_light(material: ShaderMaterial) -> float:
	var image := (material.get_shader_parameter(&"albedo_texture") as Texture2D).get_image()
	if image.is_compressed():
		image.decompress()
	var tint_of: Variant = material.get_shader_parameter(&"tint")
	var tint: Color = (tint_of as Color).srgb_to_linear() if tint_of is Color else Color.WHITE
	var sum := 0.0
	var count := 0
	for y in range(0, image.get_height(), 4):
		for x in range(0, image.get_width(), 4):
			var pixel := image.get_pixel(x, y)
			if pixel.a > 0.5:
				sum += (pixel.srgb_to_linear() * tint).get_luminance()
				count += 1
	return sum / maxi(count, 1)


static func _branch_level(value: Variant, where: String, errors: Array[String]) -> CosmoBranchLevel:
	var level := CosmoBranchLevel.new()
	if not value is Dictionary:
		errors.append("%s is not an object" % where)
		return level
	_set_properties(level, value, where, errors)
	return level


## Sets each of [param values] on [param resource] by its property name,
## numbers as the property's int or float; reports unknown names and wrong
## types in [param errors]. [param skip] are handled by the caller.
static func _set_properties(resource: Resource, values: Dictionary, where: String, errors: Array[String],
		skip: Array = []) -> void:
	# The script's own list: the resource's hides the parameters of the
	# other foliage types (CosmoFoliageParams._validate_property).
	var types := {}
	for property in (resource.get_script() as Script).get_script_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			types[property.name] = property.type
	for key: String in values:
		if key in skip:
			continue
		if not types.has(key):
			errors.append("%s: unknown parameter \"%s\"" % [where, key])
			continue
		var value: Variant = values[key]
		match types[key]:
			TYPE_INT when value is float and value == floorf(value):
				resource.set(key, int(value))
			TYPE_FLOAT when value is float:
				resource.set(key, value)
			TYPE_BOOL when value is bool:
				resource.set(key, value)
			TYPE_VECTOR3 when value is Array and value.size() == 3:
				resource.set(key, Vector3(value[0], value[1], value[2]))
			_:
				errors.append("%s.%s: %s is not a %s" % [where, key, JSON.stringify(value), type_string(types[key])])


## The tree of [param species] (from [method read_species]): a
## [ProceduralTree] with the LOD meshes and, with a collision_max_height, the
## trunk's collider, each owned by the root so the scene packs them.
static func build(species: CosmoTreePreset) -> ProceduralTree:
	var generator := CosmoTreeGen.new()
	generator.auto_generate = false
	generator.noise_seed = species.get_meta(&"seed")
	generator.apply_preset(species)
	generator.generate_lod = true
	var collision_height: float = species.get_meta(&"collision_max_height")
	if collision_height > 0.0:
		generator.collision_type = CosmoTreeGen.CollisionType.TRIMESH
		generator.collision_level = 1
		generator.collision_max_height = collision_height
	generator.generate()

	var root := ProceduralTree.new()
	root.name = species.get_meta(&"name")
	root.bark_brightness = species.get_meta(&"bark_brightness")
	root.takes_leaf_palette = species.get_meta(&"takes_leaf_palette")
	for child in generator.get_children():
		generator.remove_child(child)
		root.add_child(child)
		child.owner = root
		for grandchild in child.get_children():
			grandchild.owner = root
	generator.free()
	_finish_bark(root, species)
	_tell_cards_apart(root, species.get_meta(&"seed"))
	return root


## Gives every leaf card of [param tree] a chance of its own, 0 to 1, in the green of its vertices' colour, the same in
## every LOD: with it the foliage shader colours a card, and the leaves on it, unlike the others.
static func _tell_cards_apart(tree: Node3D, chance_seed: int) -> void:
	var chance := RandomNumberGenerator.new()
	chance.seed = chance_seed
	var middles := PackedVector3Array()  # Of LOD0's cards: a further LOD has some of them, larger, at the same places.
	var chances := PackedFloat32Array()
	for lod in LOD_COUNT:
		for node: MeshInstance3D in tree.find_children("*_LOD%d" % lod, "MeshInstance3D", false, false):
			var mesh := node.mesh as ArrayMesh
			var foliage := mesh.surface_find_by_name("foliage")
			if foliage == -1:
				continue
			var arrays := mesh.surface_get_arrays(foliage)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			if colors.is_empty():
				continue  # Balls of leaves, not cards.
			var before := -1
			for first in range(0, vertices.size(), 4):
				var middle := (vertices[first] + vertices[first + 2]) * 0.5
				var card := chances.size()
				if lod == 0:
					middles.append(middle)
					chances.append(chance.randf())
				else:
					for other in middles.size():
						if middles[other].distance_to(middle) < 0.0005:
							card = other
							break
					if card == before:
						card += 1  # Two cards can cross at one place.
					before = card
				for i in 4:
					colors[first + i].g = chances[card]
			arrays[Mesh.ARRAY_COLOR] = colors
			node.mesh = _with_surface_arrays(mesh, foliage, arrays)


## Finishes the bark the generator made, in every LOD of [param tree]: whole
## texture repeats round each tube ([method wrapped_bark_uvs]) and branches
## that run out into their parents ([method _taper_joins]).
static func _finish_bark(tree: Node3D, species: CosmoTreePreset) -> void:
	# Each LOD keeps some of LOD0's vertices, as they are: what becomes of one
	# is looked up by its place and texture coordinates.
	var finished := {}
	for lod in LOD_COUNT:
		for node: MeshInstance3D in tree.find_children("*_LOD%d" % lod, "MeshInstance3D", false, false):
			var mesh := node.mesh as ArrayMesh
			var bark := mesh.surface_find_by_name("bark")
			if bark == -1:
				continue
			var arrays := mesh.surface_get_arrays(bark)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			if lod == 0:
				var width := (species.trunk_material as ShaderMaterial).get_shader_parameter(&"albedo_texture").get_width() as float
				var new_uvs := wrapped_bark_uvs(arrays, species.texel_density / width)
				var new_vertices := _taper_joins(arrays, new_uvs)
				var new_normals := MeshUtils._smooth_normals(new_vertices, arrays[Mesh.ARRAY_INDEX])
				for i in vertices.size():
					finished[[vertices[i], uvs[i]]] = [new_vertices[i], new_normals[i], new_uvs[i]]
			for i in vertices.size():
				var vertex: Array = finished[[vertices[i], uvs[i]]]
				vertices[i] = vertex[0]
				normals[i] = vertex[1]
				uvs[i] = vertex[2]
			arrays[Mesh.ARRAY_VERTEX] = vertices
			arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_TEX_UV] = uvs
			node.mesh = _with_surface_arrays(mesh, bark, arrays)


## The vertices of a LOD0 bark surface's [param arrays], with the underside
## of every branch starting further down its parent, in a point just under the
## bark. The generator starts a branch as a blunt tube on its parent's axis:
## a thick one comes out of the bark at its full width, like a sawn-off beam
## (#198). Only first rings change, so the crown keeps its shape. Roots, and
## branches that don't lean along their parent, have no underside towards its
## base and stay as they are. Lengthens the bark's coordinates in [param uvs]
## along with the underside.
static func _taper_joins(arrays: Array, uvs: PackedVector2Array) -> PackedVector3Array:
	var original: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var vertices := original.duplicate()
	var tubes := bark_tubes(arrays)
	var triangles := _tube_triangles(tubes, arrays[Mesh.ARRAY_INDEX])
	var axes: Array[PackedVector3Array] = []
	for tube in tubes:
		axes.append(_tube_axis(tube, original))
		var centre := axes[-1][0]
		var radius := centre.distance_to(original[tube.first])
		# The parent comes before its branches, and they start on its axis.
		var nearest := radius * 0.5
		var parent := -1
		var segment := 0
		for p in axes.size() - 1:
			for s in axes[p].size() - 1:
				var distance := centre.distance_to(
					Geometry3D.get_closest_point_to_segment(centre, axes[p][s], axes[p][s + 1]))
				if distance < nearest:
					nearest = distance
					parent = p
					segment = s
		if parent == -1:
			continue
		var along := axes[parent]
		var direction := centre.direction_to(axes[-1][1])
		if direction.dot(along[segment].direction_to(along[segment + 1])) < 0.1:
			continue

		# Down the parent's axis, round its bends, short of its open base.
		var drop := radius * HEEL_DROP
		var down := centre
		while segment > 0 and down.distance_to(along[segment]) < drop:
			drop -= down.distance_to(along[segment])
			down = along[segment]
			segment -= 1
		down = down.move_toward(along[segment], minf(drop, down.distance_to(along[segment]) * 0.8))
		var outwards := direction.slide(along[segment].direction_to(along[segment + 1])).normalized()
		# The parent's surface is as its own join left it.
		var heel := _under_bark(down, down + outwards * radius * 100.0, vertices, triangles[parent])
		var under := (heel - centre).slide(direction).normalized()
		for i: int in range(tube.first, tube.first + tube.columns + 1):
			var place := original[i]
			var share := smoothstep(0.3, 0.7, centre.direction_to(place).dot(under))
			# Not quite to one point: no two vertices of a ring may coincide.
			var moved := _under_bark(down, place.lerp(heel, 0.95 * share), vertices, triangles[parent])
			var next: int = i + tube.columns + 1
			var stretch := moved.distance_to(original[next]) / place.distance_to(original[next])
			uvs[i].y = uvs[next].y + (uvs[i].y - uvs[next].y) * stretch
			vertices[i] = moved
	return vertices


## The middle of each ring of [param tube], from its base.
static func _tube_axis(tube: Dictionary, vertices: PackedVector3Array) -> PackedVector3Array:
	var axis := PackedVector3Array()
	for ring: int in tube.rings:
		var middle := Vector3.ZERO
		for j: int in tube.columns:
			middle += vertices[tube.first + ring * (tube.columns + 1) + j]
		axis.append(middle / tube.columns)
	return axis


## The part of a bark surface's [param indices] that each of [param tubes]
## has.
static func _tube_triangles(tubes: Array[Dictionary], indices: PackedInt32Array) -> Array[PackedInt32Array]:
	var out: Array[PackedInt32Array] = []
	# The generator writes the triangles tube by tube, like the vertices.
	var start := 0
	for t in tubes.size():
		var end := start
		while end < indices.size() and (t == tubes.size() - 1 or indices[end] < tubes[t + 1].first):
			end += 1
		out.append(indices.slice(start, end))
		start = end
	return out


## [param to], or the point that far under the bark of [param triangles]
## towards it (HEEL_DEPTH) when it lies further out. [param from] is inside.
static func _under_bark(from: Vector3, to: Vector3, vertices: PackedVector3Array,
		triangles: PackedInt32Array) -> Vector3:
	var share := 1.0
	for t in range(0, triangles.size(), 3):
		var hit: Variant = Geometry3D.segment_intersects_triangle(from, from + (to - from) / HEEL_DEPTH,
			vertices[triangles[t]], vertices[triangles[t + 1]], vertices[triangles[t + 2]])
		if hit != null:
			share = minf(share, from.distance_to(hit) * HEEL_DEPTH / from.distance_to(to))
	return from.lerp(to, share)


## The tubes of a LOD0 bark surface's [param arrays], each as {"first": its
## first vertex, "columns": the vertices round it without the one that closes
## the ring, "rings"}. The generator writes a tube's vertices ring after
## ring, then the tip of its cap, and the last vertex of a ring repeats the
## first one's place.
static func bark_tubes(arrays: Array) -> Array[Dictionary]:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	# No triangle joins two tubes: one ends where no triangle reaches past it.
	var reach := PackedInt32Array(range(vertices.size()))
	for t in range(0, indices.size(), 3):
		var low := mini(indices[t], mini(indices[t + 1], indices[t + 2]))
		reach[low] = maxi(reach[low], maxi(indices[t], maxi(indices[t + 1], indices[t + 2])))
	var tubes: Array[Dictionary] = []
	var first := 0
	var last := 0
	for i in vertices.size():
		last = maxi(last, reach[i])
		if i < last:
			continue
		var columns := 1
		while vertices[first + columns] != vertices[first]:
			columns += 1
		tubes.append({"first": first, "columns": columns, "rings": (i + 1 - first) / (columns + 1)})
		first = i + 1
		last = first
	return tubes


## The texture coordinates of a LOD0 bark surface's [param arrays] with whole
## repeats round each tube: as many as fit best, at [param density] repeats
## per metre, a tenth of the way along it (low on the trunk, where the
## player sees the bark up close), at least one.
## The generator maps the bark by the distance round the tube, so where the
## tube widens or narrows the grain slants, and it meets in a V on the far
## side (#197). Only the horizontal coordinate changes here.
static func wrapped_bark_uvs(arrays: Array, density: float) -> PackedVector2Array:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	# A copy: a packed array in an Array is shared, not copied.
	var uvs := (arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array).duplicate()
	for tube in bark_tubes(arrays):
		var first: int = tube.first
		var columns: int = tube.columns
		# The generator centres each ring's coordinates on the tube's offset.
		var centre := (uvs[first].x + uvs[first + columns].x) / 2.0
		# The last ring up to a tenth of the way: v falls from the base to the tip.
		var tenth := lerpf(uvs[first].y, uvs[first + (tube.rings - 1) * (columns + 1)].y, 0.1)
		var ring := first
		while uvs[ring + columns + 1].y >= tenth:
			ring += columns + 1
		var girth := 0.0
		for j in columns:
			girth += vertices[ring + j].distance_to(vertices[ring + j + 1])
		var repeats := maxi(1, roundi(girth * density))
		for i in tube.rings * (columns + 1):
			uvs[first + i].x = centre + repeats * (0.5 - float(i % (columns + 1)) / columns)
	return uvs


## A copy of [param mesh] with [param arrays] as its surface [param changed].
static func _with_surface_arrays(mesh: ArrayMesh, changed: int, arrays: Array) -> ArrayMesh:
	var out := ArrayMesh.new()
	for i in mesh.get_surface_count():
		out.add_surface_from_arrays(mesh.surface_get_primitive_type(i),
			arrays if i == changed else mesh.surface_get_arrays(i))
		out.surface_set_name(i, mesh.surface_get_name(i))
		out.surface_set_material(i, mesh.surface_get_material(i))
	return out


## The triangles of each LOD of [param tree], from LOD0.
static func lod_triangles(tree: Node) -> Array[int]:
	var out: Array[int] = []
	for lod in LOD_COUNT:
		var count := 0
		for node in tree.find_children("*_LOD%d" % lod, "MeshInstance3D", false, false):
			var mesh: Mesh = (node as MeshInstance3D).mesh
			for surface in mesh.get_surface_count():
				count += (mesh as ArrayMesh).surface_get_array_index_len(surface) / 3
		out.append(count)
	return out
