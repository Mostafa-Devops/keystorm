class_name Neon
## Drawing helpers for the glowing vector look. Everything in the game is drawn
## with these, so there are no image assets to manage.

static var _font: Font
static var _box: StyleBoxFlat


static func font() -> Font:
	if _font == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["monospace"])
		f.font_weight = 700
		_font = f
	return _font


## Closed polygon outline with a soft glow, optionally filled.
static func poly(ci: CanvasItem, pts: PackedVector2Array, color: Color, width := 2.5, fill := 0.0) -> void:
	if fill > 0.0:
		ci.draw_colored_polygon(pts, Color(color, fill * color.a))
	var loop := pts.duplicate()
	loop.append(pts[0])
	ci.draw_polyline(loop, Color(color, 0.12 * color.a), width * 5.0, true)
	ci.draw_polyline(loop, Color(color, 0.3 * color.a), width * 2.4, true)
	ci.draw_polyline(loop, color, width, true)


static func circle(ci: CanvasItem, center: Vector2, radius: float, color: Color, width := 2.5) -> void:
	ci.draw_arc(center, radius, 0.0, TAU, 64, Color(color, 0.12 * color.a), width * 5.0, true)
	ci.draw_arc(center, radius, 0.0, TAU, 64, Color(color, 0.3 * color.a), width * 2.4, true)
	ci.draw_arc(center, radius, 0.0, TAU, 64, color, width, true)


static func line(ci: CanvasItem, a: Vector2, b: Vector2, color: Color, width := 2.5) -> void:
	ci.draw_line(a, b, Color(color, 0.18 * color.a), width * 4.0, true)
	ci.draw_line(a, b, color, width, true)


static func box(ci: CanvasItem, rect: Rect2, bg: Color, border: Color, border_width := 2, radius := 8) -> void:
	if _box == null:
		_box = StyleBoxFlat.new()
		_box.anti_aliasing = true
	_box.bg_color = bg
	_box.border_color = border
	_box.set_border_width_all(border_width)
	_box.set_corner_radius_all(radius)
	ci.draw_style_box(_box, rect)


static func text_width(s: String, size: int) -> float:
	return font().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## Draws text whose vertical centre sits on pos.y. pos.x is the left edge,
## centre or right edge depending on align. glow > 0 adds a soft outline.
static func text(ci: CanvasItem, pos: Vector2, s: String, size: int, color: Color,
		align := HORIZONTAL_ALIGNMENT_CENTER, glow := 0.0) -> void:
	var f := font()
	var x := pos.x
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		x -= text_width(s, size) * 0.5
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		x -= text_width(s, size)
	var baseline := pos.y + (f.get_ascent(size) - f.get_descent(size)) * 0.5
	if glow > 0.0:
		ci.draw_string_outline(f, Vector2(x, baseline), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size,
				int(size * 0.35), Color(color, 0.35 * glow * color.a))
	ci.draw_string(f, Vector2(x, baseline), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
