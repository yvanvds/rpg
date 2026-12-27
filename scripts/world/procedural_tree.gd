@tool
class_name ProceduralTree
extends Node3D
## The root of a tree or bush built by tools/generate_trees.gd
## (docs/design/trees-and-foliage.md): gives each placed tree its own bark
## brightness (#201), within the range its species sets, and its leaves the
## colour that a forest's palette has for its place (#406; [LeafPalette]).
##
## The brightness follows from where the tree stands ([method brightness_at]),
## so a tree looks the same after every load. A tree placed by itself sets it
## on all its LOD meshes when it enters the world, as the painterly prop
## shader's instance uniform `brightness`
## (scenes/world/painterly_prop.gdshader). [Scatter] draws its copies without
## this node, and passes each copy's brightness as MultiMesh custom data.
## A tree placed by itself also makes its LODs swap at the same moment, so that
## one is always drawn (LodLevels), as Scatter does for its copies.
## Either way all trees of a species share one bark and one leaf material.
##
## The leaves are coloured in the same way, as the foliage shader's instance
## uniform `leaf_color` (scenes/world/painterly_foliage.gdshader) or the rest
## of that custom data, when the species takes a palette and the tree, or the
## Scatter, was given one. Without, they are as their texture has them.

const BRIGHTNESS_PARAMETER := &"brightness"
const LEAF_COLOR_PARAMETER := &"leaf_color"

## The darkest and the brightest bark of the species, times its texture's
## colour. Set by the tool from the species' [code]bark_brightness[/code].
@export var bark_brightness := Vector2.ONE
## Whether the leaves of the species take a forest's colours. Set by the tool
## from the species' [code]takes_leaf_palette[/code].
@export var takes_leaf_palette := false
## The palette of the forest that this tree stands in (data/world/leaf_palettes.json), or none.
@export var leaf_palette := &"":
	set(value):
		leaf_palette = value
		if is_node_ready():
			_color_leaves()


func _ready() -> void:
	var brightness := brightness_at(global_position, bark_brightness)
	var levels: Array[GeometryInstance3D] = []
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		mesh.set_instance_shader_parameter(BRIGHTNESS_PARAMETER, brightness)
		levels.append(mesh)
	LodLevels.share(levels, LodLevels.bounds(levels))
	_color_leaves()


func _color_leaves() -> void:
	var color := leaf_color_at(global_position, leaf_palette if takes_leaf_palette else &"")
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		mesh.set_instance_shader_parameter(LEAF_COLOR_PARAMETER, color)


## The bark brightness, within [param brightness_range], of a tree at
## [param place] in the world. Only x and z count, to the centimetre: putting
## a tree on the ground doesn't change it.
static func brightness_at(place: Vector3, brightness_range: Vector2) -> float:
	var spot := Vector2i(roundi(place.x * 100.0), roundi(place.z * 100.0))
	return lerpf(brightness_range.x, brightness_range.y, hash(spot) / float(0xFFFFFFFF))


## The colour of the leaves of a tree at [param place] in the world, by the palette [param palette], as the foliage
## shader takes it: zero without a palette.
static func leaf_color_at(place: Vector3, palette: StringName) -> Vector3:
	var colors := LeafPalette.named(palette) if not palette.is_empty() else null
	return LeafPalette.for_shader(colors.color_at(place)) if colors != null else Vector3.ZERO
