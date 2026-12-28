extends SceneTree
## Finds where the bark of a tree or of a fallen trunk is (#419), for tools/worldgen/build_wonders.py, which runs this:
##
##     godot --headless -s tools/worldgen/place_on_wood.gd -- <world folder> <raw folder>
##
## tries.raw has of each try numbers in the way of wonders.OF_WOOD: whether it is something fallen, its number, where to look to, and from which side. found.raw gets for each
## the place on the bark and the way that this faces, six numbers, all 0 where there is none. It prints FINISHED at the end, when all went well.

const OF_TRY := 8
## Metres from the middle of the trunk from where one looks: outside of any, but nearer than the next.
const FROM := 2.6
## The bark there faces aside, no steeper than this, up or down.
const ASIDE := 0.75
## Farther than this from the middle it is a low branch, and not the trunk. check_wonders.py allows as much.
const AT_TRUNK := 1.6


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var problem := _run(args[0], args[1]) if args.size() == 2 else "usage: -- <world folder> <raw folder>"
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
		var out := Vector3(tries[i + 5], 0.0, tries[i + 6])
		var back := lies.affine_inverse()
		var from := back * (to + out * FROM)
		var hit: Dictionary = (woods[kind] as TriangleMesh).intersect_segment(from, back * to)
		var facing := Vector3.ZERO if hit.is_empty() else (lies.basis.inverse().transposed() * (hit.normal as Vector3)).normalized()
		var at := Vector3.ZERO if hit.is_empty() else lies * (hit.position as Vector3)
		if hit.is_empty() or absf(facing.y) > ASIDE or facing.dot(out) < 0.3 or at.distance_to(to) > AT_TRUNK:
			found.append_array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
			continue
		found.append_array([at.x, at.y, at.z, facing.x, facing.y, facing.z])
		many += 1
	field.free()
	var file := FileAccess.open(raw.path_join("found.raw"), FileAccess.WRITE)
	if file == null or not file.store_buffer(found.to_byte_array()):
		return "it could not write found.raw"
	file.close()
	print("FINISHED %d of %d" % [many, tries.size() / OF_TRY])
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
