class_name TouchKeyboard
extends Node2D
## In-game keyboard drawn at the bottom of the screen. Taps go to the nearest
## key (forgiving for thumbs) and support multi-touch. Physical key presses are
## mirrored here via flash().

signal letter(ch: String)
signal nova

const ROWS := ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
const GAP := 7.0
const MARGIN := 8.0
const KEY_H := 82.0
const NOVA_H := 62.0
const BOTTOM_PAD := 22.0
const FLASH_TIME := 0.22

var top := 0.0
var hint := ""  # next letter of the locked word, highlighted
var nova_charges := 0
var nova_max := 3
var nova_progress := 0.0  # 0..1 toward the next charge
var nova_enabled := false
var active := true  # off while a menu is open, so taps go to the menu

var _keys := {}  # letter -> Rect2
var _nova_rect := Rect2()
var _flash := {}  # letter or "nova" -> [time_left, color]
var _key_w := 60.0
var _view := Vector2(720, 1280)
var _t := 0.0


## Lays the keys out for the given viewport size and returns the keyboard's top y.
func layout(view: Vector2) -> float:
	_view = view
	_key_w = (view.x - MARGIN * 2.0 - GAP * 9.0) / 10.0
	top = view.y - (GAP * 2.0 + (KEY_H + GAP) * 3.0 + NOVA_H + BOTTOM_PAD)
	_keys.clear()
	var y := top + GAP * 2.0
	for row: String in ROWS:
		var row_w := row.length() * _key_w + (row.length() - 1) * GAP
		var x := (view.x - row_w) * 0.5
		for ch in row:
			_keys[ch] = Rect2(x, y, _key_w, KEY_H)
			x += _key_w + GAP
		y += KEY_H + GAP
	var nova_w := _key_w * 5.0 + GAP * 4.0
	_nova_rect = Rect2((view.x - nova_w) * 0.5, y, nova_w, NOVA_H)
	queue_redraw()
	return top


func flash(key: String, color: Color) -> void:
	_flash[key] = [FLASH_TIME, color]


func _input(event: InputEvent) -> void:
	if not active:
		return
	var touch := event as InputEventScreenTouch
	if touch == null or not touch.pressed or touch.position.y < top:
		return
	get_viewport().set_input_as_handled()
	if _nova_rect.grow(GAP).has_point(touch.position):
		nova.emit()
		return
	var best := ""
	var best_d := INF
	for ch: String in _keys:
		var d := (_keys[ch] as Rect2).get_center().distance_to(touch.position)
		if d < best_d:
			best_d = d
			best = ch
	if best != "" and best_d < _key_w * 1.1:
		letter.emit(best)


func _process(delta: float) -> void:
	_t += delta
	for k: String in _flash.keys():
		_flash[k][0] -= delta
		if _flash[k][0] <= 0.0:
			_flash.erase(k)
	queue_redraw()


func _draw() -> void:
	if _keys.is_empty():
		return
	draw_rect(Rect2(0.0, top, _view.x, _view.y - top), Color(0.015, 0.02, 0.05, 0.96))
	Neon.line(self, Vector2(0.0, top), Vector2(_view.x, top), Color(Palette.CYAN, 0.5), 2.0)

	var pulse := 0.5 + 0.5 * sin(_t * 8.0)
	for ch: String in _keys:
		var rect: Rect2 = _keys[ch]
		var bg := Palette.KEY
		var border := Color(Palette.CYAN, 0.25)
		var text_col := Palette.TEXT
		if ch == hint:
			border = Color(Palette.YELLOW, 0.5 + 0.4 * pulse)
			text_col = Palette.YELLOW
		if _flash.has(ch):
			var k: float = _flash[ch][0] / FLASH_TIME
			var fc: Color = _flash[ch][1]
			bg = bg.lerp(fc, 0.5 * k)
			border = border.lerp(fc, k)
		Neon.box(self, rect, bg, border, 2, 10)
		Neon.text(self, rect.get_center(), ch.to_upper(), 30, text_col)

	_draw_nova_key(pulse)


func _draw_nova_key(pulse: float) -> void:
	var charged := nova_enabled and nova_charges > 0
	var bg := Palette.KEY
	var border := Color(Palette.YELLOW, 0.35 + 0.5 * pulse) if charged else Color(Palette.DIM, 0.3)
	if _flash.has("nova"):
		var k: float = _flash["nova"][0] / FLASH_TIME
		bg = bg.lerp(Palette.YELLOW, 0.5 * k)
	Neon.box(self, _nova_rect, bg, border, 2, 12)

	# progress toward the next charge, along the bottom edge
	if nova_charges < nova_max:
		var bar := Rect2(_nova_rect.position + Vector2(12.0, _nova_rect.size.y - 9.0),
				Vector2((_nova_rect.size.x - 24.0) * nova_progress, 3.0))
		draw_rect(bar, Color(Palette.YELLOW, 0.6))

	var c := _nova_rect.get_center()
	Neon.text(self, c + Vector2(-30.0, -2.0), "NOVA", 26,
			Palette.YELLOW if charged else Palette.DIM, HORIZONTAL_ALIGNMENT_CENTER, 0.8 if charged else 0.0)
	for i in nova_max:
		var p := c + Vector2(44.0 + i * 22.0, -2.0)
		var diamond := PackedVector2Array([p + Vector2(0, -8), p + Vector2(7, 0), p + Vector2(0, 8), p + Vector2(-7, 0)])
		if i < nova_charges:
			Neon.poly(self, diamond, Palette.YELLOW, 2.0, 0.8)
		else:
			Neon.poly(self, diamond, Color(Palette.DIM, 0.5), 1.5)
