class_name Starfield
extends Node2D
## Background for the 2D view: the current galaxy's sky and nebula (the art
## pack's rendered backdrop and planet, its tiled background, or drawn in code),
## three layers of drifting stars that streak into hyperspace during a warp, and
## the portal that opens between waves.

const TILE_SPEED := 14.0
const PORTAL_RADIUS := 120.0
const PLANET_DRIFT := 3.0  # px/s: the planet slides slowly past behind the action

var game: Game

var _stars: Array = []
var _size := Vector2(720, 1280)
var _scroll := 0.0
var _t := 0.0
var _planet_y := 0.0
var _planet_galaxy := -1


func _ready() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_size = get_viewport_rect().size
	for i in 90:
		var layer := i % 3
		_stars.append({
			p = Vector2(randf() * _size.x, randf() * _size.y),
			r = 1.0 + layer * 0.7,
			v = 12.0 + layer * 22.0,
			a = 0.25 + layer * 0.22,
		})
	get_viewport().size_changed.connect(func() -> void: _size = get_viewport_rect().size)


func _process(delta: float) -> void:
	_t += delta
	var boost := 1.0 + _warp() * 28.0
	_scroll += TILE_SPEED * delta * boost
	_planet_y += PLANET_DRIFT * delta * boost
	for st: Dictionary in _stars:
		var p: Vector2 = st.p
		p.y += st.v * delta * boost
		if p.y > _size.y:
			p = Vector2(randf() * _size.x, -4.0)
		st.p = p
	queue_redraw()


func _warp() -> float:
	return game.warp_speed() if game != null else 0.0


func _draw() -> void:
	var index := game.galaxy if game != null else 0
	var g := Galaxies.at(index)
	var slot := posmod(index, Galaxies.count())
	var sky := ArtPack.texture("bg_%d" % slot)
	var tex := ArtPack.texture("background")
	if sky != null:
		# Fill the screen, keeping the backdrop's proportions.
		var s := maxf(_size.x / sky.get_width(), _size.y / sky.get_height())
		var fit := sky.get_size() * s
		draw_texture_rect(sky, Rect2((_size - fit) * 0.5, fit), false)
	elif tex != null:
		var h := tex.get_height()
		var y := fmod(_scroll, h) - h
		draw_texture_rect(tex, Rect2(0.0, y, _size.x, _size.y + h), true, Color.WHITE.lerp(g.grid, 0.3))
	else:
		draw_rect(Rect2(Vector2.ZERO, _size), g.bg)
		_draw_nebula(index, g)
	var warp := _warp()
	var star_color: Color = g.star
	for st: Dictionary in _stars:
		var p: Vector2 = st.p
		var c := Color(star_color, st.a)
		if warp > 0.05:
			draw_line(p, p - Vector2(0.0, st.v * warp * 2.0), c, st.r, true)
		else:
			draw_circle(p, st.r, c)
	var planet := ArtPack.texture("planet_%d" % slot)
	if planet != null:
		if slot != _planet_galaxy:
			_planet_galaxy = slot
			_planet_y = 0.0
		var side := 0.8 if slot % 2 == 0 else 0.2
		ArtPack.draw(self, planet, Vector2(_size.x * side, _size.y * 0.15 + _planet_y), 0.0, planet.get_width() * 0.5)
	if game != null and game.portal_open() > 0.0 and game.portal_dive() < 1.0:
		_draw_portal()


## A few soft colour clouds, placed the same way every time for a galaxy.
func _draw_nebula(index: int, g: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = posmod(index, Galaxies.count()) * 7919 + 13
	for i in 3:
		var c: Color = g.ring if i == 1 else g.grid
		var center := Vector2(rng.randf() * _size.x, rng.randf_range(0.05, 0.6) * _size.y)
		var r := rng.randf_range(200.0, 340.0)
		for k in 5:
			draw_circle(center, r * (1.0 - k * 0.18), Color(c, 0.022))


## The portal opens ahead of the ship, then rushes down over it.
func _draw_portal() -> void:
	var open := game.portal_open()
	var d := game.portal_dive() * game.portal_dive()
	var g := Galaxies.at(game.portal_galaxy())
	var color: Color = g.grid
	var start := Vector2(_size.x * 0.5, game._play_rect.size.y * 0.3)
	var center := start.lerp(game._ship.position, d)
	var r := PORTAL_RADIUS * (1.0 - pow(1.0 - open, 3.0)) * (1.0 + d * 9.0)
	# Inside is a window into the next galaxy.
	draw_circle(center, r, Color((g.bg as Color).lightened(0.12), 0.92))
	for k in 4:
		draw_circle(center, r * (0.8 - k * 0.18), Color(color, 0.07))
	for arm in 5:
		var pts := PackedVector2Array()
		for s in 14:
			var f := s / 13.0
			var a := _t * 2.6 + arm * TAU / 5.0 + f * 2.4
			pts.append(center + Vector2.from_angle(a) * r * (0.15 + f * 0.85))
		draw_polyline(pts, Color(color, 0.55), 3.0, true)
	Neon.circle(self, center, r, color, 4.0)
	Neon.circle(self, center, r * 1.08, Color(g.ring, 0.6), 2.0)
