class_name WonderField
extends RockField
## The mushrooms, the crystals and the ice of the continent (#419; docs/design/world-building.md, "Mushrooms, crystals and ice"), and what grows and stands in the desert (#415,
## "The Ochre Waste"), which tools/worldgen/build_wonders.py placed by data/world/wonders.json.
##
## They are listed, drawn and solid as the rocks are; the small mushrooms, the flowers and the bushes are not solid, and one walks through them. What glows is seen from farther away than its size would have it,
## and those nearest to the camera light the ground round them at night, a few at a time ([constant LIGHTS]).

const WONDERS := "res://assets/wonders/%s.scn"
## The surface that shines round what glows (tools/generate_wonders.gd) is of a material with this shader.
const HALO := preload("res://scenes/world/halo.gdshader")
## How many times farther away what glows is gone than something else of its size, and never nearer than this, in metres.
const GLOWS_FARTHER := 3.0
const GLOWS_LEAST := 110.0
## How many times farther away than a stone of its size the tall ones of the desert are gone, by how their names begin: they are what one walks towards there (#415).
const SEEN_FARTHER := {"column": 1.7, "organ": 1.6, "coil": 1.6, "date_palm": 1.5, "thorn_tree": 1.7, "glassthorn": 1.7, "dead_tree": 1.7, "mound": 1.7, "bone_ribs": 1.4,
		"garden_fig": 1.7, "garden_pomegranate": 1.7, "garden_sweep": 1.5, "garden_beans": 1.4, "garden_spoons": 2.0, "water_tree": 1.8, "burning_bush": 4.5}
## The kinds of the water trees (#459), but the one that has no tap; and where the water comes out of that tap, for one of size 1, to a hand or two: [method transform_of] has it in the world.
const WATER_TREE := "water_tree_"
const WITHOUT_TAP := "water_tree_wild"
const TAP := Vector3(0.0, 0.8, 1.6)
## The bush that burns, of which there is one.
const BURNING_BUSH := "burning_bush"
## The mushrooms of a hand are gone not nearer than this, in metres, on Medium.
const SMALL_GONE := 55.0
## The player's graphics setting "lod" -> how many lights there are at the most.
const LIGHTS := {"low": 2, "medium": 3, "high": 5, "ultra": 6}
## Metres from the camera up to which one is lit, and over how many of those it fades out.
const LIT_WITHIN := 42.0
const LIT_FADES := 14.0
## Seconds in which a light goes out before it shines somewhere else, and comes up there: or one sees it jump.
const LIT_CHANGES := 0.7
## What glows within so many metres shares one light.
const SITE := 5.0
## How bright the light of one is that shines a metre wide, and how far it reaches: metres, and that many more for each metre of its shine.
const LIGHT_ENERGY := 1.15
const LIGHT_REACH := Vector2(3.4, 2.0)
## Up to which twilight they shine: at dusk they begin.
const LIT_BELOW := 0.75
## Plants stay so many metres away from the middle of a small mushroom, for its size: or one would not see it.
const KEEPS_PLANTS_OFF := 1.15
## Metres round what people keep in the gardens of the desert (#450) in which no grass grows: they walk there. GrassMap knows that every
## 2 m, so with less it would still stand against the beds. The names of those kinds begin so, but not those of the trees.
const TRODDEN := 0.9
const GARDEN := "garden_"
const GARDEN_TREES: Array[String] = ["garden_fig", "garden_pomegranate"]
## The names of the guard trees begin so (#460); and so many metres inside its ring the grass begins, thin and torn.
const GUARD := "guard_tree_"
const RIM := 0.7
## Seconds after which one looks anew which are nearest.
const LOOKS_ANEW := 0.3

## Which trees they were placed between: [method trees_of] of the same world, or they stand in trunks, and brackets hang in the air.
var trees := ""

## The guard trees (#460), which move and so are not listed: each draws itself. The landmarks of the built wonders say of each what it guards.
var guards: Array[GuardTree] = []

## The light of the burning bush, or null where there is none; its [member FireLight.burns] is that of the flames too.
var fire: FireLight

## A site: x, y and z of its light, and the colour, with in its alpha how wide it shines.
var _sites := PackedVector3Array()
var _site_colours := PackedColorArray()
var _site_squares: Dictionary[Vector2i, PackedInt32Array] = {}
var _lights: Array[OmniLight3D] = []
## The site of each light, or -1.
var _lit := PackedInt32Array()
## The site that it goes to when it is out, or -1; and how far it is up, 0 to 1.
var _next := PackedInt32Array()
var _up := PackedFloat32Array()
var _until_look := 0.0


## A guard tree brought a club down at that place in the world.
signal struck(tree: GuardTree, place: Vector3)


func _init() -> void:
	super()
	name = "Wonders"


## Those that are built in the folder [param world], or null if there are none.
static func open(world: String) -> WonderField:
	var field := WonderField.new()
	var facts := field._open(world.path_join("wonders/wonders"))
	if facts.is_empty():
		field.free()
		return null
	field.trees = facts.trees
	return field


## What tells the trees of the folder [param world] from others, or "" without trees.
static func trees_of(world: String) -> String:
	var path := world.path_join("trees/trees.json")
	return FileAccess.get_md5(path) if FileAccess.file_exists(path) else ""


## The colour in which the kind with that [param mesh] glows and how many metres that shines, and how high above its origin; or an empty array when it doesn't.
static func glow_of(mesh: Mesh) -> Array:
	for surface in mesh.get_surface_count():
		var material := mesh.surface_get_material(surface) as ShaderMaterial
		if material != null and material.shader == HALO:
			var colour: Color = material.get_shader_parameter(&"colour")
			colour.a = material.get_shader_parameter(&"reach")
			return [colour, (mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX] as PackedVector3Array)[0].y]
	return []


## The numbers of the pieces of the kind [param id] within [param reach] metres of [param place]: to drink at a tap, or to talk to a bush.
func of_kind(id: String, place: Vector3, reach: float) -> PackedInt32Array:
	return PackedInt32Array(Array(near(place, reach)).filter(func(piece: int) -> bool: return kind_of(piece) == id))


## The number of the bush that burns, or -1 where there is none.
func burning_bush() -> int:
	var kind := _kinds.find(BURNING_BUSH)
	return _ranges[kind].x if kind >= 0 else -1


## The numbers of the water trees with a tap whose tap is within [param reach] metres of [param place].
func taps_near(place: Vector3, reach: float) -> PackedInt32Array:
	return PackedInt32Array(Array(near(place, reach + 2.0 * TAP.z)).filter(func(piece: int) -> bool:
		return kind_of(piece).begins_with(WATER_TREE) and kind_of(piece) != WITHOUT_TAP and place.distance_to(transform_of(piece) * TAP) < reach))


## How many lights shine now.
func lit() -> int:
	return _lights.reduce(func(sum: int, light: OmniLight3D) -> int: return sum + int(light.visible), 0)


func _scene_of(id: String) -> String:
	return WONDERS % id


func _load() -> void:
	if not _levels.is_empty():
		return
	super()
	for kind in _kinds.size():
		if _kinds[kind].begins_with(GUARD):
			_plant_guards(kind)
			continue
		var glow := glow_of(_levels[kind][0])
		if glow.is_empty():
			continue
		if _kinds[kind] == BURNING_BUSH:
			# It has a light of its own.
			fire = FireLight.of(_levels[kind][0], transform_of(_ranges[kind].x))
			add_child(fire)
			continue
		for piece in range(_ranges[kind].x, _ranges[kind].x + _ranges[kind].y):
			var lies := transform_of(piece)
			var at := lies * (Vector3.UP * (glow[1] as float))
			var wide: float = glow[0].a * _pieces[piece * NUMBERS + 3]
			# A bracket shines away from its trunk.
			_add_to_site(at + lies.basis.z.normalized() * (0.5 if _kinds[kind].begins_with("bracket") else 0.0), Color(glow[0], wide))


## Has the guard trees of that kind stand there and move.
func _plant_guards(kind: int) -> void:
	for piece in range(_ranges[kind].x, _ranges[kind].x + _ranges[kind].y):
		var tree := GuardTree.of(load(_scene_of(_kinds[kind])), transform_of(piece))
		for landmark: Dictionary in landmarks:
			if landmark.kind == _kinds[kind] and Vector2(landmark.at[0], landmark.at[1]).distance_to(Vector2(tree.position.x, tree.position.z)) < 1.0:
				tree.title = landmark.id
		tree.walker = walker
		tree.camera = _camera
		tree.quality = quality
		tree.ground = func(place: Vector3) -> float: return GroundHeight.at(terrain, place, NAN) if is_instance_valid(terrain) else NAN
		tree.struck.connect(struck.emit)
		add_child(tree)
		guards.append(tree)


## Adds a shine at that place to the site that is there, or makes one.
func _add_to_site(at: Vector3, colour: Color) -> void:
	var square := Vector2i((Vector2(at.x, at.z) / LIT_WITHIN).floor())
	var near_by: PackedInt32Array = _site_squares.get(square, PackedInt32Array())
	for site in near_by:
		var has := _site_colours[site]
		if _sites[site].distance_to(at) < SITE and absf(has.h - colour.h) < 0.08:
			# In the middle of them, and brighter for each.
			var share := colour.a / (has.a + colour.a)
			_sites[site] = _sites[site].lerp(at, share)
			_site_colours[site].a = sqrt(has.a * has.a + colour.a * colour.a)
			return
	_sites.append(at)
	_site_colours.append(colour)
	near_by.append(_sites.size() - 1)
	_site_squares[square] = near_by


func _gone(kind: int) -> float:
	var gone := super(kind)
	for begins: String in SEEN_FARTHER:
		if _kinds[kind].begins_with(begins):
			gone *= SEEN_FARTHER[begins]
	gone = maxf(gone, SMALL_GONE)
	return maxf(gone * GLOWS_FARTHER, GLOWS_LEAST) if not glow_of(_levels[kind][0]).is_empty() else gone


## On every setting all of them: a ring with gaps is none. But not the guard trees, which draw themselves.
func _share(kind: int) -> float:
	return 0.0 if _kinds[kind].begins_with(GUARD) else 1.0


func _set_quality() -> void:
	super()
	for tree in guards:
		tree.quality = quality


func begin_for(camera: Camera3D, sun: DirectionalLight3D, who: Node3D) -> void:
	super(camera, sun, who)
	for tree in guards:
		tree.walker = who
		tree.camera = camera


func set_camera(camera: Camera3D) -> void:
	super(camera)
	for tree in guards:
		tree.camera = camera


func _process(delta: float) -> void:
	super(delta)
	_until_look -= delta
	if not is_instance_valid(_camera) or not _camera.is_inside_tree():
		return
	var night := 1.0 - smoothstep(0.0, LIT_BELOW, SunCycle.shown_twilight)
	if _until_look <= 0.0:
		_until_look = LOOKS_ANEW
		_look(_camera.global_position if night > 0.0 else Vector3.INF)
	for i in _lights.size():
		if _lit[i] != _next[i] and _up[i] <= 0.0:
			_shine_at(i, _next[i])
		_up[i] = move_toward(_up[i], 1.0 if _lit[i] == _next[i] else 0.0, delta / LIT_CHANGES)
		if _lit[i] < 0:
			continue
		var away := _sites[_lit[i]].distance_to(_camera.global_position)
		var wide := _site_colours[_lit[i]].a
		_lights[i].light_energy = LIGHT_ENERGY * minf(sqrt(wide), 2.2) * night * (1.0 - smoothstep(LIT_WITHIN - LIT_FADES, LIT_WITHIN, away)) * _up[i]
		_lights[i].visible = _lights[i].light_energy > 0.004


## Has the lights go to the sites nearest to [param eye]: each keeps the one that it has as long as that is among them.
func _look(eye: Vector3) -> void:
	var wanted: Array = []
	if eye.is_finite():
		var middle := Vector2i((Vector2(eye.x, eye.z) / LIT_WITHIN).floor())
		for row in range(-1, 2):
			for column in range(-1, 2):
				for site in _site_squares.get(middle + Vector2i(column, row), PackedInt32Array()):
					var away := _sites[site].distance_to(eye)
					if away < LIT_WITHIN:
						wanted.append([away, site])
	wanted.sort()
	var chosen := wanted.slice(0, LIGHTS[quality]).map(func(one: Array) -> int: return one[1])
	while _lights.size() < LIGHTS[quality]:
		var light := OmniLight3D.new()
		light.shadow_enabled = false
		light.light_specular = 0.3
		light.omni_attenuation = 1.3
		light.visible = false
		add_child(light)
		_lights.append(light)
		_lit.append(-1)
		_next.append(-1)
		_up.append(0.0)
	for i in _lights.size():
		if _next[i] in chosen:
			chosen.erase(_next[i])
		else:
			_next[i] = -1
	for i in _lights.size():
		if _next[i] < 0 and not chosen.is_empty():
			_next[i] = chosen.pop_front()


func _shine_at(light: int, site: int) -> void:
	_lit[light] = site
	if site < 0:
		_lights[light].visible = false
		return
	var colour := _site_colours[site]
	_lights[light].position = _sites[site] + Vector3.UP * 0.25
	_lights[light].light_color = Color(colour, 1.0)
	_lights[light].omni_range = LIGHT_REACH.x + LIGHT_REACH.y * minf(colour.a, 5.0)


## As [method FallenField.lying_in], and round the small mushrooms too.
func lying_in(area: Rect2) -> Array[PackedVector2Array]:
	var found := super(area)
	for piece in near(Vector3(area.get_center().x, 0.0, area.get_center().y), area.size.length() / 2.0):
		var kind := _number_of_kind(piece)
		if _shapes[kind].is_empty() and not _kinds[kind].begins_with("bracket"):
			var at := Vector2(_pieces[piece * NUMBERS], _pieces[piece * NUMBERS + 2])
			found.append(PackedVector2Array([at, at, Vector2(KEEPS_PLANTS_OFF * _reaches[kind] * _pieces[piece * NUMBERS + 3], 0.0)]))
	return found


## Where people walk and no grass grows, in [param area]: round what is kept in a garden, and in the ring that a guard tree beats bare. As [method FallenField.lying_in] has it.
func trodden_in(area: Rect2) -> Array[PackedVector2Array]:
	_load()
	var found: Array[PackedVector2Array] = []
	for piece in _reaching(Vector3(area.get_center().x, 0.0, area.get_center().y), area.size.length() / 2.0):
		var kind := _number_of_kind(piece)
		if _kinds[kind].begins_with(GUARD):
			var at := Vector2(_pieces[piece * NUMBERS], _pieces[piece * NUMBERS + 2])
			for tree in guards:
				if Vector2(tree.position.x, tree.position.z).distance_to(at) < 0.1:
					found.append(PackedVector2Array([at, at, Vector2(tree.reach - RIM, 0.0)]))
			continue
		if not _kinds[kind].begins_with(GARDEN) or _kinds[kind] in GARDEN_TREES:
			continue
		var line := _line_of(piece)
		line[2].x += TRODDEN
		found.append(line)
	return found
