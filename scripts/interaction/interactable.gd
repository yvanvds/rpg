class_name Interactable
extends Node3D
## Something the player can use with the interact action: an NPC to talk to, a
## crafting bench, a door.
##
## Add an Interactable as a child of the thing, placed where the player should
## stand near (in front of a bench, at an NPC's feet). The player's world
## prompt shows the interact key and [method get_prompt_verb] ("E  Talk"),
## with [method get_prompt_name] under it ("Marta Hollyhock"), for the
## nearest enabled one in front of them within reach, and calls interact()
## when the interact action is pressed.
##
## To give it behaviour, either connect to [signal interacted], or extend this
## class and override [method get_prompt_verb], [method get_prompt_name] and
## [method interact]; an override of interact() should call super(player) to
## keep the signal.

## Every Interactable in the tree is in this group; the player looks there.
const GROUP := &"interactable"
## One that is more than so many metres higher or lower than the player is on another floor, which is
## 3.1 m off (#492), and 1.65 in the house of a gnome (#500).
const REACH_UP := 1.5

## Emitted when [param player] uses this interactable.
signal interacted(player: Node)

## The action shown after the key: one or two words, verb first, e.g.
## "Use", "Talk" or "Gather".
@export var prompt_verb := "Use"
## What it is, shown under the action, e.g. "Workbench"; "" for nothing.
@export var prompt_name := ""
## A disabled interactable is never offered to the player.
@export var enabled := true


func _enter_tree() -> void:
	add_to_group(GROUP)


## The action the player's prompt shows for this interactable.
func get_prompt_verb() -> String:
	return prompt_verb


## The name the player's prompt shows under the action, or "".
func get_prompt_name() -> String:
	return prompt_name


## Whether somebody who stands at [param origin] can use it from there: for what has a side, or a floor.
func is_offered_to(_origin: Vector3) -> bool:
	return true


## Uses this interactable. The player calls it when interact is pressed.
func interact(player: Node) -> void:
	interacted.emit(player)


## The interactable the player should be offered: the nearest enabled one
## within [param max_range] metres of [param origin], measured horizontally,
## not on another floor, and no more than [param max_angle] radians off
## [param facing]. Returns null when there is none.
static func pick(origin: Vector3, facing: Vector3, candidates: Array, max_range: float,
		max_angle: float) -> Interactable:
	var flat_facing := Vector3(facing.x, 0.0, facing.z).normalized()
	var best: Interactable = null
	var best_distance := INF
	for candidate in candidates:
		var interactable := candidate as Interactable
		if interactable == null or not interactable.enabled or not interactable.is_inside_tree():
			continue
		var offset := interactable.global_position - origin
		if absf(offset.y) > REACH_UP:
			continue
		offset.y = 0.0
		var distance := offset.length()
		if distance > max_range or distance >= best_distance:
			continue
		# Something right at the player's feet counts as in front of them.
		if distance > 0.01 and flat_facing != Vector3.ZERO \
				and flat_facing.angle_to(offset / distance) > max_angle:
			continue
		if not interactable.is_offered_to(origin):
			continue
		best = interactable
		best_distance = distance
	return best
