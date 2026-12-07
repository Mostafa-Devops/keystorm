class_name Effects
extends Node2D
## Lightweight particle layer: spark bursts, expanding rings and score pop-ups,
## all drawn from one node, plus the art pack's explosion flipbook (if it has
## one) on an additive child layer.

const EXPLOSION_FRAMES := 16
const EXPLOSION_COLUMNS := 4

var _sparks: Array = []
var _rings: Array = []
var _popups: Array = []
var _booms: Array = []
var _boom_layer: Node2D


func _ready() -> void:
	_boom_layer = Node2D.new()
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_boom_layer.material = additive
	add_child(_boom_layer)
	_boom_layer.draw.connect(_draw_booms)


## Plays the rendered explosion, tinted to color, size px across. Returns false
## (and does nothing) when the current art pack has no explosion.
func explosion(pos: Vector2, color: Color, size: float, duration := 0.55) -> bool:
	if ArtPack.texture("explosion") == null:
		return false
	_booms.append({p = pos, color = color.lerp(Color.WHITE, 0.35), size = size, t = 0.0, d = duration})
	return true


func burst(pos: Vector2, color: Color, count := 22, power := 420.0) -> void:
	for i in count:
		var life := randf_range(0.35, 0.8)
		var vel := Vector2.from_angle(randf() * TAU) * randf_range(power * 0.3, power)
		_sparks.append({p = pos, v = vel, life = life, max = life, color = color})


func ring(pos: Vector2, color: Color, max_radius := 90.0, duration := 0.45, width := 4.0) -> void:
	_rings.append({p = pos, r = max_radius, life = duration, max = duration, color = color, w = width})


func popup(pos: Vector2, text: String, color: Color) -> void:
	_popups.append({p = pos, text = text, life = 0.9, max = 0.9, color = color})


func _process(delta: float) -> void:
	var drag := 1.0 - minf(1.0, delta * 3.0)
	for s: Dictionary in _sparks:
		s.life -= delta
		s.p += s.v * delta
		s.v *= drag
	for r: Dictionary in _rings:
		r.life -= delta
	for t: Dictionary in _popups:
		t.life -= delta
	for b: Dictionary in _booms:
		b.t += delta
	_sparks = _sparks.filter(func(s: Dictionary) -> bool: return s.life > 0.0)
	_rings = _rings.filter(func(r: Dictionary) -> bool: return r.life > 0.0)
	_popups = _popups.filter(func(t: Dictionary) -> bool: return t.life > 0.0)
	_booms = _booms.filter(func(b: Dictionary) -> bool: return b.t < b.d)
	queue_redraw()
	_boom_layer.queue_redraw()


func _draw_booms() -> void:
	var tex := ArtPack.texture("explosion")
	if tex == null:
		return
	var cell := tex.get_width() / float(EXPLOSION_COLUMNS)
	for b: Dictionary in _booms:
		var f := mini(floori(b.t / b.d * EXPLOSION_FRAMES), EXPLOSION_FRAMES - 1)
		var src := Rect2((f % EXPLOSION_COLUMNS) * cell, floori(f / float(EXPLOSION_COLUMNS)) * cell, cell, cell)
		var size := Vector2(b.size, b.size)
		_boom_layer.draw_texture_rect_region(tex, Rect2(b.p - size * 0.5, size), src, b.color)


func _draw() -> void:
	for s: Dictionary in _sparks:
		var k: float = s.life / s.max
		var p: Vector2 = s.p
		var v: Vector2 = s.v
		var tail := v * 0.035
		if tail.length() < 3.0:
			tail = v.normalized() * 3.0
		draw_line(p, p - tail, Color(s.color, k), 2.5, true)
	for r: Dictionary in _rings:
		var k: float = 1.0 - r.life / r.max
		var rad: float = r.r * (1.0 - pow(1.0 - k, 3.0))
		Neon.circle(self, r.p, rad, Color(r.color, 1.0 - k), r.w * (1.0 - k * 0.5))
	for t: Dictionary in _popups:
		var k: float = t.life / t.max
		var pos: Vector2 = t.p + Vector2(0.0, -(1.0 - k) * 40.0)
		Neon.text(self, pos, t.text, 26, Color(t.color, k), HORIZONTAL_ALIGNMENT_CENTER, k)
