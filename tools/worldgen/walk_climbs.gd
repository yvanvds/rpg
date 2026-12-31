extends SceneTree
## Walks the ways up into the mountains (#441; docs/design/world-building.md, "The passes and the summits") from one end to the other
## with the real player, and says where they stick:
##
##     XDG_DATA_HOME=DIR/xdg godot --headless --path . --fixed-fps 60 -s tools/worldgen/walk_climbs.gd [-- --only hoar_cleft]...
##
## It needs the whole built world. The player sprints along the line of the path and never jumps. With --back 1 they come from its other end.
## With --out DIR and a real renderer (xvfb-run) it takes a picture every --every metres (150), as the player sees it, in DIR/<path>_<metres>.jpg. Exit code 1 if a
## path can't be walked, or the engine gave an error on the way (EngineErrors).

const EngineErrors := preload("res://tools/worldgen/engine_errors.gd")
const SCENE := "res://scenes/debug/world_walk.tscn"
const AHEAD := 5.0  # Metres along the path that the player steers at.
const STUCK := 4.0  # Seconds in which they come no farther.
const BESIDE := 6.0  # Metres from the path at which they have lost it.
const PAST := 12  # Points of the path past such a place at which they go on.
const STEPS := 60.0  # Physics steps in a second.
const DRAWN := 8.0  # Metres before a picture from which it draws. In between it draws nothing, or the walk would take hours.

var _walk: Node3D


func _init() -> void:
	physics_interpolation = false
	_run.call_deferred()


func _run() -> void:
	var given := {"--out": "", "--every": "150", "--back": "0", "--hour": "14"}
	var only := []
	var args := OS.get_cmdline_user_args()
	for i in range(0, args.size(), 2):
		if i + 1 < args.size() and args[i] == "--only":
			only.append(args[i + 1])
		elif i + 1 < args.size() and given.has(args[i]):
			given[args[i]] = args[i + 1]
		else:
			return _fail("it does not know %s" % " ".join(args.slice(i, i + 2)))
	var out: String = given["--out"]
	if not out.is_empty():
		if DisplayServer.get_name() == "headless":
			return _fail("for pictures, run it under xvfb-run")
		DirAccess.make_dir_recursive_absolute(out)
		root.size = Vector2i(1920, 1080)
	var paths := read_paths("res://world_build")
	for id: String in only:
		if not paths.has(id):
			return _fail("there is no path %s; they are %s" % [id, ", ".join(paths.keys())])
	var errors := EngineErrors.listen()
	root.get_node(^"GameSettings").reset()
	_walk = load(SCENE).instantiate()
	_walk.read_arguments = false
	_walk.with_grass = not out.is_empty()
	_walk.start = "-900,-300"
	_walk.hour = given["--hour"].to_float()
	(_walk.get_node(^"%Player") as Player).capture_mouse = false
	root.add_child(_walk)
	if not _walk.problem.is_empty():
		return _fail(_walk.problem)
	_walk.get_node(^"Ui").hide()
	_walk.player.hud.hide()
	_walk.player.hud.toasts.hide()
	var failed := false
	for id: String in only if not only.is_empty() else paths.keys():
		var line: PackedVector2Array = paths[id]
		if given["--back"] == "1":
			line.reverse()
		failed = not await _go(id, line, out, given["--every"].to_float()) or failed
	var problem: String = errors.problem()
	if not problem.is_empty():
		printerr(problem)
	quit(1 if failed or not problem.is_empty() else 0)


## The paths of the world that is built in [param world], by their ids: their points, 2 m apart.
static func read_paths(world: String) -> Dictionary:
	var file := world.path_join("ground/roads")
	var facts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file + ".json"))
	var bytes := FileAccess.get_file_as_bytes(file + ".npy")
	var points := bytes.slice(10 + bytes.decode_u16(8)).to_float32_array()
	var pieces := {}
	for road: Dictionary in facts.roads:
		if road.surface == "mountain_path":
			pieces.get_or_add(road.id, []).append(road)
	var found := {}
	for id: String in pieces:
		# Where another path leaves one, that goes on as a piece of its own.
		var ends: Array = pieces[id].map(func(piece: Dictionary) -> String: return piece.to)
		var piece: Dictionary = pieces[id].filter(func(one: Dictionary) -> bool: return not one.from in ends)[0]
		var line := PackedVector2Array()
		while not piece.is_empty():
			for i in range(0 if line.is_empty() else 1, int(piece.count)):
				var at := 4 * (int(piece.first) + i)
				line.append(Vector2(points[at], points[at + 1]))
			var next: Array = pieces[id].filter(func(one: Dictionary) -> bool: return one.from == piece.to)
			piece = {} if next.is_empty() else next[0]
		found[id] = line
	return found


## Sprints along [param line]. Returns whether they came to its end.
func _go(id: String, line: PackedVector2Array, out: String, every: float) -> bool:
	var player: Player = _walk.player
	await _put(line, 0)
	var at := 0
	var steps := 0
	var since := 0
	var slowest := INF
	var slowest_at := Vector2.ZERO
	var highest := -INF
	var mark := Vector2i.ZERO  # The step, and how far along the line, from which the speed is taken.
	var next_picture := 0.0
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	var problems := PackedStringArray()
	while at < line.size() - 2:
		var here := Vector2(player.global_position.x, player.global_position.z)
		while at < line.size() - 1 and here.distance_to(line[at + 1]) <= here.distance_to(line[at]):
			at += 1
			since = steps
		highest = maxf(highest, player.global_position.y)
		var to := line[mini(at + int(AHEAD / 2.0), line.size() - 1)] - here
		player.camera_yaw = rotate_toward(player.camera_yaw, atan2(-to.x, -to.y), 6.0 / STEPS)
		if steps - mark.x >= 5 * STEPS:
			var speed := (at - mark.y) * 2.0 * STEPS / (steps - mark.x)
			if speed < slowest:
				slowest = speed
				slowest_at = here
			mark = Vector2i(steps, at)
		var problem := ""
		if here.distance_to(line[at]) > BESIDE:
			problem = "they lose the path at (%.0f, %.0f)" % [here.x, here.y]
		elif steps - since > STUCK * STEPS:
			problem = "they stick at (%.1f, %.1f), %.0f m on" % [here.x, here.y, at * 2.0]
		if not problem.is_empty():
			# On from some way farther, to find all such places at once.
			problems.append(problem)
			at = mini(at + PAST, line.size() - 1)
			await _put(line, at)
			since = steps
			mark = Vector2i(steps, at)
		RenderingServer.render_loop_enabled = out.is_empty() or at * 2.0 >= next_picture - DRAWN
		if not out.is_empty() and at * 2.0 >= next_picture:
			await _picture(out.path_join("%s_%04d.jpg" % [id, int(at * 2.0)]))
			next_picture += every
		await physics_frame
		steps += 1
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	print("%s: %s; %.0f m in %.0f s, up to %.0f m; slowest over 5 s %.1f m/s at (%.0f, %.0f); fell through the ground %d times" % [
			id, "walked to its end" if problems.is_empty() else ", ".join(problems), at * 2.0, steps / STEPS, highest, slowest, slowest_at.x, slowest_at.y, _walk.falls])
	return problems.is_empty()


## Puts the player on point [param at] of [param line], looking along it.
func _put(line: PackedVector2Array, at: int) -> void:
	var ahead := line[mini(at + 4, line.size() - 1)] - line[maxi(mini(at, line.size() - 5), 0)]
	_walk.go_to("%f,%f" % [line[at].x, line[at].y], rad_to_deg(ahead.angle()) + 90.0)
	for frame in 30:
		await physics_frame


func _picture(file: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(file, 0.9)


func _fail(why: String) -> void:
	printerr("walk_climbs.gd: " + why)
	quit(1)
