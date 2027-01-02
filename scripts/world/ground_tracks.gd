class_name GroundTracks
extends Node3D
## Tracks in snow and sand, round the player (#335; docs/design/world-building.md, "Tracks in snow and sand"): the
## prints that the feet of the player and of NPCs near by leave ([Footfalls]), how those fill up again, and the puffs
## at the feet ([FootPuffs]). What a foot does to a ground is under "tracks" in data/world/ground_mix.json.
##
## The prints are pressed into a map of the ground, which scenes/world/tracks.glsl keeps on the GPU, and the ground's
## shader draws them from it. The map is a window that moves with the player; as a torus, so a place always has the same
## texel. Nothing of it is saved.
##
## [method begin] once the terrain is in the tree. GraphicsApplier sets [member quality]. Without a display
## (--headless) there is no map, but the prints are counted all the same ([member prints]).

## The group of these nodes, for GraphicsApplier.
const GROUP := &"ground_tracks"
const COMPUTE := preload("res://scenes/world/tracks.glsl")
const SMALLER := preload("res://scenes/world/tracks_smaller.glsl")
const OFF := "off"
## The player's graphics setting "tracks" -> how many texels the map has on a side (a power of two), how many metres
## each is, in how many steps the shader looks into a print, so that its near wall hides its floor, and how much there is
## of a puff.
const QUALITY := {
	"off": {"size": 0, "texel": 0.0, "steps": 0, "puffs": 0.0},
	"low": {"size": 1024, "texel": 0.02, "steps": 0, "puffs": 0.5},
	"medium": {"size": 2048, "texel": 0.0125, "steps": 5, "puffs": 1.0},
	"high": {"size": 4096, "texel": 0.01, "steps": 8, "puffs": 1.0},
	"ultra": {"size": 4096, "texel": 0.0125, "steps": 12, "puffs": 1.0},
}
## Texels that the window moves at once.
const MOVES := 64
const MIPMAPS := 6
## In how many parts the map is filled up again, one in each frame.
const PARTS := 64
## Prints that are remembered at most.
const MOST := 1500
## Metres round the player where NPCs leave tracks and make puffs, as a share of the reach of the map.
const NEAR := 1.0
## Seconds between looking for who has come near.
const LOOKS := 0.5
## Less of a ground that takes tracks than this, and a foot leaves nothing.
const LEAST := 0.25
## Metres that a character may be above the ground and still be on it, not on a stone or a floor; and those that the
## foot of its collision shape is wide, for that stands higher on a slope.
const ON := 0.16
const CAPSULE := 0.45
## Metres above the sea under which waves may come, and seconds in which they wash a print out.
const WAVES := 0.4
const WASHES := 1.2
## Metres a second that a body sinks into the ground, or comes out of it.
const SINKS := 0.18
## The numbers of a job in tracks.glsl, in bytes, and what a job is there.
const JOB := 96
const CLEAR := 0
const FILL := 1
const PRESS := 2
const HURRY := 3
const CELL := 8


## A print in the ground.
class Print:
	var place: Vector2
	var way: Vector2
	var left: bool
	var length: float
	## How high the ground is there.
	var ground: float
	## Its settings, as [constant GroundMix.TRACKS].
	var kind: Dictionary
	## How deep it was, in metres, and how much higher the ground round it, and by how much the toes pushed deeper.
	var deep: float
	var rim: float
	var push: float
	## When it was made, and when it is gone, in the seconds of [member GroundTracks.time].
	var born: float
	var ends: float
	var number: int


## Someone who leaves tracks.
class _Walker:
	var falls: Footfalls
	var sinks := 0.0
	var sunk := 0.0


## A key of [constant QUALITY].
var quality := "medium":
	set(value):
		quality = value
		_set_quality()
## The prints that are there, the oldest first.
var prints: Array[Print] = []
var puffs: FootPuffs
## Seconds that this has run.
var time := 0.0

var _terrain: Terrain3D
var _water: WaterLevel
var _player: CharacterBody3D
var _sea_level := NAN
## By the number of a ground: its tracks dry and wet, and whether it lies only in the water.
var _kinds: Array[Array] = []
var _beds: Array[bool] = []
var _roads := PackedFloat32Array()
var _noise: Image
## By the instance id of the character, which may be gone.
var _walkers: Dictionary[int, _Walker] = {}
var _looked := INF
## The first texel of the window, counted from the middle of the world, or NOWHERE.
var _window := NOWHERE
var _made := 0
var _next_washed := 0
## Whether any of the prints may be on the map.
var _shows := false
## The part of the map to fill next, and when each was last filled.
var _part := 0
var _filled := PackedFloat32Array()
## For the renderer in this frame.
var _jobs: Array[PackedByteArray] = []
## Whether the last frame was drawn. None is while the window is minimised, and jobs would pile up, as in [BeforeDraw].
var _drawn := true
var _texture: Texture2DRD
## The renderer's; only used on its thread.
var _map := RID()
var _rates := RID()
var _levels: Array[RID] = []
var _shader := RID()
var _pipeline := RID()
var _set := RID()
var _smaller := RID()
var _smaller_pipeline := RID()
var _smaller_sets: Array[RID] = []

const NOWHERE := Vector2i(1 << 30, 1 << 30)


func _init() -> void:
	name = "Tracks"
	add_to_group(GROUP)
	# After the animations and whatever moves the player.
	process_priority = 900
	process_physics_priority = 900
	puffs = FootPuffs.new()
	add_child(puffs)


func _enter_tree() -> void:
	_set_quality.call_deferred()
	RenderingServer.frame_pre_draw.connect(_draw_on_the_map)


func _exit_tree() -> void:
	for walker: _Walker in _walkers.values():
		_stand(walker, 0.0)
	_walkers.clear()
	_free_map()
	RenderingServer.frame_pre_draw.disconnect(_draw_on_the_map)


## Has [param player], and the NPCs round them, leave tracks on [param terrain], which is in the tree and has the
## grounds of [GroundMix] on it. [param water] may be null where there is none.
func begin(terrain: Terrain3D, water: WaterLevel, player: CharacterBody3D, mix := GroundMix.read()) -> void:
	_terrain = terrain
	_water = water
	_player = player
	_sea_level = water.sea_level if water != null else NAN
	_kinds = GroundMix.tracks(mix)
	for id: String in GroundMix.grounds(mix):
		_beds.append(mix.painted[id].get("bed", 0.0) > 0.0)
	_roads = GroundMix.roads(mix)
	var variation: Texture2D = terrain.material.get(&"_shader_parameters").get(&"variation")
	_noise = variation.get_image() if variation != null else null
	if _noise != null and _noise.is_compressed():
		_noise.decompress()
	puffs.look_like(variation)
	_set_quality()


## How far from the player there are tracks, in metres.
func reach() -> float:
	return (QUALITY[quality].size / 2 - MOVES) * QUALITY[quality].texel


## How deep the ground is pressed in at [param place] (x, z), in metres: that of the last print there, as far as that has
## not filled up. For the rules and for tests: the map on the GPU has the shape.
func depth_at(place: Vector2) -> float:
	for i in range(prints.size() - 1, -1, -1):
		var print := prints[i]
		var from := place - print.place
		var along := from.dot(print.way) / (0.5 * print.length)
		var across := from.dot(print.way.orthogonal()) / (0.2 * print.length)
		if along * along + across * across < 1.0:
			return print.deep * _left_of(print)
	return 0.0


## The settings of the tracks at [param place], and how much of them the ground there takes, from 0 to 1:
## [Dictionary, float]. The settings are empty where it takes none.
func ground_at(place: Vector3) -> Array:
	if GroundHeight.is_under(_terrain, place):
		return [{}, 0.0]
	var on := Vector2(place.x, place.z) / _terrain.vertex_spacing
	var corner := on.floor()
	var part := on - corner
	var wet := _is_wet(place)
	var most := 0.0
	var all := 0.0
	var by_road := false
	var found := {}
	for i in 4:
		var offset := Vector2(i & 1, i >> 1)
		var share := (part.x if offset.x > 0.0 else 1.0 - part.x) * (part.y if offset.y > 0.0 else 1.0 - part.y)
		var vertex := (corner + offset) * _terrain.vertex_spacing
		if not _terrain.data.has_regionp(Vector3(vertex.x, 0, vertex.y)):
			continue
		# As tools/worldgen/paint.py writes it, and the ground's shader reads it.
		var control := _terrain.data.get_control(Vector3(vertex.x, 0, vertex.y))
		var base := control >> 27 & 31
		var upper := control >> 22 & 31
		var blend := (control >> 14 & 255) / 255.0
		if _roads[base] != _roads[upper]:
			# What lies beside a road goes on up to its edge.
			blend = 1.0 if _roads[base] > 0.0 else 0.0
			by_road = true
		elif _is_bed(base) != _is_bed(upper):
			# Who leaves tracks stands beside the water, where the bed is not.
			blend = 1.0 if _is_bed(base) else 0.0
		for one: Array in [[base, share * (1.0 - blend)], [upper, share * blend]]:
			if one[1] <= 0.0 or one[0] >= _kinds.size() or _kinds[one[0]][0] == null:
				continue
			all += one[1]
			if one[1] > most:
				most = one[1]
				found = _kinds[one[0]][1 if wet else 0]
	if by_road and all > 0.0 and GroundMix.across_road(_terrain, place, _roads) < 1.0:
		# A road is trodden firm.
		return [{}, 0.0]
	return [found, all] if all >= LEAST else [{}, 0.0]


func _physics_process(delta: float) -> void:
	for walker: _Walker in _walkers.values():
		var who := walker.falls.character
		if not is_instance_valid(who):
			continue
		var to := 0.0
		if walker.sinks > 0.0 and who.is_physics_processing() and who.get(&"swimming") != true and who.get(&"climbing") != true:
			# In a jump it stays as it was. That the feet are on the ground, on slopes too, is FootGround's.
			to = walker.sinks if is_finite(_height_above(who)) else walker.sunk
		if who.velocity.length() > 0.2 or to == 0.0:
			_stand(walker, move_toward(walker.sunk, to, SINKS * delta))


func _process(delta: float) -> void:
	if _terrain == null or not is_instance_valid(_terrain) or not is_instance_valid(_player) or quality == OFF:
		return
	time += delta
	puffs.time = time
	_look_who_is_near(delta)
	if _drawn:
		_move_window()
	else:
		# The map is made anew, with the prints that are left, when it is drawn again.
		_window = NOWHERE
		_jobs.clear()
	_drawn = false
	for walker: _Walker in _walkers.values():
		for fall in walker.falls.step(delta):
			_come_down(walker, fall)
	_forget()
	_wash()
	_fill()


func _look_who_is_near(delta: float) -> void:
	_looked += delta
	for id: int in _walkers.keys():
		if not is_instance_id_valid(id):
			_walkers.erase(id)
	if _looked < LOOKS and _walkers.has(_player.get_instance_id()):
		return
	_looked = 0.0
	var near: Array[CharacterBody3D] = [_player]
	for node in get_tree().get_nodes_in_group(Footfalls.GROUP):
		if node is CharacterBody3D and node != _player and node.global_position.distance_to(_player.global_position) < NEAR * reach():
			near.append(node)
	for id: int in _walkers.keys():
		if not _walkers[id].falls.character in near:
			_stand(_walkers[id], 0.0)
			_walkers.erase(id)
	for who in near:
		if not _walkers.has(who.get_instance_id()):
			var walker := _Walker.new()
			walker.falls = Footfalls.new(who)
			_walkers[who.get_instance_id()] = walker


## Has the body of [param walker] stand [param sunk] metres deep in the ground: it is soft, and has no hole where a foot is.
func _stand(walker: _Walker, sunk: float) -> void:
	if sunk == walker.sunk or not is_instance_valid(walker.falls.character):
		return
	walker.sunk = sunk
	var visual := walker.falls.character.get_node_or_null(^"Visual")
	if visual != null and visual.get_child_count() > 0:
		(visual.get_child(0) as Node3D).position.y = -sunk


## Metres that [param who] is above the ground while they stand on it, and INF when that is something else.
func _height_above(who: CharacterBody3D) -> float:
	var level := GroundHeight.normal_at(_terrain, who.global_position).y
	var above := who.global_position.y - GroundHeight.at(_terrain, who.global_position, INF)
	return above if absf(above) < ON + CAPSULE * (1.0 / maxf(level, 0.5) - 1.0) else INF


func _come_down(walker: _Walker, fall: Footfalls.Fall) -> void:
	walker.sinks = 0.0
	if not is_finite(_height_above(walker.falls.character)):
		return
	fall.place.y = GroundHeight.at(_terrain, fall.place, NAN)
	if is_nan(fall.place.y) or _water != null and _water.at(fall.place) != null:
		return
	var ground := ground_at(fall.place)
	var kind: Dictionary = ground[0]
	if kind.is_empty():
		return
	walker.sinks = kind.sinks * ground[1]
	var print := Print.new()
	print.place = Vector2(fall.place.x, fall.place.z)
	print.way = fall.way
	print.left = fall.left
	print.length = fall.length
	print.ground = fall.place.y
	print.kind = kind
	var harder := lerpf(1.0, fall.force, 0.55)
	print.deep = kind.deep * ground[1] * harder
	print.rim = kind.rim * ground[1] * fall.force
	print.push = clampf(0.5 * (fall.force - 1.0), 0.0, 0.4)
	print.born = time
	print.ends = time + kind.lasts * print.deep / kind.deep
	print.number = _made
	_made += 1
	prints.append(print)
	_shows = true
	_press(print)
	if kind.puff > 0.0:
		var much: float = kind.puff * ground[1] * (0.3 if fall.force < 1.0 else remap(fall.force, 1.0, 2.0, 0.35, 1.5))
		puffs.add(fall.place, fall.way, much * QUALITY[quality].puffs, fall.speed, kind)


## The share of [param print] that has not filled up yet.
func _left_of(print: Print) -> float:
	return clampf((print.ends - time) / (print.ends - print.born), 0.0, 1.0)


func _forget() -> void:
	while prints.size() > MOST:
		prints.pop_front()
	# They end about in the order in which they came.
	while not prints.is_empty() and prints[0].ends <= time:
		prints.pop_front()
	if _looked > 0.0:
		return
	# Now and then the others. Those far away stay, for the player may come back along their own track (#398).
	var here := Vector2(_player.global_position.x, _player.global_position.z)
	prints = prints.filter(func(print: Print) -> bool: return print.ends > time)
	_shows = prints.any(func(print: Print) -> bool: return print.place.distance_to(here) < reach() + 1.0)


## Where a wave comes over a print, that is gone when it goes.
func _wash() -> void:
	if is_nan(_sea_level):
		return
	for i in mini(8, prints.size()):
		_next_washed = (_next_washed + 1) % prints.size()
		var print := prints[_next_washed]
		if print.ground > _sea_level + WAVES or print.ends < time + WASHES \
				or _water.at(Vector3(print.place.x, print.ground, print.place.y)) == null:
			continue
		var half := 0.7 * print.length
		_add_job(HURRY, print.place - Vector2.ONE * half, print.place + Vector2.ONE * half, print.deep * _left_of(print) / WASHES)
		print.deep *= _left_of(print)
		print.born = time
		print.ends = time + WASHES


## Whether the sea keeps the ground wet at [param place]: as "shore" in the ground's shader, but for its smaller noises.
func _is_wet(place: Vector3) -> bool:
	if is_nan(_sea_level) or place.y > _sea_level + 1.5:
		return false
	var at := Vector2(place.x, place.z)
	return place.y - _sea_level + 0.16 * _noise_at(at.rotated(0.7) / 410.0) + 0.12 * _noise_at(at / 97.0) < 0.42


## The first of the noises that vary the ground: noise_at() in ground_variation.gdshaderinc.
func _noise_at(at: Vector2) -> float:
	if _noise == null:
		return 0.0
	var texel := Vector2i((at.posmod(1.0) * Vector2(_noise.get_size())).floor()).min(_noise.get_size() - Vector2i.ONE)
	return (_noise.get_pixelv(texel).r - 0.5) * 5.0


func _is_bed(ground: int) -> bool:
	return ground < _beds.size() and _beds[ground]


# -- The map ---------------------------------------------------------------------

func _set_quality() -> void:
	if _terrain == null or not is_inside_tree():
		return
	_free_map()
	puffs.visible = quality != OFF
	if quality == OFF:
		prints.clear()
		puffs.clear()
		for walker: _Walker in _walkers.values():
			_stand(walker, 0.0)
		_walkers.clear()
		return
	if RenderingServer.get_rendering_device() == null:
		return
	_texture = Texture2DRD.new()
	RenderingServer.call_on_render_thread(_set_up.bind(int(QUALITY[quality].size), COMPUTE.get_spirv(), SMALLER.get_spirv()))
	_filled.resize(PARTS)
	_filled.fill(time)
	_terrain.material.set_shader_param("tracks", _texture)
	_terrain.material.set_shader_param("tracks_texel", QUALITY[quality].texel)
	_terrain.material.set_shader_param("tracks_steps", QUALITY[quality].steps)


func _free_map() -> void:
	_window = NOWHERE
	_jobs.clear()
	if _texture == null:
		return
	if is_instance_valid(_terrain):
		_terrain.material.set_shader_param("tracks", null)
		_show_window(Vector2.ZERO, 0.0)
	_texture.texture_rd_rid = RID()
	_texture = null
	RenderingServer.call_on_render_thread(_take_down)


## Tells the ground's shader round where the tracks are, and how far. Straight to the renderer, for it changes with
## every frame.
func _show_window(middle: Vector2, far: float) -> void:
	RenderingServer.material_set_param(_terrain.material.get_material_rid(), "tracks_window",
			Vector4(middle.x, middle.y, far, QUALITY[quality].size * QUALITY[quality].texel))


## Moves the window along with the player, and wipes what comes into it.
func _move_window() -> void:
	if _texture == null:
		return
	var at := _player.get_global_transform_interpolated().origin
	var middle := Vector2(at.x, at.z)
	# Nothing to draw, nothing to pay for.
	_show_window(middle, reach() if _shows and not prints.is_empty() else 0.0)
	var size: int = QUALITY[quality].size
	var window := Vector2i((middle / (QUALITY[quality].texel * MOVES)).round()) * MOVES - Vector2i.ONE * (size / 2)
	if window == _window:
		return
	var moved := window - _window
	var all := Rect2i(window, Vector2i.ONE * size)
	var kept := all.intersection(Rect2i(_window, Vector2i.ONE * size)) if _window != NOWHERE else Rect2i()
	_window = window
	if not kept.has_area():
		_add_piece(CLEAR, all)
		_filled.fill(time)
	else:
		if moved.x != 0:
			_add_piece(CLEAR, Rect2i(Vector2i(all.position.x if moved.x < 0 else kept.end.x, all.position.y), Vector2i(absi(moved.x), size)))
		if moved.y != 0:
			_add_piece(CLEAR, Rect2i(Vector2i(all.position.x, all.position.y if moved.y < 0 else kept.end.y), Vector2i(size, absi(moved.y))))
	# Those that were out of it come back, as when the player walks round.
	for print in prints:
		var texel := Vector2i((print.place / QUALITY[quality].texel).floor())
		if all.has_point(texel) and not kept.has_point(texel):
			_press(print)


func _fill() -> void:
	if _texture == null or _window == NOWHERE:
		return
	if prints.is_empty() and _part == 0:
		_filled.fill(time)
		return
	var size: int = QUALITY[quality].size
	_add_piece(FILL, Rect2i(Vector2i(0, _part * size / PARTS), Vector2i(size, size / PARTS)), time - _filled[_part])
	_filled[_part] = time
	_part = (_part + 1) % PARTS


## Presses [param print] into the map, as deep as it is now.
func _press(print: Print) -> void:
	if _texture == null or _window == NOWHERE:
		return
	var kind := print.kind
	var left := _left_of(print)
	var half := Vector2(0.5, 0.19) * print.length
	var round_it: float = half.x + kind.drag + 2.2 * kind.wall + kind.ragged + 0.03
	var numbers := PackedFloat32Array([half.x, half.y, print.deep * left, print.rim * left, kind.wall, kind.ragged, kind.drag, kind.sole,
			1.0 if print.left else -1.0, print.push, 0.0, 0.0])
	_add_job(PRESS, print.place - Vector2.ONE * round_it, print.place + Vector2.ONE * round_it, print.deep / (print.ends - print.born),
			print, numbers)


## A job on the ground from [param from] to [param to] (x, z).
func _add_job(what: int, from: Vector2, to: Vector2, rate: float, print: Print = null, numbers := PackedFloat32Array()) -> void:
	if _texture == null:
		return
	var texel: float = QUALITY[quality].texel
	var first := Vector2i((from / texel).floor())
	var piece := Rect2i(first, Vector2i((to / texel).ceil()) - first).intersection(Rect2i(_window, Vector2i.ONE * int(QUALITY[quality].size)))
	if piece.has_area():
		# Counted from the piece, in numbers of 64 bits: 8 km away one of 32 is too coarse.
		var middle := Vector2.ZERO
		if print != null:
			middle = Vector2(float(print.place.x) - piece.position.x * texel, float(print.place.y) - piece.position.y * texel)
		_add_piece(what, piece, rate, middle, print, numbers)


func _add_piece(what: int, piece: Rect2i, rate := 0.0, middle := Vector2.ZERO, print: Print = null, numbers := PackedFloat32Array()) -> void:
	var way := print.way if print != null else Vector2.RIGHT
	numbers.resize(12)
	var job := PackedInt32Array([piece.position.x, piece.position.y, piece.size.x, piece.size.y]).to_byte_array()
	job.append_array(PackedFloat32Array([middle.x, middle.y, way.x, way.y]).to_byte_array())
	job.append_array(PackedInt32Array([what]).to_byte_array())
	job.append_array(PackedFloat32Array([QUALITY[quality].texel, rate, print.number % 10000 if print != null else 0]).to_byte_array())
	job.append_array(numbers.to_byte_array())
	_jobs.append(job)


## Right before a frame is drawn.
func _draw_on_the_map() -> void:
	if not _drawn and _window == NOWHERE and is_instance_valid(_terrain) and is_instance_valid(_player) and _player.is_inside_tree():
		_move_window()
	_drawn = true
	if not _jobs.is_empty():
		RenderingServer.call_on_render_thread(_work.bind(_jobs))
		_jobs = []


## The map as it is on the GPU, in metres above or below the ground; it waits for that, so only for tests and tools.
func read_map() -> Image:
	if _texture == null:
		return null
	RenderingServer.force_sync()
	var size: int = QUALITY[quality].size
	var bytes := RenderingServer.get_rendering_device().texture_get_data(_map, 0)
	return Image.create_from_data(size, size, false, Image.FORMAT_RH, bytes.slice(0, size * size * 2))


## The texel of [method read_map] at [param place] (x, z).
func texel_at(place: Vector2) -> Vector2i:
	var size: int = QUALITY[quality].size
	var texel := Vector2i((place / QUALITY[quality].texel).floor())
	return Vector2i(posmod(texel.x, size), posmod(texel.y, size))


# -- On the renderer's thread ----------------------------------------------------

func _set_up(size: int, code: RDShaderSPIRV, code_smaller: RDShaderSPIRV) -> void:
	var device := RenderingServer.get_rendering_device()
	var format := RDTextureFormat.new()
	format.format = RenderingDevice.DATA_FORMAT_R16_SFLOAT
	format.width = size
	format.height = size
	format.mipmaps = MIPMAPS
	format.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT \
			| RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	_map = device.texture_create(format, RDTextureView.new())
	device.texture_clear(_map, Color(0, 0, 0, 0), 0, MIPMAPS, 0, 1)
	format.width = size / CELL
	format.height = size / CELL
	format.mipmaps = 1
	_rates = device.texture_create(format, RDTextureView.new())
	device.texture_clear(_rates, Color(0, 0, 0, 0), 0, 1, 0, 1)
	_shader = device.shader_create_from_spirv(code)
	_pipeline = device.compute_pipeline_create(_shader)
	_smaller = device.shader_create_from_spirv(code_smaller)
	_smaller_pipeline = device.compute_pipeline_create(_smaller)
	for level in MIPMAPS:
		_levels.append(device.texture_create_shared_from_slice(RDTextureView.new(), _map, 0, level))
	_set = device.uniform_set_create([_image(0, _levels[0]), _image(1, _rates)], _shader, 0)
	for level in range(1, MIPMAPS):
		_smaller_sets.append(device.uniform_set_create([_image(0, _levels[level - 1]), _image(1, _levels[level])], _smaller, 0))
	_texture.texture_rd_rid = _map


static func _image(binding: int, texture: RID) -> RDUniform:
	var uniform := RDUniform.new()
	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	uniform.binding = binding
	uniform.add_id(texture)
	return uniform


func _take_down() -> void:
	var device := RenderingServer.get_rendering_device()
	for rid: RID in _smaller_sets + [_set, _pipeline, _smaller_pipeline, _shader, _smaller] + _levels + [_rates, _map]:
		if rid.is_valid():
			device.free_rid(rid)
	_smaller_sets.clear()
	_levels.clear()
	_map = RID()


func _work(jobs: Array[PackedByteArray]) -> void:
	if not _map.is_valid():
		return
	var device := RenderingServer.get_rendering_device()
	var compute := device.compute_list_begin()
	device.compute_list_bind_compute_pipeline(compute, _pipeline)
	device.compute_list_bind_uniform_set(compute, _set, 0)
	for job in jobs:
		device.compute_list_set_push_constant(compute, job, JOB)
		device.compute_list_dispatch(compute, ceili(job.decode_s32(8) / 8.0), ceili(job.decode_s32(12) / 8.0), 1)
		device.compute_list_add_barrier(compute)
	device.compute_list_bind_compute_pipeline(compute, _smaller_pipeline)
	for level in range(1, MIPMAPS):
		device.compute_list_bind_uniform_set(compute, _smaller_sets[level - 1], 0)
		for job in jobs:
			if job.decode_s32(32) == HURRY:
				continue
			var from := Vector2i(job.decode_s32(0) >> level, job.decode_s32(4) >> level)
			var to := Vector2i((job.decode_s32(0) + job.decode_s32(8) - 1) >> level, (job.decode_s32(4) + job.decode_s32(12) - 1) >> level)
			var size := to - from + Vector2i.ONE
			var piece := PackedInt32Array([from.x, from.y, size.x, size.y]).to_byte_array()
			device.compute_list_set_push_constant(compute, piece, piece.size())
			device.compute_list_dispatch(compute, ceili(size.x / 8.0), ceili(size.y / 8.0), 1)
		device.compute_list_add_barrier(compute)
	device.compute_list_end()
