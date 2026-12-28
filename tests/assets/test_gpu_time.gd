extends GutTest
## Tests for tools/gpu_time.gd (#421), with which the tools measure what something costs: which settings a text names,
## and when a time can't be compared with others.

const GpuTime := preload("res://tools/gpu_time.gd")


func test_a_text_names_a_preset_and_other_settings_after_it() -> void:
	assert_eq(GpuTime.settings_in("low"), SettingsCatalog.PRESETS.low)
	var found := GpuTime.settings_in("medium,msaa=2x,render_scale=0.75,glints=false")
	assert_eq(found, SettingsCatalog.PRESETS.medium.merged({"msaa": "2x", "render_scale": 0.75, "glints": false}, true))
	for id: String in found:
		assert_eq(SettingsCatalog.clean(id, found[id]), found[id], "the game takes %s" % id)
	assert_eq(SettingsCatalog.PRESETS.medium.render_scale, 1.0, "the preset itself stays")


func test_owner_is_what_differs_from_medium() -> void:
	assert_eq(GpuTime.settings_in("owner"), GpuTime.OWNER)
	assert_eq(GpuTime.settings_in("owner,gi=off").gi, "off")


func test_a_text_that_names_no_settings_gives_none() -> void:
	for text: String in ["", "lowest", "low,sparkle=high", "low,msaa=3x", "low,msaa", "low,render_scale=much", "low,glints=perhaps"]:
		assert_eq(GpuTime.settings_in(text), {}, "\"%s\"" % text)


func test_a_time_of_a_gpu_that_rested_is_in_doubt() -> void:
	# As the forest was measured before: a frame of 5 ms in every 50 ms.
	assert_string_contains(GpuTime.doubt({"gpu": 5.0, "cpu": 1.0, "whole": 50.0}), "10 %")
	assert_eq(GpuTime.doubt({"gpu": 8.3, "cpu": 0.7, "whole": 8.35}), "")


func test_of_some_turns_it_tells_the_middle_one_and_the_range() -> void:
	# As measured while something else drew during one turn.
	assert_eq(GpuTime.told([44.17, 24.56, 24.59]), "24.59 ms (24.56 to 44.17)")


func test_without_a_gpu_the_time_is_in_doubt() -> void:
	if DisplayServer.get_name() != "headless":
		pass_test("there may be a GPU")
		return
	var spent := GpuTime.of(get_viewport().get_viewport_rid(), 2, 1)
	assert_eq(spent.gpu, 0.0)
	assert_ne(GpuTime.doubt(spent), "")
