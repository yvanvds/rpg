extends SceneTree
## Pictures and frame times of everything in the painterly light (#317;
## docs/design/art-direction.md, "The painterly light"), for the owner to judge a change to it:
## the same places before and after. It needs the built world and a GPU, and a user:// of its
## own, because it changes the graphics settings:
##
##     XDG_DATA_HOME=DIR/xdg xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . \
##         -s tools/render_light_review.gd -- --out DIR
##     ... -- --out DIR --only face --time dusk --person dark --settings defaults      # each repeatable
##     ... -- --out DIR --only near --only play --prop anvil_1                         # each repeatable
##     ... -- --out DIR --measure                                                      # the frame times instead
##
## The views of --only:
## - face, side (the ear and the neck), bust and body, of each person of [constant PEOPLE]; moods,
##   every expression of two of them.
## - props, all of the AI pipeline's together; chest, lantern and barrel, close by.
## - near and play: each prop of [constant PROPS] alone, close by, and as far off as the player sees it,
##   beside someone.
## - land: people, trees, bushes and grass on the continent's ground.
## - square, green (a character by an oak and a berry bush) and talk, in the village. talk is what the
##   player sees in a talk, close to two faces, with several NPCs.
##
## It writes <view>_<person or prop>_<time>_<settings>.png.
##
## --measure puts [constant CROWD] people in view, and then the trees, and times a frame of each, as it
## does the village, [constant ROUNDS] times by turns with nothing changed: run it before and after. It also
## says what each prop takes of the graphics memory.

const WALK := "res://scenes/debug/world_walk.tscn"
const VILLAGE := "res://scenes/world/village.tscn"
const BODY := preload("res://scenes/characters/base_body.tscn")
const GENERATED := "res://assets/generated/"
const SIZE := Vector2i(1920, 1080)
const TILE := Vector2i(720, 720)
## On the grassland (x, z).
const PLACE := "334,256"

## The same face with a light, a dark and a green skin, and two others; between them they wear
## leather, iron and brass, and carry steel. Where they stand: (to the right, towards the camera).
const PEOPLE := {
	"light": {"skin": "#ffffff", "eyes": "#4f7a9a", "hair": "hair_crop_side_part", "hair_color": "#6b4a2b",
			"gear": ["leather_jerkin"], "at": Vector2(-1.25, 0.0)},
	"dark": {"skin": "#524944", "eyes": "#3b2a1c", "hair": "hair_short_curls", "hair_color": "#1e1915",
			"gear": ["iron_breastplate", "sword"], "at": Vector2(0.0, -0.35)},
	"green": {"skin": "#8fb87a", "eyes": "#9a7b3c", "hair": "hair_half_up_knot", "hair_color": "#7a3b22",
			"gear": ["leather_jerkin"], "at": Vector2(1.25, 0.0)},
	"elf": {"race": "elf", "skin": "#f0dccb", "eyes": "#4f7a5a", "hair": "hair_wavy_long", "hair_color": "#d8c08e",
			"gear": ["leather_jerkin", "staff"], "at": Vector2(-2.5, -0.5)},
	"dwarf": {"race": "dwarf", "skin": "#e0b89c", "eyes": "#4a3a2a", "hair": "hair_receding_long", "beard": "beard_full",
			"hair_color": "#a8542c", "gear": ["iron_breastplate", "open_helmet", "hammer"], "at": Vector2(2.5, -0.5)},
}
## How far before the player the people stand.
const AHEAD := 4.5
## The AI pipeline's props, in rows, the back one first: beside the people, a row's props this far apart, and
## the rows. What is smaller than SMALL metres, or a weapon, lies on a stand.
const PROPS := [
	["test3d_02/bookshelf_1", "test3d_02/bed_straw_1", "test3d_02/table_tavern_1", "test3d_02/workbench_tinker_1",
			"test3d_02/rock_mossy_1", "test3d_02/barrel_oak_1", "test3d_02/chair_wooden_1"],
	["test3d_02/anvil_1", "test3d_01/chest_ironbound_1", "test3d_02/crate_wooden_1", "test3d_02/mushroom_cluster_1",
			"test3d_01/sword_longsword_1", "test3d_02/axe_battle_1", "test3d_02/staff_wizard_1", "test3d_02/bow_recurve_1"],
	["test3d_01/lantern_brass_1", "test3d_02/clockwork_device_1", "test3d_02/tome_arcane_1", "test3d_02/potion_bottle_1",
			"test3d_02/key_ornate_1", "test3d_02/pistol_flintlock_1", "test3d_02/goggles_brass_1", "test3d_02/gloves_leather_1",
			"test3d_02/boots_leather_1", "test3d_02/hat_wide_brim_1"],
]
const PROPS_AT := Vector3(-24.0, 0.0, 2.0)
const PROPS_APART := [2.1, 1.7, 1.2]
const PROP_ROWS_APART := 2.0
const SMALL := 0.55
const STAND := Vector3(0.0, 0.45, 0.4)
const STAND_COLOR := Color(0.36, 0.34, 0.31)
const TREES_AT := Vector3(20.0, 0.0, -4.0)

## The hour, and whether something keeps the sun off and whether the lantern burns.
const TIMES := {
	"sun": {"hour": 10.0},
	"shade": {"hour": 10.0, "shade": true},
	"dusk": {"hour": 19.1},
	"night": {"hour": 23.0},
	"lamp": {"hour": 23.0, "lamp": true},
}
const LAMP_COLOR := Color(1.0, 0.68, 0.36)
const LAMP_ENERGY := 2.4
const LAMP_REACH := 14.0
## What of its light comes round into the shadows, off the ground and whoever stands there.
const LAMP_SHADOW := 0.8
const FLAME := 1.6
const LANTERN_LAYER := 1 << 1

## Metres from the eyes to the camera, degrees to the person's left, degrees that it sees, and how
## far under the eyes it looks.
const VIEWS := {
	"face": [0.95, 18.0, 19.0, 0.035],
	"side": [0.8, 62.0, 22.0, 0.05],
	"bust": [1.75, -20.0, 26.0, 0.25],
	"body": [4.3, 12.0, 27.0, 0.8],
}
## The same, from the prop's middle: metres, degrees round, degrees it sees, degrees down, its middle.
const PROP_VIEWS := {"chest": [2.1, 12.0, 30.0, 24.0, 0.28], "lantern": [1.15, 8.0, 30.0, 12.0, 0.17],
		"barrel": [2.6, -14.0, 30.0, 18.0, 0.45]}
## Each prop alone: how many times its size off, and at least; degrees round, degrees it sees, degrees down.
const NEAR := [1.9, 0.5, 22.0, 34.0, 20.0]
## As the player sees one he stands before (scenes/player/player.tscn): metres off, its height, degrees.
const PLAY := [4.4, 2.0, 70.0]
const LAND_VIEWS := ["face", "side", "bust", "body", "moods", "chest", "lantern", "barrel", "props", "near", "play", "land"]
const VILLAGE_VIEWS := ["square", "green", "talk"]
const SETTINGS := {
	"defaults": {},
	"sdfgi": {"gi": "sdfgi", "ssao": "medium", "ssil": "high", "ssr": "medium", "volumetric_fog": "medium",
		"contact_shadows": "medium", "screen_aa": "fxaa"},
}
const ROUNDS := 6
const SETTLE := 60
const TIMED := 200
const CROWD := 20

var _out := ""
var _asked := {"--only": [], "--time": [], "--person": [], "--prop": [], "--settings": []}
var _camera: Camera3D
var _clock: Node
var _walk: Node3D
var _village: Village
var _people := {}
var _props := {}
## Name -> what it stands on, for those of [constant PROPS] that lie on a stand.
var _stands := {}
var _shade := MeshInstance3D.new()
var _lamp: OmniLight3D
var _cycle: SunCycle
var _middle := Vector3.ZERO
var _turn := 0.0


class Clock:
	extends Node
	var hour := 12.0


func _init() -> void:
	# What it puts somewhere is there at once, and not a physics step later (#354).
	physics_interpolation = false
	_run.call_deferred()


func _run() -> void:
	var known := {"--only": LAND_VIEWS + VILLAGE_VIEWS, "--time": TIMES.keys(), "--settings": SETTINGS.keys(),
			"--person": PEOPLE.keys(), "--prop": _prop_names()}
	var measure := false
	var args := Array(OS.get_cmdline_user_args())
	while not args.is_empty():
		var option: String = args.pop_front()
		if option == "--measure":
			measure = true
			continue
		var value: String = args.pop_front() if not args.is_empty() else ""
		if option == "--out" and not value.is_empty():
			_out = value
		elif known.has(option) and value in known[option]:
			_asked[option].append(value)
		else:
			_fail("it does not know \"%s %s\"" % [option, value])
			return
	if _out.is_empty() or DisplayServer.get_name() == "headless":
		_fail("give a folder for the pictures: --out DIR" if _out.is_empty() else "it draws, so run it under xvfb-run")
		return
	if OS.get_environment("XDG_DATA_HOME").is_empty():
		_fail("give it a user:// of its own with XDG_DATA_HOME, because it changes the graphics settings")
		return
	for option: String in _asked:
		if _asked[option].is_empty():
			_asked[option] = known[option]
	DirAccess.make_dir_recursive_absolute(_out)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.get_node(^"GameClock").paused = true

	if LAND_VIEWS.any(func(view: String) -> bool: return view in _asked["--only"]):
		if not await _open_land():
			return
		await _each_settings(LAND_VIEWS, measure)
		_walk.free()
		_people.clear()
	if VILLAGE_VIEWS.any(func(view: String) -> bool: return view in _asked["--only"]):
		await _open_village()
		await _each_settings(VILLAGE_VIEWS, measure)
		_village.free()
	quit()


func _each_settings(views: Array, measure: bool) -> void:
	for settings: String in _asked["--settings"]:
		root.get_node(^"GameSettings").reset()
		root.get_node(^"GameSettings").set_values(SETTINGS[settings])
		Engine.max_fps = 0
		if measure:
			await _measure(settings)
			continue
		for view: String in _asked["--only"]:
			if view in views:
				await _take(view, settings)


func _take(view: String, settings: String) -> void:
	var settle := 45 if settings == "sdfgi" else 8
	if view == "moods":
		root.size = TILE
		_set_time("sun")
		for person: String in ["light", "dark"]:
			_look_at_person("face", person)
			for mood: String in CharacterFace.MOODS:
				CharacterFace.of(_people[person]).set_shapes(CharacterFace.mood(mood))
				await _picture([view, mood, person, settings], settle)
			CharacterFace.of(_people[person]).set_shapes({})
		return
	for time: String in _asked["--time"]:
		if _village != null and (TIMES[time].has("shade") or TIMES[time].has("lamp")):
			continue
		_set_time(time)
		if VIEWS.has(view):
			root.size = TILE
			for person: String in _asked["--person"]:
				_look_at_person(view, person)
				await _picture([view, person, time, settings], settle)
			continue
		root.size = TILE if PROP_VIEWS.has(view) or view == "near" else SIZE
		if view in ["near", "play"]:
			for prop: String in _asked["--prop"]:
				_look_at_prop(view, prop)
				await _picture([view, prop, time, settings], settle)
			_show_all_props()
			continue
		if view == "talk":
			for npc: String in ["marta", "brannoc", "elowen"]:
				await _open_talk(npc)
				await _picture([view, npc, time, settings], settle)
				_village.conversation.close()
			_camera.make_current()
			continue
		_look_at(view)
		if _village == null:
			_shade_over(_from_middle(PROPS_AT) if view == "props" else _middle)
		await _picture([view, time, settings], settle)


# --- The continent ----------------------------------------------------------------------


func _open_land() -> bool:
	_walk = load(WALK).instantiate()
	_walk.read_arguments = false
	# The same in every run.
	_walk.wind_strength = Wind.FAIR
	_walk.start = PLACE
	_walk.look = 0.0
	_walk.with_grass = true
	(_walk.get_node(^"%Player") as Player).capture_mouse = false
	root.add_child(_walk)
	if not _walk.problem.is_empty():
		_fail(_walk.problem)
		return false
	(_walk.get_node(^"Ui") as CanvasLayer).hide()
	_walk.player.hud.hide()
	_walk.player.hud.toasts.hide()
	_walk.player.hide()
	_camera = _new_camera(_walk)
	_walk.terrain.set_camera(_camera)
	_walk.grass.set_camera(_camera)
	_turn = Vector3.FORWARD.signed_angle_to(_walk.player.get_facing(), Vector3.UP)
	_middle = _ground(_walk.player.global_position + (Vector3.FORWARD * AHEAD).rotated(Vector3.UP, _turn))
	for person: String in PEOPLE:
		var at: Vector2 = PEOPLE[person].at
		_people[person] = _person(PEOPLE[person], _from_middle(Vector3(at.x, 0.0, at.y)))
	_put("chest", "test3d_01/chest_ironbound_1", Vector3(-3.6, 0.0, 0.9), 28.0)
	_put("barrel", "test3d_02/barrel_oak_1", Vector3(3.6, 0.0, 0.7), 0.0)
	_put("lantern", "test3d_01/lantern_brass_1", Vector3(3.6, 0.0, 0.7), -20.0)
	_props.lantern.position.y += _box(_props.barrel).end.y - 0.01
	for row in PROPS.size():
		for i: int in PROPS[row].size():
			_put_in_row(PROPS[row][i], PROPS_AT + Vector3((i - (PROPS[row].size() - 1) / 2.0) * PROPS_APART[row], 0.0,
					(row - (PROPS.size() - 1) / 2.0) * PROP_ROWS_APART))
	for tree: Array in [["oak", Vector3(-3.5, 0.0, -3.0)], ["oak", Vector3(5.5, 0.0, -9.0)], ["oak", Vector3(-10.0, 0.0, -14.0)],
			["berry_bush", Vector3(1.6, 0.0, -1.0)], ["berry_bush", Vector3(-6.0, 0.0, 0.5)]]:
		var model: Node3D = load("res://assets/trees/%s.scn" % tree[0]).instantiate()
		_walk.add_child(model)
		model.global_position = _from_middle(TREES_AT + tree[1])
	for person: Array in [["light", Vector3(-0.4, 0.0, 0.4)], ["elf", Vector3(3.2, 0.0, 0.3)]]:
		_person(PEOPLE[person[0]], _from_middle(TREES_AT + person[1]))

	# The flame is inside the lantern, whose own body would keep the light in.
	_lamp = OmniLight3D.new()
	_lamp.light_color = LAMP_COLOR
	_lamp.light_energy = LAMP_ENERGY
	_lamp.omni_range = LAMP_REACH
	_lamp.light_size = 0.04
	_lamp.shadow_enabled = true
	_lamp.shadow_blur = 1.5
	_lamp.shadow_opacity = LAMP_SHADOW
	_lamp.shadow_caster_mask = ~LANTERN_LAYER
	_walk.add_child(_lamp)
	_lamp.global_position = _props.lantern.global_position + Vector3.UP * 0.19
	for mesh: MeshInstance3D in _props.lantern.find_children("*", "MeshInstance3D", true, false):
		mesh.layers = LANTERN_LAYER

	# Out of sight, between the sun and everyone.
	var board := BoxMesh.new()
	board.size = Vector3(20.0, 10.0, 0.2)
	_shade.mesh = board
	_shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_walk.add_child(_shade)
	_clock = Clock.new()
	_walk.add_child(_clock)
	_cycle = SunCycle.new()
	_cycle.clock = _clock
	_cycle.world_environment = _walk.find_children("*", "WorldEnvironment", true, false)[0]
	_walk.add_child(_cycle)
	_shade_over(_middle)
	for frame in 90:
		await physics_frame
	for player: AnimationPlayer in _walk.find_children("*", "AnimationPlayer", true, false):
		player.pause()
	_walk.wind.blows = false
	return true


## Puts the board that keeps the sun off between the sun and [param place].
func _shade_over(place: Vector3) -> void:
	_shade.look_at_from_position(place + _cycle.sun_direction(TIMES.shade.hour) * 9.0, place, Vector3.UP)


func _person(described: Dictionary, at: Vector3) -> Node3D:
	var looks := CharacterAppearance.preset(described.get("race", "human"))
	looks.set_color("skin", Color.html(described.skin))
	looks.set_color("eye", Color.html(described.eyes))
	looks.set_color("hair", Color.html(described.hair_color))
	looks.hair = described.hair
	looks.beard = described.get("beard", "")
	var model: Node3D = BODY.instantiate()
	_walk.add_child(model)
	for piece: String in described.gear:
		CharacterGear.wear(model, GearPiece.find(piece))
	looks.bake(model)
	CharacterAnimations.play(CharacterAnimations.find_player(model), &"idle")
	model.global_position = at
	model.rotation.y = _turn
	return model


func _put(id: String, stem: String, at: Vector3, turn: float) -> void:
	var prop := _generated(GENERATED + stem)
	_walk.add_child(prop)
	prop.global_position = _from_middle(at)
	prop.rotation.y = _turn + deg_to_rad(turn)
	_props[id] = prop


static func _prop_names() -> Array:
	var names := []
	for row: Array in PROPS:
		names.append_array(row.map(func(stem: String) -> String: return stem.get_file()))
	return names


func _put_in_row(stem: String, at: Vector3) -> void:
	var id := stem.get_file()
	_put(id, stem, at, 14.0)
	var prop: Node3D = _props[id]
	var box := _box(prop)
	# A weapon's origin is in its middle.
	if box.get_longest_axis_size() >= SMALL and box.position.y > -0.05:
		return
	var stand := MeshInstance3D.new()
	var block := BoxMesh.new()
	block.size = STAND + Vector3.RIGHT * maxf(box.size.x + 0.2, 0.5)
	block.material = StandardMaterial3D.new()
	(block.material as StandardMaterial3D).albedo_color = STAND_COLOR
	stand.mesh = block
	_walk.add_child(stand)
	stand.global_position = prop.global_position + Vector3.UP * STAND.y * 0.5
	stand.rotation.y = _turn
	prop.position.y += STAND.y - box.position.y
	_stands[id] = stand


func _show_all_props() -> void:
	_shade_over(_middle)
	for id: String in _prop_names():
		_props[id].show()
		if _stands.has(id):
			_stands[id].show()
	for person: String in _people:
		_people[person].global_position = _from_middle(Vector3(PEOPLE[person].at.x, 0.0, PEOPLE[person].at.y))


## Only [param id], from close by, or as the player sees it, with someone beside it.
func _look_at_prop(view: String, id: String) -> void:
	for other: String in _prop_names():
		_props[other].visible = other == id
		if _stands.has(other):
			_stands[other].visible = other == id
	var prop: Node3D = _props[id]
	var box := _box(prop)
	var middle := prop.global_transform * box.get_center()
	_shade_over(middle)
	if view == "near":
		var way := Vector3.BACK.rotated(Vector3.RIGHT, deg_to_rad(-NEAR[4])).rotated(Vector3.UP, _turn + deg_to_rad(NEAR[2]))
		_aim(NEAR[3], middle + way * maxf(box.get_longest_axis_size() * NEAR[0], NEAR[1]), middle)
		return
	var side := Vector3(-box.size.x * 0.5 - 0.55, 0.0, 0.1).rotated(Vector3.UP, _turn)
	_people.light.global_position = _ground(prop.global_position + side)
	var from := _ground(prop.global_position + Vector3(-0.2, 0.0, PLAY[0]).rotated(Vector3.UP, _turn)) + Vector3.UP * PLAY[1]
	_aim(PLAY[2], from, middle.lerp(_people.light.global_position + Vector3.UP * 1.1, 0.35))


## A prop of the AI pipeline, as the game would show it: in the material beside it, or else in the
## prop shader with its textures.
static func _generated(stem: String) -> Node3D:
	var prop: Node3D = load(stem + ".glb").instantiate()
	for mesh: MeshInstance3D in prop.find_children("*", "MeshInstance3D", true, false):
		if mesh.name.contains("_LOD") and not mesh.name.ends_with("_LOD0"):
			mesh.free()
		elif not mesh.mesh.surface_get_material(0) is ShaderMaterial:
			var material := ShaderMaterial.new()
			material.shader = load("res://scenes/world/painterly_prop.gdshader")
			material.set_shader_parameter("albedo_texture", load(stem + "_albedo.png"))
			material.set_shader_parameter("normal_texture", load(stem + "_normal.png"))
			material.set_shader_parameter("condition_mask", load(stem + "_condition.png"))
			mesh.material_override = material
	return prop


static func _box(prop: Node3D) -> AABB:
	var box := AABB()
	for mesh: MeshInstance3D in prop.find_children("*", "MeshInstance3D", true, false):
		box = box.merge(mesh.transform * mesh.mesh.get_aabb())
	return box


func _ground(at: Vector3) -> Vector3:
	return GroundHeight.on_ground(_walk.terrain, at)


## [param off]: to the right, up and towards the player.
func _from_middle(off: Vector3) -> Vector3:
	return _ground(_middle + off.rotated(Vector3.UP, _turn))


# --- The village ------------------------------------------------------------------------


func _open_village() -> void:
	root.get_node(^"SaveSystem").root_dir = "user://light_review_saves"
	_clock = root.get_node(^"GameClock")
	_clock.set_time(10.0)
	_village = load(VILLAGE).instantiate()
	var player: Player = _village.get_node(^"%Player")
	player.capture_mouse = false
	root.add_child(_village)
	var provider := FakeAiProvider.new()
	_village.add_child(provider)
	_village.conversation.provider = provider
	player.hud.hide()
	player.hud.toasts.hide()
	while not _village.is_navigation_ready():
		await physics_frame
	for frame in 60:
		await physics_frame
	var looks := CharacterAppearance.preset("human")
	looks.hair = "hair_wavy_long"
	player.set_appearance(looks)
	player.look_toward(Vector3(0.35, 0.0, 1.0))
	for id: String in ["leather_jerkin", "iron_sword"]:
		player.inventory.add(Item.from_data(root.get_node(^"WorldData"), id))
		player.equip(id)
	_middle = player.global_position
	for tree: Array in [["res://assets/trees/oak.scn", Vector3(-3.4, 0.0, -2.6)], ["res://assets/trees/berry_bush.scn", Vector3(1.9, 0.0, -1.2)],
			["res://scenes/world/props/barrel.tscn", Vector3(-1.5, 0.0, -0.6)]]:
		var node: Node3D = load(tree[0]).instantiate()
		_village.add_child(node)
		node.global_position = _village_ground(_middle + tree[1])
	_camera = _new_camera(_village)
	for frame in 10:
		await physics_frame


func _village_ground(spot: Vector3) -> Vector3:
	var ground := _village.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 5.0, spot + Vector3.DOWN * 5.0))
	return ground.get("position", spot)


## A talk on the square, as the player sees it once the camera has come close.
func _open_talk(id: String) -> void:
	var spot := _village.get_place_position("square")
	for other: Npc in _village.npc_spawner.get_npcs():
		other.global_position = spot + Vector3(8.0 + 2.0 * other.get_index(), 0.0, 12.0)
		other._pause_left = INF
	await physics_frame
	var npc: Npc = _village.npc_spawner.get_npc(id)
	npc.global_position = spot
	npc.face(Vector3.BACK)
	npc.state = Npc.State.AT_PLACE
	_village.player.global_position = spot + Vector3(0.0, 0.1, 1.6)
	_village.player.look_toward(Vector3.FORWARD)
	for frame in 5:
		await physics_frame
	(_village.player.get_node(^"%Camera3D") as Camera3D).make_current()
	_village.conversation.open(npc, _village.player)
	for frame in 150:
		await physics_frame


# --- Both ------------------------------------------------------------------------------


func _new_camera(parent: Node) -> Camera3D:
	var camera := Camera3D.new()
	camera.near = 0.05
	camera.far = 30000.0
	parent.add_child(camera)
	camera.make_current()
	return camera


func _set_time(id: String) -> void:
	if _village != null:
		_clock.set_time(TIMES[id].hour)
		return
	_clock.hour = TIMES[id].hour
	_cycle.update()
	_shade.visible = TIMES[id].has("shade")
	_lamp.visible = TIMES[id].has("lamp")
	for mesh: MeshInstance3D in _props.lantern.find_children("*", "MeshInstance3D", true, false):
		mesh.set_instance_shader_parameter(&"burning", FLAME if _lamp.visible else 0.0)


func _look_at_person(view: String, person: String) -> void:
	var seen: Array = VIEWS[view]
	var skeleton := Gaze.skeleton_of(_people[person])
	var eyes := Vector3.ZERO
	for eye: StringName in [&"LeftEye", &"RightEye"]:
		eyes += skeleton.get_bone_global_pose(skeleton.find_bone(eye)).origin / 2.0
	var middle: Vector3 = skeleton.global_transform * eyes + Vector3.DOWN * seen[3]
	_camera.fov = seen[2]
	_camera.look_at_from_position(middle + Vector3.BACK.rotated(Vector3.UP, _turn + deg_to_rad(seen[1])) * seen[0], middle)
	_walk.grass.snap()


func _look_at(view: String) -> void:
	_camera.fov = 50.0
	match view:
		"square":
			var square := _village.get_place_position("square")
			_camera.fov = 70.0
			_camera.look_at_from_position(square + Vector3(9.0, 3.2, 12.0), square + Vector3(-2.0, 1.2, 0.0))
		"green":
			_village.player.global_position = _middle
			_camera.look_at_from_position(_middle + Vector3(0.9, 1.7, 3.0), _middle + Vector3(-0.35, 1.25, 0.0))
		"land":
			_camera.look_at_from_position(_from_middle(TREES_AT + Vector3(0.6, 0.0, 6.0)) + Vector3.UP * 1.7,
					_from_middle(TREES_AT) + Vector3.UP * 1.5)
		"props":
			_camera.look_at_from_position(_from_middle(PROPS_AT + Vector3(0.0, 0.0, 9.5)) + Vector3.UP * 2.8,
					_from_middle(PROPS_AT) + Vector3.UP * 0.5)
		_:
			var seen: Array = PROP_VIEWS[view]
			var middle: Vector3 = _props[view].global_position + Vector3.UP * seen[4]
			var way := Vector3.BACK.rotated(Vector3.RIGHT, deg_to_rad(-seen[3])).rotated(Vector3.UP, _turn + deg_to_rad(seen[1]))
			_camera.fov = seen[2]
			_camera.look_at_from_position(middle + way * seen[0], middle)
	if _village == null:
		_walk.grass.snap()


func _picture(parts: Array, settle: int) -> void:
	for frame in settle:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join("_".join(parts) + ".png"))


## Milliseconds of a frame, for each view.
func _measure(settings: String) -> void:
	root.size = SIZE
	var views := []
	var crowd: Array[Node3D] = []
	_set_time("sun")
	if _village == null:
		for i in CROWD:
			crowd.append(_person(PEOPLE.values()[i % PEOPLE.size()],
					_from_middle(Vector3(0.9 * (i % 7 - 3), 0.0, 0.25 - 1.2 * (i / 7)))))
		for person: Node3D in _people.values():
			person.hide()
		var middle := _from_middle(Vector3(0.0, 0.0, -0.35))
		var back := Vector3.BACK.rotated(Vector3.UP, _turn)
		views = [["crowd", func() -> void: _aim(65.0, middle + back * 4.6 + Vector3.UP * 1.8, middle + Vector3.UP * 0.9)],
				["close", func() -> void: _aim(65.0, middle + back * 2.2 + Vector3.UP * 1.8, middle + Vector3.UP * 0.9)],
				["land", _look_at.bind("land")], ["props", _look_at.bind("props")]]
		if settings == _asked["--settings"][0]:
			_measure_memory()
	else:
		_village.process_mode = Node.PROCESS_MODE_DISABLED
		views = [["square", _look_at.bind("square")], ["green", _look_at.bind("green")]]
	var times := {}
	for round in ROUNDS:
		for view: Array in views:
			view[1].call()
			for frame in 10:
				await process_frame
			times.get_or_add(view[0], []).append(_time())
			if round == 0:
				await _picture(["measured", view[0], settings], 1)
	for view: String in times:
		var parts := []
		for part in 2:
			var all: Array = times[view].map(func(time: Vector2) -> float: return time[part])
			all.sort()
			parts.append("%.2f ms (%.2f to %.2f)" % [(all[ROUNDS / 2 - 1] + all[ROUNDS / 2]) / 2.0, all[0], all[-1]])
		print("%s, %s: %s a frame, GPU %s" % [view, settings, parts[0], parts[1]])
	for model in crowd:
		model.free()
	for person: Node3D in _people.values():
		person.show()
	if _village != null:
		_village.process_mode = Node.PROCESS_MODE_INHERIT


## The graphics memory of each prop: of its textures and its mesh, in megabytes.
func _measure_memory() -> void:
	var total := Vector2.ZERO
	for row: Array in PROPS:
		for stem: String in row:
			var textures := {}
			var triangles := 0
			# What Godot makes of its first surface at import, for farther off.
			var levels := []
			var size := Vector2.ZERO
			for mesh: MeshInstance3D in _props[stem.get_file()].find_children("*", "MeshInstance3D", true, false):
				for surface in mesh.mesh.get_surface_count():
					var data := RenderingServer.mesh_get_surface(mesh.mesh.get_rid(), surface)
					triangles += mesh.mesh.surface_get_array_index_len(surface) / 3
					for part: String in ["vertex_data", "attribute_data", "index_data"]:
						size.y += data.get(part, PackedByteArray()).size()
					var index_bytes := 2 if data.vertex_count <= 65536 else 4
					for lod: Dictionary in data.get("lods", []):
						size.y += lod.index_data.size()
						if surface == 0:
							levels.append(lod.index_data.size() / index_bytes / 3)
					var material: ShaderMaterial = mesh.get_active_material(surface)
					for value: Variant in material.shader.get_shader_uniform_list().map(
							func(uniform: Dictionary) -> Variant: return material.get_shader_parameter(uniform.name)):
						if value is Texture2D:
							textures[value] = true
			for texture: Texture2D in textures:
				size.x += texture.get_image().get_data_size()
			size /= 1e6
			total += size
			print("%s: %d triangles, farther off %s, %.2f MB of textures, %.2f MB of mesh" % [
					stem.get_file(), triangles, levels, size.x, size.y])
	print("all the props: %.1f MB of textures, %.1f MB of mesh" % [total.x, total.y])


func _aim(fov: float, from: Vector3, to: Vector3) -> void:
	_camera.fov = fov
	_camera.look_at_from_position(from, to)
	_walk.grass.snap()


## Milliseconds: (a whole frame, the GPU's part).
func _time() -> Vector2:
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	for frame in SETTLE:
		RenderingServer.force_draw(false, 1.0 / 60.0)
	var gpu := 0.0
	var start := Time.get_ticks_usec()
	for frame in TIMED:
		RenderingServer.force_draw(false, 1.0 / 60.0)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(viewport)
	return Vector2((Time.get_ticks_usec() - start) / 1000.0, gpu) / TIMED


func _fail(why: String) -> void:
	printerr("render_light_review.gd: " + why)
	quit(1)
