class_name HollowTrees
extends RefCounted
## The hollow trees of the forests, as places where something can hide (#426; docs/design/world-building.md, "Hollow trees"): an animal, a monster, a traveller
## or a thing. tools/worldgen/build_trees.py made the list, and [TreeField] has it, as [member TreeField.hollows].
##
## This says only what there is. Who puts something in one asks for those near a place, and keeps by its id what became of it.

## What a hollow tree has room for: someone who stands in it, and can walk in and out; or only something small, up to the knee, for its opening is too low.
const PERSON := "person"
const SMALL := "small"


## One hollow tree.
class Hollow:
	extends RefCounted
	## The same as long as the world is built from the same data: such as "elderwood_-1201_-1120".
	var id := ""
	var forest := ""
	## The part of that forest (docs/design/nature.md), such as "beech_halls", or "".
	var part := ""
	## The kind of tree: a species of data/trees/.
	var kind := ""
	## On the ground in the middle of the free room in it.
	var place := Vector3.ZERO
	## Metres round that place, and up from it, in which there is no wood.
	var wide := 0.0
	var high := 0.0
	## [constant PERSON] or [constant SMALL].
	var holds := SMALL
	## The ways that its openings look, one or two: level, and one metre long.
	var looks := PackedVector3Array()


	## Whether someone at [param from] is in it, or before an opening, so that they can reach into it: not through the wood.
	func is_open_to(from: Vector3) -> bool:
		var off := Vector3(from.x - place.x, 0.0, from.z - place.z)
		return off.length() < wide or Array(looks).any(func(way: Vector3) -> bool: return off.normalized().dot(way) > 0.75)


var all: Array[Hollow] = []


## Those that the file trees.json with these [param facts] tells of.
static func of(facts: Dictionary) -> HollowTrees:
	var trees := HollowTrees.new()
	for about: Dictionary in facts.get("hollows", []):
		var hollow := Hollow.new()
		for key: String in ["id", "forest", "part", "kind", "wide", "high", "holds"]:
			hollow.set(key, about[key])
		hollow.place = Vector3(about.x, about.y, about.z)
		for degrees: float in about.looks:
			hollow.looks.append(Vector3.FORWARD.rotated(Vector3.UP, -deg_to_rad(degrees)))
		trees.all.append(hollow)
	return trees


## Those within [param reach] metres of [param place], the nearest first; with [param holds] only those that have room for that.
func near(place: Vector3, reach: float, holds := "") -> Array[Hollow]:
	var here := Vector2(place.x, place.z)
	var away := func(hollow: Hollow) -> float: return here.distance_to(Vector2(hollow.place.x, hollow.place.z))
	var found := all.filter(func(hollow: Hollow) -> bool: return (holds.is_empty() or hollow.holds == holds) and away.call(hollow) <= reach)
	found.sort_custom(func(one: Hollow, other: Hollow) -> bool: return away.call(one) < away.call(other))
	return found


## The one with that [param id], or null.
func named(id: String) -> Hollow:
	for hollow in all:
		if hollow.id == id:
			return hollow
	return null
