class_name Powers
## Defensive power-ups. Destroyed enemies sometimes drop a capsule carrying a
## short word; typing the word collects it into its slot on the left side, and
## tapping the slot (or pressing 1-4) uses it.

const ORDER := ["repair", "overshield", "slow", "freeze"]
const INFO := {
	"repair": {title = "REPAIR", color = Color(0.35, 1.0, 0.55), weight = 0.35,
			words = ["fix", "mend", "heal", "patch", "weld"]},
	"overshield": {title = "OVERSHIELD", color = Color(1.0, 0.82, 0.3), weight = 0.2,
			words = ["aegis", "guard", "ward", "bulwark", "armor"]},
	"slow": {title = "SLOW TIME", color = Color(0.72, 0.5, 1.0), weight = 0.25,
			words = ["slow", "lull", "calm", "ease", "hush"]},
	"freeze": {title = "FREEZE", color = Color(0.55, 0.9, 1.0), weight = 0.2,
			words = ["ice", "chill", "frost", "rime", "cold"]},
}

const MAX_STACK := 3  # how many of each a player can hold
const DROP_CHANCE := 0.1
const CARRIER_DROP_CHANCE := 0.35
const FALL_SPEED := 70.0
const SLOW_TIME := 6.0
const SLOW_FACTOR := 0.45  # enemy speed while slowed
const FREEZE_TIME := 3.0
const OVERSHIELD_TIME := 15.0
const OVERSHIELD_HITS := 2


static func color(power: String) -> Color:
	return INFO[power].color


static func pick(rng: RandomNumberGenerator) -> String:
	var roll := rng.randf()
	for power: String in ORDER:
		roll -= INFO[power].weight
		if roll <= 0.0:
			return power
	return ORDER[0]


## Draws the power's icon centred on pos, size px across: the art pack's
## rendered badge, or a neon hexagon and symbol.
static func draw_icon(ci: CanvasItem, power: String, pos: Vector2, size: float, alpha := 1.0) -> void:
	var tex := ArtPack.texture("power_" + power)
	if tex != null:
		ArtPack.draw(ci, tex, pos, 0.0, size * 1.25, Color(1, 1, 1, alpha))
		return
	var c := Color(color(power), alpha)
	var r := size * 0.45
	var hexagon := PackedVector2Array()
	for i in 6:
		hexagon.append(pos + Vector2.from_angle(deg_to_rad(60 * i + 30)) * r)
	Neon.poly(ci, hexagon, c, 2.0, 0.15)
	var s := r * 0.5
	match power:
		"repair":
			Neon.line(ci, pos + Vector2(0, -s), pos + Vector2(0, s), c, 3.0)
			Neon.line(ci, pos + Vector2(-s, 0), pos + Vector2(s, 0), c, 3.0)
		"overshield":
			Neon.poly(ci, PackedVector2Array([pos + Vector2(0, -s), pos + Vector2(s, -s * 0.6),
					pos + Vector2(s * 0.8, s * 0.3), pos + Vector2(0, s), pos + Vector2(-s * 0.8, s * 0.3),
					pos + Vector2(-s, -s * 0.6)]), c, 2.0)
		"slow":
			Neon.poly(ci, PackedVector2Array([pos + Vector2(-s, -s), pos + Vector2(s, -s), pos + Vector2(-s, s),
					pos + Vector2(s, s)]), c, 2.0)
		"freeze":
			for k in 3:
				var d := Vector2.from_angle(deg_to_rad(90 + 60 * k)) * s
				Neon.line(ci, pos - d, pos + d, c, 2.5)
