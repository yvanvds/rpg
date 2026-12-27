class_name CharacterSliders
extends RefCounted
## The body and face sliders of the character creator
## (docs/design/player-character.md), loaded and validated from
## [code]data/characters/sliders.json[/code].
##
## [codeblock]
## var sliders := CharacterSliders.get_default()
## var height: Dictionary = sliders.get_slider("height")
## [/codeblock]
##
## The file has a list of [code]groups[/code] (id and label: "body", or a
## sub-group of the face or the skin such as "face/eyes") and a list of [code]sliders[/code],
## each with:
## - [code]id[/code], [code]group[/code] (one of the groups), [code]label[/code];
## - one of [code]shapes[/code], the blend shapes it drives,
##   [code]bone[/code], a skeleton bone whose scale it sets (the head size:
##   helmets follow one number), [code]skin[/code], true for what shows on
##   the skin (CharacterSkin knows it by its id), or [code]growth[/code], true for how a
##   dryad has grown (DryadBody knows it by its id);
## - [code]min[/code], [code]max[/code] and [code]default[/code];
## - perhaps [code]odds[/code], how often Random gives a character any of it,
##   0 to 1, and then more often a little than much. Without it Random picks
##   evenly from the whole range.
##
## A slider with two shapes is two-sided: its negative values drive the
## first shape (weight -value), its positive values the second (weight
## value). The two ends are separate shapes because MakeHuman's "decr" and
## "incr" targets are not mirror images. A slider with one shape drives it
## with its value and cannot go below 0. A bone slider's value is the bone's
## scale.
##
## Whether the shapes and bones exist on the base body is checked by the
## tests (test_character_sliders.gd), against the model and the build
## script's manifest.

const DEFAULT_PATH := "res://data/characters/sliders.json"
const SLIDER_FIELDS := ["id", "group", "label", "min", "max", "default"]

static var _default: CharacterSliders

## The groups, in file order: each {"id", "label"}.
var groups: Array[Dictionary] = []
## The sliders, in file order.
var sliders: Array[Dictionary] = []
## Every validation problem, prefixed with the file. Empty when valid.
var errors: PackedStringArray = []

var _by_id := {}


## The sliders from [constant DEFAULT_PATH], loaded once.
static func get_default() -> CharacterSliders:
	if _default == null:
		_default = load_file(DEFAULT_PATH)
	return _default


## Loads and validates [param path]. Invalid sliders are left out and
## reported in [member errors].
static func load_file(path: String) -> CharacterSliders:
	var result := CharacterSliders.new()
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
	if not data is Dictionary or not data.get("groups") is Array or not data.get("sliders") is Array:
		errors.append("%s: must be an object with \"groups\" and \"sliders\" lists" % where)
		return
	var group_ids := {}
	for i in data.groups.size():
		var group: Variant = data.groups[i]
		if not group is Dictionary or not _is_text(group.get("id")) or not _is_text(group.get("label")):
			errors.append("%s: groups[%d] needs an \"id\" and a \"label\"" % [where, i])
		elif group_ids.has(group.id):
			errors.append("%s: duplicate group \"%s\"" % [where, group.id])
		else:
			group_ids[group.id] = true
			groups.append(group)
	for i in data.sliders.size():
		var slider: Variant = data.sliders[i]
		var problem := slider_problem(slider, group_ids)
		if problem == "" and _by_id.has(slider.id):
			problem = "duplicate id"
		if problem != "":
			var name: String = str(slider.get("id", i)) if slider is Dictionary else str(i)
			errors.append("%s: slider \"%s\": %s" % [where, name, problem])
			continue
		sliders.append(slider)
		_by_id[slider.id] = slider


## The slider with [param id], or {} if there is none.
func get_slider(id: String) -> Dictionary:
	return _by_id.get(id, {})


func has_slider(id: String) -> bool:
	return _by_id.has(id)


## The sliders of [param group], in file order.
func in_group(group: String) -> Array[Dictionary]:
	return sliders.filter(func(slider: Dictionary) -> bool: return slider.group == group)


## Every blend shape the sliders name, in slider order.
func shape_names() -> PackedStringArray:
	var names := PackedStringArray()
	for slider in sliders:
		for shape: String in slider.get("shapes", []):
			names.append(shape)
	return names


## Each blend shape [param slider] drives at [param value], as
## {shape name: weight}. Empty for a bone, a skin or a growth slider.
static func shape_weights(slider: Dictionary, value: float) -> Dictionary:
	var shapes: Array = slider.get("shapes", [])
	if shapes.size() == 1:
		return {shapes[0]: value}
	if shapes.size() == 2:
		return {shapes[0]: maxf(-value, 0.0), shapes[1]: maxf(value, 0.0)}
	return {}


## Why [param slider] is not a valid slider, or "".
static func slider_problem(slider: Variant, group_ids: Dictionary) -> String:
	if not slider is Dictionary:
		return "must be an object"
	for field in SLIDER_FIELDS:
		if not slider.has(field):
			return "missing \"%s\"" % field
	for field in ["id", "group", "label"]:
		if not _is_text(slider[field]):
			return "\"%s\" must be a non-empty string" % field
	if not group_ids.has(slider.group):
		return "unknown group \"%s\"" % slider.group
	for field in ["min", "max", "default"]:
		if not (slider[field] is int or slider[field] is float):
			return "\"%s\" must be a number" % field
	if slider.min >= slider.max:
		return "\"min\" must be below \"max\""
	if slider.default < slider.min or slider.default > slider.max:
		return "\"default\" must be within min..max"
	if int(slider.has("shapes")) + int(slider.has("bone")) + int(slider.has("skin")) \
			+ int(slider.has("growth")) != 1:
		return "needs either \"shapes\", \"bone\", \"skin\" or \"growth\""
	if slider.has("odds") and (not (slider.odds is int or slider.odds is float) or slider.odds < 0.0 or slider.odds > 1.0):
		return "\"odds\" must be a number from 0 to 1"
	for kind in ["skin", "growth"]:
		if slider.has(kind):
			if not slider[kind] is bool or not slider[kind]:
				return "\"%s\" must be true" % kind
			return "a %s slider cannot go below 0 or above 1" % kind if slider.min < 0.0 or slider.max > 1.0 else ""
	if slider.has("bone"):
		if not _is_text(slider.bone):
			return "\"bone\" must be a non-empty string"
		if slider.min <= 0.0:
			return "a bone scale must stay above 0"
		return ""
	var shapes: Variant = slider.shapes
	if not shapes is Array or shapes.size() < 1 or shapes.size() > 2 \
			or shapes.any(func(shape: Variant) -> bool: return not _is_text(shape)):
		return "\"shapes\" must list one or two blend shape names"
	if shapes.size() == 1 and slider.min < 0.0:
		return "a one-shape slider cannot go below 0"
	if shapes.size() == 2 and (slider.min > 0.0 or slider.max < 0.0):
		return "a two-sided slider's range must include 0"
	return ""


static func _is_text(value: Variant) -> bool:
	return value is String and value.strip_edges() != ""
