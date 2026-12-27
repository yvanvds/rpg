class_name CloudCover
extends RefCounted
## Where the clouds are, and how much of the sun's light they leave at a place (#386; docs/design/sky-and-weather.md). It is
## what scenes/shaders/cloud_cover.gdshaderinc works out for the sky, the ground and the grass: keep them alike.

const INCLUDE := "res://scenes/shaders/cloud_cover.gdshaderinc"
## The noise that gives the clouds their billows.
const BILLOWS := "res://scenes/env/cloud_billows.tres"
## As in [constant INCLUDE].
const TILE := SkyWeather.TILE
const SOFT := 0.3
const BASE := 1300.0
const LIGHT_LEFT := 0.24
const DARK_AT := 0.5
const LOWEST_SUN := 0.2
const PIXELS := 256

static var _map: Image


## How thick the clouds are over a tile of the world, in 0 to 1, and as much of it in each part of that.
static func map() -> Image:
	if _map != null:
		return _map
	var noise := FastNoiseLite.new()
	noise.seed = 386
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	# In pixels: a patch of cloud is one to two kilometres wide.
	noise.frequency = 1.0 / 46.0
	noise.fractal_octaves = 4
	noise.fractal_gain = 0.45
	var bytes := noise.get_seamless_image(PIXELS, PIXELS).get_data()
	var count := PackedInt32Array()
	count.resize(256)
	for value in bytes:
		count[value] += 1
	var share := PackedFloat32Array()
	var below := 0
	for value in 256:
		share.append((below + 0.5 * count[value]) / bytes.size())
		below += count[value]
	var even := PackedFloat32Array()
	even.resize(bytes.size())
	for i in bytes.size():
		even[i] = share[bytes[i]]
	_map = Image.create_from_data(PIXELS, PIXELS, false, Image.FORMAT_RF, even.to_byte_array())
	return _map


## How thick the clouds are over [param place] (x, z), 0 to 1, with this [param cover] and as far as they [param drifted].
static func over(place: Vector2, cover: float, drifted: Vector2) -> float:
	if cover <= 0.0:
		return 0.0
	# As the sampler does: between the middles of the pixels.
	var at := (place - drifted) / TILE * PIXELS - Vector2(0.5, 0.5)
	var corner := at.floor()
	var part := at - corner
	var from := Vector2i(corner)
	var thick := lerpf(lerpf(_pixel(from), _pixel(from + Vector2i(1, 0)), part.x),
			lerpf(_pixel(from + Vector2i(0, 1)), _pixel(from + Vector2i(1, 1)), part.x), part.y)
	return clampf((thick - 1.0 + cover * (1.0 + SOFT)) / SOFT, 0.0, 1.0)


## The share of the light from [param to_light] that comes to [param place].
static func light_at(place: Vector3, to_light: Vector3, cover: float, drifted: Vector2) -> float:
	var through := Vector2(place.x, place.z) + Vector2(to_light.x, to_light.z) * (BASE - place.y) / maxf(to_light.y, LOWEST_SUN)
	return lerpf(1.0, LIGHT_LEFT, smoothstep(0.0, DARK_AT, over(through, cover, drifted)))


static func _pixel(at: Vector2i) -> float:
	return map().get_pixel(posmod(at.x, PIXELS), posmod(at.y, PIXELS)).r
