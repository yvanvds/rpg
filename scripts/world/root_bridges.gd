class_name RootBridges
extends Node3D
## The bridges of living roots on the continent (#464; docs/design/world-building.md, "The bridge willows"): those of data/world/root_bridges.json, each a scene of
## tools/generate_root_bridges.gd that was made for its place. The trees at their ends are among those of [TreeField].
##
## The ground is a map of heights, and one that stands on a bridge is above it: who asks what is under somebody gets its floor from
## [method GroundHeight.floor_under].

const FILE := "res://data/world/root_bridges.json"
const SCENE := "res://assets/bridges/%s.scn"
## The name that a terrain's bridges have in it.
const NAME := ^"RootBridges"
## In a scene: the middle of its floor, from end to end.
const FLOOR := &"floor"
## Metres from the middle of its floor to its edge.
const HALF_WIDE := 1.0
## In what is not a bridge of roots: that, when it is another.
const HALF := &"half"
## Metres that something may be lower than the floor and still be on it.
const SUNK := 0.4

## Of each bridge its floor, in the world.
var _floors: Array[PackedVector3Array] = []
## And the square in which it lies.
var _boxes: Array[Rect2] = []
var _halves := PackedFloat32Array()


## The bridges of [param terrain], or null.
static func of(terrain: Node) -> RootBridges:
	return terrain.get_node_or_null(NAME) as RootBridges


static func read(file := FILE) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if FileAccess.file_exists(file):
		found.assign(JSON.parse_string(FileAccess.get_file_as_string(file)).bridges)
	return found


## Where a bridge stands: at the height of the water, with -z the way over it.
static func place_of(data: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, -deg_to_rad(data.heading)), Vector3(data.at[0], data.level, data.at[1]))


## Puts those of [param file] over the brooks of [param terrain], where it has ground.
static func build(terrain: Terrain3D, file := FILE) -> RootBridges:
	var bridges := RootBridges.new()
	bridges.name = String(NAME)
	terrain.add_child(bridges)
	for data in read(file):
		var stands := place_of(data)
		if ResourceLoader.exists(SCENE % data.id) and is_finite(GroundHeight.at(terrain, stands.origin)):
			bridges.put((load(SCENE % data.id) as PackedScene).instantiate(), stands)
	return bridges


## Puts one there.
func put(bridge: Node3D, stands: Transform3D) -> void:
	bridge.transform = stands
	add_child(bridge)
	var middle := bridge.global_transform * (bridge.get_meta(FLOOR) as PackedVector3Array)
	var box := Rect2(middle[0].x, middle[0].z, 0.0, 0.0)
	for place in middle:
		box = box.expand(Vector2(place.x, place.z))
	_floors.append(middle)
	_halves.append(bridge.get_meta(HALF, HALF_WIDE))
	_boxes.append(box.grow(_halves[-1]))


## The height of the floor of the bridge on which who is at [param place] stands, or over which they are; NAN when they are not over one, or below it.
func floor_at(place: Vector3) -> float:
	var here := Vector2(place.x, place.z)
	for i in _boxes.size():
		if not _boxes[i].has_point(here):
			continue
		var middle := _floors[i]
		var nearest := _halves[i]
		var height := NAN
		for k in range(1, middle.size()):
			var from := Vector2(middle[k - 1].x, middle[k - 1].z)
			var way := Vector2(middle[k].x, middle[k].z) - from
			var share := (here - from).dot(way) / way.length_squared()
			# Before its beginning and past its end there is none of it. Where it bends, there is a wedge between two of its pieces that is beside neither.
			if (k == 1 and share < 0.0) or (k == middle.size() - 1 and share > 1.0):
				continue
			share = clampf(share, 0.0, 1.0)
			var away := here.distance_to(from + way * share)
			if away < nearest:
				nearest = away
				height = lerpf(middle[k - 1].y, middle[k].y, share)
		if is_finite(height) and place.y > height - SUNK:
			return height
	return NAN
