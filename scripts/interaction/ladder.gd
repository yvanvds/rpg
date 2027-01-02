class_name Ladder
extends Node3D
## A ladder that the player climbs (#584; docs/design/player-character.md, "Ladders"): from a floor, through a hole or up to an edge, onto another that is
## [member height] metres higher. Any scene can have one, of any height and for any size of body.
##
## Its origin is on the lower floor, midway between the poles. Who climbs it is on its side of +Z and looks to -Z; it leans to -Z, and at the top they go on that
## way, between the poles, onto the upper floor, which begins right behind it. So the hole is before it, on the side of +Z.
##
## It makes what one sees ([LadderShape]), what stops somebody who walks into it, and the two places where one gets on. Set the rest before it is in the tree.

## How far from either end, over the floor and up or down, one is offered to get on. The storeys of a gnome are 1.65 m, so nobody is offered the other end.
const NEAR := 1.3
const SAME_FLOOR := 0.6
## The lane of who gets on is so much wider than the ladder, on either side.
const BESIDE := 0.45
## Rungs are not further off where they should be than this, in metres: up or down, and at one end more than at the other.
const UNEVEN := 0.011
## What is solid of it is on this physics layer, which stops who walks but no camera.
const LAYER := 2
## The least rungs there are between the floors.
const FEWEST := 3


## The place at the foot or at the top where one gets on.
class End extends Interactable:
	var ladder: Ladder
	var is_top := false

	func is_offered_to(origin: Vector3) -> bool:
		return ladder.is_at_end(origin, is_top)

	func interact(player: Node) -> void:
		super(player)
		if player is Player:
			(player as Player).climb(ladder, is_top)


## From floor to floor, in metres.
@export var height := 3.3
## How far its top is behind its foot, at the height of the upper floor.
@export var lean := 0.5
## Between the middles of the poles. 0.5 is for everybody, and 0.4 for gnomes.
@export var width := 0.5
## About how far apart the rungs are: 0.26 for everybody, and 0.17 for gnomes. It becomes a little more or less, for the last step is onto the floor.
@export var gap := 0.26
## How far the poles go on over the upper floor, to hold on to.
@export var above := 0.9
## How thick the poles are, half of it. The rungs are thinner.
@export var thick := 0.034
## What the crooked poles and the unequal rungs come from.
@export var variant := 1
## False for a scene that shows its own, such as a house with its own light: it makes that with [LadderShape] too.
@export var shows := true
## What it is made of, or null for plain wood.
@export var material: Material
@export var called := "Ladder"


func _ready() -> void:
	if shows:
		var drawn := MeshInstance3D.new()
		drawn.name = "Drawn"
		drawn.mesh = LadderShape.build(self)
		drawn.material_override = material if material != null else load(LadderShape.WOOD)
		add_child(drawn)
	var solid := StaticBody3D.new()
	solid.name = "Solid"
	solid.collision_layer = LAYER
	solid.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var long := get_length() * (1.0 + above / height)
	box.size = Vector3(width + 2.0 * thick, long, 2.0 * thick)
	shape.shape = box
	shape.transform = Transform3D(Basis(Vector3.RIGHT, -get_slant()), point(long * 0.5, 0.0))
	solid.add_child(shape)
	add_child(solid)
	for is_top: bool in [false, true]:
		var end := End.new()
		end.name = "Top" if is_top else "Foot"
		end.ladder = self
		end.is_top = is_top
		end.prompt_verb = "Climb"
		end.prompt_name = called
		end.position = Vector3(0.0, height, -lean) if is_top else Vector3.ZERO
		add_child(end)


## Along the poles, from floor to floor.
func get_length() -> float:
	return Vector2(height, lean).length()


## How far it leans from upright, in radians.
func get_slant() -> float:
	return atan2(lean, height)


## How many steps it takes from floor to floor, one from each rung to the next, and the last one onto the floor.
func count() -> int:
	return maxi(roundi(get_length() / gap), FEWEST)


## How far apart the rungs are.
func get_gap() -> float:
	return get_length() / count()


## The point so many metres [param along] the ladder, [param off] it on the side of who climbs, and [param aside] to the right, in its own space.
func point(along: float, off: float, aside := 0.0) -> Vector3:
	var slant := get_slant()
	return Vector3(aside, along * cos(slant) + off * sin(slant), off * cos(slant) - along * sin(slant))


## The middle of rung [param number], counted from 1, at [param aside] from its middle.
func rung(number: int, aside := 0.0) -> Vector3:
	var up := _odd(number, 0) * UNEVEN + _odd(number, 1) * UNEVEN * aside / (width * 0.5)
	return point(number * get_gap() + up, 0.0, aside)


## How thick rung [param number] is, half of it.
func rung_radius(number: int) -> float:
	return thick * (0.56 + 0.07 * _odd(number, 2))


## Whether somebody at [param origin], in the world, stands where one gets on at the foot, or at the top.
func is_at_end(origin: Vector3, is_top: bool) -> bool:
	var at := to_local(origin)
	if is_top:
		at -= Vector3(0.0, height, -lean)
		at.z = -at.z
	return absf(at.y) < minf(SAME_FLOOR, height * 0.4) and absf(at.x) < width * 0.5 + BESIDE and at.z > 0.1 and at.z < NEAR


## From -1 to 1, always the same for one thing of one rung.
func _odd(number: int, what: int) -> float:
	return float(hash(Vector3i(variant, number, what)) % 2001) / 1000.0 - 1.0
