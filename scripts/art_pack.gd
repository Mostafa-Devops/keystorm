class_name ArtPack
## Optional sprite art. Each pack is a folder under res://art/ with PNGs named
## after what they replace: ship.png (pointing up), enemy_drifter.png,
## enemy_runner.png, enemy_carrier.png, enemy_mini.png, enemy_menu.png
## (pointing down, toward the player), bullet.png (pointing up) and
## background.png (tiles). Anything missing falls back to the neon drawing.
## Pixel art should be pre-scaled (e.g. 4x nearest) so it stays crisp.
##
## The "blender" pack (rendered by tools/blender/) is stored at 2x with a
## consistent pixel density, so it is drawn at half its texture size, and each
## sprite may have a <name>_glow.png halo drawn behind and over it.

const PACKS := ["blender", "neon", "kenney", "pixel"]
const DEFAULT := "blender"
const NATIVE_PACKS := ["blender"]

static var pack := DEFAULT
static var _cache := {}


static func texture(key: String) -> Texture2D:
	if pack == "neon":
		return null
	var path := "res://art/%s/%s.png" % [pack, key]
	if not _cache.has(path):
		_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _cache[path]


static func set_pack(name: String) -> void:
	pack = name if name in PACKS else DEFAULT


static func next_pack() -> String:
	pack = PACKS[(PACKS.find(pack) + 1) % PACKS.size()]
	return pack


## Draws tex centred on pos, rotated, scaled so its longest side is `size` px.
static func draw(ci: CanvasItem, tex: Texture2D, pos: Vector2, rot: float, size: float,
		modulate := Color.WHITE) -> void:
	var s := size / maxf(tex.get_width(), tex.get_height())
	ci.draw_set_transform(pos, rot, Vector2(s, s))
	ci.draw_texture(tex, -tex.get_size() * 0.5, modulate)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Draws the pack's sprite for key (with its glow halo, if it has one).
## `size` is used for packs without native sizing. Returns false if the pack
## has no sprite for key, so the caller can fall back to the neon drawing.
static func draw_sprite(ci: CanvasItem, key: String, pos: Vector2, rot: float, size: float,
		modulate := Color.WHITE, glow := 1.0) -> bool:
	var tex := texture(key)
	if tex == null:
		return false
	if pack in NATIVE_PACKS:
		size = maxf(tex.get_width(), tex.get_height()) * 0.5
	var halo := texture(key + "_glow")
	if halo != null:
		draw(ci, halo, pos, rot, size, Color(1.0, 1.0, 1.0, glow))
	draw(ci, tex, pos, rot, size, modulate)
	if halo != null:
		draw(ci, halo, pos, rot, size, Color(1.0, 1.0, 1.0, glow * 0.35))
	return true
