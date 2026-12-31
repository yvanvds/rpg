extends GutTest
## The museum of beehives (#498; docs/design/plots.md, "The museum"): what is written about its hives is there and stands by the right one, no two are the same, and they don't stand in a row; and what lives and turns in it:
## the bees, the clockwork hive and whatever is in number 14.

const PLOT := "res://data/plots/beehive_museum.json"
const LABEL := "museum_label"
## Things of the museum that are not in its list of hives.
const NO_HIVES: Array[String] = [LABEL, "museum_sign", "museum_opinions", "museum_notice"]


class Clock:
	extends Node
	var hour := 12.0


var _was := 1.0


func before_each() -> void:
	_was = SunCycle.shown_twilight


func after_each() -> void:
	SunCycle.shown_twilight = _was


func _plot() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(PLOT))


func _hives() -> Array:
	return _plot().things.filter(func(thing: Dictionary) -> bool: return thing.thing.begins_with("museum_") and not thing.thing in NO_HIVES and not thing.get("how", {}).has("lies"))


func test_each_hive_has_its_label_and_each_label_its_hive() -> void:
	var written: Array = TownRecords.read("honeywell").big_thing.hives
	var hives := _hives()
	var labels: Array = _plot().things.filter(func(thing: Dictionary) -> bool: return thing.thing == LABEL)
	assert_between(hives.size(), 12, 20)
	assert_eq(written.size(), hives.size())
	assert_eq(labels.size(), hives.size())
	var texts := {}
	for i in hives.size():
		assert_eq(int(written[i].number), i + 1)
		assert_eq(int(labels[i].how.hive), i + 1)
		assert_false(written[i].label.is_empty())
		texts[written[i].label] = true
		var own := _at(labels[i]).distance_to(_at(hives[i]))
		assert_lt(own, 5.0, written[i].name)
		assert_eq(hives.map(func(hive: Dictionary) -> float: return _at(labels[i]).distance_to(_at(hive))).min(), own, "%s is nearest to its own label" % written[i].name)
		# One reads it from the path: it looks at where one stands, from no farther than a few steps.
		var stand := _plot().stands[str(i + 1)] as Array
		var to := Vector2(stand[0], stand[1]) - _at(labels[i])
		assert_lt(to.length(), 3.0, written[i].name)
		assert_gt(to.normalized().dot(Vector2.from_angle(PI / 2.0 - deg_to_rad(labels[i].faces))), 0.45, "%s faces who reads it" % written[i].name)
		# And it is not in the way.
		var path: Array = _plot().paths[0].line
		for k in range(1, path.size()):
			var on := Geometry2D.get_closest_point_to_segment(_at(labels[i]), Vector2(path[k - 1][0], path[k - 1][1]), Vector2(path[k][0], path[k][1]))
			assert_gt(on.distance_to(_at(labels[i])), 0.9, "%s stands beside the path" % written[i].name)
	assert_eq(texts.size(), hives.size())


func _at(thing: Dictionary) -> Vector2:
	return Vector2(thing.at[0], thing.at[1])


func test_no_two_hives_are_alike_and_they_dont_stand_in_a_row_or_a_ring() -> void:
	var hives := _hives()
	var kinds := {}
	var gaps := []
	var middle: Vector2 = hives.reduce(func(sum: Vector2, hive: Dictionary) -> Vector2: return sum + _at(hive), Vector2.ZERO) / hives.size()
	var out := []
	for i in hives.size():
		kinds[hives[i].thing] = true
		out.append(_at(hives[i]).distance_to(middle))
		if i == 0:
			continue
		gaps.append(_at(hives[i]).distance_to(_at(hives[i - 1])))
		if i > 1:
			var a := _at(hives[i - 1]) - _at(hives[i - 2])
			var b := _at(hives[i]) - _at(hives[i - 1])
			assert_gt(absf(a.angle_to(b)), deg_to_rad(8.0), "%s, %s and %s are in a line" % [hives[i - 2].thing, hives[i - 1].thing, hives[i].thing])
	assert_eq(kinds.size(), hives.size())
	assert_gt(gaps.max(), 1.5 * gaps.min(), "the gaps differ")
	assert_gt(out.max(), 1.8 * out.min(), "it is no ring")


func test_the_bees_fly_by_day_and_stay_in_at_night_and_in_the_rain() -> void:
	var bees := Bees.new()
	SunCycle.shown_twilight = 1.0
	add_child_autofree(bees)
	Bees.go_round(bees.position, 0.1)
	assert_eq(bees.out, 1.0)
	assert_true(bees.get_node(^"All").visible)
	assert_true(bees.get_node(^"Hum").playing, "one hears them")
	# At dusk they go home one after the other.
	SunCycle.shown_twilight = 0.0
	Bees.go_round(bees.position, 1.0)
	assert_between(bees.out, 0.5, 0.95)
	Bees.go_round(bees.position, Bees.TURNS)
	assert_eq(bees.out, 0.0)
	assert_false(bees.get_node(^"All").visible)
	assert_false(bees.get_node(^"Hum").playing)
	SunCycle.shown_twilight = 1.0
	assert_eq(bees.wish(), 1.0)
	var weather: Weather = autofree(Weather.new())
	weather.set_process(false)
	# Not that of the game that happens to be there, in which it can snow (#536).
	weather.fixed = "clear"
	add_child(weather)
	weather.now.rain = 0.5
	assert_eq(bees.wish(), 0.0)
	weather.now.rain = 0.0
	assert_eq(bees.wish(), 1.0)


func test_the_hum_goes_on_without_a_seam() -> void:
	var sound := Bees.sound()
	assert_eq(sound.loop_mode, AudioStreamWAV.LOOP_FORWARD)
	var steps := []
	for i in range(0, sound.data.size() - 2, 2):
		steps.append(absi(sound.data.decode_s16(i + 2) - sound.data.decode_s16(i)))
	assert_lte(absi(sound.data.decode_s16(0) - sound.data.decode_s16(sound.data.size() - 2)), steps.max())


func test_the_clockwork_hive_turns_after_the_sun() -> void:
	var clock: Clock = autofree(Clock.new())
	var hive := SunHive.new()
	hive.clock = clock
	var body := Node3D.new()
	body.name = "Body"
	hive.add_child(body)
	for id in SunHive.WHEELS:
		var wheel := Node3D.new()
		wheel.name = id
		body.add_child(wheel)
	# However it was put down.
	hive.rotation.y = 1.0
	clock.hour = 8.0
	add_child_autofree(hive)
	for hour: float in [8.0, 13.0, 18.0]:
		clock.hour = hour
		for i in 120:
			hive._process(SunHive.TICKS)
		var gone := (hour - SunHive.DAY.x) / (SunHive.DAY.y - SunHive.DAY.x)
		var sun := Vector3(cos(PI * gone), 0, sin(PI * gone))
		assert_gt(body.global_basis.z.normalized().dot(sun), 0.99, "at %s" % hour)
	var before := body.rotation.y
	clock.hour = 18.5
	hive._process(SunHive.TICKS)
	hive._process(SunHive.TAKES)
	assert_lt(absf(angle_difference(before, body.rotation.y)), SunHive.MOST * 1.3, "a little at each tick")


func test_what_is_in_number_14_goes_in_when_one_comes_near() -> void:
	var guest := HiveGuest.new()
	for i in 2:
		var feeler := Node3D.new()
		feeler.name = "Feeler%d" % i
		guest.add_child(feeler)
	var who: Node3D = autofree(Node3D.new())
	add_child(who)
	guest.walker = who
	SunCycle.shown_twilight = 1.0
	add_child_autofree(guest)
	who.global_position = Vector3(0, 0, 20)
	for i in 60:
		guest._process(0.1)
	assert_eq(guest.out, 1.0, "nobody is near")
	who.global_position = Vector3(0, 0, 5)
	for i in 5:
		guest._process(0.1)
	assert_eq(guest.out, 0.0)
	assert_false(guest.get_node(^"Feeler0").visible)
	who.global_position = Vector3(0, 0, 20)
	guest._process(0.1)
	assert_eq(guest.out, 0.0, "it waits a while")
	SunCycle.shown_twilight = 0.0
	for i in 60:
		guest._process(0.1)
	assert_eq(guest.out, 0.0)
	assert_eq(guest.looks, 1.0, "at night something looks out")
