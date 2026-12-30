extends Node3D
## A look at trees, rocks, plants and other things of nature on a bare piece of ground, by day and at night, with the game's own light, wind and player (#483;
## docs/design/trees-and-foliage.md, "To look at one by day and at night"). It needs no built world.
##
##     godot scenes/debug/asset_look.tscn -- --show striderwood                                 # an id: of a tree, a rock, a plant, a mushroom, dead wood, what stands on a field
##     godot scenes/debug/asset_look.tscn -- --show dewlight --show glowcap_a --hour 23         # some beside each other, at night
##     godot scenes/debug/asset_look.tscn -- --show oak_broad --palette elderwood --ground moss # with the leaves of a forest, on another ground
##     godot scenes/debug/asset_look.tscn -- --show umbrella_tree_a --rain 1                    # as it is in the rain
##     xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . scenes/debug/asset_look.tscn -- --show dewlight --hour 14 --hour 23 --out DIR   # pictures
##
## H goes on to the next hour, V to the next wind, and R begins and ends the rain that an umbrella tree (#463) and a weathervane thistle (#465) feel; none is seen to fall. A signpost tree has some [constant NAMES]. With --out it writes <DIR>/<hour>.jpg for each hour given, or for all of [constant HOURS], and ends.

const BuiltRegions := preload("res://tools/worldgen/built_regions.gd")
const USAGE := "-- --show ID [--show ID]... [--palette ID] [--ground NAME] [--wind LEVEL] [--rain 0|1] [--hour HOUR]... [--out DIR]"
## Where the things are, each a scene or, of the plants, a mesh.
const FOLDERS: Array[String] = ["res://assets/trees/%s.scn", "res://assets/rocks/%s.scn", "res://assets/wonders/%s.scn", "res://assets/fallen/%s.scn", "res://assets/bridges/%s.scn", "res://assets/plants/%s.res", "res://assets/farm/%s.scn"]
const GROUND := "res://assets/ground/%s_%s.webp"
const HOURS: Array[float] = [14.0, 19.5, 23.0]
const NEXT_HOUR := KEY_H
const NEXT_WIND := KEY_V
const RAINS := KEY_R
## What a signpost tree says here, and where it points.
const NAMES: Array[Dictionary] = [{"says": "Lapwing Green", "points": 75.0}, {"says": "Mossbrook", "points": 285.0}, {"says": "Barleymoot", "points": 120.0}, {"says": "Reedby", "points": 20.0}]
## What is cut into a label of the Nearly Garden (#466).
const PLATES: Array[String] = ["Lamp Tree, first try.\nIt shines. ~H.\nAt NOON. ~O.", "The other plate"]
## Metres from one thing to the next, and from the player to the nearest; and how far to the side of the player something low stands: or one doesn't see it.
const APART := 1.5
const NEAREST := 2.0
const LOW := 2.0
const ASIDE := 0.7
## A thing stands so many times farther than it is high, and than it is to the side: or it is not all in view.
const FARTHER := 2.0
const FARTHER_ASIDE := 0.7
## So many of a plant grow in a patch, in metres.
const PATCH := 24
const PATCH_WIDE := 1.2
const TILE := 3.0  # Metres that the texture of the ground is wide.
const SETTLES := 60  # Frames before a picture: the player stands, and the light is as it stays.

## What it is started with, as USAGE has it.
var arguments := OS.get_cmdline_user_args()
## What there is to see: the id of each, and its node.
var shown: Dictionary[String, Node3D] = {}
## What is wrong with the arguments, or "".
var problem := ""

var _hours: Array[float] = []
var _out := ""
var _lights: Dictionary[OmniLight3D, Vector2] = {}  # Of each how strong it is, and whether it is out by day.
var _lamps: Array[OmniLight3D] = []  # Those of them that come on as a lamp tree does (#458).
var _wind: Wind
var _rain := 0.0

@onready var _player: CharacterBody3D = $Player


func _ready() -> void:
	var asked := {"--show": [], "--hour": [], "--palette": [""], "--ground": ["soil_turf"], "--wind": ["breeze"], "--rain": ["0"], "--out": [""]}
	for i in range(0, arguments.size(), 2):
		var is_last := i + 1 >= arguments.size()
		if is_last or not asked.has(arguments[i]) or arguments[i] == "--hour" and not arguments[i + 1].is_valid_float():
			problem = "it does not know %s" % " ".join(arguments.slice(i, i + 2))
		elif arguments[i] in ["--show", "--hour"]:
			asked[arguments[i]].append(arguments[i + 1])
		else:
			asked[arguments[i]] = [arguments[i + 1]]
	if problem.is_empty():
		_rain = asked["--rain"][0].to_float()
		show_things(asked["--show"], asked["--palette"][0], asked["--ground"][0])
	if not Wind.LEVELS.has(asked["--wind"][0]):
		problem = "there is no wind %s" % asked["--wind"][0]
	if not problem.is_empty():
		printerr("asset_look.gd: %s; usage: %s" % [problem, USAGE])
		if get_tree().current_scene == self:
			get_tree().quit(2)
		return
	_hours.assign(asked["--hour"].map(func(hour: String) -> float: return fposmod(hour.to_float(), 24.0)) if not asked["--hour"].is_empty() else HOURS)
	_out = asked["--out"][0]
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
	_player.look_toward(Vector3.FORWARD)
	if not _out.is_empty():
		_take_pictures.call_deferred()


## Puts the things with those [param ids] in a row before the player, the leaves of the trees in the colours of that [param palette], on that [param ground]; [member problem] says what is not there.
func show_things(ids: Array, palette := "", ground := "soil_turf") -> void:
	if ids.is_empty():
		problem = "nothing to --show"
	if not ResourceLoader.exists(GROUND % [ground, "albedo"]):
		problem = "there is no ground %s" % ground
	if not palette.is_empty() and LeafPalette.named(palette) == null:
		problem = "there is no palette %s" % palette
	for id: String in ids:
		if FOLDERS.all(func(folder: String) -> bool: return not ResourceLoader.exists(folder % id)):
			problem = "there is no %s in assets/" % id
	if not problem.is_empty():
		return
	_lay_ground(ground)
	var boxes: Array[AABB] = []
	for id: String in ids:
		shown[id] = _make(id)
		boxes.append(_box_of(shown[id]))
	var at: float = -boxes.reduce(func(sum: float, box: AABB) -> float: return sum + box.size.x + APART, -APART) / 2.0
	for i in shown.size():
		var thing: Node3D = shown.values()[i]
		if boxes[i].end.y < LOW and at < ASIDE and at + boxes[i].size.x > -ASIDE:
			at = ASIDE
		var middle := at + boxes[i].size.x / 2.0
		thing.position = Vector3(at - boxes[i].position.x, 0.0,
				-maxf(maxf(NEAREST + boxes[i].end.z, FARTHER * boxes[i].end.y), FARTHER_ASIDE * (absf(middle) + boxes[i].size.x / 2.0)))
		at += boxes[i].size.x + APART
		if thing is ProceduralTree:
			thing.leaf_palette = palette
		add_child(thing)
		_light(thing)


func _process(_delta: float) -> void:
	for light in _lights:
		light.light_energy = _lights[light].x * (LampGlow.lit((light.get_parent() as Node3D).position, SunCycle.shown_twilight) if light in _lamps else 1.0 - SunCycle.shown_twilight * _lights[light].y)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if event.keycode == NEXT_HOUR:
		var clock := get_node(^"/root/GameClock")
		clock.hour = _hours[(_hours.find(clock.hour) + 1) % _hours.size()]
	elif event.keycode == NEXT_WIND:
		_wind.fixed = Wind.LEVELS.values()[(Wind.LEVELS.values().find(_wind.fixed) + 1) % Wind.LEVELS.size()]
	elif event.keycode == RAINS:
		_rain = 1.0 - _rain
		for tree in shown.values():
			if tree is UmbrellaTree:
				tree.rains = _rain
			elif tree is WindThistle:
				tree.feels = _rain


func _make(id: String) -> Node3D:
	var path: String = FOLDERS.filter(func(folder: String) -> bool: return ResourceLoader.exists(folder % id))[0] % id
	var found := load(path)
	if found is PackedScene:
		var by_road: Node3D = SignTree.of(id, Transform3D.IDENTITY, NAMES)
		if by_road == null:
			by_road = UmbrellaTree.of(id)
		if by_road != null:
			if by_road is UmbrellaTree:
				by_road.rains = _rain
				by_road.camera = _player.get_node(^"%Camera3D")
			return by_road
		var resting := RestPlant.of(id)
		if resting != null:
			_begin_resting(resting)
			return resting
		var guard := GuardTree.of(found)
		if guard == null:
			return found.instantiate()
		# It wakes, as in the world, when the player comes near.
		guard.walker = _player
		guard.camera = _player.get_node(^"%Camera3D")
		return guard
	# A plant is a mesh, and never alone; PlantField tells its shader how much of it there is, here all.
	var plants := MultiMesh.new()
	plants.transform_format = MultiMesh.TRANSFORM_3D
	plants.use_custom_data = true
	plants.mesh = found
	plants.instance_count = PATCH
	for i in PATCH:
		var away := Vector3(PATCH_WIDE * sqrt((i + 0.5) / PATCH), 0, 0).rotated(Vector3.UP, 2.4 * i)
		plants.set_instance_transform(i, Transform3D(Basis(Vector3.UP, 1.7 * i), away))
		var grown := plants.get_instance_custom_data(i)
		grown.r = 0.0
		grown.g = 1.0
		grown.b = fposmod(0.618 * i, 1.0)
		grown.a = 0.0
		plants.set_instance_custom_data(i, grown)
	var patch := MultiMeshInstance3D.new()
	patch.multimesh = plants
	var root := Node3D.new()
	root.add_child(patch)
	return root


func _begin_resting(plant: RestPlant) -> void:
	plant.camera = _player.get_node(^"%Camera3D")
	if plant is WindThistle:
		(plant as WindThistle).feels = _rain
	elif plant is BedBush:
		(plant as BedBush).walker = _player
	elif plant is BrassLabel:
		(plant as BrassLabel).say(PLATES)


static func _box_of(thing: Node3D) -> AABB:
	var box := AABB()
	for mesh: GeometryInstance3D in thing.find_children("*", "GeometryInstance3D", true, false):
		if mesh.get_parent().name == &"Steam":
			continue
		var own := mesh.transform * mesh.get_aabb()
		box = own if box.size == Vector3.ZERO else box.merge(own)
	return box


## Gives what glows the light that it throws in the world, as [EmberLights] and [WonderField] do.
func _light(thing: Node3D) -> void:
	var meshes := thing.find_children("*", "MeshInstance3D", true, false)
	# The lamp that shines by day brings its own (#466).
	if meshes.is_empty() or thing is DayLamp:
		return
	var mesh := (meshes[0] as MeshInstance3D).mesh
	var fire := FireLight.of(mesh)
	if fire != null:
		thing.add_child(fire)
		return
	var light := OmniLight3D.new()
	light.omni_attenuation = 1.3
	var glow := TreeField.glow_of(mesh)
	var shine := WonderField.glow_of(mesh)
	var knot := LampGlow.knot_of(mesh)
	if glow.x + glow.y + glow.z >= EmberLights.LEAST:
		var color := glow / glow[glow.max_axis_index()]
		var how := EmberLights.OF_MOSS if TreeField.is_mossy(mesh) else EmberLights.OF_DROPS if TreeField.has_drops(mesh) else Vector3(EmberLights.HIGH, EmberLights.REACH, EmberLights.STRENGTH)
		light.light_color.r = color.x
		light.light_color.g = color.y
		light.light_color.b = color.z
		light.light_color = light.light_color.linear_to_srgb()
		light.position = Vector3.UP * how.x
		light.omni_range = how.y
		_lights[light] = Vector2(how.z, float(TreeField.is_mossy(mesh) or TreeField.has_drops(mesh)))
		if knot.is_finite():
			light.position = knot
			light.omni_range = EmberLights.OF_LAMPS.x
			_lights[light] = Vector2(EmberLights.OF_LAMPS.y, 1.0)
			_lamps.append(light)
			thing.add_child(LampGlow.of([knot], [1.0]))
	elif not shine.is_empty():
		light.light_color = shine[0]
		light.light_color.a = 1.0
		light.position = Vector3.UP * (shine[1] as float)
		light.omni_range = WonderField.LIGHT_REACH.x + WonderField.LIGHT_REACH.y * shine[0].a
		_lights[light] = Vector2(WonderField.LIGHT_ENERGY * minf(sqrt(shine[0].a), 2.2), 1.0)
	else:
		light.free()
		return
	thing.add_child(light)


func _lay_ground(ground: String) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_texture = load(GROUND % [ground, "albedo"])
	material.normal_enabled = true
	material.normal_texture = load(GROUND % [ground, "normal"])
	material.roughness = 1.0
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE / TILE
	($Ground/Mesh as MeshInstance3D).material_override = material


func _take_pictures() -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	for hour in _hours:
		get_node(^"/root/GameClock").hour = hour
		for frame in SETTLES:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var path := _out.path_join("%s.jpg" % str(hour).replace(".0", ""))
		get_viewport().get_texture().get_image().save_jpg(path, 0.9)
		print("asset_look.gd: ", path)
	get_tree().quit()
