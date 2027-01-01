class_name ClockHands
extends Node3D
## The hands of a clock on a wall (#569; docs/design/plots.md, "The trades along a road"), which go round as the time of the world does. Its "Hours" and "Minutes" turn round its +Z, which is the way the clock looks.
## A clock can show the time of another place, and one can have stopped.

## How many hours later it is where it shows the time of.
@export var ahead := 0.0
## The hour at which it stands still; below 0 it goes.
@export var stopped := -1.0
## The GameClock (or a stand-in with an "hour").
var clock: Node


func _ready() -> void:
	if clock == null:
		clock = get_node_or_null(^"/root/GameClock")
	_show()
	set_process(stopped < 0.0 and clock != null)


## The time that it shows, in hours from midnight.
func shows() -> float:
	if stopped >= 0.0:
		return stopped
	return fposmod((clock.hour if clock != null else 0.0) + ahead, 24.0)


func _process(_delta: float) -> void:
	_show()


func _show() -> void:
	var hour := shows()
	(get_node(^"Hours") as Node3D).rotation.z = -TAU * fmod(hour, 12.0) / 12.0
	# It ticks: the hand goes on by a whole minute at a time.
	(get_node(^"Minutes") as Node3D).rotation.z = -TAU * floorf(fmod(hour, 1.0) * 60.0) / 60.0
