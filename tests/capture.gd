extends SceneTree
## Plays the game in a window with a bot and saves screenshots of the menus and
## gameplay along the way.
##   godot --path . --fixed-fps 60 --disable-vsync -s res://tests/capture.gd -- <out_dir> [<art pack>]

var game: Game
var out_dir := "user://shots"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_save.cfg"))
	ArtPack.set_pack(args[1] if args.size() > 1 else "neon")
	game = load("res://scenes/main.tscn").instantiate()
	game.save_path = "user://test_save.cfg"
	game.auto_pause = false
	root.add_child(game)
	_run()


func _run() -> void:
	await _frames(40)
	var menus := game._menus  # exists once the game is ready
	await _shot("1_pilot_menu")
	menus.open("register")
	menus._name_edit.text = "ACE"
	await _frames(5)
	await _shot("2_register")
	menus.submit_name()
	await _frames(20)
	await _shot("3_title")
	menus.open_settings("")
	await _frames(5)
	await _shot("4_settings")
	menus.back()
	_type("start")

	# Play a little, then pause.
	var f := 0
	while f < 60 * 9:
		if f % 8 == 0:
			_bot_step()
		await _frames(1)
		f += 1
	await _shot("5_playing")
	menus.open_pause()
	await _frames(5)
	await _shot("6_paused")
	menus.back()

	# Stop typing: enemies reach the ship and the game ends.
	f = 0
	while game.state == Game.State.PLAYING and f < 60 * 120:
		await _frames(1)
		f += 1
	await _frames(int(Game.RETRY_DELAY * 60) + 40)
	await _shot("7_game_over")
	game._audio.stop_all()
	OS.delay_msec(150)
	await _frames(2)
	quit()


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


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var path := out_dir.path_join(shot_name + ".png")
	root.get_texture().get_image().save_png(path)
	print("saved ", path)


func _frames(n: int) -> void:
	for i in n:
		await process_frame
