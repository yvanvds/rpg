class_name ListShadows
extends RefCounted
## What of all that grows and lies in the world throws a shadow in the light of a lamp or a fire (#524; docs/design/world-building.md, "The shadows of lamps and fires").
##
## The trees, the rocks and the plants are drawn in lists ([TreeLists], [GpuLists]), one for each kind and level of detail. To the renderer such a list is one thing, as large as the world: within reach of
## every light. So a light with shadows had all of them drawn once more for each of the six sides that it looks to, 5,500 draw calls, whatever stood round it. That is why every light with shadows but the sun
## has to say which it is:
##
## - [method leave_out] for one in a house or in a cave: nothing of the lists stands there.
## - [method have_near] for one out in the open: it gets the plants, and the kinds of trees and of what lies there of which one is within its reach. The fields look for those themselves ([method look]).
##
## The sun has them all. Each other thing, such as a wall, a player or a table, is left out by the renderer itself when it is out of reach.

## The render layers of what is in the lists and throws a shadow: of all of it, and of what a light in the open has.
const LAYER := 1 << 15
const NEAR_LAYER := 1 << 14
## The lights out in the open.
const GROUP := &"lights_in_the_open"
## A light is looked round anew when it has gone so many metres, and so much farther than it reaches.
const STEP := 1.0

## The lights in the open that throw shadows now, as they were when they were last looked round: where each is, and how far from there something can be in its light.
var lights: Array[Vector4] = []


## Has [param light], which is in a house or in a cave, throw no shadow of what is in the lists.
static func leave_out(light: Light3D) -> void:
	light.shadow_caster_mask &= ~(LAYER | NEAR_LAYER)


## Has [param light], which is out in the open, throw the shadows of what is near it.
static func have_near(light: Light3D) -> void:
	light.shadow_caster_mask = light.shadow_caster_mask & ~LAYER | NEAR_LAYER
	light.add_to_group(GROUP)


## Whether something else can be in their light than when this was last asked, in which case [member lights] is anew. It is cheap, to ask in each frame.
func look(tree: SceneTree) -> bool:
	var now: Array[Vector4] = []
	for light: Light3D in tree.get_nodes_in_group(GROUP):
		if light.shadow_enabled and light.is_visible_in_tree():
			var at := light.global_position
			now.append(Vector4(at.x, at.y, at.z, light.get_param(Light3D.PARAM_RANGE) + STEP))
	var same := now.size() == lights.size()
	for i in now.size() if same else 0:
		same = same and is_equal_approx(now[i].w, lights[i].w) and Vector3(now[i].x, now[i].y, now[i].z).distance_to(Vector3(lights[i].x, lights[i].y, lights[i].z)) < STEP
	if not same:
		lights = now
	return not same


## Has the next [method look] find all lights anew.
func forget() -> void:
	lights.clear()
