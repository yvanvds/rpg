@tool
class_name BvStyleBox
extends StyleBox
## One Brass & Vellum material (design_system/README.md, "Shape, borders and
## shadows"), drawn the way design_system/components/bundle.css layers it:
## drop shadow, body fill (a gradient, light from above), grain textures,
## inner shadows, bevel lines, border or brass frame, and an optional brass
## diamond (selected list rows).
##
## The theme builder (UiThemeBuilder) fills these properties from the tokens;
## nothing here holds a colour of its own. A colour with zero alpha, or a
## size of zero, turns its layer off.

@export_group("Fill")
## Fill colour at the top (or the left, with [member fill_horizontal]).
@export var fill_top := Color(0, 0, 0, 0)
## Fill colour from [member fill_split] to the bottom (or the right).
@export var fill_bottom := Color(0, 0, 0, 0)
## Where the gradient reaches [member fill_bottom], as a fraction of the box.
@export_range(0.0, 1.0) var fill_split := 1.0
## Runs the gradient left to right instead of top to bottom.
@export var fill_horizontal := false
## Corner radius of the body, border and shadows, in pixels.
@export var corner_radius := 0
## Rounds the bottom corners too. Off for folder tabs, which join the body
## below them.
@export var round_bottom := true
## A radial gradient (bundle.css radial-gradient(circle at …)): colour
## stops from the centre out to the farthest corner. When set, it fills the
## body instead of [member fill_top] and [member fill_bottom].
@export var radial_colors := PackedColorArray()
## Offsets (0 to 1) of [member radial_colors].
@export var radial_offsets := PackedFloat32Array()
## The centre of [member radial_colors], as a fraction of the box.
@export var radial_center := Vector2(0.5, 0.5)

@export_group("Edge")
## Width of a plain border, or of the brass frame when [member frame_colors]
## is set.
@export var border_width := 0
## Colour of a plain border.
@export var border_color := Color(0, 0, 0, 0)
## Brass frame: gradient stops along the 145° diagonal (bundle.css
## --bv-brass-frame). When set, the border is drawn as this gradient.
@export var frame_colors := PackedColorArray()
## Offsets (0 to 1) of [member frame_colors].
@export var frame_offsets := PackedFloat32Array()
## A 1 px line just inside the border.
@export var inner_outline_color := Color(0, 0, 0, 0)
## A highlight along the inside top edge (shadow-bevel).
@export var bevel_top_color := Color(0, 0, 0, 0)
## Height of [member bevel_top_color], in pixels.
@export var bevel_top_width := 1
## A 1 px shade along the inside bottom edge (shadow-bevel).
@export var bevel_bottom_color := Color(0, 0, 0, 0)
## A 1 px line along the outer top edge, over the border.
@export var edge_top_color := Color(0, 0, 0, 0)
## A 1 px line along the outer bottom edge, over the border.
@export var edge_bottom_color := Color(0, 0, 0, 0)
## An outline outside the box (bundle.css outline, or a 0 0 0 1px shadow).
@export var ring_color := Color(0, 0, 0, 0)
## Width of [member ring_color], in pixels; 0 turns it off.
@export var ring_width := 0
## Gap between the box and [member ring_color], in pixels.
@export var ring_offset := 0

@export_group("Inner shadows")
## Shadow falling from the inside top edge (shadow-inset).
@export var inset_color := Color(0, 0, 0, 0)
## How far [member inset_color] reaches down, in pixels.
@export var inset_size := 0
## Shade along every inside edge (the panel vignette).
@export var vignette_color := Color(0, 0, 0, 0)
## How far [member vignette_color] reaches in, in pixels.
@export var vignette_size := 0

@export_group("Drop")
## A hard shade just under the box (the first shadow-drop layer).
@export var lip_color := Color(0, 0, 0, 0)
## Height of [member lip_color], in pixels.
@export var lip_height := 0
## The soft shadow under the box.
@export var shadow_color := Color(0, 0, 0, 0)
## How far the soft shadow is moved down, in pixels.
@export var shadow_offset_y := 0
## Blur of the soft shadow, in pixels.
@export var shadow_blur := 0

@export_group("Texture")
## Fine noise over the fill (bundle.css --bv-grain), tiled.
@export var grain: Texture2D
## Opacity of [member grain].
@export_range(0.0, 1.0) var grain_opacity := 0.0
## Wood grain over the fill (bundle.css --bv-grain-wood), tiled.
@export var grain_wood: Texture2D
## Opacity of [member grain_wood].
@export_range(0.0, 1.0) var grain_wood_opacity := 0.0
## How much one tile of [member grain_wood] is stretched when drawn.
@export var grain_wood_stretch := Vector2.ONE

@export_group("Ornament")
## A brass diamond near the left edge (the selected list row).
@export var diamond_color := Color(0, 0, 0, 0)
## The diamond's 1 px outline.
@export var diamond_outline_color := Color(0, 0, 0, 0)
## Side of the diamond's square before it is turned, in pixels.
@export var diamond_size := 0
## Distance from the box's left edge to the diamond's left corner.
@export var diamond_x := 0
## A second diamond as far from the right edge (menu items).
@export var diamond_mirror := false
## Brass corner brackets (bundle.css .bv-cornered): colour of the top two.
@export var bracket_top_color := Color(0, 0, 0, 0)
## Colour of the bottom two brackets.
@export var bracket_bottom_color := Color(0, 0, 0, 0)
## Length of each bracket arm, in pixels; 0 turns them off.
@export var bracket_length := 0
## Thickness of each bracket arm, in pixels.
@export var bracket_width := 0
## How far outside the box the brackets sit, in pixels.
@export var bracket_outset := 0
## Rivets (bundle.css --bv-rivet) at both ends, vertically centred: the
## radial gradient's colour stops.
@export var rivet_colors := PackedColorArray()
## Offsets (0 to 1) of [member rivet_colors].
@export var rivet_offsets := PackedFloat32Array()
## Diameter of a rivet, in pixels; 0 turns them off.
@export var rivet_size := 0
## Distance from the left and right edges to a rivet, in pixels.
@export var rivet_x := 0

@export_group("Offset")
## Moves everything down (a pressed plate), in pixels.
@export var offset_y := 0

## Segments per side when drawing the frame gradient.
const _FRAME_SEGMENTS := 24
## The CSS angle of the frame gradient.
const _FRAME_ANGLE_DEG := 145.0
## Rings and points per rounded corner of a radial gradient's mesh.
const _RADIAL_RINGS := 12
const _CORNER_POINTS := 8
## Where a rivet's and a radial gradient's highlight sits (35 % 30 %).
const RIVET_CENTER := Vector2(0.35, 0.3)


func _get_draw_rect(rect: Rect2) -> Rect2:
	var grow := maxf(shadow_blur, 0) + maxi(shadow_offset_y, lip_height)
	grow = maxf(grow, maxi(bracket_outset, ring_offset + ring_width))
	return rect.grow(grow + absi(offset_y))


func _draw(ci: RID, rect: Rect2) -> void:
	var box := rect
	box.position.y += offset_y
	if lip_height > 0 and lip_color.a > 0.0:
		_flat(lip_color).draw(ci, Rect2(box.position + Vector2(0, lip_height), box.size))
	if shadow_blur > 0 and shadow_color.a > 0.0:
		var shadow := _flat(Color(0, 0, 0, 0))
		shadow.shadow_color = shadow_color
		shadow.shadow_size = shadow_blur
		shadow.shadow_offset = Vector2(0, shadow_offset_y)
		shadow.draw(ci, box)

	var inner := box.grow(-border_width)
	if radial_colors.size() > 0:
		_flat(radial_colors[radial_colors.size() - 1]).draw(ci, box)
		draw_radial(ci, inner, maxf(corner_radius - border_width, 0), radial_colors, radial_offsets, radial_center, round_bottom)
	elif fill_bottom.a > 0.0 or fill_top.a > 0.0:
		_flat(fill_bottom if fill_split > 0.0 else fill_top).draw(ci, box)
		_draw_gradient(ci, inner)
	if grain_opacity > 0.0 and grain:
		_draw_tiled(ci, inner, grain, Vector2.ONE, grain_opacity)
	if grain_wood_opacity > 0.0 and grain_wood:
		_draw_tiled(ci, inner, grain_wood, grain_wood_stretch, grain_wood_opacity)
	if vignette_size > 0 and vignette_color.a > 0.0:
		for side in 4:
			_draw_edge_fade(ci, inner, side, vignette_size, vignette_color)
	if inset_size > 0 and inset_color.a > 0.0:
		_draw_edge_fade(ci, inner, SIDE_TOP, inset_size, inset_color)
	if bevel_top_color.a > 0.0:
		var top := inner.position + Vector2(0, 1 if edge_top_color.a > 0.0 and border_width == 0 else 0)
		RenderingServer.canvas_item_add_rect(ci, Rect2(top, Vector2(inner.size.x, bevel_top_width)), bevel_top_color)
	if bevel_bottom_color.a > 0.0:
		RenderingServer.canvas_item_add_rect(ci, Rect2(inner.position + Vector2(0, inner.size.y - 1), Vector2(inner.size.x, 1)), bevel_bottom_color)
	if inner_outline_color.a > 0.0:
		var outline := _flat(Color(0, 0, 0, 0))
		outline.draw_center = false
		outline.set_border_width_all(1)
		outline.border_color = inner_outline_color
		outline.draw(ci, inner)

	if border_width > 0:
		if frame_colors.size() > 0:
			_draw_frame(ci, box)
		elif border_color.a > 0.0:
			var border := _flat(Color(0, 0, 0, 0))
			border.draw_center = false
			border.set_border_width_all(border_width)
			border.border_color = border_color
			border.draw(ci, box)

	if edge_top_color.a > 0.0:
		RenderingServer.canvas_item_add_rect(ci, Rect2(box.position, Vector2(box.size.x, 1)), edge_top_color)
	if edge_bottom_color.a > 0.0:
		RenderingServer.canvas_item_add_rect(ci, Rect2(box.position + Vector2(0, box.size.y - 1), Vector2(box.size.x, 1)), edge_bottom_color)

	if diamond_size > 0 and diamond_color.a > 0.0:
		_draw_diamond(ci, box, box.position.x + diamond_x)
		if diamond_mirror:
			_draw_diamond(ci, box, box.end.x - diamond_x - diamond_size * sqrt(2.0))
	if rivet_size > 0 and rivet_colors.size() > 0:
		var y := box.get_center().y - rivet_size * 0.5
		for x in [box.position.x + rivet_x, box.end.x - rivet_x - rivet_size]:
			draw_radial(ci, Rect2(x, y, rivet_size, rivet_size), rivet_size * 0.5, rivet_colors, rivet_offsets, RIVET_CENTER)
	if bracket_length > 0 and bracket_width > 0:
		_draw_brackets(ci, box.grow(bracket_outset))
	if ring_width > 0 and ring_color.a > 0.0:
		var ring := _flat(Color(0, 0, 0, 0))
		ring.draw_center = false
		ring.set_border_width_all(ring_width)
		ring.border_color = ring_color
		ring.set_expand_margin_all(ring_offset + ring_width)
		ring.set_corner_radius_all(corner_radius + ring_offset if corner_radius > 0 else 0)
		ring.anti_aliasing = corner_radius > 0
		ring.draw(ci, box)


## A rounded StyleBoxFlat of this box's radius, filled with [param color].
func _flat(color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(corner_radius)
	if not round_bottom:
		sb.corner_radius_bottom_left = 0
		sb.corner_radius_bottom_right = 0
	sb.anti_aliasing = corner_radius > 0
	return sb


func _draw_gradient(ci: RID, r: Rect2) -> void:
	if fill_top == fill_bottom or r.size.x <= 0 or r.size.y <= 0:
		return
	if fill_horizontal:
		var mid_x := r.position.x + r.size.x * fill_split
		_quad(ci, r.position, Vector2(mid_x, r.end.y), fill_top, fill_bottom, true)
	else:
		var mid_y := r.position.y + r.size.y * fill_split
		_quad(ci, r.position, Vector2(r.end.x, mid_y), fill_top, fill_bottom, false)


## A rectangle from [param a] to [param b], [param from] on the top (left)
## edge blending to [param to] on the bottom (right) edge.
func _quad(ci: RID, a: Vector2, b: Vector2, from: Color, to: Color, horizontal: bool) -> void:
	var points := PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)])
	var colors := PackedColorArray([from, to, to, from]) if horizontal else PackedColorArray([from, from, to, to])
	RenderingServer.canvas_item_add_polygon(ci, points, colors)


func _draw_tiled(ci: RID, r: Rect2, texture: Texture2D, stretch: Vector2, opacity: float) -> void:
	var tex_size := texture.get_size()
	if tex_size.x <= 0 or tex_size.y <= 0:
		return
	var tile := tex_size * stretch
	var modulate := Color(1, 1, 1, opacity)
	var y := r.position.y
	while y < r.end.y:
		var h := minf(tile.y, r.end.y - y)
		var x := r.position.x
		while x < r.end.x:
			var w := minf(tile.x, r.end.x - x)
			var src := Rect2(Vector2.ZERO, Vector2(w, h) / stretch)
			RenderingServer.canvas_item_add_texture_rect_region(ci, Rect2(x, y, w, h), texture.get_rid(), src, modulate)
			x += tile.x
		y += tile.y


## A shade on the inside of [param side] fading out over [param size] pixels.
func _draw_edge_fade(ci: RID, r: Rect2, side: int, size: int, color: Color) -> void:
	var clear := Color(color, 0.0)
	var s := minf(size, minf(r.size.x, r.size.y) * 0.5)
	match side:
		SIDE_TOP:
			_quad(ci, r.position, Vector2(r.end.x, r.position.y + s), color, clear, false)
		SIDE_BOTTOM:
			_quad(ci, Vector2(r.position.x, r.end.y - s), r.end, clear, color, false)
		SIDE_LEFT:
			_quad(ci, r.position, Vector2(r.position.x + s, r.end.y), color, clear, true)
		SIDE_RIGHT:
			_quad(ci, Vector2(r.end.x - s, r.position.y), r.end, clear, color, true)


## The brass frame: the border ring, coloured by the 145° gradient.
func _draw_frame(ci: RID, r: Rect2) -> void:
	var w := float(border_width)
	var strips: Array[Rect2] = [
		Rect2(r.position, Vector2(r.size.x, w)),
		Rect2(Vector2(r.position.x, r.end.y - w), Vector2(r.size.x, w)),
		Rect2(Vector2(r.position.x, r.position.y + w), Vector2(w, r.size.y - 2 * w)),
		Rect2(Vector2(r.end.x - w, r.position.y + w), Vector2(w, r.size.y - 2 * w)),
	]
	for strip in strips:
		var along_x := strip.size.x >= strip.size.y
		for i in _FRAME_SEGMENTS:
			var t0 := float(i) / _FRAME_SEGMENTS
			var t1 := float(i + 1) / _FRAME_SEGMENTS
			var a := strip.position + (Vector2(strip.size.x * t0, 0) if along_x else Vector2(0, strip.size.y * t0))
			var b := strip.position + (Vector2(strip.size.x * t1, strip.size.y) if along_x else Vector2(strip.size.x, strip.size.y * t1))
			var points := PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)])
			var colors := PackedColorArray()
			for p in points:
				colors.append(_frame_color_at(p, r))
			RenderingServer.canvas_item_add_polygon(ci, points, colors)


## The frame gradient's colour at [param p], as CSS lays a 145° gradient
## over [param r].
func _frame_color_at(p: Vector2, r: Rect2) -> Color:
	var angle := deg_to_rad(_FRAME_ANGLE_DEG)
	var dir := Vector2(sin(angle), -cos(angle))
	var half := absf(r.size.x * dir.x) * 0.5 + absf(r.size.y * dir.y) * 0.5
	var t := clampf(((p - r.get_center()).dot(dir) / maxf(half, 0.001)) * 0.5 + 0.5, 0.0, 1.0)
	return gradient_color(frame_colors, frame_offsets, t)


## The four corner brackets just outside the box, [param r].
func _draw_brackets(ci: RID, r: Rect2) -> void:
	var l := float(bracket_length)
	var w := float(bracket_width)
	for corner in [[r.position, bracket_top_color, 1, 1], [Vector2(r.end.x, r.position.y), bracket_top_color, -1, 1], [Vector2(r.position.x, r.end.y), bracket_bottom_color, 1, -1], [r.end, bracket_bottom_color, -1, -1]]:
		var p: Vector2 = corner[0]
		var col: Color = corner[1]
		var sx: int = corner[2]
		var sy: int = corner[3]
		if col.a <= 0.0:
			continue
		RenderingServer.canvas_item_add_rect(ci, Rect2(p, Vector2(l * sx, w * sy)).abs(), col)
		RenderingServer.canvas_item_add_rect(ci, Rect2(p, Vector2(w * sx, l * sy)).abs(), col)


func _draw_diamond(ci: RID, r: Rect2, left: float) -> void:
	var half := diamond_size * sqrt(2.0) * 0.5
	var c := Vector2(left + half, r.get_center().y)
	if diamond_outline_color.a > 0.0:
		var o := half + 1.0
		RenderingServer.canvas_item_add_polygon(ci, PackedVector2Array([c + Vector2(0, -o), c + Vector2(o, 0), c + Vector2(0, o), c + Vector2(-o, 0)]), PackedColorArray([diamond_outline_color]))
	RenderingServer.canvas_item_add_polygon(ci, PackedVector2Array([c + Vector2(0, -half), c + Vector2(half, 0), c + Vector2(0, half), c + Vector2(-half, 0)]), PackedColorArray([diamond_color]))


## Fills [param r], rounded by [param radius], with a radial gradient:
## [param colors] at [param offsets] from [param center] (a fraction of
## [param r]) out to the farthest corner, as CSS draws
## radial-gradient(circle at …). It is a mesh of rings, so the colours blend
## smoothly at any size.
static func draw_radial(ci: RID, r: Rect2, radius: float, colors: PackedColorArray, offsets: PackedFloat32Array, center := Vector2(0.5, 0.5), rounded_bottom := true) -> void:
	if r.size.x <= 0 or r.size.y <= 0 or colors.is_empty():
		return
	var outline := rounded_outline(r, radius, rounded_bottom)
	var mid := r.get_center()
	var focus := r.position + r.size * center
	var far := 0.0
	for corner in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
		far = maxf(far, focus.distance_to(corner))
	var n := outline.size()
	var points := PackedVector2Array()
	var vertex_colors := PackedColorArray()
	for ring in _RADIAL_RINGS + 1:
		var s := float(ring) / _RADIAL_RINGS
		for i in n:
			var p := mid + (outline[i] - mid) * s
			points.append(p)
			vertex_colors.append(gradient_color(colors, offsets, focus.distance_to(p) / maxf(far, 0.001)))
	var indices := PackedInt32Array()
	for ring in _RADIAL_RINGS:
		for i in n:
			var a := ring * n + i
			var b := ring * n + (i + 1) % n
			var c := a + n
			var d := b + n
			if ring > 0:
				indices.append_array([a, b, d])
			indices.append_array([a, d, c])
	RenderingServer.canvas_item_add_triangle_array(ci, indices, points, vertex_colors)


## The outline of [param r] with corners rounded by [param radius]
## (clamped to half the shorter side), clockwise from the top-left.
static func rounded_outline(r: Rect2, radius: float, rounded_bottom := true) -> PackedVector2Array:
	var rad := minf(radius, minf(r.size.x, r.size.y) * 0.5)
	var points := PackedVector2Array()
	var corners := [
		[r.position + Vector2(rad, rad), 180.0, rad],
		[Vector2(r.end.x - rad, r.position.y + rad), 270.0, rad],
		[r.end - Vector2(rad, rad), 0.0, rad if rounded_bottom else 0.0],
		[Vector2(r.position.x + rad, r.end.y - rad), 90.0, rad if rounded_bottom else 0.0],
	]
	for corner in corners:
		var corner_rad: float = corner[2]
		var centre: Vector2 = corner[0]
		if corner_rad < 0.5:
			# A square corner: the box's own corner.
			var start: float = corner[1]
			var dir := Vector2.from_angle(deg_to_rad(start + 45.0)) * sqrt(2.0) * rad
			points.append(centre + dir)
			continue
		for i in _CORNER_POINTS + 1:
			var angle := deg_to_rad(float(corner[1]) + 90.0 * i / _CORNER_POINTS)
			points.append(centre + Vector2.from_angle(angle) * corner_rad)
	return points


## The colour at [param t] of a gradient with [param colors] at
## [param offsets].
static func gradient_color(colors: PackedColorArray, offsets: PackedFloat32Array, t: float) -> Color:
	if colors.is_empty():
		return Color(0, 0, 0, 0)
	if t <= offsets[0]:
		return colors[0]
	for i in range(1, colors.size()):
		if t <= offsets[i]:
			var span := offsets[i] - offsets[i - 1]
			return colors[i - 1].lerp(colors[i], (t - offsets[i - 1]) / span if span > 0.0 else 1.0)
	return colors[colors.size() - 1]
