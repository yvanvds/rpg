class_name BvDivider
extends Control
## A brass hairline that fades at both ends, with a brass diamond in the
## middle (design_system/components/Divider). [member plain] leaves out the
## diamond. On a BvParchment it turns ink-brown with a wax-red diamond by
## itself. It separates sections of meaning (stats from flavour), not rows.

## Where the line reaches its full colour, as a fraction of each half
## (bundle.css .bv-divider__line, 20 %).
const FADE := 0.2

## Leaves out the diamond (.bv-divider--plain).
@export var plain := false:
	set(value):
		plain = value
		queue_redraw()


func _init() -> void:
	theme_type_variation = UiTokens.TYPE_DIVIDER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE:
		theme_type_variation = UiTokens.TYPE_DIVIDER_VELLUM if on_parchment() else UiTokens.TYPE_DIVIDER


## Whether the divider sits on a BvParchment.
func on_parchment() -> bool:
	var node := get_parent()
	while node:
		if node is BvParchment:
			return true
		node = node.get_parent()
	return false


func _get_minimum_size() -> Vector2:
	return Vector2(0, ceilf(get_theme_constant(&"gem_size") * sqrt(2.0)))


func _draw() -> void:
	var gem := float(get_theme_constant(&"gem_size"))
	var half := gem * sqrt(2.0) * 0.5
	var mid := Vector2(size.x * 0.5, roundf(size.y * 0.5))
	var gap := 0.0 if plain else half + UiTokens.SPACE_2
	var line := get_theme_color(&"line_color")
	var peak := get_theme_color(&"line_peak_color")
	var clear := line
	clear.a = 0.0
	var reach := maxf(mid.x - gap, 0.0)
	# Left half: clear, then the line colour, then the peak at the gem.
	_hline(0.0, reach * FADE, clear, line, mid.y)
	_hline(reach * FADE, reach, line, peak, mid.y)
	# Right half, mirrored.
	_hline(size.x - reach, size.x - reach * FADE, peak, line, mid.y)
	_hline(size.x - reach * FADE, size.x, line, clear, mid.y)
	if plain:
		return
	var outline := get_theme_color(&"gem_outline_color")
	if outline.a > 0.0:
		var o := half + 1.0
		draw_colored_polygon(PackedVector2Array([mid + Vector2(0, -o), mid + Vector2(o, 0), mid + Vector2(0, o), mid + Vector2(-o, 0)]), outline)
	var points := PackedVector2Array([mid + Vector2(0, -half), mid + Vector2(half, 0), mid + Vector2(0, half), mid + Vector2(-half, 0)])
	var colors := PackedColorArray([get_theme_color(&"gem_light_color"), get_theme_color(&"gem_color"), get_theme_color(&"gem_shade_color"), get_theme_color(&"gem_color")])
	draw_polygon(points, colors)


## A 1 px line from x [param from] to [param to] at [param y], blending
## [param a] into [param b].
func _hline(from: float, to: float, a: Color, b: Color, y: float) -> void:
	if to <= from:
		return
	draw_polygon(PackedVector2Array([Vector2(from, y), Vector2(to, y), Vector2(to, y + 1), Vector2(from, y + 1)]), PackedColorArray([a, b, b, a]))
