class_name Enemy
extends Node2D
## A word-carrying enemy that flies toward the ship. Typing its letters fires
## bullets at it; it explodes once the word is finished and every bullet landed.
## The POWERUP kind is a capsule drifting down: typing its word collects it.

signal destroyed(enemy: Enemy)

enum Kind { DRIFTER, RUNNER, CARRIER, MINI, MENU, POWERUP }

const FONT_SIZE := 30
const SKIN_KEYS := ["enemy_drifter", "enemy_runner", "enemy_carrier", "enemy_mini", "enemy_menu"]

var kind: int = Kind.DRIFTER
var word := ""
var typed := 0
var speed := 60.0
var goal := Vector2.ZERO
var color := Palette.CYAN
var radius := 22.0
var reward := 0
var mistakes := 0
var targeted := false
var doomed := false  # word finished, waiting for bullets to land
var dying := false
var pending_hits := 0
var caption := ""  # small hint under the word, used by the start/retry targets
var locked := false  # a NOVA missile is on its way
var power := ""  # for POWERUP capsules: which power-up (see Powers)

# Set by the game: 0.45 while Slow Time runs, 0 while frozen.
static var time_factor := 1.0

var _t := 0.0
var _lock := 0.0  # 0..1 lock-on reticle animation
var _spin := 0.0
var _flash := 0.0
var _wobble := 0.0
var _knock := Vector2.ZERO
var _home := Vector2.ZERO


func _ready() -> void:
	_t = randf() * TAU
	_spin = randf() * TAU
	_home = position
	match kind:
		Kind.DRIFTER:
			color = Palette.CYAN
			radius = 22.0
			_wobble = 26.0
		Kind.RUNNER:
			color = Palette.MAGENTA
			radius = 17.0
		Kind.CARRIER:
			color = Palette.VIOLET
			radius = 38.0
			_wobble = 12.0
		Kind.MINI:
			color = Palette.ORANGE
			radius = 13.0
		Kind.MENU:
			color = Palette.YELLOW
			radius = 30.0
		Kind.POWERUP:
			color = Powers.color(power)
			radius = 22.0
			_wobble = 14.0


func _process(delta: float) -> void:
	_t += delta
	_spin += delta * 0.8
	_flash = maxf(0.0, _flash - delta * 5.0)
	if locked:
		_lock = minf(1.0, _lock + delta * 4.0)
	if kind == Kind.MENU:
		position = _home + Vector2(0.0, sin(_t * 2.0) * 6.0)
	else:
		var dir := (goal - position).normalized()
		var side := Vector2(-dir.y, dir.x) * cos(_t * 1.7) * _wobble
		position += (dir * speed + side + _knock) * delta * time_factor
		_knock = _knock.move_toward(Vector2.ZERO, 700.0 * delta)
	queue_redraw()


func next_char() -> String:
	return word[typed] if typed < word.length() else ""


func can_target() -> bool:
	return not doomed and not dying and position.y > -10.0


func advance() -> void:
	typed += 1
	pending_hits += 1
	if typed >= word.length():
		doomed = true
		targeted = false


func kick(impulse: Vector2) -> void:
	_knock += impulse


func on_bullet_hit(dir: Vector2) -> void:
	if dying:
		return
	pending_hits -= 1
	_flash = 1.0
	if kind != Kind.MENU:
		_knock += dir * (40.0 if kind == Kind.CARRIER else 90.0)
	if doomed and pending_hits <= 0:
		explode()


func explode() -> void:
	if dying:
		return
	dying = true
	destroyed.emit(self)


## Marked by a NOVA missile: can't be typed or hurt the ship any more, and shows
## a lock-on reticle until the missile arrives.
func lock_on() -> void:
	doomed = true
	targeted = false
	locked = true
	_lock = 0.0


func _draw_lock() -> void:
	# Four corner brackets snap in from wide and turned, then pulse.
	var k := 1.0 - pow(1.0 - _lock, 3.0)
	var half := radius * lerpf(2.6, 1.55, k)
	var rot := lerpf(PI / 4.0, 0.0, k)
	var col := Color(Palette.YELLOW, 0.55 + 0.45 * k * (0.75 + 0.25 * sin(_t * 14.0)))
	for corner: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		var c := corner * half
		var arm := half * 0.45
		Neon.line(self, c.rotated(rot), (c - Vector2(corner.x * arm, 0.0)).rotated(rot), col, 2.2)
		Neon.line(self, c.rotated(rot), (c - Vector2(0.0, corner.y * arm)).rotated(rot), col, 2.2)


func _draw() -> void:
	# Frozen enemies turn icy.
	var frost := Color.WHITE if time_factor > 0.0 or kind == Kind.MENU else Color(0.65, 0.9, 1.4)
	if kind == Kind.POWERUP:
		var bob := 1.0 + 0.06 * sin(_t * 5.0)
		draw_circle(Vector2.ZERO, radius * 1.3, Color(color, 0.12 + 0.06 * sin(_t * 5.0)))
		Powers.draw_icon(self, power, Vector2.ZERO, radius * 2.4 * bob)
	elif ArtPack.texture(SKIN_KEYS[kind]) != null:
		var key: String = SKIN_KEYS[kind]
		# Sprites point down; turn them to face the ship. Menu targets stay upright.
		var rot := 0.0 if kind == Kind.MENU else (goal - position).angle() - PI / 2.0
		if ArtPack.texture(key + "_glow") == null:
			draw_circle(Vector2.ZERO, radius * 1.4, Color(color, 0.08))
		var pulse := 0.8 + 0.2 * sin(_t * 3.0) + _flash
		ArtPack.draw_sprite(self, key, Vector2.ZERO, rot, radius * 2.7,
				frost.lerp(Color(2.5, 2.5, 2.5), _flash), pulse)
	else:
		var c := (color * frost).lerp(Color.WHITE, _flash * 0.7)
		Neon.poly(self, _shape(), c, 2.5, 0.12)
		if kind == Kind.CARRIER:
			Neon.circle(self, Vector2.ZERO, radius * 0.45, c, 2.0)
		elif kind == Kind.MENU:
			Neon.circle(self, Vector2.ZERO, radius * 0.4, c, 2.0)
	if locked:
		_draw_lock()
	if not doomed:
		draw_label(self, Vector2(0.0, radius + 10.0))


func _shape() -> PackedVector2Array:
	var pts := PackedVector2Array()
	match kind:
		Kind.RUNNER, Kind.MINI:
			var ang := (goal - position).angle()
			pts.append(Vector2.from_angle(ang) * radius * 1.35)
			pts.append(Vector2.from_angle(ang + 2.5) * radius)
			pts.append(Vector2.from_angle(ang - 2.5) * radius)
		Kind.CARRIER:
			for i in 8:
				pts.append(Vector2.from_angle(_spin * 0.5 + i * TAU / 8.0) * radius)
		Kind.MENU:
			for i in 6:
				pts.append(Vector2.from_angle(_spin * 0.6 + i * TAU / 6.0) * radius)
		_:
			for i in 4:
				pts.append(Vector2.from_angle(_spin + i * TAU / 4.0) * radius)
	return pts


## Draws the word box on a canvas item, its top edge centred on top_center.
func draw_label(ci: CanvasItem, top_center: Vector2) -> void:
	var full_w := Neon.text_width(word, FONT_SIZE)
	var typed_w := Neon.text_width(word.substr(0, typed), FONT_SIZE)
	var h := FONT_SIZE + 14.0
	var rect := Rect2(top_center.x - full_w * 0.5 - 10.0, top_center.y, full_w + 20.0, h)
	var border := Palette.YELLOW if targeted else Color(color, 0.4)
	Neon.box(ci, rect, Palette.PANEL, border, 2 if targeted else 1, 8)
	var cy := rect.position.y + h * 0.5
	var x0 := rect.position.x + 10.0
	if typed > 0:
		Neon.text(ci, Vector2(x0, cy), word.substr(0, typed), FONT_SIZE,
				Color(Palette.DIM, 0.55), HORIZONTAL_ALIGNMENT_LEFT)
	Neon.text(ci, Vector2(x0 + typed_w, cy), word.substr(typed), FONT_SIZE,
			Palette.YELLOW if targeted else Palette.TEXT, HORIZONTAL_ALIGNMENT_LEFT,
			1.0 if targeted else 0.0)
	if caption != "":
		Neon.text(ci, Vector2(top_center.x, rect.end.y + 22.0), caption, 20,
				Color(Palette.TEXT, 0.55 + 0.45 * sin(_t * 3.0)))
