extends SceneTree
## Headless smoke test: runs the real game scene with a bot that types every
## word, then checks pilots, pause, scoring, waves, nova, misses, sound and the
## game-over/retry loop.
##   godot --headless --path . --fixed-fps 60 -s res://tests/smoke_test.gd [-- <art pack>]

var game: Game
var _failures := 0


func _initialize() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_save.cfg"))
	var args := OS.get_cmdline_user_args()
	ArtPack.set_pack(args[0] if args.size() > 0 else "neon")
	game = load("res://scenes/main.tscn").instantiate()
	game.save_path = "user://test_save.cfg"
	game.auto_pause = false
	game.nova_unlimited = false  # test the real behaviour
	root.add_child(game)
	_run()


func _run() -> void:
	await _frames(5)
	print("art pack: ", ArtPack.pack)
	_check_word_themes()
	_check(game.state == Game.State.TITLE, "starts on the title screen")
	_check_pilots()
	game.set_music_on(false)
	_check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")), "music can be muted from settings")
	game.set_music_on(true)

	_type("start")
	await _frames(30)
	_check(game.state == Game.State.PLAYING, "typing START begins the game")
	_check(game.wave == 1, "wave 1 started")
	_check(game.galaxy == 0, "wave 1 is in the first galaxy")
	await _check_powers()

	# Pause freezes everything; typing is ignored; Esc/back resumes.
	await _wait_for_enemies(1)
	var e0: Enemy = game._live_enemies()[0]
	game._menus.open_pause()
	var frozen := e0.position
	await _frames(30)
	_check(paused and game._menus.screen == "pause" and e0.position == frozen, "pause freezes the game")
	game.type_letter(e0.next_char())
	_check(not game._has_target(), "typing is ignored while paused")
	game._menus.back()
	await _frames(5)
	_check(not paused and e0.position != frozen, "resume continues the game")

	var frames := 0
	var warp_checked := false
	var themed := {1: {}, 2: {}}  # wave -> {word: came from that galaxy's theme?}
	while game.wave < 3 and frames < 60 * 180:
		if game.portal_open() > 0.0 and not warp_checked:
			warp_checked = true
			var before := [game.combo, game.keys_total]
			game.type_letter("q")
			_check([game.combo, game.keys_total] == before, "typing during the portal warp is ignored")
		if themed.has(game.wave):
			var theme: Array = Words.THEMES[Galaxies.at(game.galaxy).words]
			for e in game._live_enemies():
				if e.kind != Enemy.Kind.POWERUP:
					themed[game.wave][e.word] = theme.has(e.word)
		_bot_step()
		await _frames(1)
		frames += 1
	_check(warp_checked, "a portal opens after the wave is cleared")
	for w: int in themed:
		var words: Dictionary = themed[w]
		var off := words.keys().filter(func(k: String) -> bool: return not words[k])
		_check(words.size() > 3 and off.is_empty(),
				"wave %d words come from %s (%d words, off-theme: %s)" % [w, Galaxies.at(w - 1).theme, words.size(), off])
	_check(game.wave >= 3, "perfect bot reaches wave 3 (got wave %d)" % game.wave)
	_check(game.galaxy == 2, "each portal leads to the next galaxy (galaxy %d)" % game.galaxy)
	_check(game._audio.loaded_count() == GameAudio.SFX.size(),
			"all sound effects load (%d of %d)" % [game._audio.loaded_count(), GameAudio.SFX.size()])
	_check(game._audio.music_index == game.galaxy and game._audio.is_music_playing(),
			"music follows the galaxy (track %d)" % game._audio.music_index)
	_check(game.shields == Game.MAX_SHIELDS, "perfect bot takes no damage")
	_check(game.score > 0, "score goes up (%d)" % game.score)
	_check(game.accuracy() == 100, "accuracy is 100%")
	_check(game.best_combo >= 10, "combo builds up (%d)" % game.best_combo)

	# A wrong letter with nothing locked breaks the combo.
	await _wait_for_enemies(1)
	var used := {}
	for e in game._live_enemies():
		used[e.next_char()] = true
	for ch in "qxzjkvwyabcdefghilmnoprstu":
		if not used.has(ch):
			game.type_letter(ch)
			break
	_check(game.combo == 0, "a miss resets the combo")
	_check(game.accuracy() < 100, "a miss lowers accuracy")

	# Nova sends a homing missile at every enemy on screen.
	await _wait_for_enemies(2)
	game.nova_charges = 1
	var targets := game._live_enemies().filter(func(e: Enemy) -> bool: return e.can_target())
	game.use_nova()
	_check(targets.all(func(e: Enemy) -> bool: return e.locked and e.doomed), "nova locks on to all %d enemies" % targets.size())
	await _frames(150)  # missiles fan out, then home in
	var survivors := targets.filter(func(e) -> bool: return is_instance_valid(e) and not e.dying)
	_check(targets.size() > 0 and survivors.is_empty(), "nova missiles destroy every locked enemy")
	_check(not game._swarm.is_busy(), "all missiles finish")
	_check(game.nova_charges == 0, "nova uses a charge")

	# Stop typing: enemies reach the ship and the game ends.
	frames = 0
	while game.state == Game.State.PLAYING and frames < 60 * 120:
		await _frames(1)
		frames += 1
	_check(game.state == Game.State.GAME_OVER, "game over once shields are gone")
	_check(game.shields == 0, "shields at zero")
	_check(game._audio.music_index == -1, "music stops at game over")
	var saved := ConfigFile.new()
	saved.load(game.save_path)
	_check(game.best > 0 and int(saved.get_value("pilots", "ACE_1", 0)) == game.best,
			"the pilot's best score is saved (%d)" % game.best)
	await _frames(int(Game.RETRY_DELAY * 60) + 10)
	var retry := false
	for e in game._live_enemies():
		retry = retry or e.word == "retry"
	_check(retry, "retry target appears")
	_type("retry")
	await _frames(30)
	_check(game.state == Game.State.PLAYING and game.wave == 1 and game.score == 0, "typing RETRY restarts")
	_check(game.galaxy == 0, "a new game starts back in the first galaxy")
	_check(game._audio.music_index == 0, "music restarts with the new game")

	game.quit_to_title()
	await _frames(2)
	var words := game._live_enemies().map(func(e: Enemy) -> String: return e.word)
	_check(game.state == Game.State.TITLE and words == ["start"], "quit to title returns to the start screen")
	game.select_pilot("")
	_check(game.pilot == "" and game.best == 0, "a guest starts with no saved best")

	print("\n%s: %d failure(s)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	game._audio.stop_all()
	OS.delay_msec(150)  # real time for the audio thread to drop its playbacks
	await _frames(2)
	quit(1 if _failures > 0 else 0)


## Capsules are collected by typing their word, then used from the left slots.
func _check_powers() -> void:
	var capsule: Enemy = game.spawn_power("repair", Vector2(360, 300))
	await _frames(2)
	_type(capsule.word)
	_check(game.power_count("repair") == 1, "typing a capsule's word collects the power-up")
	game.shields = 2
	game._ship.shields = 2
	game.use_power("repair")
	_check(game.shields == 3 and game.power_count("repair") == 0, "repair restores a shield")
	game.powers = {"overshield": 1, "slow": 1, "freeze": 1}
	game.use_power("slow")
	await _frames(2)
	_check(is_equal_approx(Enemy.time_factor, Powers.SLOW_FACTOR), "slow time slows the enemies")
	var drone: Enemy = game._spawn_enemy(Enemy.Kind.DRIFTER, Vector2(200, 200), "zzz")
	game.use_power("freeze")
	await _frames(2)
	var spot := drone.position
	await _frames(60)
	_check(Enemy.time_factor == 0.0 and drone.position == spot, "freeze stops the enemies")
	await _frames(int(Powers.SLOW_TIME * 60) + 10)
	_check(is_equal_approx(Enemy.time_factor, 1.0), "slow and freeze wear off")
	game.use_power("overshield")
	await _frames(2)
	game._enemy_hits_ship(drone)
	_check(game.shields == 3 and game.overshield == 1, "the overshield absorbs a hit")
	var missed: Enemy = game.spawn_power("freeze", Vector2(360, game._ship.position.y - 30.0))
	await _frames(90)
	_check(not is_instance_valid(missed), "an uncollected capsule drifts away")
	_check(game.shields == 3, "capsules never hurt the ship")
	game._reset_powers()


## First launch asks who's playing; names are validated, saved and selected.
func _check_pilots() -> void:
	var menus := game._menus
	_check(menus.screen == "pilot", "first launch asks who's playing")
	game.type_letter("s")
	_check(game._target == null, "typing is ignored while a menu is open")
	menus.open("register")
	menus._name_edit.text = "ab"
	menus.submit_name()
	_check(menus.screen == "register" and menus._error.text != "", "a too-short pilot name is rejected")
	menus._name_edit.text = "ace_1"
	menus.submit_name()
	_check(menus.screen == "" and game.pilot == "ACE_1", "registering a pilot selects it")
	var saved := ConfigFile.new()
	saved.load(game.save_path)
	_check(saved.has_section_key("pilots", "ACE_1"), "the pilot is saved on the device")


## Every galaxy's theme must cover each word length the game asks for, so no
## wave silently falls back to general words.
func _check_word_themes() -> void:
	var ranges := [Vector2i(3, 4), Vector2i(3, 5), Vector2i(4, 6), Vector2i(5, 7), Vector2i(5, 9), Vector2i(7, 9), Vector2i(8, 12)]
	var regex := RegEx.create_from_string("^[a-z]+$")
	for i in Galaxies.count():
		var g := Galaxies.at(i)
		var thin := []
		for r: Vector2i in ranges:
			if Words.theme_count(g.words, r.x, r.y) < Words.MIN_POOL:
				thin.append("%d-%d" % [r.x, r.y])
		var bad: Array = Words.THEMES[g.words].filter(func(w: String) -> bool: return regex.search(w) == null)
		_check(thin.is_empty() and bad.is_empty(), "%s words cover every length (thin: %s, bad: %s)" % [g.theme, thin, bad])


## Types one letter: continues the locked word, or starts the nearest one.
func _bot_step() -> void:
	if game._has_target():
		game.type_letter(game._target.next_char())
		return
	var pick: Enemy = null
	for e in game._live_enemies():
		if e.can_target() and (pick == null or e.position.y > pick.position.y):
			pick = e
	if pick != null:
		game.type_letter(pick.next_char())


func _type(word: String) -> void:
	for ch in word:
		game.type_letter(ch)


func _wait_for_enemies(count: int) -> void:
	for i in 60 * 30:
		var n := 0
		for e in game._live_enemies():
			if e.can_target():
				n += 1
		if n >= count:
			return
		await _frames(1)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_failures += 1
