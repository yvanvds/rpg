extends SceneTree
## Renders the look test of swimming (#295): the real player in the walk on the continent
## (scenes/debug/world_walk.tscn), who wades into a lake, swims, treads water, dives,
## comes up and comes ashore, as frame sequences for the owner to judge in motion.
##
## Each body ([constant BODIES]) does it once for each view ([constant VIEWS]): "game" is
## the player's own camera; "side" is a camera beside them, half in the water; "cut" is
## the same without the water, which is a thin sheet there, to see how the body lies in it.
##
## It writes <out>/<body>_<view>/frame_NNNN.jpg, and prints for each what it measured: how
## far the middle of the body and the camera moved in a frame at most, how near a toe or a
## hand came to the bed, how often the camera went through the surface, and how near to it
## it was at rest. Join a sequence with ffmpeg, e.g.
##
##     ffmpeg -framerate 30 -i OUT/dwarf_side/frame_%04d.jpg -pix_fmt yuv420p dwarf_side.mp4
##
## It needs a built world, a real renderer, and --fixed-fps, so that every frame is as long:
##
##     xvfb-run -a godot --path . --fixed-fps 30 --resolution 960x540 \
##         -s tools/render_swim_look_test.gd -- --out DIR [--at PLACE|X,Z DEGREES] [--only BODY]... [--view VIEW]... [--river] [--effects]
##
## With --effects it has SDFGI and the other effects on, and not the default settings.

const SCENE := "res://scenes/debug/world_walk.tscn"
const BODIES: Array[String] = ["human", "elf", "dwarf", "gnome", "goblin"]
const VIEWS: Array[String] = ["game", "side", "cut"]
const ACTIONS: Array[StringName] = [&"move_forward", &"move_back", &"move_left", &"move_right", &"sprint", &"jump", &"dive"]
const EFFECTS := {"gi": "sdfgi", "ssao": "medium", "ssil": "high", "ssr": "medium", "contact_shadows": "medium",
	"volumetric_fog": "medium", "screen_aa": "fxaa"}
const ENDS: Array[StringName] = [&"LeftToes", &"RightToes", &"LeftHand", &"RightHand"]
## What the player does: the actions held, the seconds, and what ends it sooner.
const DOES := [
	[[], 0.5, ""], [["move_forward"], 30.0, "swimming"], [["move_forward"], 3.5, ""], [[], 2.5, ""],
	[["move_forward", "sprint"], 2.0, ""], [["move_forward", "dive"], 2.0, ""], [["move_forward"], 2.5, ""], [[], 1.5, ""],
	[["dive"], 2.0, ""], [["move_forward", "jump"], 8.0, "surface"], [["move_forward"], 1.5, ""],
	[["move_back"], 40.0, "standing"], [["move_back"], 3.0, ""], [[], 0.8, ""],
]
## And with --river: into it, along with the stream, up against it, and out.
const DOES_IN_A_RIVER := [
	[[], 0.3, ""], [["move_forward"], 15.0, "swimming"], [["move_forward"], 1.5, ""], [[], 6.0, ""], [["move_left"], 2.0, ""], [["move_right"], 4.0, ""],
	[["move_forward"], 30.0, "standing"], [["move_forward"], 2.5, ""],
]

var _out := ""
## A sandy bank of a lake that gets deep within 20 m.
var _at := "2307,-1318"
var _look := 255.0
var _does := DOES
var _effects := false


func _init() -> void:
	# What it puts somewhere is there at once, and not a physics step later (#354).
	physics_interpolation = false
	var bodies: Array[String] = []
	var views: Array[String] = []
	var args := OS.get_cmdline_user_args()
	while not args.is_empty():
		var value := args[1] if args.size() > 1 else ""
		if args[0] == "--out" and not value.is_empty():
			_out = value
		elif args[0] == "--at" and args.size() > 2:
			_at = value
			_look = args[2].to_float()
			args = args.slice(1)
		elif args[0] == "--only" and value in BODIES:
			bodies.append(value)
		elif args[0] == "--view" and value in VIEWS:
			views.append(value)
		elif args[0] == "--river":
			_does = DOES_IN_A_RIVER
			args = args.slice(1)
			continue
		elif args[0] == "--effects":
			_effects = true
			args = args.slice(1)
			continue
		else:
			_fail("it does not know %s" % args[0])
			return
		args = args.slice(2)
	if _out.is_empty() or DisplayServer.get_name() == "headless":
		_fail("give a folder with --out, and run it under xvfb-run")
		return
	_run.call_deferred(bodies if not bodies.is_empty() else BODIES, views if not views.is_empty() else VIEWS)


func _run(bodies: Array[String], views: Array[String]) -> void:
	for body in bodies:
		for view in views:
			await _render(body, view)
	quit()


func _render(body: String, view: String) -> void:
	var folder := _out.path_join("%s_%s%s" % [body, "river_" if _does == DOES_IN_A_RIVER else "", view])
	DirAccess.make_dir_recursive_absolute(folder)
	var walk: Node3D = load(SCENE).instantiate()
	walk.read_arguments = false
	# The same in every run.
	walk.wind_strength = Wind.FAIR
	(walk.get_node(^"%Player") as Player).capture_mouse = false
	root.add_child(walk)
	if not walk.problem.is_empty():
		_fail(walk.problem)
		return
	var player: Player = walk.player
	player.set_appearance(CharacterAppearance.preset(body))
	walk.go_to(_at, _look)
	player.hud.hide()
	walk.get_node(^"Ui").hide()
	var camera: Camera3D = player.get_node(^"%Camera3D")
	if view != "game":
		camera = Camera3D.new()
		camera.fov = 50.0
		walk.add_child(camera)
		camera.make_current()
	var sheet := _show_a_sheet(walk) if view == "cut" else null
	var skeleton: Skeleton3D = player.get_model().find_children("*", "Skeleton3D", true, false)[0]
	for frame in 20:
		await process_frame
	if _effects:
		root.get_node(^"GameSettings").set_values(EFFECTS)

	var side := player.get_facing().cross(Vector3.UP)
	var shot := 0
	var last_middle := NAN
	var last_eye := NAN
	var was_under := false
	var most := {"middle": 0.0, "camera": 0.0, "crossings": 0, "clear of the bed": INF, "camera to surface": INF}
	var log := PackedStringArray()
	for act: Array in _does:
		for action in ACTIONS:
			if String(action) in act[0]:
				Input.action_press(action)
			else:
				Input.action_release(action)
		var left: float = act[1]
		while left > 0.0:
			left -= 1.0 / 30.0
			if (act[2] == "swimming" and player.swimming) or (act[2] == "standing" and not player.swimming) or (act[2] == "surface" and not player.diving):
				break
			await process_frame
			if view != "game":
				var here := player.water.at(player.global_position)
				var over := maxf(here.surface if here != null else -INF, player.global_position.y + 0.9)
				camera.look_at_from_position(Vector3(player.global_position.x, over + (0.35 if view == "side" else 0.0), player.global_position.z) + side * 3.6,
						Vector3(player.global_position.x, minf(over, player.global_position.y + 1.3), player.global_position.z))
				if sheet != null and here != null:
					sheet.global_position = Vector3(player.global_position.x, here.surface, player.global_position.z)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg(folder.path_join("frame_%04d.jpg" % shot), 0.85)
			shot += 1
			var middle := (skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(&"Hips"))).origin.y
			var eye := camera.global_position.y
			if is_finite(last_middle):
				most.middle = maxf(most.middle, absf(middle - last_middle))
				most.camera = maxf(most.camera, absf(eye - last_eye))
			last_middle = middle
			last_eye = eye
			var clear := INF
			for bone in ENDS:
				var end := (skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone))).origin
				if player.swimming:
					clear = minf(clear, end.y - player.water.ground_at(end))
			most["clear of the bed"] = minf(most["clear of the bed"], clear)
			var there := player.water.at(camera.global_position)
			if there != null:
				most["camera to surface"] = minf(most["camera to surface"], absf(eye - there.surface))
				if (eye < there.surface) != was_under:
					was_under = not was_under
					most.crossings += 1
			var now := player.water.at(player.global_position)
			log.append("%d %s swim=%s dive=%s depth=%.2f origin=%.2f model=%.2f pitch=%.0f hips=%.2f clear=%.2f eye=%.2f v=%.2f %.2f %s" % [shot, act[0], player.swimming, player.diving,
					now.depth() if now != null else 0.0, player.global_position.y - (now.surface if now != null else player.global_position.y),
					player.get_node(^"%Visual").position.y, rad_to_deg(player.get_node(^"%Visual").rotation.x),
					middle - (now.surface if now != null else middle), clear, eye - (there.surface if there != null else eye), Vector2(player.velocity.x, player.velocity.z).length(), player.velocity.y, player.current_animation])
	for action in ACTIONS:
		Input.action_release(action)
	var file := FileAccess.open(folder.path_join("steps.txt"), FileAccess.WRITE)
	file.store_string("\n".join(log))
	print("render_swim_look_test.gd: %s: %d frames, in metres: %s" % [folder, shot, most])
	walk.free()
	await process_frame


## In place of the water, which hides what is in it: a thin sheet at its surface.
func _show_a_sheet(walk: Node3D) -> Node3D:
	walk.water.hide()
	walk.terrain.ocean_enabled = false
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.2, 0.5, 0.8, 0.35)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var sheet := MeshInstance3D.new()
	sheet.mesh = BoxMesh.new()
	(sheet.mesh as BoxMesh).size = Vector3(6.0, 0.01, 6.0)
	sheet.material_override = material
	walk.add_child(sheet)
	return sheet


func _fail(why: String) -> void:
	printerr("render_swim_look_test.gd: " + why)
	quit(1)
