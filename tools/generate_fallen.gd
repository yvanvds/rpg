extends SceneTree
## Builds the dead wood and the boulders of the woods (#400; docs/design/trees-and-foliage.md, "Dead wood and boulders"), which
## FallenField draws: of each of [constant KINDS] a scene, res://assets/fallen/<id>.scn, with three meshes from the most to the
## least detail (*_LOD0 to *_LOD2) and shapes where it is solid: of a scan the first mesh itself, so that one stands on what one sees, and
## of what is made here convex ones along the trunk and the thicker branches.
##
## Trunks, branches, stubs and roots are made here, in the bark of the trees (assets/trees/), with bare wood where they broke. The boulders,
## the stumps and two old logs are scans, of which this takes the models from the cache of tools/generate_fallen_scans.py: run that first.
##
## Each lies with its own ground at y = 0, and what is long along +x from its origin: a trunk's roots are there. Its numbers for
## data/world/fallen.json (how long and how wide it is) are printed.
##
## Each is an asset of its own (tools/asset_manifest.json), with the rules for --only, --all and --force of
## tools/asset_manifest.gd. Run from the repo root:
##
##     godot --headless -s tools/generate_fallen.gd -- --only oak_trunk

const AssetManifest := preload("res://tools/asset_manifest.gd")
const OUT := "res://assets/fallen/%s.scn"
const MATERIAL := "res://assets/fallen/%s.tres"
const SCANS := ".cache/rpg-worldgen/scans"
## Id -> [the method that makes it, and what that takes]. The metres of a trunk are its length up to where it forks, how thick it is at the foot and there, to each side.
const KINDS := {
	"oak_trunk": ["_uprooted", {"bark": "oak_bark", "long": 8.5, "thick": Vector2(0.46, 0.3), "plate": 1.55, "crooked": 0.35, "stubs": 7, "limbs": 3}],
	"beech_trunk": ["_uprooted", {"bark": "beech_bark", "long": 11.5, "thick": Vector2(0.4, 0.22), "plate": 1.45, "crooked": 0.12, "stubs": 6, "limbs": 2}],
	"birch_trunk": ["_snapped", {"bark": "birch_bark", "long": 7.0, "thick": Vector2(0.15, 0.07), "crooked": 0.25, "stubs": 9, "limbs": 2}],
	"oak_log": ["_log", {"bark": "oak_bark", "long": 5.4, "thick": Vector2(0.4, 0.34), "crooked": 0.16, "stubs": 3}],
	"beech_log": ["_log", {"bark": "beech_bark", "long": 4.2, "thick": Vector2(0.29, 0.25), "crooked": 0.07, "stubs": 2}],
	"birch_log": ["_log", {"bark": "birch_bark", "long": 3.0, "thick": Vector2(0.14, 0.11), "crooked": 0.08, "stubs": 2}],
	"oak_snag": ["_snag", {"bark": "oak_bark", "high": 2.5, "thick": Vector2(0.44, 0.38)}],
	"beech_snag": ["_snag", {"bark": "beech_bark", "high": 3.3, "thick": Vector2(0.38, 0.32)}],
	"birch_snag": ["_snag", {"bark": "birch_bark", "high": 1.9, "thick": Vector2(0.15, 0.13)}],
	"oak_branch": ["_branch", {"bark": "oak_bark", "long": 3.4, "thick": 0.085, "crooked": 0.3, "twigs": 8}],
	"beech_branch": ["_branch", {"bark": "beech_bark", "long": 3.2, "thick": 0.065, "crooked": 0.14, "twigs": 9}],
	"birch_branch": ["_branch", {"bark": "birch_bark", "long": 2.4, "thick": 0.045, "crooked": 0.18, "twigs": 8}],
	"oak_roots": ["_roots", {"bark": "oak_bark", "foot": 0.7, "long": Vector2(1.5, 3.1), "thick": 0.13, "count": 7}],
	"beech_roots": ["_roots", {"bark": "beech_bark", "foot": 0.7, "long": Vector2(1.3, 2.7), "thick": 0.11, "count": 8}],
	"oak_sawn": ["_sawn", {"bark": "oak_bark", "high": 0.4, "thick": Vector2(0.44, 0.36)}],
	"beech_sawn": ["_sawn", {"bark": "beech_bark", "high": 0.34, "thick": Vector2(0.36, 0.3)}],
	"sawn_log": ["_log", {"bark": "beech_bark", "long": 4.4, "thick": Vector2(0.27, 0.23), "crooked": 0.03, "stubs": 0, "ends": SAWN}],
	"cordwood": ["_cordwood", {"bark": "beech_bark", "long": 2.3, "high": 1.15, "deep": 1.05, "thick": Vector2(0.06, 0.115)}],
	"fir_trunk": ["_uprooted", {"bark": "fir_bark", "long": 11.5, "thick": Vector2(0.31, 0.13), "plate": 1.75, "neck": 0.19, "crooked": 0.06, "stubs": 26, "limbs": 1}],
	"fir_hung": ["_hung", {"bark": "fir_bark", "long": 10.5, "high": 2.2, "thick": Vector2(0.27, 0.12), "crooked": 0.05, "stubs": 22, "limbs": 1}],
	"fir_log": ["_log", {"bark": "fir_bark", "long": 5.6, "thick": Vector2(0.27, 0.23), "crooked": 0.04, "stubs": 5}],
	"fir_snag": ["_snag", {"bark": "fir_bark", "high": 3.6, "thick": Vector2(0.3, 0.24)}],
	"fir_branch": ["_branch", {"bark": "fir_bark", "long": 2.7, "thick": 0.045, "crooked": 0.08, "twigs": 12}],
	"fir_sawn": ["_sawn", {"bark": "fir_bark", "high": 0.32, "thick": Vector2(0.32, 0.27)}],
	"fir_pole": ["_log", {"bark": "fir_bark", "long": 7.5, "thick": Vector2(0.24, 0.17), "crooked": 0.03, "stubs": 0, "ends": SAWN}],
	"log_stack": ["_stack", {"bark": "fir_bark", "long": 6.0, "thick": Vector2(0.19, 0.25), "wide": 5}],
	"giant_trunk": ["_fallen_giant", {"bark": "giant_bark", "long": 34.0, "thick": Vector2(1.5, 0.95), "plate": 3.7, "neck": 0.42, "crooked": 0.9, "as_drawn": true}],
	"giant_log": ["_log", {"bark": "giant_bark", "long": 7.0, "thick": Vector2(0.72, 0.62), "crooked": 0.2, "stubs": 1, "as_drawn": true}],
	"giant_bough": ["_branch", {"bark": "giant_bark", "long": 7.5, "thick": 0.17, "crooked": 0.22, "twigs": 10}],
	"duskleaf_trunk": ["_uprooted", {"bark": "duskleaf_bark", "long": 6.4, "thick": Vector2(0.23, 0.14), "plate": 0.95, "crooked": 0.4, "stubs": 6, "limbs": 3}],
	"duskleaf_log": ["_log", {"bark": "duskleaf_bark", "long": 3.2, "thick": Vector2(0.21, 0.18), "crooked": 0.14, "stubs": 2}],
	"duskleaf_branch": ["_branch", {"bark": "duskleaf_bark", "long": 2.8, "thick": 0.06, "crooked": 0.3, "twigs": 8}],
	"alder_trunk": ["_snapped", {"bark": "alder_bark", "long": 8.5, "thick": Vector2(0.21, 0.08), "crooked": 0.15, "stubs": 12, "limbs": 1}],
	"alder_snag": ["_snag", {"bark": "alder_bark", "high": 2.6, "thick": Vector2(0.22, 0.18)}],
	"alder_log": ["_log", {"bark": "alder_bark", "long": 3.6, "thick": Vector2(0.2, 0.17), "crooked": 0.08, "stubs": 3}],
	# What lies where palewoods stand (#454): bare wood all through.
	"pale_trunk": ["_snapped", {"bark": "pale_bark", "bare": "pale_bark", "long": 7.5, "thick": Vector2(0.38, 0.17), "crooked": 0.3, "stubs": 6, "limbs": 2}],
	"pale_limb": ["_branch", {"bark": "pale_bark", "bare": "pale_bark", "long": 3.6, "thick": 0.11, "crooked": 0.34, "twigs": 6}],
	"pale_splinters": ["_splinters", {"bark": "pale_bark", "bare": "pale_bark", "wide": 1.3, "count": 11}],
	"stump_a": ["_stump", {"scan": "tree_stump_01", "material": "stump_a"}],
	"stump_b": ["_stump", {"scan": "tree_stump_02", "material": "stump_b"}],
	"old_log": ["_scanned_log", {"scan": "dead_tree_trunk", "material": "log", "down": 0.04}],
	"old_limb": ["_scanned_log", {"scan": "dead_tree_trunk_02", "material": "limb", "down": 0.24}],
	"boulder_a": ["_boulder", {"scan": "rock_moss_set_01", "node": "rock01", "material": "rocks_a"}],
	"boulder_b": ["_boulder", {"scan": "rock_moss_set_01", "node": "rock02", "material": "rocks_a"}],
	"boulder_c": ["_boulder", {"scan": "rock_moss_set_01", "node": "rock04", "material": "rocks_a"}],
	"boulder_d": ["_boulder", {"scan": "rock_moss_set_01", "node": "rock06", "material": "rocks_a"}],
	"boulder_e": ["_boulder", {"scan": "rock_moss_set_02", "node": "rock07", "material": "rocks_b"}],
	"boulder_f": ["_boulder", {"scan": "rock_moss_set_02", "node": "rock08", "material": "rocks_b"}],
	"boulder_g": ["_boulder", {"scan": "rock_moss_set_02", "node": "rock10", "material": "rocks_b"}],
	"boulder_h": ["_boulder", {"scan": "rock_moss_set_02", "node": "rock12", "material": "rocks_b"}],
	"crag_a": ["_boulder", {"scan": "rock_moss_set_01", "node": "rock04", "material": "crags", "grown": Vector3(3.3, 2.9, 3.4), "triangles": CRAG_TRIANGLES}],
	"crag_b": ["_boulder", {"scan": "rock_moss_set_01", "node": "rock05", "material": "crags", "grown": Vector3(3.3, 3.9, 2.7), "triangles": CRAG_TRIANGLES}],
	"crag_c": ["_boulder", {"scan": "rock_moss_set_01", "node": "rock01", "material": "crags", "grown": Vector3(2.8, 3.4, 2.5), "triangles": CRAG_TRIANGLES}],
}
## How far the splinters of what was sawn stand out, against its radius.
const SAWN := Vector2(0.03, 0.03)
## Metres that one turn of a bark's texture covers, as on the trees; and of the wood and the earth.
const COVERS := {"oak_bark": 1.45, "beech_bark": 2.7, "birch_bark": 1.4, "fir_bark": 1.7, "giant_bark": 3.9, "duskleaf_bark": 2.4, "alder_bark": 1.9, "pale_bark": 1.6, "wood": 0.8, "earth": 1.6}
## The most triangles of the meshes of a scan, and of one that is as large as a house.
const SCAN_TRIANGLES: Array[int] = [2600, 700, 180]
const CRAG_TRIANGLES: Array[int] = [9000, 3500, 1100]
## How much of a boulder is in the ground.
const BURIED := 0.2


func _init() -> void:
	var owned := {}
	for id: String in KINDS:
		owned[id] = [OUT % id]
	var manifest: RefCounted = AssetManifest.open()
	var build: Variant = manifest.select("generate_fallen.gd", owned, OS.get_cmdline_user_args())
	if build == null:
		quit(1)
		return
	var written: Array = []
	for id: String in build:
		var thing := make(id)
		if thing == null:
			quit(1)
			return
		var scene := PackedScene.new()
		scene.pack(thing)
		if ResourceSaver.save(scene, OUT % id, ResourceSaver.FLAG_COMPRESS) != OK:
			printerr("generate_fallen.gd: could not write %s" % OUT % id)
			quit(1)
			return
		written.append(OUT % id)
		var triangles := TreeField.meshes_of(thing).map(func(mesh: ArrayMesh) -> int:
			var count := 0
			for surface in mesh.get_surface_count():
				count += mesh.surface_get_array_index_len(surface) / 3
			return count)
		var box: AABB = TreeField.meshes_of(thing)[0].get_aabb()
		print("generate_fallen.gd: wrote %s, %s triangles, %d shapes, from %.2v to %.2v" % [id, triangles, thing.find_children("*", "CollisionShape3D", true, false).size(), box.position, box.end])
		thing.free()
	manifest.record(written, "res://tools/generate_fallen.gd")
	quit()


## The scene of the kind [param id], or null when its scan is not there.
static func make(id: String) -> Node3D:
	var how: Array = KINDS[id]
	var root := Node3D.new()
	root.name = id.to_pascal_case()
	var solid: Array[Shape3D] = []
	for level in 3:
		var mesh: ArrayMesh
		if how[1].has("scan"):
			mesh = _of_scan(id, how[0], how[1], level)
		else:
			var wood := Wood.new(id, level)
			wood.bare = how[1].get("bare", "wood")
			match how[0]:
				"_uprooted": _uprooted(wood, how[1])
				"_fallen_giant": _fallen_giant(wood, how[1])
				"_snapped": _snapped(wood, how[1])
				"_log": _log(wood, how[1])
				"_snag": _snag(wood, how[1])
				"_sawn": _sawn(wood, how[1])
				"_cordwood": _cordwood(wood, how[1])
				"_hung": _hung(wood, how[1])
				"_stack": _stack(wood, how[1])
				"_branch": _branch(wood, how[1])
				"_roots": _roots(wood, how[1])
				"_splinters": _splinters(wood, how[1])
			mesh = ArrayMesh.new()
			var surfaces := wood.surfaces()
			for material in surfaces:
				_add_surface(mesh, surfaces[material], material)
			if level == 0:
				for hull: PackedVector3Array in wood.hulls if not how[1].has("as_drawn") else ([] as Array[PackedVector3Array]):
					solid.append(ConvexPolygonShape3D.new())
					solid[-1].points = hull
		if mesh == null:
			root.free()
			return null
		if level == 0 and (how[1].has("scan") or how[1].has("as_drawn")):
			solid.append(mesh.create_trimesh_shape())
		var part := MeshInstance3D.new()
		part.name = "%s_LOD%d" % [root.name, level]
		part.mesh = mesh
		part.visible = level == 0
		root.add_child(part)
		part.owner = root
	if not solid.is_empty():
		var body := StaticBody3D.new()
		body.name = "Solid"
		root.add_child(body)
		body.owner = root
		for one in solid:
			var shape := CollisionShape3D.new()
			shape.shape = one
			body.add_child(shape, true)
			shape.owner = root
	return root


# -- What is made here ---------------------------------------------------------

## A whole tree that the wind pushed over: the plate of its roots with the earth in it stands up, and the trunk rests on what is left of its crown.
static func _uprooted(wood: Wood, how: Dictionary) -> void:
	var plate: float = how.plate
	# The trunk begins at the height at which the plate stands half in the ground.
	var from := Vector3(0.0, 0.5 * plate, 0.0)
	_trunk(wood, how, from, 1.5, 0.0)
	wood.plate(from + Vector3(0.12, 0, 0), plate, how.get("neck", 0.28))
	var hull := PackedVector3Array()
	for i in 10:
		var way := Vector3(0, cos(TAU * i / 10.0), sin(TAU * i / 10.0)) * plate * 0.88
		hull.append_array([from + way + Vector3(-0.2, 0, 0), from + way * 0.9 + Vector3(0.3, 0, 0)])
	wood.hulls.append(hull)
	for i in 13:
		var turn := TAU * (i + wood.rng.randf_range(-0.35, 0.35)) / 13.0
		var out_ := Vector3(0, cos(turn), sin(turn))
		var long := plate * wood.rng.randf_range(0.75, 1.35)
		var bend := wood.rng.randf_range(-0.9, 0.9)
		var path := PackedVector3Array()
		for step in 6:
			var t := step / 5.0
			var way := out_.rotated(Vector3.RIGHT, bend * t * t)
			path.append(from + Vector3(-0.1 - 0.24 * sin(PI * minf(t * 1.4, 1.0)) + 0.3 * t * t * wood.rng.randf_range(-0.6, 1.0), 0, 0) + way * (0.12 + long * t))
		var thick := wood.rng.randf_range(0.055, 0.12)
		wood.limb(path, _taper(path.size(), thick, thick * 0.14), how.bark, 6)


## A tree so large that one walks on it (#412): the wall of its roots is higher than a house's door, and its trunk has sunk so far into the ground that one can step on it
## at its broken end, and go up along it. It is solid as it is drawn ("as_drawn").
static func _fallen_giant(wood: Wood, how: Dictionary) -> void:
	var rng := wood.rng
	var plate: float = how.plate
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	var sways := rng.randf_range(0, TAU)
	var steps := 26
	for step in steps + 1:
		var t := float(step) / steps
		var thick: float = lerpf(how.thick.x, how.thick.y, t) * lerpf(1.3, 1.0, smoothstep(0.0, 0.1, t))
		# How high its back is: into the ground at its end.
		var back := lerpf(3.0, 1.75, smoothstep(0.0, 0.45, t)) - 0.55 * smoothstep(0.4, 0.8, t) - 1.55 * smoothstep(0.78, 1.0, t)
		radii.append(thick)
		path.append(Vector3(how.long * t, back - thick, how.crooked * (sin(sways + t * 4.2) - sin(sways)) * minf(t * 3.0, 1.0)))
	wood.limb(path, radii, how.bark, 26, 0.0, 0.5)
	var from := Vector3(0.0, 0.42 * plate, 0.0)
	wood.plate(from + Vector3(0.1, 0, 0), plate, how.neck)
	# Its roots, the walls between which one walked while it stood.
	for i in 17:
		var turn := TAU * (i + rng.randf_range(-0.3, 0.3)) / 17.0
		var out_ := Vector3(0, cos(turn), sin(turn))
		var long := plate * rng.randf_range(0.85, 1.45)
		var bend := rng.randf_range(-0.8, 0.8)
		var root := PackedVector3Array()
		for step in 7:
			var t := step / 6.0
			root.append(from + Vector3(-0.15 - 0.7 * sin(PI * minf(t * 1.3, 1.0)) + 0.9 * t * t * rng.randf_range(-0.7, 1.0), 0, 0) + out_.rotated(Vector3.RIGHT, bend * t * t) * (0.4 + long * t))
		var thick := rng.randf_range(0.17, 0.4)
		wood.limb(root, _taper(root.size(), thick, thick * 0.16), how.bark, 8)
	# Of its boughs there are stumps, to both sides: none on its back, where one walks.
	for i in 6:
		var t := lerpf(0.42, 0.8, (i + rng.randf_range(0.2, 0.8)) / 6.0)
		var side := 1.0 if i % 2 == 0 else -1.0
		_bough(wood, how.merged({"crooked": 0.1}, true), _along(path, t), Vector3(0.8, 0.22, side).normalized(), rng.randf_range(3.0, 6.5), rng.randf_range(0.24, 0.42), rng.randf_range(0.1, 0.5), 0)


## A slender tree that broke: the end by its stub is splintered.
static func _snapped(wood: Wood, how: Dictionary) -> void:
	_trunk(wood, how, Vector3(0.0, how.thick.x * 0.85, 0.0), 1.0, 2.2)


## A trunk from [param from], down to where it rests on the ground and forks, with the stubs of its branches. It is [param flare] times as thick at its foot.
static func _trunk(wood: Wood, how: Dictionary, from: Vector3, flare: float, splinters: float) -> void:
	var rng := wood.rng
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	var steps := 12
	var sways := rng.randf_range(0, TAU)
	for step in steps + 1:
		var t := float(step) / steps
		var thick: float = lerpf(how.thick.x, how.thick.y, t) * lerpf(flare, 1.0, smoothstep(0.0, 0.13, t))
		radii.append(thick)
		var aside: float = how.crooked * (sin(sways + t * 5.0) - sin(sways)) * minf(t * 3.0, 1.0)
		path.append(Vector3(how.long * t, lerpf(from.y, how.thick.y * 0.8, pow(t, 0.8)) + 0.25 * how.crooked * sin(t * 7.0 + sways) * t * (1.0 - t) * 4.0, aside))
	wood.limb(path, radii, how.bark, 14, splinters, 0.0)
	for step in steps:
		wood.solid(path[step], path[step + 1], radii[step], radii[step + 1])
	# What is left of its crown.
	for i in int(how.limbs):
		var spread := lerpf(-0.55, 0.55, float(i) / maxi(how.limbs - 1, 1)) + rng.randf_range(-0.12, 0.12)
		var way := (path[-1] - path[-2]).normalized().rotated(Vector3.UP, spread)
		_bough(wood, how, path[-1] - way * 0.25, way, how.long * rng.randf_range(0.26, 0.4), how.thick.y * (0.97 if i == how.limbs - 1 else rng.randf_range(0.55, 0.75)), rng.randf_range(0.0, 0.3), 5)
	for i in int(how.stubs):
		var t := lerpf(0.4, 0.95, (i + rng.randf_range(0.1, 0.9)) / how.stubs)
		var at := _along(path, t)
		var thick: float = lerpf(how.thick.x, how.thick.y, t)
		# Up, or to a side: what was below it broke off in the fall.
		var turn := rng.randf_range(0.35, 1.75) * (1.0 if i % 2 == 0 else -1.0) if i % 4 != 3 else rng.randf_range(-0.3, 0.3)
		var way := Vector3(rng.randf_range(0.3, 1.3), cos(turn), sin(turn)).normalized()
		_bough(wood, how, at, way, rng.randf_range(0.25, 1.9) * lerpf(0.5, 1.0, minf(thick / 0.25, 1.0)), thick * rng.randf_range(0.2, 0.4), rng.randf_range(-0.5, 0.6), 2)


## A branch that broke off somewhere, with [param twigs] of its own.
static func _bough(wood: Wood, how: Dictionary, from: Vector3, way: Vector3, long: float, thick: float, sags: float, twigs: int) -> void:
	var rng := wood.rng
	var path := PackedVector3Array([from])
	var steps := 5
	var side := way.cross(Vector3.UP).normalized() if absf(way.y) < 0.95 else Vector3.RIGHT
	var curls := rng.randf_range(-0.5, 0.5)
	for step in steps:
		way = way.rotated(Vector3.UP, curls / steps + rng.randf_range(-1, 1) * how.crooked * 0.6).rotated(side, -sags / steps + rng.randf_range(-1, 1) * how.crooked * 0.4)
		var next := path[-1] + way * long / steps
		# It lies on the ground, and does not go into it.
		next.y = maxf(next.y, thick * 0.55)
		path.append(next)
	var radii := _taper(steps + 1, thick, thick * 0.4)
	wood.limb(path, radii, how.bark, 8 if thick > 0.1 else 6, 0.0, 1.8)
	if thick > 0.1:
		for step in steps:
			wood.solid(path[step], path[step + 1], radii[step], radii[step + 1])
	if wood.level == 2:
		twigs = mini(twigs, 1)
	for i in twigs:
		var t := lerpf(0.3, 0.95, (i + wood.fine.randf()) / twigs)
		var out_ := (path[-1] - path[0]).normalized().rotated(Vector3.UP, wood.fine.randf_range(0.5, 1.1) * (1.0 if i % 2 == 0 else -1.0)).rotated(side, wood.fine.randf_range(-0.2, 0.7))
		_twig(wood, how.bark, _along(path, t), out_, long * wood.fine.randf_range(0.2, 0.42), lerpf(thick, thick * 0.4, t) * 0.45)


static func _twig(wood: Wood, bark: String, from: Vector3, way: Vector3, long: float, thick: float) -> void:
	var path := PackedVector3Array([from])
	for step in 3:
		way = (way + Vector3(wood.fine.randf_range(-1, 1), wood.fine.randf_range(-1, 1), wood.fine.randf_range(-1, 1)) * 0.22).normalized()
		var next := path[-1] + way * long / 3.0
		next.y = maxf(next.y, thick)
		path.append(next)
	wood.limb(path, _taper(4, thick, thick * 0.3), bark, 4)


## A piece of a trunk that has lain there for long, broken at both ends, or sawn off there.
static func _log(wood: Wood, how: Dictionary) -> void:
	var rng := wood.rng
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	var sways := rng.randf_range(0, TAU)
	for step in 9:
		var t := step / 8.0
		var thick := lerpf(how.thick.x, how.thick.y, t)
		radii.append(thick * (1.0 + 0.05 * sin(t * 17.0 + sways)))
		path.append(Vector3(how.long * (t - 0.5), thick * 0.72, how.crooked * (sin(t * 4.0 + sways))))
	var ends: Vector2 = how.get("ends", Vector2(1.0, 1.4))
	wood.limb(path, radii, how.bark, 14, ends.x, ends.y)
	for step in 8:
		wood.solid(path[step], path[step + 1], radii[step], radii[step + 1])
	for i in int(how.stubs):
		var turn := rng.randf_range(-1.3, 1.3)
		var way := Vector3(0.5, cos(turn), sin(turn)).normalized()
		_bough(wood, how, _along(path, rng.randf_range(0.2, 0.9)), way, rng.randf_range(0.25, 0.7), how.thick.y * rng.randf_range(0.25, 0.4), 0.0, 0)


## What still stands of a tree that broke.
static func _snag(wood: Wood, how: Dictionary) -> void:
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	var leans := wood.rng.randf_range(-0.1, 0.1)
	for t: float in [0.0, 0.03, 0.08, 0.15, 0.25, 0.42, 0.6, 0.8, 1.0]:
		path.append(Vector3(leans * t, -0.35 + (how.high + 0.35) * t, 0.5 * leans * sin(t * 4.0)))
		radii.append(lerpf(how.thick.x, how.thick.y, t) * (1.0 + 0.75 * pow(maxf(1.0 - t * how.high / 0.9, 0.0), 2.0)))
	wood.limb(path, radii, how.bark, 22, 0.0, 2.2, 0.24)
	wood.solid(path[2], path[4], radii[3], radii[4])
	wood.solid(path[4], path[8], radii[4], radii[8])


## What is left of a tree that was sawn off.
static func _sawn(wood: Wood, how: Dictionary) -> void:
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	for t: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
		path.append(Vector3(0.0, -0.3 + (how.high + 0.3) * t, 0.0))
		radii.append(lerpf(how.thick.x, how.thick.y, t) * (1.0 + 0.35 * (1.0 - t) * (1.0 - t)))
	wood.limb(path, radii, how.bark, 20, 0.0, SAWN.y, 0.16)
	wood.solid(path[1], path[4], radii[2], radii[4])


## Short pieces that somebody split and stacked between two stakes, along x.
static func _cordwood(wood: Wood, how: Dictionary) -> void:
	var rng := wood.rng
	for side: float in [-1.0, 1.0]:
		var foot := Vector3(side * (how.long * 0.5 + 0.05), -0.2, 0.05 * side)
		wood.limb(PackedVector3Array([foot, foot + Vector3(side * 0.05, how.high + 0.4, 0.0)]), PackedFloat32Array([0.04, 0.03]), how.bark, 6, 0.0, SAWN.y)
	var y := 0.0
	while y < how.high:
		var x: float = -how.long * 0.5
		var highest := 0.0
		while true:
			var thick := rng.randf_range(how.thick.x, how.thick.y)
			if x + 2.0 * thick > how.long * 0.5:
				break
			var at := Vector3(x + thick, y + thick * 0.95, rng.randf_range(-0.04, 0.04))
			var long: float = how.deep * rng.randf_range(0.94, 1.04) * 0.5
			var turn := rng.randf_range(-0.03, 0.03)
			wood.limb(PackedVector3Array([at + Vector3(-turn, 0, -long), at + Vector3(turn, 0, long)]), PackedFloat32Array([thick, thick * 0.92]), how.bark, 8, SAWN.x, SAWN.y)
			x += 2.0 * thick
			highest = maxf(highest, thick)
		y += 1.55 * highest
	var hull := PackedVector3Array()
	for corner in 8:
		hull.append(Vector3(how.long * (0.5 if corner & 1 else -0.5), y - 0.04 if corner & 2 else -0.1, how.deep * (0.5 if corner & 4 else -0.5)))
	wood.hulls.append(hull)


## A tree that broke above one's head and still hangs on its stump, its top on the ground.
static func _hung(wood: Wood, how: Dictionary) -> void:
	_snag(wood, {"bark": how.bark, "high": how.high, "thick": Vector2(how.thick.x * 1.12, how.thick.x)})
	_trunk(wood, how, Vector3(-0.1, how.high + 0.25 * how.thick.x, 0.0), 1.0, 1.6)


## Trunks that wait to be fetched, in a pile that is [code]wide[/code] at the foot, along x, between two stakes on each side.
static func _stack(wood: Wood, how: Dictionary) -> void:
	var rng := wood.rng
	var step: float = how.thick.x + how.thick.y
	for row in int(how.wide) - 1:
		for i in int(how.wide) - row:
			var thick := rng.randf_range(how.thick.x, how.thick.y)
			var at := Vector3(rng.randf_range(-0.25, 0.25), 0.5 * step * 0.94 + row * step * 0.82, (i - 0.5 * (int(how.wide) - row - 1)) * step + rng.randf_range(-0.02, 0.02))
			var half := Vector3(0.5 * how.long * rng.randf_range(0.93, 1.03), 0.0, rng.randf_range(-0.03, 0.03))
			var ends: Array[float] = [thick, thick * rng.randf_range(0.78, 0.92)]
			if rng.randf() < 0.5:
				ends.reverse()
			wood.limb(PackedVector3Array([at - half, at, at + half]), PackedFloat32Array([ends[0], 0.5 * (ends[0] + ends[1]), ends[1]]), how.bark, 10, SAWN.x, SAWN.y)
			wood.solid(at - half, at + half, ends[0], ends[1])
	for x: float in [-0.3, 0.3]:
		for side: float in [-1.0, 1.0]:
			var foot := Vector3(x * how.long, -0.3, side * (0.5 * int(how.wide) * step + 0.07))
			wood.limb(PackedVector3Array([foot, foot + Vector3(0.02, 1.35, side * 0.12)]), PackedFloat32Array([0.05, 0.04]), how.bark, 6, 0.0, SAWN.y)


## A branch that came down, with its twigs.
static func _branch(wood: Wood, how: Dictionary) -> void:
	var rng := wood.rng
	var path := PackedVector3Array([Vector3(-how.long / 2.0, how.thick, 0)])
	var way := Vector3.RIGHT
	for step in 7:
		way = way.rotated(Vector3.UP, rng.randf_range(-1, 1) * how.crooked)
		var arch: float = 0.2 * sin(PI * (step + 1) / 7.0) * how.crooked / 0.3
		path.append(Vector3(path[-1].x + way.x * how.long / 7.0, how.thick * 0.8 + arch, path[-1].z + way.z * how.long / 7.0))
	wood.limb(path, _taper(8, how.thick, how.thick * 0.2), how.bark, 7, 2.0, 0.0)
	for i in int(how.twigs) if wood.level < 2 else 4:
		var t := lerpf(0.2, 0.95, (i + 0.5) / how.twigs)
		var side := 1.0 if i % 2 == 0 else -1.0
		var at := _along(path, t)
		var out_ := Vector3(1, 0, 0).rotated(Vector3.UP, side * rng.randf_range(0.5, 1.0)) + Vector3.UP * rng.randf_range(-0.1, 0.4)
		var long: float = how.long * rng.randf_range(0.2, 0.42) * (1.15 - 0.6 * t)
		var thick: float = lerpf(how.thick, how.thick * 0.2, t) * 0.55
		var twig := PackedVector3Array([at])
		for step in 4:
			out_ = (out_ + Vector3(0, -0.12, 0) + Vector3(rng.randf_range(-1, 1), 0.3 * rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * how.crooked * 0.6).normalized()
			var next := twig[-1] + out_ * long / 4.0
			next.y = maxf(next.y, thick)
			twig.append(next)
		wood.limb(twig, _taper(5, thick, thick * 0.3), how.bark, 5)
		if wood.level < 2:
			for k in 3 if wood.level == 0 else 1:
				_twig(wood, how.bark, _along(twig, wood.fine.randf_range(0.3, 0.9)), out_.rotated(Vector3.UP, wood.fine.randf_range(-0.9, 0.9)), long * wood.fine.randf_range(0.25, 0.5), thick * 0.45)


## What flew off a trunk that burst: long pieces of its wood, most of them flat on the ground, and some that stuck in it.
static func _splinters(wood: Wood, how: Dictionary) -> void:
	var rng := wood.rng
	for i in int(how.count):
		var at: Vector2 = Vector2.from_angle(TAU * (i + rng.randf()) / how.count) * how.wide * sqrt(rng.randf_range(0.02, 1.0))
		var long := rng.randf_range(0.3, 1.25)
		var thick := rng.randf_range(0.025, 0.06)
		var flat := Vector2.from_angle(rng.randf_range(0.0, TAU))
		var up := rng.randf_range(0.5, 1.4) if i % 4 == 0 else rng.randf_range(-0.03, 0.06)
		var way := Vector3(flat.x, up, flat.y).normalized()
		var from := Vector3(at.x, thick * 0.6 if i % 4 != 0 else -0.08, at.y)
		var bend := Vector3(-flat.y, 0.0, flat.x) * rng.randf_range(-0.05, 0.05)
		wood.limb(PackedVector3Array([from, from + way * long * 0.5 + bend, from + way * long]), PackedFloat32Array([thick, thick * 0.85, thick * 0.3]), how.bark, 5, 2.0, 4.0)


## The roots of a tree that stands in the middle, where the earth went from over them.
static func _roots(wood: Wood, how: Dictionary) -> void:
	var rng := wood.rng
	for i in int(how.count):
		var turn: float = TAU * (i + rng.randf_range(-0.3, 0.3)) / how.count
		var long := rng.randf_range(how.long.x, how.long.y)
		var thick: float = how.thick * rng.randf_range(0.7, 1.15)
		var way := Vector2.from_angle(turn)
		var at: Vector2 = way * how.foot * 0.55
		var path := PackedVector3Array([Vector3(at.x, 0.26, at.y)])
		var radii := PackedFloat32Array([thick * 1.25])
		var dips := rng.randf_range(0, TAU)
		for step in 9:
			var t := (step + 1) / 9.0
			way = way.rotated(rng.randf_range(-0.34, 0.34))
			at += way * long / 9.0
			var radius := lerpf(thick, thick * 0.22, t)
			# In and out of the earth, and into it for good at the end.
			var high := lerpf(0.2, 0.0, smoothstep(0.0, 0.3, t)) + radius * (0.35 + 0.6 * sin(dips + t * 9.0)) - 0.1 * smoothstep(0.75, 1.0, t)
			path.append(Vector3(at.x, high, at.y))
			radii.append(radius)
			if step == 3 and i % 2 == 0 and wood.level < 2:
				var fork := way.rotated(0.7 if i % 4 == 0 else -0.7)
				var side := PackedVector3Array([path[-1]])
				for k in 4:
					fork = fork.rotated(wood.fine.randf_range(-0.3, 0.3))
					side.append(Vector3(side[-1].x + fork.x * long / 9.0, radius * 0.3 - 0.03 * k, side[-1].z + fork.y * long / 9.0))
				wood.limb(side, _taper(5, radius * 0.7, radius * 0.2), how.bark, 6)
		wood.limb(path, radii, how.bark, 8)


static func _taper(count: int, from: float, to: float) -> PackedFloat32Array:
	var radii := PackedFloat32Array()
	for i in count:
		radii.append(lerpf(from, to, float(i) / (count - 1)))
	return radii


static func _along(path: PackedVector3Array, t: float) -> Vector3:
	var at := clampf(t, 0.0, 1.0) * (path.size() - 1)
	var i := mini(floori(at), path.size() - 2)
	return path[i].lerp(path[i + 1], at - i)


## Puts together tubes of bark, ends of bare wood and earth, in one of the three levels of detail.
class Wood:
	var level := 0
	## For what all levels have, and for what one has more of.
	var rng := RandomNumberGenerator.new()
	var fine := RandomNumberGenerator.new()
	var hulls: Array[PackedVector3Array] = []
	## The material of the wood where it broke.
	var bare := "wood"
	var _bumps := FastNoiseLite.new()
	var _spikes := FastNoiseLite.new()
	## Material -> its corners.
	var _parts := {}

	func _init(id: String, detail: int) -> void:
		level = detail
		rng.seed = hash(id)
		fine.seed = hash(id)
		_bumps.seed = hash(id) & 0xffff
		_bumps.frequency = 1.1
		_bumps.fractal_octaves = 3
		_spikes.seed = _bumps.seed + 1
		_spikes.frequency = 1.0
		_spikes.fractal_octaves = 2

	## A tube along [param path], with the [param bark] of that material, [param sides] round it near by. Where [param before] and [param after]
	## are not 0, that end broke, and its splinters are about so many times its radius long. With [param lobes] its first metre has as deep furrows as roots leave.
	func limb(path: PackedVector3Array, radii: PackedFloat32Array, bark: String, sides: int, before := 0.0, after := 0.0, lobes := 0.0) -> void:
		var round_ := maxi([sides, ceili(sides * 0.6), ceili(sides * 0.4)][level], 3)
		var kept := PackedInt32Array()
		for i in path.size():
			if level < 2 or i % 2 == 0 or i == path.size() - 1:
				kept.append(i)
		var part := _part(bark)
		var first: int = part.v.size()
		var covers: float = COVERS[bark]
		var turns := maxi(roundi(TAU * radii[0] / covers * 2.0), 1) / 2.0
		if turns < 1.0:
			turns = 1.0 if TAU * radii[0] > covers * 0.6 else 0.5
		var one := Vector3.ZERO
		var came := 0.0
		var last := kept.size() - 1
		for row in kept.size():
			var i := kept[row]
			var ahead := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
			one = (one - ahead * one.dot(ahead)).normalized() if one != Vector3.ZERO else ahead.cross(Vector3(0.13, 0.31, 1.0)).normalized()
			var other := ahead.cross(one)
			if row > 0:
				came += path[i].distance_to(path[kept[row - 1]])
			for k in round_ + 1:
				var turn := TAU * (k % round_) / round_
				var out_ := one * cos(turn) + other * sin(turn)
				var at := path[i] + out_ * radii[i]
				var bump := 1.0 + 0.16 * _bumps.get_noise_3dv(at * (0.6 / maxf(radii[i], 0.12)))
				if lobes > 0.0:
					bump += lobes * smoothstep(1.0, 0.0, came) * cos(turn * 6.0 + 1.3 * sin(turn * 2.0))
				at = path[i] + out_ * radii[i] * bump
				if row == 0 and before > 0.0:
					at -= ahead * _splinter(turn, radii[i], before, 0.0)
				elif row == last and after > 0.0:
					at += ahead * _splinter(turn, radii[i], after, 9.0)
				_corner(part, at, Vector2(turns * k / round_, -came / covers), Color.WHITE)
		_rows(part, first, kept.size(), round_)
		if before > 0.0:
			_end(path[0], (path[0] - path[1]).normalized(), part, first, round_, radii[0], before)
		if after > 0.0:
			_end(path[-1], (path[-1] - path[-2]).normalized(), part, first + last * (round_ + 1), round_, radii[-1], after)

	func _splinter(turn: float, radius: float, long: float, which: float) -> float:
		var much := _spikes.get_noise_3d(cos(turn) * 2.6 + which, sin(turn) * 2.6, which)
		return radius * long * minf(0.2 + 1.3 * absf(much) + 0.5 * maxf(much, 0.0), 0.95)

	## The bare wood of an end that broke, from the ring of corners at [param from] in [param part] inwards. It is rotten and dark in the middle.
	func _end(middle: Vector3, ahead: Vector3, part: Dictionary, from: int, round_: int, radius: float, long: float) -> void:
		# A saw leaves it flat and light, with its rings to see.
		var sawn := long <= maxf(SAWN.x, SAWN.y)
		var wood := _part("sawn" if sawn else bare)
		var first: int = wood.v.size()
		var rings: Array[Array] = [[0.98, 0.0, 0.95], [0.72, -0.45, 0.75], [0.4, -1.1, 0.3], [0.0, -1.3, 0.12]]
		if sawn:
			rings = [[0.98, 0.0, 0.8], [0.7, 0.0, 1.0], [0.35, 0.0, 0.92], [0.0, 0.0, 0.7]]
		if level > 0:
			rings.remove_at(2)
		for ring in rings:
			for k in round_ + 1:
				var rim: Vector3 = part.v[from + k]
				var high := (rim - middle).dot(ahead)
				var flat := rim - middle - ahead * high
				var deep: float = high * (1.0 - 0.6 * (1.0 - ring[0])) + ring[1] * radius * minf(long, 1.0) + (_spikes.get_noise_3dv(flat * 9.0 * ring[0] / radius) * 0.5 * radius if ring[0] < 0.9 and not sawn else 0.0)
				var uv := Vector2(2.0 * TAU * radius * k / round_ / COVERS.wood, (deep + radius * (1.0 - ring[0])) / COVERS.wood)
				_corner(wood, middle + flat * ring[0] + ahead * deep, Vector2(uv.y * 1.6, uv.x * 0.25) if sawn else uv, Color.WHITE * float(ring[2]))
		# The corners go round the way the tube does: against the clock, seen from its end, but at its beginning with it.
		var turned: Vector3 = (part.v[from + 1] - middle).cross(part.v[from] - middle)
		_rows(wood, first, rings.size(), round_, turned.dot(ahead) > 0.0)

	## The disc of earth and roots of a tree that fell, round [param middle], across x. It closes round the trunk at [param neck] of its radius.
	func plate(middle: Vector3, radius: float, neck: float) -> void:
		var part := _part("earth")
		var first: int = part.v.size()
		var profile: Array[Vector2] = [Vector2(0, -0.28), Vector2(0.45, -0.34), Vector2(0.8, -0.22), Vector2(1.0, 0.0), Vector2(0.78, 0.26), Vector2(neck, 0.5)]
		if level == 2:
			profile.remove_at(1)
		var round_: int = [22, 13, 8][level]
		for row in profile.size():
			for k in round_ + 1:
				var turn := TAU * (k % round_) / round_
				var way := Vector3(0, cos(turn), sin(turn))
				var ragged := 1.0 + 0.4 * _bumps.get_noise_3dv(way * 2.3) * profile[row].x
				var at := middle + way * profile[row].x * radius * ragged + Vector3(profile[row].y, 0, 0)
				at.x += 0.3 * _bumps.get_noise_3dv(at * 1.6)
				_corner(part, at, Vector2(at.z + 0.7 * at.x, -at.y) / COVERS.earth, Color.WHITE * 0.8)
		_rows(part, first, profile.size(), round_)

	## Solid from one place to another, as thick as the bark is in the middle between its ridges and its cracks.
	func solid(from: Vector3, to: Vector3, thick: float, thin: float) -> void:
		var ahead := (to - from).normalized()
		var one := ahead.cross(Vector3(0.13, 0.31, 1.0)).normalized()
		var other := ahead.cross(one)
		var hull := PackedVector3Array()
		for k in 12:
			var out_ := (one * cos(TAU * k / 12.0) + other * sin(TAU * k / 12.0)) * 1.04
			hull.append_array([from + out_ * thick, to + out_ * thin])
		hulls.append(hull)

	func _part(material: String) -> Dictionary:
		return _parts.get_or_add(material, {"v": PackedVector3Array(), "uv": PackedVector2Array(), "c": PackedColorArray(), "i": PackedInt32Array()})

	func _corner(part: Dictionary, at: Vector3, uv: Vector2, color: Color) -> void:
		part.v.append(at)
		part.uv.append(uv)
		part.c.append(Color(color, 1.0))

	## The faces between [param rows] of corners, each round_ + 1 long.
	func _rows(part: Dictionary, first: int, rows: int, round_: int, other_way := false) -> void:
		for row in rows - 1:
			for k in round_:
				var a := first + row * (round_ + 1) + k
				var b := a + round_ + 1
				part.i.append_array([a, a + 1, b, a + 1, b + 1, b] if other_way else [a, b, a + 1, a + 1, b, b + 1])

	## Material -> the arrays of what is made of it.
	func surfaces() -> Dictionary[String, Array]:
		var made: Dictionary[String, Array] = {}
		for material: String in _parts:
			var part: Dictionary = _parts[material]
			var normals := {}
			for i in range(0, part.i.size(), 3):
				var a: Vector3 = part.v[part.i[i]]
				var face: Vector3 = (part.v[part.i[i + 2]] - a).cross(part.v[part.i[i + 1]] - a)
				for k in 3:
					var at: Vector3i = Vector3i((part.v[part.i[i + k]] * 2000.0).round())
					normals[at] = normals.get(at, Vector3.ZERO) + face
			var own := PackedVector3Array()
			for at: Vector3 in part.v:
				var normal: Vector3 = normals.get(Vector3i((at * 2000.0).round()), Vector3.UP)
				own.append(normal.normalized() if normal.length() > 0.0 else Vector3.UP)
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = part.v
			arrays[Mesh.ARRAY_NORMAL] = own
			arrays[Mesh.ARRAY_TEX_UV] = part.uv
			arrays[Mesh.ARRAY_COLOR] = part.c
			arrays[Mesh.ARRAY_INDEX] = part.i
			made[material] = arrays
		return made


static func _add_surface(mesh: ArrayMesh, arrays: Array, material: String) -> void:
	var tool := SurfaceTool.new()
	tool.create_from_arrays(arrays)
	tool.generate_tangents()
	tool.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, load(MATERIAL % material))


# -- What was scanned ----------------------------------------------------------

## The mesh of a scan, moved to where it stands on the ground, in one of the levels of detail; null when it is not there.
static func _of_scan(id: String, what: String, how: Dictionary, level: int) -> ArrayMesh:
	var arrays := _scan(how.scan, how.get("node", ""))
	if arrays.is_empty():
		printerr("generate_fallen.gd: %s is not in ~/%s. Run tools/generate_fallen_scans.py --all --force first." % [how.scan, SCANS])
		return null
	var places: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if how.has("grown"):
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for i in places.size():
			places[i] *= how.grown
			normals[i] = (normals[i] / how.grown).normalized()
		arrays[Mesh.ARRAY_NORMAL] = normals
	var box := AABB(places[0], Vector3.ZERO)
	for at in places:
		box = box.expand(at)
	var off := -box.get_center()
	off.y = -box.position.y
	match what:
		"_boulder": off.y -= BURIED * box.size.y
		"_scanned_log": off.y -= how.down
		# The ring of earth round it lies in the ground.
		"_stump": off.y -= 0.26 * box.size.y
	for i in places.size():
		places[i] += off
	arrays[Mesh.ARRAY_VERTEX] = places
	if how.scan.begins_with("rock_moss_set"):
		# Its texture is the upper two thirds of the scan's.
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		for i in uvs.size():
			uvs[i].y *= 1.5
		arrays[Mesh.ARRAY_TEX_UV] = uvs
	var few := _simplified(arrays, how.get("triangles", SCAN_TRIANGLES)[level])
	var mesh := ArrayMesh.new()
	_add_surface(mesh, few, how.material)
	return mesh


## The arrays of a model in the cache, or of the node in it whose name ends in [param node]; empty when it is not there.
static func _scan(name_: String, node: String) -> Array:
	var path := OS.get_environment("HOME").path_join(SCANS).path_join(name_)
	var facts: Variant = JSON.parse_string(FileAccess.get_file_as_string(path + ".gltf")) if FileAccess.file_exists(path + ".gltf") else null
	var bytes := FileAccess.get_file_as_bytes(path + ".bin")
	if not facts is Dictionary or bytes.is_empty():
		return []
	for one: Dictionary in facts.nodes:
		if not one.has("mesh") or not one.name.ends_with(node):
			continue
		var part: Dictionary = facts.meshes[one.mesh].primitives[0]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		var grown: Array = one.get("scale", [1, 1, 1])
		arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array()
		for at in _numbers(facts, bytes, part.attributes.POSITION).to_vector3_array():
			arrays[Mesh.ARRAY_VERTEX].append(at * Vector3(grown[0], grown[1], grown[2]))
		arrays[Mesh.ARRAY_NORMAL] = _numbers(facts, bytes, part.attributes.NORMAL).to_vector3_array()
		arrays[Mesh.ARRAY_TEX_UV] = _numbers(facts, bytes, part.attributes.TEXCOORD_0).to_vector2_array()
		var numbers: Dictionary = facts.accessors[part.indices]
		var raw := _numbers(facts, bytes, part.indices)
		var indices := PackedInt32Array()
		var wide := 2 if int(numbers.componentType) == 5123 else 4
		for i in range(0, int(numbers.count), 3):
			# Godot has its faces the other way round.
			for k: int in [0, 2, 1]:
				indices.append(raw.decode_u16((i + k) * wide) if wide == 2 else raw.decode_u32((i + k) * wide))
		arrays[Mesh.ARRAY_INDEX] = indices
		return arrays
	return []


static func _numbers(facts: Dictionary, bytes: PackedByteArray, which: int) -> PackedByteArray:
	var accessor: Dictionary = facts.accessors[which]
	var view: Dictionary = facts.bufferViews[accessor.bufferView]
	var each: int = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[accessor.type] * (2 if int(accessor.componentType) == 5123 else 4)
	var from := int(view.get("byteOffset", 0)) + int(accessor.get("byteOffset", 0))
	return bytes.slice(from, from + int(accessor.count) * each)


## [param arrays] with at most about [param most] triangles.
static func _simplified(arrays: Array, most: int) -> Array:
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	importer.generate_lods(60.0, 60.0, [])
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for lod in importer.get_surface_lod_count(0):
		var fewer := importer.get_surface_lod_indices(0, lod)
		if fewer.size() < indices.size() and indices.size() / 3 > most * 1.3:
			indices = fewer
	arrays = importer.get_surface_arrays(0)
	# Only the corners that are left.
	var kept := {}
	var numbers := PackedInt32Array()
	for i in indices:
		numbers.append(kept.get_or_add(i, kept.size()))
	var made := []
	made.resize(Mesh.ARRAY_MAX)
	made[Mesh.ARRAY_VERTEX] = PackedVector3Array()
	made[Mesh.ARRAY_NORMAL] = PackedVector3Array()
	made[Mesh.ARRAY_TEX_UV] = PackedVector2Array()
	made[Mesh.ARRAY_COLOR] = PackedColorArray()
	for i: int in kept:
		for which: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV]:
			made[which].append(arrays[which][i])
		made[Mesh.ARRAY_COLOR].append(Color.WHITE)
	made[Mesh.ARRAY_INDEX] = numbers
	return made
