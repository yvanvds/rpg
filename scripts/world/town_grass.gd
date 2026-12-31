class_name TownGrass
extends RefCounted
## How high the grass may be in a town (#497; docs/design/plots.md, "In the world"): none on a trodden path, short on a green and before a door, and as elsewhere where nobody comes. A map of tools/worldgen/build_towns.py,
## a place every 25 cm, because on that of the ground, with one every 2 m, a path would be a blur.

## Its first corner, x and z, and how large it is on a side, in metres.
var from := Vector2.ZERO
var size := 0.0
## Metres from place to place.
var cell := 0.25
var image: Image


func _init(about: Dictionary, bytes: PackedByteArray) -> void:
	from = Vector2(about.x, about.z)
	cell = about.cell
	size = about.count * cell
	image = Image.create_from_data(about.count, about.count, false, Image.FORMAT_R8, bytes)


## At a place of the world, 0 to 1; 1 outside it.
func at(x: float, z: float) -> float:
	var there := Vector2i(((Vector2(x, z) - from) / cell).floor())
	return image.get_pixelv(there).r if Rect2i(Vector2i.ZERO, image.get_size()).has_point(there) else 1.0
