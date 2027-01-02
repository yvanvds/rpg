extends SceneTree
## Builds the houses (#492, #494; docs/design/houses.md): of each file in data/houses/ a scene, res://assets/houses/<id>.scn, that one can walk through ([House]).
##
## The file names a household of a town, whose history the house is built from (data/towns/<town>.json), or has a "history" of its own; and a "seed", and when its "hearths" burn (a key of
## House.BURN); and in "built" how large each room is, and what else the history doesn't say (docs/design/houses.md, "How a house is described"). HousePlan lays out its rooms, HouseShape builds the walls and roofs round them, and HouseLight follows the light through the windows. The same file gives the same house.
##
## Each is an asset of its own (tools/asset_manifest.json), with the rules for --only, --all and --force of tools/asset_manifest.gd. Its materials are written by hand
## (assets/houses/*.tres); their textures come from tools/generate_house_textures.py. Run from the repo root:
##
##     godot --headless -s tools/generate_houses.gd -- --only hobday

const AssetManifest := preload("res://tools/asset_manifest.gd")
const HouseBend := preload("res://tools/houses/house_bend.gd")
const HouseHand := preload("res://tools/houses/house_hand.gd")
const HousePlan := preload("res://tools/houses/house_plan.gd")
const HouseSkin := preload("res://tools/houses/house_skin.gd")
const HouseShape := preload("res://tools/houses/house_shape.gd")
const HouseLight := preload("res://tools/houses/house_light.gd")
const DATA := "res://data/houses"
const OUT := "res://assets/houses/%s.scn"
const MATERIAL := "res://assets/houses/%s.tres"
## The colours that a front door and the shutters are painted in, by the word that the town's file has for it.
const PAINTS := {
	"yellow": Color(0.86, 0.62, 0.16), "blue": Color(0.24, 0.4, 0.58), "green": Color(0.27, 0.42, 0.26), "red": Color(0.6, 0.2, 0.14), "white": Color(0.85, 0.82, 0.74),
	"black": Color(0.12, 0.12, 0.13), "brown": Color(0.36, 0.23, 0.14), "grey": Color(0.48, 0.49, 0.48), "orange": Color(0.8, 0.42, 0.14), "purple": Color(0.4, 0.27, 0.4), "bare": UNPAINTED, "tarred": Color(0.075, 0.072, 0.07), "brass": Color(0.66, 0.5, 0.2), "gold": Color(0.72, 0.55, 0.22), "plum": Color(0.36, 0.16, 0.26),
	# A door of slate, and not one that is slate blue.
	"slate,": Color(0.24, 0.26, 0.28),
}
const UNPAINTED := Color(0.42, 0.31, 0.21)
## How large the flames of a candle are against those of a hearth, and how strong its light.
const CANDLE := Vector2(0.24, 0.3)
## So far before its foot, and beyond its top, one stands at a ladder that one climbs.
const LADDER_ENDS := 0.6
## What grows on a roof of turf, how many of each, and how large; and the young tree on it, how large against its own size, and how far along the ridge.
const ON_TURF := {"daisy": [40, 0.8], "buttercup": [26, 0.8], "yarrow": [20, 0.8], "ling": [16, 0.9]}
## And on the bank that a house was dug into (#579).
const ON_BANK := {"daisy": [70, 0.9], "buttercup": [60, 0.9], "clover": [60, 0.9], "yarrow": [40, 0.9], "nettle": [36, 0.8], "foxglove": [9, 0.8], "fern_young": [14, 0.8]}
const ON_TURF_TREE := ["res://assets/trees/birch_sapling.scn", 0.7, 0.25]


func _init() -> void:
	# The world's scripts need the tree.
	_run.call_deferred()


func _run() -> void:
	var owned := {}
	for file in DirAccess.get_files_at(DATA):
		if file.ends_with(".json"):
			owned[file.get_basename()] = [OUT % file.get_basename()]
	var manifest: RefCounted = AssetManifest.open()
	var build: Variant = manifest.select("generate_houses.gd", owned, OS.get_cmdline_user_args())
	if build == null:
		quit(1)
		return
	var written: Array = []
	for id: String in build:
		var started := Time.get_ticks_msec()
		var made := make(JSON.parse_string(FileAccess.get_file_as_string(DATA.path_join(id + ".json"))))
		if made[0] == null:
			printerr("generate_houses.gd: %s: %s" % [id, made[1]])
			quit(1)
			return
		var scene := PackedScene.new()
		scene.pack(made[0])
		if ResourceSaver.save(scene, OUT % id, ResourceSaver.FLAG_COMPRESS) != OK:
			printerr("generate_houses.gd: could not write %s" % OUT % id)
			quit(1)
			return
		written.append(OUT % id)
		print("generate_houses.gd: wrote %s in %.0f s\n%s" % [id, (Time.get_ticks_msec() - started) / 1000.0, made[1]])
		made[0].free()
	manifest.record(written, "res://tools/generate_houses.gd")
	quit()


## [the house that [param data] describes, what there is in it in words], or [null, why not]. [param rays] is how finely its light is followed: 0 not at all.
static func make(data: Dictionary, rays := HouseLight.RAYS) -> Array:
	var house := data
	var builds_with: Dictionary = data.get("builds_with", {})
	var means: String = data.get("means", "")
	if data.has("town"):
		var town := TownRecords.read(data.town)
		var found: Array = town.get("households", []).filter(func(one: Dictionary) -> bool: return one.id == data.get("household", ""))
		if found.is_empty():
			return [null, "there is no household %s in %s" % [data.get("household", ""), data.town]]
		house = found[0].house
		means = found[0].get("means", "")
		builds_with = town.get("builds_with", {})
	if not House.BURN.has(data.get("hearths", "evening")):
		return [null, "hearths can't burn \"%s\"" % data.hearths]
	var number := int(data.get("seed", 0))
	var built: Dictionary = data.get("built", {}).duplicate(true)
	var whole: Dictionary = built.get_or_add("house", {})
	if not whole.has("kept"):
		whole.kept = HouseHand.KEPT.get(means, 0.0)
	if not whole.has("ochre"):
		whole.ochre = HouseHand.OCHRE.get(means, 0.5)
	var plan := HousePlan.of(house.get("history", []), number, built, builds_with)
	if not plan.problem.is_empty():
		return [null, plan.problem]
	var gap := HouseShape.gap_in(plan)
	if not gap.is_empty():
		return [null, gap]
	var was: HousePlan = HousePlan.before(house.get("history", []), number, built, builds_with)
	if was != null and not was.problem.is_empty():
		return [null, "as it was: %s" % was.problem]
	var shape := HouseShape.new(plan, number, 1.0, was)
	var across := shape.across_openings()
	if not across.is_empty():
		return [null, across]
	var stuck := shape.free_doors()
	if not stuck.is_empty():
		return [null, stuck]
	var loose := shape.loose_flues()
	if not loose.is_empty():
		return [null, loose]
	for one in shape.signs:
		var over: String = HandWords.problem_of(one.text, one.hand, one.room, one.high) if one.has("hand") else CutWords.problem_of(one.text, one.room, one.high)
		if not over.is_empty():
			return [null, over]
	var light: HouseLight = HouseLight.bake(shape, rays) if rays > 0 else null
	var root := _scene_of(shape, light, house, data)
	if data.has("scale"):
		_shrink(root, data.scale)
	return [root, "%s\n%s" % [plan.describe(), _count(shape)]]


## Makes all of a house [param by] as large, for people who are smaller: as it was laid out in the sizes of a human one, it fits them as such a house fits humans (#500). Not by a scale on its root: what is
## solid can't have one.
static func _shrink(root: House, by: float) -> void:
	for node in root.find_children("*", "", true, false):
		if node is Node3D:
			node.position *= by
		if node is MeshInstance3D and node.get_parent() is HearthFire:
			node.scale *= by
		elif node is MeshInstance3D and node.mesh is ArrayMesh and node.get_parent().name != &"Smoke":
			var smaller := ArrayMesh.new()
			for i in node.mesh.get_surface_count():
				var arrays: Array = node.mesh.surface_get_arrays(i)
				arrays[Mesh.ARRAY_VERTEX] = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * by), Vector3.ZERO) * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
				smaller.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
				smaller.surface_set_material(i, node.mesh.surface_get_material(i))
			node.mesh = smaller
		elif node is CollisionShape3D and node.shape is ConcavePolygonShape3D:
			node.shape.set_faces(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * by), Vector3.ZERO) * (node.shape.get_faces() as PackedVector3Array))
		elif node is CollisionShape3D and node.shape is BoxShape3D:
			node.shape.size *= by
		elif node is CollisionShape3D and node.shape is ConvexPolygonShape3D:
			node.shape.points = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * by), Vector3.ZERO) * (node.shape.points as PackedVector3Array)
			node.get_parent().set_meta(HouseBend.LEAF_BOWS, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * by), Vector3.ZERO) * (node.get_parent().get_meta(HouseBend.LEAF_BOWS) as PackedVector3Array))
		elif node is HouseDoor:
			node.size *= by
		elif node is Ladder:
			for what: String in HousePlan.LADDER:
				node.set(what, node.get(what) * by)
			node.height *= by
		elif node is Label3D:
			node.pixel_size *= by
		elif node is HandWords:
			node.high *= by
		elif node is HearthFire:
			node.strength *= by
	for room in root.rooms:
		room.box = AABB(room.box.position * by, room.box.size * by)
		room.stands *= by
		var outline := PackedVector2Array()
		for at: Vector2 in room.outline:
			outline.append(at * by)
		room.outline = outline
		for thing: Dictionary in room.furniture:
			thing.box = AABB(thing.box.position * by, thing.box.size * by)
	for stair in root.stairs + root.outside_stairs:
		stair.foot *= by
		stair.top *= by
		if stair.get("climbs", false):
			continue
		# One stands as far before the first step as in any house: whoever walks is as wide.
		var back := Vector3(stair.foot.x - stair.top.x, 0.0, stair.foot.z - stair.top.z).normalized() * 0.25
		stair.foot += back
		stair.top -= back
	for view in root.views:
		view.from *= by


## The colour that is named first.
static func paint_of(house: Dictionary) -> Color:
	var words := String(house.get("door", "")).to_lower()
	var paint := UNPAINTED
	var first := words.length()
	for word: String in PAINTS:
		var at := words.find(word)
		if at >= 0 and at < first:
			first = at
			paint = PAINTS[word]
	return paint


static func _count(shape: HouseShape) -> String:
	var lines := PackedStringArray()
	var all := 0
	for name: String in shape.skin.surfaces:
		var count := shape.skin.surfaces[name].indices.size() / 3
		all += count
		lines.append("%s %d" % [name, count])
	return "%d triangles (%s), %d solid" % [all, ", ".join(lines), shape.solid().size() / 3]


static func _scene_of(shape: HouseShape, light: HouseLight, house: Dictionary, data: Dictionary) -> House:
	var plan := shape.plan
	var root := House.new()
	root.name = String(house.get("called", "House")).to_pascal_case().validate_node_name()
	root.hearths = data.get("hearths", "evening")
	var paint := paint_of(house)
	for part: Array in [["Outside", "outside/", House.OUTER_LAYER], ["Inside", "inside/", House.RENDER_LAYER], ["BarsOutside", "outside/", House.OUTER_LAYER], ["BarsInside", "inside/", House.RENDER_LAYER], ["Panes", "glass/", House.PANES_LAYER]]:
		var has_bars := (part[0] as String).begins_with("Bars")
		var mesh := _mesh(shape.skin, part[1], Vector3.ZERO, has_bars)
		if mesh.get_surface_count() == 0:
			continue
		var node := _add(root, root, part[0], MeshInstance3D.new()) as MeshInstance3D
		node.mesh = mesh
		node.layers = part[2]
		if has_bars or part[0] == "Panes":
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if part[0] != "Panes":
			node.set_instance_shader_parameter(&"paint", paint)
	var body := _add(root, root, "Body", StaticBody3D.new())
	var solid := ConcavePolygonShape3D.new()
	solid.set_faces(shape.solid())
	(_add(root, body, "Shape", CollisionShape3D.new()) as CollisionShape3D).shape = solid
	if not shape.bank.is_empty():
		var bank := ConcavePolygonShape3D.new()
		bank.set_faces(shape.bank.solid)
		(_add(root, body, "Bank", CollisionShape3D.new()) as CollisionShape3D).shape = bank
	var doors := _add(root, root, "Doors", Node3D.new())
	for door in shape.doors:
		_add_door(root, doors, shape, door, paint)
	var fires := _add(root, root, "Fires", Node3D.new())
	for i in shape.fires.size():
		var fire := _add(root, fires, "Fire%d" % i, HearthFire.new()) as HearthFire
		fire.transform = Transform3D(shape.fires[i].basis, shape.skin.bend(shape.fires[i].origin))
		fire.strength = shape.strengths[i]
		(_add(root, fire, "Flames", MeshInstance3D.new()) as MeshInstance3D).mesh = _flames(i)
	for at in shape.candles:
		var candle := _add(root, fires, "Candle", HearthFire.new()) as HearthFire
		candle.position = shape.skin.bend(at)
		candle.strength = CANDLE.y
		var flames := _add(root, candle, "Flames", MeshInstance3D.new()) as MeshInstance3D
		flames.mesh = _flames(0)
		flames.scale = Vector3(CANDLE.x * 0.6, CANDLE.x, CANDLE.x * 0.6)
	for vane in shape.vanes:
		var turns := _add(root, root, "Vane", HouseVane.new()) as HouseVane
		turns.position = vane.at
		turns.mesh = _mesh(vane.skin, "outside/")
	for one in shape.signs:
		if not one.has("is_cut"):
			_add_sign(root, one)
	if shape.plan.hands[0].roof == "turf":
		_plant_roof(root, shape)
	for at in shape.bees:
		var bees := _add(root, root, "Bees", Bees.new()) as Bees
		bees.transform = Transform3D(at.basis, shape.skin.bend(at.origin))
	var smoke := _add(root, root, "Smoke", Node3D.new())
	for at in shape.smokes:
		var puffs := _add(root, smoke, "Puffs", MeshInstance3D.new()) as MeshInstance3D
		puffs.mesh = _puffs()
		puffs.position = at
		puffs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		puffs.custom_aabb = AABB(Vector3(-4, -1, -4), Vector3(14, 12, 12))
	for room in plan.rooms:
		if room.is_bare:
			continue
		var high := -INF
		for corner: Vector2 in [Vector2(0.5, 0.5), Vector2(0.5, 0.1), Vector2(0.1, 0.5), Vector2(0.9, 0.5), Vector2(0.5, 0.9)]:
			high = maxf(high, plan.ceiling(room, room.rect.position + room.rect.size * corner))
		var outline := _outline(shape, room.rect, room.y)
		var around := Rect2(outline[0], Vector2.ZERO)
		for corner in outline:
			around = around.expand(corner)
		var box := AABB(Vector3(around.position.x, room.y, around.position.y), Vector3(around.size.x, high - room.y, around.size.y))
		var lit := light.in_room(box) if light != null else Vector2(0.2, 0.0)
		var furniture: Array[Dictionary] = []
		for thing in room.furniture:
			# As large as it is, where that is in the house.
			var size: Vector2 = thing.rect.size
			var there := shape.skin.bend(Vector3(thing.rect.get_center().x, room.y, thing.rect.get_center().y))
			furniture.append({"for": thing.for, "box": AABB(there - Vector3(size.x, 0.0, size.y) / 2.0, Vector3(size.x, 0.9, size.y))})
		var stands := _free_place(room, 0.8 if shape.plan.how("house", "doors", 1.0) > 1.0 else 0.4)
		root.rooms.append({"id": room.id, "name": room.called, "use": room.use, "box": box, "outline": _outline(shape, room.rect.grow(House.SILL), room.y), "daylight": snappedf(lit.x, 0.001), "firelight": snappedf(lit.y, 0.001), "furniture": furniture,
				"stands": shape.skin.bend(Vector3(stands.x, room.y, stands.y))})
	for porch in plan.porches:
		if not porch.view.is_empty():
			var sits := porch.rect.get_center()
			root.views.append({"of": porch.view, "from": Vector3(sits.x, HousePlan.PLINTH + 1.2, sits.y), "way": Vector3.BACK})
	for stair in plan.stairs:
		if stair.is_ladder():
			_add_ladder(root, shape, stair)
			continue
		var ends := _ends_of(shape, stair.rect, stair.way, stair.from.y, stair.to.y)
		root.stairs.append({"from": stair.from.id, "to": stair.to.id, "foot": ends[0], "top": ends[1]})
	for stair in plan.outside_stairs:
		var ends := _ends_of(shape, stair.rect, stair.way, 0.0, stair.room.y)
		root.outside_stairs.append({"to": stair.room.id, "foot": ends[0], "top": ends[1]})
	return root


## A ladder that one climbs (#585). What one sees of it is in the mesh of the rooms, with their light.
static func _add_ladder(root: House, shape: HouseShape, stair: HousePlan.Stair) -> void:
	var ladder := HouseShape.HouseStairs.new(shape).ladder_of(stair)
	var all := root.get_node_or_null(^"Ladders")
	if all == null:
		all = _add(root, root, "Ladders", Node3D.new())
	_add(root, all, "Ladder", ladder)
	var rail := _add(root, all, "Rail", StaticBody3D.new()) as StaticBody3D
	rail.collision_layer = Ladder.LAYER
	rail.collision_mask = 0
	var stops := ConcavePolygonShape3D.new()
	stops.set_faces(shape.ladder_rails[stair])
	(_add(root, rail, "Shape", CollisionShape3D.new()) as CollisionShape3D).shape = stops
	# Where one stands before it, and where one comes off it.
	var off := shape.plan.ladder(LADDER_ENDS, LADDER_ENDS)
	var foot := ladder.transform * Vector3(0.0, 0.0, off)
	var top := ladder.transform * Vector3(0.0, ladder.height, -ladder.lean - off)
	root.stairs.append({"from": stair.from.id, "to": stair.to.id, "foot": foot, "top": top, "climbs": true})


## Where one stands before the first step of the flight [param rect] that rises along [param way], and beyond its last.
static func _ends_of(shape: HouseShape, rect: Rect2, way: Vector2, low: float, high: float) -> Array[Vector3]:
	var middle := rect.get_center()
	var half := absf(rect.size.dot(way)) / 2.0
	var foot := middle - way * (half + 0.7)
	var top := middle + way * (half + 0.6)
	return [shape.skin.bend(Vector3(foot.x, low, foot.y)), shape.skin.bend(Vector3(top.x, high, top.y))]


## Words that somebody wrote on the house, or that were printed on what it was built of.
static func _add_sign(root: Node, one: Dictionary) -> void:
	if one.has("hand"):
		var written := _add(root, root, "Sign", HandWords.new()) as HandWords
		written.transform = one.at
		written.text = one.text
		written.hand = one.hand
		written.stuff = "paint"
		written.high = one.high
		written.color = Color(0.09, 0.06, 0.04)
		return
	var label := _add(root, root, "Sign", Label3D.new()) as Label3D
	label.transform = one.at
	label.text = one.text
	label.font = load(SignTree.FONT)
	label.font_size = SignTree.DRAWN
	label.outline_size = 10
	label.pixel_size = one.high / (SignTree.DRAWN * SignTree.CAPITAL)
	label.modulate = Color(0.09, 0.06, 0.04)
	label.outline_modulate = label.modulate
	label.shaded = true
	label.double_sided = false
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


## Flowers and a young tree on the turf of the first roof.
static func _plant_roof(root: Node, shape: HouseShape) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = shape.skin.rng.seed + 5
	var roof: HouseShape.HouseRoof = shape.roofs[0]
	var ground := roof.parts[0].ground.grow(-0.35)
	var on_roof := func(at: Vector2) -> Vector3: return shape.skin.bend(Vector3(at.x, roof.top(at) - 0.05, at.y))
	# One mesh of all: a MultiMesh keeps nothing of its places when it is made without a screen.
	var all := SurfaceTool.new()
	all.begin(Mesh.PRIMITIVE_TRIANGLES)
	var material: Material
	var places: Array = []
	for id: String in ON_TURF:
		for i: int in ON_TURF[id][0]:
			places.append([id, ON_TURF[id][1], on_roof.call(ground.position + ground.size * Vector2(rng.randf(), rng.randf()))])
	if not shape.bank.is_empty():
		var around: Rect2 = shape.bank.around
		for id: String in ON_BANK:
			# Each kind in its own places, as it seeds itself.
			var nests: Array[Vector2] = []
			for i in 5:
				nests.append(around.position + around.size * Vector2(rng.randf(), rng.randf()))
			for i: int in ON_BANK[id][0]:
				var there := nests[i % nests.size()] + Vector2(rng.randfn(0.0, 1.1), rng.randfn(0.0, 1.1))
				if around.has_point(there) and not shape.bank.leaves_out.call(there):
					places.append([id, ON_BANK[id][1], shape.skin.bend(Vector3(there.x, shape.bank.high.call(there) - 0.05, there.y))])
	for place: Array in places:
		var plant: Mesh = load("res://assets/plants/%s.res" % place[0])
		material = plant.surface_get_material(0)
		var at: Vector3 = place[2]
		var arrays := plant.surface_get_arrays(0)
		# As scenes/world/plant.gdshader has it, without any stalks left out.
		var moves: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		for k in moves.size():
			moves[k].y = 0.0
		arrays[Mesh.ARRAY_TEX_UV2] = moves
		var one := ArrayMesh.new()
		one.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		all.append_from(one, 0, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * place[1] * rng.randf_range(0.8, 1.2)), at))
	var plants := _add(root, root, "Flowers", MeshInstance3D.new()) as MeshInstance3D
	plants.mesh = all.commit()
	plants.mesh.surface_set_material(0, material)
	plants.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plants.visibility_range_end = 60.0
	if shape.plan.how("house", "roof_tree", true) == false:
		return
	var tree := _add(root, root, "Tree", (load(ON_TURF_TREE[0]) as PackedScene).instantiate()) as Node3D
	var part := roof.parts[0]
	tree.position = on_roof.call(Vector2(lerpf(part.ends.x, part.ends.y, ON_TURF_TREE[2]), part.middle + part.half * 0.3))
	tree.scale = Vector3.ONE * ON_TURF_TREE[1]


## Where the walls round [param rect] are in the house, at the height of a floor and a little: its corners, and two places between each two.
static func _outline(shape: HouseShape, rect: Rect2, y: float) -> PackedVector2Array:
	var corners := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	var line := PackedVector2Array()
	for i in 4:
		for share: float in [0.0, 1.0 / 3.0, 2.0 / 3.0]:
			var at: Vector2 = (corners[i] as Vector2).lerp(corners[(i + 1) % 4], share)
			var there := shape.skin.bend(Vector3(at.x, y + 0.05, at.y))
			line.append(Vector2(there.x, there.z))
	return line


## A place on the floor of [param room] that is in nobody's way, as near to its middle as there is: [param clear] from what stands there, where that can be. In a house that is made smaller (see [method _shrink])
## whoever walks is as wide as anywhere, so they need twice as much of it.
static func _free_place(room: HousePlan.Room, clear := 0.4) -> Vector2:
	if room.middle.is_finite():
		return room.middle
	var best := room.rect.get_center()
	var far := INF
	for i in range(1, 12):
		for j in range(1, 12):
			var at := room.rect.position + room.rect.size * Vector2(i, j) / 12.0
			if room.taken.any(func(taken: Rect2) -> bool: return taken.grow(clear).has_point(at)) or not room.rect.grow(-clear).has_point(at):
				continue
			if at.distance_to(room.rect.get_center()) < far:
				far = at.distance_to(room.rect.get_center())
				best = at
	return best if far < INF or clear <= 0.4 else _free_place(room)


static func _add(root: Node, parent: Node, called: String, node: Node) -> Node:
	node.name = called
	parent.add_child(node, true)
	node.owner = root
	return node


## The surfaces of [param skin] whose names begin with [param of], either the bars or all the rest.
static func _mesh(skin: HouseSkin, of: String, from := Vector3.ZERO, has_bars := false) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for name in skin.surfaces:
		if not name.begins_with(of) or name.ends_with("/bars") != has_bars or skin.surfaces[name].indices.is_empty():
			continue
		var arrays := skin.surfaces[name].arrays()
		if from != Vector3.ZERO:
			arrays[Mesh.ARRAY_VERTEX] = Transform3D(Basis.IDENTITY, -from) * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, load(MATERIAL % (name.trim_suffix("/bars").replace("/", "_") if of != "glass/" else "glass")))
	return mesh


static func _add_door(root: Node, parent: Node, shape: HouseShape, door: Dictionary, paint: Color) -> void:
	var opening: HousePlan.Opening = door.opening
	if not opening.paint.is_empty():
		paint = paint_of({"door": opening.paint})
	var node := _add(root, parent, "Door", HouseDoor.new()) as HouseDoor
	node.transform = door.at
	node.turns = door.turns
	node.size = door.size
	node.way = door.into
	var into := opening.into
	node.leads = PackedStringArray([opening.rooms[1 - into].id if opening.rooms[1 - into] != null else "", opening.rooms[into].id if opening.rooms[into] != null else ""])
	node.called = "Door"
	if door.is_outside:
		node.called = "Front door" if opening == shape.plan.front_door else "Back door" if opening.y < 1.0 else "Door"
	_add_leaf(root, node, "Leaf", door, opening, paint)
	if door.has("other"):
		var other := _add_leaf(root, node, "Other", door.other, opening, paint)
		other.position = door.other.at.origin - door.at.origin
	var use := _add(root, node, "Use", Interactable.new()) as Interactable
	use.position = door.middle - door.at.origin
	use.prompt_verb = "Open"


static func _add_leaf(root: Node, parent: Node, called: String, leaf: Dictionary, opening: HousePlan.Opening, paint: Color) -> AnimatableBody3D:
	var body := _add(root, parent, called, AnimatableBody3D.new()) as AnimatableBody3D
	body.sync_to_physics = false
	var mesh := _add(root, body, "Mesh", MeshInstance3D.new()) as MeshInstance3D
	mesh.mesh = _mesh(leaf.skin, "inside/", leaf.at.origin)
	mesh.layers = House.RENDER_LAYER
	mesh.set_instance_shader_parameter(&"paint", paint)
	var solid := _add(root, body, "Shape", CollisionShape3D.new()) as CollisionShape3D
	var box := BoxShape3D.new()
	box.size = Vector3(leaf.wide, opening.high, HouseShape.LEAF)
	solid.shape = box
	var middle: Vector3 = leaf.foot + Vector3.UP * box.size.y / 2.0 + leaf.into * (opening.thick / 2.0 - HouseShape.LEAF / 2.0)
	solid.transform = Transform3D(Basis(leaf.along, Vector3.UP, (leaf.along as Vector3).cross(Vector3.UP)), middle - leaf.at.origin)
	var bows: Array[PackedVector3Array] = leaf.bows
	if not bows.is_empty():
		# As far as its boards bow, for whoever comes by it when it is open.
		var hull := PackedVector3Array()
		var half: Vector3 = (leaf.along as Vector3) * signf((leaf.along as Vector3).dot(leaf.edge - leaf.foot)) * leaf.wide / 2.0
		var off := PackedVector3Array()
		for i in bows[0].size():
			for way: float in [1.0, -1.0]:
				for side: float in [-0.5, 0.5]:
					hull.append((half * way + leaf.into * side * HouseShape.LEAF + bows[0 if way > 0.0 else 1][i]) * solid.basis + Vector3.UP * box.size.y * (float(i) / (bows[0].size() - 1) - 0.5))
			off.append((bows[0][i] + bows[1][i]) / 2.0)
		var bowed := ConvexPolygonShape3D.new()
		bowed.points = hull
		solid.shape = bowed
		body.set_meta(HouseBend.LEAF_BOWS, off)
	return body


## A dozen cards for the flames of a hearth (bush_fire.gdshader).
static func _flames(number: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4920 + number
	var all := SurfaceTool.new()
	all.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 11:
		var foot := Vector3(rng.randf_range(-0.26, 0.26), 0.04, rng.randf_range(-0.09, 0.1))
		var high := lerpf(0.62, 0.3, absf(foot.x) / 0.26) * rng.randf_range(0.8, 1.15)
		var wide := rng.randf_range(0.1, 0.15)
		_card(all, foot, wide, high, rng.randf())
	var mesh := all.commit()
	mesh.surface_set_material(0, load(MATERIAL % "hearth_fire"))
	return mesh


static func _card(all: SurfaceTool, foot: Vector3, wide: float, high: float, chance: float) -> void:
	for corner: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 0), Vector2(1, 1), Vector2(-1, 1)]:
		all.set_uv(Vector2(corner.x * wide, corner.y))
		all.set_uv2(Vector2(high, chance))
		all.add_vertex(foot + Vector3.UP * corner.y * high)


static func _puffs() -> ArrayMesh:
	var all := SurfaceTool.new()
	all.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 16:
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			all.set_uv(corner)
			all.set_uv2(Vector2(0.0, i / 16.0))
			all.add_vertex(Vector3.ZERO)
	var mesh := all.commit()
	mesh.surface_set_material(0, load(MATERIAL % "smoke"))
	return mesh
