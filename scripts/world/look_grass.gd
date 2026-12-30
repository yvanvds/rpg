class_name LookGrass
extends Node3D
## Grass for a small scene (#495): the tufts of the open world (grass.gdshader) scattered round the player, without the maps that those go by. [member height] says how high the ground is at (x, z) in the world, or NAN where
## there is none, and [member grows] how high the grass may be there, 0 to 1.

const SQUARE := 6.0
## Metres between two tufts, and how far they are drawn, in which detail.
const GAP := 0.15
const FAR := 42.0
const DETAILS := [[0.0, 11.0], [11.0, 24.0], [24.0, FAR + SQUARE]]
const HIGH := Vector2(0.1, 0.24)
const GREEN := [Color(0.062, 0.088, 0.02), Color(0.098, 0.115, 0.03)]
## So many squares are filled in one frame at most, once all round the player are.
const EACH_FRAME := 2

var height := func(_at: Vector2) -> float: return 0.0
var grows := func(_at: Vector2) -> float: return 1.0
var wind: Wind
var player: Node3D

var _squares: Dictionary[Vector2i, Array] = {}
var _material := ShaderMaterial.new()
var _tufts: Array[ArrayMesh] = []
var _noise := FastNoiseLite.new()
var _blown := 0.0


func _ready() -> void:
	_material.shader = load("res://scenes/world/grass.gdshader")
	_material.set_shader_parameter(&"wind_way", Wind.WAY)
	_noise.frequency = 0.12
	for detail in 3:
		var mesh := GrassMeshes.tuft(detail)
		mesh.surface_set_material(0, _material)
		_tufts.append(mesh)
	_fill(INF)


func _process(delta: float) -> void:
	_blown += delta * (1.0 + (wind.fixed if wind != null else 0.3))
	_material.set_shader_parameter(&"wind_time", _blown)
	_fill(EACH_FRAME)


func _fill(most: float) -> void:
	var here := Vector2(player.global_position.x, player.global_position.z)
	var middle := Vector2i((here / SQUARE).floor())
	var reach := ceili(FAR / SQUARE)
	var missing: Array[Vector2i] = []
	for z in range(-reach, reach + 1):
		for x in range(-reach, reach + 1):
			var square := middle + Vector2i(x, z)
			if not _squares.has(square) and here.distance_to((Vector2(square) + Vector2.ONE * 0.5) * SQUARE) < FAR:
				missing.append(square)
	missing.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return here.distance_to((Vector2(a) + Vector2.ONE * 0.5) * SQUARE) < here.distance_to((Vector2(b) + Vector2.ONE * 0.5) * SQUARE))
	for square in missing.slice(0, missing.size() if most == INF else int(most)):
		_squares[square] = _grow(square)
	for square: Vector2i in _squares.keys():
		if here.distance_to((Vector2(square) + Vector2.ONE * 0.5) * SQUARE) > FAR + 2.0 * SQUARE:
			for one: Node in _squares[square]:
				one.queue_free()
			_squares.erase(square)


func _grow(square: Vector2i) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(square)
	var from := Vector2(square) * SQUARE
	var buffer := PackedFloat32Array()
	var count := ceili(SQUARE / GAP)
	var low := INF
	var top := -INF
	for z in count:
		for x in count:
			var at := from + (Vector2(x, z) + Vector2(rng.randf(), rng.randf())) * GAP
			var may: float = grows.call(at)
			var high: float = height.call(at)
			if may < 0.12 or is_nan(high) or rng.randf() > 0.25 + may:
				continue
			var wide := _noise.get_noise_2dv(at) + 0.5 * _noise.get_noise_2dv(at * 3.7)
			var tall := lerpf(HIGH.x, HIGH.y, clampf(rng.randf() * 0.6 + 0.3 + 0.5 * wide, 0.0, 1.0)) * lerpf(0.35, 1.0, may)
			var green: Color = GREEN[0].lerp(GREEN[1], clampf(0.5 + 0.8 * wide + rng.randf_range(-0.2, 0.2), 0.0, 1.0))
			var bend := Vector2.from_angle(rng.randf() * TAU) * 0.12
			var rises := Vector2(float(height.call(at + Vector2(0.3, 0))) - high, float(height.call(at + Vector2(0, 0.3))) - high) / 0.3
			buffer.append_array([at.x, high, at.y, tall, bend.x, bend.y, 0.0052, 0.09, rises.x, rises.y, 0.0, rng.randf(), green.r, green.g, green.b, 1.0, green.r * 0.8, green.g * 0.8, green.b * 0.8, 0.12])
			low = minf(low, high)
			top = maxf(top, high)
	if buffer.is_empty():
		return []
	var all := []
	for detail in 3:
		var tufts := MultiMesh.new()
		tufts.transform_format = MultiMesh.TRANSFORM_3D
		tufts.use_colors = true
		tufts.use_custom_data = true
		tufts.mesh = _tufts[detail]
		tufts.instance_count = buffer.size() / 20
		tufts.buffer = buffer
		tufts.custom_aabb = AABB(Vector3(-SQUARE / 2.0 - 0.3, low - 0.3, -SQUARE / 2.0 - 0.3), Vector3(SQUARE + 0.6, top - low + 1.0, SQUARE + 0.6))
		var node := MultiMeshInstance3D.new()
		node.multimesh = tufts
		# What it is given are places in the world, so only what it is culled by is moved.
		node.custom_aabb = AABB(Vector3(from.x - 0.3, low - 0.3, from.y - 0.3), Vector3(SQUARE + 0.6, top - low + 1.0, SQUARE + 0.6))
		node.visibility_range_begin = DETAILS[detail][0]
		node.visibility_range_end = DETAILS[detail][1]
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(node)
		all.append(node)
	return all
