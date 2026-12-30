extends Node3D
## A walk round and through a house, or through all of them (#494), on a bare piece of ground, by day and at night, with the game's own light, wind and player (#492; docs/design/houses.md, "To walk through one"). It needs no
## built world.
##
##     godot scenes/debug/house_look.tscn                                   # the Hobdays' house, from before its front door, in the afternoon
##     godot scenes/debug/house_look.tscn -- --at landing --hour 22         # in a room, by its id, at night
##     godot scenes/debug/house_look.tscn -- --body tallest_elf             # as another body: one of BODIES
##
##     godot scenes/debug/house_look.tscn -- --house brindle                # another house, by its household
##     godot scenes/debug/house_look.tscn -- --house brindle --at -4,9      # from there: metres from its middle to the right and to the front
##     godot scenes/debug/house_look.tscn -- --house all --at quillwort     # all that are built, side by side along a lane; from its head, or from before one of them
##
## What its porch looks out on stands there in plain, until a yard is laid out round a house (#495): so far that can be hives.
##
## H goes on to the next hour, B to the next body, V to the next wind, and F shows where the furniture has its place. The usual key opens a door.

const BuiltRegions := preload("res://tools/worldgen/built_regions.gd")
const HouseSkin := preload("res://tools/houses/house_skin.gd")
const USAGE := "-- [--house ID|all] [--at ROOM|front|back|left|right|X,Z|HOUSE] [--hour HOUR]... [--body BODY] [--wind LEVEL]"
const HOUSE := "res://assets/houses/%s.scn"
const ALL := "all"
## Of all houses along a lane: how far their fronts are from its middle, and metres between two of them.
const LANE := 9.0
const BETWEEN := 6.0
const GROUND := "res://assets/ground/soil_turf_%s.webp"
const HOURS: Array[float] = [15.0, 19.6, 23.0, 8.0]
## A body: its race, and how high its height slider is, 0 to 1; or below 0 as the race has it.
const BODIES := {"human": ["human", -1.0], "tallest_elf": ["elf", 1.0], "gnome": ["gnome", -1.0], "dwarf": ["dwarf", -1.0]}
const NEXT_HOUR := KEY_H
const NEXT_BODY := KEY_B
const NEXT_WIND := KEY_V
const FURNITURE := KEY_F
## Metres from the house where one begins outside.
const BEFORE := 8.0
## How much more than a cellar is dug out for it, and how far the ground goes on round one.
const DUG := 0.12
const FAR := 500.0
const TILE := 3.0  # Metres that the texture of the ground is wide.
## The hives stand in half a circle: how many, how wide it is, and how far its middle is before the porch.
const HIVES := 30
const HIVES_WIDE := 10.0
const HIVES_BEFORE := 6.5

## What it is started with, as USAGE has it.
var arguments := OS.get_cmdline_user_args()
var house: House
## The same, or all of them.
var houses: Array[House] = []
## What is wrong with the arguments, or "".
var problem := ""

var _hours: Array[float] = []
var _body := "human"
var _wind: Wind
var _places: Node3D
var _nearest: House

@onready var _player: Player = $Player


func _ready() -> void:
	var asked := {"--house": ["hobday"], "--at": ["front"], "--hour": [], "--body": ["human"], "--wind": ["breeze"]}
	for i in range(0, arguments.size(), 2):
		if i + 1 >= arguments.size() or not asked.has(arguments[i]) or arguments[i] == "--hour" and not arguments[i + 1].is_valid_float():
			problem = "it does not know %s" % " ".join(arguments.slice(i, i + 2))
		elif arguments[i] == "--hour":
			asked["--hour"].append(arguments[i + 1])
		else:
			asked[arguments[i]] = [arguments[i + 1]]
	var id: String = asked["--house"][0]
	var is_all := id == ALL
	if is_all:
		_build_lane()
	elif problem.is_empty() and not ResourceLoader.exists(HOUSE % id):
		problem = "there is no house %s" % id
	if not BODIES.has(asked["--body"][0]):
		problem = "there is no body %s" % asked["--body"][0]
	if not Wind.LEVELS.has(asked["--wind"][0]):
		problem = "there is no wind %s" % asked["--wind"][0]
	if problem.is_empty():
		if not is_all:
			houses = [(load(HOUSE % id) as PackedScene).instantiate()]
		house = houses[0]
		var place := _place_of(asked["--at"][0])
		if place.is_empty() and is_all:
			problem = "there is no house %s" % asked["--at"][0]
		elif place.is_empty():
			problem = "there is no room %s: %s" % [asked["--at"][0], ", ".join(house.rooms.map(func(room: Dictionary) -> String: return room.id))]
		else:
			_player.position = place[0]
			_player.look_toward(place[1])
	if not problem.is_empty():
		for one in houses:
			one.free()
		printerr("house_look.gd: %s; usage: %s" % [problem, USAGE])
		if get_tree().current_scene == self:
			get_tree().quit(2)
		return
	_lay_ground()
	_hours.assign(asked["--hour"].map(func(hour: String) -> float: return fposmod(hour.to_float(), 24.0)) if not asked["--hour"].is_empty() else HOURS)
	_wind = Wind.new()
	_wind.fixed = Wind.LEVELS[asked["--wind"][0]]
	add_child(_wind)
	var light := BuiltRegions.light()
	add_child(light)
	var clock := get_node(^"/root/GameClock")
	clock.paused = true
	clock.hour = _hours[0]
	var cycle := SunCycle.new()
	cycle.world_environment = light
	add_child(cycle)
	for one in houses:
		add_child(one)
		one.light_by(light, cycle, _player)
	if not is_all:
		for view in house.views:
			if view.of == "hives":
				_put_hives(view)
	# Before anything is drawn.
	_process(0.0)
	if asked["--body"][0] != "human":
		be(asked["--body"][0])


## Gives the player that [param body], one of [constant BODIES].
func be(body: String) -> void:
	_body = body
	var race: String = BODIES[body][0]
	var look := CharacterAppearance.preset(race)
	if BODIES[body][1] >= 0.0:
		var span := CharacterRaces.get_default().slider_range(race, &"height")
		look.set_value(&"height", lerpf(span[0], span[1], BODIES[body][1]))
	_player.set_appearance(look)


## Puts all houses on both sides of a lane along X, their fronts to it, each with room for how wide it is.
func _build_lane() -> void:
	var ids: Array[String] = []
	for file in ResourceLoader.list_directory("res://assets/houses"):
		if file.ends_with(".scn"):
			ids.append(file.get_basename())
	ids.sort()
	var gone := [0.0, 0.0]
	for id in ids:
		var one: House = (load(HOUSE % id) as PackedScene).instantiate()
		one.name = id
		houses.append(one)
		var side := 0 if gone[0] <= gone[1] else 1
		var all := _all_of(one)
		var way := 1.0 if side == 0 else -1.0
		one.rotation.y = 0.0 if side == 0 else PI
		var low := all.position.x if side == 0 else -all.end.x
		one.position = Vector3(gone[side] - low, 0.0, -way * (LANE + all.end.z))
		gone[side] += all.size.x + BETWEEN


## The box round all rooms of [param one].
static func _all_of(one: House) -> AABB:
	return one.rooms.map(func(room: Dictionary) -> AABB: return room.box).reduce(func(sum: AABB, box: AABB) -> AABB: return sum.merge(box))


## Leaves only the house that the player is in or nearest to the probes of its rooms, which are for who stands in them. Godot has room for 64, and stops with a crash when more
## than that are in the world and were drawn; all houses together have more. Each keeps the one that its rooms have their light from, as one sees them through the windows.
func _process(_delta: float) -> void:
	if houses.size() < 2:
		return
	var nearest: House
	var least := INF
	for one in houses:
		var here := one.to_local(_player.global_position)
		var box := _all_of(one)
		var far := here.distance_to(here.clamp(box.position, box.end))
		if far < least:
			least = far
			nearest = one
	if nearest == _nearest:
		return
	_nearest = nearest
	for one in houses:
		for probe: ReflectionProbe in one.find_children("*", "ReflectionProbe", false, false):
			probe.visible = one == nearest or probe.reflection_mask == House.RENDER_LAYER
			# One that is only hidden keeps its place among the 64 from the first time it was drawn: it has to be out of the world.
			RenderingServer.instance_set_scenario(probe.get_instance(), get_world_3d().scenario if probe.visible else RID())


## [where one stands, and the way one looks] for the [param place], a room or a side of the house; [] when there is none.
func _place_of(place: String) -> Array:
	if houses.size() > 1:
		if place == "front":
			return [Vector3(-BEFORE, 0.0, 0.0), Vector3.RIGHT]
		for one in houses:
			if one.name == place:
				var before := one.transform * (_all_of(one).get_center() * Vector3(1, 0, 1))
				return [Vector3(before.x, 0.0, 0.0), -one.basis.z]
		return []
	const SIDES := {"front": Vector3.BACK, "back": Vector3.FORWARD, "left": Vector3.LEFT, "right": Vector3.RIGHT}
	if SIDES.has(place):
		var all := _all_of(house)
		var way: Vector3 = SIDES[place]
		var middle := all.get_center() * Vector3(1, 0, 1)
		return [middle + way * (absf(way.dot(all.size)) / 2.0 + BEFORE), -way]
	var where := place.split_floats(",")
	if place.count(",") == 1 and place.replace(",", "").replace("-", "").replace(".", "").is_valid_int():
		var all := _all_of(house)
		var at := Vector3(where[0], 0.0, where[1])
		var to := at.clamp(all.position, all.end) - at
		return [at, Vector3(to.x, 0.0, to.z).normalized() if to.length() > 0.01 else Vector3.FORWARD]
	for room in house.rooms:
		if room.id == place:
			var box: AABB = room.box
			var stands: Vector3 = room.stands
			return [stands + Vector3.UP * 0.05, Vector3.LEFT if box.size.x > box.size.z else Vector3.FORWARD]
	return []


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if event.keycode == NEXT_HOUR:
		var clock := get_node(^"/root/GameClock")
		clock.hour = _hours[(_hours.find(clock.hour) + 1) % _hours.size()]
	elif event.keycode == NEXT_BODY:
		be(BODIES.keys()[(BODIES.keys().find(_body) + 1) % BODIES.size()])
	elif event.keycode == NEXT_WIND:
		_wind.fixed = Wind.LEVELS.values()[(Wind.LEVELS.values().find(_wind.fixed) + 1) % Wind.LEVELS.size()]
	elif event.keycode == FURNITURE:
		_show_furniture()


## Shows, or hides, a block with its name where each piece of furniture has its place.
func _show_furniture() -> void:
	if _places != null:
		_places.queue_free()
		_places = null
		return
	_places = Node3D.new()
	add_child(_places)
	for one in houses:
		var there := Node3D.new()
		there.transform = one.transform
		_places.add_child(there)
		for room in one.rooms:
			for thing: Dictionary in room.furniture:
				var box: AABB = thing.box
				var block := MeshInstance3D.new()
				var mesh := BoxMesh.new()
				mesh.size = box.size - Vector3.ONE * 0.04
				block.mesh = mesh
				block.position = box.get_center()
				block.transparency = 0.35
				there.add_child(block)
				var label := Label3D.new()
				label.text = "%s: %s" % [room.name, thing.for]
				label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				label.pixel_size = 0.003
				label.position = box.get_center() + Vector3.UP * (box.size.y / 2.0 + 0.2)
				there.add_child(label)


## Thirty hives round who sits on the porch, in the colour of the door.
func _put_hives(view: Dictionary) -> void:
	var paint: Color = (house.get_node(^"Outside") as MeshInstance3D).get_instance_shader_parameter(&"paint")
	var kinds: Array[ArrayMesh] = [_hive(1), _hive(2), _hive(3)]
	var body := StaticBody3D.new()
	body.name = "Hives"
	house.add_child(body)
	var way: Vector3 = view.way
	var middle: Vector3 = view.from * Vector3(1, 0, 1) + way * HIVES_BEFORE
	var rng := RandomNumberGenerator.new()
	rng.seed = HIVES
	for i in HIVES:
		var out := way.rotated(Vector3.UP, lerpf(-PI / 2.0, PI / 2.0, i / (HIVES - 1.0)))
		var hive := MeshInstance3D.new()
		hive.mesh = kinds[i % kinds.size()]
		hive.set_instance_shader_parameter(&"paint", paint.lerp(paint.darkened(0.3), rng.randf()))
		hive.transform = Transform3D(Basis.looking_at(-out, Vector3.UP, true).rotated(Vector3.UP, rng.randf_range(-0.12, 0.12)), middle + out * (HIVES_WIDE + rng.randf_range(-0.2, 0.2)))
		body.add_child(hive)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.5, 1.0, 0.5)
		shape.shape = box
		shape.transform = hive.transform.translated_local(Vector3.UP * 0.5)
		body.add_child(shape)


## A hive of two boxes on four legs, under a board that sheds the rain; it looks along +Z.
static func _hive(seed_number: int) -> ArrayMesh:
	var skin := HouseSkin.new(seed_number)
	var chance := func(most: float) -> float: return skin.rng.randf_range(-most, most)
	for x: float in [-0.19, 0.19]:
		for z: float in [-0.19, 0.19]:
			skin.timber("outside/timber", PackedVector3Array([Vector3(x * 1.1, -0.05, z * 1.1), Vector3(x, 0.25, z)]), 0.055, 0.055, Vector3.BACK)
	for i in 2:
		var turned := Basis(Vector3.UP, chance.call(0.05))
		var foot := 0.24 + 0.28 * i
		# Of boards, two on each side.
		for side in 4:
			var way := turned.rotated(Vector3.UP, side * PI / 2.0)
			for row in 2:
				skin.box("outside/paint", way * Vector3(0.0, 0.0, 0.22) + Vector3.UP * (foot + 0.07 + 0.136 * row), way, Vector3(0.44 + 0.02 * (side % 2), 0.13, 0.025), HouseSkin.SEEN, 0.0, 0)
	skin.box("outside/iron", Vector3(0.0, 0.29, 0.236), Basis.IDENTITY, Vector3(0.16, 0.022, 0.01), HouseSkin.SEEN, 1.0)
	skin.box("outside/boards", Vector3(0.0, 0.27, 0.27), Basis.IDENTITY, Vector3(0.3, 0.02, 0.1), HouseSkin.SEEN)
	for x: float in [-0.145, 0.145]:
		skin.box("outside/boards", Vector3(x, 0.84 - absf(x) * 0.12, 0.02), Basis(Vector3.BACK, -signf(x) * 0.16 + chance.call(0.03)), Vector3(0.32, 0.028, 0.6), HouseSkin.SEEN, 0.0, 2)
	var mesh := ArrayMesh.new()
	for name in skin.surfaces:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, skin.surfaces[name].arrays())
		mesh.surface_set_material(mesh.get_surface_count() - 1, load("res://assets/houses/%s.tres" % name.replace("/", "_")))
	return mesh


func _lay_ground() -> void:
	var material := StandardMaterial3D.new()
	material.albedo_texture = load(GROUND % "albedo")
	material.normal_enabled = true
	material.normal_texture = load(GROUND % "normal")
	material.roughness = 1.0
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE / TILE
	($Ground/Mesh as MeshInstance3D).material_override = material
	var holes: Array[Rect2] = []
	for one in houses:
		for cellar in one.cellars():
			var box := one.transform * cellar
			holes.append(Rect2(box.position.x, box.position.z, box.size.x, box.size.z).grow(DUG))
	if holes.is_empty():
		return
	# Of pieces, with nothing where a cellar is.
	var xs := [-FAR, FAR]
	var zs := [-FAR, FAR]
	for hole in holes:
		xs.append_array([hole.position.x, hole.end.x])
		zs.append_array([hole.position.y, hole.end.y])
	xs.sort()
	zs.sort()
	$Ground/Shape.queue_free()
	$Ground/Mesh.queue_free()
	for i in xs.size() - 1:
		for j in zs.size() - 1:
			var middle := Vector2(xs[i] + xs[i + 1], zs[j] + zs[j + 1]) / 2.0
			if holes.any(func(hole: Rect2) -> bool: return hole.has_point(middle)):
				continue
			var size := Vector3(xs[i + 1] - xs[i], 1.0, zs[j + 1] - zs[j])
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = size
			shape.shape = box
			shape.position = Vector3(middle.x, -0.5, middle.y)
			$Ground.add_child(shape)
			var piece := MeshInstance3D.new()
			var mesh := PlaneMesh.new()
			mesh.size = Vector2(size.x, size.z)
			piece.mesh = mesh
			piece.material_override = material
			piece.position = Vector3(middle.x, 0.0, middle.y)
			$Ground.add_child(piece)
