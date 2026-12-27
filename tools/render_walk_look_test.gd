extends SceneTree
## Renders the walk-cadence look test (#51): the real player, in the real
## village, walking and then sprinting in a straight line, as frame
## sequences for the owner to judge in motion. A body moves at the base
## body's speed times the square root of its leg length relative to the base
## body's (Player.body_speed_scale; docs/design/player-character.md), and
## walk and run play at the rate that keeps its feet on the ground, so a
## short-legged body moves slower and steps a little faster than the base
## body.
##
## Each body ([constant BODIES]) is shaped onto the player
## (Player.set_appearance), stood in the square facing its longest clear
## run, and driven by the move_forward and sprint actions: it stands for
## [constant STAND_SEC], walks for [constant WALK_SEC], then sprints for
## [constant SPRINT_SEC]. Each view ([constant VIEWS]) is a separate pass:
## "side" tracks the body from its side, at its hip height (the cadence is
## easiest to read there); "game" is the player's own over-the-shoulder
## camera, as the game shows it. The clock stands at 11:00 and the HUD is
## hidden.
##
## It writes <out>/<body>_<view>/frame_NNNN.png (one per frame, at the
## --fixed-fps rate) and <out>/summary.json (each body's leg scales, leg
## length scale and speed scale, and the speed, playback rate and steps per
## second of its walk and run), and prints the summary. Join a sequence
## with ffmpeg, e.g.
##
##     ffmpeg -framerate 30 -i OUT/dwarf_side/frame_%04d.png -pix_fmt yuv420p dwarf_side.mp4
##
## It needs a real renderer, not --headless, and --fixed-fps, so that every
## frame advances the game by the same time however slowly it renders. From
## the repo root:
##
##     xvfb-run -a godot --path . --fixed-fps 30 --resolution 960x540 \
##         -s tools/render_walk_look_test.gd -- [--out DIR] [--only BODY]... [--view VIEW]...
##
## --out defaults to user://walk_look_test; --only (repeatable) names the
## bodies, --view (repeatable) the views, all by default. The output is a
## review render, not an asset: nothing is committed.

const VILLAGE := preload("res://scenes/world/village.tscn")
const SAVE_ROOT := "user://walk_look_test_saves"

## The bodies: id -> {"race": race id, "sliders": slider id -> value on top
## of the race's preset}. The base body; the presets of the small races; the shortest legs
## the sliders make (a human with leg length and height both at -1).
const BODIES := {
	"base": {"race": "human", "sliders": {}},
	"dwarf": {"race": "dwarf", "sliders": {}},
	"gnome": {"race": "gnome", "sliders": {}},
	"goblin": {"race": "goblin", "sliders": {}},
	"short_human": {"race": "human", "sliders": {"leg_length": -1.0, "height": -1.0}},
}
const VIEWS: Array[String] = ["side", "game"]
const MOVE_ACTIONS: Array[StringName] = [&"move_forward", &"sprint"]

const STAND_SEC := 0.5
const WALK_SEC := 4.0
const SPRINT_SEC := 3.0
## The side camera: this far from the body, square to its path.
const SIDE_DISTANCE := 4.0
const SIDE_FOV := 40.0
## How far, in metres, the longest clear run is looked for, and in how many
## directions.
const PROBE_DISTANCE := 40.0
const PROBE_DIRECTIONS := 24
## How far from the square's centre a run may start, in metres.
const START_OFFSET := 4.0
## Rays at these heights, in metres, must all be clear for a direction to
## count: knee, waist and head of the base body.
const PROBE_HEIGHTS: Array[float] = [0.4, 1.0, 1.6]
## Each clip is a step cycle of two steps.
const STEPS_PER_CYCLE := 2.0


func _init() -> void:
	# What it puts somewhere is there at once, and not a physics step later (#354).
	physics_interpolation = false
	var args := OS.get_cmdline_user_args()
	var out := "user://walk_look_test"
	var bodies: Array[String] = []
	var views: Array[String] = []
	var i := 0
	while i < args.size():
		if args[i] == "--out" and i + 1 < args.size():
			i += 1
			out = args[i]
		elif args[i] == "--only" and i + 1 < args.size():
			i += 1
			if not BODIES.has(args[i]):
				_fail("no body \"%s\" (expected one of %s)" % [args[i], ", ".join(BODIES.keys())])
				return
			bodies.append(args[i])
		elif args[i] == "--view" and i + 1 < args.size():
			i += 1
			if not VIEWS.has(args[i]):
				_fail("no view \"%s\" (expected one of %s)" % [args[i], ", ".join(VIEWS)])
				return
			views.append(args[i])
		else:
			_fail("unknown argument %s" % args[i])
			return
		i += 1
	if DisplayServer.get_name() == "headless":
		_fail("needs a real renderer: run it under xvfb-run, not --headless")
		return
	if bodies.is_empty():
		bodies.assign(BODIES.keys())
	if views.is_empty():
		views = VIEWS.duplicate()
	DirAccess.make_dir_recursive_absolute(out)
	_render_all.call_deferred(out, bodies, views)


func _fail(message: String) -> void:
	push_error("render_walk_look_test.gd: " + message)
	quit(2)


func _render_all(out: String, bodies: Array[String], views: Array[String]) -> void:
	var fps := await _fixed_fps()
	if fps <= 0.0:
		_fail("needs --fixed-fps (e.g. --fixed-fps 30), so every frame is the same game time")
		return
	var clock: Node = root.get_node("GameClock")
	var saves: Node = root.get_node("SaveSystem")
	saves.root_dir = SAVE_ROOT
	clock.paused = true
	clock.day = 1
	clock.set_time(11.0)
	var summary := {}
	for body in bodies:
		for view in views:
			var stats := await _render(out, body, view, fps)
			if stats.is_empty():
				quit(1)
				return
			summary[body] = stats
	var file := FileAccess.open(out.path_join("summary.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(summary, "\t"))
	file.close()
	print("render_walk_look_test.gd: %s" % JSON.stringify(summary, "  "))
	print("render_walk_look_test.gd: wrote %s (%s fps)" % [ProjectSettings.globalize_path(out), fps])
	saves.delete_slot()
	quit(0)


## The frame rate --fixed-fps set, read from the frames' time steps (which
## it makes all the same once the first few have settled), or 0.0 when they
## differ (no --fixed-fps).
func _fixed_fps() -> float:
	var steps: Array[float] = []
	for frame in 12:
		await process_frame
		steps.append(root.get_process_delta_time())
	for step in steps.slice(8):
		if step <= 0.0 or absf(step - steps[8]) > 1e-6:
			return 0.0
	return roundf(1.0 / steps[8])


## Renders [param body] in [param view] to <out>/<body>_<view>/ and returns
## its stats ({} on failure).
func _render(out: String, body: String, view: String, fps: float) -> Dictionary:
	var village: Village = VILLAGE.instantiate()
	var player: Player = village.get_node("%Player")
	player.capture_mouse = false
	root.add_child(village)
	player.hud.visible = false
	for frame in 10:
		await physics_frame

	var looks := CharacterAppearance.preset(BODIES[body].race)
	var sliders: Dictionary = BODIES[body].sliders
	for id: String in sliders:
		var problem := looks.set_value(id, sliders[id])
		if not problem.is_empty():
			push_error("render_walk_look_test.gd: %s: %s" % [body, problem])
			village.free()
			return {}
	if not player.set_appearance(looks):
		push_error("render_walk_look_test.gd: could not shape the player as %s" % body)
		village.free()
		return {}

	var path := _clear_path(village, village.get_place_position("square"))
	var start: Vector3 = path[0]
	var direction: Vector3 = path[1]
	player.global_position = start + Vector3.UP * 0.3
	player.velocity = Vector3.ZERO
	player.look_toward(direction)
	# The player moves relative to its camera: point the camera down the path.
	player.camera_yaw = atan2(-direction.x, -direction.z)
	player.camera_pitch = deg_to_rad(-12.0)
	player._apply_camera_rotation()

	var camera: Camera3D = null
	if view == "side":
		camera = Camera3D.new()
		camera.fov = SIDE_FOV
		village.add_child(camera)
		camera.current = true
	var side := direction.cross(Vector3.UP).normalized()
	var hips := _hip_height(player)

	var dir := out.path_join("%s_%s" % [body, view])
	DirAccess.make_dir_recursive_absolute(dir)
	for old in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(old))
	var frames := int(roundf((STAND_SEC + WALK_SEC + SPRINT_SEC) * fps))
	var stats := {"leg_scales": [], "walk": {}, "run": {}}
	var legs := CharacterAppearance.leg_scales(player.get_model())
	stats.leg_scales = [snappedf(legs.x, 0.001), snappedf(legs.y, 0.001)]
	stats.leg_length_scale = snappedf(CharacterAppearance.leg_length_scale(player.get_model()), 0.001)
	stats.speed_scale = snappedf(player.body_speed_scale(), 0.001)
	for frame in frames:
		var t := frame / fps
		if t >= STAND_SEC:
			Input.action_press(&"move_forward")
		if t >= STAND_SEC + WALK_SEC:
			Input.action_press(&"sprint")
		await process_frame
		if camera != null:
			var at := player.global_position + Vector3.UP * hips
			camera.global_position = at + side * SIDE_DISTANCE
			camera.look_at(at)
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.save_png(dir.path_join("frame_%04d.png" % frame))
		_measure(player, stats)
	for action in MOVE_ACTIONS:
		Input.action_release(action)
	village.free()
	print("render_walk_look_test.gd: wrote %d frames to %s" % [frames, ProjectSettings.globalize_path(dir)])
	return stats


## Notes the playback rate of walk or run, whichever plays, at full speed,
## and the steps per second it makes.
func _measure(player: Player, stats: Dictionary) -> void:
	var animation := player.current_animation
	if animation != &"walk" and animation != &"run":
		return
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	var target := player.body_walk_speed() if animation == &"walk" else player.body_sprint_speed()
	if absf(speed - target) > 0.05:
		return
	var animation_player := CharacterAnimations.find_player(player.get_model())
	var clip := animation_player.get_animation(animation_player.current_animation)
	var rate := animation_player.speed_scale
	stats[animation] = {
		"speed_m_s": snappedf(speed, 0.01),
		"playback_rate": snappedf(rate, 0.01),
		"steps_per_s": snappedf(rate * STEPS_PER_CYCLE / clip.length, 0.01),
	}


## The longest clear straight run near [param square]: [start, direction].
## It starts [constant START_OFFSET] m from the square's centre (where the
## well may be), in one of [constant PROBE_DIRECTIONS] directions, and runs
## in any of them, clear up to [constant PROBE_DISTANCE] m at every
## [constant PROBE_HEIGHTS].
func _clear_path(village: Village, square: Vector3) -> Array:
	var space := village.get_world_3d().direct_space_state
	var best := [square, Vector3.FORWARD]
	var best_run := -1.0
	for s in PROBE_DIRECTIONS:
		var start := square + _direction(s) * START_OFFSET
		for d in PROBE_DIRECTIONS:
			var direction := _direction(d)
			var run := PROBE_DISTANCE
			for height in PROBE_HEIGHTS:
				var origin := start + Vector3.UP * height
				var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * PROBE_DISTANCE)
				var hit := space.intersect_ray(query)
				if not hit.is_empty():
					run = minf(run, origin.distance_to(hit.position))
			if run > best_run:
				best_run = run
				best = [start, direction]
	print("render_walk_look_test.gd: clear run of %.1f m near the square" % best_run)
	return best


func _direction(index: int) -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, TAU * index / PROBE_DIRECTIONS)


## The height of the model's hips above its feet, for the side camera.
func _hip_height(player: Player) -> float:
	var skeleton: Skeleton3D = player.get_model().find_children("*", "Skeleton3D", true, false)[0]
	var hips := skeleton.find_bone(CharacterAppearance.HIPS)
	if hips < 0:
		return 0.9
	var model := player.get_model()
	var at := model.global_transform.affine_inverse() * skeleton.global_transform * skeleton.get_bone_global_rest(hips).origin
	return at.y * model.global_basis.get_scale().y
