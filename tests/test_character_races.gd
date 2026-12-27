extends GutTest
## The races (data/characters/races.json, CharacterRaces;
## docs/design/player-character.md): human, elf, dwarf, gnome and goblin are a preset, slider
## ranges and race extras on the one base body. (test_dryads.gd tests what a dryad has instead of its skin.) Every preset lies within its
## race's ranges and every range within the slider's own; an appearance is
## checked against its race's ranges, and changing race moves the sliders into
## the new race's ranges and resets the extras it does not have. The dwarf
## preset stands 1.30-1.45 m tall, the elf preset taller than the human's.
## The dwarf's arms reach as far down its legs as the human's (#49). The gnome stands
## about 0.9 m and the goblin 1.2 m, and no gnome is too tall for a gnome's door (#384).

const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
const ELF_EARS: Array[String] = ["elf_ear_length", "elf_ear_point", "elf_ear_angle"]

var _races: CharacterRaces
var _sliders: CharacterSliders


func before_each() -> void:
	_sliders = CharacterSliders.get_default()
	_races = CharacterRaces.load_file(CharacterRaces.DEFAULT_PATH)


func test_the_races_file_is_valid() -> void:
	assert_eq(_races.errors, PackedStringArray(), "no validation errors")
	assert_eq(_races.ids(), PackedStringArray(["human", "elf", "dwarf", "gnome", "goblin", "dryad"]))
	assert_eq(_races.playable_ids(), PackedStringArray(["human", "elf", "dwarf", "gnome", "goblin"]), "a dryad is an NPC only (#385)")
	assert_eq(_races.get_race("human").preset, {}, "the human is the base body as it is")
	assert_eq(_races.get_race("human").ranges, {}, "with the full default ranges")
	assert_eq(_races.get_race("elf").extras, ELF_EARS)
	assert_eq(_races.get_race("dwarf").extras, ["dwarf_build", "dwarf_brow"])


func test_every_preset_lies_within_its_ranges_and_every_range_within_the_sliders() -> void:
	for race_id in _races.ids():
		for slider in _sliders.sliders:
			var span := _races.slider_range(race_id, slider.id)
			var where := "%s %s" % [race_id, slider.id]
			assert_true(span[0] >= slider.min and span[1] <= slider.max,
					"%s: range %s within %s..%s" % [where, span, slider.min, slider.max])
			var value := _races.preset_value(race_id, slider.id)
			assert_true(value >= span[0] and value <= span[1], "%s: preset %s within %s" % [where, value, span])
			var default := _races.default_value(race_id, slider.id)
			assert_true(default >= span[0] and default <= span[1], "%s: default %s within %s" % [where, default, span])
		var race := _races.get_race(race_id)
		for id: String in race.preset:
			assert_eq(CharacterAppearance.value_problem(_sliders, id, race.preset[id], _races, race_id), "",
					"%s preset %s is a valid value" % [race_id, id])


func test_race_extras_are_one_shape_sliders_only_their_race_has() -> void:
	for slider in _sliders.sliders:
		var one_shape: bool = slider.get("shapes", []).size() == 1 or slider.has("growth")
		assert_eq(_races.is_race_only(slider.id), one_shape, "%s is race-only iff it has one shape or grows" % slider.id)
	for id in ELF_EARS:
		assert_true(_races.applies("elf", id))
		assert_false(_races.applies("human", id))
		assert_false(_races.applies("dwarf", id))
	assert_true(_races.applies("dwarf", "dwarf_build"))
	assert_false(_races.applies("elf", "dwarf_build"))
	assert_true(_races.applies("dwarf", "height"), "every race has the shared sliders")


func test_bad_races_are_rejected_with_a_reason() -> void:
	var cases := {
		"range of \"height\" (-2..0) must lie within the slider's -1..1": _with_race({"ranges": {"height": [-2, 0]}}),
		"preset of \"height\" (0.5) must lie within the race's range -1..0": _with_race({"ranges": {"height": [-1, 0]}, "preset": {"height": 0.5}}),
		"range of \"height\": min must be below max": _with_race({"ranges": {"height": [0.5, 0.5]}}),
		"preset of unknown slider \"tail\"": _with_race({"preset": {"tail": 1}}),
		"preset of \"elf_ear_point\", which is another race's extra": _with_race({"preset": {"elf_ear_point": 1}}),
		"extra \"wings\" is not a slider": _with_race({"extras": ["wings"]}),
		"missing \"ranges\"": {"races": [_human(), {"id": "orc", "name": "Orc", "preset": {}, "extras": []}]},
		"duplicate id": {"races": [_human(), _human()]},
		"\"size\" must be a number from 0.3 to 2": _with_race({"size": 0}),
		"\"head\" must be a number from 0.3 to 2": _with_race({"head": "large"}),
		"\"skins\" must be a list of colours": _with_race({"skins": "green"}),
		"skin \"greenish\" is not a colour": _with_race({"skins": ["#93b06a", "greenish"]}),
		"\"skin_limits\" must be an object with hue, saturation, value": _with_race({"skins": ["#93b06a"], "skin_limits": {"hue": [85, 165]}}),
		"\"skin_limits.hue\" must be [min, max] within 0..360": _with_race({"skins": ["#93b06a"], "skin_limits": {"hue": [165, 85], "saturation": [0, 1], "value": [0, 1]}}),
		"\"skin_limits\" needs \"skins\"": _with_race({"skin_limits": {"hue": [80, 165], "saturation": [0, 1], "value": [0, 1]}}),
		"skin \"#a8603e\" is outside its \"skin_limits\"": _with_race({"skins": ["#93b06a", "#a8603e"], "skin_limits": {"hue": [80, 165], "saturation": [0, 1], "value": [0, 1]}}),
		"the default race \"human\" is missing": {"races": []},
	}
	for reason: String in cases:
		var races := CharacterRaces.new()
		races.read(cases[reason], "races.json")
		assert_eq(races.errors.size(), 1, reason)
		if races.errors.size() > 0:
			assert_string_contains(races.errors[0], reason)
	var good := CharacterRaces.new()
	good.read(_with_race({"ranges": {"height": [-1, 0]}, "preset": {"height": -0.5}}), "races.json")
	assert_eq(good.errors, PackedStringArray())


func test_an_appearance_is_checked_against_its_races_ranges() -> void:
	var dwarf := CharacterAppearance.preset("dwarf")
	var tallest := _races.slider_range("dwarf", "height")[1]
	assert_lt(tallest, 0.0)
	assert_eq(dwarf.set_value("height", tallest), "", "the top of the dwarf's range")
	assert_string_contains(dwarf.set_value("height", 0.0), "outside -1..-0.5 for race \"dwarf\"")
	assert_eq(dwarf.get_value("height"), tallest, "a dwarf can't be set taller than its range")
	assert_string_contains(dwarf.set_value("elf_ear_length", 0.5), "is not one of race \"dwarf\"'s sliders")
	assert_string_contains(CharacterAppearance.new().set_value("dwarf_build", 1.0), "is not one of race \"human\"'s sliders")
	var saved := {"race": "dwarf", "sliders": {"height": 0.3}, "skin_color": "#ffffff", "eye_color": "#6b4a2b"}
	assert_string_contains(CharacterAppearance.dict_problem(saved), "outside -1..-0.5 for race \"dwarf\"")
	saved.sliders = {"height": -0.7, "dwarf_build": 0.8}
	assert_eq(CharacterAppearance.dict_problem(saved), "")
	saved.race = "human"
	assert_string_contains(CharacterAppearance.dict_problem(saved), "\"dwarf_build\" is not one of race \"human\"'s sliders")
	saved.race = "troll"
	assert_string_contains(CharacterAppearance.dict_problem(saved), "unknown race \"troll\" (expected one of human, elf, dwarf, gnome, goblin, dryad)")


func test_a_missing_slider_starts_at_its_default_moved_into_the_race() -> void:
	var dwarf := CharacterAppearance.new()
	assert_eq(dwarf.set_race("dwarf"), "")
	assert_eq(dwarf.get_value("height"), -0.5, "the default height, moved into the dwarf's range")
	assert_eq(dwarf.get_value("dwarf_build"), 0.3)
	assert_eq(dwarf.get_value("nose_width"), 0.0)


func test_changing_race_moves_the_sliders_into_range_and_resets_the_extras() -> void:
	var looks := CharacterAppearance.preset("elf")
	for id in ELF_EARS:
		assert_gt(looks.get_value(id), 0.0, "the elf preset has elf ears: %s" % id)
	assert_eq(looks.set_value("jaw_width", -0.9), "")

	assert_eq(looks.set_race("human"), "")
	for id in ELF_EARS:
		assert_eq(looks.get_value(id), 0.0, "the elf-only %s is reset" % id)
		assert_false(looks.to_dict().sliders.has(id))
	assert_eq(looks.get_value("jaw_width"), -0.9, "an in-range slider keeps its value")
	assert_eq(looks.set_value("height", 0.8), "")
	assert_eq(looks.set_value("leg_length", 0.6), "")
	assert_eq(looks.set_value("head_size", 0.9), "")

	assert_eq(looks.set_race("dwarf"), "")
	assert_eq(looks.race, "dwarf")
	assert_eq(looks.get_value("height"), -0.5, "too tall for a dwarf: moved to the top of the range")
	assert_eq(looks.get_value("leg_length"), 0.0)
	assert_eq(looks.get_value("head_size"), 0.95)
	assert_eq(looks.get_value("jaw_width"), -0.9)
	assert_eq(looks.get_value("dwarf_build"), 0.3, "the dwarf's extra starts at its range's bottom")
	for id in ELF_EARS:
		assert_eq(looks.get_value(id), 0.0)
	assert_eq(CharacterAppearance.dict_problem(looks.to_dict()), "", "the result is a valid dwarf")

	assert_string_contains(looks.set_race("troll"), "unknown race \"troll\"")
	assert_eq(looks.race, "dwarf", "a refused race changes nothing")


func test_random_stays_within_the_races_ranges() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 37
	for race_id in _races.ids():
		for i in 5:
			var looks := CharacterAppearance.random(rng, race_id)
			assert_eq(looks.race, race_id)
			assert_eq(CharacterAppearance.dict_problem(looks.to_dict()), "", "a random %s is valid" % race_id)
			for slider in _sliders.sliders:
				if not _races.applies(race_id, slider.id):
					assert_false(looks.sliders.has(slider.id), "a %s has no %s" % [race_id, slider.id])


func test_the_dwarf_is_short_and_the_elf_tall() -> void:
	var human := _standing_height(CharacterAppearance.preset("human"))
	var elf := _standing_height(CharacterAppearance.preset("elf"))
	var dwarf := _standing_height(CharacterAppearance.preset("dwarf"))
	assert_between(dwarf, 1.30, 1.45, "the dwarf preset stands %.2f m tall" % dwarf)
	assert_gt(elf, human, "the elf preset (%.2f m) is taller than the human (%.2f m)" % [elf, human])
	var tall_dwarf := CharacterAppearance.preset("dwarf")
	for id in ["height", "leg_length", "torso_length", "neck_length", "head_size"]:
		tall_dwarf.set_value(id, _races.slider_range("dwarf", id)[1])
	var tallest := _standing_height(tall_dwarf)
	assert_lt(tallest, 1.6, "the tallest dwarf (%.2f m) is still short" % tallest)


## #384: a gnome's door is 1.25 m high.
func test_the_gnome_is_smallest_and_the_goblin_a_little_more() -> void:
	assert_almost_eq(_standing_height(CharacterAppearance.preset("gnome")), 0.9, 0.03)
	assert_almost_eq(_standing_height(CharacterAppearance.preset("goblin")), 1.2, 0.03)
	var sizes := {}
	for id in ["height", "leg_length", "torso_length", "neck_length", "head_size", "masculinity", "gnome_build", "weight", "muscle"]:
		var looks := CharacterAppearance.preset("gnome")
		var span := _races.slider_range("gnome", id)
		var heights: Array[float] = []
		for end: float in span:
			looks.set_value(id, end)
			heights.append(_standing_height(looks))
		sizes[id] = span[heights.find(heights.max())]
	var tallest := CharacterAppearance.preset("gnome")
	for id: String in sizes:
		tallest.set_value(id, sizes[id])
	var height := _standing_height(tallest)
	assert_lt(height, 1.15, "the tallest gnome the sliders allow, %s" % sizes)


## The owner's (#384): whoever isn't green doesn't look like a goblin.
func test_every_skin_of_a_goblin_is_a_green() -> void:
	var skins := _races.skins_of("goblin")
	assert_gt(skins.size(), 5, "and no two need be the same")
	for hex in skins:
		assert_between(Color.html(hex).h * 360.0, 85.0, 165.0, hex)
		assert_gt(Color.html(hex).s, 0.2, hex)
	var rng := RandomNumberGenerator.new()
	rng.seed = 384
	for i in 20:
		var skin := CharacterAppearance.random(rng, "goblin").skin_color
		assert_between(skin.h * 360.0, 82.0, 168.0, "a random goblin")


## And that goes for every way to a colour, not only for what is offered.
func test_a_goblin_is_green_whatever_is_picked_and_the_others_are_any_colour() -> void:
	for hex: String in ["#a8603e", "#ffffff", "#000000", "#808080", "#ff0000", "#0000ff", "#b8a878", "#ff00ff", "#00ff00"]:
		var picked := Color.html(hex)
		var goblin := CharacterAppearance.preset("goblin")
		goblin.set_color("skin", picked)
		_assert_green(goblin.skin_color, "%s picked" % hex)
		assert_eq(_races.skin_problem("goblin", goblin.skin_color), "", "what comes of it is a goblin's")
		assert_ne(_races.skin_problem("goblin", picked), "", hex)
		var saved := goblin.to_dict()
		assert_eq(CharacterAppearance.from_dict(saved).skin_color, goblin.skin_color, "a save gives the same one back")
		saved.skin_color = hex
		_assert_green(CharacterAppearance.from_dict(saved).skin_color, "%s saved" % hex)
		for race: String in ["human", "elf", "dwarf", "gnome"]:
			var other := CharacterAppearance.preset(race)
			other.set_color("skin", picked)
			assert_eq(other.skin_color, picked, "%s: any colour" % race)
			assert_eq(other.set_race("goblin"), "")
			_assert_green(other.skin_color, "a %s of %s that becomes a goblin" % [race, hex])
	var own := CharacterAppearance.preset("goblin")
	own.set_color("skin", Color.html("#5f9040"))
	assert_eq(own.skin_color, Color.html("#5f9040"), "a green that isn't offered is kept as picked")


func _assert_green(color: Color, what: String) -> void:
	assert_true(color.g > color.r and color.g > color.b, "%s: %s is green" % [what, color.to_html(false)])
	assert_gt(color.s, 0.18, "%s: %s is no grey" % [what, color.to_html(false)])
	assert_gt(color.v, 0.23, "%s: %s is no black" % [what, color.to_html(false)])


## A race's size makes the whole body smaller, with its skeleton in true metres, and its head is as large as "head" says.
func test_a_races_size_scales_the_body_and_its_joints() -> void:
	var small := CharacterRaces.new()
	small.read(_with_race({"size": 0.5, "head": 1.5}), "races.json")
	assert_eq([small.errors, small.size_of("test"), small.head_of("test")], [PackedStringArray(), 0.5, 1.5])
	assert_eq([small.size_of("human"), small.head_of("human"), small.skins_of("human")], [1.0, 1.0, [] as Array[String]])
	var looks := CharacterAppearance.new()
	looks.races = small
	var full := _standing_height(looks)
	looks.race = "test"
	var model: Node3D = BASE_BODY.instantiate()
	add_child_autofree(model)
	assert_true(looks.bake(model))
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var plain: Skeleton3D = autofree(BASE_BODY.instantiate()).find_children("*", "Skeleton3D", true, false)[0]
	for bone in skeleton.get_bone_count():
		var at := skeleton.get_bone_global_rest(bone)
		assert_almost_eq(at.origin, plain.get_bone_global_rest(bone).origin * 0.5, Vector3.ONE * 0.0005, skeleton.get_bone_name(bone))
		assert_almost_eq(at.basis.get_scale(), Vector3.ONE, Vector3.ONE * 0.001, "no bone is scaled at rest")
	assert_eq([CharacterAppearance.size_of(model), CharacterAppearance.head_size_of(model)], [0.5, 0.75])
	var crown := CharacterAppearance.crown_of(model)
	assert_almost_eq(crown, _standing_height(looks), 0.01, "but for the soles")
	assert_between(crown, full * 0.5 + 0.02, full * 0.5 + 0.09, "half as tall, but for its head")


## #49: the dwarf's arms are as long for its legs as the human's: in the
## idle pose, its hand hangs over the thigh, the knuckles at the same share
## of its hip height as the human's. That holds for the shortest and the
## tallest dwarf the ranges allow, so arm length follows height. Measured at
## the knuckles (#109): the idle's hands hang open, and the dwarf's bigger
## hands carry its fingertips a larger share of its shorter legs further
## down; the first idle's fists kept the fingertips by the knuckles. Within
## 0.07: since the retarget left the pelvis as modelled (#155), every torso
## stands about 0.9 cm shorter over the hips in the idle, a larger share of
## the shortest dwarf's hip height (43 cm) than of the human's, so its
## knuckles hang at 0.81 of it against the human's 0.87 (0.83 against 0.88
## before).
func test_the_dwarfs_arms_reach_as_far_down_its_legs_as_the_humans() -> void:
	var human := _reach(CharacterAppearance.preset("human"))
	var dwarves := {"preset": CharacterAppearance.preset("dwarf")}
	for end in [0, 1]:
		var dwarf := CharacterAppearance.preset("dwarf")
		for id in ["height", "leg_length"]:
			assert_eq(dwarf.set_value(id, _races.slider_range("dwarf", id)[end]), "")
		dwarves["shortest" if end == 0 else "tallest"] = dwarf
	for name: String in dwarves:
		var dwarf := _reach(dwarves[name])
		assert_between(dwarf.knuckles, dwarf.knee, dwarf.hip,
				"the %s dwarf's knuckles (%.2f m) hang over the thigh (knee %.2f m, hip %.2f m)"
				% [name, dwarf.knuckles, dwarf.knee, dwarf.hip])
		assert_almost_eq(dwarf.knuckles / dwarf.hip, human.knuckles / human.hip, 0.07,
				"the %s dwarf's knuckles hang at %.2f of its hip height, the human's at %.2f"
				% [name, dwarf.knuckles / dwarf.hip, human.knuckles / human.hip])


func test_the_race_extras_reshape_the_model() -> void:
	var model: Node3D = BASE_BODY.instantiate()
	add_child_autofree(model)
	var body: MeshInstance3D = model.find_child("Body", true, false)
	var elf := CharacterAppearance.preset("elf")
	elf.apply(model)
	for id in ELF_EARS:
		assert_almost_eq(body.get_blend_shape_value(body.find_blend_shape_by_name(id)), elf.get_value(id), 0.0001)
	var dwarf := CharacterAppearance.preset("dwarf")
	dwarf.apply(model)
	assert_almost_eq(body.get_blend_shape_value(body.find_blend_shape_by_name("dwarf_build")), 1.0, 0.0001)
	for id in ELF_EARS:
		assert_eq(body.get_blend_shape_value(body.find_blend_shape_by_name(id)), 0.0, "no elf ears on a dwarf")


## How tall [param looks] stands: the baked, skinned base body's top minus
## its bottom, at rest.
func _standing_height(looks: CharacterAppearance) -> float:
	var model: Node3D = BASE_BODY.instantiate()
	add_child_autofree(model)
	looks.bake(model)
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var top := -INF
	var bottom := INF
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var binds: Array[Transform3D] = []
		for bind in mesh.skin.get_bind_count():
			var bone := mesh.skin.get_bind_bone(bind)
			if bone < 0:
				bone = skeleton.find_bone(mesh.skin.get_bind_name(bind))
			binds.append(skeleton.get_bone_global_pose(bone) * mesh.skin.get_bind_pose(bind))
		var arrays := mesh.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var per_vertex := bones.size() / vertices.size()
		for i in vertices.size():
			var point := Vector3.ZERO
			for k in per_vertex:
				var weight := weights[i * per_vertex + k]
				if weight > 0.0:
					point += binds[bones[i * per_vertex + k]] * vertices[i] * weight
			top = maxf(top, point.y)
			bottom = minf(bottom, point.y)
	return top - bottom


## The heights (m) of the left hip, knee and knuckles (the middle finger's
## first joint) of [param looks] at the start of the idle clip.
func _reach(looks: CharacterAppearance) -> Dictionary:
	var model: Node3D = BASE_BODY.instantiate()
	add_child_autofree(model)
	assert_true(looks.apply(model))
	var player := CharacterAnimations.find_player(model)
	assert_true(CharacterAnimations.play(player, &"idle"))
	player.seek(0.0, true)
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var height := func(bone: String) -> float:
		return (skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin).y
	return {"hip": height.call("LeftUpperLeg"), "knee": height.call("LeftLowerLeg"),
			"knuckles": height.call("LeftMiddleProximal")}


func _human() -> Dictionary:
	return {"id": "human", "name": "Human", "preset": {}, "ranges": {}, "extras": []}


## A file with the human, an elf (whose extra makes the elf ears race-only)
## and a test race with [param fields] over an empty one.
func _with_race(fields: Dictionary) -> Dictionary:
	var race := {"id": "test", "name": "Test", "preset": {}, "ranges": {}, "extras": []}
	race.merge(fields, true)
	var elf := {"id": "elf", "name": "Elf", "preset": {}, "ranges": {}, "extras": ["elf_ear_point"]}
	return {"races": [_human(), elf, race]}
