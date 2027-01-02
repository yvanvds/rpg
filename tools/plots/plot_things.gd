extends "res://tools/plots/plot_stuff.gd"
## The things that stand in a garden or a yard (#495; docs/design/plots.md, "The things"), each made anew wherever it stands: no two are the same. Which things there are is in [constant THINGS]; a plot
## (data/plots/<id>.json) names them, and can say more about one in the keys that its function reads from "how".
##
## Each stands with the ground at y = 0 and its front to +Z, and what reaches the ground goes on into it, so that it also stands on a slope.

## What each is; and how it stands: "up" (upright, its feet in the ground), "lies" (as the ground lies there), "wall" (against the house, as high as that says), or "spans" (upright, and each of
## its feet as deep as the ground is there: for what is so large that there is a slope under it).
const THINGS := {
	# Bees.
	"hive": "up", "hive_log": "up", "hive_log_hung": "up", "skep": "up", "hook_tree": "up", "hive_plinth": "up", "hive_half_done": "up",
	# To keep things in.
	"barrel": "lies", "barrel_rack": "up", "tub": "lies", "bucket": "lies", "basket": "lies", "crate": "lies", "churn": "lies", "trough": "up", "planter": "up",
	# To sit on and to work at.
	"bench": "up", "stump": "lies", "table": "up", "workbench": "up", "cork_bench": "up", "chopping_block": "lies", "splitting_block": "lies", "shelter": "up", "hut": "up",
	# Fire.
	"cauldron_rack": "up", "copper": "up", "kettle": "up", "fire_pit": "lies", "barrel_over_fire": "lies", "lantern_post": "up",
	# What a trade has lying about.
	"press": "up", "bottle_rack": "up", "bales": "up", "bleaching_table": "up", "drying_board": "up", "wick_rack": "up", "straw_coils": "lies", "stave_tower": "up", "stave_pile": "up", "hoops": "lies", "sweepings": "lies",
	"beam_stack": "up", "rods": "lies", "sticks_sorted": "up", "firewood": "up", "wheel": "up", "cart": "lies", "harness_rack": "up", "hurdles": "up", "dung_heap": "lies", "haystack": "lies", "cheese_cage": "up", "goose_house": "up", "churn_wall": "up", "tie_rail": "up",
	# Where beasts graze.
	"rubbing_post": "up", "salt_lick": "up", "peg_board": "up", "cowpats": "lies",
	# What belongs to a whole town.
	"well": "up", "oven": "up",
	"slipper_rack": "up", "slate": "up", 
	# Tools, where somebody left them.
	"ladder": "up", "spade": "lies", "fork": "lies", "rake": "lies", "broom": "lies", "watering_can": "lies", "wheelbarrow": "lies", "adze": "lies", "swing": "up", "label": "up", "scarecrow_hat": "up",
	# On a line, and on a wall.
	"washing": "up", "pan_board": "wall", "wall_shelf": "wall",
	# A town on a lake (plot_lake.gd). What "floats" lies on the water, where there is any.
	"boat": "floats", "raft": "floats", "mooring_post": "floats", "water_mark": "floats", "landing_steps": "up", "slip": "up", "oars": "up",
	"net_rack": "up", "net_heap": "lies", "eel_trap": "lies", "fish_rack": "up", "fishing_rods": "up", "reed_tent": "lies", "reed_stack": "lies", "rushes": "lies", "mats": "up",
	"teaching_roof": "up", "scale": "up", "jars": "up", "pond": "lies", "nest_boxes": "up", "hoist": "up", "fog_voice": "up", "tray_rails": "lies", "crane": "lies", "covered": "lies",
	# Round a grand house (plot_grand.gd).
	"stable": "up", "mounting_block": "up", "horse_pump": "up", "yew": "up", "gate_pier": "up", "dovecote": "up", "chair": "up",
	# A town of wheat and horses (plot_town.gd).
	"windmill": "up", "millstone": "lies", "sacks": "up", "weighing": "up", "horseshoe_tree": "up", "anvil": "lies", "grindstone": "up", "wheel_rims": "up", "ploughshares": "up", "iron_daisies": "up", "wooden_horse": "up", "hides": "up",
	"wax_frame": "up", "standing": "up", "bread_rack": "up", "dummy": "up", "left_boot": "lies", "lasts": "up", "booth": "up", "fair_bell": "wall", "bell_post": "up", "nosebag": "wall", "wall_rings": "wall", "boot_sign": "wall", "soles": "lies", "knot_ropes": "wall", "tree_table": "up",
	"stakes": "up", "notice": "up", "sickles": "up", "carriage": "lies", "hare_pier": "up", "sundial": "up", "water_cart": "lies", "horse_boots": "lies", "named_buckets": "up",
	# What the trades along a road have in their yards (plot_trades.gd).
	"wall_wheel": "wall", "tyre_pit": "lies", "bench_wagon": "up", "seasoning": "up", "sheeted": "lies", "bean_spokes": "up", "horse_sling": "up", "sandbox": "lies", "pony_bones": "up", "leg_tub": "up", "bottle_sill": "wall",
	"lime_kiln": "up", "lime_pit": "lies", "sill_stack": "up", "doorstep": "lies", "garden_stone": "lies", "height_pole": "up", "skull_board": "up", "seesaw": "up", "tree_bench": "up",
	"wall_clock": "wall", "hour_bed": "lies", "striking_pump": "up", "tall_table": "up",
	# What those have who reap the wheat (plot_row.gd).
	"barn_table": "up", "skittles": "lies", "wall_board": "wall", "blank_sign": "up", "last_sheaf": "wall", "hop_wall": "wall", "bench_stack": "up", "wall_sickles": "wall", "straw_seam": "wall", "pigsty": "up", "riding_barrel": "up", "flails": "up",
	"hen_course": "lies", "hat_stack": "lies", "rope_wheel": "up", "wall_collars": "wall", "drying_hats": "up", "bared_bales": "wall", "plough": "up", "oak_threshold": "lies", "wall_key": "wall",
	"chaff": "lies", "thresh_rows": "lies", "winnow_sheet": "up",
	# What those have who live at the far end of that, and at its brook (plot_bank.gd).
	"team_stable": "up", "hoof_pond": "lies", "steam": "up", "turnips": "lies", "field_stones": "lies", "cradle_cart": "lies", "crow_perch": "up", "lone_gate": "up", "duck_house": "up",
	"ear_bundles": "up", "hand_mill": "lies", "cat_stool": "up", "tail_line": "up", "traps": "lies", "drainpipe": "lies", "named_cans": "up", "numbered_cart": "lies", "pomace": "lies",
	# The museum of Honeywell (plot_museum.gd).
	"museum_log": "up", "museum_skep": "up", "museum_wall": "up", "museum_pipes": "up", "museum_boot": "lies", "museum_stairs": "up", "museum_chimney": "up", "museum_export": "up", "museum_mayor": "up", "museum_doors": "up", "museum_flying": "lies",
	"museum_clockwork": "up", "museum_invisible": "up", "museum_giant": "up", "museum_fortress": "lies", "museum_machine": "up", "museum_label": "up", "museum_sign": "up", "museum_opinions": "up", "museum_notice": "up", "museum_place": "up",
	# The walking boat of Reedby (plot_punctual.gd).
	"punctual": "spans", "punctual_crane": "spans", "punctual_shin": "up", "punctual_parts": "up", "punctual_drawing": "up", "punctual_boots": "lies",
	# At a race track (plot_clock.gd).
	"lap_clock": "up", "lap_post": "up", "lap_line": "lies",
	"race_stand": "spans", "race_stalls": "spans", "finish_bell": "up", "finish_post": "up", "odds_board": "up", "ferret_pipe": "lies",
	# What stands in the way on it, and says so (plot_jumps.gd).
	"jump_brush": "lies", "jump_shafts": "spans", "jump_oak": "lies", "jump_wash": "lies", "jump_mound": "spans", "jump_barrels": "lies", "course_board": "up",
	# What those have who live at the brook and at that track, and the far house (plot_brook.gd).
	"bay_tub": "up", "dye_trough": "up", "ramp": "up", "tooth_board": "up", "walnut_shells": "lies", "nosebag_hooks": "wall", "sent_crate": "lies", "sunflower": "up", "wash_stones": "lies",
	"lime_tub": "lies", "course_roller": "lies", "six_rails": "lies", "sacked_bell": "lies", "lost_shoes": "lies", "folding_step": "lies", "mended_boots": "lies", "polished_bucket": "lies", "slip_row": "lies",
	"wall_rose": "wall", "bath_pot": "up", "hide_frame": "up", "named_shoes": "wall", "cloth_cart": "lies", "hollyhocks": "up", "stood_slates": "lies",
}
## The pieces of a wash: how wide and long each is, in what colours, and whether it is so large that it is thrown "over" the line.
const WASH := {
	"sheet": {"wide": 1.45, "down": 1.4, "over": true, "colors": ["#e0dbc9", "#d8d0ba", "#d2ccbd", "#e4e0d4"]}, "blanket": {"wide": 1.25, "down": 1.15, "over": true, "colors": ["#8a6f4a", "#6d7a5c", "#8c4f3c", "#5d6877"]},
	"shirt": {"wide": 0.52, "down": 0.98, "colors": ["#cfc6ae", "#8a8f7a", "#a56b4a", "#d9d3c2", "#6f7f8f"]}, "shift": {"wide": 0.64, "down": 1.3, "colors": ["#dcd6c4", "#b9ab8c", "#7d8a6d", "#a8716a"]},
	"trousers": {"wide": 0.42, "down": 1.0, "colors": ["#6b5a45", "#4f5350", "#7a6a50"]}, "stocking": {"wide": 0.095, "down": 0.56, "colors": ["#7c4a3a", "#c4b89a", "#5b6470", "#8a8f7a"]},
	"apron": {"wide": 0.58, "down": 0.68, "colors": ["#cfc7b2", "#7a8794", "#b59a6a"]}, "cloth": {"wide": 0.42, "down": 0.42, "colors": ["#d9d2be", "#b8563f", "#c9b98a", "#8fa0a8"]},
	"towel": {"wide": 0.44, "down": 0.86, "colors": ["#d6ceb8", "#c2b490"]}, "pillow": {"wide": 0.5, "down": 0.68, "colors": ["#e2ddcd", "#d6cfba"]}, "veil": {"wide": 0.56, "down": 0.74, "colors": ["#c7c9bd", "#bfc2b4"]},
	"coat": {"wide": 0.5, "down": 1.28, "colors": ["#453b31", "#4e3d2c", "#45443a", "#5e4636", "#47413c"]},
	"collar": {"wide": 0.3, "down": 0.11, "colors": ["#e6e2d8", "#dedac9"]}, "tablecloth": {"wide": 1.15, "down": 1.05, "over": true, "colors": ["#ddd6c2", "#d9cfae", "#e0dccf"]},
}
const WAX := Color(0.86, 0.63, 0.24)
const WAX_PALE := Color(0.93, 0.86, 0.66)
const LINEN := Color(0.88, 0.86, 0.79)
const CLAY := Color(0.62, 0.34, 0.2)
const WALNUT := Color(0.13, 0.07, 0.035)
const SAND := Color(0.72, 0.6, 0.41)
const CHALK := Color(0.88, 0.88, 0.84)
const PAPER := Color(0.85, 0.79, 0.62)
const COPPER := Color(0.68, 0.36, 0.2)
const WHITEWASH := Color(0.84, 0.83, 0.77)
const GLASS := Color(0.17, 0.27, 0.1)
const EGG := Color(0.86, 0.74, 0.58)
const APPLE := Color(0.62, 0.2, 0.1)
const ONION := Color(0.7, 0.42, 0.18)
const SLATE := Color(0.16, 0.17, 0.18)
const HONEY := Color(0.7, 0.38, 0.05)
const DAUB := Color(0.56, 0.44, 0.29)
const SOOT := Color(0.05, 0.045, 0.04)
const BEES := "res://scripts/world/bees.gd"


## Makes the thing [param id], as [param how] says it is.
func make(id: String, how: Dictionary) -> void:
	call("_" + id, how)


# -- Bees ----------------------------------------------------------------------------

## Bees that come and go by the hole at [param at]; its +Z is the way out. "count" of them, that go so far ("reach"); "home": where they come back to, seen from there.
func _bees(at: Transform3D, count := 34, how := {}) -> void:
	var set := {"count": count}
	set.merge(how)
	moves.append({"script": BEES, "at": at, "set": set, "parts": []})


## Those of a hive that stands among others (#531), with its hole at [param hole]: each has its own number of them, and its own flowers. "bees" says whether anybody lives in it, as [param lived_in] when nobody said so.
## They come out towards [param way], [param count] of them when it is a strong one.
func _colony(hole: Vector3, how: Dictionary, lived_in := true, way := Vector3.BACK, count := 34) -> void:
	if not how.get("bees", lived_in):
		return
	# With chances of their own, so that no hive looks otherwise because it has bees.
	var chance := RandomNumberGenerator.new()
	chance.seed = hash([rng.seed, moves.size(), "bees"])
	var fans := chance.randf_range(0.45, 0.8)
	_bees(Transform3D(Basis(UP, atan2(way.x, way.z)), hole), count, {"busy": chance.randf_range(0.4, 1.0), "reach": [3.5, 5.0, 6.5][chance.randi() % 3], "toward": chance.randf_range(-1.0, 1.0) * (1.15 - fans * 0.6), "fans": fans, "own": chance.randf_range(0.01, 1.0)})


## A hive of boxes: "boxes" of them on each other, under a roof of the kind "roof" ("boards", "gable", "slate" or "straw"), on "legs", or on stones when those are false. Nobody lives in it when "bees" is false.
func _hive(how: Dictionary) -> void:
	var count: int = how.get("boxes", rng.randi_range(1, 3))
	var wide := rng.randf_range(0.39, 0.51)
	var foot := 0.24 if how.get("legs", true) else 0.16
	if how.get("legs", true):
		for x: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				beam(Vector3(x * wide * 0.52, -0.4, z * wide * 0.52), Vector3(x * wide * 0.42, foot, z * wide * 0.42), 0.05, 0.05)
		board(BOARDS, Vector3(-wide * 0.6, foot - 0.02, 0.05), Vector3(wide * 0.6, foot - 0.02, 0.05), wide + 0.2, 0.03, Vector3.BACK)
	else:
		for x: float in [-0.15, 0.16]:
			lump(STONE, Vector3(x, -0.03, 0.0), Vector3(0.22, 0.32, 0.4), 0.06)
		board(BOARDS, Vector3(-wide * 0.6, foot - 0.02, 0.05), Vector3(wide * 0.6, foot - 0.02, 0.05), wide + 0.2, 0.03, Vector3.BACK)
	var y := foot
	for i in count:
		var high := rng.randf_range(0.18, 0.3)
		var turned := Basis(UP, off(0.09))
		for side in 4:
			var way := turned.rotated(UP, side * PI / 2.0)
			for row in 2:
				box(PAINT, way * Vector3(0, 0, wide / 2.0) + UP * (y + high * (0.25 + 0.5 * row)), Vector3(wide + 0.02 * (side % 2), high * 0.49, 0.025), way, 0)
		# A hold on each side to lift it by.
		for side: float in [-1.0, 1.0]:
			box(BOARDS, turned * Vector3(side * (wide / 2.0 + 0.025), 0, 0) + UP * (y + high * 0.62), Vector3(0.03, 0.03, 0.2), turned)
		y += high
	box(IRON, Vector3(off(0.05), foot + 0.03, wide / 2.0 + 0.012), Vector3(0.18, 0.022, 0.012))
	box(BOARDS, Vector3(0, foot + 0.005, wide / 2.0 + 0.06), Vector3(0.3, 0.02, 0.12), Basis(Vector3.RIGHT, 0.12))
	match how.get("roof", "boards"):
		"gable":
			for x: float in [-1.0, 1.0]:
				box(BOARDS, Vector3(x * wide * 0.3, y + 0.1, 0.02), Vector3(wide * 0.82, 0.025, wide + 0.2), Basis(Vector3.BACK, -x * 0.52))
			for z: float in [-1.0, 1.0]:
				box(PAINT, Vector3(0, y + 0.07, z * wide / 2.0), Vector3(wide * 0.62, 0.13, 0.02))
			box(BOARDS, Vector3(0, y + 0.215, 0.02), Vector3(0.07, 0.03, wide + 0.22))
		"slate":
			box("outside/slate", Vector3(0, y + 0.03, 0.02), Vector3(wide + 0.16, 0.035, wide + 0.18), Basis(Vector3.RIGHT, 0.06))
			lump(STONE, Vector3(off(0.08), y + 0.1, off(0.06)), Vector3(0.2, 0.13, 0.17), 0.05)
		"straw":
			lathe("outside/thatch", UP * (y - 0.08), [Vector2(wide * 0.86, 0.0), Vector2(wide * 0.62, 0.16), Vector2(wide * 0.26, 0.34), Vector2(0.05, 0.46), Vector2(0.0, 0.5)], 14)
			ring(ROPE, UP * (y + 0.2), wide * 0.4, 0.012)
		_:
			for x: float in [-1.0, 1.0]:
				box(BOARDS, Vector3(x * wide * 0.32, y + 0.035 - absf(x) * 0.012, 0.02), Vector3(wide * 0.7, 0.028, wide + 0.18), Basis(Vector3.BACK, -x * 0.13 + off(0.03)))
			if rng.randf() < 0.5:
				lump(STONE, Vector3(off(0.08), y + 0.1, off(0.08)), Vector3(0.19, 0.12, 0.15), 0.05)
	solid(UP * (y / 2.0 - 0.1), Vector3(wide + 0.08, y + 0.3, wide + 0.08))
	_colony(Vector3(0, foot + 0.06, wide / 2.0 + 0.07), how)


## One out of a trunk, with a roof of bark and the mark of who it is cut in it; "mark" is which. Nobody lives in it when "bees" is false.
func _hive_log(how: Dictionary) -> void:
	var high := rng.randf_range(0.85, 1.25)
	var wide := rng.randf_range(0.2, 0.26)
	var leans := Vector3(off(0.05), 0, off(0.05))
	_log_with_bees(Vector3(0, 0.1, 0), leans, high, wide, int(how.get("mark", rng.randi_range(0, 8))), how)
	lump(STONE, Vector3(0, -0.12, 0), Vector3(wide * 2.7, 0.46, wide * 2.6), 0.08, 0.02)
	solid_round(UP * -0.2, wide * 2.2, high + 0.4)


func _log_with_bees(foot: Vector3, leans: Vector3, high: float, wide: float, mark: int, how := {}) -> void:
	var top := foot + UP * high + leans
	pole(BARK, PackedVector3Array([foot, foot.lerp(top, 0.3) + off3(0.012), foot.lerp(top, 0.7) + off3(0.012), top]), [wide * 1.06, wide, wide * 0.97, wide * 0.94], 13, true, TIMBER)
	# A board for a door, with the hole in it.
	var middle := foot.lerp(top, 0.45)
	box(TIMBER, middle + Vector3(0, 0, wide * 0.97), Vector3(0.15, high * 0.5, 0.035))
	pole(DARK, PackedVector3Array([middle + Vector3(0, -high * 0.14, wide * 1.0), middle + Vector3(0, -high * 0.14, wide + 0.028)]), [0.02, 0.02], 8)
	# Its mark, cut in the bark beside that.
	for i in 1 + mark % 3:
		box(TIMBER, middle + Vector3(0.12 + 0.03 * i, high * 0.3, wide * 0.8), Vector3(0.012, 0.09, 0.02), Basis(Vector3.BACK, [0.0, 0.5, -0.5][mark / 3 % 3]))
	# A bit of bark and turf over it, that the rain runs off.
	for x: float in [-1.0, 1.0]:
		box(BOARDS, top + Vector3(x * wide * 0.62, 0.07, 0.03), Vector3(wide * 1.45, 0.03, wide * 2.7), Basis(Vector3.BACK, -x * 0.36))
	lump("outside/turf", top + Vector3(0, 0.15, 0.02), Vector3(wide * 1.5, 0.12, wide * 2.2), 0.05, 0.03)
	_colony(middle + Vector3(0, -high * 0.14, wide + 0.06), how)


## The same, on two posts.
func _hive_log_hung(how: Dictionary) -> void:
	var high := rng.randf_range(0.7, 0.9)
	var wide := rng.randf_range(0.17, 0.21)
	for x: float in [-1.0, 1.0]:
		stick(Vector3(x * 0.52, -0.5, 0), Vector3(x * 0.44, 1.95 + off(0.08), off(0.05)), 0.055, 0.04)
		solid_round(Vector3(x * 0.48, 0, 0), 0.12, 1.9)
	stick(Vector3(-0.66, 1.86, 0), Vector3(0.66, 1.9, 0), 0.05, 0.045)
	_log_with_bees(Vector3(0, 0.82, 0), Vector3.ZERO, high, wide, int(how.get("mark", rng.randi_range(0, 8))), how)
	for x: float in [-1.0, 1.0]:
		rope(Vector3(x * wide * 0.7, 0.82 + high * 0.9, 0), Vector3(x * wide * 0.6, 1.87, 0), 0.012)
		ring(ROPE, UP * (0.82 + high * (0.5 + 0.38 * x)), wide * 1.04, 0.012)
	solid(UP * (0.82 + high / 2.0), Vector3(wide * 2.0, high + 0.1, wide * 2.0))


## A hive of straw rope. "good" is how well it was sewn, 0 to 1: the first that somebody makes leans. On a board, or on what is there when "stands" is false. It is empty, for somebody made it to sell or to catch a swarm in, unless "bees" is true.
func _skep(how: Dictionary) -> void:
	var good: float = how.get("good", 0.9)
	var size: float = how.get("size", 1.0) * rng.randf_range(0.93, 1.07)
	var y := 0.02
	if how.get("stands", true):
		for x: float in [-0.17, 0.0, 0.18]:
			stick(Vector3(x, -0.4, -0.12 + 0.3 * float(x == 0.0)), Vector3(x * 0.8, 0.42, -0.1 + 0.24 * float(x == 0.0)), 0.03)
		pole(BOARDS, PackedVector3Array([UP * 0.41, UP * 0.45]), [0.3, 0.3], 14)
		y = 0.45
		solid_round(UP * -0.1, 0.55, 0.56)
	var rolls := 9
	var lean := Vector3(off(1.0), 0, off(1.0)).normalized() * 0.2 * (1.0 - good)
	for i in rolls:
		var t := float(i) / (rolls - 1)
		var wide := (0.225 * sqrt(maxf(1.0 - pow(t * 0.97, 3.2), 0.0)) + 0.012) * (1.0 + off(0.12 * (1.0 - good)))
		var middle := lean * t * t + UP * (y + (0.03 + 0.34 * t) * size)
		if i == 0:
			# The hole that they go in by.
			var path := PackedVector3Array()
			for k in 15:
				var turn := lerpf(PI / 2.0 + 0.24, PI / 2.0 + TAU - 0.24, k / 14.0)
				path.append(middle + Vector3(cos(turn), 0, sin(turn)) * wide * size)
			pole(ROPE, path, [0.026 * size, 0.026 * size], 6)
		else:
			ring(ROPE, middle, wide * size, 0.026 * size, (UP + lean * t).normalized(), 1.0, 6)
	heap(ROPE, UP * y, [Vector2(0.21, 0.02), Vector2(0.215, 0.14), Vector2(0.17, 0.28), Vector2(0.07, 0.36), Vector2(0.0, 0.375)] as Array[Vector2], 0.02, 12, Vector3.ONE * size)
	if good < 0.5:
		tuft(STRAW, lean + UP * (y + 0.36 * size), UP, 0.14, 9, 0.06)
	solid_round(UP * y, 0.42 * size, 0.38 * size)
	_colony(Vector3(0, y + 0.05 * size, 0.29 * size), how, false)


## A low wall that hives stand on, "long" metres; it was made longer when there were more of them.
func _hive_plinth(how: Dictionary) -> void:
	var long: float = how.get("long", 6.0)
	for row in 2:
		var x := -long / 2.0 + rng.randf() * -0.1
		while x < long / 2.0 - 0.05:
			var wide := minf(rng.randf_range(0.24, 0.62), long / 2.0 - x + 0.08)
			lump(STONE, Vector3(x + wide / 2.0, -0.32 + 0.34 * row + off(0.02), off(0.045)), Vector3(wide - 0.015, 0.34 + off(0.03), 0.66 - 0.05 * row + off(0.06)), 0.075, 0.026, Basis.from_euler(Vector3(off(0.03), off(0.1), off(0.03))))
			x += wide
	solid(Vector3(0, -0.12, 0), Vector3(long, 0.62, 0.68))


## The bones of a hive that was a bad idea: three floors, of which one is askew, and a wheel on it.
func _hive_half_done(_how: Dictionary) -> void:
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			beam(Vector3(x * 0.3, 0.0, z * 0.26), Vector3(x * 0.3, 1.2 - 0.25 * float(x > 0 and z > 0), z * 0.26), 0.045, 0.045)
	for i in 3:
		box(BOARDS, Vector3(0, 0.05 + 0.42 * i, 0), Vector3(0.68, 0.03, 0.6), Basis(Vector3.BACK, 0.12 * float(i == 2)))
	for side: float in [-1.0, 1.0]:
		for i in 2:
			box(PAINT, Vector3(side * 0.32, 0.17 + 0.17 * i, 0), Vector3(0.02, 0.16, 0.56))
	# A stair to the second floor, for bees.
	board(BOARDS, Vector3(-0.24, 0.05, 0.31), Vector3(0.18, 0.41, 0.31), 0.05, 0.02, Vector3.UP)
	for i in 6:
		box(BOARDS, Vector3(-0.2 + 0.07 * i, 0.09 + 0.06 * i, 0.36), Vector3(0.07, 0.015, 0.12))
	_wheel_at(Vector3(0.12, 1.08, 0.0), 0.24, 0.05, Basis(UP, 0.4), 6, "outside/brass")
	solid(UP * 0.6, Vector3(0.72, 1.2, 0.66))


## An old trunk that was cut back each year, with hooks in its arms, and two hives on them.
func _hook_tree(how: Dictionary) -> void:
	var top := Vector3(0.18, 2.6, 0.05)
	pole(BARK, PackedVector3Array([UP * -0.5, UP * 0.05, Vector3(0.05, 0.9, 0.02), Vector3(0.1, 1.8, 0.0), top]), [0.5, 0.42, 0.3, 0.3, 0.36], 13)
	for turn: float in [0.3, 1.9, 3.1, 4.3, 5.4]:
		var way := Vector3(cos(turn), 0, sin(turn))
		var long := 1.7 if turn < 4.0 and turn > 1.0 else 1.1
		var end := top + way * long + UP * rng.randf_range(0.5, 0.9)
		pole(BARK, PackedVector3Array([top - UP * 0.25, top + way * 0.4 + UP * 0.12, top + way * long * 0.7 + UP * 0.35, end]), [0.2, 0.14, 0.11, 0.07], 8)
		# It is polled: every few years its rods are cut from the ends of its boughs, and grow again.
		lump(BARK, end, Vector3(0.24, 0.22, 0.24), 0.08, 0.04)
		for i in 13:
			var out := (UP * 1.1 + way * 0.25 + off3(0.75)).normalized()
			var rod := end + out * rng.randf_range(0.75, 1.25)
			stick(end, rod, 0.013, 0.005, BARK, 5)
			leaves(13, func() -> Array:
				var along := rng.randf_range(0.3, 1.04)
				var aside := off3(1.0).slide(out).normalized()
				return [end.lerp(rod, along) + aside * 0.07, (aside + out * 0.4 + UP * 0.4).normalized()], 0.25)
	for turn: float in [1.9, 3.1]:
		var way := Vector3(cos(turn), 0, sin(turn))
		var at := top + way * 1.12 + UP * 0.16
		pole(IRON, PackedVector3Array([at + UP * 0.12, at + Vector3(0.05, -0.06, 0), at + Vector3(0, -0.14, 0), at + Vector3(-0.05, -0.08, 0)]), [0.012, 0.012], 5)
		rope(at + UP * -0.13, at + UP * -0.42, 0.014)
		_log_with_bees(at + UP * -1.15, Vector3.ZERO, 0.66, 0.16, int(turn), how)
		ring(ROPE, at + UP * -0.62, 0.17, 0.012)
	solid_round(UP * -0.2, 0.72, 2.8)


# -- To keep things in ------------------------------------------------------------------

## Of staves and hoops, its belly out. Without a [param lid] it is open, and one sees the staves from within, down to its floor, or to what fills it up to the share [param filled] of its height. Returns how wide it is
## within to each side, there: up to the middle of its staves, so that nothing is open at the edge of what lies in it.
func _staves(foot: Vector3, high: float, wide: float, up := UP, bulge := 0.13, name := TIMBER, metal := false, lid := 0.93, taper := 0.0, filled := 0.0) -> float:
	var count := 15
	if lid > 0.0:
		filled = lid
	var thick := clampf(wide * 0.045, 0.012, 0.024)
	var profile := func(t: float) -> float: return wide / 2.0 * (1.0 - bulge * pow(t * 2.0 - 1.0, 2.0)) * (1.0 + taper * t)
	var aside := up.cross(Vector3(0.12, 0.2, 0.97)).normalized()
	var ahead := aside.cross(up)
	var on := skin.surface(name)
	for k in count:
		var own := skin.piece()
		var starts := Vector2(rng.randf(), rng.randf())
		var ends := off(0.006)
		var rows: Array[PackedInt32Array] = []
		for i in 7:
			var t := i / 6.0
			var row := PackedInt32Array()
			for edge: float in [0.03, 0.97]:
				var turn := TAU * (k + edge) / count
				var out := aside * cos(turn) + ahead * sin(turn)
				row.append(on.add(foot + up * (high * t + ends) + out * profile.call(t), (out + up * bulge * (t * 2.0 - 1.0)).normalized(), up.cross(out), starts + Vector2(wide * PI * edge / count, high * t) / 0.8, 0.0, own, 0.35 * absf(edge - 0.5) + 0.2 * float(i in [0, 6])))
			rows.append(row)
		for i in 6:
			skin._two(on, [rows[i][0], rows[i][1], rows[i + 1][1], rows[i + 1][0]], on.normals[rows[i][0]])
		# The same stave from within, and its end. It is dim down there.
		var steps := 1 if filled > 0.0 else 4 if bulge > 0.0 else 2
		var before := PackedInt32Array()
		for i in steps + 1:
			var t := lerpf(maxf(filled - 0.12, 0.03), 1.0, float(i) / steps)
			var row := PackedInt32Array()
			for edge: float in [0.02, 0.98]:
				var turn := TAU * (k + edge) / count
				var out := aside * cos(turn) + ahead * sin(turn)
				row.append(on.add(foot + up * (high * t + ends) + out * (profile.call(t) - thick), -out, up.cross(out), starts + Vector2(wide * PI * edge / count, high * t) / 0.8, 0.0, own, 0.75 - 0.5 * t))
				on.colors[row[-1]].r = lerpf(0.5, 0.95, t * t)
			if i > 0:
				skin._two(on, [before[0], before[1], row[1], row[0]], -aside * cos(TAU * (k + 0.5) / count) - ahead * sin(TAU * (k + 0.5) / count))
			before = row
		var rim := PackedInt32Array()
		for corner: Array in [[rows[6][0], 0.0], [rows[6][1], 0.0], [before[1], 0.03], [before[0], 0.03]]:
			rim.append(on.add(on.vertices[corner[0]], up, up.cross(aside), on.uvs[corner[0]] + Vector2(0.0, corner[1]), 0.0, own, 0.3))
		skin._two(on, [rim[0], rim[1], rim[2], rim[3]], up)
	# It is dark between the staves: in a skin within them, its corners where theirs are, or it would come out between those.
	var dark_on := skin.surface(DARK)
	var dark_own := skin.piece()
	var last := PackedInt32Array()
	for t: float in [0.02, 0.5, 0.97]:
		var row := PackedInt32Array()
		for k in count + 1:
			var out := aside * cos(TAU * k / count) + ahead * sin(TAU * k / count)
			row.append(dark_on.add(foot + up * high * t + out * (profile.call(t) - minf(0.008, thick / 2.0)), out, up.cross(out), Vector2(wide * PI * k / count, high * t) / 0.8, 0.0, dark_own))
		for k in count if not last.is_empty() else 0:
			skin._two(dark_on, [last[k], last[k + 1], row[k + 1], row[k]], dark_on.normals[last[k]] + dark_on.normals[last[k + 1]])
		last = row
	for t: float in [0.06, 0.24, 0.76, 0.94]:
		var radius: float = profile.call(t) + 0.004
		if metal:
			_hoop(foot + up * high * t, radius, 0.035, up)
		else:
			ring(ROPE if t in [0.24, 0.76] else WICKER, foot + up * high * t, radius + 0.004, 0.011, up)
			ring(WICKER, foot + up * (high * t + 0.02), radius + 0.003, 0.01, up)
	if lid > 0.0:
		for one: Array in [[0.035, -1.0], [lid, 1.0]]:
			_disc(BOARDS, foot + up * high * one[0], profile.call(one[0]) - thick / 2.0, up * one[1])
	elif filled <= 0.0:
		_disc(BOARDS, foot + up * high * 0.03, profile.call(0.03) - thick / 2.0, -up)
		var floor_on := skin.surface(BOARDS)
		var first := floor_on.vertices.size()
		_disc(BOARDS, foot + up * high * 0.07, profile.call(0.07) - thick / 2.0, up)
		for i in range(first, floor_on.vertices.size()):
			floor_on.colors[i].r = 0.6
	return profile.call(filled) - thick / 2.0


func _hoop(middle: Vector3, radius: float, high: float, up: Vector3, name := IRON) -> void:
	lathe(name, middle - up * high / 2.0, [Vector2(radius - 0.003, 0.0), Vector2(radius + 0.004, 0.002), Vector2(radius + 0.004, high - 0.002), Vector2(radius - 0.003, high)], 18, up)


## A flat, round lid that is seen from where [param normal] looks.
func _disc(name: String, middle: Vector3, radius: float, normal: Vector3) -> void:
	var on := skin.surface(name)
	var own := skin.piece()
	var aside := normal.cross(Vector3(0.12, 0.2, 0.97)).normalized()
	var ahead := aside.cross(normal)
	var corners := PackedInt32Array()
	for k in 16:
		var out := (aside * cos(TAU * k / 16.0) + ahead * sin(TAU * k / 16.0)) * radius
		corners.append(on.add(middle + out, normal, aside, Vector2(out.dot(aside), out.dot(ahead)) / float(HouseSkin.TILES[name.get_file()]) + Vector2(0.3, 0.3), 0.0, own, 0.35))
	for k in range(1, 15):
		skin._three(on, corners[0], corners[k], corners[k + 1], normal)


## "size": against that of one for 200 litres. "lying": on its side, with "wedges". "years": the strokes in chalk on it. "open": without a lid; "holds" what is in it then.
func _barrel(how: Dictionary) -> void:
	var size: float = how.get("size", 1.0) * rng.randf_range(0.96, 1.05)
	var high := 0.88 * size
	var wide := 0.66 * size
	var metal: bool = how.get("iron", rng.randf() < 0.4)
	if how.get("lying", false):
		var middle := UP * (wide / 2.0 + 0.03)
		_staves(middle + Vector3(0, 0, -high / 2.0), high, wide, Vector3.BACK, 0.13, TIMBER, metal)
		pole(TIMBER, PackedVector3Array([middle + Vector3(0, wide * 0.49, 0), middle + Vector3(0, wide * 0.49 + 0.03, 0)]), [0.035, 0.03], 8)
		_chalk(middle + Vector3(0, 0.03, high / 2.0 - high * 0.06), int(how.get("years", 0)), 0.14 * size)
		for x: float in [-1.0, 1.0]:
			for z: float in [-0.28, 0.28]:
				box(TIMBER, Vector3(x * wide * 0.33, 0.04, z * size), Vector3(0.14, 0.1, 0.09), Basis(Vector3.BACK, x * 0.5))
		solid(middle, Vector3(wide * 0.9, wide, high))
		return
	var is_open: bool = how.get("open", false)
	var holds: String = how.get("holds", "nothing")
	var within := _staves(UP * -0.01, high, wide, UP, 0.13, TIMBER, metal, 0.0 if is_open else 0.94, 0.0, _full(holds, 0.86))
	if is_open:
		_fill(holds, UP * high * 0.86, within)
	_chalk(Vector3(0, high * 0.6, wide / 2.0 + 0.004), int(how.get("years", 0)), 0.15 * size)
	solid_round(UP * -0.1, wide * 0.97, high + 0.1)


## Strokes in chalk: one for each year.
func _chalk(middle: Vector3, count: int, high: float) -> void:
	tint(CHALK, func() -> void:
		for i in count:
			box(MATTE, middle + Vector3((i - (count - 1) / 2.0) * high * 0.4, off(0.01), 0), Vector3(0.017, high * rng.randf_range(0.85, 1.1), 0.006), Basis(Vector3.BACK, off(0.12))))


## Up to what share of its height something is full that holds [param what] up to [param share]: 0 when it is empty.
func _full(what: String, share: float) -> float:
	return share if what != "nothing" else 0.0


## Whatever is in something round, up to [param middle], and [param radius] wide to each side: into its wall. What lies loose lies on more of the same, or one would look past it to the ground under all of it.
func _fill(what: String, middle: Vector3, radius: float) -> void:
	var below := middle - UP * 0.045
	var bed := func(color: Color) -> void: tint(color, func() -> void: _disc(MATTE, below, radius, UP))
	match what:
		"soil":
			_disc(SOIL, below, radius, UP)
		"eggs", "fish":
			_disc(STRAW, below, radius, UP)
		"sand", "daub", "honey", "wax":
			bed.call({"sand": SAND, "daub": DAUB, "honey": HONEY, "wax": WAX}[what].darkened(0.15))
		"glass":
			bed.call(GLASS.darkened(0.6))
		"apples":
			bed.call(APPLE.darkened(0.4))
		"onions":
			bed.call(ONION.darkened(0.45))
		"cobs":
			bed.call(PAPER.darkened(0.45))
		"walnut":
			tint(WALNUT, func() -> void: _disc(SHINY, below, radius, UP))
		"stockings":
			bed.call(Color(0.2, 0.18, 0.16))
	match what:
		"lime":
			tint(WHITEWASH, func() -> void: _disc(SHINY, middle, radius, UP), 0.0)
		"stockings":
			# One of each, and no two that belong together (#570).
			for i in ceili(radius * 62.0):
				var at := middle + Vector3(off(radius * 0.68), rng.randf_range(-0.02, 0.05), off(radius * 0.68))
				var turn := rng.randf() * TAU
				var way := Vector3(cos(turn), 0, sin(turn)) * 0.11
				tint([Color(0.66, 0.62, 0.52), Color(0.25, 0.27, 0.33), Color(0.42, 0.2, 0.17), Color(0.5, 0.45, 0.37), Color(0.3, 0.33, 0.24)][i % 5], func() -> void: pole(MATTE, PackedVector3Array([at - way, at + UP * 0.025, at + way * 0.8, at + way * 0.8 + Vector3(-way.z, -0.01, way.x) * 0.7]), [0.026, 0.034], 6))
		"water":
			_disc(WATER, middle, radius, UP)
		"sand", "daub", "honey", "wax":
			var color: Color = {"sand": SAND, "daub": DAUB, "honey": HONEY, "wax": WAX}[what]
			tint(color, func() -> void: heap(SHINY if what == "honey" else MATTE, middle - UP * 0.03, [Vector2(radius, 0.0), Vector2(radius * 0.6, 0.02 + 0.05 * float(what == "sand")), Vector2(0.0, 0.03 + 0.07 * float(what == "sand"))] as Array[Vector2], 0.08, 12))
		"soil":
			heap(SOIL, middle - UP * 0.04, [Vector2(radius, 0.0), Vector2(radius * 0.6, 0.05), Vector2(0.0, 0.07)] as Array[Vector2], 0.1, 12)
		"eggs":
			heap(STRAW, middle - UP * 0.05, [Vector2(radius, 0.0), Vector2(radius * 0.5, 0.03), Vector2(0.0, 0.02)] as Array[Vector2], 0.2, 10)
			_balls(middle, radius * 0.6, 7, Vector3(0.05, 0.062, 0.05), EGG)
		"glass":
			tint(GLASS, func() -> void:
				for i in 44:
					box(SHINY, middle + Vector3(off(radius * 0.72), off(0.03), off(radius * 0.72)), Vector3(rng.randf_range(0.03, 0.08), rng.randf_range(0.03, 0.07), 0.005), Basis.from_euler(off3(1.6))), 0.4)
		"apples":
			_balls(middle, radius * 0.75, 16, Vector3.ONE * 0.075, APPLE)
		"onions":
			_balls(middle, radius * 0.75, 15, Vector3(0.075, 0.065, 0.075), ONION)
		"walnut":
			# Shells, in what one gets when they have lain in water for a week: it makes a chestnut black (#506).
			tint(WALNUT.lightened(0.12), func() -> void:
				for i in 26:
					lump(MATTE, middle + Vector3(off(radius * 0.66), -0.03 + off(0.008), off(radius * 0.66)), Vector3(0.04, 0.022, 0.033), 0.011, 0.004, Basis.from_euler(off3(0.5))), 0.3)
		"fish":
			heap(STRAW, middle - UP * 0.05, [Vector2(radius * 0.97, 0.0), Vector2(radius * 0.55, 0.035), Vector2(0.0, 0.03)] as Array[Vector2], 0.2, 10)
			call("_fish_heap", middle, radius * 0.93)
		"cobs":
			tint(PAPER, func() -> void:
				for i in 9:
					box(MATTE, middle + Vector3(off(radius * 0.45), 0.02 * (i % 3), off(radius * 0.45)), Vector3(0.18, 0.07, 0.06), Basis.from_euler(off3(1.0))), 0.15)


func _balls(middle: Vector3, radius: float, count: int, size: Vector3, color: Color) -> void:
	tint(color, func() -> void:
		for i in count:
			var away := radius * sqrt((i + 0.5) / count)
			var turn := i * 2.39996
			lathe(SHINY, middle + Vector3(cos(turn) * away, 0.03 * (1.0 - float(i) / count) - size.y * 0.3, sin(turn) * away), [Vector2(0.0, 0.0), Vector2(size.x * 0.4, size.y * 0.15), Vector2(size.x * 0.5, size.y * 0.5), Vector2(size.x * 0.33, size.y * 0.88), Vector2(0.0, size.y)], 7), 0.16)


## A low, open tub: "holds" something, with a "cloth" over it when there is one.
func _tub(how: Dictionary) -> void:
	var size: float = how.get("size", 1.0) * rng.randf_range(0.94, 1.06)
	var wide := 0.62 * size
	var high := 0.46 * size
	var holds: String = how.get("holds", "nothing")
	var within := _staves(UP * -0.01, high, wide, UP, 0.0, TIMBER, how.get("iron", false), 0.0, 0.1, 0.9 if how.get("cloth", false) else _full(holds, 0.84))
	if how.get("cloth", false):
		var color: Color = LINEN.darkened(rng.randf() * 0.12)
		var chance := rng.randf() * 9.0
		cloth(func(u: float, v: float) -> Vector4:
			var at := Vector2(u - 0.5, v - 0.5) * 1.05 * size
			var away := at.length()
			var rim := wide * 0.55
			# It goes over the ends of the staves before it falls, or they would come through it between two of its corners.
			var falls := maxf(away - rim - 0.05, 0.0)
			var held := at if away < rim else at.normalized() * (rim + 0.042 + 0.012 * sin(at.angle() * 9.0 + chance))
			return Vector4(held.x, high + 0.024 - 0.03 * (1.0 - away / rim) * float(away < rim) - falls * 0.9, held.y, 0.02 * falls), 12, 12, color)
		ring(ROPE, UP * (high - 0.06), wide * 0.55 + 0.05, 0.008)
	else:
		_fill(holds, UP * high * 0.84, within)
	solid_round(UP * -0.1, wide * 1.05, high + 0.1)


## A bucket of staves with a bail; "holds" something: also "paint", or "flowers", which the plot puts in it.
func _bucket(how: Dictionary) -> void:
	var size: float = how.get("size", 1.0)
	var wide := 0.27 * size
	var high := 0.29 * size
	var holds: String = how.get("holds", "nothing")
	var within := _staves(UP * 0.0, high, wide, UP, 0.0, TIMBER, how.get("iron", true), 0.0, 0.14, _full(holds, 0.8))
	for x: float in [-1.0, 1.0]:
		box(TIMBER, Vector3(x * wide * 0.56, high + 0.02, 0), Vector3(0.022, 0.09, 0.05))
	var tilt := 1.25 if rng.randf() < 0.5 else -1.25
	var path := PackedVector3Array()
	for i in 9:
		var turn := PI * i / 8.0
		path.append(Vector3(cos(turn) * wide * 0.56, high + 0.03, 0) + Basis(Vector3.RIGHT, tilt) * Vector3(0, sin(turn) * wide * 0.62, 0))
	pole(IRON, path, [0.006, 0.006], 5, false)
	if holds == "paint":
		tint(Color(how.get("color", "#3a5f8a")), func() -> void: _disc(SHINY, UP * high * 0.8, within, UP), 0.0)
	else:
		_fill(holds if holds != "flowers" else "water", UP * high * 0.8, within)
	solid_round(Vector3.ZERO, wide * 1.1, high)


## Woven of willow: "wide" metres; "holds" something.
func _basket(how: Dictionary) -> void:
	var wide: float = how.get("wide", 0.42)
	var high := wide * rng.randf_range(0.55, 0.7)
	var holds: String = how.get("holds", "nothing")
	_woven(Vector3.ZERO, wide, high, holds == "nothing")
	ring(WICKER, UP * high, wide * 0.52, 0.018, UP, 1.0, 6)
	if how.get("handle", true):
		var path := PackedVector3Array()
		for i in 9:
			path.append(Vector3(cos(PI * i / 8.0) * wide * 0.5, high * 0.9 + sin(PI * i / 8.0) * wide * 0.55, 0))
		pole(WICKER, path, [0.016, 0.016], 6, false)
	_fill(holds, UP * high * 0.85, wide * 0.485)
	solid_round(Vector3.ZERO, wide, high)


## Rods round each other, up to [param high]. When it [param is_empty] one sees the rods of its floor too.
func _woven(foot: Vector3, wide: float, high: float, is_empty := false) -> void:
	var rows := ceili(high / 0.035)
	# It is dark between the rods, in a skin through the middle of them.
	var on := skin.surface(DARK)
	var own := skin.piece()
	var last := PackedInt32Array()
	for i in 4:
		var t := i / 3.0
		var row := PackedInt32Array()
		for k in 17:
			var out := Vector3(cos(TAU * k / 16.0), 0, sin(TAU * k / 16.0))
			row.append(on.add(foot + out * wide * lerpf(0.43, 0.5, sin(t * PI / 2.0)) + UP * lerpf(0.012, high, t), out, UP.cross(out), Vector2(wide * PI * k / 16.0, high * t) / 0.8, 0.0, own))
		for k in 16 if i > 0 else 0:
			skin._two(on, [last[k], last[k + 1], row[k + 1], row[k]], on.normals[last[k]] + on.normals[last[k + 1]])
		last = row
	if is_empty:
		_disc(DARK, foot + UP * 0.012, wide * 0.43, UP)
		var of := skin.surface(WICKER)
		var first := of.vertices.size()
		for i in 4:
			var out := Vector3(cos(PI * i / 4.0 + 0.2), 0, sin(PI * i / 4.0 + 0.2)) * wide * 0.42
			pole(WICKER, PackedVector3Array([foot + out + UP * 0.03, foot + UP * 0.036, foot - out + UP * 0.03]), [0.012, 0.012, 0.012], 4, false)
		var away := wide * 0.41
		while away > 0.03:
			var path := PackedVector3Array()
			for k in 13:
				var turn := TAU * k / 12.0 + away * 40.0
				path.append(foot + Vector3(cos(turn), 0, sin(turn)) * away + UP * (0.026 + (0.007 if k % 2 == 0 else -0.004)))
			pole(WICKER, path, [0.016, 0.016], 4, false)
			away -= 0.03
		for i in range(first, of.vertices.size()):
			of.colors[i].r = 0.75
	for row in rows:
		var t := float(row) / rows
		var path := PackedVector3Array()
		var radius := wide * lerpf(0.43, 0.5, sin(t * PI / 2.0))
		for k in 17:
			var turn := TAU * k / 16.0
			path.append(foot + Vector3(cos(turn), 0, sin(turn)) * (radius + (0.007 if (k + row) % 2 == 0 else -0.004)) + UP * (high * t + 0.015))
		pole(WICKER, path, [0.017, 0.017], 4, false)


## "text" is painted on its side, its capitals as high as "letters", by "hand" (HandWords).
func _crate(how: Dictionary) -> void:
	var size := Vector3(how.get("long", 0.9), how.get("high", 0.55), how.get("wide", 0.6))
	for side: float in [-1.0, 1.0]:
		for row in 3:
			var y: float = size.y * (row + 0.5) / 3.0
			box(BOARDS, Vector3(0, y, side * size.z / 2.0), Vector3(size.x, size.y / 3.0 - 0.012, 0.02), Basis.IDENTITY, -1, 0.0, side > 0.0 and how.has("text"))
			box(BOARDS, Vector3(side * size.x / 2.0, y, 0), Vector3(0.02, size.y / 3.0 - 0.012, size.z))
		for x: float in [-1.0, 1.0]:
			box(TIMBER, Vector3(x * (size.x / 2.0 - 0.04), size.y / 2.0, side * (size.z / 2.0 + 0.018)), Vector3(0.06, size.y, 0.02))
	for i in 3:
		box(BOARDS, Vector3(0, size.y + 0.01, size.z * (i - 1) / 3.0), Vector3(size.x + 0.02, 0.02, size.z / 3.0 - 0.01), Basis(UP, 0.12 * float(i == 2 and how.get("loose", false))))
	if how.has("text"):
		# Between the two posts that hold its boards.
		say(how.text, Transform3D(Basis(Vector3.BACK, 0.03), Vector3(0, size.y * 0.5, size.z / 2.0 + 0.014)), Vector2(size.x - 0.14, size.y), how.get("letters", 0.1), how.get("hand", "brush"), "paint", Color(0.32, 0.06, 0.04))
	solid(UP * size.y / 2.0, size)


## For milk, of tin; "upside": upside down, to dry.
func _churn(how: Dictionary) -> void:
	var high := rng.randf_range(0.56, 0.64)
	var profile: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.16, 0.0), Vector2(0.17, 0.03), Vector2(0.17, 0.36), Vector2(0.155, 0.42), Vector2(0.09, 0.48), Vector2(0.09, high - 0.05), Vector2(0.115, high), Vector2(0.105, high), Vector2(0.08, high - 0.06), Vector2(0.0, high - 0.08)]
	var foot: Vector3 = how.get("foot", Vector3.ZERO)
	tint(Color(0.55, 0.56, 0.55), func() -> void: lathe(SHINY, foot + UP * (high if how.get("upside", false) else 0.0), profile, 14, UP * (-1.0 if how.get("upside", false) else 1.0)))
	solid_round(foot, 0.33, high)


## Of "stone", or a hollow log ("wood"); "holds": "water", or "bramble" that soaks in it.
func _trough(how: Dictionary) -> void:
	var long: float = how.get("long", 1.9)
	var wide := 0.6
	var high := 0.55
	var name: String = STONE if how.get("of", "stone") == "stone" else TIMBER
	if name == STONE:
		for side: float in [-1.0, 1.0]:
			lump(name, Vector3(0, high / 2.0 - 0.15 + off(0.012), side * (wide / 2.0 - 0.06)), Vector3(long, high + 0.3, 0.17), 0.085, 0.045)
			lump(name, Vector3(side * (long / 2.0 - 0.07), high / 2.0 - 0.15 + off(0.012), 0), Vector3(0.18, high + 0.3, wide), 0.09, 0.045)
	else:
		for side: float in [-1.0, 1.0]:
			board(TIMBER, Vector3(-long / 2.0, high * 0.62, side * 0.24), Vector3(long / 2.0, high * 0.62, side * 0.24), 0.36, 0.05, UP + Vector3(0, 0, side * 0.35))
			box(TIMBER, Vector3(side * (long / 2.0 - 0.1), high * 0.6, 0), Vector3(0.05, 0.36, 0.44))
			beam(Vector3(side * long * 0.32, -0.4, -0.22), Vector3(side * long * 0.32, high * 0.45, -0.16), 0.08, 0.08)
			beam(Vector3(side * long * 0.32, -0.4, 0.22), Vector3(side * long * 0.32, high * 0.45, 0.16), 0.08, 0.08)
			box(TIMBER, Vector3(side * long * 0.32, high * 0.4, 0), Vector3(0.09, 0.07, 0.56))
	var holds: String = how.get("holds", "water")
	if holds == "daub":
		_dried_daub(Vector2(long / 2.0 - 0.12, wide / 2.0 - 0.09), high * 0.8)
	var on := skin.surface(WATER)
	var first := on.vertices.size()
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)] if holds != "daub" else []:
		var at := Vector3(corner.x * (long / 2.0 - 0.1), high * 0.84, corner.y * (wide / 2.0 - 0.09))
		_corner(on, at, UP, Vector2(at.x, at.z), Vector2(0, 0.5), Color.WHITE)
	if holds != "daub":
		on.indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
	if holds == "bramble":
		for i in 16:
			var x := off(long * 0.3)
			var z := off(0.15)
			var turn := off(0.4)
			stick(Vector3(x - 0.42, high * 0.86 + rng.randf() * 0.05, z - turn * 0.2), Vector3(x + 0.42, high * 0.86 + rng.randf() * 0.09, z + turn * 0.2), 0.008, 0.005, WICKER, 5)
	solid(UP * (high / 2.0 - 0.1), Vector3(long, high + 0.2, wide))


## Clay and straw that dried in a trough, with the prints of small, bare feet that went from one end to the other.
func _dried_daub(half: Vector2, high: float) -> void:
	tint(DAUB, func() -> void:
		var steps := [Vector2(-0.75, 0.05), Vector2(-0.42, -0.07), Vector2(-0.1, 0.06), Vector2(0.24, -0.05), Vector2(0.58, 0.06)]
		var height := func(at: Vector2) -> float:
			var low := 0.012 * sin(at.x * 9.0) * sin(at.y * 13.0)
			for i in steps.size():
				var foot := Vector2(steps[i].x * half.x, steps[i].y)
				low -= 0.035 * (1.0 - smoothstep(0.75, 1.0, ((at - foot) / Vector2(0.095, 0.04)).length()))
				for toe in 4:
					low -= 0.025 * (1.0 - smoothstep(0.6, 1.0, (at - foot - Vector2(0.112, -0.03 + 0.02 * toe)).length() / 0.012))
			return high + low
		skin.sheet(MATTE, HouseSkin.lines(-half.x, half.x, 0.022), HouseSkin.lines(-half.y, half.y, 0.02), height, true, Callable(), HouseSkin.SEEN))


## Half a barrel to grow something in, on four "wheels" when it is to go after the sun.
func _planter(how: Dictionary) -> void:
	var size: float = how.get("size", 1.0)
	var y := 0.17 if how.get("wheels", false) else 0.0
	var within := _staves(UP * y, 0.4 * size, 0.72 * size, UP, 0.0, TIMBER, true, 0.0, 0.08, 0.9)
	_fill("soil", UP * (y + 0.37 * size), within)
	if how.get("wheels", false):
		for z: float in [-1.0, 1.0]:
			beam(Vector3(-0.36 * size, 0.13, z * 0.2 * size), Vector3(0.36 * size, 0.13, z * 0.2 * size), 0.06, 0.05)
			for x: float in [-1.0, 1.0]:
				_solid_wheel(Vector3(x * 0.36 * size, 0.11, z * 0.2 * size), 0.12, 0.045)
	solid_round(UP * -0.05, 0.76 * size, y + 0.42 * size)


func _solid_wheel(middle: Vector3, radius: float, thick: float) -> void:
	pole(BOARDS, PackedVector3Array([middle - Vector3(thick / 2.0, 0, 0), middle + Vector3(thick / 2.0, 0, 0)]), [radius, radius], 14)
	pole(IRON, PackedVector3Array([middle - Vector3(thick / 2.0 + 0.015, 0, 0), middle + Vector3(thick / 2.0 + 0.015, 0, 0)]), [0.02, 0.02], 7)


# -- To sit on and to work at ----------------------------------------------------------------

## "of": "plank" on trestles, "backed", "log", "stones", "hollow" (worn by who sits there), or "low", for people of no size.
func _bench(how: Dictionary) -> void:
	var of: String = how.get("of", "plank")
	var long: float = how.get("long", 1.7)
	var high := 0.24 if of == "low" else 0.46
	match of:
		"log":
			pole(BARK, PackedVector3Array([Vector3(-long / 2.0, high - 0.17, 0), Vector3(0, high - 0.16, 0.02), Vector3(long / 2.0, high - 0.18, 0)]), [0.19, 0.17], 11, true, TIMBER)
			board(TIMBER, Vector3(-long / 2.0 + 0.01, high - 0.01, 0), Vector3(long / 2.0 - 0.01, high - 0.01, 0), 0.31, 0.05, Vector3.BACK)
			for x: float in [-1.0, 1.0]:
				lump(STONE, Vector3(x * long * 0.33, 0.0, 0), Vector3(0.26, 0.5, 0.4), 0.07)
		"stones":
			for x: float in [-1.0, 1.0]:
				lump(STONE, Vector3(x * long * 0.36, high / 2.0 - 0.2, 0), Vector3(0.3, high + 0.32, 0.38), 0.05)
			board(BOARDS, Vector3(-long / 2.0, high - 0.02, 0), Vector3(long / 2.0, high - 0.02, 0), 0.4, 0.06, Vector3.BACK)
		_:
			for z: float in [-0.1, 0.1] if of != "low" else [0.0]:
				board(BOARDS, Vector3(-long / 2.0, high - (0.015 if of == "hollow" else 0.0), z), Vector3(long / 2.0, high, z), 0.19 if of != "low" else 0.24, 0.045, Vector3.BACK)
			for x: float in [-1.0, 1.0]:
				for z: float in [-1.0, 1.0]:
					beam(Vector3(x * long * 0.4, -0.35, z * 0.19), Vector3(x * long * 0.37, high - 0.02, z * 0.12), 0.055, 0.05)
				beam(Vector3(x * long * 0.39, high * 0.4, -0.16), Vector3(x * long * 0.39, high * 0.4, 0.16), 0.04, 0.04)
			if of == "backed":
				for x: float in [-1.0, 1.0]:
					beam(Vector3(x * long * 0.4, high - 0.1, -0.2), Vector3(x * long * 0.4, high + 0.48, -0.31), 0.05, 0.045)
					beam(Vector3(x * long * 0.4, high + 0.22, -0.26), Vector3(x * long * 0.42, high + 0.2, 0.17), 0.045, 0.05)
					beam(Vector3(x * long * 0.42, high, 0.15), Vector3(x * long * 0.42, high + 0.2, 0.15), 0.04, 0.04)
				for i in 2:
					board(BOARDS, Vector3(-long / 2.0, high + 0.22 + 0.19 * i, -0.25 - 0.04 * i), Vector3(long / 2.0, high + 0.22 + 0.19 * i, -0.25 - 0.04 * i), 0.15, 0.025, UP + Vector3(0, 0, -0.2))
	solid(UP * (high / 2.0 - 0.1), Vector3(long, high + 0.22, 0.42))
	if of == "backed":
		solid(Vector3(0, high + 0.25, -0.26), Vector3(long, 0.5, 0.08))


func _stump(how: Dictionary) -> void:
	var high: float = how.get("high", 0.46)
	var wide: float = how.get("wide", rng.randf_range(0.36, 0.46))
	pole(BARK, PackedVector3Array([UP * -0.2, UP * 0.04, UP * high * 0.6, UP * high]), [wide * 0.66, wide * 0.55, wide * 0.5, wide * 0.48], 12, true, TIMBER)
	solid_round(UP * -0.1, wide, high + 0.1)


## A table of boards on trestles.
func _trestles(long: float, wide: float, high: float, name := BOARDS) -> void:
	var rows := ceili(wide / 0.24)
	for i in rows:
		var z := (i + 0.5) / rows * wide - wide / 2.0
		board(name, Vector3(-long / 2.0 + off(0.02), high - 0.02, z), Vector3(long / 2.0 + off(0.02), high - 0.02, z), wide / rows - 0.006, 0.04, Vector3.BACK)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			beam(Vector3(x * long * 0.38, -0.4, z * wide * 0.46), Vector3(x * long * 0.36, high - 0.04, z * wide * 0.3), 0.06, 0.055)
		beam(Vector3(x * long * 0.37, high * 0.45, -wide * 0.4), Vector3(x * long * 0.37, high * 0.45, wide * 0.4), 0.05, 0.05)
	beam(Vector3(-long * 0.37, high * 0.42, 0), Vector3(long * 0.37, high * 0.42, 0), 0.05, 0.05, UP)
	solid(UP * (high / 2.0 - 0.1), Vector3(long, high + 0.2, wide))


func _table(how: Dictionary) -> void:
	_trestles(how.get("long", 1.8), how.get("wide", 0.75), how.get("high", 0.8))


## One of a wheelwright: a vice, a plane, a saw, shavings, and with "drawing" a sheet pinned up behind it.
func _workbench(how: Dictionary) -> void:
	_trestles(2.2, 0.75, 0.88, TIMBER)
	box(TIMBER, Vector3(-0.8, 0.72, 0.45), Vector3(0.36, 0.26, 0.1))
	pole(TIMBER, PackedVector3Array([Vector3(-0.8, 0.74, 0.4), Vector3(-0.8, 0.74, 0.68)]), [0.03, 0.03], 8)
	pole(TIMBER, PackedVector3Array([Vector3(-0.98, 0.7, 0.64), Vector3(-0.62, 0.78, 0.64)]), [0.013, 0.013], 6)
	box(TIMBER, Vector3(0.1, 0.925, 0.12), Vector3(0.3, 0.07, 0.075), Basis(UP, 0.3))
	box(IRON, Vector3(0.12, 0.98, 0.12), Vector3(0.03, 0.08, 0.05), Basis(Vector3.BACK, -0.5))
	board(IRON, Vector3(0.45, 0.9, -0.1), Vector3(1.0, 0.9, -0.2), 0.11, 0.004, Vector3.BACK)
	pole(TIMBER, PackedVector3Array([Vector3(0.36, 0.91, -0.08), Vector3(0.48, 0.91, -0.1)]), [0.022, 0.022], 6)
	_mallet(Vector3(-0.3, 0.93, -0.12), 0.7)
	for i in 34:
		tint(Color(0.8, 0.64, 0.42), func() -> void: ring(MATTE, Vector3(off(0.9), 0.9 if i % 3 == 0 else 0.02, off(0.3) if i % 3 == 0 else 0.4 + off(0.5)), rng.randf_range(0.015, 0.035), 0.006, off3(1.0).normalized(), rng.randf_range(0.6, 0.95), 3))
	if how.get("drawing", false):
		for x: float in [-1.0, 1.0]:
			beam(Vector3(x * 0.72, 0.86, -0.34), Vector3(x * 0.72, 1.75, -0.36), 0.05, 0.04)
		board(BOARDS, Vector3(-0.85, 1.45, -0.32), Vector3(0.85, 1.45, -0.32), 0.62, 0.02)
		cloth(func(u: float, v: float) -> Vector4: return Vector4(0.32 - 0.64 * u, 1.7 - 0.5 * v, -0.3 + 0.01 * sin(u * 5.0) + 0.03 * v * u, 0.01 * v), 4, 4, PAPER)
		tint(Color(0.12, 0.13, 0.25), func() -> void:
			for line: Array in [[Vector2(-0.18, 1.3), Vector2(0.16, 1.3)], [Vector2(-0.18, 1.3), Vector2(-0.18, 1.55)], [Vector2(0.16, 1.3), Vector2(0.16, 1.55)], [Vector2(-0.2, 1.55), Vector2(0.0, 1.65)], [Vector2(0.0, 1.65), Vector2(0.18, 1.55)], [Vector2(-0.18, 1.42), Vector2(0.16, 1.42)], [Vector2(-0.1, 1.3), Vector2(0.1, 1.42)]]:
				pole(MATTE, PackedVector3Array([Vector3(line[0].x, line[0].y, -0.277), Vector3(line[1].x, line[1].y, -0.277)]), [0.004, 0.004], 4))
		ring(MATTE, Vector3(0.02, 1.36, -0.277), 0.05, 0.004, Vector3.BACK)


func _mallet(at: Vector3, turn: float) -> void:
	var turned := Basis(UP, turn)
	box(TIMBER, at + UP * 0.01, Vector3(0.1, 0.09, 0.15), turned)
	pole(TIMBER, PackedVector3Array([at, at + turned * Vector3(0.32, -0.01, 0)]), [0.015, 0.017], 6)


## Where bottles are filled: corks in a bowl, a mallet, bottles in a row, and a funnel.
func _cork_bench(_how: Dictionary) -> void:
	_trestles(1.9, 0.6, 0.84)
	for at in PlotHand.next_to(Vector2(-0.35, -0.1), 9, 0.1, func(at: Vector2) -> bool: return at.x > -0.85 and at.x < 0.15 and absf(at.y) < 0.24 and at.distance_to(Vector2(-0.72, 0.16)) > 0.15, rng):
		_bottle(Vector3(at.x, 0.84, at.y), UP)
	_bottle(Vector3(-0.1, 0.885, 0.21), Vector3(1, 0.02, 0.35).normalized())
	_mallet(Vector3(0.35, 0.89, 0.12), 0.4)
	tint(CLAY, func() -> void: lathe(MATTE, Vector3(0.7, 0.84, -0.05), [Vector2(0.06, 0.0), Vector2(0.13, 0.06), Vector2(0.14, 0.09), Vector2(0.125, 0.085), Vector2(0.0, 0.05)], 14))
	tint(Color(0.7, 0.5, 0.3), func() -> void:
		for i in 22:
			var at := Vector3(0.7 + off(0.08), 0.92 + off(0.01), -0.05 + off(0.08)) if i < 14 else Vector3(0.3 + off(0.5), 0.86, off(0.24))
			var way := off3(1.0).normalized()
			pole(MATTE, PackedVector3Array([at, at + way * 0.035]), [0.011, 0.011], 6), 0.2)
	tint(COPPER, func() -> void: lathe(SHINY, Vector3(-0.72, 0.84, 0.16), [Vector2(0.09, 0.0), Vector2(0.085, 0.01), Vector2(0.02, 0.09), Vector2(0.012, 0.17), Vector2(0.0, 0.17)], 12))


func _bottle(at: Vector3, up: Vector3, size := 1.0) -> void:
	tint(GLASS.lerp(Color(0.3, 0.33, 0.12), rng.randf() * 0.7), func() -> void:
		lathe(SHINY, at, _sized([Vector2(0.0, 0.0), Vector2(0.036, 0.0), Vector2(0.041, 0.01), Vector2(0.041, 0.17), Vector2(0.035, 0.2), Vector2(0.015, 0.235), Vector2(0.013, 0.3), Vector2(0.017, 0.31), Vector2(0.0, 0.32)], size), 6, up))


static func _sized(profile: Array, size: float) -> Array[Vector2]:
	var all: Array[Vector2] = []
	for one: Vector2 in profile:
		all.append(one * size)
	return all


## With an axe in it, and the wood that was split round it.
func _chopping_block(how: Dictionary) -> void:
	_stump({"high": how.get("high", 0.5), "wide": 0.5})
	var head := Vector3(0.05, 0.53, 0.02)
	box(IRON, head, Vector3(0.035, 0.12, 0.2), Basis(Vector3.BACK, 0.35) * Basis(Vector3.RIGHT, 0.25))
	pole(TIMBER, PackedVector3Array([head + Vector3(0, 0.05, -0.05), head + Vector3(-0.24, 0.22, -0.28), head + Vector3(-0.45, 0.32, -0.42)]), [0.018, 0.02], 7)
	for i: int in int(how.get("split", 9)):
		_split_log(Vector3(cos(i * 2.4) * rng.randf_range(0.5, 0.85), 0.05, sin(i * 2.4) * rng.randf_range(0.5, 0.85)), rng.randf() * TAU, rng.randf_range(0.3, 0.42))


func _split_log(at: Vector3, turn: float, long: float) -> void:
	var way := Vector3(cos(turn), 0, sin(turn)) * long / 2.0
	var side := way.normalized().cross(UP)
	pole(TIMBER, PackedVector3Array([at - way, at + way]), [0.055, 0.05], 4)
	board(BARK, at - way * 0.98 + side * 0.035 - UP * 0.01, at + way * 0.98 + side * 0.035 - UP * 0.01, 0.07, 0.012, UP)


## A small one, with a tiny knife and a large one, and halves of hazel sticks.
func _splitting_block(_how: Dictionary) -> void:
	_stump({"high": 0.34, "wide": 0.3})
	for one: Array in [[Vector3(-0.05, 0.4, 0), 0.16, 0.035], [Vector3(0.07, 0.37, 0.05), 0.05, 0.012]]:
		board(IRON, one[0] - UP * one[1] * 0.45, one[0] + UP * one[1] * 0.6, one[2], 0.004, Vector3.RIGHT)
		pole(TIMBER, PackedVector3Array([one[0] + UP * one[1] * 0.6, one[0] + UP * one[1] * 1.2]), [one[2] * 0.42, one[2] * 0.36], 6)
	for i in 14:
		var at := Vector3(cos(i * 2.4), 0.1, sin(i * 2.4)) * rng.randf_range(0.2, 0.42)
		var way := Vector3(off(1.0), 0, off(1.0)).normalized() * 0.09
		stick(Vector3(at.x, 0.012, at.z) - way, Vector3(at.x, 0.012, at.z) + way, 0.008, 0.007, TIMBER, 4)


## A roof on posts, for what may not get wet: "wide" and "deep", as "high" as its front; "roof" of "thatch", "boards" or "slate"; "falls" to the back, or with "ridge" to both sides. "walls": the sides with
## boards, of "back", "left" and "right".
func _shelter(how: Dictionary) -> void:
	var half := Vector2(how.get("wide", 3.4), how.get("deep", 2.6)) / 2.0
	var high: float = how.get("high", 2.35)
	var of: String = how.get("roof", "thatch")
	var is_ridge: bool = how.get("ridge", of == "thatch")
	var drop := 0.55 if of != "slate" else 0.4
	var chance := rng.randf() * 10.0
	var under := func(at: Vector2) -> float:
		if is_ridge:
			return high + (half.y - absf(at.y)) * 0.85
		return high - (half.y - at.y) / (2.0 * half.y) * drop
	var over := Vector2(half.x + 0.35, half.y + 0.4)
	var tops := []
	var count := 2 if half.x < 1.9 else 3
	for i in count:
		var x := lerpf(-half.x, half.x, float(i) / (count - 1)) + off(0.04)
		for z: float in [-half.y, half.y]:
			var top := Vector3(x + off(0.04), under.call(Vector2(x, z)) - 0.1, z)
			var foot := Vector3(x + off(0.05), -0.9, z + off(0.05))
			if how.get("hewn", of == "slate"):
				beam(foot, top, 0.15, 0.14, Vector3.BACK)
			else:
				stick(foot, top, 0.085, 0.07, BARK, 9)
			solid(Vector3(x, top.y / 2.0, z), Vector3(0.17, top.y + 0.8, 0.17))
			tops.append(top)
			for side: float in [-1.0, 1.0]:
				if (i > 0 or side > 0.0) and (i < count - 1 or side < 0.0):
					beam(top + Vector3(side * 0.03, -0.6, 0), top + Vector3(side * 0.5, -0.04, 0), 0.07, 0.07, Vector3.BACK)
	for z: float in [-half.y, half.y]:
		beam(Vector3(-over.x + 0.1, under.call(Vector2(0, z)) - 0.05, z), Vector3(over.x - 0.1, under.call(Vector2(0, z)) - 0.05, z), 0.13, 0.12, Vector3.BACK)
	for i in 6 if half.x < 1.9 else 9:
		var x := lerpf(-half.x - 0.1, half.x + 0.1, i / (5.0 if half.x < 1.9 else 8.0)) + off(0.04)
		if is_ridge:
			for side: float in [-1.0, 1.0]:
				beam(Vector3(x, under.call(Vector2(x, over.y)) + 0.02, side * over.y * 0.97), Vector3(x, under.call(Vector2(x, 0)) + 0.02, 0), 0.07, 0.07, Vector3.RIGHT)
		else:
			beam(Vector3(x, under.call(Vector2(x, -over.y)) + 0.05, -over.y * 0.97), Vector3(x, under.call(Vector2(x, over.y)) + 0.05, over.y * 0.97), 0.08, 0.07, Vector3.RIGHT)
	if is_ridge:
		for i in count:
			var x := lerpf(-half.x, half.x, float(i) / (count - 1))
			beam(Vector3(x, high - 0.06, -half.y), Vector3(x, high - 0.06, half.y), 0.12, 0.12, Vector3.RIGHT)
			beam(Vector3(x, high, 0), Vector3(x, under.call(Vector2.ZERO) - 0.02, 0), 0.1, 0.1, Vector3.BACK)
	match of:
		"thatch":
			thatch(over, func(at: Vector2) -> float: return under.call(at) + 0.33 - 0.07 * sin(at.x * 1.1 + chance) * absf(at.x) / over.x - 0.05 * cos(at.x / over.x * PI / 2.0) - 0.05 * smoothstep(0.7, 1.0, absf(at.y) / over.y) + 0.025 * sin(at.x * 3.1 + at.y * 2.0 + chance) - (0.12 * (1.0 - smoothstep(0.0, 0.25, absf(at.y))) if is_ridge else 0.0), 0.25)
		_:
			var rows := 5 if is_ridge else 9
			for side: float in [-1.0, 1.0] if is_ridge else [1.0]:
				for row in rows:
					var z0: float = over.y * (1.0 - float(row) / rows) * side if is_ridge else lerpf(-over.y, over.y, float(row) / rows)
					var z1: float = over.y * (1.0 - (row + 1.12) / rows) * side if is_ridge else lerpf(-over.y, over.y, minf((row + 1.3) / rows, 1.02))
					var a := Vector3(0, under.call(Vector2(0, z0)) + (0.13 if is_ridge else 0.122), z0)
					var b := Vector3(0, under.call(Vector2(0, z1)) + 0.1, z1)
					var x := -over.x + off(0.04)
					while x < over.x - 0.1:
						var wide := minf(rng.randf_range(0.28, 0.5) if of == "slate" else rng.randf_range(1.2, 2.2), over.x - x)
						var aside := Vector3(x + wide / 2.0, off(0.006), 0)
						var up := (b - a).normalized()
						box("outside/slate" if of == "slate" else BOARDS, (a + b) / 2.0 + aside, Vector3(wide - 0.008, a.distance_to(b), 0.026), Basis(Vector3.RIGHT, up, Vector3.RIGHT.cross(up)), 0)
						x += wide
			if is_ridge:
				stick(Vector3(-over.x, under.call(Vector2.ZERO) + 0.15, 0), Vector3(over.x, under.call(Vector2.ZERO) + 0.15, 0), 0.06, 0.055, "outside/slate" if of == "slate" else TIMBER, 6)
	# So that the rain stays out and nobody falls through.
	if is_ridge:
		for side: float in [-1.0, 1.0]:
			var lean := atan(0.85)
			solid(Vector3(0, high + half.y * 0.85 / 2.0 + 0.2, side * half.y / 2.0), Vector3(over.x * 2.0, 0.2, half.y * 1.5), Basis(Vector3.RIGHT, side * lean))
	else:
		solid(Vector3(0, high - drop / 2.0 + 0.12, 0), Vector3(over.x * 2.0, 0.12, over.y * 2.0), Basis(Vector3.RIGHT, -atan(drop / (2.0 * half.y))))
	for side: String in how.get("walls", []):
		# Up between the rafters, to what lies on them.
		_board_wall(side, half, func(at: Vector2) -> float: return under.call(at) + 0.07, float(how.get("walls_high", INF)))


## Boards side by side up to what is over them: [param top] says how high that is, at a place seen from above. Not higher than [param most]; what ends there does so unevenly. In an old shed one is gone here and there.
func _board_wall(side: String, half: Vector2, top: Callable, most := INF, is_old := true) -> void:
	var long := half.x if side == "back" else half.y
	var s := -long
	while s < long - 0.02:
		var wide := minf(rng.randf_range(0.16, 0.28), long - s)
		if long - s - wide < 0.08:
			wide = long - s
		var is_corner := s == -long or s + wide > long - 0.02
		if is_corner or not is_old or rng.randf() > 0.04:
			var at := Vector2(s + wide / 2.0, -half.y) if side == "back" else Vector2(half.x * (1.0 if side == "right" else -1.0), s + wide / 2.0)
			var high: float = top.call(at)
			if high > most:
				high = most + off(0.05)
			board(BOARDS, Vector3(at.x, -0.35, at.y), Vector3(at.x, high, at.y), wide - 0.004, 0.025, Vector3.RIGHT if side == "back" else Vector3.BACK)
		s += wide
	var high := minf(top.call(Vector2(0, -half.y) if side == "back" else Vector2(half.x, 0)), most)
	if side == "back":
		solid(Vector3(0, high / 2.0, -half.y), Vector3(half.x * 2.0, high + 0.6, 0.08))
	else:
		solid(Vector3(half.x * (1.0 if side == "right" else -1.0), high / 2.0, 0), Vector3(0.08, high + 0.6, half.y * 2.0))


## A very small house at a gate, with a counter that one pays at.
func _hut(how: Dictionary) -> void:
	var half := Vector2(0.95, 0.8)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			beam(Vector3(x * half.x, -0.7, z * half.y), Vector3(x * half.x, 2.0, z * half.y), 0.12, 0.12)
	var eaves := 1.98
	var top := 2.62
	for side: String in ["back", "left", "right"]:
		_board_wall(side, half, func(_at: Vector2) -> float: return eaves, INF, false)
	# The way in, at the back, and shut.
	for i in 3:
		board(PAINT, Vector3(0.21 * (i - 1), 0.03, -half.y - 0.03), Vector3(0.21 * (i - 1), 1.78, -half.y - 0.03), 0.206, 0.025, Vector3.RIGHT)
	for y: float in [0.35, 1.45]:
		box(IRON, Vector3(-0.08, y, -half.y - 0.047), Vector3(0.46, 0.045, 0.01))
	ring(IRON, Vector3(0.23, 0.95, -half.y - 0.055), 0.04, 0.008, Vector3.FORWARD)
	var s := -half.x
	while s < half.x - 0.02:
		var wide := minf(rng.randf_range(0.18, 0.26), half.x - s)
		board(PAINT, Vector3(s + wide / 2.0, -0.35, half.y), Vector3(s + wide / 2.0, 0.95, half.y), wide - 0.01, 0.025, Vector3.RIGHT)
		s += wide
	board(TIMBER, Vector3(-half.x - 0.1, 1.0, half.y + 0.05), Vector3(half.x + 0.1, 1.0, half.y + 0.05), 0.4, 0.05, Vector3.BACK)
	board(PAINT, Vector3(-half.x - 0.05, 1.87, half.y + 0.035), Vector3(half.x + 0.05, 1.87, half.y + 0.035), 0.3, 0.025, UP, true)
	solid(Vector3(0, 0.95, 0), Vector3(half.x * 2.0 + 0.1, 2.3, half.y * 2.0 + 0.1))
	# The book for the opinions, the pen, and the basket for the eggs.
	tint(Color(0.36, 0.16, 0.1), func() -> void: box(MATTE, Vector3(0.28, 1.05, half.y + 0.06), Vector3(0.36, 0.035, 0.26), Basis(UP, -0.12)))
	tint(PAPER, func() -> void: box(MATTE, Vector3(0.28, 1.06, half.y + 0.06), Vector3(0.34, 0.035, 0.24), Basis(UP, -0.12)))
	_woven(Vector3(-0.42, 1.02, half.y + 0.05), 0.3, 0.13)
	_fill("eggs", Vector3(-0.42, 1.14, half.y + 0.05), 0.13)
	gable_roof("outside/slate", half.y * 2.0 + 0.4, half.x, eaves, top, 0.16, 3, Transform3D(Basis(UP, PI / 2.0), Vector3.ZERO))
	# The boards of its gables hang over the tops of the walls.
	for z: float in [-1.0, 1.0]:
		var one := PackedVector3Array([Vector3(-half.x, eaves, z * (half.y + 0.02)), Vector3(half.x, eaves, z * (half.y + 0.02)), Vector3(0, top, z * (half.y + 0.02))])
		for turned: float in [-1.0, 1.0]:
			skin.face(BOARDS, one, Vector3(0, 0, turned), Vector3.RIGHT, Vector3.ZERO, HouseSkin.SEEN)
	say(how.get("text", "ONE EGG\nOR AN OPINION"), Transform3D(Basis.IDENTITY, Vector3(0, 1.87, half.y + 0.056)), Vector2(half.x * 2.0 + 0.1, 0.3), 0.075, "brush", "paint", Color(0.88, 0.85, 0.72))


## The well of a town: a ring of field stones with a small roof of thatch over it, that keeps the leaves out. Bees moved in under it, before anybody can remember (docs/towns/honeywell.md).
func _well(how: Dictionary) -> void:
	const WIDE := 0.86
	for course in 3:
		for i in 11:
			var angle := i * TAU / 11.0 + course * 0.31 + off(0.05)
			var at := Vector3(cos(angle), 0, sin(angle)) * (WIDE + off(0.025)) + UP * (0.02 + course * 0.27 + off(0.015))
			lump(STONE, at, Vector3(rng.randf_range(0.42, 0.66), 0.3, 0.36), 0.09, 0.05, Basis(UP, -angle + PI / 2.0 + off(0.08)))
	_disc(DARK, UP * 0.3, WIDE - 0.1, UP)
	for i in 10:
		var angle := i * TAU / 10.0
		solid(Vector3(cos(angle), 0, sin(angle)) * WIDE + UP * 0.3, Vector3(0.6, 1.0, 0.4), Basis(UP, -angle + PI / 2.0))
	solid_round(UP * -0.3, WIDE * 1.8, 0.7)
	for side: float in [-1.0, 1.0]:
		beam(Vector3(side * 1.06, -0.8, 0.02), Vector3(side * 0.99, 2.1, off(0.03)), 0.16, 0.15)
		solid(Vector3(side * 1.02, 1.0, 0), Vector3(0.2, 2.3, 0.2))
		for z: float in [-1.0, 1.0]:
			beam(Vector3(side * 1.0, 1.5, z * 0.05), Vector3(side * 0.98, 1.98, z * 0.62), 0.08, 0.07, Vector3.RIGHT)
		beam(Vector3(side * 0.98, 2.0, -0.78), Vector3(side * 0.98, 2.0, 0.78), 0.11, 0.11, Vector3.RIGHT)
		for z: float in [-1.0, 1.0]:
			beam(Vector3(side * 0.98, 1.98, z * 0.82), Vector3(side * 0.98, 2.62, 0.0), 0.09, 0.09, Vector3.RIGHT)
	beam(Vector3(-1.2, 2.62, 0), Vector3(1.2, 2.58, 0), 0.1, 0.1)
	# The roller, its crank, and what hangs on it.
	pole(TIMBER, PackedVector3Array([Vector3(-0.98, 1.32, 0), Vector3(0.98, 1.34, 0)]), [0.085, 0.085], 9)
	for i in 6:
		ring(ROPE, Vector3(-0.16 + i * 0.05, 1.33, 0), 0.098, 0.014, Vector3.RIGHT)
	pole(IRON, PackedVector3Array([Vector3(1.0, 1.34, 0), Vector3(1.2, 1.34, 0), Vector3(1.22, 1.1, 0.16), Vector3(1.42, 1.1, 0.16)]), [0.018, 0.018, 0.018, 0.022], 6)
	rope(Vector3(-0.05, 1.27, 0.09), Vector3(0.12, 0.98, 0.62), 0.013, 0.05)
	_staves(Vector3(0.14, 0.86, 0.74), 0.27, 0.27, UP, 0.0, TIMBER, true, 0.0, 0.06)
	thatch(Vector2(1.36, 0.98), func(at: Vector2) -> float: return 2.72 + 0.1 - absf(at.y) * 0.72 - 0.05 * sin(at.x * 1.7 + 0.6) - 0.09 * (1.0 - smoothstep(0.0, 0.22, absf(at.y))) + 0.02 * sin(at.x * 5.0 + at.y * 3.0), 0.2)
	# The combs, which have hung there for so long that they are brown, and who made them.
	for i in 5:
		var at := Vector3(-0.42 + i * 0.115, 2.36 - 0.05 * absf(i - 1.8) + off(0.02), off(0.03))
		tint(HONEY.lerp(Color(0.52, 0.36, 0.16), rng.randf()), func() -> void: lump(MATTE, at, Vector3(0.045, 0.42 - 0.07 * absf(i - 1.8), 0.4 - 0.05 * absf(i - 2.0)), 0.02, 0.012))
	for i in 34:
		var there := Vector3(-0.2 + off(0.42), 2.28 + off(0.24), rng.randf_range(0.14, 0.26) * (1.0 if i % 2 == 0 else -1.0))
		tint(Color(0.16, 0.1, 0.03), func() -> void: lump(MATTE, there, Vector3(0.022, 0.013, 0.012), 0.005, 0.0, Basis(UP, rng.randf() * TAU)))
	# Out under the end of the roof where nobody turns the crank, and fewer than at a hive: one has to be able to draw water.
	_colony(Vector3(-1.12, 2.3, 0.05), how, false, Vector3(-1, 0, 0.12), 28)


## The oven of a town: a dome of clay on a foot of field stones, black over its mouth, with the peel against it. It is lit on Thursdays.
func _oven(_how: Dictionary) -> void:
	for course in 3:
		for i in 13:
			var angle := i * TAU / 13.0 + course * 0.27 + off(0.05)
			var at := Vector3(cos(angle) * (1.02 + off(0.03)), 0.02 + course * 0.26 + off(0.015), sin(angle) * (1.16 + off(0.03)))
			lump(STONE, at, Vector3(rng.randf_range(0.46, 0.66), 0.3, 0.4), 0.09, 0.05, Basis(UP, -angle + PI / 2.0 + off(0.1)))
	# Fine enough in its rows for the soot to fade out over it.
	var dome: Array[Vector2] = []
	for i in 14:
		var up := i / 13.0
		dome.append(Vector2(1.06 * pow(1.0 - pow(up, 2.3), 0.52), 1.02 * up))
	var before := skin.surface(MATTE).vertices.size()
	tint(DAUB.darkened(0.1), func() -> void: heap(MATTE, UP * 0.6, dome, 0.05, 40, Vector3(1.0, 1.0, 1.06)))
	stain(MATTE, before, SOOT, func(at: Vector3) -> float:
		# What the smoke left that came out at the mouth: most of it just over that, wider and thinner as it goes up, in tongues.
		var up := at.y - 1.08
		var aside := absf(at.x - 0.03) / (0.36 + 0.24 * maxf(up, 0.0))
		return 0.0 if at.z < 0.0 else 0.92 * (1.0 - smoothstep(0.35, 1.25, aside)) * smoothstep(-0.35, 0.0, up) * (1.0 - smoothstep(0.02, 0.56 + 0.13 * sin(at.x * 17.0 + 1.0), up)))
	# The mouth, with stones round it, and a slab before it.
	lump(STONE, Vector3(0, 0.74, 1.16), Vector3(0.98, 0.12, 0.5), 0.03, 0.02)
	dark(Vector3(0, 0.98, 0.98), Vector3(0.5, 0.38, 0.24), Basis.IDENTITY, SOOT)
	for i in 7:
		var angle := PI * i / 6.0
		lump(STONE, Vector3(cos(angle) * 0.35, 0.86 + sin(angle) * 0.36, 1.05 - 0.05 * sin(angle)), Vector3(0.2, 0.18, 0.26), 0.05, 0.03, Basis(Vector3.BACK, angle))
	tint(DAUB.darkened(0.25), func() -> void:
		pole(MATTE, PackedVector3Array([Vector3(-0.05, 1.4, -0.35), Vector3(-0.03, 1.9, -0.38), Vector3(-0.06, 2.25, -0.37)]), [0.2, 0.16, 0.17], 10))
	dark(Vector3(-0.06, 2.235, -0.37), Vector3(0.2, 0.05, 0.2))
	# The peel stands in the grass and leans on the dome.
	var foot := Vector3(1.12, 0.0, 1.3)
	var leans := Vector3(-0.47, 1.3, -0.63).normalized()
	_handle(foot, leans, 1.9)
	board(TIMBER, foot + leans * 1.7, foot + leans * 2.15, 0.3, 0.025, Vector3(0.8, 0, -0.6))
	solid_round(UP * -0.3, 2.25, 1.9)
	solid(Vector3(0, 0.4, 1.1), Vector3(1.0, 1.0, 0.6))


# -- Fire --------------------------------------------------------------------------------

func _cauldron(at: Vector3, size: float, upside: bool) -> void:
	var profile := _sized([Vector2(0.0, 0.0), Vector2(0.2, 0.02), Vector2(0.38, 0.14), Vector2(0.46, 0.34), Vector2(0.45, 0.52), Vector2(0.41, 0.6), Vector2(0.45, 0.66), Vector2(0.42, 0.65), Vector2(0.38, 0.58), Vector2(0.3, 0.2), Vector2(0.0, 0.1)], size)
	lathe(IRON, at + UP * (0.66 * size if upside else 0.0), profile, 18, UP * (-1.0 if upside else 1.0))
	for turn: float in [0.4, 2.5, 4.6]:
		var out := Vector3(cos(turn), 0, sin(turn)) * 0.28 * size
		pole(IRON, PackedVector3Array([at + out + UP * (0.6 if upside else 0.08) * size, at + out * 1.2 + UP * (0.78 if upside else -0.1) * size]), [0.03 * size, 0.02 * size], 6)


## Three of them, upside down, washed.
func _cauldron_rack(how: Dictionary) -> void:
	var count: int = how.get("count", 3)
	var long := count * 1.05
	for z: float in [-0.3, 0.3]:
		beam(Vector3(-long / 2.0, 0.5, z), Vector3(long / 2.0, 0.5, z), 0.1, 0.09, UP)
	for i in count + 1:
		var x := -long / 2.0 + 0.12 + (long - 0.24) * i / count
		for z: float in [-1.0, 1.0]:
			beam(Vector3(x, -0.4, z * 0.42), Vector3(x, 0.47, z * 0.28), 0.08, 0.08)
	for i in count:
		_cauldron(Vector3((i + 0.5) * long / count - long / 2.0, 0.55, off(0.02)), rng.randf_range(0.88, 1.08), true)
	solid(UP * 0.55, Vector3(long, 1.5, 0.95))


## A pot of copper on three legs, over ash; "holds" wax.
func _copper(how: Dictionary) -> void:
	tint(COPPER, func() -> void: lathe(SHINY, UP * 0.42, [Vector2(0.0, 0.0), Vector2(0.24, 0.03), Vector2(0.37, 0.16), Vector2(0.41, 0.36), Vector2(0.4, 0.5), Vector2(0.45, 0.54), Vector2(0.42, 0.55), Vector2(0.37, 0.5), Vector2(0.36, 0.44)], 20))
	_fill(how.get("holds", "wax"), UP * 0.86, 0.37)
	for turn: float in [0.5, 2.6, 4.7]:
		var out := Vector3(cos(turn), 0, sin(turn))
		pole(IRON, PackedVector3Array([out * 0.3 + UP * 0.5, out * 0.4 + UP * 0.2, out * 0.46 + UP * -0.25]), [0.025, 0.018], 6)
	_ashes(0.42)
	solid_round(UP * -0.05, 0.9, 1.05)


func _ashes(radius: float) -> void:
	tint(Color(0.3, 0.29, 0.27), func() -> void: heap(MATTE, UP * -0.02, [Vector2(radius * 1.15, 0.0), Vector2(radius * 0.8, 0.05), Vector2(0.0, 0.07)] as Array[Vector2], 0.2, 14))
	for i in 7:
		var turn := i * 0.9 + off(0.2)
		var way := Vector3(cos(turn), 0, sin(turn))
		tint(SOOT, func() -> void: pole(MATTE, PackedVector3Array([way * radius * 0.2 + UP * 0.08, way * radius * 0.95 + UP * 0.04]), [0.035, 0.028], 6), 0.5)


## A small steam kettle, that a son says is for the wax.
func _kettle(_how: Dictionary) -> void:
	for turn: float in [0.6, 2.7, 4.8]:
		pole(IRON, PackedVector3Array([Vector3(cos(turn) * 0.24, 0.35, sin(turn) * 0.24), Vector3(cos(turn) * 0.34, -0.25, sin(turn) * 0.34)]), [0.02, 0.018], 6)
	lathe(BRASS, UP * 0.3, [Vector2(0.0, 0.0), Vector2(0.26, 0.02), Vector2(0.28, 0.1), Vector2(0.28, 0.62), Vector2(0.24, 0.74), Vector2(0.12, 0.82), Vector2(0.1, 0.9), Vector2(0.0, 0.9)], 18)
	for y: float in [0.4, 0.66, 0.92]:
		_hoop(UP * y, 0.284, 0.035, UP, BRASS)
		for i in 10:
			lathe(BRASS, Vector3(cos(TAU * i / 10.0), 0, sin(TAU * i / 10.0)) * 0.284 + UP * y, [Vector2(0.012, 0.0), Vector2(0.0, 0.012)], 6, Vector3(cos(TAU * i / 10.0), 0, sin(TAU * i / 10.0)))
	pole(BRASS, PackedVector3Array([UP * 1.18, UP * 1.42, Vector3(0.04, 1.5, 0), Vector3(0.2, 1.54, 0), Vector3(0.27, 1.5, 0), Vector3(0.28, 1.4, 0)]), [0.03, 0.03], 8)
	pole(BRASS, PackedVector3Array([Vector3(0, 0.75, 0.27), Vector3(0, 0.75, 0.34)]), [0.075, 0.075], 14)
	tint(CHALK, func() -> void: pole(MATTE, PackedVector3Array([Vector3(0, 0.75, 0.341), Vector3(0, 0.75, 0.343)]), [0.062, 0.062], 14))
	box(IRON, Vector3(0.015, 0.77, 0.346), Vector3(0.006, 0.05, 0.003), Basis(Vector3.BACK, -0.7))
	_wheel_at(Vector3(-0.42, 0.7, 0), 0.17, 0.03, Basis(UP, PI / 2.0), 5, IRON)
	pole(IRON, PackedVector3Array([Vector3(-0.26, 0.7, 0), Vector3(-0.44, 0.7, 0)]), [0.018, 0.018], 6)
	_ashes(0.22)
	solid_round(UP * -0.05, 0.62, 1.4)


## A ring of stones with what is left of a fire.
func _fire_pit(how: Dictionary) -> void:
	var radius: float = how.get("wide", 1.0) / 2.0
	var count := ceili(TAU * radius / 0.27)
	for i in count:
		var turn := TAU * i / count + off(0.1)
		lump(STONE, Vector3(cos(turn), 0, sin(turn)) * (radius + off(0.06)) + UP * 0.05, Vector3(0.26, rng.randf_range(0.2, 0.3), 0.2), 0.06, 0.02, Basis(UP, -turn + PI / 2.0 + off(0.2)))
	_ashes(radius * 0.7)
	solid_round(UP * -0.1, radius * 2.0 + 0.16, 0.28)


## The staves of a barrel are bent over a fire inside it. It has no bottom, and its hoops are still on one end only.
func _barrel_over_fire(_how: Dictionary) -> void:
	_fire_pit({"wide": 1.15})
	tint(SOOT, func() -> void: pole(MATTE, PackedVector3Array([UP * 0.1, UP * 0.5]), [0.27, 0.29], 14, false), 0.2)
	var count := 17
	for k in count:
		var turn := TAU * k / count
		var out := Vector3(cos(turn), 0, sin(turn))
		var side := out.cross(UP)
		var foot := out * (0.42 + off(0.015)) + UP * 0.08
		var top := out * 0.27 + UP * (0.98 + off(0.02))
		var on := (foot + top) / 2.0 + out * 0.035
		board(TIMBER, foot, on, 0.105, 0.022, side)
		board(TIMBER, on, top, 0.1, 0.022, side)
	_hoop(UP * 0.92, 0.3, 0.035, UP)
	_hoop(UP * 0.72, 0.345, 0.035, UP)
	solid_round(UP * -0.05, 0.9, 1.1)


## With a lamp that is lit at dusk.
func _lantern_post(how: Dictionary) -> void:
	var high: float = how.get("high", 2.1)
	beam(UP * -0.6, UP * high, 0.12, 0.12)
	beam(UP * (high - 0.12), Vector3(0, high - 0.08, 0.42), 0.07, 0.07, UP)
	beam(UP * (high - 0.5), Vector3(0, high - 0.12, 0.3), 0.05, 0.05, Vector3.RIGHT)
	lantern(Vector3(0, high - 0.52, 0.36))
	rope(Vector3(0, high - 0.12, 0.36), Vector3(0, high - 0.18, 0.36), 0.01)
	solid(UP * high / 2.0, Vector3(0.15, high + 0.4, 0.15))


## A lantern that stands or hangs with its foot at [param at].
func lantern(at: Vector3) -> void:
	box(IRON, at + UP * 0.01, Vector3(0.18, 0.02, 0.18))
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			pole(IRON, PackedVector3Array([at + Vector3(x * 0.075, 0.01, z * 0.075), at + Vector3(x * 0.075, 0.24, z * 0.075)]), [0.007, 0.007], 4)
	lathe(IRON, at + UP * 0.24, [Vector2(0.13, 0.0), Vector2(0.12, 0.015), Vector2(0.04, 0.09), Vector2(0.03, 0.12), Vector2(0.0, 0.12)], 4)
	ring(IRON, at + UP * 0.38, 0.03, 0.005, Vector3.BACK)
	tint(WAX_PALE, func() -> void: pole(MATTE, PackedVector3Array([at + UP * 0.02, at + UP * 0.1]), [0.022, 0.022], 8))
	lamps.append(at + UP * 0.14)


# -- What a trade has lying about -------------------------------------------------------------

## For honey: a screw in a frame over a tub with holes.
func _press(_how: Dictionary) -> void:
	for x: float in [-1.0, 1.0]:
		beam(Vector3(x * 0.62, -0.4, 0), Vector3(x * 0.6, 2.0, 0), 0.17, 0.16)
		beam(Vector3(x * 0.62, 0.05, -0.55), Vector3(x * 0.62, 0.05, 0.55), 0.16, 0.16, UP)
	beam(Vector3(-0.82, 1.86, 0), Vector3(0.82, 1.86, 0), 0.24, 0.22, UP)
	beam(Vector3(-0.72, 0.42, 0), Vector3(0.72, 0.42, 0), 0.2, 0.42, UP)
	_staves(UP * 0.54, 0.5, 0.62, UP, 0.0, TIMBER, true, 0.0)
	_disc(BOARDS, UP * 0.96, 0.28, UP)
	pole(BOARDS, PackedVector3Array([UP * 0.96, UP * 1.04]), [0.27, 0.27], 14)
	pole(TIMBER, PackedVector3Array([UP * 1.02, UP * 2.32]), [0.065, 0.065], 10)
	for i in 14:
		ring(TIMBER, UP * (1.08 + 0.055 * i), 0.066, 0.014, Vector3(0.12, 1, 0).normalized())
	box(TIMBER, UP * 1.14, Vector3(0.2, 0.16, 0.2))
	pole(TIMBER, PackedVector3Array([Vector3(-0.55, 1.13, 0.4), Vector3(0.6, 1.16, -0.42)]), [0.03, 0.026], 7)
	# The spout, and the pail under it with what came out.
	board(TIMBER, Vector3(0, 0.5, 0.22), Vector3(0, 0.44, 0.52), 0.13, 0.03, Vector3.RIGHT)
	_fill("honey", Vector3(0, 0.25, 0.6), _staves(Vector3(0, 0, 0.6), 0.3, 0.32, UP, 0.0, TIMBER, true, 0.0, 0.1, 0.82))
	solid(UP * 1.0, Vector3(1.45, 2.2, 0.55))
	solid_round(Vector3(0, 0, 0.6), 0.34, 0.3)


## Bottles upside down, their necks through the boards of a rack that leans: "rows" of them.
func _bottle_rack(how: Dictionary) -> void:
	var rows: int = how.get("rows", 4)
	var long: float = how.get("long", 1.9)
	var lean := 0.34
	var up := Vector3(0, cos(lean), -sin(lean))
	var out := Vector3(0, sin(lean), cos(lean))
	for x: float in [-1.0, 1.0]:
		beam(Vector3(x * long / 2.0, 0, 0.35) - up * 0.4, Vector3(x * long / 2.0, 0, 0.35) + up * (0.36 * rows + 0.2), 0.08, 0.07, out)
		beam(Vector3(x * long * 0.46, -0.4, -0.75), Vector3(x * long * 0.48, 0, 0.35) + up * 0.36 * rows * 0.9, 0.06, 0.06, out)
	for row in rows:
		var y := 0.34 + 0.36 * row
		var shelf := Vector3(0, 0, 0.35) + up * y
		board(BOARDS, shelf + Vector3(-long / 2.0, 0, 0) + out * 0.06, shelf + Vector3(long / 2.0, 0, 0) + out * 0.06, 0.2, 0.025, out)
		var count := floori(long / 0.125)
		for i in count:
			if rng.randf() < float(how.get("full", 0.88)):
				_bottle(shelf + out * 0.07 + up * 0.17 + Vector3((i + 0.5) * long / count - long / 2.0, off(0.01), 0), -(up + Vector3(off(0.05), 0, 0)).normalized())
	solid(Vector3(0, 0.36 * rows / 2.0, 0.0), Vector3(long, 0.36 * rows + 0.5, 0.5), Basis(Vector3.RIGHT, -lean))


## Straw, tied in bundles by hand and stacked, about "long" of them wide and "high" of them high: it has sagged, some were pulled out, and what came loose lies round it.
func _bales(how: Dictionary) -> void:
	var long: int = how.get("long", 4)
	var high: int = how.get("high", 3)
	const SIZE := Vector3(0.9, 0.38, 0.52)
	var one := func(middle: Vector3, turned: Basis) -> void:
		var size := SIZE * Vector3(rng.randf_range(0.78, 1.1), rng.randf_range(0.85, 1.12), rng.randf_range(0.85, 1.14))
		lump(STRAW, middle, size, 0.17, 0.075, turned)
		for x: float in [-0.2 + off(0.06), 0.22 + off(0.06)]:
			var path := PackedVector3Array()
			for k in 13:
				var turn := TAU * k / 12.0
				var out := Vector2(cos(turn), sin(turn))
				# Round the bundle, which it pulls in.
				var far := 1.0 / pow(pow(absf(out.x), 3.0) + pow(absf(out.y), 3.0), 1.0 / 3.0)
				path.append(middle + turned * Vector3(x + 0.02 * sin(turn), out.y * far * size.y * 0.5, out.x * far * size.z * 0.5))
			pole(ROPE, path, [0.011, 0.011], 4, false)
		for k in 9:
			var side := Vector3(off(1.0), off(1.0), off(1.0)).normalized()
			tuft(STRAW, middle + turned * (side * size * 0.47), turned * side + UP * -0.2, 0.17, 5, 0.07)
		for x: float in [-1.0, 1.0]:
			tuft(STRAW, middle + turned * Vector3(x * size.x * 0.48, 0, 0), turned * Vector3(x, -0.15, 0), 0.15, 12, 0.13)
	var gone := rng.randi_range(0, 1) * 2 - 1
	for row in high:
		var x := -long * SIZE.x / 2.0 + rng.randf() * 0.45 * row
		while x < (long * 0.5 - 0.35) * SIZE.x:
			var t := (x + SIZE.x * 0.5) / (long * SIZE.x) * 2.0
			# It is lower where they take it from.
			if row > 0 and row >= high * (1.0 - 0.75 * smoothstep(0.1, 0.9, t * gone)) - 0.35 * rng.randf():
				x += SIZE.x
				continue
			one.call(Vector3(x + SIZE.x * 0.5, SIZE.y * (row * 0.93 + 0.5) - 0.07 - 0.03 * row * rng.randf(), off(0.075)), Basis.from_euler(Vector3(off(0.07), off(0.16), off(0.08))))
			x += SIZE.x * rng.randf_range(0.9, 1.06)
	# One that rolled off, and what it lost.
	var fell := Vector3(gone * (long * SIZE.x * rng.randf_range(0.2, 0.42)), 0.15, SIZE.z * 1.15)
	if long > 1:
		one.call(fell, Basis.from_euler(Vector3(off(0.3), rng.randf_range(0.3, 1.2), off(0.12))))
		solid(fell, Vector3(0.7, 0.36, 0.5), Basis(UP, 0.7))
	heap(STRAW, Vector3(gone * long * SIZE.x * 0.4, -0.04, 0.3), [Vector2(0.62, 0.0), Vector2(0.45, 0.1), Vector2(0.2, 0.2), Vector2(0.0, 0.22)] as Array[Vector2], 0.45, 18, Vector3(1.25, 1.0, 0.8), 0.3)
	for i in 26 + long * 6:
		tuft(STRAW, Vector3(off(long * 0.62), 0.02, 0.25 + pow(rng.randf(), 1.6) * 1.0), Vector3(off(1.0), 0.12, off(1.0)), 0.26, 5, 0.12)
	solid(UP * (SIZE.y * high * 0.45 - 0.1), Vector3(long * SIZE.x, SIZE.y * high * 0.9 + 0.1, SIZE.z + 0.06))


## Cakes of wax on linen, that turn white in the sun.
func _bleaching_table(how: Dictionary) -> void:
	var long: float = how.get("long", 2.4)
	_trestles(long, 0.9, 0.62)
	cloth(func(u: float, v: float) -> Vector4:
		var x := (u - 0.5) * (long + 0.5)
		var z := (v - 0.5) * 1.5
		var over := maxf(maxf(absf(x) - long / 2.0, absf(z) - 0.45), 0.0)
		return Vector4(clampf(x, -long / 2.0 - 0.02, long / 2.0 + 0.02), 0.632 - over + 0.006 * sin(x * 7.0) * sin(z * 9.0), clampf(z, -0.47, 0.47) + signf(z) * 0.015 * sin(x * 8.0) * float(over > 0.0), over * 0.12), 24, 14, LINEN)
	var done: float = how.get("done", 0.5)
	for i in floori(long / 0.27):
		for j in 3:
			if rng.randf() < 0.87:
				_wax_cake(Vector3(-long / 2.0 + 0.16 + 0.27 * i, 0.64, (j - 1) * 0.27) + Vector3(off(0.05), 0, off(0.05)), clampf(done + off(0.4), 0.0, 1.0))


func _wax_cake(at: Vector3, pale: float) -> void:
	tint(WAX.lerp(WAX_PALE, pale), func() -> void: lathe(SHINY, at, [Vector2(0.09, 0.0), Vector2(0.105, 0.012), Vector2(0.1, 0.035), Vector2(0.085, 0.045), Vector2(0.0, 0.043)], 12), 0.1)


## Cakes of wax on a plain board.
func _drying_board(how: Dictionary) -> void:
	var long: float = how.get("long", 1.6)
	for x: float in [-1.0, 1.0]:
		_stump_at(Vector3(x * long * 0.36, 0, 0), 0.42)
	board(BOARDS, Vector3(-long / 2.0, 0.45, 0), Vector3(long / 2.0, 0.44, 0.02), 0.36, 0.035, Vector3.BACK)
	for i in floori(long / 0.24) * 2:
		if rng.randf() < 0.85:
			_wax_cake(Vector3(-long / 2.0 + 0.14 + 0.24 * (i / 2) + off(0.035), 0.465, -0.08 + 0.17 * (i % 2) + off(0.03)), rng.randf() * 0.3)
	solid(UP * 0.2, Vector3(long, 0.56, 0.4))


func _stump_at(at: Vector3, high: float) -> void:
	pole(BARK, PackedVector3Array([at + UP * -0.35, at + UP * high]), [0.15, 0.13], 10, true, TIMBER)


## Wicks, dipped and dipped again, hang by pairs on rods.
func _wick_rack(how: Dictionary) -> void:
	var long: float = how.get("long", 1.7)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			beam(Vector3(x * long / 2.0, -0.35, z * 0.32), Vector3(x * long / 2.0, 1.45, z * 0.32), 0.055, 0.05)
		for y: float in [0.3, 1.38]:
			beam(Vector3(x * long / 2.0, y, -0.36), Vector3(x * long / 2.0, y, 0.36), 0.05, 0.05, UP)
	for row in 5:
		var z := -0.28 + 0.14 * row
		pole(TIMBER, PackedVector3Array([Vector3(-long / 2.0 - 0.06, 1.42, z), Vector3(long / 2.0 + 0.06, 1.42, z)]), [0.011, 0.011], 5)
		var thick := 0.006 + 0.0035 * row
		var tall := rng.randf_range(0.34, 0.5)
		tint(WAX.lerp(WAX_PALE, 0.15 * row + 0.2), func() -> void:
			for i in floori(long / 0.085):
				var top := Vector3(-long / 2.0 + 0.06 + 0.085 * i, 1.4, z + off(0.01))
				pole(SHINY, PackedVector3Array([top, top - UP * 0.05, top - UP * tall]), [0.002, thick, thick * 1.15], 6), 0.05)
	solid(UP * 0.7, Vector3(long + 0.06, 1.5, 0.74))


## Rope of straw, ready to be sewn.
func _straw_coils(how: Dictionary) -> void:
	for i: int in int(how.get("count", 3)):
		var at := Vector3(cos(i * 2.1) * 0.46, 0, sin(i * 2.1) * 0.46) if i > 0 else Vector3.ZERO
		var rolls := rng.randi_range(3, 6)
		for k in rolls:
			ring(ROPE, at + UP * (0.03 + 0.052 * k) + Vector3(off(0.012), 0, off(0.012)), 0.2 + off(0.012), 0.028, (UP + off3(0.05)).normalized(), 1.0, 6)
			ring(ROPE, at + UP * (0.03 + 0.052 * k), 0.145, 0.028, UP, 1.0, 6)
		solid_round(at, 0.44, 0.06 * rolls)
	var tail := PackedVector3Array()
	for i in 9:
		tail.append(Vector3(0.2 + 0.09 * i, 0.03, 0.16 * sin(i * 0.8)))
	pole(ROPE, tail, [0.028, 0.02], 6)
	tuft(STRAW, tail[-1], Vector3(1, 0.1, 0.2), 0.2, 12, 0.02)


## Staves of oak, stacked crosswise so that the wind goes through; "high" in rows. It was straight for the first ten.
func _stave_tower(how: Dictionary) -> void:
	var rows: int = how.get("high", 16)
	var turn := off(0.05)
	var at := Vector3.ZERO
	var drifts := Vector3(off(0.0035), 0, off(0.0035))
	for row in rows:
		var is_x := row % 2 == 0
		drifts += Vector3(off(0.0012), 0, off(0.0012))
		at += drifts + Vector3(off(0.006), 0, off(0.006))
		for i in 3:
			var s := (i - 1) * 0.35 + off(0.04)
			var way := Vector3.RIGHT if is_x else Vector3.BACK
			var side := Vector3.BACK if is_x else Vector3.RIGHT
			var turned := Basis(UP, turn + off(0.075))
			var ends := off(0.06)
			board(TIMBER, at + turned * (side * s - way * (0.48 + ends)) + UP * (0.05 + 0.045 * row + (0.0 if row > 0 else -0.05)), at + turned * (side * s + way * (0.48 - ends + off(0.03))) + UP * (0.05 + 0.045 * row), rng.randf_range(0.1, 0.145), 0.035 if row > 0 else 0.12, side)
	board(BOARDS, at + Vector3(-0.55, 0.025 + 0.045 * rows, off(0.05)), at + Vector3(0.55, 0.045 + 0.045 * rows, off(0.05)), 0.7, 0.02, Vector3.BACK)
	lump(STONE, at + Vector3(0.1, 0.105 + 0.045 * rows, 0.05), Vector3(0.24, 0.14, 0.2), 0.06, 0.025)
	for i in 3:
		var there := Vector3(rng.randf_range(0.55, 0.8) * (1.0 if i % 2 else -1.0), 0.02 + 0.01 * i, off(0.4))
		board(TIMBER, there, there + Vector3(off(0.4), 0.0, 0.85), 0.12, 0.035, Vector3.RIGHT)
	solid(UP * (0.045 * rows / 2.0) + at * 0.5, Vector3(1.0, 0.045 * rows + 0.3, 1.0))


## The same in a pile against something, as they were dropped.
func _stave_pile(how: Dictionary) -> void:
	var long: float = how.get("long", 1.0)
	for row in 7:
		for i in 7 - row / 2 - (1 if rng.randf() < 0.4 else 0):
			var z := (i - 3) * 0.118 + off(0.03) + 0.02 * row
			var turns := off(0.05) * (1.0 + 0.3 * row)
			var ends := off(0.13)
			board(TIMBER, Vector3(-long / 2.0 + ends, 0.03 + 0.045 * row + off(0.008), z - turns), Vector3(long / 2.0 + ends + off(0.06), 0.03 + 0.045 * row + off(0.008), z + turns), rng.randf_range(0.09, 0.125), 0.035, Vector3(0, off(0.12), 1))
	for i in 5:
		var there := Vector3(off(long * 0.4), 0.03, 0.55 + rng.randf() * 0.35)
		var way := Vector3.RIGHT.rotated(UP, off(0.9)) * long * 0.45
		board(TIMBER, there - way, there + way + UP * rng.randf() * 0.05, 0.11, 0.035, Vector3.BACK)
	solid(UP * 0.15, Vector3(long, 0.36, 0.86))


## Hoops that lie about, and hang over a post.
func _hoops(_how: Dictionary) -> void:
	stick(UP * -0.4, UP * 0.95, 0.05, 0.04)
	for i in 6:
		var y := 0.62 - 0.05 * i
		var way := Vector3(cos(i * 1.7), 0, sin(i * 1.7))
		ring(IRON if i % 3 == 0 else WICKER, way * 0.12 + UP * (y - 0.12), 0.3, 0.012, (UP * 0.35 + way).normalized())
	ring(WICKER, Vector3(0.45, 0.02, 0.35), 0.32, 0.012)
	ring(IRON, Vector3(0.6, 0.03, 0.15), 0.26, 0.01)
	solid_round(Vector3.ZERO, 0.24, 0.95)


## Shavings, swept into a heap that is never taken away.
func _sweepings(how: Dictionary) -> void:
	var wide: float = how.get("wide", 0.8)
	tint(Color(0.66, 0.5, 0.32), func() -> void: heap(MATTE, UP * -0.03, [Vector2(wide / 2.0, 0.0), Vector2(wide * 0.36, wide * 0.13), Vector2(wide * 0.16, wide * 0.23), Vector2(0.0, wide * 0.26)] as Array[Vector2], 0.42, 18, Vector3(rng.randf_range(0.9, 1.3), 0.9, rng.randf_range(0.75, 1.0)), 0.32))
	for i in 44:
		var t := rng.randf() * rng.randf_range(1.0, 1.7)
		var turn := rng.randf() * TAU
		var at := Vector3(cos(turn), 0, sin(turn)) * wide * 0.5 * t + UP * maxf(wide * 0.26 * (1.0 - t * 1.02), 0.01)
		tint(Color(0.82, 0.66, 0.44), func() -> void: ring(MATTE, at, rng.randf_range(0.018, 0.04), 0.008, off3(1.0).normalized(), rng.randf_range(0.5, 0.95), 3), 0.2)
	solid_round(UP * -0.05, wide * 0.6, wide * 0.2)


## Oak for a room that is not there yet; "short" of them were sawn too short.
func _beam_stack(how: Dictionary) -> void:
	var long: float = how.get("long", 3.6)
	for x: float in [-1.0, 1.0]:
		beam(Vector3(x * long * 0.32, 0.04, -0.6), Vector3(x * long * 0.32, 0.04, 0.6), 0.12, 0.12, UP)
	var y := 0.1
	for row in 3:
		for i in 4 - row:
			beam(Vector3(-long / 2.0 + off(0.28), y + 0.09, (i - (3 - row) / 2.0) * 0.24 + off(0.025)), Vector3(long / 2.0 + off(0.28), y + 0.09, (i - (3 - row) / 2.0) * 0.24 + off(0.025)), 0.18 + off(0.02), 0.18, UP)
		y += 0.185
	solid(UP * 0.3, Vector3(long, 0.75, 0.95))
	for i: int in int(how.get("short", 3)):
		var z: float = 0.78 + 0.22 * i
		beam(Vector3(-0.9 + off(0.2), 0.06, z + off(0.05)), Vector3(0.55 + 0.1 * i, 0.06, z + off(0.09)), 0.16, 0.16, UP)
	if how.get("short", 3) > 0:
		solid(Vector3(-0.15, 0.03, 1.0), Vector3(1.6, 0.26, 0.6))


## Hazel, as it came from the wood, tied in a bundle: "count" of those.
func _rods(how: Dictionary) -> void:
	var long: float = how.get("long", 2.1)
	for bundle: int in int(how.get("count", 2)):
		# Every third lies on the two before it.
		var z: float = (bundle - bundle / 3) * 0.37 - (0.555 if bundle % 3 == 2 else 0.0)
		var y := 0.15 + (0.27 if bundle % 3 == 2 else 0.0)
		for i in 24:
			var away := 0.15 * sqrt((i + 0.5) / 24.0)
			var at := Vector3(0, y + sin(i * 2.4) * away, z + cos(i * 2.4) * away)
			stick(at + Vector3(-long / 2.0 + off(0.12), 0, 0), at + Vector3(long / 2.0 + off(0.25), off(0.05), off(0.05)), rng.randf_range(0.009, 0.016), 0.006, BARK, 5)
		for x: float in [-0.5, 0.55]:
			ring(WICKER, Vector3(x, y, z), 0.165, 0.009, Vector3.RIGHT)
		solid(Vector3(0, y, z), Vector3(long, 0.32, 0.36))


## Bundles that stand in a rack, from the shortest to the longest.
func _sticks_sorted(how: Dictionary) -> void:
	var count: int = how.get("count", 6)
	var wide := count * 0.24
	for y: float in [0.12, 0.42]:
		for z: float in [-0.12, 0.12]:
			beam(Vector3(-wide / 2.0, y, z), Vector3(wide / 2.0, y, z), 0.035, 0.03, UP)
	for i in count + 1:
		for z: float in [-0.12, 0.12]:
			beam(Vector3(-wide / 2.0 + 0.24 * i, -0.3, z), Vector3(-wide / 2.0 + 0.24 * i, 0.46, z), 0.035, 0.035)
	for i in count:
		var long := lerpf(0.35, 1.05, float(i) / maxi(count - 1, 1))
		for k in 13:
			var away := 0.08 * sqrt((k + 0.5) / 13.0)
			var at := Vector3(-wide / 2.0 + 0.12 + 0.24 * i + cos(k * 2.4) * away, 0.0, sin(k * 2.4) * away)
			stick(at, at + Vector3(off(0.05), long + off(0.035), off(0.05)), rng.randf_range(0.008, 0.014), 0.01, WICKER if k % 3 else TIMBER, 5)
	solid(UP * 0.3, Vector3(wide, 0.8, 0.3))


## Split wood for the fire, "long" metres: thrown up as it came, lower at the end where they take it from, with some that rolled off, and bark over what has to stay dry.
func _firewood(how: Dictionary) -> void:
	var long: float = how.get("long", 1.8)
	var high: float = how.get("high", 1.0)
	var taken := 1.0 if rng.randf() < 0.5 else -1.0
	var from := rng.randf() * 50.0
	var top := func(x: float) -> float:
		var t := x / long * 2.0 * taken
		return high * (1.0 + 0.16 * skin._noise.get_noise_2d(x * 1.1, from) - 0.62 * smoothstep(0.25, 1.05, t) - 0.12 * smoothstep(0.6, 1.0, -t))
	for x: float in [-1.0, 1.0]:
		stick(Vector3(x * (long / 2.0 + 0.05), -0.4, off(0.05)), Vector3(x * (long / 2.0 + rng.randf_range(0.06, 0.2)), high * rng.randf_range(0.85, 1.2), off(0.08)), 0.042, 0.03, BARK, 6, 2.0)
	var log := func(at: Vector3, turned: Basis, thick: float) -> void:
		var half := turned * Vector3(0, 0, rng.randf_range(0.15, 0.23))
		pole(TIMBER if rng.randf() < 0.7 else BARK, PackedVector3Array([at - half, at + off3(0.008), at + half]), [thick, thick * 1.03, thick * rng.randf_range(0.82, 1.0)], [3, 4, 5, 7][rng.randi() % 4], true, TIMBER)
	var y := 0.045
	while y < high * 1.2:
		var x := -long / 2.0 + 0.09 * rng.randf()
		while x < long / 2.0 - 0.05:
			var thick := rng.randf_range(0.036, 0.078)
			if y < top.call(x):
				log.call(Vector3(x + thick, y + off(0.014), off(0.05)), Basis.from_euler(Vector3(off(0.07), off(0.13), 0)), thick)
			x += thick * rng.randf_range(1.6, 1.95)
		y += rng.randf_range(0.084, 0.104)
	for i in ceili(long * 3.0):
		var x := taken * long * rng.randf_range(-0.15, 0.62)
		log.call(Vector3(x + off(0.15), 0.05, 0.3 + pow(rng.randf(), 1.5) * 0.65), Basis(UP, off(1.5)), rng.randf_range(0.036, 0.07))
	# The bark lies where the wood is highest.
	var a := -taken * long * 0.52
	var b := taken * long * rng.randf_range(0.0, 0.16)
	for i in 3:
		var z := -0.17 + 0.17 * i
		var parts := maxi(1, roundi(absf(b - a) / 0.8))
		for k in parts:
			var from_x := lerpf(a, b, float(k) / parts)
			var to_x := lerpf(a, b, (k + 1.12) / parts)
			board(BARK, Vector3(from_x, float(top.call(from_x)) + 0.07 + off(0.02), z + off(0.03)), Vector3(to_x, float(top.call(to_x)) + 0.08 + off(0.02), z + off(0.03)), 0.2, 0.022, Vector3(0, off(0.25), 1))
	lump(STONE, Vector3(lerpf(a, b, 0.6), float(top.call(lerpf(a, b, 0.6))) + 0.13, off(0.06)), Vector3(0.22, 0.12, 0.18), 0.06, 0.025, Basis(UP, off(1.0)))
	solid(Vector3(-taken * long * 0.13, high * 0.45, 0), Vector3(long * 0.76, high + 0.1, 0.46))
	solid(Vector3(taken * long * 0.36, high * 0.2, 0), Vector3(long * 0.34, high * 0.5, 0.46))


## A wheel round [param middle], its axle along z of [param turned].
func _wheel_at(middle: Vector3, radius: float, thick: float, turned: Basis, spokes := 10, tyre := IRON, broken := -1, wood := TIMBER) -> void:
	var axle := turned * Vector3.BACK
	var place := func(turn: float, away: float) -> Vector3: return middle + turned * Vector3(cos(turn) * away, sin(turn) * away, 0)
	var felloes := 5
	for i in felloes:
		var path := PackedVector3Array()
		for k in 6:
			path.append(place.call(TAU * (i + k / 5.0 * 0.985) / felloes, radius - thick * 0.6))
		for k in 5:
			board(wood, path[k], path[k + 1] + (path[k + 1] - path[k]) * 0.04, thick * 1.15, thick, (path[k] - middle).normalized())
	lathe(tyre, middle - axle * thick * 0.5, [Vector2(radius - 0.004, 0.0), Vector2(radius + 0.01, 0.0), Vector2(radius + 0.01, thick), Vector2(radius - 0.004, thick)], 28, axle)
	pole(wood, PackedVector3Array([middle - axle * thick * 1.7, middle - axle * thick, middle + axle * thick, middle + axle * thick * 1.7]), [radius * 0.13, radius * 0.18, radius * 0.18, radius * 0.12], 10)
	for i in spokes:
		var turn := TAU * (i + 0.5) / spokes
		var end := 0.45 if i == broken else 0.95
		pole(wood, PackedVector3Array([place.call(turn, radius * 0.12), place.call(turn, radius * end)]), [radius * 0.045, radius * 0.036], 6)


## A wheel that "leans" against what is behind it; with "broken" one of its spokes is.
func _wheel(how: Dictionary) -> void:
	var radius: float = how.get("wide", 1.1) / 2.0
	var lean: float = how.get("leans", 0.22)
	_wheel_at(Vector3(0, radius * cos(lean) - 0.02, -radius * sin(lean) * 0.5), radius, 0.07, Basis(Vector3.RIGHT, -lean), 10, IRON, 3 if how.get("broken", false) else -1)
	if how.get("broken", false):
		stick(Vector3(-0.2, 0.03, 0.3), Vector3(0.12, 0.03, 0.36), 0.024, 0.02, TIMBER)
	solid(Vector3(0, radius, 0), Vector3(radius * 1.7, radius * 2.0, 0.16), Basis(Vector3.RIGHT, -lean))
	var rim := Vector3(0, radius * 2.0 * cos(lean) - 0.04, -radius * sin(lean) * 1.5)
	leaning.append(PackedVector3Array([rim * 0.8, rim]))


## A two-wheeled cart, its shafts on the ground before it; "paint": the colour of its wheels is that of the plot.
func _cart(_how: Dictionary) -> void:
	var tilt := Basis(Vector3.RIGHT, 0.16)
	var up := 0.72
	var put := func(at: Vector3) -> Vector3: return UP * up + tilt * at
	for i in 5:
		board(BOARDS, put.call(Vector3((i - 2) * 0.27, 0, -1.25)), put.call(Vector3((i - 2) * 0.27, 0, 1.2)), 0.26, 0.03, Vector3.RIGHT)
	for x: float in [-1.0, 1.0]:
		beam(put.call(Vector3(x * 0.5, -0.07, -1.35)), put.call(Vector3(x * 0.42, -0.07, 3.1)), 0.1, 0.09, UP)
		for k in 2:
			board(PAINT, put.call(Vector3(x * 0.7, 0.16 + 0.23 * k, -1.25)), put.call(Vector3(x * 0.7, 0.16 + 0.23 * k, 1.2)), 0.21, 0.025)
		for z: float in [-1.15, 0.0, 1.1]:
			beam(put.call(Vector3(x * 0.735, -0.1, z)), put.call(Vector3(x * 0.8, 0.62, z)), 0.05, 0.05)
		_wheel_at(Vector3(x * 0.92, 0.66, -0.12), 0.66, 0.07, Basis(UP, PI / 2.0), 12)
		solid(Vector3(x * 0.92, 0.62, -0.12), Vector3(0.12, 1.3, 1.1))
	for k in 2:
		board(PAINT, put.call(Vector3(-0.7, 0.16 + 0.23 * k, 1.22)), put.call(Vector3(0.7, 0.16 + 0.23 * k, 1.22)), 0.21, 0.025)
	pole(TIMBER, PackedVector3Array([Vector3(-0.98, 0.66, -0.12), Vector3(0.98, 0.66, -0.12)]), [0.05, 0.05], 8)
	solid(put.call(Vector3(0, 0.2, 0)), Vector3(1.5, 0.62, 2.5), tilt)
	for x: float in [-1.0, 1.0]:
		solid(put.call(Vector3(x * 0.45, -0.07, 2.1)), Vector3(0.1, 0.1, 1.9), tilt)
	for i in 14:
		tuft(STRAW, put.call(Vector3(off(0.55), 0.03, off(1.0))), Vector3(off(1.0), 0.1, off(1.0)), 0.25, 5, 0.1)


## Collars, bridles and traces on pegs, under a small roof.
func _harness_rack(_how: Dictionary) -> void:
	for x: float in [-1.0, 1.0]:
		beam(Vector3(x * 0.85, -0.5, 0), Vector3(x * 0.85, 1.92, 0), 0.1, 0.1)
		solid(Vector3(x * 0.85, 0.8, 0), Vector3(0.12, 2.0, 0.12))
	for y: float in [1.1, 1.55]:
		beam(Vector3(-0.95, y, 0), Vector3(0.95, y, 0), 0.1, 0.05)
	gable_roof(BOARDS, 2.2, 0.3, 1.78, 1.92, 0.05)
	for i in 5:
		pole(TIMBER, PackedVector3Array([Vector3(-0.7 + 0.35 * i, 1.54, 0), Vector3(-0.7 + 0.35 * i, 1.58, 0.17)]), [0.018, 0.014], 6)
	var leather := Color(0.24, 0.13, 0.07)
	for x: float in [-0.7, 0.0]:
		tint(leather, func() -> void: _oval(MATTE, Vector3(x, 1.28, 0.12), Vector2(0.18, 0.3), 0.055))
		tint(PAPER.darkened(0.3), func() -> void: _oval(MATTE, Vector3(x, 1.28, 0.16), Vector2(0.15, 0.26), 0.03))
	tint(leather, func() -> void:
		for i in 4:
			var x := 0.32 + 0.1 * i
			var path := PackedVector3Array()
			for k in 9:
				path.append(Vector3(x + 0.07 * sin(PI * k / 8.0), 1.55 - (0.62 + 0.09 * i) * sin(PI * k / 8.0), 0.09 + 0.02 * i))
			pole(MATTE, path, [0.012, 0.012], 5, false))
	ring(IRON, Vector3(0.45, 0.84, 0.12), 0.05, 0.007, Vector3.BACK)
	solid(Vector3(0, 1.3, 0.06), Vector3(1.7, 0.8, 0.2))


func _oval(name: String, middle: Vector3, half: Vector2, thick: float) -> void:
	var path := PackedVector3Array()
	for k in 17:
		path.append(middle + Vector3(cos(TAU * k / 16.0) * half.x, sin(TAU * k / 16.0) * half.y, 0))
	pole(name, path, [thick, thick], 7, false)


## A stack of them, to hold hives on a cart; "count".
func _hurdles(how: Dictionary) -> void:
	var count: int = how.get("count", 7)
	for i in count:
		var y := 0.06 + 0.07 * i
		var turned := Basis(UP, off(0.13))
		for k in 5:
			stick(turned * Vector3(-0.95 + 0.475 * k, 0, -0.56) + UP * y, turned * Vector3(-0.95 + 0.475 * k, 0, 0.56) + UP * y, 0.022, 0.018, BARK, 5)
		for k in 9:
			stick(turned * Vector3(-1.02, 0, -0.48 + 0.12 * k) + UP * (y + 0.02 * (1.0 if k % 2 else -1.0)), turned * Vector3(1.02, 0, -0.48 + 0.12 * k) + UP * (y + 0.02 * (1.0 if k % 2 else -1.0)), 0.014, 0.011, WICKER, 5)
	solid(UP * (0.035 * count), Vector3(2.05, 0.07 * count + 0.1, 1.1))


## With straw in it, and warm. Each load was tipped where the last one ended.
func _dung_heap(how: Dictionary) -> void:
	var wide: float = how.get("wide", 2.4)
	var high := wide * 0.3
	for one: Array in [[Vector3.ZERO, 1.0], [Vector3(-0.27, 0, 0.13), 0.62], [Vector3(0.3, 0, -0.06), 0.52]]:
		var size: float = one[1] * wide * 0.86
		var up: float = high * (0.35 + 0.65 * float(one[1]))
		heap(SOIL, (one[0] + off3(0.03) * Vector3(1, 0, 1)) * wide + UP * -0.15, [Vector2(size * 0.6, 0.0), Vector2(size * 0.53, up * 0.22), Vector2(size * 0.45, up * 0.46), Vector2(size * 0.35, up * 0.74), Vector2(size * 0.23, up * 0.98), Vector2(size * 0.1, up * 1.12), Vector2(0.0, up * 1.15)] as Array[Vector2], 0.24, 32, Vector3(1.0, 1.0, 0.82), 0.22)
		for i in ceili(75 * float(one[1])):
			var t := sqrt(rng.randf())
			var turn := rng.randf() * TAU
			tuft(STRAW, one[0] * wide + Vector3(cos(turn) * size * 0.5 * t, up * (1.0 - t * t) * 0.92, sin(turn) * size * 0.42 * t), Vector3(cos(turn), 0.2, sin(turn)), 0.26, 4, 0.12)
	for i in 24:
		var out := Vector2.from_angle(rng.randf() * TAU) * wide * rng.randf_range(0.45, 0.75)
		tuft(STRAW, Vector3(out.x, 0.02, out.y * 0.8), Vector3(out.x, 0.1, out.y), 0.24, 4, 0.12)
	solid(UP * high * 0.3, Vector3(wide * 0.75, high * 0.9, wide * 0.6))
	solid(UP * high * 0.1, Vector3(wide * 0.95, high * 0.5, wide * 0.72))
	if how.get("fork", true):
		_fork_at(Vector3(wide * 0.12, high * 0.7, 0.1), Vector3(0.25, 1.0, 0.12))


## Round, thatched by its own hay, and pulled crooked by its own weight: it hangs over to one side, was eaten into on another, and a slice is cut out of it that the cows had. What was dropped on the way lies before it.
func _haystack(how: Dictionary) -> void:
	var wide: float = how.get("wide", 4.0)
	var high: float = how.get("high", 3.9)
	var on := skin.surface(HAY)
	var sides := 64
	var profile := [Vector2(0.45, -0.15), Vector2(0.465, 0.06), Vector2(0.485, 0.16), Vector2(0.505, 0.28), Vector2(0.52, 0.38), Vector2(0.5, 0.45), Vector2(0.45, 0.53), Vector2(0.38, 0.63), Vector2(0.29, 0.74), Vector2(0.19, 0.85), Vector2(0.1, 0.94), Vector2(0.03, 0.985)]
	var from := Vector3(rng.randf(), rng.randf(), rng.randf()) * 50.0
	var hangs := rng.randf_range(2.6, 5.4)
	var eaten := hangs + PI + off(0.5)
	if absf(angle_difference(eaten, PI / 2.0)) < 1.1:
		eaten += 1.6
	var leans := Vector3(cos(hangs), 0, sin(hangs)) * wide * 0.13
	# Where they take it from, in front: a hollow that they have pulled and cut deeper and deeper, with the top hanging over it.
	var hollow := PI / 2.0 + off(0.25)
	var taken := func(turn: float, y: float) -> float:
		var wide_at := (0.62 - 0.3 * y) * (1.0 + 0.7 * skin._noise.get_noise_2d(y * 9.0, float(turn > hollow) * 30.0 + from.x))
		return exp(-pow(absf(angle_difference(turn, hollow)) / wide_at, 3.0)) * (1.0 - smoothstep(0.4, 0.66, y + 0.12 * skin._noise.get_noise_2d(turn * 4.0, from.y)))
	var place := func(turn: float, one: Vector2) -> Vector3:
		var way := Vector3(cos(turn), 0, sin(turn))
		var bump := 1.0 + 0.24 * skin._noise.get_noise_3dv(from + way * 1.5 + UP * one.y * 1.8) + 0.11 * skin._noise.get_noise_3dv(from + way * 5.0 + UP * one.y * 8.0)
		var hung := 0.16 * exp(-pow(angle_difference(turn, hangs) / 0.9, 2.0)) * exp(-pow((one.y - 0.33) / 0.17, 2.0))
		var bitten := 0.27 * exp(-pow(angle_difference(turn, eaten) / 0.55, 2.0)) * (1.0 - smoothstep(0.2, 0.42, one.y))
		return Vector3(way.x, 0, way.z * 0.92) * one.x * wide * (bump + hung - bitten) * (1.0 - 0.56 * taken.call(turn, one.y)) + leans * pow(maxf(one.y, 0.0), 1.5) + UP * one.y * high * (1.0 - 0.05 * cos(turn - hangs) * float(one.y > 0.4))
	var rows := []
	for i in profile.size():
		var row := PackedInt32Array()
		for k in sides + 1:
			var turn := TAU * k / sides
			var at: Vector3 = place.call(turn, profile[i])
			var over: Vector3 = place.call(turn, profile[mini(i + 1, profile.size() - 1)]) - place.call(turn, profile[maxi(i - 1, 0)])
			var along: Vector3 = place.call(turn + 0.08, profile[i]) - place.call(turn - 0.08, profile[i])
			var normal := over.cross(along).normalized()
			if normal.dot(Vector3(cos(turn), 0.3, sin(turn))) < 0.0:
				normal = -normal
			row.append(on.add(at, normal, UP, Vector2(turn * wide * 0.5, at.y) / 1.15, 0.0, Vector2(0.5, 0.45), maxf(0.4 * float(i < 2), 0.45 * taken.call(turn, profile[i].y))))
		rows.append(row)
	for i in rows.size() - 1:
		for k in sides:
			skin._two(on, [rows[i][k], rows[i][k + 1], rows[i + 1][k + 1], rows[i + 1][k]], on.normals[rows[i][k]] + on.normals[rows[i + 1][k + 1]])
	for i in 420:
		var one: Vector2 = profile[rng.randi_range(1, 10)]
		var turn := rng.randf() * TAU
		tuft(HAY, place.call(turn, one), Vector3(cos(turn), -0.7, sin(turn)), 0.34, 4, 0.14)
	# What was pulled out and not all taken along.
	for one: Array in [[Vector3(0.25, 0, 0.3), 0.8], [Vector3(-0.3, 0, 0.52), 0.55], [Vector3(cos(eaten), 0, sin(eaten)) * 0.5, 0.7]]:
		var size: float = one[1]
		heap(HAY, one[0] * wide + UP * -0.05, [Vector2(size, 0.0), Vector2(size * 0.72, size * 0.2), Vector2(size * 0.35, size * 0.36), Vector2(0.0, size * 0.4)] as Array[Vector2], 0.5, 20, Vector3(1.1, 1.0, 0.85), 0.35)
		for i in 26:
			var out := Vector2.from_angle(rng.randf() * TAU) * size * rng.randf_range(0.2, 1.7)
			tuft(HAY, one[0] * wide + Vector3(out.x, maxf(0.03, size * 0.36 - out.length() * 0.34), out.y), Vector3(out.x, 0.25, out.y), 0.3, 5, 0.12)
	# A pole through it, and stones on ropes, so that it stays.
	var top := leans + UP * high * 0.96
	stick(top - UP * high * 0.1, top + UP * 0.5 + leans * 0.25, 0.05, 0.03)
	for turn: float in [3.1 + off(0.3), 4.3 + off(0.4), 5.6 + off(0.3)]:
		var low := rng.randi_range(4, 6)
		var path := PackedVector3Array([top])
		for i in range(10, low, -1):
			path.append(place.call(turn + 0.1 * sin(i * 1.3), profile[i]) + Vector3(cos(turn), 0.4, sin(turn)) * 0.03)
		path.append(path[-1] + Vector3(cos(turn) * 0.09, -0.35, sin(turn) * 0.09))
		pole(ROPE, path, [0.016, 0.016], 5, false)
		lump(STONE, path[-1] + Vector3.DOWN * 0.1, Vector3(0.24, 0.2, 0.2) * rng.randf_range(0.8, 1.25), 0.08, 0.03)
	for turn: float in [PI, PI * 1.5, 0.0]:
		solid(Vector3(cos(turn), 0, sin(turn)) * wide * 0.2 + UP * high * 0.42 + leans * 0.4, Vector3(wide * 0.52, high * 0.95, wide * 0.52), Basis(UP, PI / 4.0))
	for side: float in [-1.0, 1.0]:
		var turn := hollow + side * 1.15
		solid(Vector3(cos(turn), 0, sin(turn)) * wide * 0.3 + UP * high * 0.3, Vector3(wide * 0.3, high * 0.8, wide * 0.3))


## Shelves in a cage, for what mice also like.
func _cheese_cage(_how: Dictionary) -> void:
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			beam(Vector3(x * 0.55, -0.35, z * 0.32), Vector3(x * 0.55, 1.62, z * 0.32), 0.06, 0.06)
	for y: float in [0.45, 0.85, 1.25]:
		board(BOARDS, Vector3(-0.55, y, 0), Vector3(0.55, y, 0), 0.62, 0.025, Vector3.BACK)
		for i in 3:
			if rng.randf() < 0.86:
				tint(Color(0.82, 0.68, 0.38).lerp(Color(0.7, 0.58, 0.42), rng.randf()), func() -> void:
					lathe(MATTE, Vector3(-0.35 + 0.35 * i, y + 0.013, off(0.06)), [Vector2(0.13, 0.0), Vector2(0.145, 0.02), Vector2(0.145, 0.1), Vector2(0.13, 0.12), Vector2(0.0, 0.122)], 16), 0.1)
	gable_roof(BOARDS, 1.44, 0.35, 1.6, 1.76, 0.1)
	# Withies, so close that nothing gets through but the wind.
	for i in 14:
		var x := -0.52 + 0.08 * i
		for z: float in [-1.0, 1.0]:
			stick(Vector3(x, 0.4, z * 0.35), Vector3(x + off(0.01), 1.6, z * 0.35), 0.008, 0.007, WICKER, 4)
	for i in 8:
		for x: float in [-1.0, 1.0]:
			stick(Vector3(x * 0.58, 0.4, -0.28 + 0.08 * i), Vector3(x * 0.58, 1.6, -0.28 + 0.08 * i), 0.008, 0.007, WICKER, 4)
	solid(UP * 0.8, Vector3(1.22, 2.0, 0.76))


## Low, with a ramp, and a door that somebody shuts at dusk.
func _goose_house(_how: Dictionary) -> void:
	var half := Vector2(0.95, 0.7)
	for side: String in ["back", "left", "right"]:
		_board_wall(side, half, func(_at: Vector2) -> float: return 0.95, INF, false)
	for x: float in [-0.72, 0.72]:
		board(BOARDS, Vector3(x, -0.3, half.y), Vector3(x, 0.92, half.y), 0.48, 0.025, Vector3.RIGHT)
	board(BOARDS, Vector3(-0.5, 0.84, half.y), Vector3(0.5, 0.84, half.y), 0.2, 0.025)
	box(DARK, Vector3(0, 0.4, half.y - 0.1), Vector3(0.95, 0.75, 0.05))
	for i in 3:
		board(BOARDS, Vector3((i - 1) * 0.17, 0.2, half.y + 0.05), Vector3((i - 1) * 0.17, -0.04, half.y + 0.7), 0.16, 0.02, Vector3.RIGHT)
	thatch(Vector2(1.2, 1.0), func(at: Vector2) -> float: return 1.62 - absf(at.y) * 0.75 + 0.03 * sin(at.x * 4.0), 0.17)
	for x: float in [-1.0, 1.0]:
		for turned: float in [-1.0, 1.0]:
			skin.face(BOARDS, PackedVector3Array([Vector3(x * half.x, 0.9, -half.y), Vector3(x * half.x, 0.9, half.y), Vector3(x * half.x, 1.45, 0)]), Vector3(turned, 0, 0), Vector3.BACK, Vector3.ZERO, HouseSkin.SEEN)
	for i in 8:
		tuft(STRAW, Vector3(off(0.4), 0.03, half.y + rng.randf() * 0.7), Vector3(off(1.0), 0.1, off(1.0)), 0.2, 5, 0.1)
	solid(UP * 0.6, Vector3(half.x * 2.0 + 0.1, 1.9, half.y * 2.0 + 0.05))


## A low wall with milk churns upside down on it.
func _churn_wall(how: Dictionary) -> void:
	var long: float = how.get("long", 2.4)
	_low_wall(long, 0.62, 0.4)
	for i: int in int(how.get("count", 5)):
		_churn({"upside": true, "foot": Vector3(-long / 2.0 + 0.3 + 0.41 * i + off(0.06), 0.62, off(0.07))})


func _low_wall(long: float, high: float, deep: float) -> void:
	var y := -0.35
	while y < high - 0.05:
		var row := minf(rng.randf_range(0.17, 0.25), high - y)
		var x := -long / 2.0
		while x < long / 2.0 - 0.05:
			var wide := minf(rng.randf_range(0.24, 0.5), long / 2.0 - x)
			lump(STONE, Vector3(x + wide / 2.0, y + row / 2.0, off(0.015)), Vector3(wide - 0.012, row - 0.008, deep + off(0.03)), 0.05, 0.016)
			x += wide
		y += row
	solid(UP * (high / 2.0 - 0.1), Vector3(long, high + 0.2, deep))


## To tie horses to.
func _tie_rail(how: Dictionary) -> void:
	var long: float = how.get("long", 2.6)
	for x: float in [-1.0, 1.0]:
		stick(Vector3(x * long * 0.42, -0.5, 0), Vector3(x * long * 0.42, 1.12, 0), 0.075, 0.065, BARK, 8)
		solid_round(Vector3(x * long * 0.42, -0.1, 0), 0.16, 1.2)
	stick(Vector3(-long / 2.0, 1.02, 0), Vector3(long / 2.0, 1.05, 0), 0.055, 0.05, TIMBER, 8)
	rope(Vector3(0.2, 1.04, 0.05), Vector3(0.26, 0.62, 0.06), 0.012)
	ring(ROPE, Vector3(0.2, 1.03, 0), 0.066, 0.013, Vector3.RIGHT)
	solid(UP * 1.03, Vector3(long, 0.12, 0.12))


## An oak trunk for an itch: whoever had one leaned on it, and now it leans too. It is thin and shiny from the knee of a cow to her shoulder, with hair in the cracks.
func _rubbing_post(how: Dictionary) -> void:
	var high: float = how.get("high", 1.75)
	var leans := Vector3(off(0.05), 0, rng.randf_range(0.07, 0.13))
	var at := func(up: float) -> Vector3: return UP * up + leans * up + Vector3(0.025 * sin(up * 4.0), 0, 0.02 * sin(up * 3.0 + 1.0))
	pole(BARK, PackedVector3Array([at.call(-0.6), at.call(0.0), at.call(0.3), at.call(0.47)]), [0.2, 0.185, 0.165, 0.135], 11)
	pole(TIMBER, PackedVector3Array([at.call(0.42), at.call(0.6), at.call(0.85), at.call(1.1), at.call(1.3)]), [0.128, 0.105, 0.092, 0.101, 0.13], 11, false)
	pole(BARK, PackedVector3Array([at.call(1.25), at.call(1.36), at.call(high * 0.9), at.call(high)]), [0.13, 0.15, 0.155, 0.14], 11, true, TIMBER)
	stick(at.call(high * 0.84), (at.call(high * 0.84) as Vector3) + Vector3(0.3, 0.16, -0.06), 0.05, 0.035, BARK, 7)
	for i in 7:
		var up := rng.randf_range(0.5, 1.28)
		var turn := rng.randf() * TAU
		var out := Vector3(cos(turn), 0, sin(turn))
		tuft(HAY, (at.call(up) as Vector3) + out * 0.095, out * 0.5 - UP, rng.randf_range(0.05, 0.1), 7, 0.02)
	for i in 5:
		var turn := i * 1.4 + off(0.5)
		lump(STONE, Vector3(cos(turn), 0.0, sin(turn)) * rng.randf_range(0.24, 0.34), Vector3(rng.randf_range(0.14, 0.3), 0.17, rng.randf_range(0.12, 0.2)), 0.06, 0.03, Basis(UP, rng.randf() * TAU))
	solid_round(UP * -0.1, 0.34, high + 0.1)


## A block of salt on a stake, which tongues have made a saddle.
func _salt_lick(_how: Dictionary) -> void:
	pole(BARK, PackedVector3Array([UP * -0.5, UP * 0.3, UP * 0.62]), [0.1, 0.09, 0.085], 9, true, TIMBER)
	box(TIMBER, Vector3(0, 0.64, 0), Vector3(0.42, 0.05, 0.34), Basis(UP, off(0.2)))
	for side: float in [-1.0, 1.0]:
		box(TIMBER, Vector3(0, 0.69, side * 0.16), Vector3(0.42, 0.07, 0.03))
	tint(Color(0.83, 0.77, 0.72), func() -> void:
		lump(MATTE, Vector3(-0.1, 0.74, 0.0), Vector3(0.14, 0.17, 0.23), 0.06, 0.02)
		lump(MATTE, Vector3(0.0, 0.7, 0.01), Vector3(0.18, 0.1, 0.22), 0.05, 0.015)
		lump(MATTE, Vector3(0.1, 0.735, -0.01), Vector3(0.12, 0.14, 0.22), 0.05, 0.02))
	solid_round(UP * -0.1, 0.2, 0.9)
	solid(UP * 0.7, Vector3(0.42, 0.2, 0.34))


## Who may graze here: a board under a small roof, with "title" over it, a hole for each of the "names", and "rule" below. A peg is in the hole of who has a beast there now ("in"); the others hang in a bunch on
## a nail. It was written by several people, whenever somebody came to live there: "hands" says who of the names writes otherwise than quickly, each with a brush or a paint of their own, and the rule is of who made it.
func _peg_board(how: Dictionary) -> void:
	var names: Array = how.get("names", [])
	var has: Array = how.get("in", [])
	var hands: Dictionary = how.get("hands", {})
	const COLUMNS := 4
	const PITCH := 0.5
	var wide := COLUMNS * PITCH + 0.12
	var low := 0.72
	# One plank for what it is, one for each line of names, and one for what is allowed.
	var planks: Array[float] = [0.27]
	for i in ceili(names.size() / float(COLUMNS)):
		planks.append(0.165 + off(0.012))
	planks.append(0.2)
	var high: float = planks.reduce(func(sum: float, one: float) -> float: return sum + one, 0.0)
	for x: float in [-1.0, 1.0]:
		stick(Vector3(x * (wide / 2.0 - 0.07), -0.7, -0.07), Vector3(x * (wide / 2.0 - 0.09) + off(0.03), low + high + 0.22, -0.07), 0.07, 0.06, BARK, 9)
	# Two boards, so that the rain goes to both sides of it.
	for side: float in [-1.0, 1.0]:
		board(BOARDS, Vector3(-wide / 2.0 - 0.13, low + high + 0.17, side * 0.13 - 0.03), Vector3(wide / 2.0 + 0.11, low + high + 0.19, side * 0.13 - 0.03), 0.32, 0.025, Vector3(0, -0.45, side))
	# The planks are planed, because they are written on: one that bends, as of board(), goes through its letters.
	var on := 0.023
	var top := low + high
	for i in planks.size():
		var y := top - planks[i] / 2.0
		top -= planks[i]
		skin.box(BOARDS, Vector3(off(0.035), y + off(0.004), 0), Basis(Vector3.BACK, off(0.003)), Vector3(wide + off(0.04), planks[i] - 0.008, 0.035), HouseSkin.SEEN, 0.0, 0)
		if i == 0:
			say(how.get("title", ""), Transform3D(Basis(Vector3.BACK, off(0.01)), Vector3(-0.05, y, on)), Vector2(wide - 0.1, planks[i] - 0.008), 0.145, "brush", "paint")
		elif i == planks.size() - 1:
			say(how.get("rule", ""), Transform3D(Basis(Vector3.BACK, off(0.008)), Vector3(-0.13, y, on)), Vector2(wide - 0.3, planks[i] - 0.008), 0.078, "neat", "paint")
		else:
			for column in COLUMNS:
				var number := (i - 1) * COLUMNS + column
				if number < names.size():
					_peg(names[number], names[number] in has, hands.get(names[number], "quick"), Vector2(PITCH - 0.07, planks[i] - 0.008), Vector3(-wide / 2.0 + 0.1 + column * PITCH + off(0.012), y + off(0.006), on))
	var nail := Vector3(wide / 2.0 - 0.2, low + 0.11, 0.02)
	pole(IRON, PackedVector3Array([nail - Vector3.BACK * 0.01, nail + Vector3.BACK * 0.05]), [0.005, 0.006], 5)
	for i in maxi(names.size() - has.size(), 0) / 2:
		var hangs := nail + Vector3(off(0.05), -0.1 - rng.randf() * 0.07, 0.02 + rng.randf() * 0.03)
		rope(nail + Vector3.BACK * 0.035, hangs, 0.003)
		pole(TIMBER, PackedVector3Array([hangs + UP * 0.012, hangs + Vector3(off(0.02), -0.085, off(0.008))]), [0.015, 0.011], 6)
	solid(Vector3(0, low + high / 2.0, -0.02), Vector3(wide, high + 0.3, 0.16))
	for x: float in [-1.0, 1.0]:
		solid_round(Vector3(x * (wide / 2.0 - 0.07), -0.1, -0.07), 0.15, low + 0.1)


## The hole of a household, with its peg if that "is_in", and the name beside it in the "hand" of who lives there, which begins there however long it is: a long one is written smaller, so that it ends before the next hole.
func _peg(name: String, is_in: bool, hand: String, room: Vector2, at: Vector3) -> void:
	tint(SOOT, func() -> void: pole(MATTE, PackedVector3Array([at - Vector3.BACK * 0.02, at - Vector3.BACK * 0.004]), [0.016, 0.016], 8), 0.0)
	if is_in:
		pole(TIMBER, PackedVector3Array([at - Vector3.BACK * 0.02, at + Vector3(off(0.008), -0.014, 0.1)]), [0.014, 0.019], 7)
	var high := 0.05 + off(0.003)
	high *= minf(1.0, (room.x - 2.0 * HandWords.MARGIN * high) * 0.97 / HandWords.width_of(name, hand, high))
	var paints: Array[Color] = [Color(0.09, 0.06, 0.04), Color(0.05, 0.05, 0.06), Color(0.2, 0.07, 0.04), Color(0.06, 0.1, 0.16)]
	say_from(name, Transform3D(Basis(Vector3.BACK, off(0.025)), at + Vector3(0.018, 0.0, 0.0)), room, high, hand, "paint", paints[hash(name) % paints.size()])


## What a beast leaves: a "count" of them, one larger than the other, within "wide" metres. The oldest are pale and dry.
func _cowpats(how: Dictionary) -> void:
	var count := int(how.get("count", 3))
	var far: float = float(how.get("wide", 2.4)) / 2.0
	for i in count:
		var at := Vector3.ZERO if count == 1 else Vector3(off(far), 0.0, off(far))
		var size := rng.randf_range(0.11, 0.17)
		var age := rng.randf()
		tint(Color(0.2, 0.16, 0.08).lerp(Color(0.44, 0.38, 0.26), age), func() -> void:
			heap(MATTE, at, [Vector2(size * 1.05, -0.06), Vector2(size, 0.012), Vector2(size * 0.84, 0.036), Vector2(size * 0.58, 0.042), Vector2(size * 0.46, 0.06), Vector2(0.0, 0.066)] as Array[Vector2], 0.16, 13, Vector3(1.0, 1.0, rng.randf_range(0.75, 0.95)), off(0.2)))


## Eight pairs in a rack, for guests that she doesn't have.
func _slipper_rack(how: Dictionary) -> void:
	for x: float in [-1.0, 1.0]:
		board(BOARDS, Vector3(x * 0.6, -0.1, 0), Vector3(x * 0.6, 0.72, 0), 0.34, 0.025, Vector3.BACK)
	for y: float in [0.16, 0.5]:
		board(BOARDS, Vector3(-0.6, y, 0), Vector3(0.6, y, 0), 0.32, 0.022, Vector3(0, -0.25, 1))
	var colors := ["#7a3b2e", "#3f5a6b", "#8a7a3a", "#5a6b44", "#6b4a63", "#a5683a", "#4b4b52", "#93806a"]
	for i: int in int(how.get("pairs", 8)):
		var y: float = 0.16 if i < 4 else 0.5
		tint(Color(colors[i % colors.size()]), func() -> void:
			for side: float in [-1.0, 1.0]:
				var at := Vector3(-0.44 + 0.29 * (i % 4) + side * 0.055 + off(0.012), y + 0.05, 0.02 + off(0.035))
				heap(MATTE, at, [Vector2(0.05, -0.03), Vector2(0.05, 0.0), Vector2(0.035, 0.03), Vector2(0.0, 0.04)] as Array[Vector2], 0.05, 9, Vector3(0.9, 1.0, 2.2)))
	solid(UP * 0.32, Vector3(1.24, 0.84, 0.36))


## A slate on a post, "wide" and "high", with "text" in chalk, its capitals as high as "letters". The "hand" is that of who wrote it (HandWords), and a "list" begins each line at the same place.
func _slate(how: Dictionary) -> void:
	var size := Vector2(how.get("wide", 0.62), how.get("high", 0.78))
	var low: float = how.get("low", 0.75)
	beam(UP * -0.5, UP * (low + size.y + 0.04), 0.08, 0.06)
	tint(SLATE, func() -> void: box(MATTE, Vector3(0, low + size.y / 2.0, 0.05), Vector3(size.x, size.y, 0.02), Basis.IDENTITY, -1, 0.0, true), 0.0)
	for x: float in [-1.0, 1.0]:
		board(TIMBER, Vector3(x * size.x / 2.0, low - 0.03, 0.055), Vector3(x * size.x / 2.0, low + size.y + 0.03, 0.055), 0.05, 0.035, Vector3.RIGHT)
	for y: float in [low, low + size.y]:
		board(TIMBER, Vector3(-size.x / 2.0, y, 0.055), Vector3(size.x / 2.0, y, 0.055), 0.05, 0.035)
	say(how.get("text", ""), Transform3D(Basis.IDENTITY, Vector3(0, low + size.y / 2.0, 0.064)), size - Vector2.ONE * 0.05, how.get("letters", 0.032), how.get("hand", "quick"), "chalk", CHALK, how.get("list", false))
	solid(Vector3(0, low, 0.02), Vector3(0.12, low * 2.0, 0.12))
	solid(Vector3(0, low + size.y / 2.0, 0.04), Vector3(size.x, size.y, 0.08))


# -- Tools ---------------------------------------------------------------------------------

## It "leans" back so many metres, against what is there.
func _ladder(how: Dictionary) -> void:
	var long: float = how.get("long", 3.0)
	var leans: float = how.get("leans", 0.8)
	var foot := Vector3(0, -0.05, 0)
	var top := Vector3(0, sqrt(long * long - leans * leans), -leans)
	for x: float in [-1.0, 1.0]:
		stick(foot + Vector3(x * 0.24, 0, 0), top + Vector3(x * 0.19, 0, 0), 0.03, 0.025, TIMBER, 7)
	for i in floori(long / 0.29) - 1:
		var at := foot.lerp(top, (i + 0.8) * 0.29 / long)
		stick(at - Vector3(0.24, 0, 0), at + Vector3(0.24, 0, 0), 0.015, 0.014, TIMBER, 5)
	solid((foot + top) / 2.0, Vector3(0.52, long, 0.08), Basis(Vector3.RIGHT, -asin(leans / long)))
	leaning.append(PackedVector3Array([foot.lerp(top, 0.6), top]))


## A handle from [param foot] in the ground along [param way].
func _handle(foot: Vector3, way: Vector3, long: float) -> Vector3:
	var top := foot + way.normalized() * long
	stick(foot, top, 0.017, 0.016, TIMBER, 6)
	return top


## In the ground, where somebody stopped digging.
func _spade(_how: Dictionary) -> void:
	var way := Vector3(off(0.15), 1.0, -0.2).normalized()
	var top := _handle(UP * 0.12, way, 0.85)
	box(IRON, UP * 0.03, Vector3(0.19, 0.27, 0.012), Basis(Vector3.RIGHT, -0.18))
	pole(TIMBER, PackedVector3Array([top - Vector3(0.07, 0, 0), top + Vector3(0.07, 0, 0)]), [0.016, 0.016], 6)


func _fork(_how: Dictionary) -> void:
	_fork_at(Vector3.ZERO, Vector3(off(0.2), 1.0, -0.15))


func _fork_at(foot: Vector3, way: Vector3) -> void:
	way = way.normalized()
	var side := way.cross(Vector3.BACK).normalized()
	_handle(foot + way * 0.3, way, 1.1)
	for i in 3:
		pole(IRON, PackedVector3Array([foot + way * 0.32, foot + way * 0.24 + side * (i - 1) * 0.07, foot - way * 0.05 + side * (i - 1) * 0.075]), [0.009, 0.005], 5)


## On its back in the grass, or with "leans" against something.
func _rake(how: Dictionary) -> void:
	var up := Vector3(0, 1.0, -0.3).normalized() if how.get("leans", false) else Vector3(0.1, 0.03, 1.0).normalized()
	var top := _handle(UP * 0.04, up, 1.55)
	var side := Vector3.RIGHT
	if how.get("leans", false):
		leaning.append(PackedVector3Array([top * 0.6, top]))
	box(TIMBER, top, Vector3(0.5, 0.035, 0.03))
	for i in 9:
		pole(TIMBER, PackedVector3Array([top + side * (-0.22 + 0.055 * i), top + side * (-0.22 + 0.055 * i) + (Vector3(0, 0.1, 0.02) if not how.get("leans", false) else Vector3(0, 0, 0.1))]), [0.007, 0.005], 4)


## It "leans" against what is behind it, or else it lies where it fell.
func _broom(how: Dictionary) -> void:
	if not how.get("leans", true):
		_handle(Vector3(0, 0.06, 0.35), Vector3(0.05, -0.03, -1.0), 1.1)
		for i in 34:
			stick(Vector3(off(0.02), 0.06 + off(0.015), 0.32), Vector3(off(0.14), 0.045 + off(0.04), 0.78 + off(0.06)), 0.005, 0.003, WICKER, 4)
		ring(ROPE, Vector3(0, 0.06, 0.37), 0.034, 0.008, Vector3.BACK)
		return
	var top := _handle(UP * 0.4, Vector3(0.04, 1.0, -0.22), 1.1)
	for i in 34:
		stick(UP * 0.45 + Vector3(off(0.02), 0, off(0.02)), Vector3(off(0.13), 0.0, 0.05 + off(0.08)), 0.005, 0.003, WICKER, 4)
	ring(ROPE, UP * 0.42, 0.034, 0.008)
	solid((UP * 0.4 + top) / 2.0, Vector3(0.05, 1.1, 0.05), Basis(Vector3.RIGHT, -0.2))
	leaning.append(PackedVector3Array([(UP * 0.4).lerp(top, 0.5), top]))


## Of tin; it stands where somebody was called away.
func _watering_can(_how: Dictionary) -> void:
	tint(Color(0.42, 0.45, 0.42), func() -> void:
		lathe(SHINY, Vector3.ZERO, [Vector2(0.0, 0.0), Vector2(0.12, 0.0), Vector2(0.115, 0.24), Vector2(0.09, 0.27), Vector2(0.0, 0.27)], 14)
		pole(SHINY, PackedVector3Array([Vector3(0, 0.06, 0.1), Vector3(0, 0.2, 0.27), Vector3(0, 0.31, 0.36)]), [0.026, 0.016], 8)
		pole(SHINY, PackedVector3Array([Vector3(0, 0.3, 0.35), Vector3(0, 0.33, 0.385)]), [0.018, 0.05], 10)
		var path := PackedVector3Array()
		for i in 9:
			path.append(Vector3(0, 0.27 + 0.14 * sin(PI * i / 8.0), 0.08 - 0.2 * i / 8.0))
		pole(SHINY, path, [0.01, 0.01], 5, false))
	solid_round(Vector3.ZERO, 0.26, 0.28)


## Of wood, with one wheel; "holds": "dung", "stones" or "straw".
func _wheelbarrow(how: Dictionary) -> void:
	for x: float in [-1.0, 1.0]:
		beam(Vector3(x * 0.14, 0.24, 0.72), Vector3(x * 0.32, 0.36, -0.85), 0.05, 0.045, UP)
		beam(Vector3(x * 0.27, 0.32, -0.3), Vector3(x * 0.3, -0.02, -0.34), 0.05, 0.045)
		board(BOARDS, Vector3(x * 0.2, 0.42, 0.42), Vector3(x * 0.3, 0.46, -0.38), 0.26, 0.022, Vector3(x * 0.5, 1, 0))
	board(BOARDS, Vector3(-0.22, 0.44, 0.42), Vector3(0.22, 0.44, 0.42), 0.3, 0.022, Vector3(0, 1, 0.4))
	board(BOARDS, Vector3(0, 0.29, 0.42), Vector3(0, 0.34, -0.38), 0.46, 0.022, Vector3.RIGHT)
	_wheel_at(Vector3(0, 0.23, 0.72), 0.23, 0.045, Basis(UP, PI / 2.0), 6)
	match how.get("holds", "nothing"):
		"dung": heap(SOIL, UP * 0.33, [Vector2(0.24, 0.0), Vector2(0.22, 0.14), Vector2(0.1, 0.27), Vector2(0.0, 0.29)] as Array[Vector2], 0.3, 16, Vector3(1.0, 1.0, 1.5), 0.25)
		"straw": heap(STRAW, UP * 0.33, [Vector2(0.26, 0.0), Vector2(0.28, 0.2), Vector2(0.14, 0.4), Vector2(0.0, 0.42)] as Array[Vector2], 0.34, 16, Vector3(1.0, 1.0, 1.4), 0.3)
		"stones":
			for i in 9:
				lump(STONE, Vector3(off(0.13), 0.42 + 0.05 * (i % 3), off(0.26)), Vector3(0.18, 0.13, 0.15), 0.05, 0.02, Basis.from_euler(off3(1.0)))
	solid(Vector3(0, 0.28, 0.0), Vector3(0.62, 0.56, 1.1))


## In a bit of bark, so that it stays dry.
func _adze(_how: Dictionary) -> void:
	_handle(Vector3(-0.3, 0.05, 0), Vector3(1, 0.05, 0.1), 0.62)
	box(IRON, Vector3(-0.32, 0.04, 0.05), Vector3(0.05, 0.02, 0.2), Basis(Vector3.RIGHT, 0.2))
	for i in 5:
		var turn := PI * (i + 0.5) / 5.0
		board(BARK, Vector3(-0.5, 0.14 * sin(turn) + 0.02, 0.17 * cos(turn)), Vector3(0.12, 0.14 * sin(turn) + 0.02, 0.17 * cos(turn)), 0.12, 0.014, Vector3(0, cos(turn), -sin(turn)))


## A board on two ropes, from a pole between forks, or from a bough that the plot has over it.
func _swing(how: Dictionary) -> void:
	var high: float = how.get("high", 2.6)
	if how.get("frame", true):
		for x: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				stick(Vector3(x * 1.05, -0.5, z * 0.75), Vector3(x * 0.92, high + 0.12, -z * 0.06), 0.06, 0.05, BARK, 8)
				solid(Vector3(x * 0.99, high / 2.0, z * 0.36), Vector3(0.13, high, 0.13), Basis(Vector3.RIGHT, -z * atan(0.72 / high)))
		stick(Vector3(-1.2, high, 0), Vector3(1.2, high + 0.03, 0), 0.06, 0.055, BARK, 8)
	for x: float in [-1.0, 1.0]:
		rope(Vector3(x * 0.24, high, 0), Vector3(x * 0.21, 0.52, 0.12), 0.011)
	board(BOARDS, Vector3(-0.27, 0.5, 0.12), Vector3(0.27, 0.52, 0.12), 0.2, 0.03, Vector3.BACK)
	solid(Vector3(0, 0.5, 0.12), Vector3(0.54, 0.05, 0.2))


## A small board on a stake, before what it says something about: "text", by "hand" (HandWords).
func _label(how: Dictionary) -> void:
	beam(UP * -0.25, UP * 0.34, 0.03, 0.02)
	# Sawn for what comes on it.
	var wide := 0.27
	for line: String in (how.get("text", "") as String).split("\n"):
		wide = maxf(wide, HandWords.width_of(line, how.get("hand", "quick"), 0.03) + 0.05)
	tint(Color(0.86, 0.84, 0.76), func() -> void: box(MATTE, Vector3(0, 0.36, 0.02), Vector3(wide, 0.12, 0.014), Basis(Vector3.RIGHT, -0.35)))
	say(how.get("text", ""), Transform3D(Basis(Vector3.RIGHT, -0.35), Vector3(0, 0.363, 0.03)), Vector2(wide, 0.12), 0.03, how.get("hand", "quick"), "paint")


## The hat and the veil of a beekeeper, who isn't one.
func _scarecrow_hat(_how: Dictionary) -> void:
	stick(UP * -0.5, UP * 1.75, 0.035, 0.03)
	stick(Vector3(-0.7, 1.28, 0), Vector3(0.7, 1.36, 0), 0.026, 0.022)
	var coat := Color(0.36, 0.33, 0.27)
	# An old coat, tied round the middle, that has hung in the rain for years.
	var folds := rng.randf() * 9.0
	cloth(func(u: float, v: float) -> Vector4:
		var turn := TAU * u
		var tied := exp(-pow((v - 0.42) / 0.13, 2.0))
		var wide := lerpf(0.21, 0.27, v) * (1.0 - 0.36 * tied) * (1.0 - 0.45 * smoothstep(0.12, 0.0, v))
		wide *= 1.0 + (0.16 * sin(turn * 3.0 + folds) + 0.1 * sin(turn * 7.0 + folds * 2.0)) * (0.35 + v)
		var hem := 0.95 + 0.11 * sin(turn * 2.0 + folds) + 0.05 * sin(turn * 9.0)
		return Vector4(cos(turn) * wide * 1.15 + 0.05 * v, 1.44 - hem * v, sin(turn) * wide * 0.8 + 0.04 * sin(v * 5.0), 0.05 * v * v), 34, 14, coat)
	pole(ROPE, PackedVector3Array([Vector3(-0.2, 1.05, 0.02), Vector3(-0.1, 1.03, 0.15), Vector3(0.08, 1.04, 0.16), Vector3(0.22, 1.06, 0.03), Vector3(0.1, 1.05, -0.13), Vector3(-0.1, 1.04, -0.13), Vector3(-0.2, 1.05, 0.02)]), [0.013, 0.013], 5, false)
	pole(ROPE, PackedVector3Array([Vector3(0.05, 1.04, 0.17), Vector3(0.07, 0.92, 0.2), Vector3(0.05, 0.8, 0.2)]), [0.012, 0.01], 5)
	for x: float in [-1.0, 1.0]:
		cloth(func(u: float, v: float) -> Vector4:
			var turn := TAU * u
			var thick := lerpf(0.11, 0.09, v) * (1.0 + 0.12 * sin(turn * 2.0 + v * 9.0))
			return Vector4(x * lerpf(0.08, 0.66, v), 1.33 + 0.03 * x * v + sin(turn) * thick - 0.05 * v, cos(turn) * thick, 0.02 * v), 9, 5, coat)
		tuft(STRAW, Vector3(x * 0.66, 1.31 + 0.03 * x, 0), Vector3(x, -0.3, 0), 0.22, 14)
	tint(Color(0.68, 0.58, 0.42), func() -> void: lathe(MATTE, UP * 1.43, [Vector2(0.05, 0.0), Vector2(0.11, 0.08), Vector2(0.12, 0.17), Vector2(0.09, 0.27), Vector2(0.0, 0.3)], 12))
	lathe(ROPE, UP * 1.66, [Vector2(0.33, 0.0), Vector2(0.3, 0.025), Vector2(0.14, 0.05), Vector2(0.125, 0.13), Vector2(0.08, 0.18), Vector2(0.0, 0.18)], 18)
	cloth(func(u: float, v: float) -> Vector4:
		var turn := TAU * u
		# It hangs from the brim, lies on the shoulders, and is torn on one side.
		var wide := lerpf(0.29, 0.17, sin(minf(v * 1.25, 1.0) * PI / 2.0)) + 0.13 * smoothstep(0.72, 1.0, v)
		wide *= 1.0 + (0.09 * sin(turn * 5.0 + folds) + 0.06 * sin(turn * 11.0)) * (0.3 + v)
		var down := 0.37 + 0.07 * sin(turn + folds) + 0.035 * sin(turn * 4.0)
		return Vector4(cos(turn) * wide, 1.67 - down * v, sin(turn) * wide * 0.95, 0.04 * v), 40, 9, Color(0.74, 0.73, 0.67))
	solid_round(UP * -0.1, 0.24, 1.9)


# -- On a line, and on a wall -----------------------------------------------------------------

## A line between two posts, "long" metres, with what "hangs" on it: a list of pieces, each one of [constant WASH], or with its size after it, as "shirt:0.6" for that of a child. It is what the people of that house wear and
## sleep in, hung up by whoever did it with the pegs that there were. "high" when one goes under it with a cart. "size": of all of it; that of fairies is 0.3.
func _washing(how: Dictionary) -> void:
	var size: float = how.get("size", 1.0)
	var long: float = how.get("long", 4.2)
	var high: float = how.get("high", 1.95) * size
	for x: float in [-1.0, 1.0]:
		stick(Vector3(x * long / 2.0, -0.45, 0), Vector3(x * (long / 2.0 - rng.randf_range(0.0, 0.16) * size), high + rng.randf_range(0.03, 0.2) * size, off(0.07) * size), maxf(0.045 * size, 0.011), maxf(0.036 * size, 0.009), BARK, 6, 2.2)
		if size > 0.6:
			solid_round(Vector3(x * long / 2.0, 0, 0), 0.1, high)
	# It sags, and a forked stick holds it up, not quite in the middle.
	var held := rng.randf_range(0.34, 0.6)
	var sags := long * rng.randf_range(0.045, 0.065)
	var line := func(x: float) -> float:
		var t := clampf(x / long + 0.5, 0.0, 1.0)
		var low := sags * 0.45 * sin(PI * t)
		var from := 0.0 if t < held else held
		var to := held if t < held else 1.0
		var share := (t - from) / (to - from)
		return high - low - sags * 4.0 * share * (1.0 - share) * (to - from)
	var path := PackedVector3Array()
	for i in 25:
		path.append(Vector3(lerpf(-long / 2.0, long / 2.0, i / 24.0), line.call(lerpf(-long / 2.0, long / 2.0, i / 24.0)), 0))
	pole(ROPE, path, [maxf(0.007 * size, 0.003), maxf(0.007 * size, 0.003)], 4, false)
	var prop := Vector3((held - 0.5) * long, line.call((held - 0.5) * long), 0)
	stick(Vector3(prop.x + 0.12 * size, -0.05, 0.42 * size), prop + UP * 0.05 * size, 0.026 * size, 0.018 * size, BARK, 6, 2.0)
	stick(prop + Vector3(0.0, -0.12, 0.03) * size, prop + Vector3(-0.06, 0.06, -0.03) * size, 0.013 * size, 0.01 * size, BARK, 5)
	var pieces: Array = how.get("hangs", ["shirt", "cloth", "shift", "stocking", "stocking", "sheet"])
	var x := -long / 2.0 + rng.randf_range(0.12, 0.4) * size
	for one: String in pieces:
		var of := one.get_slice(":", 0)
		var large := size * (one.get_slice(":", 1).to_float() if ":" in one else 1.0) * rng.randf_range(0.9, 1.12)
		var what: Dictionary = WASH[of]
		var wide: float = what.wide * large
		if x + wide > long / 2.0 - 0.08 * size:
			break
		_hang(of, x + wide / 2.0, wide, minf(what.down * large * rng.randf_range(0.93, 1.07), line.call(x + wide / 2.0) - 0.2 * size), line, size)
		# Two that were hung together, and then a place that is empty.
		x += wide + size * (rng.randf_range(-0.03, 0.09) if rng.randf() < 0.55 else rng.randf_range(0.14, 0.42))


## One piece of washing, [param x] along the [param line].
func _hang(of: String, x: float, wide: float, down: float, line: Callable, size: float) -> void:
	var colors: Array = WASH[of].colors
	var color := Color(colors[rng.randi() % colors.size()]).darkened(rng.randf() * 0.1)
	var chance := rng.randf() * 9.0
	var askew := off(0.07) * down
	var pegs := [-0.42 + off(0.06), 0.42 + off(0.06)]
	if of in ["sheet", "blanket"] and rng.randf() < 0.6:
		pegs.append(off(0.12))
	if of == "cloth" and rng.randf() < 0.6:
		pegs = [0.0]
	var top := func(u: float) -> float:
		# Between two pegs it hangs lower.
		var near := 1.0
		for peg: float in pegs:
			near = minf(near, absf(u - 0.5 - peg))
		return line.call(x + (u - 0.5) * wide) - near * near * 0.55 * wide
	var out := func(u: float, v: float) -> float: return (0.05 * sin(u * 8.0 + chance) + 0.03 * sin(u * 17.0 + chance * 2.0)) * minf(wide, 0.8) * (0.25 + v)
	# How it goes on to its side, and down, from one place of it to the next: a cloth of [param broad] that begins at a height of it.
	var piece := func(middle: Callable, broad: Callable, from: float, long: float, across: int, falls: float) -> void:
		cloth(func(u: float, v: float) -> Vector4:
			var at_x: float = middle.call(v) + (u - 0.5) * float(broad.call(v))
			var share := clampf((at_x - x) / wide + 0.5, 0.0, 1.0)
			return Vector4(at_x, float(top.call(share)) - from - long * v + askew * (share - 0.5) * v, float(out.call(share, (from + long * v) / down)) + falls * v, (from + long * v) * 0.17 * v), across, 8, color)
	match of:
		"shirt", "shift":
			# By its hem, so that the sleeves hang down.
			var body := down * (0.74 if of == "shirt" else 0.82)
			piece.call(func(_v: float) -> float: return x, func(v: float) -> float: return wide * lerpf(1.0, 0.72, v) * (1.0 - 0.5 * smoothstep(0.9, 1.0, v)), 0.0, body, 8, 0.0)
			for side: float in [-1.0, 1.0]:
				var swings := off(0.09)
				piece.call(func(v: float) -> float: return x + side * wide * lerpf(0.33, 0.43, v) + swings * v * down, func(v: float) -> float: return wide * lerpf(0.26, 0.17, v), body * 0.83, down - body * 0.83, 3, off(0.05))
		"trousers":
			piece.call(func(_v: float) -> float: return x, func(v: float) -> float: return wide * lerpf(1.0, 1.08, v), 0.0, down * 0.34, 6, 0.0)
			for side: float in [-1.0, 1.0]:
				var swings := off(0.05)
				piece.call(func(v: float) -> float: return x + side * wide * 0.27 + swings * v, func(v: float) -> float: return wide * lerpf(0.52, 0.34, v), down * 0.32, down * rng.randf_range(0.63, 0.68), 4, off(0.05))
		"stocking":
			var toe := 1.0 if rng.randf() < 0.5 else -1.0
			piece.call(func(v: float) -> float: return x + toe * wide * 0.55 * smoothstep(0.78, 1.0, v), func(v: float) -> float: return wide * lerpf(1.0, 0.72, smoothstep(0.1, 0.7, v)) * lerpf(1.0, 1.9, smoothstep(0.8, 0.9, v)), 0.0, down, 3, 0.0)
		"apron":
			piece.call(func(_v: float) -> float: return x, func(v: float) -> float: return wide * lerpf(0.8, 1.0, sqrt(v)), 0.0, down, 7, 0.0)
			for side: float in [-1.0, 1.0]:
				var from := Vector3(x + side * wide * 0.4, top.call(0.5 + side * 0.4), 0.01)
				pole(ROPE, PackedVector3Array([from, from + Vector3(side * 0.05, -0.2, 0.02) * size, from + Vector3(side * 0.03, -0.45, 0.03) * size]), [0.006 * size, 0.005 * size], 4, false)
		"coat":
			# By the shoulders, with its sleeves down and a little forward: in the evening it is somebody (#505).
			piece.call(func(_v: float) -> float: return x, func(v: float) -> float: return wide * lerpf(0.62, 1.16, smoothstep(0.0, 0.12, v) * 0.55 + v * 0.45), 0.0, down, 9, 0.0)
			for side: float in [-1.0, 1.0]:
				var swings := off(0.07) + side * 0.05
				piece.call(func(v: float) -> float: return x + side * wide * lerpf(0.43, 0.62, sqrt(v)) + swings * v * down, func(v: float) -> float: return wide * lerpf(0.34, 0.27, v), 0.05, down * 0.56, 4, 0.1 + off(0.05))
		"cloth" when pegs.size() == 1:
			piece.call(func(_v: float) -> float: return x, func(v: float) -> float: return wide * 1.25 * (0.08 + minf(v * 2.0, 2.0 - 1.7 * v)), 0.0, down * 1.25, 6, 0.0)
		_:
			piece.call(func(v: float) -> float: return x + askew * 0.4 * v, func(v: float) -> float: return wide * (1.0 + 0.04 * sin(v * 5.0 + chance)), 0.0, down, 10, 0.02)
			if WASH[of].get("over", false):
				# Thrown over the line, and longer on one side.
				piece.call(func(v: float) -> float: return x - askew * 0.3 * v, func(_v: float) -> float: return wide * 0.97, 0.0, down * rng.randf_range(0.25, 0.8), 10, -0.07)
	for peg: float in pegs:
		var at := x + peg * wide
		box(TIMBER, Vector3(at, float(line.call(at)) - 0.012 * size, 0), Vector3(0.014, 0.075, 0.02) * size, Basis.from_euler(Vector3(0, 0, off(0.3))))


## Pans and spoons on nails: whoever drums behind a swarm may keep it.
func _pan_board(_how: Dictionary) -> void:
	board(BOARDS, Vector3(-0.55, 0, 0.02), Vector3(0.55, 0.02, 0.02), 0.14, 0.03)
	for i in 5:
		var x := -0.42 + 0.21 * i
		pole(IRON, PackedVector3Array([Vector3(x, 0.02, 0.03), Vector3(x, 0.03, 0.08)]), [0.006, 0.006], 5)
		if i % 2 == 0:
			var radius := rng.randf_range(0.1, 0.14)
			tint(COPPER if i == 2 else Color(0.2, 0.2, 0.2), func() -> void: lathe(SHINY, Vector3(x, -0.3 - radius, 0.03), [Vector2(0.0, 0.0), Vector2(radius * 0.9, 0.0), Vector2(radius, 0.05), Vector2(radius * 0.96, 0.05), Vector2(radius * 0.86, 0.01), Vector2(0.0, 0.01)], 16, Vector3.BACK))
			board(IRON, Vector3(x, -0.3, 0.06), Vector3(x, 0.03, 0.06), 0.022, 0.008, Vector3.RIGHT)
		else:
			board(TIMBER, Vector3(x, -0.26, 0.05), Vector3(x + off(0.02), 0.03, 0.05), 0.018, 0.01, Vector3.RIGHT)
			lump(TIMBER, Vector3(x, -0.3, 0.055), Vector3(0.06, 0.09, 0.02), 0.01, 0.002)


## A shelf with pots on it, "high" up.
func _wall_shelf(how: Dictionary) -> void:
	var long: float = how.get("long", 1.2)
	board(BOARDS, Vector3(-long / 2.0, 0, 0.13), Vector3(long / 2.0, 0, 0.13), 0.24, 0.025, Vector3.BACK)
	for x: float in [-1.0, 1.0]:
		beam(Vector3(x * long * 0.38, -0.2, 0.02), Vector3(x * long * 0.38, -0.01, 0.2), 0.03, 0.03, Vector3.RIGHT)
	for i in floori(long / 0.2):
		var radius := rng.randf_range(0.05, 0.08)
		tint(CLAY.lerp(Color(0.72, 0.5, 0.33), rng.randf()), func() -> void: lathe(MATTE, Vector3(-long / 2.0 + 0.12 + 0.2 * i, 0.013, 0.13), [Vector2(radius * 0.65, 0.0), Vector2(radius, radius * 1.6), Vector2(radius * 1.08, radius * 1.7), Vector2(radius * 0.9, radius * 1.7), Vector2(0.0, radius * 1.4)], 11))


## Barrels on their sides on two beams, "count" in a row, with a second row on them when "high" is 2; "years" is the list of what is chalked on them.
func _barrel_rack(how: Dictionary) -> void:
	var count: int = how.get("count", 4)
	var years: Array = how.get("years", [1, 2, 3])
	const HIGH := 0.88
	const WIDE := 0.66
	for z: float in [-0.27, 0.27]:
		beam(Vector3(-count * 0.36, 0.05, z), Vector3(count * 0.36, 0.05, z), 0.14, 0.24, UP)
	for row: int in int(how.get("high", 2)):
		for i in count - row:
			var middle := Vector3((i - (count - row - 1) / 2.0) * 0.7 + off(0.015), 0.17 + WIDE / 2.0 + 0.58 * row, off(0.07))
			_staves(middle - Vector3(0, 0, HIGH / 2.0), HIGH, WIDE * rng.randf_range(0.97, 1.02), Vector3.BACK, 0.13, TIMBER, row == 0 or rng.randf() < 0.5)
			_chalk(middle + Vector3(0, 0.05, HIGH / 2.0 - 0.05), int(years[(i + row) % years.size()]), 0.17)
			pole(TIMBER, PackedVector3Array([middle + Vector3(0, -0.2, HIGH / 2.0 - 0.07), middle + Vector3(0, -0.2, HIGH / 2.0 + 0.04)]), [0.025, 0.02], 7)
	solid(UP * (0.05 + 0.45), Vector3(count * 0.7, 1.0, HIGH))
	if how.get("high", 2) > 1:
		solid(UP * 1.05, Vector3((count - 1) * 0.7, 0.7, HIGH))
