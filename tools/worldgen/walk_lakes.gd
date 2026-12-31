extends SceneTree
## Sends the real player through the small lakes (#443; docs/design/world-building.md, "The small lakes"): from one shore into the water, over to the other side, and out of it. Says how
## deep it was, whether they swam, and where they stick:
##
##     XDG_DATA_HOME=DIR/xdg godot --headless --path . --fixed-fps 60 -s tools/worldgen/walk_lakes.gd [-- --only mill_pond]... [--ways 1]
##
## It needs the whole built world. With --ways 4 they go over each lake in four ways, from the south, the west, the north and the east in turn. They run and never jump; where a tree or
## a stone is in the way they go round it, as a player does. Exit code 1 if a lake can't be crossed.

const SCENE := "res://scenes/debug/world_walk.tscn"
const EngineErrors := preload("res://tools/worldgen/engine_errors.gd")
const BuiltRegions := preload("res://tools/worldgen/built_regions.gd")
const STEPS := 60.0  # Physics steps in a second.
const BEFORE := 7.0  # Metres of dry land before the water and behind it.
const DRY := 3.0  # Metres without water after which it is the shore, and no stone in it.
const STUCK := 2.5  # Seconds in which they come no farther, after which they go round what is there.
const ROUND := 1.2  # Seconds that they do.
const TURNS: Array[float] = [70.0, -70.0, 110.0, -110.0, 150.0]  # Degrees that they turn for it, one after another.
const LONGEST := 240.0  # Seconds.

var _walk: Node3D


func _init() -> void:
	physics_interpolation = false
	_run.call_deferred()


func _run() -> void:
	var only := []
	var ways := 1
	var args := OS.get_cmdline_user_args()
	for i in range(0, args.size(), 2):
		if i + 1 < args.size() and args[i] == "--only":
			only.append(args[i + 1])
		elif i + 1 < args.size() and args[i] == "--ways":
			ways = args[i + 1].to_int()
		else:
			return _fail("it does not know %s" % " ".join(args.slice(i, i + 2)))
	var lakes: Array = BuiltRegions.read_json("res://world_build/ground/water.json").get("small_lakes", [])
	var ids := lakes.map(func(lake: Dictionary) -> String: return lake.id)
	for id: String in only:
		if id not in ids:
			return _fail("there is no small lake %s; there are %s" % [id, ", ".join(ids)])
	var errors := EngineErrors.listen()
	root.get_node(^"GameSettings").reset()
	_walk = load(SCENE).instantiate()
	_walk.read_arguments = false
	_walk.with_grass = false
	_walk.start = "-900,-300"
	(_walk.get_node(^"%Player") as Player).capture_mouse = false
	root.add_child(_walk)
	if not _walk.problem.is_empty():
		return _fail(_walk.problem)
	var failed := 0
	for lake: Dictionary in lakes:
		if only.is_empty() or lake.id in only:
			for way in ways:
				failed += int(not await _cross(lake, Vector2.UP.rotated(TAU * way / ways)))
	print("%d of the ways over the lakes can't be gone" % failed if failed > 0 else "All of them can be crossed.")
	var problem: String = errors.problem()
	if not problem.is_empty():
		printerr(problem)
	quit(1 if failed > 0 or not problem.is_empty() else 0)


## Where the shore is from [param middle] on, going [param way]: some metres on dry land behind it.
func _shore(middle: Vector2, way: Vector2) -> Vector2:
	var dry := 0.0
	var at := middle
	while dry < DRY and at.distance_to(middle) < 260.0:
		at += way * 0.5
		dry = dry + 0.5 if _water_at(at) == null else 0.0
	return at + way * (BEFORE - DRY)


func _water_at(at: Vector2) -> WaterLevel.Water:
	return _walk.player.water.at(GroundHeight.on_ground(_walk.terrain, Vector3(at.x, NAN, at.y)))


## Whether the player gets over [param lake], going [param way].
func _cross(lake: Dictionary, way: Vector2) -> bool:
	var player: Player = _walk.player
	var middle := Vector2(lake.at[0], lake.at[1])
	_walk.go_to("%f,%f" % [middle.x, middle.y])
	await physics_frame
	var from := _shore(middle, -way)
	var to := _shore(middle, way)
	_walk.go_to("%f,%f" % [from.x, from.y], rad_to_deg(way.angle()) + 90.0)
	for frame in 30:
		await physics_frame
	var deepest := 0.0
	var swam := 0
	var began := _place_of(player)
	var nearest := began.distance_to(to)
	var since := 0
	var turn := 0
	var round_until := -1
	var step := 0
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	while step < LONGEST * STEPS:
		var here := _place_of(player)
		var away := here.distance_to(to)
		if away < 1.5:
			break
		if away < nearest - 0.25:
			nearest = away
			since = step
		var ahead := (to - here).angle()
		if step < round_until:
			ahead += deg_to_rad(TURNS[(turn - 1) % TURNS.size()])
		elif step - maxi(since, round_until) > STUCK * STEPS:
			if turn >= 2 * TURNS.size():
				break
			turn += 1
			round_until = step + int(ROUND * STEPS * (1 + turn / TURNS.size()))
		player.camera_yaw = -ahead - PI / 2.0
		var water: WaterLevel.Water = player.water.at(player.global_position)
		if water != null:
			deepest = maxf(deepest, water.surface - GroundHeight.at(_walk.terrain, player.global_position))
		swam += int(player.swimming)
		await physics_frame
		step += 1
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	var end := _place_of(player)
	var over := end.distance_to(to) < 1.5
	print("%s, from (%.0f, %.0f): %s; %.0f m in %.0f s, up to %.1f m deep, swam %.0f s, round something %d times, fell through the ground %d times" % [
			lake.id, from.x, from.y, "over it" if over else "STUCK at (%.1f, %.1f), %s" % [end.x, end.y, "swimming" if player.swimming else "on foot"], began.distance_to(to), step / STEPS, deepest,
			swam / STEPS, turn, _walk.falls])
	return over


static func _place_of(player: Player) -> Vector2:
	return Vector2(player.global_position.x, player.global_position.z)


func _fail(why: String) -> void:
	printerr("walk_lakes.gd: " + why)
	quit(1)
