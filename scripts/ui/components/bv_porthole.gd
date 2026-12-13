class_name BvPorthole
extends Control
## A portrait in a riveted brass porthole (design_system/components/Dialogue,
## .bv-porthole and .bv-portrait): a round 10 px bezel in the brass frame's
## gradient, with eight rivets, round a dark well that holds the portrait
## (square art, cut to a circle), under a soft gloss. With no
## [member texture] the empty well shows.

## .bv-portrait: 132 px across.
const SIZE := 132
## The eight rivets' top-left corners on the 132 px bezel
## (.bv-porthole::after).
const RIVETS: Array[Vector2] = [
	Vector2(63, 2), Vector2(63, 124), Vector2(2, 63), Vector2(124, 63),
	Vector2(20, 20), Vector2(106, 20), Vector2(20, 106), Vector2(106, 106),
]
## Cuts a TextureRect to the circle that fits it, with a soft edge.
const CIRCLE_SHADER := "shader_type canvas_item;
void fragment() {
	float d = distance(UV, vec2(0.5));
	COLOR.a *= 1.0 - smoothstep(0.5 - fwidth(d), 0.5, d);
}
"

static var _circle: ShaderMaterial

## The portrait: square, a bust on a dark ground.
@export var texture: Texture2D:
	set(value):
		texture = value
		_portrait.texture = value
		_portrait.visible = value != null

var _bezel := TextureRect.new()
var _well := TextureRect.new()
var _portrait := TextureRect.new()
var _gloss := TextureRect.new()
var _rivets := Control.new()


func _init() -> void:
	theme_type_variation = UiTokens.TYPE_PORTHOLE
	custom_minimum_size = Vector2(SIZE, SIZE)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _circle == null:
		var shader := Shader.new()
		shader.code = CIRCLE_SHADER
		_circle = ShaderMaterial.new()
		_circle.shader = shader
	for entry in [[_bezel, "Bezel"], [_well, "Well"], [_portrait, "Portrait"], [_gloss, "Gloss"]]:
		var rect: TextureRect = entry[0]
		rect.name = entry[1]
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		rect.material = _circle
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(rect)
	_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_portrait.visible = false
	_rivets.name = "Rivets"
	_rivets.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rivets.draw.connect(_draw_rivets)
	add_child(_rivets)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_THEME_CHANGED:
			_bezel.texture = get_theme_icon(&"bezel")
			_well.texture = get_theme_icon(&"well")
			_gloss.texture = get_theme_icon(&"gloss")
			_layout()
		NOTIFICATION_RESIZED:
			_layout()


## The circle the portrait shows in, in local coordinates.
func get_window_rect() -> Rect2:
	var side := minf(size.x, size.y)
	var bezel := get_theme_constant(&"bezel") * side / SIZE
	return Rect2(Vector2(bezel, bezel), Vector2(side - 2 * bezel, side - 2 * bezel))


func _layout() -> void:
	var side := minf(size.x, size.y)
	_bezel.position = Vector2.ZERO
	_bezel.size = Vector2(side, side)
	var inner := get_window_rect()
	for rect in [_well, _portrait, _gloss]:
		rect.position = inner.position
		rect.size = inner.size
	_rivets.position = Vector2.ZERO
	_rivets.size = Vector2(side, side)
	_rivets.queue_redraw()
	queue_redraw()


func _draw() -> void:
	var side := minf(size.x, size.y)
	draw_style_box(get_theme_stylebox(&"shadow"), Rect2(Vector2.ZERO, Vector2(side, side)))


func _draw_rivets() -> void:
	var side := minf(size.x, size.y)
	var inner := get_window_rect()
	_rivets.draw_arc(inner.get_center(), inner.size.x / 2.0, 0.0, TAU, 96, get_theme_color(&"line_color"), 1.0, true)
	var scale := side / SIZE
	var rivet := get_theme_constant(&"rivet_size") * scale
	var tex := get_theme_icon(&"rivet")
	for at in RIVETS:
		_rivets.draw_texture_rect(tex, Rect2(at * scale, Vector2(rivet, rivet)), false)
