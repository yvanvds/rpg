extends SceneTree
## Finds where the bark of a tree or of a fallen trunk is (#419), for tools/worldgen/build_wonders.py, which runs this:
##
##     godot --headless -s tools/worldgen/place_on_wood.gd -- <world folder> <raw folder>
##
## tries.raw has of each try numbers in the way of wonders.OF_WOOD: whether it is something fallen, its number, where to look to, from which side and from how far. found.raw gets
## for each the place on the bark and the way that this faces, six numbers, all 0 where there is none. It prints FINISHED at the end, when all went well.
##
##     godot --headless -s tools/worldgen/place_on_wood.gd -- roots <raw folder> KIND...
##
## measures instead how far the foot of each of those kinds of trees reaches, with its roots, in [constant WAYS] ways that go evenly round: roots.raw. And
##
##     godot --headless -s tools/worldgen/place_on_wood.gd -- course <raw folder> KIND LENGTH...
##
## how each of those trunks that lie there runs, which is never quite straight: at [constant ALONG] places along it from where to where it reaches aside, and its top there: course.raw.

const OF_TRY := 10
const WAYS := 180
## Metres from the middle from where one looks for roots, and how high above the ground.
const ROOTS_FROM := 14.0
const ALONG := 36
const ROOTS_AT: Array[float] = [0.0, 0.15, 0.4, 0.8, 1.3, 2.0]
## The bark there faces aside, no steeper than this, up or down.
const ASIDE := 0.75
## Farther than this from the middle, against from how far one looks, it is a low branch, and not the trunk. check_wonders.py allows as much.
const AT_TRUNK := 1.6 / 2.6


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var problem := "usage: -- <world folder> <raw folder>, or -- roots <raw folder> KIND..., or -- course <raw folder> KIND LENGTH..."
	if args.size() > 2 and args[0] == "roots":
		problem = _measure_roots(args[1], args.slice(2))
	elif args.size() > 3 and args[0] == "course":
		problem = _measure_course(args[1], args.slice(2))
	elif args.size() == 2:
		problem = _run(args[0], args[1])
	if not problem.is_empty():
		printerr("place_on_wood.gd: " + problem)
	quit(0 if problem.is_empty() else 1)


func _run(world: String, raw: String) -> String:
	var field := TreeField.open(world)
	if field == null:
		return "there are no trees"
	var tries := FileAccess.get_file_as_bytes(raw.path_join("tries.raw")).to_float32_array()
	var found := PackedFloat32Array()
	var woods := {}
	var many := 0
	for i in range(0, tries.size(), OF_TRY):
		var is_fallen := tries[i] > 0.5
		var number := int(tries[i + 1])
		var kind := field.fallen.kind_of(number) if is_fallen else field.kind_of(number)
		if kind not in woods:
			woods[kind] = _wood(FallenField.PIECES % kind if is_fallen else TreeField.TREES % kind, is_fallen)
		var lies := field.fallen.transform_of(number) if is_fallen else field.transform_of(number)
		var to := Vector3(tries[i + 2], tries[i + 3], tries[i + 4])
		var out := Vector3(tries[i + 5], tries[i + 6], tries[i + 7])
		var back := lies.affine_inverse()
		var from := back * (to + out * tries[i + 8])
		var hit: Dictionary = (woods[kind] as TriangleMesh).intersect_segment(from, back * to)
		var facing := Vector3.ZERO if hit.is_empty() else (lies.basis.inverse().transposed() * (hit.normal as Vector3)).normalized()
		var at := Vector3.ZERO if hit.is_empty() else lies * (hit.position as Vector3)
		var is_wrong_side := facing.y < ASIDE if out.y > 0.0 else absf(facing.y) > ASIDE
		if hit.is_empty() or is_wrong_side or facing.dot(out) < 0.3 or at.distance_to(to) > AT_TRUNK * tries[i + 8]:
			found.append_array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
			continue
		found.append_array([at.x, at.y, at.z, facing.x, facing.y, facing.z])
		many += 1
	field.free()
	return _written(raw.path_join("found.raw"), found, "%d of %d" % [many, tries.size() / OF_TRY])


func _measure_roots(raw: String, kinds: PackedStringArray) -> String:
	var found := PackedFloat32Array()
	for kind in kinds:
		var wood := _wood(TreeField.TREES % kind, false)
		for i in WAYS:
			var way := Vector3(cos(TAU * i / WAYS), 0.0, sin(TAU * i / WAYS))
			var reach := 0.0
			for high in ROOTS_AT:
				var hit := wood.intersect_segment(way * ROOTS_FROM + Vector3.UP * high, Vector3.UP * high)
				if not hit.is_empty():
					reach = maxf(reach, Vector2(hit.position.x, hit.position.z).length())
			found.append(reach)
	return _written(raw.path_join("roots.raw"), found, "%d kinds" % kinds.size())


func _measure_course(raw: String, kinds: PackedStringArray) -> String:
	var found := PackedFloat32Array()
	for kind in range(0, kinds.size(), 2):
		var wood := _wood(FallenField.PIECES % kinds[kind], true)
		for i in ALONG:
			var x := kinds[kind + 1].to_float() * i / (ALONG - 1)
			var from := INF
			var to := -INF
			for high in 12:
				for side: float in [-1.0, 1.0]:
					var y := 0.1 + 0.25 * high
					var hit := wood.intersect_segment(Vector3(x, y, side * ROOTS_FROM), Vector3(x, y, -side * ROOTS_FROM))
					if not hit.is_empty():
						from = minf(from, hit.position.z)
						to = maxf(to, hit.position.z)
			var top := wood.intersect_segment(Vector3(x, ROOTS_FROM, 0.5 * (from + to)), Vector3(x, -1.0, 0.5 * (from + to))) if from < to else {}
			found.append_array([x, from, to, top.position.y] if not top.is_empty() else [x, 0.0, 0.0, 0.0])
	return _written(raw.path_join("course.raw"), found, "%d kinds" % (kinds.size() / 2))


static func _written(path: String, found: PackedFloat32Array, what: String) -> String:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null or not file.store_buffer(found.to_byte_array()):
		return "it could not write " + path
	file.close()
	print("FINISHED " + what)
	return ""


## Its bark, without its leaves.
static func _wood(path: String, all: bool) -> TriangleMesh:
	var scene: Node = (load(path) as PackedScene).instantiate()
	var mesh := TreeField.meshes_of(scene)[0] as ArrayMesh
	scene.free()
	var faces := PackedVector3Array()
	for surface in mesh.get_surface_count():
		if all or mesh.surface_get_name(surface) == "bark":
			var arrays := mesh.surface_get_arrays(surface)
			for index in arrays[Mesh.ARRAY_INDEX] as PackedInt32Array:
				faces.append(arrays[Mesh.ARRAY_VERTEX][index])
	var wood := TriangleMesh.new()
	wood.create_from_faces(faces)
	return wood
