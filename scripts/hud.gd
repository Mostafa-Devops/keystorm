class_name Hud
extends Node2D
## Score bar, wave banners, title screen, game-over panel, and the power-up
## slots on the left side (tap one to use it).

const SLOT := 64.0
const SLOT_GAP := 12.0

static var _vignette: GradientTexture2D

var game: Game

var _view := Vector2(720, 1280)
var _play_h := 900.0
var _banner := ""
var _banner_sub := ""
var _banner_t := 0.0
var _banner_len := 1.0
var _slot_flash := {}  # power -> 0..1
var _t := 0.0


func layout(view: Vector2, play_bottom: float) -> void:
	_view = view
	_play_h = play_bottom


func banner(text: String, sub := "", duration := 1.8) -> void:
	_banner = text
	_banner_sub = sub
	_banner_t = duration
	_banner_len = duration


func clear_banner() -> void:
	_banner_t = 0.0


func flash_slot(power: String) -> void:
	_slot_flash[power] = 1.0


func _slot_rect(i: int) -> Rect2:
	return Rect2(10.0, _play_h * 0.3 + i * (SLOT + SLOT_GAP), SLOT, SLOT)


func _input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if touch == null or not touch.pressed or game == null:
		return
	if game.state != Game.State.PLAYING or game._menus.is_open():
		return
	for i in Powers.ORDER.size():
		if _slot_rect(i).grow(6.0).has_point(touch.position):
			get_viewport().set_input_as_handled()
			game.use_power(Powers.ORDER[i])
			return


func _process(delta: float) -> void:
	_t += delta
	_banner_t = maxf(0.0, _banner_t - delta)
	for power: String in _slot_flash.keys():
		_slot_flash[power] = maxf(0.0, _slot_flash[power] - delta * 3.0)
	queue_redraw()


func _draw() -> void:
	if game == null:
		return
	match game.state:
		Game.State.TITLE:
			_draw_title()
		Game.State.PLAYING:
			_draw_time_tint()
			_draw_bar()
			_draw_powers()
		Game.State.GAME_OVER:
			_draw_bar()
			_draw_game_over()
	var flash := game.warp_flash()
	if flash > 0.0:
		# Covers the jump into the next galaxy (the keyboard stays visible).
		var tint: Color = Galaxies.at(game.portal_galaxy()).grid
		draw_rect(Rect2(0.0, 0.0, _view.x, _play_h), Color(Color.WHITE.lerp(tint, 0.35), flash * 0.92))
	_draw_banner()


func _draw_powers() -> void:
	for i in Powers.ORDER.size():
		var power: String = Powers.ORDER[i]
		var rect := _slot_rect(i)
		var count := game.power_count(power)
		var left := game.power_left(power)
		var col := Powers.color(power)
		var flash: float = _slot_flash.get(power, 0.0)
		var border := Color(col, 0.85) if count > 0 else Color(Palette.DIM, 0.35)
		if left > 0.0:
			border = Color(col, 0.7 + 0.3 * sin(_t * 8.0))
		Neon.box(self, rect, Color(Palette.PANEL, 0.72), border.lerp(Color.WHITE, flash), 2, 12)
		if left > 0.0:
			# Running: the remaining time drains from the top.
			var inner := rect.grow(-3.0)
			var h := inner.size.y * left
			draw_rect(Rect2(inner.position.x, inner.end.y - h, inner.size.x, h), Color(col, 0.25))
		var lit := count > 0 or left > 0.0
		Powers.draw_icon(self, power, rect.get_center(), SLOT * 0.78 * (1.0 + 0.15 * flash), 1.0 if lit else 0.28)
		if count > 1:
			var badge := rect.end - Vector2(9.0, 9.0)
			draw_circle(badge, 10.0, Color(col, 0.9))
			Neon.text(self, badge, str(count), 15, Palette.BG)
		Neon.text(self, rect.position + Vector2(9.0, 10.0), str(i + 1), 13, Color(Palette.DIM, 0.8),
				HORIZONTAL_ALIGNMENT_CENTER)


## Slow Time tints the screen edges violet; Freeze tints them icy blue.
func _draw_time_tint() -> void:
	var freeze := game.power_left("freeze")
	var slow := game.power_left("slow")
	var tint := Color(0, 0, 0, 0)
	if freeze > 0.0:
		tint = Color(Powers.color("freeze"), 0.3 * minf(1.0, freeze * 4.0))
	elif slow > 0.0:
		tint = Color(Powers.color("slow"), 0.28 * minf(1.0, slow * 4.0))
	if tint.a <= 0.0:
		return
	if _vignette == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.68, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0), Color(1, 1, 1, 1)])
		_vignette = GradientTexture2D.new()
		_vignette.gradient = g
		_vignette.fill = GradientTexture2D.FILL_RADIAL
		_vignette.fill_from = Vector2(0.5, 0.5)
		_vignette.fill_to = Vector2(1.0, 0.5)
	draw_texture_rect(_vignette, Rect2(0.0, 0.0, _view.x, _play_h), false, tint)


func _draw_title() -> void:
	var cx := _view.x * 0.5
	var y := _play_h * 0.2
	Neon.text(self, Vector2(cx, y), "KEYSTORM", 76, Palette.CYAN, HORIZONTAL_ALIGNMENT_CENTER, 1.0)
	Neon.text(self, Vector2(cx, y + 64.0), "TYPE THE WORDS. SAVE THE SHIP.", 20, Palette.DIM)
	if game.pilot != "":
		Neon.text(self, Vector2(cx, _play_h * 0.68), "WELCOME, %s" % game.pilot, 24, Palette.CYAN)
	else:
		Neon.text(self, Vector2(cx, _play_h * 0.68), "PLAYING AS GUEST", 22, Palette.DIM)
	if game.best > 0:
		Neon.text(self, Vector2(cx, _play_h * 0.68 + 38.0), "BEST  %d" % game.best, 24, Palette.YELLOW)


func _draw_bar() -> void:
	var y := 34.0
	var cx := _view.x * 0.5
	# Room for the corner button: pause while playing, the wider TITLE after a game over.
	var right := _view.x - (150.0 if game.state == Game.State.GAME_OVER else 104.0)
	Neon.text(self, Vector2(22.0, y), "SCORE", 16, Palette.DIM, HORIZONTAL_ALIGNMENT_LEFT)
	Neon.text(self, Vector2(22.0, y + 30.0), str(game.score), 32, Palette.TEXT, HORIZONTAL_ALIGNMENT_LEFT, 0.6)
	Neon.text(self, Vector2(cx, y), "WAVE", 16, Palette.DIM)
	Neon.text(self, Vector2(cx, y + 30.0), str(game.wave), 32, Palette.TEXT, HORIZONTAL_ALIGNMENT_CENTER, 0.6)
	Neon.text(self, Vector2(right, y), "WPM", 16, Palette.DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	Neon.text(self, Vector2(right, y + 30.0), str(game.wpm()), 32, Palette.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, 0.6)
	if game.combo >= 2 and game.state == Game.State.PLAYING:
		var label := "COMBO %d   x%d" % [game.combo, game.multiplier()]
		Neon.text(self, Vector2(cx, y + 74.0), label, 20, Palette.MAGENTA, HORIZONTAL_ALIGNMENT_CENTER, 0.8)


func _draw_game_over() -> void:
	var cx := _view.x * 0.5
	var panel := Rect2(cx - 250.0, _play_h * 0.16, 500.0, 360.0)
	Neon.box(self, panel, Palette.PANEL, Color(Palette.RED, 0.5), 2, 16)
	var y := panel.position.y + 50.0
	Neon.text(self, Vector2(cx, y), "SHIP DESTROYED", 40, Palette.RED, HORIZONTAL_ALIGNMENT_CENTER, 1.0)
	y += 64.0
	var rows := [
		["SCORE", str(game.score)],
		["WAVE", str(game.wave)],
		["WPM", str(game.wpm())],
		["ACCURACY", "%d%%" % game.accuracy()],
		["BEST COMBO", str(game.best_combo)],
	]
	for row: Array in rows:
		Neon.text(self, Vector2(panel.position.x + 50.0, y), row[0], 22, Palette.DIM, HORIZONTAL_ALIGNMENT_LEFT)
		Neon.text(self, Vector2(panel.end.x - 50.0, y), row[1], 26, Palette.TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
		y += 42.0
	var below := panel.end.y + 34.0
	if game.new_best:
		Neon.text(self, Vector2(cx, below), "NEW BEST!", 28, Palette.YELLOW, HORIZONTAL_ALIGNMENT_CENTER, 1.0)
	elif game.best > 0:
		Neon.text(self, Vector2(cx, below), "BEST  %d" % game.best, 22, Palette.DIM)
	if game.pilot == "":
		Neon.text(self, Vector2(cx, below + 36.0), "GUEST SCORES AREN'T SAVED", 18, Palette.DIM)


func _draw_banner() -> void:
	if _banner_t <= 0.0:
		return
	var a := clampf(_banner_t / 0.4, 0.0, 1.0) * clampf((_banner_len - _banner_t) / 0.15, 0.0, 1.0)
	var y := _play_h * 0.36
	Neon.text(self, Vector2(_view.x * 0.5, y), _banner, 56, Color(Palette.CYAN, a), HORIZONTAL_ALIGNMENT_CENTER, 1.0)
	if _banner_sub != "":
		Neon.text(self, Vector2(_view.x * 0.5, y + 52.0), _banner_sub, 22, Color(Palette.YELLOW, a))
