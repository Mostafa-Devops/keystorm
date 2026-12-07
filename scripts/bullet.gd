class_name Bullet
extends Node2D
## Homing shot fired for every correct letter. Purely visual plus knockback:
## the letter is already counted when the key is pressed.

const SPEED := 2000.0

var target: Enemy
var color := Palette.YELLOW

var _dir := Vector2.UP


func _process(delta: float) -> void:
	if not is_instance_valid(target) or target.dying:
		queue_free()
		return
	var to := target.global_position - global_position
	var dist := to.length()
	if dist <= SPEED * delta + 8.0:
		target.on_bullet_hit(to / maxf(dist, 0.001))
		queue_free()
		return
	_dir = to / dist
	global_position += _dir * SPEED * delta
	queue_redraw()


func _draw() -> void:
	var tex := ArtPack.texture("bullet")
	if tex != null:
		ArtPack.draw(self, tex, -_dir * 12.0, _dir.angle() + PI / 2.0, 30.0)
	else:
		Neon.line(self, -_dir * 26.0, Vector2.ZERO, color, 3.0)
