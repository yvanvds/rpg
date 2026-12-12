@tool
class_name TerrainPath
extends Path3D
## A path the [Terrain] paints onto the ground along this node's curve: a
## road, a footpath. Only the curve's x and z matter; the path follows the
## ground. The curve's points are joined by straight lines.

## Width of the path, in metres.
@export var width := 3.0
## How the path is painted.
@export var surface := Terrain.Surface.DIRT


## The path as a polyline of (x, z) points, in world space.
func polyline() -> PackedVector2Array:
	return Terrain.curve_polyline(self)
