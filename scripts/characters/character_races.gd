class_name CharacterRaces
extends RefCounted
## The races (docs/design/player-character.md), loaded and
## validated from [code]data/characters/races.json[/code].
##
## [codeblock]
## var races := CharacterRaces.get_default()
## var tallest_dwarf: float = races.slider_range("dwarf", "height")[1]
## [/codeblock]
##
## A race is not a model of its own: it is a preset, slider ranges and race
## extras on the one base body, so every race shares one mesh, one rig and
## one set of gear. The file has a list of [code]races[/code], each with:
## - [code]id[/code] and [code]name[/code];
## - [code]preset[/code]: slider id -> value, the race's starting look; a
##   slider left out is at its default (moved into the race's range);
## - [code]ranges[/code]: slider id -> [code][min, max][/code], where the
##   race's range is narrower than the slider's own (sliders.json); every
##   other slider keeps its own range;
## - [code]extras[/code]: the race-only sliders this race has (the elf's
##   ears, the dwarf's build). A slider that is some race's extra is a
##   race-only slider: a race that does not list it cannot move it off its
##   default.
##
## A race may also have (#384):
## - [code]size[/code]: how large its whole body is next to the one that the
##   sliders make, 1 if left out. A gnome is a body of a human's making, made
##   smaller, so its face, its hands and its clothes stay as fine as they are;
## - [code]head[/code]: how much larger its head is than that, before the head size
##   slider, 1 if left out;
## - [code]skins[/code]: skin colours of its own, the first the one it starts with.
##   They are what is offered, beside the free picker;
## - [code]skin_limits[/code]: what the skin can be at all, any colour if left out: the
##   [code][min, max][/code] of its [code]hue[/code] (degrees), [code]saturation[/code] and
##   [code]value[/code] (0 to 1). A goblin is always green;
## - [code]playable[/code]: false for a race that the character creator doesn't offer (#385);
## - [code]grown[/code]: true for one that has a body of vines and leaves instead of skin
##   (DryadBody), and so no hair, skin colour, clothes or gear;
## - [code]sliders[/code]: the shared sliders that it has, all of them if left out.

const DEFAULT_PATH := "res://data/characters/races.json"
const DEFAULT_RACE := "human"
const RACE_FIELDS := ["id", "name", "preset", "ranges", "extras"]
## The fields a race may have beside those, and the smallest and largest value of a number.
const SCALES := ["size", "head"]
const FLAGS := ["playable", "grown"]
const SCALE_RANGE := [0.3, 2.0]
## What [code]skin_limits[/code] limits, and the largest value of each.
const SKIN_LIMITS := {"hue": 360.0, "saturation": 1.0, "value": 1.0}
## How far a channel of a colour may be off for the rounding to 8 bits.
const ROUNDED := 2.5 / 255.0

static var _default: CharacterRaces

## The races, in file order: each {"id", "name", "preset": {slider id:
## value}, "ranges": {slider id: [min, max]}, "extras": [slider id], "size":
## float, "head": float, "skins": ["#rrggbb"], "skin_limits": {"hue": [min, max]...} or {},
## "playable": bool, "grown": bool, "sliders": [slider id], or null for all}.
var races: Array[Dictionary] = []
## Every validation problem, prefixed with the file. Empty when valid.
var errors: PackedStringArray = []
## The slider definitions the races are checked against.
var sliders: CharacterSliders

var _by_id := {}
## Slider id -> true, for every race-only slider.
var _race_only := {}


func _init(slider_definitions: CharacterSliders = null) -> void:
	sliders = slider_definitions if slider_definitions != null else CharacterSliders.get_default()


## The races from [constant DEFAULT_PATH], loaded once.
static func get_default() -> CharacterRaces:
	if _default == null:
		_default = load_file(DEFAULT_PATH)
	return _default


## Loads and validates [param path] against [param slider_definitions] (the
## default sliders if null). Invalid races are left out and reported in
## [member errors].
static func load_file(path: String, slider_definitions: CharacterSliders = null) -> CharacterRaces:
	var result := CharacterRaces.new(slider_definitions)
	var file := path.get_file()
	if not FileAccess.file_exists(path):
		result.errors.append("%s: file not found" % file)
		return result
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		result.errors.append("%s: invalid JSON at line %d: %s" % [file, json.get_error_line(), json.get_error_message()])
		return result
	result.read(json.data, file)
	return result


## Reads and validates [param data] (the parsed file); [param where]
## prefixes the error messages.
func read(data: Variant, where: String) -> void:
	if not data is Dictionary or not data.get("races") is Array:
		errors.append("%s: must be an object with a \"races\" list" % where)
		return
	# The race-only sliders come from every race's extras, so they are
	# gathered before any race's preset and ranges are checked.
	for race: Variant in data.races:
		if race is Dictionary and race.get("extras") is Array:
			for id: Variant in race.extras:
				if id is String and sliders.has_slider(id):
					_race_only[id] = true
	for i in data.races.size():
		var race: Variant = data.races[i]
		var problem := _race_problem(race)
		if problem == "" and _by_id.has(race.id):
			problem = "duplicate id"
		if problem != "":
			var name: String = str(race.get("id", i)) if race is Dictionary else str(i)
			errors.append("%s: race \"%s\": %s" % [where, name, problem])
			continue
		var ranges := {}
		for id: String in race.ranges:
			ranges[id] = PackedFloat64Array([race.ranges[id][0], race.ranges[id][1]])
		var preset := {}
		for id: String in race.preset:
			preset[id] = float(race.preset[id])
		var entry := {"id": race.id, "name": race.name, "preset": preset, "ranges": ranges,
				"extras": Array(race.extras, TYPE_STRING, &"", null),
				"size": float(race.get("size", 1.0)), "head": float(race.get("head", 1.0)),
				"skins": Array(race.get("skins", []), TYPE_STRING, &"", null),
				"skin_limits": race.get("skin_limits", {}),
				"playable": race.get("playable", true), "grown": race.get("grown", false),
				"sliders": race.get("sliders")}
		races.append(entry)
		_by_id[race.id] = entry
	if not _by_id.has(DEFAULT_RACE):
		errors.append("%s: the default race \"%s\" is missing" % [where, DEFAULT_RACE])


## The race with [param id], or {} if there is none.
func get_race(id: String) -> Dictionary:
	return _by_id.get(id, {})


func has_race(id: String) -> bool:
	return _by_id.has(id)


## The race ids, in file order.
func ids() -> PackedStringArray:
	var result := PackedStringArray()
	for race in races:
		result.append(race.id)
	return result


## The ids of the races that a player can choose, in file order.
func playable_ids() -> PackedStringArray:
	var result := PackedStringArray()
	for race in races:
		if race.playable:
			result.append(race.id)
	return result


## Whether race [param race_id] has a body of vines and leaves instead of skin.
func is_grown(race_id: String) -> bool:
	return get_race(race_id).get("grown", false)


## How large the whole body of race [param race_id] is next to the one the sliders make.
func size_of(race_id: String) -> float:
	return get_race(race_id).get("size", 1.0)


## How much larger than that its head is, before the head size slider.
func head_of(race_id: String) -> float:
	return get_race(race_id).get("head", 1.0)


## The skin colours of race [param race_id]'s own, as "#rrggbb"; [] if it has none.
func skins_of(race_id: String) -> Array[String]:
	var skins: Array[String] = []
	skins.assign(get_race(race_id).get("skins", []))
	return skins


## The colour nearest to [param color] that race [param race_id]'s skin can have (its
## [code]skin_limits[/code]): [param color] itself for a race without them.
func skin_within(race_id: String, color: Color) -> Color:
	return _limited(color, get_race(race_id).get("skin_limits", {}))


## Why race [param race_id]'s skin cannot be [param color], or "".
func skin_problem(race_id: String, color: Color) -> String:
	if _same_color(color, skin_within(race_id, color)):
		return ""
	var limits: Dictionary = get_race(race_id).skin_limits
	return "#%s is outside hue %s..%s, saturation %s..%s, value %s..%s for race \"%s\"" % [color.to_html(false),
			_number(limits.hue[0]), _number(limits.hue[1]), _number(limits.saturation[0]), _number(limits.saturation[1]),
			_number(limits.value[0]), _number(limits.value[1]), race_id]


## Whether slider [param slider_id] is some race's extra.
func is_race_only(slider_id: String) -> bool:
	return _race_only.has(slider_id)


## Whether race [param race_id] has slider [param slider_id]: a shared
## slider (one it lists, if it lists them), or one of its own extras.
func applies(race_id: String, slider_id: String) -> bool:
	var race := get_race(race_id)
	if race.is_empty() or not sliders.has_slider(slider_id):
		return false
	if is_race_only(slider_id):
		return slider_id in race.extras
	return race.sliders == null or slider_id in race.sliders


## The range of slider [param slider_id] for race [param race_id], as
## [min, max]: the race's own, else the slider's. A slider the race
## does not have is held at its default.
func slider_range(race_id: String, slider_id: String) -> PackedFloat64Array:
	var slider := sliders.get_slider(slider_id)
	if slider.is_empty():
		return PackedFloat64Array([0.0, 0.0])
	if not applies(race_id, slider_id):
		return PackedFloat64Array([slider.default, slider.default])
	return get_race(race_id).ranges.get(slider_id, PackedFloat64Array([slider.min, slider.max]))


## The value of slider [param slider_id] that race [param race_id] starts
## from when nothing sets it: the slider's default, moved into the race's
## range.
func default_value(race_id: String, slider_id: String) -> float:
	var slider := sliders.get_slider(slider_id)
	if slider.is_empty():
		return 0.0
	var span := slider_range(race_id, slider_id)
	return clampf(slider.default, span[0], span[1])


## The value of slider [param slider_id] in race [param race_id]'s preset,
## or its [method default_value].
func preset_value(race_id: String, slider_id: String) -> float:
	var race := get_race(race_id)
	if race.has("preset") and race.preset.has(slider_id):
		return race.preset[slider_id]
	return default_value(race_id, slider_id)


## Why [param race] is not a valid race, or "". The race-only sliders must
## already be known.
func _race_problem(race: Variant) -> String:
	if not race is Dictionary:
		return "must be an object"
	for field in RACE_FIELDS:
		if not race.has(field):
			return "missing \"%s\"" % field
	for field in ["id", "name"]:
		if not race[field] is String or race[field].strip_edges() == "":
			return "\"%s\" must be a non-empty string" % field
	if not race.extras is Array:
		return "\"extras\" must be a list of slider ids"
	for id: Variant in race.extras:
		if not id is String or not sliders.has_slider(id):
			return "extra %s is not a slider" % JSON.stringify(id)
		if race.extras.count(id) > 1:
			return "extra \"%s\" is listed twice" % id
	if race.has("sliders"):
		if not race.sliders is Array:
			return "\"sliders\" must be a list of slider ids"
		for id: Variant in race.sliders:
			if not id is String or not sliders.has_slider(id) or is_race_only(id):
				return "%s, in \"sliders\", is not a shared slider" % JSON.stringify(id)
	if not race.ranges is Dictionary:
		return "\"ranges\" must be an object"
	for id: String in race.ranges:
		var problem := _slider_problem(race, id)
		if problem != "":
			return "range of %s" % problem
		var span: Variant = race.ranges[id]
		if not span is Array or span.size() != 2 or not _is_number(span[0]) or not _is_number(span[1]):
			return "range of \"%s\" must be [min, max]" % id
		if span[0] >= span[1]:
			return "range of \"%s\": min must be below max" % id
		var slider := sliders.get_slider(id)
		if span[0] < slider.min or span[1] > slider.max:
			return "range of \"%s\" (%s..%s) must lie within the slider's %s..%s" \
					% [id, _number(span[0]), _number(span[1]), _number(slider.min), _number(slider.max)]
	if not race.preset is Dictionary:
		return "\"preset\" must be an object"
	for id: String in race.preset:
		var problem := _slider_problem(race, id)
		if problem != "":
			return "preset of %s" % problem
		var value: Variant = race.preset[id]
		if not _is_number(value):
			return "preset of \"%s\" must be a number" % id
		var slider := sliders.get_slider(id)
		var span: Array = race.ranges.get(id, [slider.min, slider.max])
		if value < span[0] or value > span[1]:
			return "preset of \"%s\" (%s) must lie within the race's range %s..%s" \
					% [id, _number(value), _number(span[0]), _number(span[1])]
	for field: String in SCALES:
		var value: Variant = race.get(field, 1.0)
		if not _is_number(value) or value < SCALE_RANGE[0] or value > SCALE_RANGE[1]:
			return "\"%s\" must be a number from %s to %s" % [field, _number(SCALE_RANGE[0]), _number(SCALE_RANGE[1])]
	for field: String in FLAGS:
		if not race.get(field, false) is bool:
			return "\"%s\" must be true or false" % field
	if not race.get("skins", []) is Array:
		return "\"skins\" must be a list of colours"
	for skin: Variant in race.get("skins", []):
		if not skin is String or not Color.html_is_valid(skin):
			return "skin %s is not a colour such as \"#a8603e\"" % JSON.stringify(skin)
	return _skin_limits_problem(race)


func _skin_limits_problem(race: Dictionary) -> String:
	if not race.has("skin_limits"):
		return ""
	var limits: Variant = race.skin_limits
	if not limits is Dictionary or limits.size() != SKIN_LIMITS.size() or not limits.has_all(SKIN_LIMITS.keys()):
		return "\"skin_limits\" must be an object with %s" % ", ".join(SKIN_LIMITS.keys())
	for part: String in SKIN_LIMITS:
		var span: Variant = limits[part]
		if not span is Array or span.size() != 2 or not _is_number(span[0]) or not _is_number(span[1]) \
				or span[0] < 0.0 or span[0] >= span[1] or span[1] > SKIN_LIMITS[part]:
			return "\"skin_limits.%s\" must be [min, max] within 0..%s" % [part, _number(SKIN_LIMITS[part])]
	if race.get("skins", []).is_empty():
		return "\"skin_limits\" needs \"skins\", the first of which it starts with"
	for skin: String in race.skins:
		if not _same_color(Color.html(skin), _limited(Color.html(skin), limits)):
			return "skin \"%s\" is outside its \"skin_limits\"" % skin
	return ""


## [param color] moved into [param limits] ([code]skin_limits[/code]; {} for none). A hue goes to
## the end that is nearest round the circle.
static func _limited(color: Color, limits: Dictionary) -> Color:
	if limits.is_empty():
		return color
	var hue := color.h * 360.0
	if hue < limits.hue[0] or hue > limits.hue[1]:
		var to_first := absf(angle_difference(deg_to_rad(hue), deg_to_rad(limits.hue[0])))
		var to_last := absf(angle_difference(deg_to_rad(hue), deg_to_rad(limits.hue[1])))
		hue = limits.hue[0] if to_first <= to_last else limits.hue[1]
	return Color.from_hsv(hue / 360.0, clampf(color.s, limits.saturation[0], limits.saturation[1]),
			clampf(color.v, limits.value[0], limits.value[1]), color.a)


static func _same_color(one: Color, other: Color) -> bool:
	return maxf(maxf(absf(one.r - other.r), absf(one.g - other.g)), absf(one.b - other.b)) <= ROUNDED


## Why race [param race] cannot set slider [param id], or "".
func _slider_problem(race: Dictionary, id: String) -> String:
	if not sliders.has_slider(id):
		return "unknown slider \"%s\"" % id
	if is_race_only(id) and not id in race.extras:
		return "\"%s\", which is another race's extra" % id
	if not is_race_only(id) and race.has("sliders") and not id in race.sliders:
		return "\"%s\", which is not in its \"sliders\"" % id
	return ""


static func _is_number(value: Variant) -> bool:
	return value is int or value is float


static func _number(value: float) -> String:
	return str(int(value)) if value == floorf(value) else str(value)
