class_name Game
extends Node2D
## Game controller: waves, typing and targeting, scoring, pilots and settings,
## and the title -> playing -> game over loop.

enum State { TITLE, PLAYING, GAME_OVER }

const MAX_SHIELDS := 3
const MAX_NOVA := 3
const NOVA_EVERY := 8  # perfect words needed to earn a nova charge
const RETRY_DELAY := 1.6
const MAX_PILOTS := 6

# Portal warp between waves, in seconds after the last enemy dies.
const WARP_OPEN := 0.9  # portal starts opening ahead of the ship
const WARP_DIVE := 1.9  # portal rushes at the ship
const WARP_SWITCH := 2.6  # we're through: the galaxy changes under the flash
const WARP_TIME := 3.3  # next wave begins
const RECENT_WORDS := 12  # don't reuse a word until this many others have come

var save_path := "user://save.cfg"
var auto_pause := true  # pause when the app loses focus (tests switch it off)
var nova_unlimited := true  # TESTING: NOVA is never used up. Set false before release.
var state := State.TITLE
var score := 0
var best := 0  # best score of the current pilot (this session's best for a guest)
var new_best := false
var wave := 0
var shields := MAX_SHIELDS
var combo := 0
var best_combo := 0
var nova_charges := 1
var nova_progress := 0
var keys_total := 0
var keys_correct := 0
var play_time := 0.0
var galaxy := 0
var warp_t := -1.0  # seconds into the current portal warp, < 0 when not warping
var powers := {}  # power-up name -> how many the player holds (see Powers)
var overshield := 0  # hits the overshield can still absorb

# Pilots are names registered on this device; "" means playing as a guest.
var pilot := ""
var pilot_chosen := false  # false until the player has picked guest or a name once
var music_on := true
var sfx_on := true
var vibration_on := true

var _pilots := {}  # name -> best score
var _guest_best := 0
var _legacy_best := 0  # best score saved before pilots existed; goes to the first pilot
var _name_rule := RegEx.create_from_string("^[A-Z0-9_]{3,12}$")

var _target: Enemy = null
var _rng := RandomNumberGenerator.new()
var _spawn_queue: Array[int] = []
var _spawn_timer := 0.0
var _spawn_interval := 2.0
var _wave_speed := 50.0
var _wave_hurt := false
var _recent_words: Array[String] = []
var _retry_timer := -1.0
var _shake := 0.0
var _play_rect := Rect2()
var _audio: GameAudio
var _menus: Menus
var _swarm: NovaSwarm
var _overshield_t := 0.0
var _slow_t := 0.0
var _freeze_t := 0.0

@onready var _background: Starfield = $Background
@onready var _world: Node2D = $World
@onready var _enemies: Node2D = $World/Enemies
@onready var _bullets: Node2D = $World/Bullets
@onready var _ship: Ship = $World/Ship
@onready var _effects: Effects = $World/Effects
@onready var _hud: Hud = $UI/Hud
@onready var _keyboard: TouchKeyboard = $UI/Keyboard


func _ready() -> void:
	_rng.randomize()
	_load_save()
	get_tree().auto_accept_quit = false  # see _notification: stop audio first
	get_tree().quit_on_go_back = false  # Android back button pauses / goes back instead
	_audio = GameAudio.new()
	add_child(_audio)
	_audio.set_music_on(music_on)
	_audio.set_sfx_on(sfx_on)
	_menus = Menus.new()
	_menus.game = self
	add_child(_menus)
	_swarm = NovaSwarm.new()
	_swarm.audio = _audio
	_world.add_child(_swarm)
	_hud.game = self
	_background.game = self
	_keyboard.nova_max = MAX_NOVA
	_keyboard.letter.connect(type_letter)
	_keyboard.nova.connect(use_nova)
	get_viewport().size_changed.connect(_layout)
	_layout()
	_enter_title()
	if not pilot_chosen:
		_menus.open("pilot")


func _layout() -> void:
	var view := get_viewport_rect().size
	var kb_top := _keyboard.layout(view)
	_play_rect = Rect2(0.0, 0.0, view.x, kb_top)
	_ship.position = Vector2(view.x * 0.5, kb_top - 90.0)
	_hud.layout(view, kb_top)
	for e in _live_enemies():
		e.goal = _ship.position


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST:
			_quit()
		NOTIFICATION_WM_GO_BACK_REQUEST:
			if _menus != null and not _menus.back():
				_quit()  # back on the title screen leaves the app
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED:
			if auto_pause and _menus != null and state == State.PLAYING and not _menus.is_open():
				_menus.open_pause()


func _quit() -> void:
	# Give the audio thread a moment to release sounds, or Godot logs them as leaked.
	_audio.stop_all()
	OS.delay_msec(150)
	get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode >= KEY_1 and key.keycode <= KEY_4:
		use_power(Powers.ORDER[key.keycode - KEY_1])
		return
	if key.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
		use_nova()
		return
	var code := key.unicode
	if code >= 65 and code <= 90:
		code += 32
	if code >= 97 and code <= 122:
		type_letter(String.chr(code))


func _process(delta: float) -> void:
	_shake = move_toward(_shake, 0.0, delta * 60.0)
	_world.position = Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * _shake

	_keyboard.active = not _menus.is_open()
	_keyboard.hint = _target.next_char() if _has_target() else ""
	_keyboard.nova_charges = MAX_NOVA if nova_unlimited else nova_charges
	_keyboard.nova_progress = float(nova_progress) / NOVA_EVERY
	_keyboard.nova_enabled = state == State.PLAYING

	match state:
		State.PLAYING:
			_process_playing(delta)
		State.GAME_OVER:
			if _retry_timer > 0.0:
				_retry_timer -= delta
				if _retry_timer <= 0.0:
					var retry := _spawn_enemy(Enemy.Kind.MENU, Vector2(_play_rect.size.x * 0.5, _play_rect.size.y * 0.84), "retry")
					retry.caption = "type the word to play again"


# --- typing -------------------------------------------------------------

## Handles one typed letter from the on-screen or physical keyboard.
func type_letter(ch: String) -> void:
	if _menus.is_open():
		return
	if state == State.GAME_OVER and not retry_ready():
		return
	if is_warping():
		return  # nothing to hit mid-warp; don't punish stray keys
	if state == State.PLAYING:
		keys_total += 1
	if not _has_target():
		_target = _find_target(ch)
		if _target != null:
			_target.targeted = true
			_target.z_index = 5
	if _target != null and _target.next_char() == ch:
		_hit_letter(ch)
	else:
		_miss_letter(ch)


func _has_target() -> bool:
	return _target != null and is_instance_valid(_target) and not _target.dying and not _target.doomed


## Picks the enemy closest to the ship whose word starts with ch.
func _find_target(ch: String) -> Enemy:
	var found: Enemy = null
	var best_d := INF
	for e in _live_enemies():
		if e.can_target() and e.next_char() == ch:
			var d := e.position.distance_squared_to(_ship.position)
			if d < best_d:
				best_d = d
				found = e
	return found


func _hit_letter(ch: String) -> void:
	var e := _target
	if state == State.PLAYING:
		keys_correct += 1
	e.advance()
	_fire(e)
	_keyboard.flash(ch, Palette.GREEN)
	_audio.play("shoot", 1.0 + e.typed * 0.03)  # climbs through the word
	if not e.doomed:
		return
	_target = null
	e.z_index = 0
	if e.kind == Enemy.Kind.MENU:
		_audio.play("start")
		return
	if e.kind == Enemy.Kind.POWERUP:
		_collect_power(e)
		return
	if e.mistakes == 0:
		combo += 1
		best_combo = maxi(best_combo, combo)
		_charge_nova()
	_audio.play("ding", 1.0 + mini(combo, 20) * 0.025)  # brighter as the combo grows
	e.reward = e.word.length() * 10 * multiplier()
	score += e.reward


func _miss_letter(ch: String) -> void:
	_keyboard.flash(ch, Palette.RED)
	_audio.play("miss")
	if state != State.PLAYING:
		return
	combo = 0
	if _has_target():
		_target.mistakes += 1
	_shake = maxf(_shake, 3.0)


func _fire(e: Enemy) -> void:
	var b := Bullet.new()
	b.target = e
	b.position = _ship.position
	_bullets.add_child(b)
	_ship.aim_at(e.global_position)


# --- nova ---------------------------------------------------------------

## NOVA: every enemy on screen is locked on and gets a homing missile.
func use_nova() -> void:
	if state != State.PLAYING or is_warping() or _menus.is_open():
		return
	if nova_charges <= 0 and not nova_unlimited:
		return
	var targets := _live_enemies().filter(func(e: Enemy) -> bool:
		return not e.doomed and e.kind != Enemy.Kind.MENU and e.kind != Enemy.Kind.POWERUP and e.can_target())
	if targets.is_empty():
		return  # nothing to shoot at: keep the charge
	if not nova_unlimited:
		nova_charges -= 1
	_keyboard.flash("nova", Palette.YELLOW)
	for e: Enemy in targets:
		e.reward = e.word.length() * 5
		score += e.reward
		e.lock_on()
	_swarm.launch(_ship.position, targets)
	_shake = maxf(_shake, 6.0)
	_vibrate(80)
	_audio.play("nova")
	if not _has_target():
		_target = null


func _charge_nova() -> void:
	if nova_charges >= MAX_NOVA:
		return
	nova_progress += 1
	if nova_progress >= NOVA_EVERY:
		nova_progress = 0
		nova_charges += 1
		_audio.play("nova_ready")
		_effects.popup(_ship.position + Vector2(0.0, -90.0), "NOVA +1", Palette.YELLOW)


# --- waves and spawning --------------------------------------------------

func _process_playing(delta: float) -> void:
	_tick_powers(delta)
	if not is_warping():
		play_time += delta  # warp time doesn't count against WPM
	if not _spawn_queue.is_empty():
		_spawn_timer -= delta
		if _spawn_timer <= 0.0:
			_spawn_enemy(_spawn_queue.pop_front())
			_spawn_timer = _spawn_interval * _rng.randf_range(0.75, 1.25)
	elif not is_warping() and _live_enemies().all(func(e: Enemy) -> bool: return e.kind == Enemy.Kind.POWERUP):
		_begin_warp()
	if is_warping():
		_advance_warp(delta)
	_check_collisions()


func _begin_warp() -> void:
	warp_t = 0.0
	for e in _live_enemies():  # uncollected capsules don't come through the portal
		e.dying = true
		e.queue_free()
	_ship.face_up()
	_audio.play("wave_clear")
	if _wave_hurt:
		_hud.banner("WAVE CLEAR", "", 1.5)
	else:
		var bonus := 100 * wave
		score += bonus
		_hud.banner("WAVE CLEAR", "flawless  +%d" % bonus, 1.5)


## Runs the portal sequence; the galaxy switches at the peak of the flash.
func _advance_warp(delta: float) -> void:
	var before := warp_t
	warp_t += delta
	if before < WARP_OPEN and warp_t >= WARP_OPEN:
		_audio.play("warp")  # rises until the flash
	if before < WARP_SWITCH and warp_t >= WARP_SWITCH:
		galaxy = (galaxy + 1) % Galaxies.count()
		_vibrate(60)
		_audio.play("arrive")
		_audio.play_music(galaxy)
	if warp_t >= WARP_TIME:
		warp_t = -1.0
		_next_wave()


func is_warping() -> bool:
	return warp_t >= 0.0


## 0..1 while the portal opens ahead of the ship.
func portal_open() -> float:
	return clampf((warp_t - WARP_OPEN) / (WARP_DIVE - WARP_OPEN), 0.0, 1.0) if is_warping() else 0.0


## 0..1 while the portal rushes at the ship; 1 once we're through.
func portal_dive() -> float:
	return clampf((warp_t - WARP_DIVE) / (WARP_SWITCH - WARP_DIVE), 0.0, 1.0) if is_warping() else 0.0


## The galaxy shown inside the portal: where we're going, then where we are.
func portal_galaxy() -> int:
	return galaxy + 1 if is_warping() and warp_t < WARP_SWITCH else galaxy


## 0..1 hyperspace intensity for star streaks: ramps up into the portal, down after.
func warp_speed() -> float:
	if not is_warping() or warp_t < WARP_DIVE:
		return 0.0
	if warp_t < WARP_SWITCH:
		return portal_dive()
	return 1.0 - clampf((warp_t - WARP_SWITCH) / (WARP_TIME - WARP_SWITCH), 0.0, 1.0)


## 0..1 screen flash that hides the galaxy switch.
func warp_flash() -> float:
	if not is_warping():
		return 0.0
	var fade := 0.35 if warp_t < WARP_SWITCH else 0.55
	return clampf(1.0 - absf(warp_t - WARP_SWITCH) / fade, 0.0, 1.0)


func _next_wave() -> void:
	wave += 1
	_wave_hurt = false
	_wave_speed = minf(45.0 + wave * 6.0, 150.0)
	_spawn_interval = maxf(0.55, 2.3 - wave * 0.15)
	_spawn_timer = 1.6
	_spawn_queue.clear()
	for i in mini(5 + wave * 2, 32):
		var r := _rng.randf()
		if wave >= 3 and r < 0.1 + wave * 0.01:
			_spawn_queue.append(Enemy.Kind.CARRIER)
		elif wave >= 2 and r < 0.38:
			_spawn_queue.append(Enemy.Kind.RUNNER)
		else:
			_spawn_queue.append(Enemy.Kind.DRIFTER)
	var g := Galaxies.at(galaxy)
	_hud.banner("WAVE %d" % wave, "%s  -  %s" % [g.name, g.theme], 2.4)


func _spawn_enemy(kind: int, pos := Vector2.INF, word := "", power := "") -> Enemy:
	var e := Enemy.new()
	e.kind = kind
	e.power = power
	e.word = word if word != "" else _pick_word(kind)
	if pos == Vector2.INF:
		var w := _play_rect.size.x
		var half := Neon.text_width(e.word, Enemy.FONT_SIZE) * 0.5 + 24.0
		pos = Vector2(_rng.randf_range(minf(half, w * 0.5), maxf(w - half, w * 0.5)), -50.0)
	e.position = pos
	e.goal = _ship.position
	e.speed = _wave_speed * _speed_factor(kind)
	e.destroyed.connect(_on_enemy_destroyed)
	_enemies.add_child(e)
	return e


func _speed_factor(kind: int) -> float:
	match kind:
		Enemy.Kind.RUNNER:
			return 1.7
		Enemy.Kind.CARRIER:
			return 0.6
		Enemy.Kind.MINI:
			return 1.4
		Enemy.Kind.MENU:
			return 0.0
	return 1.0


func _pick_word(kind: int) -> String:
	# Avoid first letters already on screen so every tap has one clear target,
	# and words used recently so themed waves don't repeat themselves.
	var avoid := {}
	for e in _live_enemies():
		if e.typed == 0 and not e.doomed:
			avoid[e.word[0]] = true
	for w in _recent_words:
		avoid[w] = true
	var lengths := _word_lengths(kind)
	var word := Words.pick(lengths.x, lengths.y, _rng, avoid, Galaxies.at(galaxy).words)
	_recent_words.append(word)
	if _recent_words.size() > RECENT_WORDS:
		_recent_words.pop_front()
	return word


## Shortest and longest word for an enemy kind at the current wave.
func _word_lengths(kind: int) -> Vector2i:
	match kind:
		Enemy.Kind.MINI:
			return Vector2i(3, 4)
		Enemy.Kind.RUNNER:
			return Vector2i(3, 4 if wave < 5 else 5)
		Enemy.Kind.CARRIER:
			return Vector2i(7, 9) if wave < 6 else Vector2i(8, 12)
	if wave <= 1:
		return Vector2i(3, 5)
	if wave <= 3:
		return Vector2i(4, 6)
	if wave <= 6:
		return Vector2i(5, 7)
	return Vector2i(5, 9)


func _live_enemies() -> Array[Enemy]:
	var out: Array[Enemy] = []
	for child in _enemies.get_children():
		var e := child as Enemy
		if e != null and not e.dying:
			out.append(e)
	return out


# --- hits and deaths ----------------------------------------------------

func _check_collisions() -> void:
	for e in _live_enemies():
		if e.kind == Enemy.Kind.POWERUP:
			if e.position.y > _ship.position.y + 40.0:  # missed: it drifts away
				e.dying = true
				e.queue_free()
			continue
		if e.kind == Enemy.Kind.MENU or e.doomed:
			continue
		if e.position.distance_to(_ship.position) < e.radius + Ship.HIT_RADIUS:
			_enemy_hits_ship(e)
			if state != State.PLAYING:
				return


func _enemy_hits_ship(e: Enemy) -> void:
	e.dying = true
	e.queue_free()
	_effects.burst(e.position, Palette.RED, 30, 520.0)
	if not _effects.explosion(e.position, Palette.RED, 150.0):
		_effects.ring(e.position, Palette.RED, 120.0)
	if overshield > 0:
		overshield -= 1
		_ship.block()
		_audio.play("shield_block")
		_shake = maxf(_shake, 8.0)
		_vibrate(60)
		return
	_audio.play("hurt")
	shields -= 1
	_ship.shields = shields
	_ship.hurt()
	combo = 0
	_wave_hurt = true
	_shake = maxf(_shake, 20.0)
	_vibrate(160)
	if shields <= 0:
		_game_over()


func _on_enemy_destroyed(e: Enemy) -> void:
	if e.kind == Enemy.Kind.POWERUP:
		if state == State.PLAYING:
			_effects.burst(e.position, e.color, 16, 220.0)
		e.queue_free()
		return
	_effects.burst(e.position, e.color, 26)
	if not _effects.explosion(e.position, e.color, e.radius * 6.0):
		_effects.ring(e.position, e.color, e.radius * 3.0)
	if state == State.PLAYING:
		_audio.play("explode_big" if e.kind == Enemy.Kind.CARRIER else "explode", _rng.randf_range(0.9, 1.1))
	_shake = maxf(_shake, 5.0)
	_vibrate(25)
	if e.reward > 0:
		_effects.popup(e.position + Vector2(0.0, -e.radius - 16.0), "+%d" % e.reward, Palette.YELLOW)
	_maybe_drop_power(e)
	if e.kind == Enemy.Kind.CARRIER and state == State.PLAYING:
		for i in 2:
			var side := -1.0 if i == 0 else 1.0
			var m := _spawn_enemy(Enemy.Kind.MINI, e.position + Vector2(side * 30.0, 0.0))
			m.kick(Vector2(side * 260.0, -160.0))
	e.queue_free()
	if e.kind == Enemy.Kind.MENU:
		_start_game()


# --- power-ups ------------------------------------------------------------

func power_count(power: String) -> int:
	return powers.get(power, 0)


## 0..1 of the time left on a running power-up (0 when it isn't running).
func power_left(power: String) -> float:
	match power:
		"overshield":
			return _overshield_t / Powers.OVERSHIELD_TIME if overshield > 0 else 0.0
		"slow":
			return _slow_t / Powers.SLOW_TIME
		"freeze":
			return _freeze_t / Powers.FREEZE_TIME
	return 0.0


## Uses one held power-up (tap its slot on the left, or press 1-4).
func use_power(power: String) -> void:
	if state != State.PLAYING or _menus.is_open() or power_count(power) <= 0:
		return
	match power:
		"repair":
			if shields >= MAX_SHIELDS:
				return  # nothing to repair: keep it for later
			shields += 1
			_ship.shields = shields
			_ship.heal()
			_effects.burst(_ship.position, Powers.color(power), 24, 260.0)
		"overshield":
			overshield = Powers.OVERSHIELD_HITS
			_overshield_t = Powers.OVERSHIELD_TIME
		"slow":
			_slow_t = Powers.SLOW_TIME
		"freeze":
			_freeze_t = Powers.FREEZE_TIME
	powers[power] -= 1
	_hud.flash_slot(power)
	# Each power has its own line, so two used together don't overlap.
	var line := Powers.ORDER.find(power)
	_effects.popup(_ship.position + Vector2(0.0, -96.0 - 30.0 * line), Powers.INFO[power].title, Powers.color(power))
	_audio.play("power_on")
	_vibrate(50)


func _tick_powers(delta: float) -> void:
	_slow_t = maxf(0.0, _slow_t - delta)
	_freeze_t = maxf(0.0, _freeze_t - delta)
	_overshield_t = maxf(0.0, _overshield_t - delta)
	if _overshield_t <= 0.0:
		overshield = 0
	_ship.overshield = overshield
	Enemy.time_factor = 0.0 if _freeze_t > 0.0 else (Powers.SLOW_FACTOR if _slow_t > 0.0 else 1.0)


func _reset_powers(keep_held := false) -> void:
	if not keep_held:
		powers.clear()
	overshield = 0
	_overshield_t = 0.0
	_slow_t = 0.0
	_freeze_t = 0.0
	_ship.overshield = 0
	Enemy.time_factor = 1.0


## Sometimes a destroyed enemy leaves a capsule behind (one on screen at a time).
func _maybe_drop_power(e: Enemy) -> void:
	if state != State.PLAYING or is_warping() or e.kind == Enemy.Kind.MENU:
		return
	if _live_enemies().any(func(o: Enemy) -> bool: return o.kind == Enemy.Kind.POWERUP):
		return
	var chance := Powers.CARRIER_DROP_CHANCE if e.kind == Enemy.Kind.CARRIER else Powers.DROP_CHANCE
	if _rng.randf() < chance:
		spawn_power(Powers.pick(_rng), e.position)


## Drops a capsule that drifts straight down; typing its word collects it.
func spawn_power(power: String, pos: Vector2) -> Enemy:
	var avoid := {}
	for o in _live_enemies():
		if o.typed == 0 and not o.doomed:
			avoid[o.word[0]] = true
	var words: Array = Powers.INFO[power].words
	var word: String = words[_rng.randi() % words.size()]
	for i in 12:
		if not avoid.has(word[0]):
			break
		word = words[_rng.randi() % words.size()]
	var capsule := _spawn_enemy(Enemy.Kind.POWERUP, pos, word, power)
	capsule.goal = Vector2(pos.x, _ship.position.y + 1000.0)
	capsule.speed = Powers.FALL_SPEED
	return capsule


func _collect_power(capsule: Enemy) -> void:
	var power := capsule.power
	powers[power] = mini(power_count(power) + 1, Powers.MAX_STACK)
	_hud.flash_slot(power)
	_effects.popup(capsule.position + Vector2(0.0, -40.0), "+" + Powers.INFO[power].title, Powers.color(power))
	_audio.play("pickup")


# --- game flow ----------------------------------------------------------

func _enter_title() -> void:
	state = State.TITLE
	galaxy = 0
	_audio.play_music(0)
	var start := _spawn_enemy(Enemy.Kind.MENU, Vector2(_play_rect.size.x * 0.5, _play_rect.size.y * 0.5), "start")
	start.caption = "type the word to begin"


func _start_game() -> void:
	_reset_powers()
	state = State.PLAYING
	score = 0
	wave = 0
	shields = MAX_SHIELDS
	combo = 0
	best_combo = 0
	nova_charges = 1
	nova_progress = 0
	keys_total = 0
	keys_correct = 0
	play_time = 0.0
	new_best = false
	galaxy = 0
	warp_t = -1.0
	_audio.play_music(galaxy)
	_target = null
	_retry_timer = -1.0
	_ship.shields = shields
	_ship.alive = true
	_next_wave()


func _game_over() -> void:
	state = State.GAME_OVER
	_target = null
	_spawn_queue.clear()
	_hud.clear_banner()
	_ship.alive = false
	_effects.burst(_ship.position, Palette.CYAN, 60, 700.0)
	if not _effects.explosion(_ship.position, Palette.CYAN, 320.0, 0.9):
		_effects.ring(_ship.position, Palette.CYAN, 260.0, 0.8, 6.0)
	_audio.play("explode_big")
	_audio.play("game_over")
	_audio.stop_music()
	_shake = 28.0
	_vibrate(400)
	_reset_powers(true)
	for e in _live_enemies():
		e.explode()
	_record_score()
	_retry_timer = RETRY_DELAY


## Leaves the current game (from the pause menu or game over) for the title screen.
func quit_to_title() -> void:
	_swarm.clear()
	_reset_powers()
	if state == State.PLAYING:
		_record_score()
	for node in _enemies.get_children() + _bullets.get_children():
		if node is Enemy:
			(node as Enemy).dying = true
		node.queue_free()
	_spawn_queue.clear()
	_target = null
	warp_t = -1.0
	_retry_timer = -1.0
	_hud.clear_banner()
	_ship.alive = true
	_ship.shields = MAX_SHIELDS
	_ship.face_up()
	_enter_title()


func retry_ready() -> bool:
	return state == State.GAME_OVER and _retry_timer <= 0.0


func _record_score() -> void:
	if score <= best:
		return
	best = score
	new_best = true
	if pilot != "":
		_pilots[pilot] = best
		_save()
	else:
		_guest_best = best


# --- stats --------------------------------------------------------------

func multiplier() -> int:
	return mini(1 + floori(combo / 5.0), 5)


func wpm() -> int:
	if play_time < 1.0:
		return 0
	return roundi((keys_correct / 5.0) / (play_time / 60.0))


func accuracy() -> int:
	if keys_total == 0:
		return 100
	return roundi(100.0 * keys_correct / keys_total)


# --- pilots -------------------------------------------------------------

func pilot_names() -> Array:
	var names := _pilots.keys()
	names.sort()
	return names


## Switches to a registered pilot, or to guest with "".
func select_pilot(pilot_name: String) -> void:
	pilot = pilot_name if _pilots.has(pilot_name) else ""
	pilot_chosen = true
	best = _pilots.get(pilot, 0) if pilot != "" else _guest_best
	_save()


## Registers a new pilot (or picks an existing one with that name) and selects
## it. Returns an error message to show, or "" on success.
func register_pilot(raw_name: String) -> String:
	var pilot_name := raw_name.strip_edges().to_upper()
	if _name_rule.search(pilot_name) == null:
		return "Use 3 to 12 letters, numbers or _"
	if not _pilots.has(pilot_name):
		if _pilots.size() >= MAX_PILOTS:
			return "This device already has %d pilots." % MAX_PILOTS
		var start := 0
		if _pilots.is_empty():
			start = _legacy_best  # the best score from before pilots existed
			_legacy_best = 0
		_pilots[pilot_name] = start
	select_pilot(pilot_name)
	return ""


# --- settings -----------------------------------------------------------

func set_music_on(on: bool) -> void:
	music_on = on
	_audio.set_music_on(on)
	_save()


func set_sfx_on(on: bool) -> void:
	sfx_on = on
	_audio.set_sfx_on(on)
	_save()


func set_vibration_on(on: bool) -> void:
	vibration_on = on
	_vibrate(60)
	_save()


## Cycles the art pack (neon -> kenney -> pixel) and remembers the choice.
func cycle_art() -> void:
	ArtPack.next_pack()
	_save()


func _vibrate(ms: int) -> void:
	if vibration_on:
		Input.vibrate_handheld(ms)


func _load_save() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(save_path) != OK:
		return
	_legacy_best = int(cfg.get_value("stats", "best", 0))
	if cfg.has_section("pilots"):
		for key in cfg.get_section_keys("pilots"):
			_pilots[key] = int(cfg.get_value("pilots", key, 0))
	pilot = str(cfg.get_value("settings", "pilot", ""))
	if not _pilots.has(pilot):
		pilot = ""
	pilot_chosen = bool(cfg.get_value("settings", "pilot_chosen", false))
	best = _pilots.get(pilot, 0) if pilot != "" else 0
	# "art_pack" replaced "art" when the Blender art became the default.
	ArtPack.set_pack(str(cfg.get_value("settings", "art_pack", ArtPack.DEFAULT)))
	music_on = bool(cfg.get_value("settings", "music", true))
	sfx_on = bool(cfg.get_value("settings", "sfx", true))
	vibration_on = bool(cfg.get_value("settings", "vibration", true))


func _save() -> void:
	var cfg := ConfigFile.new()
	for key: String in _pilots:
		cfg.set_value("pilots", key, _pilots[key])
	if _legacy_best > 0:
		cfg.set_value("stats", "best", _legacy_best)
	cfg.set_value("settings", "pilot", pilot)
	cfg.set_value("settings", "pilot_chosen", pilot_chosen)
	cfg.set_value("settings", "art_pack", ArtPack.pack)
	cfg.set_value("settings", "music", music_on)
	cfg.set_value("settings", "sfx", sfx_on)
	cfg.set_value("settings", "vibration", vibration_on)
	cfg.save(save_path)
