class_name Plot
extends Node3D
## What lies round a house (#495; docs/design/plots.md): its garden, its yard, and what stands round those. It stands where its [House] does and turned as that is, and tools/plots/plot_builder.gd makes it from
## data/plots/<household>.json and the ground that it is on.
##
## What grows on it is kept as places, and drawn from here, because a MultiMesh that was made without a screen keeps nothing. What is written on it is kept as words, and written from here, because [TownPlot] has a plot
## made by another thread, and that must never make a Label3D (#526; docs/design/plots.md, "In the world"). Most of it was written by hand ([HandWords]).

const PLANT := "res://assets/plants/%s.res"
const FAR_PLANT := "res://assets/plants/%s_far.res"
## Plants are drawn by squares of so many metres; from NEAR on as their light mesh, and from FAR on not at all.
const SQUARE := 7.0
const NEAR := 13.0
const FAR := 75.0
## How much the leaves differ in tone from one part of a garden to the next, which have other soil and water, and from plant to plant; and how many are drying up.
const TONES := Vector2(0.6, 0.55)
const DRY := 0.05
## What a lantern gives at dusk.
const LAMP := {"color": Color(1.0, 0.68, 0.36), "strength": 1.6, "reach": 7.0, "gone": 60.0}
const FLAME := Vector2(0.035, 0.085)
## What is written goes at so many metres.
const FAR_WORDS := 22.0

@export var household := ""
## Each {"plant": its id, "places": five numbers for each: x, y, z, how it is turned, and how large it is}.
@export var plants: Array[Dictionary] = []
@export var lamps := PackedVector3Array()
## Each {"text", "at": Transform3D, "high": metres of a capital, "color"}, with "hand", "stuff", "list" and "time" as [HandWords] has them; or "cut" for what is engraved, burned in or printed, which are [CutWords].
@export var words: Array[Dictionary] = []
## Where one can stand on it, by what is there: "gate", "door", "yard", "garden"…
@export var stands: Dictionary[String, Vector3] = {}
## All that people did there, the house included, seen from that: x and z.
@export var reaches := Rect2()
## How high the grass may be, 0 to 255, in squares of [member grass_cell] metres from [member grass_from], and [member grass_wide] of them in a row; outside them it grows as it does elsewhere.
@export var grass := PackedByteArray()
@export var grass_from := Vector2.ZERO
@export var grass_wide := 0
@export var grass_cell := 0.25

var _lights: Array[OmniLight3D] = []
var _flames: Array[MeshInstance3D] = []


func _ready() -> void:
	for kind in plants:
		_plant(kind.plant, kind.places)
	for at in lamps:
		_hang(at)
	for word in words:
		_write(word)
	# All walls of a plot are one thing to the renderer, as large as the plot, so within reach of every fire in the house: each drew them six times more for its shadows, and nothing of it stands in there (#504).
	for node: GeometryInstance3D in find_children("*", "GeometryInstance3D", true, false):
		if node.layers == 1:
			node.layers = ListShadows.LAYER | ListShadows.NEAR_LAYER
	set_process(not lamps.is_empty())
	_process(0.0)


## How high the grass may be at [param at], x and z seen from the house: 1 as elsewhere, and 0 where none grows.
func grass_at(at: Vector2) -> float:
	if grass_wide == 0:
		return 1.0
	var cell := ((at - grass_from) / grass_cell).floor()
	if cell.x < 0.0 or cell.y < 0.0 or cell.x >= grass_wide or int(cell.y) * grass_wide + int(cell.x) >= grass.size():
		return 1.0
	return grass[int(cell.y) * grass_wide + int(cell.x)] / 255.0


## The tone of the leaves of what grows at [param at], as scenes/world/plant.gdshader has it. It goes by the place alone, so a plant has the same near by and from afar.
static func tone_at(at: Vector2) -> float:
	var soil := 0.6 * sin(at.x * 0.83 + 1.7 * sin(at.y * 0.47)) + 0.4 * sin(at.y * 1.19 + 1.3 * sin(at.x * 0.61) + 2.0)
	var own := fposmod(sin(at.x * 12.9898 + at.y * 78.233) * 43758.5453, 1.0)
	if own > 1.0 - DRY:
		return 1.3 + 0.7 * (own - 1.0 + DRY) / DRY
	return clampf(TONES.x * soil + TONES.y * (2.0 * own / (1.0 - DRY) - 1.0), -1.0, 1.0)


func _plant(id: String, places: PackedFloat32Array) -> void:
	var squares: Dictionary[Vector2i, PackedInt32Array] = {}
	for i in places.size() / 5:
		var square := Vector2i((Vector2(places[i * 5], places[i * 5 + 2]) / SQUARE).floor())
		if not squares.has(square):
			squares[square] = PackedInt32Array()
		squares[square].append(i)
	var meshes: Array[Mesh] = [load(PLANT % id), load(FAR_PLANT % id)]
	for square in squares:
		var middle := Vector3((square.x + 0.5) * SQUARE, places[squares[square][0] * 5 + 1], (square.y + 0.5) * SQUARE)
		for far in 2:
			var all := MultiMesh.new()
			all.transform_format = MultiMesh.TRANSFORM_3D
			all.use_custom_data = true
			all.mesh = meshes[far]
			all.instance_count = squares[square].size()
			for k in squares[square].size():
				var i := squares[square][k] * 5
				var chance := fposmod(places[i] * 7.13 + places[i + 2] * 3.71, 1.0)
				all.set_instance_transform(k, Transform3D(Basis(Vector3.UP, places[i + 3]).scaled(Vector3.ONE * places[i + 4]), Vector3(places[i], places[i + 1], places[i + 2]) - middle))
				all.set_instance_custom_data(k, Color(0.2 * chance - 0.12, 1.0, chance, tone_at(Vector2(places[i], places[i + 2]))))
			var node := MultiMeshInstance3D.new()
			node.multimesh = all
			node.position = middle
			node.name = "%s_%d_%d_%d" % [id, square.x, square.y, far]
			node.visibility_range_begin = NEAR if far == 1 else 0.0
			node.visibility_range_end = FAR if far == 1 else NEAR
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if far == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			add_child(node)


func _write(word: Dictionary) -> void:
	var words_: GeometryInstance3D
	if word.get("cut", false):
		var cut := CutWords.new()
		cut.text = word.text
		cut.high = word.high
		cut.modulate = word.color
		cut.double_sided = false
		cut.shaded = true
		cut.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
		cut.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		cut.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cut.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		words_ = cut
	else:
		var written := HandWords.new()
		written.text = word.text
		written.hand = word.hand
		written.stuff = word.stuff
		written.high = word.high
		written.color = word.color
		written.is_list = word.get("list", false)
		written.time = word.get("time", 0)
		words_ = written
	words_.transform = word.at
	words_.visibility_range_end = FAR_WORDS
	add_child(words_)


func _hang(at: Vector3) -> void:
	var light := OmniLight3D.new()
	light.light_color = LAMP.color
	light.omni_range = LAMP.reach
	light.omni_attenuation = 1.2
	light.light_size = 0.06
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = LAMP.gone
	light.distance_fade_length = 20.0
	light.position = at
	add_child(light)
	_lights.append(light)
	var flame := MeshInstance3D.new()
	var shape := SphereMesh.new()
	shape.radius = FLAME.x
	shape.height = FLAME.y * 2.0
	shape.radial_segments = 8
	shape.rings = 5
	var glows := StandardMaterial3D.new()
	glows.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glows.albedo_color = Color(1.0, 0.72, 0.36) * 3.0
	shape.material = glows
	flame.mesh = shape
	flame.position = at
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flame)
	_flames.append(flame)


## How much its lanterns are lit, 0 to 1: they come on at dusk.
func lit() -> float:
	return 1.0 - smoothstep(0.35, 0.75, SunCycle.shown_twilight)


func _process(_delta: float) -> void:
	var much := lit()
	for i in _lights.size():
		# A flame is never quite still.
		var now := Time.get_ticks_msec() / 1000.0
		_lights[i].light_energy = LAMP.strength * much * (1.0 + 0.06 * sin(now * 7.1 + i) + 0.04 * sin(now * 17.3))
		_lights[i].visible = much > 0.01
		_flames[i].visible = much > 0.01
