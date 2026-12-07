class_name NovaSwarm
extends Node2D
## NOVA: a fan of homing missiles, one per locked enemy. They leave the ship
## from alternating sides in quick succession, swing out, then curve smoothly
## onto their targets trailing light; each enemy bursts on impact. Additive.

const LAUNCH_GAP := 0.06  # seconds between missiles
const TRAIL := 18  # trail points kept per missile
const HIT_DISTANCE := 22.0
const BURN_OUT := 1.6  # a missile whose target is gone fizzles after this long

var audio: GameAudio

var _queue: Array = []  # {target, at}
var _missiles: Array = []
var _origin := Vector2.ZERO
var _clock := 0.0
var _side := 1.0


func _ready() -> void:
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = additive


func launch(origin: Vector2, targets: Array) -> void:
	_origin = origin
	var start := _clock
	for i in targets.size():
		_queue.append({target = targets[i], at = start + i * LAUNCH_GAP})


func clear() -> void:
	_queue.clear()
	_missiles.clear()


func is_busy() -> bool:
	return not _queue.is_empty() or not _missiles.is_empty()


func _process(delta: float) -> void:
	_clock += delta
	while not _queue.is_empty() and _queue[0].at <= _clock:
		_fire(_queue.pop_front().target)
	for m: Dictionary in _missiles:
		_fly(m, delta)
	_missiles = _missiles.filter(func(m: Dictionary) -> bool: return m.fade > 0.0)
	queue_redraw()


func _fire(target: Enemy) -> void:
	_side = -_side
	# Kick out sideways and a little forward, so the swarm fans open before homing.
	var kick := Vector2(_side * randf_range(280.0, 460.0), randf_range(-360.0, -120.0))
	_missiles.append({p = _origin + Vector2(_side * 20.0, -4.0), v = kick, target = target,
			age = 0.0, trail = PackedVector2Array(), alive = true, fade = 1.0})
	if audio != null:
		audio.play("missile", randf_range(0.9, 1.15))


func _fly(m: Dictionary, delta: float) -> void:
	if not m.alive:
		m.fade -= delta * 3.5  # the trail dissolves after impact
		return
	m.age += delta
	var p: Vector2 = m.p
	var v: Vector2 = m.v
	var target = m.target
	if is_instance_valid(target) and not target.dying:
		var to: Vector2 = target.position - p
		var speed := minf(240.0 + 1700.0 * m.age, 1500.0)
		# Steering tightens with age: lazy arcs first, then a sharp final dive.
		v = v.lerp(to.normalized() * speed, minf(1.0, delta * (2.0 + m.age * 14.0)))
	elif m.age > BURN_OUT:
		m.alive = false
	p += v * delta
	m.p = p
	m.v = v
	var trail: PackedVector2Array = m.trail
	trail.append(p)
	if trail.size() > TRAIL:
		trail.remove_at(0)
	m.trail = trail
	if is_instance_valid(target) and not target.dying and p.distance_to(target.position) < HIT_DISTANCE:
		m.alive = false
		target.explode()


func _draw() -> void:
	for m: Dictionary in _missiles:
		var trail: PackedVector2Array = m.trail
		var n := trail.size()
		if n >= 2:
			var glow := PackedColorArray()
			var core := PackedColorArray()
			for i in n:
				var k := float(i) / (n - 1)  # 0 at the tail, 1 at the head
				glow.append(Color(1.0, 0.55 + 0.3 * k, 0.15 + 0.3 * k, k * k * 0.55 * m.fade))
				core.append(Color(1.0, 0.95, 0.8, k * k * k * 0.9 * m.fade))
			draw_polyline_colors(trail, glow, 7.0, true)
			draw_polyline_colors(trail, core, 2.0, true)
		if m.alive:
			var head: Vector2 = m.p
			var dir: Vector2 = (m.v as Vector2).normalized()
			draw_circle(head, 11.0, Color(1.0, 0.65, 0.25, 0.25))
			draw_circle(head, 5.0, Color(1.0, 0.85, 0.5, 0.8))
			draw_circle(head, 2.5, Color(1.0, 1.0, 0.95, 1.0))
			draw_line(head, head - dir * randf_range(12.0, 20.0), Color(1.0, 0.6, 0.2, 0.8), 3.0, true)
