extends SceneTree
## Builds the mushrooms, the crystals and the ice (#419; docs/design/trees-and-foliage.md, "Mushrooms, crystals and ice"), and what grows and stands in the desert (#415, by
## tools/desert_shapes.gd) and in the gardens there (#450, by tools/garden_shapes.gd), what mages made there (#459, by tools/mage_shapes.gd), the guard trees (#460, by tools/guard_shapes.gd) and the trees by the roads (#463, by tools/roadside_shapes.gd) what stands at the resting places (#465, by tools/rest_shapes.gd) and in the Nearly Garden (#466, by tools/failed_shapes.gd), which WonderField draws: of each of [constant KINDS], [constant Desert.KINDS], [constant Garden.GARDENS], [constant Mages.MADE], [constant Guards.KINDS] and [constant Roadside.ROADSIDE] a scene, res://assets/wonders/<id>.scn, with three meshes from the most to the least detail (*_LOD0 to *_LOD2), and, but for the small mushrooms, the
## first of them as the shape in which it is solid.
##
## A mushroom is a stem that bends, a cap that is turned round it, uneven, and gills: every level of detail is made anew, with fewer sides. The crystals grow out of a
## boulder of assets/fallen/ or assets/rocks/. The ice is of the shapes that tools/generate_rock_shapes.py makes; this runs it for one that is not in its cache.
## What glows has a last surface that shines round it at night (scenes/world/halo.gdshader).
##
## The ground at each is y = 0; of a bracket, which grows on a trunk, the wood is where z = 0, and it reaches towards z. How large each is goes to res://assets/wonders/sizes.json, for
## tools/worldgen/wonders.py.
##
## Each is an asset of its own (tools/asset_manifest.json), with the rules for --only, --all and --force of tools/asset_manifest.gd.
## Run from the repo root:
##
##     godot --headless -s tools/generate_wonders.gd -- --only giant_bell

const AssetManifest := preload("res://tools/asset_manifest.gd")
const Rocks := preload("res://tools/generate_rocks.gd")
const Fallen := preload("res://tools/generate_fallen.gd")
const Desert := preload("res://tools/desert_shapes.gd")
const Garden := preload("res://tools/garden_shapes.gd")
const Mages := preload("res://tools/mage_shapes.gd")
const Guards := preload("res://tools/guard_shapes.gd")
const Roadside := preload("res://tools/roadside_shapes.gd")
const Rest := preload("res://tools/rest_shapes.gd")
const Failed := preload("res://tools/failed_shapes.gd")
const OUT := "res://assets/wonders/%s.scn"
const MATERIAL := "res://assets/wonders/%s.tres"
const SIZES := "res://assets/wonders/sizes.json"
## How a cap is formed: how high its middle is over its edge, against its width to one side, and by which power it falls off; how far its edge turns down or, below 0, up.
const DOME := {"high": 0.62, "falls": 2.2, "edge": 0.06}
const FLAT := {"high": 0.24, "falls": 2.0, "edge": 0.03}
const BELL := {"high": 1.25, "falls": 2.7, "edge": 0.1}
const FUNNEL := {"high": -0.42, "falls": 1.5, "edge": 0.05}
const BUTTON := {"high": 0.85, "falls": 2.6, "edge": 0.1}
## The parts, as mushroom.gdshader has them.
const STEM := 0.0
const CAP := 1.0
const GILLS := 2.0
const RING := 3.0
## Id -> what is made. "troop": the mushrooms of it: where one stands, how high and how wide its cap is to one side, how thick its stem, and how far it leans. "crystals": on which stone, how
## much larger that is, how many prisms, the longest, and the way that most of them grow. "ice": the shapes, of rock and of ice, and the triangles of each.
const KINDS := {
	"redcap_a": {"material": "redcap", "form": DOME, "troop": [[0.0, 0.0, 0.24, 0.13, 0.02, 0.1], [0.2, 0.09, 0.17, 0.085, 0.016, 0.25], [-0.12, 0.16, 0.1, 0.045, 0.017, 0.1]], "ring": 0.6},
	"redcap_b": {"material": "redcap", "form": FLAT, "troop": [[0.0, 0.0, 0.28, 0.17, 0.021, 0.15], [-0.19, -0.1, 0.13, 0.06, 0.018, 0.2]], "ring": 0.62},
	"bolete_a": {"material": "bolete", "form": DOME, "troop": [[0.0, 0.0, 0.17, 0.12, 0.042, 0.08], [0.17, -0.05, 0.12, 0.08, 0.034, 0.2], [0.05, 0.17, 0.08, 0.05, 0.03, 0.1]]},
	"chanterelle_a": {"material": "chanterelle", "form": FUNNEL, "troop": [[0.0, 0.0, 0.13, 0.085, 0.016, 0.15], [0.11, 0.05, 0.1, 0.06, 0.013, 0.3], [-0.09, 0.08, 0.11, 0.07, 0.014, 0.25], [0.03, -0.12, 0.08, 0.05, 0.012, 0.3], [-0.12, -0.07, 0.06, 0.035, 0.01, 0.2]]},
	"bonnet_a": {"material": "bonnet", "form": BELL, "troop": [[0.0, 0.0, 0.19, 0.036, 0.0055, 0.3], [0.05, 0.05, 0.15, 0.03, 0.005, 0.4], [-0.06, 0.03, 0.16, 0.032, 0.005, 0.35], [0.03, -0.07, 0.12, 0.026, 0.0045, 0.4], [-0.04, -0.06, 0.2, 0.034, 0.0055, 0.25],
			[0.1, -0.02, 0.11, 0.024, 0.0045, 0.5], [-0.11, -0.02, 0.1, 0.022, 0.004, 0.5], [0.0, 0.11, 0.13, 0.027, 0.0045, 0.4]]},
	"violet_cap_a": {"material": "violet_cap", "form": FLAT, "troop": [[0.0, 0.0, 0.15, 0.075, 0.012, 0.15], [0.1, 0.06, 0.12, 0.055, 0.01, 0.3], [-0.09, 0.05, 0.1, 0.045, 0.01, 0.25], [0.02, -0.11, 0.08, 0.035, 0.009, 0.3]]},
	"glowcap_a": {"material": "glowcap", "form": DOME, "halo": [0.12, 0.1], "troop": [[0.0, 0.0, 0.24, 0.095, 0.013, 0.2], [0.11, 0.05, 0.17, 0.07, 0.011, 0.35], [-0.1, 0.06, 0.2, 0.078, 0.012, 0.25], [0.04, -0.12, 0.12, 0.05, 0.009, 0.3], [-0.1, -0.08, 0.09, 0.035, 0.008, 0.2]]},
	"glowcap_b": {"material": "glowcap", "form": BELL, "halo": [0.18, 0.1], "troop": [[0.0, 0.0, 0.34, 0.085, 0.012, 0.25], [0.09, -0.06, 0.24, 0.06, 0.01, 0.4], [-0.08, -0.04, 0.27, 0.066, 0.01, 0.35], [0.0, 0.1, 0.17, 0.045, 0.008, 0.4]]},
	"giant_russet": {"material": "giant_russet", "form": {"high": 0.42, "falls": 2.1, "edge": 0.08}, "large": true, "ring": 0.7, "troop": [[0.0, 0.0, 8.6, 4.4, 0.62, 0.1]]},
	"giant_bell": {"material": "giant_bell", "form": {"high": 1.0, "falls": 2.5, "edge": 0.13}, "large": true, "halo": [6.4, 0.9], "troop": [[0.0, 0.0, 8.2, 2.6, 0.42, 0.16]]},
	"giant_tiers": {"material": "giant_tiers", "form": {"high": 0.2, "falls": 1.7, "edge": 0.05}, "large": true, "troop": [[0.0, 0.0, 7.4, 3.3, 0.5, 0.12]], "tiers": [[0.72, 0.78], [0.5, 0.5]]},
	"bracket_a": {"material": "bracket", "shelves": [[0.0, 0.0, 0.34, 0.24, 0.075]]},
	"bracket_b": {"material": "bracket", "shelves": [[0.0, 0.0, 0.2, 0.15, 0.04], [0.15, 0.1, 0.17, 0.13, 0.035], [-0.13, 0.13, 0.15, 0.11, 0.035]]},
	"bracket_glow": {"material": "bracket_glow", "halo": [0.05, 0.14], "shelves": [[0.0, 0.0, 0.19, 0.15, 0.03], [-0.14, 0.09, 0.15, 0.12, 0.026], [0.11, 0.14, 0.13, 0.11, 0.024]]},
	"ember_a": {"material": "ember", "crystals": ["boulder_c", 1.0, 34, 1.15, [0.35, 0.9, 0.25]], "halo": [0.75, 0.6]},
	"ember_b": {"material": "ember", "crystals": ["boulder_a", 1.0, 26, 0.85, [-0.5, 0.7, 0.4]], "halo": [0.6, 0.5]},
	"ember_c": {"material": "ember", "crystals": ["boulder_d", 1.0, 16, 0.5, [0.2, 1.0, 0.0]], "halo": [0.3, 0.3]},
	"ember_d": {"material": "ember", "crystals": ["iron_a", 1.15, 32, 1.05, [0.4, 0.85, 0.3]], "halo": [0.7, 0.55]},
	"ember_e": {"material": "ember", "crystals": ["iron_c", 1.6, 16, 0.5, [0.2, 1.0, 0.1]], "halo": [0.35, 0.3]},
	"frost_crystal_a": {"material": "frost_crystal", "crystals": ["granite_a", 0.8, 34, 1.5, [0.2, 1.0, 0.3]], "halo": [0.9, 0.7]},
	"frost_crystal_b": {"material": "frost_crystal", "crystals": ["granite_d", 1.5, 18, 0.7, [-0.3, 0.9, 0.2]], "halo": [0.4, 0.4]},
	"amethyst_a": {"material": "amethyst", "crystals": ["granite_b", 0.8, 42, 1.0, [0.45, 0.7, 0.45]], "halo": [0.7, 0.55]},
	"amethyst_b": {"material": "amethyst", "crystals": ["granite_e", 1.5, 22, 0.55, [0.1, 1.0, -0.3]], "halo": [0.35, 0.35]},
	"mere_crystal_a": {"material": "mere_crystal", "crystals": ["boulder_e", 1.0, 30, 1.1, [-0.3, 0.9, -0.3]], "halo": [0.7, 0.55]},
	"sun_crystal_a": {"material": "sun_crystal", "crystals": ["iron_a", 0.8, 34, 0.95, [0.4, 0.8, -0.3]], "halo": [0.6, 0.5]},
	"ice_fall": {"rock": "ice_fall_rock", "ice": "ice_fall", "triangles": [[9000, 3000, 800], [16000, 5000, 1300]]},
	"ice_ledge": {"rock": "ice_ledge_rock", "ice": "ice_ledge", "triangles": [[9000, 3000, 800], [20000, 6500, 1600]]},
	"ice_spires": {"ice": "ice_spires", "triangles": [[], [7000, 2200, 600]]},
	"ice_block_a": {"ice": "ice_block_a", "triangles": [[], [5000, 1500, 400]]},
	"ice_block_b": {"ice": "ice_block_b", "triangles": [[], [1500, 420, 120]]},
}
## Sides round a cap and a stem, and rings of each, by level of detail: of a small one and of one as large as a tree.
const SIDES := {false: [18, 10, 6], true: [72, 32, 14]}
const RINGS := {false: [5, 3, 2], true: [14, 8, 4]}
const STEPS := {false: [4, 2, 1], true: [18, 9, 4]}


func _init() -> void:
	var owned := {}
	var kinds := _kinds()
	for id: String in kinds:
		owned[id] = [OUT % id]
	var manifest: RefCounted = AssetManifest.open()
	var build: Variant = manifest.select("generate_wonders.gd", owned, OS.get_cmdline_user_args())
	if build == null:
		quit(1)
		return
	var written: Array = []
	for id: String in build:
		var made := make(id)
		if made == null:
			quit(1)
			return
		var scene := PackedScene.new()
		scene.pack(made)
		if ResourceSaver.save(scene, OUT % id, ResourceSaver.FLAG_COMPRESS) != OK:
			printerr("generate_wonders.gd: could not write %s" % OUT % id)
			quit(1)
			return
		written.append(OUT % id)
		var triangles := TreeField.meshes_of(made).map(func(mesh: ArrayMesh) -> int: return mesh.get_faces().size() / 3)
		var box: AABB = TreeField.meshes_of(made)[0].get_aabb()
		print("generate_wonders.gd: wrote %s, %s triangles, from %.2v to %.2v" % [id, triangles, box.position, box.end])
		made.free()
	var sizes := {}
	for id: String in kinds:
		if ResourceLoader.exists(OUT % id):
			var made: Node3D = (ResourceLoader.load(OUT % id, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
			sizes[id] = Rocks.measured(TreeField.meshes_of(made)[0])
			if made.has_meta(GuardTree.REACH):
				# The ring that it beats bare.
				sizes[id].strikes = made.get_meta(GuardTree.REACH)
			if made.has_meta(UmbrellaTree.ROOF_OF):
				# How far its leaves go out when they are open.
				sizes[id].roof = (made.get_meta(UmbrellaTree.ROOF_OF) as Vector4).w
			made.free()
	var file := FileAccess.open(SIZES, FileAccess.WRITE)
	file.store_string("{\n%s\n}\n" % ",\n".join(sizes.keys().map(func(id: String) -> String: return "\t\"%s\": %s" % [id, JSON.stringify(sizes[id])])))
	file.close()
	manifest.record(written + [SIZES], "res://tools/generate_wonders.gd")
	quit()


## All that this makes, and that has a size in [constant SIZES].
static func _kinds() -> Array:
	return KINDS.keys() + Desert.KINDS.keys() + Garden.GARDENS.keys() + Mages.MADE.keys() + Guards.KINDS.keys() + Roadside.ROADSIDE.keys() + Rest.RESTING.keys() + Failed.FAILED.keys()


## The scene of the kind [param id], or null when it can't be made.
static func make(id: String) -> Node3D:
	var how: Dictionary = KINDS.get(id, {})
	var root := Node3D.new()
	root.name = id.to_pascal_case()
	var solid := PackedVector3Array()
	for level in 3:
		var mesh := ArrayMesh.new()
		if how.is_empty():
			var found: Variant = Failed.build(mesh, id, level) if Failed.FAILED.has(id) else Rest.build(mesh, id, level) if Rest.RESTING.has(id) else Roadside.build(mesh, id, level) if Roadside.ROADSIDE.has(id) else Guards.build(mesh, id, level) if Guards.KINDS.has(id) else Mages.build(mesh, id, level) if Mages.MADE.has(id) else Garden.build(mesh, id, level) if Garden.GARDENS.has(id) else Desert.build(mesh, id, level)
			if found == null:
				return null
			if level == 0:
				solid = found
		elif how.has("troop"):
			_mushrooms(mesh, how, level, id)
		elif how.has("shelves"):
			_brackets(mesh, how, level, id)
		elif how.has("crystals"):
			_crystals(mesh, how, level, id)
		elif not _ice(mesh, how, level):
			return null
		# One walks through the small mushrooms and the brackets.
		if level == 0 and not how.is_empty() and (how.get("large", false) or not (how.has("troop") or how.has("shelves"))):
			solid = mesh.get_faces()
		if how.has("halo"):
			_halo(mesh, how)
		elif id == "burning_bush":
			_halo(mesh, {"halo": [1.0], "material": "bush_fire"})
		var part := MeshInstance3D.new()
		part.name = "%s_LOD%d" % [root.name, level]
		part.mesh = mesh
		part.visible = level == 0
		root.add_child(part)
		part.owner = root
	if Guards.KINDS.has(id) and Guards.moves(id):
		Guards.give_skeleton(root, id)
	if Roadside.ROADSIDE.has(id):
		Roadside.tell(root, id)
	if Rest.RESTING.has(id):
		Rest.tell(root, id)
	if Failed.FAILED.has(id):
		Failed.tell(root, id)
	if solid.is_empty():
		return root
	var body := StaticBody3D.new()
	body.name = "Solid"
	root.add_child(body)
	body.owner = root
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	var faces := ConcavePolygonShape3D.new()
	# One can stand under a cap and in what hangs from a rock: solid from both sides.
	faces.backface_collision = true
	faces.set_faces(solid)
	shape.shape = faces
	body.add_child(shape)
	shape.owner = root
	return root


## The [param tool]'s surface in [param mesh], with that material.
static func _add(mesh: ArrayMesh, tool: SurfaceTool, material: String, with_tangents := true) -> void:
	tool.index()
	if with_tangents:
		tool.generate_tangents()
	tool.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, load(material))


## Four corners in one place, which the shader moves apart: how high that is, and how far it shines for one of its size (the material is that of its kind).
static func _halo(mesh: ArrayMesh, how: Dictionary) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
		tool.set_uv(corner)
		tool.set_normal(Vector3.UP)
		tool.add_vertex(Vector3.UP * how.halo[0])
	_add(mesh, tool, MATERIAL % (how.material + "_halo"), false)


# -- Mushrooms -------------------------------------------------------------------

static func _mushrooms(mesh: ArrayMesh, how: Dictionary, level: int, id: String) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var chance := RandomNumberGenerator.new()
	chance.seed = hash(id)
	for one: Array in how.troop:
		var large: bool = how.get("large", false)
		var turn := chance.randf() * TAU
		var lean: float = one[5] * one[2]
		var foot := Vector3(one[0], 0.0, one[1])
		var out := Vector3(cos(turn), 0.0, sin(turn)) if foot.length() < 0.01 else foot.normalized()
		var lot := chance.randi() % 1000
		# How it bends: away from the others, and then up again.
		var along := func(t: float) -> Vector3:
			return foot + Vector3.UP * one[2] * t + out * lean * (sin(t * PI * 0.62) - 0.12 * sin(t * TAU)) + out.cross(Vector3.UP) * lean * 0.22 * sin(t * PI * 1.4 + lot)
		_stem(tool, along, one[2], one[4], large, level, lot, how)
		var top: Vector3 = along.call(1.0)
		var up := (top - (along.call(0.9) as Vector3)).normalized().lerp(Vector3.UP, 0.45).normalized()
		_cap(tool, top, up, one[3], how.form, one[4], large, level, lot)
		for tier: Array in how.get("tiers", []):
			var at: Vector3 = along.call(tier[0])
			_cap(tool, at, up.lerp(Vector3.UP, 0.5).normalized(), one[3] * tier[1], how.form, one[4] * 0.9, large, level, lot + 7)
		if how.has("ring") and (level < 2 or large):
			_ring(tool, along.call(how.ring), one[4], one[2], large, level, lot)
	_add(mesh, tool, MATERIAL % how.material)


## A corner of a mushroom.
static func _corner(tool: SurfaceTool, at: Vector3, uv: Vector2, part: float, sky: float) -> void:
	tool.set_uv(uv)
	tool.set_uv2(Vector2(part, sky))
	tool.add_vertex(at)


## Faces between rows of corners: [param rows] of [where, uv, sky]; with smooth normals of its own.
static func _between(tool: SurfaceTool, rows: Array[Array], part: float, normals: Array) -> void:
	for row in rows.size() - 1:
		for i in rows[row].size() - 1:
			for face: Array in [[[row, i], [row, i + 1], [row + 1, i + 1]], [[row, i], [row + 1, i + 1], [row + 1, i]]]:
				var at := face.map(func(corner: Array) -> Vector3: return rows[corner[0]][corner[1]][0])
				var facing: Vector3 = ((at[2] as Vector3) - at[0]).cross((at[1] as Vector3) - at[0])
				if facing.length_squared() < 1e-16:
					continue
				var middle := Vector3.ZERO
				for corner: Array in face:
					middle += normals[corner[0]][corner[1]]
				# The side that its normals are on is the one that is seen.
				if facing.dot(middle) < 0.0:
					face.reverse()
				for corner: Array in face:
					var one: Array = rows[corner[0]][corner[1]]
					tool.set_normal(normals[corner[0]][corner[1]])
					_corner(tool, one[0], one[1], part, one[2])


## Of each corner of [param rows], which go round, how it faces.
static func _normals(rows: Array[Array]) -> Array:
	var found := []
	for row in rows.size():
		var line := PackedVector3Array()
		var count := rows[row].size() - 1
		for i in count + 1:
			var here := i % count
			var round_ := (rows[row][(here + 1) % count][0] as Vector3) - (rows[row][(here + count - 1) % count][0] as Vector3)
			var down := (rows[mini(row + 1, rows.size() - 1)][here][0] as Vector3) - (rows[maxi(row - 1, 0)][here][0] as Vector3)
			var normal := round_.cross(down).normalized()
			if not normal.is_normalized():
				normal = Vector3.UP
			line.append(normal)
		found.append(line)
	return found


static func _stem(tool: SurfaceTool, along: Callable, high: float, thick: float, large: bool, level: int, lot: int, how: Dictionary) -> void:
	var sides: int = maxi(SIDES[large][level] / 2, 4)
	var steps: int = STEPS[large][level]
	var noise := FastNoiseLite.new()
	noise.seed = lot
	noise.frequency = 1.0
	var rows: Array[Array] = []
	# From its top down, a little into the ground.
	for step in steps + 2:
		var t := 1.0 - float(step) / steps if step <= steps else -0.09
		var middle: Vector3 = along.call(maxf(t, 0.0)) + Vector3.UP * minf(t, 0.0) * high
		var row := []
		for side in sides + 1:
			var angle := TAU * (side % sides) / sides
			var way := Vector3(cos(angle), 0.0, sin(angle))
			# Thick at its foot, slender in the middle, wider again where the cap begins.
			var wide := thick * (0.72 + 0.75 * pow(1.0 - clampf(t, 0.0, 1.0), 3.0) + 0.45 * pow(clampf(t, 0.0, 1.0), 9.0))
			if large:
				# Its foot has roots, and its whole length ribs.
				var low := pow(1.0 - clampf(t, 0.0, 1.0), 9.0)
				wide *= 1.0 + low * (0.35 + 0.85 * maxf(sin(angle * 5.0 + lot) * 0.6 + 0.4 * sin(angle * 3.0 + 2.0 * lot), 0.0))
				wide *= 1.0 + 0.05 * sin(angle * 11.0 + 2.0 * sin(t * 5.0)) + 0.13 * noise.get_noise_3d(way.x * 1.3, t * high * 0.55, way.z * 1.3)
			else:
				wide *= 1.0 + 0.16 * noise.get_noise_3d(way.x, t * 4.0, way.z)
			row.append([middle + way * wide, Vector2(float(side) / sides, t * high / (thick * 8.0)), 1.0 - 0.55 * smoothstep(0.62, 1.0, t)])
		rows.append(row)
	_between(tool, rows, STEM, _normals(rows))


static func _cap(tool: SurfaceTool, top: Vector3, up: Vector3, wide: float, form: Dictionary, stem: float, large: bool, level: int, lot: int) -> void:
	var sides: int = SIDES[large][level]
	var rings: int = RINGS[large][level]
	var axis := Vector3.UP.cross(up)
	var turned := Basis(axis.normalized(), Vector3.UP.angle_to(up)) if axis.length() > 0.001 else Basis.IDENTITY
	var noise := FastNoiseLite.new()
	noise.seed = lot
	noise.frequency = 1.0
	# Where a place of the cap is: [param r] from its middle, 0, to its edge, 1.
	var on_top := func(r: float, angle: float) -> Vector3:
		var way := Vector3(cos(angle), 0.0, sin(angle))
		var uneven := 1.0 + 0.09 * sin(2.0 * angle + lot) + 0.05 * sin(5.0 * angle + 2.0 * lot) + 0.05 * noise.get_noise_2d(way.x * 2.0, way.z * 2.0)
		var level_ := (0.075 * sin(3.0 * angle + lot) + 0.05 * sin(7.0 * angle + 3.0 * lot)) * r * r
		var bumps := 0.035 * noise.get_noise_3d(way.x * r * 2.6, 5.0, way.z * r * 2.6)
		var falls: float = form.high * (1.0 - pow(r, form.falls)) - form.edge * pow(r, 14.0)
		return way * (r * wide * uneven) + Vector3.UP * wide * (falls + level_ + bumps)
	# The middle of one that is hollow from above lies on its stem.
	var place := func(at: Vector3) -> Vector3:
		return top + turned * (at + Vector3.UP * maxf(-form.high, 0.0) * wide)
	var rows: Array[Array] = []
	for ring in rings + 1:
		var r := pow(float(ring) / rings, 0.8)
		var row := []
		for side in sides + 1:
			var angle := TAU * (side % sides) / sides
			row.append([place.call(on_top.call(maxf(r, 0.012), angle)), Vector2(float(side) / sides, r), 1.0])
		rows.append(row)
	_between(tool, rows, CAP, _normals(rows))
	# Below: from the edge, a little inwards, up into the cap, and down along the stem. Of a large one each gill is there near by.
	var folds := large and level == 0
	var round_ := sides * 2 if folds else sides
	var under: Array[Array] = []
	var parts := maxi(rings / 2, 2)
	var inner := clampf(stem * 1.05 / wide, 0.05, 0.4)
	for ring in parts + 1:
		var t := float(ring) / parts
		var r := lerpf(1.0, inner, t)
		var row := []
		for side in round_ + 1:
			var angle := TAU * (side % round_) / round_
			var above_: Vector3 = on_top.call(1.0 if ring == 0 else r, angle)
			var thick := wide * (0.0 if ring == 0 else 0.055 + 0.1 * t + (maxf(form.high, 0.0) * 0.35 * sin(t * PI * 0.75)))
			if folds and ring > 0:
				thick += wide * 0.028 * (1.0 if side % 2 == 0 else -1.0)
			var at := above_ - Vector3.UP * thick
			# They go down to where they meet the stem.
			at.y = lerpf(at.y, minf(form.high, 0.0) * wide - 0.03 * wide, smoothstep(0.55, 1.0, t))
			row.append([place.call(at), Vector2(float(side) / round_, r), lerpf(0.85, 0.42, t)])
		under.append(row)
	_between(tool, under, GILLS, _normals(under))


## The skirt that is left on the stem of the veil that once closed the cap.
static func _ring(tool: SurfaceTool, at: Vector3, thick: float, high: float, large: bool, level: int, lot: int) -> void:
	var sides: int = maxi(SIDES[large][level] / 2, 6)
	var rows: Array[Array] = []
	for step in 3:
		var row := []
		for side in sides + 1:
			var angle := TAU * (side % sides) / sides
			var ragged := 0.18 * sin(4.0 * angle + lot) + 0.12 * sin(9.0 * angle)
			var out: float = thick * [0.74, 1.25, 1.75][step] * (1.0 + 0.1 * ragged * step)
			var down: float = high * [0.0, 0.022, 0.075][step] * (1.0 + ragged * 0.5 * step)
			row.append([at + Vector3(cos(angle) * out, -down, sin(angle) * out), Vector2(float(side) / sides, 0.4 * step), 0.75])
		rows.append(row)
	_between(tool, rows, RING, _normals(rows))


## Shelves that grow out of a trunk towards z: of each where it is, x and y, how wide to each side and how far out it reaches, and how thick it is there.
static func _brackets(mesh: ArrayMesh, how: Dictionary, level: int, id: String) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lot := hash(id) % 1000
	var sides: int = [16, 9, 5][level]
	var rings: int = [5, 3, 2][level]
	for shelf: Array in how.shelves:
		lot += 13
		var edge := func(angle: float) -> float:
			return 1.0 + 0.07 * sin(4.0 * angle + lot) + 0.04 * sin(9.0 * angle + 2.0 * lot)
		var tops: Array[Array] = []
		var below: Array[Array] = []
		for ring in rings + 1:
			var r := float(ring) / rings
			var upper := []
			var under := []
			for side in sides + 1:
				# From the one side, over the front, to the other; and a little into the wood.
				var angle := PI * side / sides
				var out: float = r * edge.call(angle)
				var at := Vector3(shelf[0] - cos(angle) * shelf[2] * out, shelf[1], sin(angle) * shelf[3] * out - 0.1 * shelf[3] - 0.06)
				var bent: float = 0.35 * shelf[4] * sin(3.0 * angle + lot) * r * r
				upper.append([at + Vector3.UP * (shelf[4] * (0.85 * (1.0 - pow(r, 2.4)) + 0.06 * sin(r * 21.0)) + bent), Vector2(angle / TAU, r), 1.0])
				under.append([at + Vector3.UP * (bent - shelf[4] * 1.1 * (1.0 - pow(r, 1.6))), Vector2(angle / TAU, r), lerpf(0.4, 0.8, r)])
			tops.append(upper)
			below.append(under)
		_between(tool, tops, CAP, _open_normals(tops, false))
		_between(tool, below, GILLS, _open_normals(below, true))
	_add(mesh, tool, MATERIAL % how.material)


## As [method _normals], for rows that do not go all round.
static func _open_normals(rows: Array[Array], below: bool) -> Array:
	var found := []
	for row in rows.size():
		var line := PackedVector3Array()
		for i in rows[row].size():
			var round_ := (rows[row][mini(i + 1, rows[row].size() - 1)][0] as Vector3) - (rows[row][maxi(i - 1, 0)][0] as Vector3)
			var out := (rows[mini(row + 1, rows.size() - 1)][i][0] as Vector3) - (rows[maxi(row - 1, 0)][i][0] as Vector3)
			var normal := round_.cross(out).normalized()
			if not normal.is_normalized():
				normal = Vector3.UP
			if (normal.y < 0.0) != below:
				normal = -normal
			line.append(normal)
		found.append(line)
	return found


# -- Crystals --------------------------------------------------------------------

static func _crystals(mesh: ArrayMesh, how: Dictionary, level: int, id: String) -> void:
	var about: Array = how.crystals
	var stone: Node3D = (load(RockField.scene_of(about[0])) as PackedScene).instantiate()
	var meshes := TreeField.meshes_of(stone)
	var grown := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * about[1]), Vector3.ZERO)
	var seen := (meshes[0] as ArrayMesh).generate_triangle_mesh()
	var tool := SurfaceTool.new()
	tool.append_from(meshes[level], 0, grown)
	tool.commit(mesh)
	mesh.surface_set_material(0, meshes[level].surface_get_material(0))
	var box: AABB = meshes[0].get_aabb()
	stone.free()
	var chance := RandomNumberGenerator.new()
	chance.seed = hash(id)
	var most := Vector3(about[4][0], about[4][1], about[4][2]).normalized()
	tool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var middle := box.get_center()
	middle.y = maxf(box.end.y * 0.25, 0.0)
	for i in int(about[2]):
		# The largest first, close together, and the small ones farther round it.
		var part: float = float(i) / about[2]
		var way: Vector3 = (most + Vector3(chance.randfn(), chance.randfn() * 0.7, chance.randfn()) * (0.16 + 0.6 * part)).normalized()
		var hit := seen.intersect_ray(middle + way * 20.0, -way)
		var length: float = about[3] * lerpf(1.0, 0.2, pow(part, 0.62)) * chance.randf_range(0.78, 1.15)
		var lean := Vector3(chance.randfn(), chance.randfn(), chance.randfn()) * (0.1 + 0.16 * part)
		var numbers := [chance.randf(), chance.randf() * TAU, chance.randf_range(0.8, 1.25)]
		# Of the small ones fewer from farther away.
		if hit.is_empty() or (level == 1 and part > 0.75) or (level == 2 and part > 0.4):
			continue
		var at: Vector3 = hit.position
		if at.y < -0.05:
			continue
		var up: Vector3 = ((hit.normal as Vector3) * 0.35 + way + lean + Vector3.UP * 0.25).normalized()
		_prism(tool, grown * at - up * length * 0.16, up, length * 1.16, length * 0.125 * numbers[2], numbers[1], numbers[0])
	_add(mesh, tool, MATERIAL % how.material, false)


## A crystal of six sides, with a point that is not quite in its middle.
static func _prism(tool: SurfaceTool, foot: Vector3, up: Vector3, long: float, wide: float, turn: float, lot: float) -> void:
	var aside := up.cross(Vector3.RIGHT if absf(up.x) < 0.8 else Vector3.BACK).normalized()
	var other := up.cross(aside)
	var top := foot + up * long + (aside * cos(lot * 40.0) + other * sin(lot * 40.0)) * wide * 0.35
	var low := PackedVector3Array()
	var high := PackedVector3Array()
	for side in 6:
		var angle := turn + TAU * side / 6.0 + 0.22 * sin(side * 2.4 + lot * 30.0)
		var way := aside * cos(angle) + other * sin(angle)
		low.append(foot + way * wide * 0.92)
		high.append(foot + way * wide + up * (long - wide * (1.35 + 0.5 * sin(side * 1.9 + lot * 50.0))))
	for side in 6:
		var next := (side + 1) % 6
		_face(tool, [low[side], high[side], high[next]], [0.0, 0.8, 0.8], lot, foot + up * long * 0.3)
		_face(tool, [low[side], high[next], low[next]], [0.0, 0.8, 0.0], lot, foot + up * long * 0.3)
		_face(tool, [high[side], top, high[next]], [0.8, 1.0, 0.8], lot, foot + up * long * 0.3)


static func _face(tool: SurfaceTool, corners: Array, up: Array, lot: float, inside: Vector3) -> void:
	var normal: Vector3 = ((corners[2] as Vector3) - corners[0]).cross((corners[1] as Vector3) - corners[0]).normalized()
	if normal.dot((corners[0] as Vector3) - inside) < 0.0:
		corners = [corners[0], corners[2], corners[1]]
		up = [up[0], up[2], up[1]]
		normal = -normal
	for i in 3:
		tool.set_normal(normal)
		tool.set_uv(Vector2(up[i], lot))
		tool.set_uv2(Vector2(up[i], lot))
		tool.add_vertex(corners[i])


# -- Ice -------------------------------------------------------------------------

static func _ice(mesh: ArrayMesh, how: Dictionary, level: int) -> bool:
	for part: Array in [["rock", "res://assets/rocks/granite.tres", 0], ["ice", MATERIAL % ("ice" if how.has("rock") else "ice_block"), 1]]:
		if not how.has(part[0]):
			continue
		var arrays := Rocks._shape(how[part[0]])
		if arrays.is_empty():
			return false
		var few := Fallen._simplified(arrays, how.triangles[part[2]][level])
		few[Mesh.ARRAY_COLOR] = null
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, few)
		mesh.surface_set_material(mesh.get_surface_count() - 1, load(part[1]))
	return true
