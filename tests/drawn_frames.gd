class_name DrawnFrames
extends Node
## Notes where nodes are drawn, frame by frame, for the tests of how evenly things go on (#354).
##
## What a frame shows is known only when all of it is done: the engine works out what lies
## between two physics steps as the frame begins, and again at its end for what moved meanwhile.
## So this looks after that.
##
## [codeblock]
## var film := DrawnFrames.of([camera, model])
## add_child_autofree(film)
## film.start()
## await wait_seconds(1.0)
## assert_lt(film.unevenness(0), 0.1)
## [/codeblock]
##
## A frame may take any time: speeds go by how long it was, so a busy machine doesn't count.
##
## The file name has no "test_" prefix, so GUT does not run it as a test.

## A frame was noted.
signal noted

## For each frame: how long it was, in seconds, and the places of the nodes.
var seconds: PackedFloat64Array = []
var places: Array[Array] = []

var _nodes: Array[Node3D] = []


static func of(nodes: Array[Node3D]) -> DrawnFrames:
	var film := DrawnFrames.new()
	film._nodes = nodes
	film.set_process(false)
	return film


func start() -> void:
	seconds.clear()
	places.clear()
	set_process(true)


func stop() -> void:
	set_process(false)


func _process(delta: float) -> void:
	# The timers come after every node's turn, and what they put off after the end of the frame.
	get_tree().create_timer(0.0).timeout.connect(func() -> void: _note.call_deferred(delta))


func _note(delta: float) -> void:
	if not is_processing():
		return
	var row: Array[Transform3D] = []
	for node in _nodes:
		row.append(drawn(node))
	seconds.append(delta)
	places.append(row)
	noted.emit()


## Where [param node] is drawn, at the end of a frame.
static func drawn(node: Node3D) -> Transform3D:
	var at := node.get_global_transform_interpolated()
	var camera := node as Camera3D
	return at if camera == null else at.translated_local(Vector3(camera.h_offset, camera.v_offset, 0.0))


## The speed of node [param which] in each frame but the first, in m/s.
func velocities(which: int) -> PackedVector3Array:
	var result: PackedVector3Array = []
	for i in range(1, places.size()):
		result.append((places[i][which].origin - places[i - 1][which].origin) / seconds[i])
	return result


## The mean of that speed.
func mean_speed(which: int) -> float:
	var sum := 0.0
	for velocity in velocities(which):
		sum += velocity.length()
	return sum / maxf(places.size() - 1, 1.0)


## The most that speed differs, in a frame, from the mean of the frames before and after it, in
## m/s. Who goes on by one physics step in one frame and by two in the next has as much as half
## their speed, or more.
func unevenness(which: int) -> float:
	var speeds := velocities(which)
	var most := 0.0
	for i in range(1, speeds.size() - 1):
		most = maxf(most, speeds[i].distance_to((speeds[i - 1] + speeds[i + 1]) * 0.5))
	return most
