class_name Ship
extends Node2D
## The player's ship. It only turns to aim. Shields are a soft energy bubble
## (cyan -> yellow -> flickering red as they run out) that flares and ripples
## when hit, with pips underneath counting what's left.

const HIT_RADIUS := 40.0
const BUBBLE_RADIUS := 64.0

static var _bubble_tex: GradientTexture2D

var shields := 3
var max_shields := 3
var overshield := 0  # extra hits the gold overshield absorbs (power-up)
var alive := true

var _heal := 0.0
var _block := 0.0

var _aim := 0.0  # radians, 0 = pointing straight up
var _aim_goal := 0.0
var _recoil := 0.0
var _hurt := 0.0
var _ripple := 1.0  # 0..1 across a hit ripple; 1 = none
var _t := 0.0


## Soft radial texture, faint in the middle and brightest just inside the edge.
static func _bubble() -> GradientTexture2D:
	if _bubble_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.72, 0.9, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0.04), Color(1, 1, 1, 0.14), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0.0)])
		var tex := GradientTexture2D.new()
		tex.gradient = g
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 128
		tex.height = 128
		_bubble_tex = tex
	return _bubble_tex


func aim_at(world_pos: Vector2) -> void:
	_aim_goal = (world_pos - global_position).angle() + PI / 2.0
	_recoil = 7.0


func hurt() -> void:
	_hurt = 1.0
	_ripple = 0.0


func heal() -> void:
	_heal = 1.0


## The overshield took a hit instead of the shields.
func block() -> void:
	_block = 1.0


func face_up() -> void:
	_aim_goal = 0.0


func _process(delta: float) -> void:
	_t += delta
	_aim = lerp_angle(_aim, _aim_goal, minf(1.0, delta * 18.0))
	_recoil = move_toward(_recoil, 0.0, delta * 60.0)
	_hurt = maxf(0.0, _hurt - delta * 2.5)
	_ripple = minf(1.0, _ripple + delta * 2.2)
	_heal = maxf(0.0, _heal - delta * 2.0)
	_block = maxf(0.0, _block - delta * 3.0)
	queue_redraw()


func _draw() -> void:
	if not alive:
		return
	var c := Palette.CYAN.lerp(Palette.RED, _hurt)
	var fwd := Vector2.from_angle(_aim - PI / 2.0)
	var right := Vector2(-fwd.y, fwd.x)
	var base := -fwd * _recoil
	var body := PackedVector2Array([
		base + fwd * 34.0,
		base + right * 22.0 - fwd * 18.0,
		base - fwd * 8.0,
		base - right * 22.0 - fwd * 18.0,
	])
	var flame := 12.0 + sin(_t * 40.0) * 4.0
	var tint := Color.WHITE.lerp(Palette.RED, _hurt)
	if ArtPack.texture("ship_glow") != null:
		# The rendered glow already has engine flames; flicker it instead.
		ArtPack.draw_sprite(self, "ship", base, _aim, 84.0, tint, 0.85 + 0.15 * sin(_t * 40.0))
	elif ArtPack.texture("ship") != null:
		Neon.line(self, base - fwd * 24.0, base - fwd * (24.0 + flame), Palette.ORANGE, 4.0)
		ArtPack.draw_sprite(self, "ship", base, _aim, 84.0, tint)
	else:
		Neon.line(self, base - fwd * 10.0, base - fwd * (10.0 + flame), Palette.ORANGE, 3.0)
		Neon.poly(self, body, c, 2.5, 0.18)

	_draw_shield()


func _draw_shield() -> void:
	var col := Palette.CYAN
	if shields == 2:
		col = Palette.CYAN.lerp(Palette.YELLOW, 0.6)
	elif shields <= 1:
		col = Palette.RED
	var alpha := 0.55 + 0.1 * sin(_t * 2.4)
	if shields <= 1:
		alpha *= 0.55 + 0.45 * float(sin(_t * 18.0) > -0.3)  # weak shield flickers
	if shields > 0 or _hurt > 0.0:
		var r := BUBBLE_RADIUS * (1.0 + _hurt * 0.12)
		draw_texture_rect(_bubble(), Rect2(-r, -r, r * 2.0, r * 2.0), false,
				Color(col.lerp(Color.WHITE, _hurt * 0.7), minf(1.0, alpha + _hurt)))
	if _ripple < 1.0:
		var rr := BUBBLE_RADIUS * (1.0 + _ripple * 0.9)
		draw_texture_rect(_bubble(), Rect2(-rr, -rr, rr * 2.0, rr * 2.0), false,
				Color(Palette.RED.lerp(Color.WHITE, 0.3), (1.0 - _ripple) * 0.8))
	if _heal > 0.0:
		var hr := BUBBLE_RADIUS * (1.0 + (1.0 - _heal) * 0.4)
		draw_texture_rect(_bubble(), Rect2(-hr, -hr, hr * 2.0, hr * 2.0), false, Color(Palette.GREEN, _heal))
	if overshield > 0 or _block > 0.0:
		# A second, golden layer outside the normal shield.
		var gr := BUBBLE_RADIUS * (1.22 + 0.1 * _block)
		var gold := Color(1.0, 0.82, 0.3)
		draw_texture_rect(_bubble(), Rect2(-gr, -gr, gr * 2.0, gr * 2.0), false,
				Color(gold.lerp(Color.WHITE, _block * 0.6), minf(1.0, 0.7 + 0.15 * sin(_t * 4.0) + _block)))
	# shield pips under the ship
	for i in max_shields:
		var p := Vector2((i - (max_shields - 1) * 0.5) * 16.0, BUBBLE_RADIUS - 2.0)
		var pip := PackedVector2Array([p + Vector2(0, -5), p + Vector2(5, 0), p + Vector2(0, 5), p + Vector2(-5, 0)])
		if i < shields:
			Neon.poly(self, pip, col, 1.5, 0.9)
		else:
			Neon.poly(self, pip, Color(Palette.DIM, 0.4), 1.2)
