class_name ListsNear
extends RefCounted
## Which of a field's lists ([TreeLists]) something can be in, by where the camera is (#527; docs/design/world-building.md, "What is nowhere near").
##
## To the renderer each list is as large as the world, so it was drawn in every pass, also where nothing of its kind stands: some 5,000 of the 7,000 draw calls of any frame drew nothing. That is why a list
## is hidden for as long as nothing can be in it.
##
## What can be in one is what stands within its reach, which the field works out from what it gives the GPU. Nothing comes too late: it looks as much farther as the camera can go before it looks round anew,
## and wherever the camera is all at once, it looks round there before the frame is drawn.

## A list is looked for in the squares of the field, or in some that are two, four, eight times as wide and so on: the first of which its reach is at most so many. Or one would go through thousands for an arch
## that is seen from kilometres away.
const REACHES := 8.0
## The camera looks round anew when it has gone so large a part of a square.
const STEP := 0.25
## How many numbers a field has for each kind in a square, of which the kind is the first.
const NUMBERS := 3


## Squares, and the lists that are looked for in them.
class Grid:
	## How wide a square is, in metres.
	var side: float
	## The square (column, row) -> the kinds that stand there, and how many numbers each has.
	var kinds: Dictionary[Vector2i, PackedInt32Array] = {}
	var numbers := 1
	var lists := PackedInt32Array()
	## The farthest reach of those lists.
	var reach := 0.0
	## Where the camera was when it last looked round.
	var was := Vector2.INF


	func _init(wide: float) -> void:
		side = wide


	## How far the nearest square of each of [param count] kinds is from [param here], or INF where none is within [param within] metres.
	func nearest(here: Vector2, within: float, count: int) -> PackedFloat32Array:
		var found := PackedFloat32Array()
		found.resize(count)
		found.fill(INF)
		var first := Vector2i(((here - Vector2.ONE * within) / side).floor())
		var last := Vector2i(((here + Vector2.ONE * within) / side).floor())
		for row in range(first.y, last.y + 1):
			var off := maxf(maxf(row * side - here.y, here.y - (row + 1) * side), 0.0)
			for column in range(first.x, last.x + 1):
				var square := Vector2i(column, row)
				if not kinds.has(square):
					continue
				var away := Vector2(maxf(maxf(column * side - here.x, here.x - (column + 1) * side), 0.0), off).length()
				var some := kinds[square]
				for i in range(0, some.size(), numbers):
					if away < found[some[i]]:
						found[some[i]] = away
		return found


var _grids: Array[Grid] = []
## Of each list, how far from the camera something can be in it.
var _reaches := PackedFloat32Array()


## Takes what stands where: [param squares], [param side] metres wide, each with [constant NUMBERS] for every one of [param kinds] that is in it. [param reaches] says of the number of a kind how many metres
## from the camera something can be in each of its [constant TreeLists.OF_KIND] lists: less than 0 for one that nothing is ever in.
func lay_out(squares: Dictionary[Vector2i, PackedInt32Array], side: float, kinds: int, reaches: Callable) -> void:
	_reaches.clear()
	for kind in kinds:
		_reaches.append_array(reaches.call(kind))
	_grids = [Grid.new(side)]
	_grids[0].kinds = squares
	_grids[0].numbers = NUMBERS
	# Of each kind, the wider squares in which it is looked for.
	var wider: Array[Array] = []
	wider.resize(kinds)
	var any_wider := false
	for list in _reaches.size():
		assert(_reaches[list] < INF, "a list without an end would always be drawn")
		var number := 0
		while _reaches[list] > REACHES * _grids[number].side:
			number += 1
			if number == _grids.size():
				_grids.append(Grid.new(2.0 * _grids[-1].side))
		var grid := _grids[number]
		grid.lists.append(list)
		grid.reach = maxf(grid.reach, _reaches[list])
		if number > 0 and grid not in wider[list / TreeLists.OF_KIND]:
			wider[list / TreeLists.OF_KIND].append(grid)
			any_wider = true
	if not any_wider:
		return
	for square in squares:
		var some := squares[square]
		for i in range(0, some.size(), NUMBERS):
			for grid: Grid in wider[some[i]]:
				var in_wider := Vector2i((Vector2(square) * side / grid.side).floor())
				if not grid.kinds.has(in_wider):
					grid.kinds[in_wider] = PackedInt32Array()
				if some[i] not in grid.kinds[in_wider]:
					grid.kinds[in_wider].append(some[i])


## Has [param lists] hide those that nothing can be in for a camera at [param eye], and show the others. It is cheap, to ask in each frame.
func look(eye: Vector3, lists: TreeLists) -> void:
	var here := Vector2(eye.x, eye.z)
	for grid in _grids:
		var step := STEP * grid.side
		if here.distance_to(grid.was) < step or grid.lists.is_empty():
			continue
		grid.was = here
		var nearest := grid.nearest(here, grid.reach + step, _reaches.size() / TreeLists.OF_KIND)
		for list in grid.lists:
			lists.let_camera_have(list, nearest[list / TreeLists.OF_KIND] < _reaches[list] + step)
