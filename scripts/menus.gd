class_name Menus
extends CanvasLayer
## Touch-friendly menus built from Godot controls: choosing a pilot (guest or a
## registered name), settings, and the pause menu. Also owns the corner
## buttons: PILOT and SETTINGS on the title screen, pause while playing, and
## TITLE after a game over. Runs while the game is paused.

const PANEL_WIDTH := 540.0
const BUTTON_HEIGHT := 64.0

var game: Game
var screen := ""  # "", "pilot", "register", "settings" or "pause"

var _dim: ColorRect
var _center: CenterContainer
var _box: VBoxContainer
var _pilot_btn: Button
var _settings_btn: Button
var _pause_btn: Button
var _title_btn: Button
var _name_edit: LineEdit
var _error: Label
var _settings_from := ""  # the screen settings returns to


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.theme = _make_theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var bar := HBoxContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE, 14)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bar)
	_pilot_btn = _corner_button(bar, "", open.bind("pilot"))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(spacer)
	_settings_btn = _corner_button(bar, "SETTINGS", open_settings.bind(""))
	_pause_btn = _corner_button(bar, "II", open_pause)
	_title_btn = _corner_button(bar, "TITLE", game.quit_to_title)

	_dim = ColorRect.new()
	_dim.color = Color(0.0, 0.0, 0.03, 0.75)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(_dim)
	# Panels sit in the upper part of the screen so a phone's own keyboard
	# doesn't cover the name field.
	_center = CenterContainer.new()
	_center.anchor_right = 1.0
	_center.anchor_bottom = 0.72
	root.add_child(_center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = PANEL_WIDTH
	_center.add_child(panel)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 14)
	panel.add_child(_box)
	close()


func _process(_delta: float) -> void:
	var idle := screen == ""
	_pilot_btn.visible = idle and game.state == Game.State.TITLE
	_pilot_btn.text = "PILOT: %s" % (game.pilot if game.pilot != "" else "GUEST")
	_settings_btn.visible = idle and game.state == Game.State.TITLE
	_pause_btn.visible = idle and game.state == Game.State.PLAYING
	_title_btn.visible = idle and game.state == Game.State.GAME_OVER


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and back():
		get_viewport().set_input_as_handled()


func is_open() -> bool:
	return screen != ""


func open(screen_name: String) -> void:
	screen = screen_name
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	match screen_name:
		"pilot":
			_build_pilot()
		"register":
			_build_register()
		"settings":
			_build_settings()
		"pause":
			_build_pause()
	_dim.visible = true
	_center.visible = true


## Closes any menu; closing the pause menu resumes the game.
func close() -> void:
	screen = ""
	_dim.visible = false
	_center.visible = false
	if get_tree().paused:
		get_tree().paused = false
		game._audio.duck(false)


func open_pause() -> void:
	if game.state != Game.State.PLAYING:
		return
	get_tree().paused = true
	game._audio.duck(true)
	open("pause")


func open_settings(from: String) -> void:
	_settings_from = from
	open("settings")


## Esc / Android back: steps back one screen, or pauses a running game.
## Returns false when there is nothing to go back to.
func back() -> bool:
	match screen:
		"pause":
			close()
		"settings":
			if _settings_from != "":
				open(_settings_from)
			else:
				close()
		"register":
			open("pilot")
		"pilot":
			if not game.pilot_chosen:
				game.select_pilot("")  # backing out on first launch means "guest"
			close()
		_:
			if game.state != Game.State.PLAYING:
				return false
			open_pause()
	return true


# --- screens ------------------------------------------------------------

func _build_pilot() -> void:
	_heading("WHO'S PLAYING?")
	for pilot_name: String in game.pilot_names():
		var b := _button(pilot_name, func() -> void:
			game.select_pilot(pilot_name)
			close())
		if pilot_name == game.pilot:
			b.add_theme_color_override("font_color", Palette.YELLOW)
	_button("+ NEW PILOT", open.bind("register"))
	_button("PLAY AS GUEST", func() -> void:
		game.select_pilot("")
		close())
	_note("Pilots keep their best score on this device. Guest scores aren't saved.")


func _build_register() -> void:
	_heading("NEW PILOT")
	_note("Pick a name: 3 to 12 letters or numbers.")
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "NAME"
	_name_edit.max_length = 12
	_name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_edit.custom_minimum_size.y = BUTTON_HEIGHT
	_name_edit.add_theme_font_size_override("font_size", 32)
	_name_edit.text_changed.connect(func(text: String) -> void:
		var upper := text.to_upper()
		if upper != text:
			var caret := _name_edit.caret_column
			_name_edit.text = upper
			_name_edit.caret_column = caret)
	_name_edit.text_submitted.connect(func(_text: String) -> void: submit_name())
	_box.add_child(_name_edit)
	_error = _note("", Palette.RED)
	_button("SAVE PILOT", submit_name)
	_button("BACK", open.bind("pilot"))
	_name_edit.grab_focus.call_deferred()


func submit_name() -> void:
	var problem := game.register_pilot(_name_edit.text)
	if problem != "":
		_error.text = problem
		game._audio.play("miss")
		return
	close()


func _build_settings() -> void:
	_heading("SETTINGS")
	_toggle("MUSIC", func() -> bool: return game.music_on, game.set_music_on)
	_toggle("SOUND EFFECTS", func() -> bool: return game.sfx_on, game.set_sfx_on)
	_toggle("VIBRATION", func() -> bool: return game.vibration_on, game.set_vibration_on)
	var art := _button("", Callable())
	art.text = "ART:  %s" % ArtPack.pack.to_upper()
	art.pressed.connect(func() -> void:
		game.cycle_art()
		art.text = "ART:  %s" % ArtPack.pack.to_upper())
	_button("DONE", back)


func _build_pause() -> void:
	_heading("PAUSED")
	_note("WAVE %d    SCORE %d" % [game.wave, game.score])
	_button("RESUME", close)
	_button("SETTINGS", open_settings.bind("pause"))
	_button("QUIT TO TITLE", func() -> void:
		close()
		game.quit_to_title())


# --- widgets ------------------------------------------------------------

func _heading(text: String) -> void:
	var label := _label(text, 40, Palette.CYAN)
	label.add_theme_constant_override("outline_size", 10)
	label.add_theme_color_override("font_outline_color", Color(Palette.CYAN, 0.25))


func _note(text: String, color := Palette.DIM) -> Label:
	var label := _label(text, 20, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = PANEL_WIDTH - 60.0
	return label


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	_box.add_child(label)
	return label


func _button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = BUTTON_HEIGHT
	b.pressed.connect(game._audio.play.bind("click"))
	if on_press.is_valid():
		b.pressed.connect(on_press)
	_box.add_child(b)
	return b


func _toggle(label: String, is_on: Callable, set_on: Callable) -> void:
	var b := _button("", Callable())
	var refresh := func() -> void: b.text = "%s:  %s" % [label, "ON" if is_on.call() else "OFF"]
	b.pressed.connect(func() -> void:
		set_on.call(not is_on.call())
		refresh.call())
	refresh.call()


func _corner_button(parent: Control, text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(64.0, 56.0)
	b.add_theme_font_size_override("font_size", 22)
	b.pressed.connect(func() -> void: game._audio.play("click"))
	b.pressed.connect(on_press)
	parent.add_child(b)
	return b


func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = Neon.font()
	t.default_font_size = 26
	t.set_stylebox("panel", "PanelContainer", _style(Palette.PANEL, Color(Palette.CYAN, 0.6), 18, 28.0))
	t.set_stylebox("normal", "Button", _style(Palette.KEY, Color(Palette.CYAN, 0.45), 12, 14.0))
	t.set_stylebox("hover", "Button", _style(Palette.KEY.lightened(0.06), Palette.CYAN, 12, 14.0))
	t.set_stylebox("pressed", "Button", _style(Color(0.1, 0.32, 0.42), Palette.CYAN, 12, 14.0))
	t.set_stylebox("focus", "Button", _style(Color(0.0, 0.0, 0.0, 0.0), Color(Palette.YELLOW, 0.5), 12, 14.0))
	t.set_color("font_color", "Button", Palette.TEXT)
	t.set_color("font_hover_color", "Button", Palette.CYAN)
	t.set_color("font_pressed_color", "Button", Palette.YELLOW)
	t.set_color("font_focus_color", "Button", Palette.TEXT)
	t.set_stylebox("normal", "LineEdit", _style(Color(0.02, 0.03, 0.08), Color(Palette.CYAN, 0.6), 10, 14.0))
	t.set_stylebox("focus", "LineEdit", _style(Color(0.0, 0.0, 0.0, 0.0), Palette.YELLOW, 10, 14.0))
	t.set_color("font_color", "LineEdit", Palette.YELLOW)
	t.set_color("caret_color", "LineEdit", Palette.YELLOW)
	t.set_color("font_placeholder_color", "LineEdit", Color(Palette.DIM, 0.6))
	return t


func _style(bg: Color, border: Color, radius: int, pad: float) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(2)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	s.anti_aliasing = true
	return s
