extends RefCounted
## What a house that tools/generate_houses.gd built is cut into to stand in the world (#493; docs/design/houses.md, "In the world"), so that the game only has of it what one can see from where one is:
##
## - its outside, with levels of detail, and with its doors shut;
## - its inside: the rooms, the doors, the fires, and all that is solid;
## - what one sees of it from afar, which is the same outside with a sixth of its triangles.
##
## It goes by the scene alone, so any house can be cut. [method measure] says what the world has to know of it, and [method foot] makes the stones under its walls and the steps before its doors, where the
## ground lies lower than it was built for.

const HouseBend := preload("res://tools/houses/house_bend.gd")
const HouseSkin := preload("res://tools/houses/house_skin.gd")
const HouseStones := preload("res://tools/houses/house_stones.gd")
const HousePlan := preload("res://tools/houses/house_plan.gd")
const MATERIAL := "res://assets/houses/%s.tres"
const UP := Vector3.UP
## Metres on a side of the squares in which its outline is found, and up to how high above its ground what is solid counts for that.
const CELL := 0.25
const LOW := 0.75
## The shape of what was heaped against a house (#579): solid, and no part of where it stands.
const BANK := "Bank"
## From afar a surface has its coarsest level of detail that is at most so many metres off, by the measure of [method ImporterMesh.generate_lods], which also counts what happens to its colours.
const FAR_OFF := 0.46
## What faces nearly the same way at one place is one vertex: from afar, and on the thatch, which has no use for the rest.
const SAME_WAY := 0.95
const SAME_WAY_THATCH := 0.5
## What the light of the fires in a room is times this, 0 to 1, is how much its windows glow in the evening.
const GLOWS := 9.0
## How far over its windows and doors a room is dark while it isn't there.
const OVER_WINDOWS := 0.15
## And how far within its walls.
const BEHIND_DOORS := 0.3
## And how far under what is over it: under a roof the walls of a room are low, and the higher the farther in.
const UNDER_CEILING := 0.06
## Metres on a side of the squares in which that is looked up, and between two places where it is.
const CEILING_CELL := 0.5
const CEILING_STEP := 0.3
## What looks down by so much is over a room, and higher over its floor than this.
const LOOKS_DOWN := -0.2
const HEAD := 0.4
## How far beside the leaf of a door it is dark behind it, and how deep.
const BEHIND_LEAF := Vector2(0.03, 0.2)
## The sides of its opening that one sees before the leaf: how far from the leaf's edge they can be, and how far out.
const REVEAL := Vector2(0.08, 0.5)
## Who has this in a room sells from it through an opening without a pane.
const COUNTER := "counter"
## How open to the sky a door is that is shut, as seen from outside.
const DOOR_OPEN := 0.8
## A triangle of a door faces outwards, or inwards, when it does so by this much; what faces aside goes with the side that it is on.
const ASIDE := 0.3
## A door of which the floor is higher is not reached from the ground.
const UPSTAIRS := 1.2
## The leaves that a door can have, and what of a house is in its rooms. Whatever else it has is outside, and always there.
const LEAVES: Array[String] = ["Leaf", "Other"]
const INDOORS: Array[String] = ["Inside", "BarsInside", "Doors", "Fires", "Ladders", "Body"]
const OUTDOORS: Array[String] = ["Outside", "BarsOutside", "Panes", "Smoke"]
## What is solid is in blocks of so many metres, for all of it at once would take a frame too long.
const BLOCK := 4.0
## But what is so near to a door is in one block: over a sill of which the two sides are in different ones the feet stick.
const ROUND_DOOR := 1.2
## The lowest of the house's own footing: where the lines of its walls are; and how low its own stones go.
const DEEPEST := -0.9
const OWN_STONES := -0.33
## Metres that the stones go on into the ground.
const INTO_GROUND := 0.16
## A step to a door: how high, how deep and how wide it is. The lowest of the house's own is this high.
const STEP := Vector3(0.19, 0.36, 2.0)
const OWN_STEP := 0.17
## The ramp before a door of two leaves: how much wider than those it is, how long, and how high at the door and at its foot. Its sides get stones where the ground is lower than this.
const RAMP := Vector2(0.56, 1.6)
const RAMP_HIGH := Vector2(0.32, -0.05)
const RAMP_SIDE := -0.05
## What the ground may be lower than the foot of a step before there is another.
const STEP_OVER := 0.24


# -- What the world has to know --------------------------------------------------

## Of a house: "outline", where it stands on the ground, polygons of [x, z]; "rooms" and "stairs", as [House] has them; "exits", of each door to outside where one steps off ("at") and the "way" from there; "lines",
## the foot of its walls, each a list of [x, z] with their "way" out; "hearths", when they burn; "cellars", where the ground has to be left out, each as [least x, least z, most x, most z]; and "is_open", whether one looks into a room without a pane.
static func measure(house: House) -> Dictionary:
	var mask := _stands_on(house)
	var outline := []
	var bits: BitMap = mask[0]
	var corner: Vector2 = mask[1]
	for polygon in bits.opaque_to_polygons(Rect2i(Vector2i.ZERO, bits.get_size()), 1.2):
		outline.append(_numbers(Array(polygon).map(func(at: Vector2) -> Vector2: return corner + at * CELL)))
	var exits := []
	for door in house.doors():
		if door.leads[0] != "" and door.leads[1] != "":
			continue
		var from := door.position + (door.get_node(^"Use") as Node3D).position
		var way := Vector2(door.way.x, door.way.z).normalized() * (-1.0 if door.leads[0] == "" else 1.0)
		var at := Vector2(from.x, from.z)
		if from.y > UPSTAIRS:
			# One steps off where the stair to it begins; the house has that itself.
			for stair in house.outside_stairs:
				# The door that it goes up to: a room can have another one upstairs, onto a gallery.
				if stair.to in door.leads and not house.doors().any(func(other: HouseDoor) -> bool: return stair.to in other.leads and "" in other.leads and other.position.distance_to(stair.top) < door.position.distance_to(stair.top)):
					var down := Vector2(stair.foot.x - stair.top.x, stair.foot.z - stair.top.z).normalized()
					# Its foot is a step before it: the lowest of it is where it is solid.
					var lowest := Vector2(stair.foot.x, stair.foot.z)
					for i in 15:
						var there := Vector2i(((lowest - down * 0.1 - corner) / CELL).floor())
						if Rect2i(Vector2i.ZERO, bits.get_size()).has_point(there) and bits.get_bitv(there):
							break
						lowest -= down * 0.1
					exits.append({"into": stair.to, "door": _three(from), "at": _two(lowest), "way": _two(down), "is_front": door.called == "Front door", "up": _three(stair.top)})
			continue
		var last := 0.0
		for i in 60:
			var there := Vector2i(((at + way * i * 0.1 - corner) / CELL).floor())
			if Rect2i(Vector2i.ZERO, bits.get_size()).has_point(there) and bits.get_bitv(there):
				last = i * 0.1
		exits.append({"into": door.leads[1] if door.leads[0] == "" else door.leads[0], "door": _three(from), "at": _two(at + way * last), "way": _two(way), "is_front": door.called == "Front door"})
		if door.has_node(^"Other"):
			exits[-1].ramp = snappedf(door.size.x + RAMP.x, 0.001)
	return {"outline": outline, "exits": exits, "lines": _lines(house),
			"rooms": house.rooms.map(func(room: Dictionary) -> Dictionary: return {"id": room.id, "name": room.name, "floor": snappedf(room.stands.y, 0.001), "high": snappedf(room.box.size.y, 0.001),
					"outline": _numbers(Array(room.outline)), "stands": _three(room.stands)}),
			"stairs": house.stairs.map(func(stair: Dictionary) -> Dictionary:
				var fact := {"from": stair.from, "to": stair.to, "foot": _three(stair.foot), "top": _three(stair.top)}
				if stair.get("climbs", false):
					fact.climbs = true
				return fact),
			"cellars": house.cellars().map(func(room: AABB) -> Array:
				var box := room.grow(House.INTO_CELLAR_WALLS)
				return _two(Vector2(box.position.x, box.position.z)) + _two(Vector2(box.end.x, box.end.z))),
			"is_open": house.rooms.any(_is_open), "hearths": house.hearths, "size": _two(Vector2(bits.get_size()) * CELL)}


## Whether one looks into that [param room] without a pane.
static func _is_open(room: Dictionary) -> bool:
	return room.get("furniture", []).any(func(thing: Dictionary) -> bool: return thing.for == COUNTER)


static func _two(at: Vector2) -> Array:
	return [snappedf(at.x, 0.001), snappedf(at.y, 0.001)]


static func _three(at: Vector3) -> Array:
	return [snappedf(at.x, 0.001), snappedf(at.y, 0.001), snappedf(at.z, 0.001)]


static func _numbers(line: Array) -> Array:
	return line.map(_two)


## [the squares over which something solid of the house is near its ground, where their first corner is].
static func _stands_on(house: House) -> Array:
	var faces := _solid(house, false)
	var low := Vector2.INF
	var high := -Vector2.INF
	for at in faces:
		if at.y < LOW:
			low = low.min(Vector2(at.x, at.z))
			high = high.max(Vector2(at.x, at.z))
	low = (low / CELL).floor() * CELL - Vector2.ONE * CELL
	var size := Vector2i(((high - low) / CELL).ceil()) + Vector2i.ONE * 2
	var bits := BitMap.new()
	bits.create(size)
	for i in range(0, faces.size(), 3):
		if minf(faces[i].y, minf(faces[i + 1].y, faces[i + 2].y)) >= LOW:
			continue
		var flat := PackedVector2Array()
		for k in 3:
			flat.append((Vector2(faces[i + k].x, faces[i + k].z) - low) / CELL)
		var from := Vector2i(flat[0].min(flat[1]).min(flat[2]).floor())
		var to := Vector2i(flat[0].max(flat[1]).max(flat[2]).floor())
		for z in range(from.y, to.y + 1):
			for x in range(from.x, to.x + 1):
				if bits.get_bit(x, z):
					continue
				var middle := Vector2(x, z) + Vector2.ONE * 0.5
				# An upright one is only a line there.
				if Geometry2D.point_is_inside_triangle(middle, flat[0], flat[1], flat[2]) or range(3).any(func(k: int) -> bool:
						return Geometry2D.get_closest_point_to_segment(middle, flat[k], flat[(k + 1) % 3]).distance_to(middle) < 0.5):
					bits.set_bit(x, z, true)
	return [bits, low]


static func _solid(house: House, with_bank := true) -> PackedVector3Array:
	var faces := PackedVector3Array()
	for shape: CollisionShape3D in house.get_node(^"Body").get_children():
		if shape.name == BANK and not with_bank:
			continue
		faces.append_array((shape.shape as ConcavePolygonShape3D).get_faces())
	return faces


## The foot of its walls: the lower edges of the mortar of its footing, one after another.
static func _lines(house: House) -> Array:
	var pieces: Array[Array] = []
	var mesh := (house.get_node(^"Outside") as MeshInstance3D).mesh
	for surface in mesh.get_surface_count():
		if mesh.surface_get_material(surface).resource_path.get_file() != "outside_mortar.tres":
			continue
		var arrays := mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in range(0, indices.size(), 3):
			var low: Array[int] = []
			for k in 3:
				if vertices[indices[i + k]].y < DEEPEST:
					low.append(indices[i + k])
			if low.size() != 2 or absf(normals[low[0]].y) > 0.5:
				continue
			var way := Vector2(normals[low[0]].x, normals[low[0]].z).normalized()
			var a := Vector2(vertices[low[0]].x, vertices[low[0]].z)
			var b := Vector2(vertices[low[1]].x, vertices[low[1]].z)
			# So that its way out is always at the same hand.
			if (b - a).orthogonal().dot(way) < 0.0:
				var other := a
				a = b
				b = other
			if a.distance_to(b) > 0.02:
				pieces.append([a, b, way])
	var lines := []
	while not pieces.is_empty():
		var first: Array = pieces.pop_back()
		var line: Array[Vector2] = [first[0], first[1]]
		var way: Vector2 = first[2]
		var grew := true
		while grew:
			grew = false
			for i in pieces.size():
				if pieces[i][2].dot(way) < 0.96:
					continue
				if pieces[i][0].distance_to(line[-1]) < 0.02:
					line.append(pieces[i][1])
				elif pieces[i][1].distance_to(line[0]) < 0.02:
					line.push_front(pieces[i][0])
				else:
					continue
				pieces.remove_at(i)
				grew = true
				break
		var long := line[0].distance_to(line[-1])
		if long > 0.3:
			lines.append({"line": _numbers(line), "way": _two(way)})
	return lines


# -- What the game loads ----------------------------------------------------------

## Its outside, for near by; its panes and its smoke are those of [method afar].
static func outside(house: House) -> Node3D:
	var root := Node3D.new()
	root.name = "Outside"
	for name: String in ["Outside", "BarsOutside"]:
		var from := house.get_node_or_null(name) as MeshInstance3D
		if from != null:
			_add(root, name if name != "Outside" else "Walls", _with_levels(from.mesh), from)
	var leaves := _leaves(house)
	var all: Node3D = null
	for paint in leaves:
		var some := _add(root, "Leaves", _with_levels(leaves[paint]), house.get_node(^"Outside"))
		some.set_instance_shader_parameter(&"paint", paint)
		# Those of another colour hang under the first, which shows and hides them all.
		if all == null:
			all = some
		else:
			_hang(some, all)
	House.leave_outside(root)
	return root


## What one sees of it from afar, with its panes and its smoke, which are always there.
static func afar(house: House) -> Node3D:
	var root := Node3D.new()
	root.name = "Afar"
	var meshes: Array[Mesh] = [(house.get_node(^"Outside") as MeshInstance3D).mesh]
	if house.has_node(^"BarsOutside"):
		meshes.append((house.get_node(^"BarsOutside") as MeshInstance3D).mesh)
	var leaves := _leaves(house)
	var paint: Variant = (house.get_node(^"Outside") as MeshInstance3D).get_instance_shader_parameter(&"paint")
	if leaves.has(paint):
		meshes.append(leaves[paint])
	var walls := _add(root, "Walls", _from_afar(meshes), house.get_node(^"Outside"))
	for other: Variant in leaves:
		if other != paint:
			var some := _add(root, "Leaves", _from_afar([leaves[other]]), house.get_node(^"Outside"))
			some.set_instance_shader_parameter(&"paint", other)
			_hang(some, walls)
	_add_panes(root, house)
	_add_dark(root, house)
	for node in house.get_children():
		if (node.name in INDOORS or node.name in OUTDOORS) and node.name != &"Smoke" or node.name == &"Smoke" and node.get_child_count() == 0:
			continue
		var own := node.duplicate()
		root.add_child(own)
		_give(own, root)
	House.leave_outside(root)
	return root


## [param node] and what hangs under it belongs to [param root], but for what belongs to a scene of its own.
static func _give(node: Node, root: Node) -> void:
	node.owner = root
	if node.scene_file_path.is_empty():
		for under in node.get_children():
			_give(under, root)


## Hangs [param node] under [param other], in the same scene.
static func _hang(node: Node, other: Node) -> void:
	var root := node.owner
	node.owner = null
	node.reparent(other, false)
	node.owner = root


## What one sees of [param meshes] from afar, each material once.
static func _from_afar(meshes: Array[Mesh]) -> ArrayMesh:
	var all := ImporterMesh.new()
	var by_material: Dictionary[Material, Array] = {}
	for mesh in meshes:
		for surface in mesh.get_surface_count():
			var is_thatch := _is_thatch(mesh, surface)
			var arrays := _welded(mesh.surface_get_arrays(surface), SAME_WAY_THATCH if is_thatch else SAME_WAY, is_thatch)
			by_material.get_or_add(mesh.surface_get_material(surface), []).append(_coarse(arrays))
	for material in by_material:
		all.add_surface(Mesh.PRIMITIVE_TRIANGLES, _together(by_material[material]), [], {}, material)
	all.generate_lods(60.0, 25.0, [])
	return all.get_mesh()


## Its rooms, with all that is solid of the house: what is left of [param house] itself. It keeps no outside.
static func inside(house: House) -> House:
	for node in house.get_children():
		if not node.name in INDOORS:
			house.remove_child(node)
			node.free()
	for name: String in ["Inside", "BarsInside"]:
		var part := house.get_node_or_null(name) as MeshInstance3D
		if part != null:
			part.mesh = part.mesh.duplicate()
	for door in house.doors():
		for called in LEAVES:
			var leaf := door.get_node_or_null(called)
			if leaf == null:
				continue
			var mesh := leaf.get_node(^"Mesh") as MeshInstance3D
			if not "" in door.leads:
				mesh.mesh = mesh.mesh.duplicate()
				continue
			var sides := _sides(door, leaf)
			mesh.mesh = sides[0]
			# What one sees of it from outside is lit and painted as the rest of the outside is, and as it is from afar.
			var outer := _add(house, "Outer", sides[1], mesh)
			outer.layers = House.OUTER_LAYER
			_hang(outer, leaf)
	var faces := _solid(house)
	var body := house.get_node(^"Body")
	for shape in body.get_children():
		body.remove_child(shape)
		shape.free()
	house.remove_child(body)
	body.free()
	var bodies := Node3D.new()
	bodies.name = "Body"
	house.add_child(bodies)
	bodies.owner = house
	var blocks: Dictionary[Vector3i, PackedVector3Array] = {}
	var sills := house.doors().map(func(door: HouseDoor) -> Vector3: return door.position + (door.get_node(^"Use") as Node3D).position)
	for i in range(0, faces.size(), 3):
		var at := (faces[i] + faces[i + 1] + faces[i + 2]) / 3.0
		for sill: Vector3 in sills:
			if at.distance_to(sill) < ROUND_DOOR:
				at = sill
				break
		var block := Vector3i((at / BLOCK).floor())
		var some := blocks.get(block, PackedVector3Array()) as PackedVector3Array
		some.append_array(faces.slice(i, i + 3))
		blocks[block] = some
	for block in blocks:
		var solid := ConcavePolygonShape3D.new()
		solid.set_faces(blocks[block])
		_add_solid(house, bodies, solid)
	house.scene_file_path = ""
	return house


static func _add_solid(root: Node, parent: Node, solid: Shape3D, at := Transform3D.IDENTITY) -> void:
	var body := StaticBody3D.new()
	body.transform = at
	parent.add_child(body, true)
	body.owner = root
	var shape := CollisionShape3D.new()
	shape.shape = solid
	body.add_child(shape, true)
	shape.owner = root


## A MeshInstance3D in [param root] with that mesh, painted and lit as [param like] is.
static func _add(root: Node, called: String, mesh: Mesh, like: MeshInstance3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = called
	node.mesh = mesh
	node.layers = like.layers
	node.cast_shadow = like.cast_shadow
	node.set_instance_shader_parameter(&"paint", like.get_instance_shader_parameter(&"paint"))
	root.add_child(node)
	node.owner = root
	return node


static func _is_thatch(mesh: Mesh, surface: int) -> bool:
	return "thatch" in mesh.surface_get_material(surface).resource_path.get_file()


static func _with_levels(mesh: Mesh) -> ArrayMesh:
	var made := ImporterMesh.new()
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		if _is_thatch(mesh, surface):
			arrays = _welded(arrays, SAME_WAY_THATCH, true)
		made.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, mesh.surface_get_material(surface))
	made.generate_lods(60.0, 25.0, [])
	return made.get_mesh()


## The surface in [param arrays] with one vertex for those at the same place that look the same way, within the cosine [param same]. Without its [param bare] texture coordinates.
static func _welded(arrays: Array, same: float, bare := false) -> Array:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var known: Dictionary[Vector3, PackedInt32Array] = {}
	var number := PackedInt32Array()
	number.resize(vertices.size())
	var first := PackedInt32Array()
	var ways := PackedVector3Array()
	for i in vertices.size():
		var place := vertices[i].snappedf(0.004)
		var here := known.get(place, PackedInt32Array()) as PackedInt32Array
		var found := -1
		for one in here:
			if normals[first[one]].dot(normals[i]) > same:
				found = one
				break
		if found < 0:
			found = first.size()
			first.append(i)
			ways.append(Vector3.ZERO)
			here.append(found)
			known[place] = here
		ways[found] += normals[i]
		number[i] = found
	var made := _picked(arrays, first)
	for i in ways.size():
		ways[i] = ways[i].normalized()
	made[Mesh.ARRAY_NORMAL] = ways
	if bare:
		made[Mesh.ARRAY_TANGENT] = null
		made[Mesh.ARRAY_TEX_UV] = null
	var left := PackedInt32Array()
	for i in range(0, indices.size(), 3):
		var three := [number[indices[i]], number[indices[i + 1]], number[indices[i + 2]]]
		if three[0] != three[1] and three[1] != three[2] and three[2] != three[0]:
			left.append_array(three)
	made[Mesh.ARRAY_INDEX] = left
	return made


## Only those vertices of [param arrays], in that order.
static func _picked(arrays: Array, which: PackedInt32Array) -> Array:
	var made := []
	made.resize(Mesh.ARRAY_MAX)
	for what: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_COLOR]:
		if arrays[what] == null:
			continue
		var each := 4 if what == Mesh.ARRAY_TANGENT else 1
		var some: Variant = arrays[what].duplicate()
		some.resize(which.size() * each)
		for i in which.size():
			for k in each:
				some[i * each + k] = arrays[what][which[i] * each + k]
		made[what] = some
	return made


## The same surface at its coarsest level of detail within [constant FAR_OFF], without the vertices that this has no use for.
static func _coarse(arrays: Array) -> Array:
	var levels := ImporterMesh.new()
	levels.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	levels.generate_lods(60.0, 25.0, [])
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for level in levels.get_surface_lod_count(0):
		if levels.get_surface_lod_size(0, level) <= FAR_OFF:
			indices = levels.get_surface_lod_indices(0, level)
	arrays[Mesh.ARRAY_INDEX] = indices
	return _used(arrays)


## The same surface without the vertices that none of its triangles has.
static func _used(arrays: Array) -> Array:
	var known: Dictionary[int, int] = {}
	var used := PackedInt32Array()
	var now := PackedInt32Array()
	for index: int in arrays[Mesh.ARRAY_INDEX]:
		if not known.has(index):
			known[index] = used.size()
			used.append(index)
		now.append(known[index])
	var made := _picked(arrays, used)
	made[Mesh.ARRAY_INDEX] = now
	return made


static func _together(surfaces: Array) -> Array:
	var made: Array = surfaces[0]
	for other: Array in surfaces.slice(1):
		var before: int = made[Mesh.ARRAY_VERTEX].size()
		for what in Mesh.ARRAY_INDEX:
			if made[what] != null and other[what] != null:
				made[what].append_array(other[what])
		for index: int in other[Mesh.ARRAY_INDEX]:
			made[Mesh.ARRAY_INDEX].append(before + index)
	return made


## Which way one goes out by [param door].
static func _out_of(door: HouseDoor) -> Vector3:
	return door.way.normalized() * (-1.0 if door.leads[0] == "" else 1.0)


## The middle of the foot of [param door] to outside, where its leaf is shut.
static func _behind(door: HouseDoor) -> Vector3:
	var leaf := door.get_node(^"Leaf") as Node3D
	var from := door.position + (door.get_node(^"Use") as Node3D).position
	return from + _out_of(door) * (door.transform * leaf.transform * (leaf.get_node(^"Shape") as Node3D).position - from).dot(_out_of(door))


## The sides of the opening of [param door], as far as one sees them from outside before its leaf: material -> surfaces, made of what the outside is made of. They are of the rooms, which are not there from afar.
static func _reveal(house: House, door: HouseDoor) -> Dictionary:
	var found := {}
	if not house.has_node(^"Inside"):
		return found
	var mesh := (house.get_node(^"Inside") as MeshInstance3D).mesh
	var out := _out_of(door)
	var along := out.cross(UP)
	var from := _behind(door)
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var corners: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var kept := PackedInt32Array()
		for i in range(0, indices.size(), 3):
			var at := (corners[indices[i]] + corners[indices[i + 1]] + corners[indices[i + 2]]) / 3.0 - from
			var away := at.dot(out)
			if away < 0.0 or away > REVEAL.y or at.y < -REVEAL.x or at.y > door.size.y + REVEAL.x or absf(at.dot(along)) > door.size.x / 2.0 + REVEAL.x or normals[indices[i]].dot(out) < -0.5:
				continue
			kept.append_array(indices.slice(i, i + 3))
		if kept.is_empty():
			continue
		arrays[Mesh.ARRAY_INDEX] = kept
		for i in corners.size():
			arrays[Mesh.ARRAY_COLOR][i].r = DOOR_OPEN
			arrays[Mesh.ARRAY_COLOR][i].g = 0.0
		var path := MATERIAL % mesh.surface_get_material(surface).resource_path.get_file().get_basename().replace("inside_", "outside_")
		found[load(path) if ResourceLoader.exists(path) else mesh.surface_get_material(surface)] = _used(arrays)
	return found


## The leaves of its doors to outside, shut, as they are seen from there, with the sides of their openings: the colour that they are painted in -> those of that colour.
static func _leaves(house: House) -> Dictionary[Variant, ArrayMesh]:
	var by_paint: Dictionary[Variant, Dictionary] = {}
	for door in house.doors():
		if "" in door.leads:
			var own: Dictionary = by_paint.get_or_add((door.get_node(^"Leaf/Mesh") as MeshInstance3D).get_instance_shader_parameter(&"paint"), {})
			var sides := _reveal(house, door)
			for material: Material in sides:
				own.get_or_add(material, []).append(sides[material])
		for called in LEAVES if "" in door.leads else []:
			var leaf := door.get_node_or_null(called) as Node3D
			if leaf == null:
				continue
			var by_material: Dictionary = by_paint.get_or_add((leaf.get_node(^"Mesh") as MeshInstance3D).get_instance_shader_parameter(&"paint"), {})
			var stands := door.transform * leaf.transform
			var mesh := _sides(door, leaf)[1]
			for surface in mesh.get_surface_count():
				var arrays := mesh.surface_get_arrays(surface)
				arrays[Mesh.ARRAY_VERTEX] = stands * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
				for i in arrays[Mesh.ARRAY_NORMAL].size():
					arrays[Mesh.ARRAY_NORMAL][i] = stands.basis * arrays[Mesh.ARRAY_NORMAL][i]
				by_material.get_or_add(mesh.surface_get_material(surface), []).append(arrays)
	var made: Dictionary[Variant, ArrayMesh] = {}
	for paint: Variant in by_paint:
		made[paint] = _of_materials(by_paint[paint])
	return made


## A [param leaf] of a door to outside: what faces into the house, and what one sees of it from outside, which is made of what the outside is made of. What is raised on it, to either side, may be as thick as it
## likes: it goes by where the boards are, which is where the leaf is solid.
static func _sides(door: HouseDoor, leaf: Node3D) -> Array[ArrayMesh]:
	var mesh := (leaf.get_node(^"Mesh") as MeshInstance3D).mesh
	var out := (door.basis * leaf.basis).inverse() * _out_of(door)
	var middle := (leaf.get_node(^"Shape") as Node3D).position.dot(out)
	var bows: PackedVector3Array = leaf.get_meta(HouseBend.LEAF_BOWS, PackedVector3Array())
	var sides: Array[Dictionary] = [{}, {}]
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var corners: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(corners.size()))
		var kept: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]
		for i in range(0, indices.size(), 3):
			var three := indices.slice(i, i + 3)
			var faces := (normals[three[0]] + normals[three[1]] + normals[three[2]]).dot(out) / 3.0
			var at := (corners[three[0]] + corners[three[1]] + corners[three[2]]) / 3.0
			var lies := at.dot(out) - middle
			if not bows.is_empty():
				lies -= HouseBend.bowed(bows, at.y / door.size.y).dot(out)
			kept[int(faces > 0.0 if absf(faces) > ASIDE else lies > 0.0)].append_array(three)
		var material := mesh.surface_get_material(surface)
		for side in 2:
			if kept[side].is_empty():
				continue
			var some := arrays.duplicate(true)
			some[Mesh.ARRAY_INDEX] = kept[side]
			if side == 1:
				for i in corners.size():
					some[Mesh.ARRAY_COLOR][i].r = DOOR_OPEN
					some[Mesh.ARRAY_COLOR][i].g = 0.0
				var from_outside := MATERIAL % material.resource_path.get_file().get_basename().replace("inside_", "outside_")
				material = load(from_outside) if ResourceLoader.exists(from_outside) else material
			sides[side].get_or_add(material, []).append(some)
	return [_of_materials(sides[0]), _of_materials(sides[1])]


## One surface for each material of [param arrays_of], material -> its arrays.
static func _of_materials(arrays_of: Dictionary) -> ArrayMesh:
	var made := ArrayMesh.new()
	for material: Material in arrays_of:
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _together(arrays_of[material]))
		made.surface_set_material(made.get_surface_count() - 1, material)
	return made


## The panes of its windows, that know in red how much the fires light the room behind them (house_pane.gdshader).
static func _add_panes(root: Node, house: House) -> void:
	var from := house.get_node_or_null(^"Panes") as MeshInstance3D
	if from == null:
		return
	var made := ArrayMesh.new()
	for surface in from.mesh.get_surface_count():
		var arrays := from.mesh.surface_get_arrays(surface)
		var colors := PackedColorArray()
		for at: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
			var nearest := INF
			var glows := 0.0
			for room in house.rooms:
				var box: AABB = room.box
				var away := at.distance_to(at.clamp(box.position, box.end))
				if away < nearest:
					nearest = away
					glows = clampf(float(room.firelight) * GLOWS, 0.0, 1.0)
			colors.append(Color(glows, 0.0, 0.0))
		arrays[Mesh.ARRAY_COLOR] = colors
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		made.surface_set_material(made.get_surface_count() - 1, load(MATERIAL % "panes"))
	_add(root, "Panes", made, from).layers = House.PANES_LAYER


## What one sees through its windows, and past the edges of its panes and its doors, while its rooms are not there: the walls of the rooms, dark and seen from without. Else the sky shines there right through
## the house, and as one walks it twinkles in every small gap. Under a roof they go only as high as the slope there, with that over them. A room that one looks into without a pane knows in green how light it is.
static func _add_dark(root: Node, house: House) -> void:
	var openings := PackedVector3Array()
	if house.has_node(^"Panes"):
		var panes := (house.get_node(^"Panes") as MeshInstance3D).mesh
		for surface in panes.get_surface_count():
			openings.append_array(panes.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX])
	for door in house.doors():
		if "" in door.leads:
			openings.append(door.position + (door.get_node(^"Use") as Node3D).position + UP * door.size.y)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var over := _ceilings(house)
	for room in house.rooms:
		var color := Color(clampf(float(room.firelight) * GLOWS, 0.0, 1.0), float(room.daylight) if _is_open(room) else 0.0, 0.0)
		var box := (room.box as AABB).grow(0.5)
		var top := -INF
		for at in openings:
			if box.has_point(at):
				top = maxf(top, at.y + OVER_WINDOWS)
		if top == -INF:
			continue
		var low: float = room.box.position.y - 0.1
		# Within the leaves of the doors, that hang in their walls' inner faces.
		var insets := Geometry2D.offset_polygon(room.outline, -BEHIND_DOORS)
		if insets.size() != 1:
			continue
		var outline := insets[0]
		var turned := 1.0 if Geometry2D.is_polygon_clockwise(outline) else -1.0
		# How high it is there, at most up to the top.
		var high := func(at: Vector2) -> float: return clampf(_over(over, at, low + HEAD, room.box.end.y + 0.1) - UNDER_CEILING, low, top)
		var is_low := false
		for i in outline.size():
			var way := (outline[i] - outline[i - 1]).orthogonal().normalized() * turned
			var steps := ceili(outline[i].distance_to(outline[i - 1]) / CEILING_STEP)
			for step in steps:
				var a := outline[i - 1].lerp(outline[i], float(step) / steps)
				var b := outline[i - 1].lerp(outline[i], (step + 1.0) / steps)
				var tops := Vector2(high.call(a), high.call(b))
				is_low = is_low or minf(tops.x, tops.y) < top
				var corners := [Vector3(a.x, low, a.y), Vector3(b.x, low, b.y), Vector3(b.x, tops.y, b.y), Vector3(a.x, tops.x, a.y)]
				for k: int in ([0, 1, 2, 0, 2, 3] if turned < 0.0 else [0, 2, 1, 0, 3, 2]):
					vertices.append(corners[k])
					normals.append(Vector3(way.x, 0.0, way.y))
					colors.append(color)
		if not is_low:
			continue
		var from := Vector2i((Vector2(box.position.x, box.position.z) / CEILING_CELL).floor())
		var to := Vector2i((Vector2(box.end.x, box.end.z) / CEILING_CELL).floor())
		for x in range(from.x, to.x + 1):
			for z in range(from.y, to.y + 1):
				var square := PackedVector2Array([Vector2(x, z), Vector2(x + 1, z), Vector2(x + 1, z + 1), Vector2(x, z + 1)])
				for i in 4:
					square[i] *= CEILING_CELL
				for piece in Geometry2D.intersect_polygons(square, outline):
					for i in range(1, piece.size() - 1):
						for at: Vector2 in [piece[0], piece[i], piece[i + 1]]:
							vertices.append(Vector3(at.x, high.call(at), at.y))
							normals.append(UP)
							colors.append(color)
	# And beside and behind the leaves of its doors: one would see that light past them, or that of the fires.
	for door in house.doors():
		if not "" in door.leads:
			continue
		var from := _behind(door)
		var into := -_out_of(door)
		var along := into.cross(UP)
		for side: float in [-1.0, 1.0]:
			var edge := from + along * side * (door.size.x / 2.0 + BEHIND_LEAF.x)
			var corners := [edge, edge + into * BEHIND_LEAF.y, edge + into * BEHIND_LEAF.y + UP * door.size.y, edge + UP * door.size.y]
			for k: int in [0, 1, 2, 0, 2, 3]:
				vertices.append(corners[k])
				normals.append(-along * side)
				colors.append(Color.BLACK)
		var half := along * (door.size.x / 2.0 + BEHIND_LEAF.x)
		var back := from + into * BEHIND_LEAF.y
		var behind := [back - half, back + half, back + half + UP * door.size.y, back - half + UP * door.size.y]
		for k: int in [0, 1, 2, 0, 2, 3]:
			vertices.append(behind[k])
			normals.append(-into)
			colors.append(Color.BLACK)
	if vertices.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	made.surface_set_material(0, load(MATERIAL % "dark"))
	_add(root, "Dark", made, house.get_node(^"Outside")).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## What is over the rooms: the triangles of the inside that look down, by the squares that they reach into.
static func _ceilings(house: House) -> Dictionary[Vector2i, PackedVector3Array]:
	var found: Dictionary[Vector2i, PackedVector3Array] = {}
	if not house.has_node(^"Inside"):
		return found
	var mesh := (house.get_node(^"Inside") as MeshInstance3D).mesh
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var corners: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in range(0, indices.size(), 3):
			if normals[indices[i]].y > LOOKS_DOWN:
				continue
			var three := PackedVector3Array([corners[indices[i]], corners[indices[i + 1]], corners[indices[i + 2]]])
			var low := three[0].min(three[1]).min(three[2]) / CEILING_CELL
			var high := three[0].max(three[1]).max(three[2]) / CEILING_CELL
			for x in range(floori(low.x), floori(high.x) + 1):
				for z in range(floori(low.z), floori(high.z) + 1):
					var some := found.get(Vector2i(x, z), PackedVector3Array()) as PackedVector3Array
					some.append_array(three)
					found[Vector2i(x, z)] = some
	return found


## How high the highest of [param ceilings] is over [param at] between those heights; [param low] where there is none, and [param high] where nothing is known of any.
static func _over(ceilings: Dictionary[Vector2i, PackedVector3Array], at: Vector2, low: float, high: float) -> float:
	if ceilings.is_empty():
		return high
	var three := ceilings.get(Vector2i((at / CEILING_CELL).floor()), PackedVector3Array()) as PackedVector3Array
	var found := low
	for i in range(0, three.size(), 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(Vector3(at.x, low, at.y), UP, three[i], three[i + 1], three[i + 2])
		if hit != null and hit.y < high:
			found = maxf(found, hit.y)
	return found


# -- What it stands on ------------------------------------------------------------

## The stones under its walls and the steps before its doors, down to a ground that lies lower than the house was built for; null where it doesn't. [param facts] are those of [method measure], and
## [param ground] says of a place (x, z) of the house how high the ground is there, by the house.
static func foot(facts: Dictionary, ground: Callable, seed_number: int) -> Node3D:
	var root := Node3D.new()
	root.name = "Foot"
	var skin := HouseSkin.new(seed_number)
	for part: Dictionary in facts.lines:
		_add_stones(skin, _points(part.line), _point(part.way), ground)
	for exit: Dictionary in facts.exits:
		_add_steps(root, skin, exit, ground)
		for side: float in [-1.0, 1.0] if exit.has("ramp") else []:
			var out := _point(exit.way)
			var end := _point(exit.at) + out.orthogonal() * side * float(exit.ramp) / 2.0
			_add_stones(skin, PackedVector2Array([end - out * RAMP.y, end]), out.orthogonal() * side, ground, RAMP_SIDE, func(s: float) -> float: return lerpf(RAMP_HIGH.x, RAMP_HIGH.y, clampf(s / RAMP.y, 0.0, 1.0)))
	if not skin.surfaces.is_empty():
		var mesh := ImporterMesh.new()
		for name in skin.surfaces:
			mesh.add_surface(Mesh.PRIMITIVE_TRIANGLES, skin.surfaces[name].arrays(), [], {}, load(MATERIAL % name.replace("/", "_")))
		mesh.generate_lods(60.0, 25.0, [])
		var stones := MeshInstance3D.new()
		stones.name = "Stones"
		stones.mesh = mesh.get_mesh()
		root.add_child(stones)
		stones.owner = root
	if root.get_child_count() == 0:
		root.free()
		return null
	return root


static func _point(at: Array) -> Vector2:
	return Vector2(at[0], at[1])


static func _points(line: Array) -> PackedVector2Array:
	return PackedVector2Array(line.map(_point))


## Stones along [param line], which look [param way], where the ground is lower than [param from]: from [param top] of how far one is along it, else from there, down to the ground.
static func _add_stones(skin: HouseSkin, line: PackedVector2Array, way: Vector2, ground: Callable, from := OWN_STONES, top := Callable()) -> void:
	var starts := PackedFloat32Array([0.0])
	for i in range(1, line.size()):
		starts.append(starts[-1] + line[i].distance_to(line[i - 1]))
	var on := func(s: float) -> Vector2:
		var i := clampi(starts.bsearch(s) - 1, 0, line.size() - 2)
		return line[i].lerp(line[i + 1], (s - starts[i]) / (starts[i + 1] - starts[i]))
	# How low it has to go, over all of it.
	var lowest := from
	for i in ceili(starts[-1] / 0.25) + 1:
		var at: Vector2 = on.call(minf(i * 0.25, starts[-1]))
		lowest = minf(lowest, ground.call(at + way * 0.1) - INTO_GROUND)
	if lowest > from - INTO_GROUND:
		return
	var laid: Array[PackedVector2Array] = []
	for stone in HouseStones.lay(Vector2(0.0, starts[-1]), lowest, top if top.is_valid() else func(_s: float) -> float: return from, [], Vector2(0.36, 0.21), 0.018, skin.rng):
		var highest := -INF
		var middle := 0.0
		for point in stone:
			highest = maxf(highest, point.y)
			middle += point.x / stone.size()
		if highest > ground.call(on.call(middle) + way * 0.05) - 0.05:
			laid.append(stone)
	if laid.is_empty():
		return
	var along := (line[-1] - line[0]).normalized()
	skin.stones("outside/stone", laid, func(at: Vector2) -> Vector3:
		var there: Vector2 = on.call(clampf(at.x, 0.0, starts[-1]))
		return Vector3(there.x, at.y, there.y), Vector3(way.x, 0.0, way.y), Vector3(along.x, 0.0, along.y), 0.045)


## Steps of field stones, from the lowest of the house's own down to the ground.
static func _add_steps(root: Node3D, skin: HouseSkin, exit: Dictionary, ground: Callable) -> void:
	var edge := _point(exit.at)
	var way := _point(exit.way)
	var along := Vector3(-way.y, 0.0, way.x)
	var out := Vector3(way.x, 0.0, way.y)
	var turned := Basis(along, UP, along.cross(UP))
	var from := Vector3(edge.x, 0.0, edge.y)
	var wide: float = exit.get("ramp", STEP.z)
	# Under the house's own steps, that end over the ground there.
	if ground.call(edge - way * 0.3) < -0.3:
		for deep: float in [0.28, 0.72]:
			_pile(root, skin, from - out * deep, turned, Vector2(wide - 0.1, 0.46), -0.3, ground, false)
	var high := OWN_STEP
	var gone := 0.0
	while high - ground.call(edge + way * (gone + 0.05)) > STEP_OVER and gone < 6.0:
		high -= STEP.x
		_pile(root, skin, from + out * (gone + STEP.y / 2.0), turned, Vector2(wide + 0.3 * gone, STEP.y + 0.05), high, ground, true)
		gone += STEP.y


## Stones over each other from the ground up to [param high], as a block of [param size]: along the step, and deep.
static func _pile(root: Node3D, skin: HouseSkin, at: Vector3, turned: Basis, size: Vector2, high: float, ground: Callable, is_solid: bool) -> void:
	var lowest := INF
	for side: float in [-0.5, 0.0, 0.5]:
		for deep: float in [-0.5, 0.5]:
			var there := at + turned * Vector3(side * size.x, 0.0, deep * size.y)
			lowest = minf(lowest, ground.call(Vector2(there.x, there.z)))
	lowest -= INTO_GROUND
	var top := high
	while top > lowest:
		var thick := maxf(minf(skin.rng.randf_range(0.17, 0.24), top - lowest), 0.12)
		var count := 2 + skin.rng.randi() % 2
		var s := -0.5
		for i in count:
			var wide := (0.5 - s) / (count - i) * (skin.rng.randf_range(0.8, 1.2) if i < count - 1 else 1.0)
			var middle := at + turned * Vector3((s + wide / 2.0) * size.x, 0.0, skin.rng.randf_range(-0.02, 0.02))
			skin.lump("outside/stone", Vector3(middle.x, top - thick / 2.0, middle.z), turned * Basis(UP, skin.rng.randf_range(-0.03, 0.03)), Vector3(wide * size.x - 0.015, thick, size.y + skin.rng.randf_range(-0.02, 0.03)),
					0.05, 0.012, HouseSkin.SEEN)
			s += wide
		top -= thick
	if is_solid:
		var box := BoxShape3D.new()
		box.size = Vector3(size.x, high - lowest, size.y)
		_add_solid(root, root, box, Transform3D(turned, Vector3(at.x, (high + lowest) / 2.0, at.z)))
