class_name TownPlot
extends Node3D
## What lies round a house that stands in the world, or a piece of the common land of a town (#497; docs/design/plots.md, "In the world"): a [Plot] that tools/worldgen/build_towns.py laid on the ground that is
## there. It comes and goes by where the player is, as a [TownHouse] does, and [Towns] tells it that. It is read and made by other threads.

## Metres from its edge within which it is there, if its plot doesn't say "far"; it goes when one is farther than that by a part [constant STAYS].
const THERE := 150.0
const STAYS := 1.15

var plot: Plot
## Its id, which is that of its house if it has one; "" when it is common land. And the town that it is in.
var id := ""
var town := ""
## The id of its house, or "".
var house := ""
var stands: Dictionary[String, Vector3] = {}
## Of each of its decks the middle of its planks, from end to end in the world, and metres from there to its edge.
var decks: Array[PackedVector3Array] = []
var halves := PackedFloat32Array()
var _reaches := Rect2()
var _there := THERE
var _into := Transform3D.IDENTITY
var _path := ""
var _asked := false
var _made: Plot
var _making := -1


func _init(standing: Dictionary, folder: String, town_ := "") -> void:
	name = String(standing.name).to_pascal_case()
	house = standing.house
	id = standing.get("id", house)
	town = town_
	position = Vector3(standing.at[0], standing.at[1], standing.at[2])
	rotation.y = standing.turn
	_into = transform.affine_inverse()
	_reaches = Rect2(standing.reaches[0], standing.reaches[1], standing.reaches[2], standing.reaches[3])
	_there = standing.get("far", THERE)
	_path = folder.path_join(standing.name + ".scn")
	for place: String in standing.stands:
		var at: Array = standing.stands[place]
		stands[place] = transform * Vector3(at[0], at[1], at[2])
	for deck: Dictionary in standing.get("decks", []):
		decks.append(transform * PackedVector3Array(deck.line.map(func(at: Array) -> Vector3: return Vector3(at[0], at[1], at[2]))))
		halves.append(deck.half)


## Metres from [param at] to its edge, on the ground; 0 on it.
func away(at: Vector3) -> float:
	var here := _into * at
	var flat := Vector2(here.x, here.z)
	return flat.distance_to(flat.clamp(_reaches.position, _reaches.end))


## Goes by where the player is, [param away_] metres from it. Returns whether something came or went that takes time; with [param may_not] nothing does.
func go_by(away_: float, may_not := false) -> bool:
	if plot != null:
		if away_ <= _there * STAYS or may_not:
			return false
		plot.queue_free()
		plot = null
		return true
	if _made != null or _making >= 0:
		if may_not or _making >= 0 and not WorkerThreadPool.is_task_completed(_making):
			return false
		_add()
		return true
	if away_ < _there and not _asked:
		_asked = ResourceLoader.load_threaded_request(_path) == OK
	elif _asked and ResourceLoader.load_threaded_get_status(_path) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		_asked = false
		_making = WorkerThreadPool.add_task(_make.bind(ResourceLoader.load_threaded_get(_path)))
	return false


## Has it there now.
func solidify() -> void:
	if plot != null:
		return
	if _making < 0 and _made == null:
		_make(ResourceLoader.load_threaded_get(_path) if _asked else load(_path))
		_asked = false
	_add()


## On another thread: nothing of it is in the tree yet. There may be no Label3D in it ([Plot]).
func _make(scene: PackedScene) -> void:
	_made = scene.instantiate()


func _add() -> void:
	if _making >= 0:
		WorkerThreadPool.wait_for_task_completion(_making)
		_making = -1
	plot = _made
	_made = null
	add_child(plot)


func _exit_tree() -> void:
	if _making >= 0:
		WorkerThreadPool.wait_for_task_completion(_making)
		_making = -1
	if _asked:
		ResourceLoader.load_threaded_get(_path)
		_asked = false
	if _made != null:
		_made.free()
		_made = null
