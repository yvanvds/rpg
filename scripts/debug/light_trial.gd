extends Node3D
## The trial of a smoother light (#284; docs/design/art-direction.md, "The trial of a smoother
## light"), for the walk on the continent: three people of the base body, each with another skin,
## beside the iron-bound chest and the brass lantern. The owner has not judged it yet, so
## nothing uses it but [code]world_walk.tscn -- --trial light[/code] and
## tools/render_light_trial.gd.
##
## [method set_smooth] goes between the light as it is, on the approved assets, and the trial's:
## smooth, with materials that differ, on the skin textures, chest and lantern of
## tools/blender/build_light_trial.py. It gives meshes other materials and changes none that
## is there, so without the trial everything looks as it did. What a character has set per
## instance (its skin, eye and hair colour, the tints and the zones of its gear) works on both.

## The id for --trial, and the place it is at: as [constant GroundPlaces.PLACES].
const ID := "light"
const PLACE := {"name": "Trial: Smoother Light", "at": [334, 256], "look": 0.0}
const SHADERS := "res://scenes/shaders/light_trial/"
const ASSETS := "res://assets/light_trial/"
const APPROVED := "res://assets/generated/test3d_01/"
const BARREL := "res://assets/generated/test3d_02/barrel_oak_1"
const BODY := preload("res://scenes/characters/base_body.tscn")
const PROP_SHADER := preload("res://scenes/world/painterly_prop.gdshader")

## The same face three times, with a light, a dark and a green skin; between them they wear
## leather, iron and brass, and carry steel.
const PEOPLE := [
	{"name": "light", "skin": "#ffffff", "eyes": "#4f7a9a", "hair": "hair_crop_side_part", "hair_color": "#6b4a2b",
			"gear": ["leather_jerkin"], "at": Vector2(-1.25, 0.0)},
	{"name": "dark", "skin": "#524944", "eyes": "#3b2a1c", "hair": "hair_short_curls", "hair_color": "#1e1915",
			"gear": ["iron_breastplate", "sword"], "at": Vector2(0.0, -0.35)},
	{"name": "green", "skin": "#8fb87a", "eyes": "#9a7b3c", "hair": "hair_half_up_knot", "hair_color": "#7a3b22",
			"gear": ["leather_jerkin"], "at": Vector2(1.25, 0.0)},
]
## How far before the player the people stand, and the props from their middle.
const AHEAD := 4.5
const ASIDE := 1.3
const CHEST_AT := Vector2(-2.35, 0.55)
const LANTERN_AT := Vector2(2.3, 0.6)

## The light to judge it in: the hour, and whether something keeps the sun off and the lamp burns.
const TIMES := {
	"sun": {"name": "Sun", "hour": 10.0},
	"shade": {"name": "Shade", "hour": 10.0, "shade": true},
	"dusk": {"name": "Dusk", "hour": 19.1},
	"night": {"name": "Night", "hour": 23.0},
	"lamp": {"name": "Night, by the lantern", "hour": 23.0, "lamp": true},
}
const LAMP_COLOR := Color(1.0, 0.68, 0.36)
const LAMP_ENERGY := 2.4
const LAMP_REACH := 14.0
const FLAME := 1.6
const LANTERN_LAYER := 1 << 1

## The trial's materials: the uniforms that differ from the shader's own defaults, for each of
## the base body's materials, by file name.
const LOOKS := {
	"body_skin": ["skin", {"ao_strength": 0.6, "reach": Vector3(0.34, 0.12, 0.07), "shadow_warmth": 1.0}],
	"mouth": ["skin", {"roughness": 0.3, "under_skin": 0.0, "ao_strength": 1.0}],
	"underwear": ["gear", {"roughness": Vector4(0.95, 0.95, 0.95, 0.95), "ao_strength": 0.6}],
	"eyes": ["eye", {}],
	"eyebrows": ["cutout", {}],
	"eyelashes": ["cutout", {}],
}
## Gear by its finish: roughness and metal for the primary, secondary and trim tints and for
## the rest.
const FINISHES := {
	"cloth": {"roughness": Vector4(0.66, 0.75, 0.7, 0.75), "metal": Vector4.ZERO},
	"metal": {"roughness": Vector4(0.48, 0.7, 0.35, 0.45), "metal": Vector4(0.62, 0.0, 0.75, 0.62)},
}
const CHEST := {"metal_from": Vector2(0.3, 0.55), "metal_tint": Vector3(1.15, 0.78, 0.85), "metal_most": 0.85}
const LANTERN := {"glass": 1.0, "metal_tint": Vector3(1.55, 1.3, 1.0), "metal_most": 0.8}

## Approved material -> the trial's.
static var _materials := {}

var smooth := false
## A key of [constant TIMES].
var time := ""
## A mood of [constant CharacterFace.MOODS], which everyone has.
var mood := "neutral"
## Name -> model; and the old and the new chest and lantern.
var people := {}
var chest := {}
var lantern := {}
var lamp: OmniLight3D
## The player, who gets the same light, and whether the people look at them.
var player: Player
var watching := true

var _clock := Clock.new()
var _cycle := SunCycle.new()
var _shade := MeshInstance3D.new()
var _mirrored := ReflectionProbe.new()


class Clock:
	extends Node
	var hour := 12.0


## The material of the trial in place of [param approved], or null when it has none for it.
static func material_for(approved: Material) -> Material:
	var old := approved as ShaderMaterial
	if old == null or old.shader == null:
		return null
	if _materials.has(old):
		return _materials[old]
	var made: ShaderMaterial = null
	var id := old.resource_path.get_file().get_basename()
	match old.shader.resource_path.get_file():
		"painterly.gdshader", "painterly_eye.gdshader", "painterly_cutout.gdshader":
			made = _made(LOOKS[id][0], old, LOOKS[id][1])
			if id == "body_skin":
				for part: String in ["albedo", "normal", "roughness"]:
					made.set_shader_parameter(part + "_texture", load(ASSETS + "skin_%s.webp" % part))
		"painterly_gear.gdshader":
			made = _made("gear", old, FINISHES[GearPiece.find(old.resource_name).finish])
		"painterly_hair_strands.gdshader":
			made = _made("hair", old, {})
		"painterly_prop.gdshader":
			# An approved prop without a texture for the light: metal where its
			# condition mask says so, and the rest matt.
			made = _made("prop", old, {"metal_from": Vector2(2.0, 3.0), "matt": Vector2(0.85, 0.85),
					"metal_roughness": Vector2(0.45, 0.45)})
	_materials[old] = made
	return made


## Gives every mesh under [param root] the trial's material, or its own again.
static func dress(root: Node, in_smooth: bool) -> void:
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		for surface in mesh.mesh.get_surface_count():
			mesh.set_surface_override_material(surface, material_for(mesh.mesh.surface_get_material(surface)) if in_smooth else null)


## A material of the trial with [param shader], what [param old] sets of the same name, and
## [param values].
static func _made(shader: String, old: ShaderMaterial, values: Dictionary) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load(SHADERS + shader + ".gdshader")
	for uniform: Dictionary in material.shader.get_shader_uniform_list():
		var value: Variant = old.get_shader_parameter(uniform.name) if old != null else null
		if value != null:
			material.set_shader_parameter(uniform.name, value)
	for id: String in values:
		material.set_shader_parameter(id, values[id])
	return material


## Puts everyone and everything on the ground of [param terrain], [constant AHEAD] metres from
## [param at] the way of [param facing], and a little to the right of there, under the sun and
## the sky of [param environment].
func set_up(terrain: Terrain3D, at: Vector3, facing: Vector3, environment: WorldEnvironment) -> void:
	var turn := Vector3.FORWARD.signed_angle_to(facing, Vector3.UP)
	var middle := GroundHeight.on_ground(terrain, at + (Vector3.FORWARD * AHEAD + Vector3.RIGHT * ASIDE).rotated(Vector3.UP, turn))
	for person: Dictionary in PEOPLE:
		var model := _person(person)
		people[person.name] = model
		model.position = _on(terrain, middle, person.at, turn)
		model.rotation.y = turn
	for part: String in ["chest", "lantern"]:
		var id: String = {"chest": "chest_ironbound_1", "lantern": "lantern_brass_1"}[part]
		var pair := {false: _old_prop(APPROVED + id), true: _new_prop(ASSETS + id, CHEST if part == "chest" else LANTERN)}
		for one: Node3D in pair.values():
			add_child(one)
			one.position = _on(terrain, middle, CHEST_AT if part == "chest" else LANTERN_AT, turn)
			one.rotation.y = turn + deg_to_rad(28.0 if part == "chest" else -20.0)
		if part == "chest":
			chest = pair
		else:
			lantern = pair
	# The lantern stands on a barrel, as high as a table.
	var barrel := _old_prop(BARREL)
	barrel.name = "Barrel"
	add_child(barrel)
	barrel.position = lantern[false].position
	for one: Node3D in lantern.values():
		one.position.y += _box(barrel).end.y - 0.01
	lamp = OmniLight3D.new()
	lamp.light_color = LAMP_COLOR
	lamp.light_energy = LAMP_ENERGY
	lamp.omni_range = LAMP_REACH
	lamp.omni_attenuation = 1.0
	lamp.light_size = 0.04
	lamp.shadow_enabled = true
	lamp.shadow_blur = 1.5
	add_child(lamp)
	lamp.position = lantern[false].position + Vector3.UP * 0.19
	# The flame is inside it, and its own body would keep the light in.
	lamp.shadow_caster_mask = ~LANTERN_LAYER
	for one: Node3D in lantern.values():
		for mesh: MeshInstance3D in one.find_children("*", "MeshInstance3D", true, false):
			mesh.layers = LANTERN_LAYER

	# What metal, eyes and all that is smooth mirror: the ground and the sky here.
	_mirrored.size = Vector3(40.0, 30.0, 40.0)
	_mirrored.origin_offset = Vector3(0.0, 1.2 - 5.0, 0.0)
	_mirrored.max_distance = 200.0
	_mirrored.enable_shadows = true
	add_child(_mirrored)
	_mirrored.position = middle + Vector3.UP * 5.0

	# Out of sight, between the sun and everyone.
	var board := BoxMesh.new()
	board.size = Vector3(14.0, 10.0, 0.2)
	_shade.name = "Shade"
	_shade.mesh = board
	_shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	add_child(_shade)
	add_child(_clock)
	_cycle.clock = _clock
	_cycle.world_environment = environment
	add_child(_cycle)
	var to_sun := _cycle.sun_direction(TIMES.shade.hour)
	_shade.look_at_from_position(middle + to_sun * 9.0, middle, Vector3.UP)
	set_time(TIMES.keys()[0])
	set_smooth(true)


## Gives [param who] a look with hair and a jerkin, and has everyone look at them.
func dress_player(who: Player) -> void:
	player = who
	var looks := CharacterAppearance.preset("human")
	looks.hair = "hair_low_ponytail"
	looks.set_color("hair", Color.html("#b08a55"))
	player.set_appearance(looks)
	CharacterGear.wear(player.get_model(), GearPiece.find("leather_jerkin"))


## The trial's light, or the light as it is.
func set_smooth(on: bool) -> void:
	smooth = on
	for model: Node3D in people.values():
		dress(model, on)
	if player != null:
		dress(player.get_model(), on)
	dress(get_node(^"Barrel"), on)
	for pair: Dictionary in [chest, lantern]:
		pair[on].show()
		pair[not on].hide()


func set_time(id: String) -> void:
	time = id
	_clock.hour = TIMES[id].hour
	_cycle.update()
	_shade.visible = TIMES[id].has("shade")
	lamp.visible = TIMES[id].has("lamp")
	# It looks round once, when it moves.
	_mirrored.origin_offset.x = 0.001 - _mirrored.origin_offset.x
	for mesh: MeshInstance3D in lantern[true].find_children("*", "MeshInstance3D", true, false):
		mesh.set_instance_shader_parameter(&"burning", FLAME if lamp.visible else 0.0)


func set_mood(id: String) -> void:
	mood = id
	for model: Node3D in people.values():
		CharacterFace.of(model).set_shapes(CharacterFace.mood(id))


func next_time() -> void:
	set_time(_after(TIMES.keys(), time))


func next_mood() -> void:
	set_mood(_after(CharacterFace.MOODS.keys(), mood))


## What the walk's window says about it.
func describe() -> String:
	return "%s light   %s   %s" % ["Smooth" if smooth else "Banded", TIMES[time].name, mood.capitalize()]


func _physics_process(_delta: float) -> void:
	if player == null or not watching:
		return
	for model: Node3D in people.values():
		Gaze.of(model).look_at_point(Gaze.eyes_of(player.get_model()))


static func _after(all: Array, one: String) -> String:
	return all[(all.find(one) + 1) % all.size()]


static func _on(terrain: Terrain3D, middle: Vector3, off: Vector2, turn: float) -> Vector3:
	return GroundHeight.on_ground(terrain, middle + Vector3(off.x, 0.0, off.y).rotated(Vector3.UP, turn))


func _person(described: Dictionary) -> Node3D:
	var looks := CharacterAppearance.preset("human")
	looks.set_color("skin", Color.html(described.skin))
	looks.set_color("eye", Color.html(described.eyes))
	looks.set_color("hair", Color.html(described.hair_color))
	looks.hair = described.hair
	var model: Node3D = BODY.instantiate()
	model.name = "Person_" + described.name
	add_child(model)
	for piece: String in described.gear:
		CharacterGear.wear(model, GearPiece.find(piece))
	looks.bake(model)
	CharacterAnimations.play(CharacterAnimations.find_player(model), &"idle")
	return model


## An approved prop of the AI pipeline, in its shader.
static func _old_prop(path: String) -> Node3D:
	var material := ShaderMaterial.new()
	material.shader = PROP_SHADER
	material.set_shader_parameter("albedo_texture", load(path + "_albedo.png"))
	material.set_shader_parameter("normal_texture", load(path + "_normal.png"))
	material.set_shader_parameter("condition_mask", load(path + "_condition.png"))
	return _prop(path, material)


static func _new_prop(path: String, values: Dictionary) -> Node3D:
	var material := _made("prop", null, values)
	for part: String in ["albedo", "normal", "light"]:
		material.set_shader_parameter(part + "_texture", load("%s_%s.webp" % [path, part]))
	return _prop(path, material)


static func _prop(path: String, material: ShaderMaterial) -> Node3D:
	var prop: Node3D = load(path + ".glb").instantiate()
	for mesh: MeshInstance3D in prop.find_children("*", "MeshInstance3D", true, false):
		if mesh.name.contains("_LOD") and not mesh.name.ends_with("_LOD0"):
			mesh.free()
			continue
		# Its own mesh, so that dress() finds this material on it.
		mesh.mesh = mesh.mesh.duplicate()
		for surface in mesh.mesh.get_surface_count():
			mesh.mesh.surface_set_material(surface, material)
	return prop


static func _box(prop: Node3D) -> AABB:
	var box := AABB()
	for mesh: MeshInstance3D in prop.find_children("*", "MeshInstance3D", true, false):
		box = box.merge(mesh.transform * mesh.mesh.get_aabb())
	return box
