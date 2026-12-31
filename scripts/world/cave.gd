class_name Cave
extends Node3D
## One cave in the world ([Caves]): the rock of its [CaveShape], solid, with lamps, and the light that
## what stands in it gets.
##
## Light: a [ReflectionProbe] in each part of the way and in each chamber gives what stands there the daylight that comes so far
## in, in place of the light of the sky, or of SDFGI. The rock is on a render layer of its own, for which one probe has all of
## the light from outside: it takes its share of that vertex by vertex, as the shape says (cave_rock.gdshader).

const ROCK := preload("res://scenes/world/cave_rock_material.tres")
## Its light goes out from 90 to 120 m from the eye, where it can't be seen from outside any more: a light with shadows costs from however far away (#522). It has
## its shadows till it is out, or it would shine through the rock.
const LAMP := preload("res://scenes/world/cave_lamp.tscn")
## The render layer of the rock.
const RENDER_LAYER := 1 << 18
## Metres of the way for each probe, how far one goes over into the next, and how far they reach into the rock.
const ROOM := 5.0
const ROOM_BLEND := 1.6
## What one sees by where there is no light at all.
const LEAST_LIGHT := Color(0.15, 0.16, 0.18)
## How much of the colour of the light from outside is gone inside.
const GREYER := 0.6
## From so many metres the ground is whole, and what is dark in the mouth is painted before it.
const FAR := 170.0
## How bright the light of a cluster of crystals is, at size 1.
const CRYSTAL_LIGHT := 1.1

var shape: CaveShape
var data: Dictionary
## Probe -> its share of daylight.
var _rooms: Dictionary[ReflectionProbe, float] = {}
var _on_rock: ReflectionProbe


func _init(of: CaveShape, from: Dictionary) -> void:
	shape = of
	data = from
	name = data.id
	transform = shape.place


func _ready() -> void:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, shape.arrays)
	mesh.surface_set_material(0, ROCK)
	var rock := MeshInstance3D.new()
	rock.name = "Rock"
	rock.mesh = mesh
	rock.layers = RENDER_LAYER
	add_child(rock)
	var body := StaticBody3D.new()
	body.name = "Body"
	var solid := CollisionShape3D.new()
	solid.shape = mesh.create_trimesh_shape()
	body.add_child(solid)
	add_child(body)
	_add_rooms()
	var bounds := mesh.get_aabb().grow(ROOM_BLEND + 0.5)
	_on_rock = _add_probe(bounds.get_center(), bounds.size, RENDER_LAYER)
	_add_far_mouth()
	for at: Array in data.get("lamps", []):
		var lamp: Node3D = LAMP.instantiate()
		lamp.position = Vector3(at[1], shape.section_at(at[1], -at[0]).floor, -at[0])
		var light: OmniLight3D = lamp.get_node(^"Light")
		light.light_energy *= at[2]
		ListShadows.leave_out(light)
		add_child(lamp)
	for at: Array in data.get("crystals", []):
		_add_crystal(at)


## Gives the rock and the rooms their share of [param light], that from all round outside.
func light_rooms(light: Color) -> void:
	# What comes in is as much from the ground before the mouth as from the sky: less blue.
	var grey := light.get_luminance()
	light = light.lerp(Color(grey, grey, grey), GREYER)
	_on_rock.ambient_color = light
	for probe in _rooms:
		var color := (light.srgb_to_linear() * _rooms[probe] + LEAST_LIGHT.srgb_to_linear()).linear_to_srgb()
		color.a = 1.0
		if probe.ambient_color != color:
			probe.ambient_color = color


func _add_rooms() -> void:
	for room in shape.rooms(ROOM):
		if room[3] > 0.6:
			continue  # Too near the hill's own ground, and as light as outside.
		var probe := _add_probe(room[0] + Vector3.UP * room[1].y / 2.0, room[1] + Vector3.ONE * 2.0 * ROOM_BLEND,
				~(RENDER_LAYER | WaterLevel.RENDER_LAYER) & 0xFFFFF)
		probe.rotation.y = room[2]
		_rooms[probe] = room[3]


## A probe with nothing in it: no light comes from there but the ambient.
func _add_probe(at: Vector3, size: Vector3, layers: int) -> ReflectionProbe:
	var probe := ReflectionProbe.new()
	probe.position = at
	probe.size = size
	probe.blend_distance = ROOM_BLEND
	probe.interior = true
	probe.cull_mask = 0
	probe.reflection_mask = layers
	probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	add_child(probe)
	return probe


## Has a cluster of crystals grow on the floor (#419): [param at] is how many metres ahead and to the right, the id of an asset of [WonderField], its size, and how it is turned, in degrees.
## Their light is there by day too.
func _add_crystal(at: Array) -> void:
	var crystal: Node3D = (load(WonderField.WONDERS % at[2]) as PackedScene).instantiate()
	crystal.name = "Crystal"
	crystal.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(at[4])).scaled(Vector3.ONE * at[3]), Vector3(at[1], shape.section_at(at[1], -at[0]).floor, -at[0]))
	add_child(crystal, true)
	var glow := WonderField.glow_of(TreeField.meshes_of(crystal)[0])
	for part: MeshInstance3D in crystal.find_children("*", "MeshInstance3D", false, false):
		part.layers = RENDER_LAYER
		part.set_instance_shader_parameter(&"in_the_dark", 1.0)
	var light := OmniLight3D.new()
	light.light_color = Color(glow[0], 1.0)
	light.light_energy = CRYSTAL_LIGHT * at[3]
	light.omni_range = 7.0 * at[3]
	light.position = Vector3.UP * (glow[1] + 0.3)
	crystal.add_child(light)


## From afar the ground has no hole: it would show in the mouth.
func _add_far_mouth() -> void:
	var mouth := shape.mouth()
	var dark := MeshInstance3D.new()
	dark.name = "FarMouth"
	var quad := QuadMesh.new()
	quad.size = Vector2(mouth[1].x * 2.0, mouth[1].y)
	var black := StandardMaterial3D.new()
	black.albedo_color = Color(0.02, 0.02, 0.025)
	black.roughness = 1.0
	black.metallic_specular = 0.0
	quad.material = black
	dark.mesh = quad
	dark.position = mouth[0] + Vector3.UP * mouth[1].y / 2.0
	dark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dark.visibility_range_begin = FAR
	add_child(dark)
