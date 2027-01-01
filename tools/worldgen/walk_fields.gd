extends SceneTree
## Sends the real player along the footpaths and the cart tracks (#503) through the fields round the towns (#496; docs/design/world-building.md, "The farmland"), over every stile, plank and bridge in them, in both directions and
## without jumping. Says where they stick, fall into the water or leave the path:
##
##     XDG_DATA_HOME=DIR/xdg godot --headless --path . --fixed-fps 60 -s tools/worldgen/walk_fields.gd [-- --only back_way]...
##
## It needs the whole built world. Exit code 1 if something is wrong, or the engine gave an error on the way (EngineErrors).

const EngineErrors := preload("res://tools/worldgen/engine_errors.gd")
const SCENE := "res://scenes/debug/world_walk.tscn"
const STEPS := 60.0  # Physics steps in a second.
const AHEAD := 1.2  # Metres ahead that they look where to go.
const STUCK := 2.0  # Seconds in which they come no farther.
const SKIPS := 5.0  # Metres past a place where they stick from which they go on.
const NEAR := 2.6  # Metres to a thing at which it is what they stick at.

var _walk: Node3D
var _player: Player


func _init() -> void:
	physics_interpolation = false
	_run.call_deferred()


func _run() -> void:
	var only := []
	var args := OS.get_cmdline_user_args()
	for i in range(0, args.size(), 2):
		if i + 1 >= args.size() or args[i] != "--only":
			return _fail("it does not know %s" % " ".join(args.slice(i, i + 2)))
		only.append(args[i + 1])
	var errors := EngineErrors.listen()
	root.get_node(^"GameSettings").reset()
	_walk = load(SCENE).instantiate()
	_walk.read_arguments = false
	_walk.with_grass = false
	_walk.start = "-900,-300"
	_player = _walk.get_node(^"%Player")
	_player.capture_mouse = false
	root.add_child(_walk)
	if not _walk.problem.is_empty():
		return _fail(_walk.problem)
	if _walk.farm_things == null:
		return _fail("there are no fields")
	var wrong := 0
	for farm: Dictionary in _walk.farmland.farms:
		var ways: Dictionary = farm.paths.duplicate()
		ways.merge(farm.get("tracks", {}))
		for id: String in ways:
			if not only.is_empty() and id not in only:
				continue
			for back in 2:
				var line := PackedVector2Array()
				for at: Array in ways[id]:
					line.append(Vector2(at[0], at[1]))
				if back == 1:
					line.reverse()
				var found := await _follow(line, farm)
				print("%s, %s, %s: %s" % [farm.id, id, "back" if back == 1 else "out", "; ".join(found) if not found.is_empty() else "%.0f m, all of it" % _long(line)])
				wrong += found.size()
	print("%d things are wrong" % wrong if wrong > 0 else "All of them can be walked.")
	var problem: String = errors.problem()
	if not problem.is_empty():
		printerr(problem)
	quit(1 if wrong > 0 or not problem.is_empty() else 0)


## Walks along that [param line]. Returns what went wrong.
func _follow(line: PackedVector2Array, farm: Dictionary) -> PackedStringArray:
	var said := PackedStringArray()
	var all := _long(line)
	var at := 0.0
	await _put_down(line, at)
	var since := 0
	var step := 0
	while at < all - 1.0:
		var here := Vector2(_player.global_position.x, _player.global_position.z)
		# Not farther ahead than they can have come: a path can come back near itself.
		var along := at
		for i in range(0, 13):
			var there := at + 0.25 * i
			if _on(line, there).distance_to(here) < _on(line, along).distance_to(here):
				along = there
		if along > at + 0.2:
			at = along
			since = step
		var why := ""
		if step - since > STUCK * STEPS:
			why = "stuck"
		elif _player.swimming:
			why = "in the water"
		elif _on(line, at).distance_to(here) > 3.0:
			why = "off the path"
		if not why.is_empty():
			var beside: Array = farm.things.filter(func(thing: Dictionary) -> bool: return Vector2(thing.at[0], thing.at[2]).distance_to(here) < NEAR)
			var against := PackedStringArray()
			for i in _player.get_slide_collision_count():
				var what := _player.get_slide_collision(i).get_collider() as Node
				if what != null:
					against.append(String(_walk.get_path_to(what)))
			said.append("%s at (%.1f, %.1f), %.2f m high%s, against %s" % [why, here.x, here.y, _player.global_position.y, "" if beside.is_empty() else ", by a %s" % beside[0].kind, ", ".join(against)])
			at += SKIPS
			if at >= all:
				break
			await _put_down(line, at)
			since = step
		Input.action_press(&"move_forward")
		_player.camera_yaw = -(_on(line, at + AHEAD) - here).angle() - PI / 2.0
		await physics_frame
		step += 1
	Input.action_release(&"move_forward")
	return said


func _put_down(line: PackedVector2Array, at: float) -> void:
	Input.action_release(&"move_forward")
	var place := _on(line, at)
	_walk.go_to("%f,%f" % [place.x, place.y], 0.0)
	for frame in 20:
		await physics_frame


static func _long(line: PackedVector2Array) -> float:
	var long := 0.0
	for i in range(1, line.size()):
		long += line[i].distance_to(line[i - 1])
	return long


static func _on(line: PackedVector2Array, metres: float) -> Vector2:
	for i in range(1, line.size()):
		var long := line[i].distance_to(line[i - 1])
		if metres <= long:
			return line[i - 1].lerp(line[i], maxf(metres, 0.0) / maxf(long, 0.001))
		metres -= long
	return line[-1]


func _fail(why: String) -> void:
	printerr("walk_fields.gd: " + why)
	quit(1)
