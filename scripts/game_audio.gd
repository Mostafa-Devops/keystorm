class_name GameAudio
extends Node
## Sound effects and per-galaxy music. The files in res://audio/ are generated
## by tools/make_audio.py. Music crossfades when the galaxy changes; music and
## effects each have their own bus so they can be switched off separately.

const SFX := {
	"shoot": {db = -10.0, voices = 6},
	"ding": {db = -5.0, voices = 3},
	"miss": {db = -6.0, voices = 2},
	"explode": {db = -4.0, voices = 6},
	"explode_big": {db = -1.0, voices = 3},
	"hurt": {db = -1.0, voices = 2},
	"nova": {db = 0.0, voices = 1},
	"nova_ready": {db = -4.0, voices = 1},
	"warp": {db = -3.0, voices = 1},
	"arrive": {db = -2.0, voices = 1},
	"wave_clear": {db = -5.0, voices = 1},
	"start": {db = -4.0, voices = 1},
	"game_over": {db = -2.0, voices = 1},
	"click": {db = -6.0, voices = 2},
	"missile": {db = -9.0, voices = 6},
	"pickup": {db = -4.0, voices = 2},
	"power_on": {db = -3.0, voices = 2},
	"shield_block": {db = -2.0, voices = 2},
}
const MUSIC := ["frontier", "crimson", "emerald", "forge", "ice", "void"]  # Galaxies.LIST order
const MUSIC_DB := -8.0
const DUCK_DB := -10.0  # music is quieter while paused
const FADE := 1.2

var music_index := -1

var _players := {}
var _music: Array[AudioStreamPlayer] = []  # two, so tracks can crossfade
var _active := 0
var _fade: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # music and menu clicks continue while paused
	for bus in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
	for sfx_name: String in SFX:
		var p := AudioStreamPlayer.new()
		var path := "res://audio/sfx/%s.wav" % sfx_name
		if ResourceLoader.exists(path):
			p.stream = load(path)
		p.volume_db = SFX[sfx_name].db
		p.max_polyphony = SFX[sfx_name].voices
		p.bus = "SFX"
		add_child(p)
		_players[sfx_name] = p
	for i in 2:
		var m := AudioStreamPlayer.new()
		m.bus = "Music"
		m.volume_db = -80.0
		add_child(m)
		_music.append(m)


## Stops everything. Called a couple of frames before quitting so the audio
## server can release its playbacks (otherwise Godot reports them as leaked).
func stop_all() -> void:
	if _fade != null:
		_fade.kill()
	for p: AudioStreamPlayer in _players.values() + _music:
		p.stop()
		p.stream = null


func play(sfx_name: String, pitch := 1.0) -> void:
	var p: AudioStreamPlayer = _players.get(sfx_name)
	if p == null or p.stream == null:
		return
	p.pitch_scale = pitch
	p.play()


func loaded_count() -> int:
	return _players.values().filter(func(p: AudioStreamPlayer) -> bool: return p.stream != null).size()


## Crossfades to the galaxy's track (does nothing if it's already playing).
func play_music(index: int) -> void:
	index = posmod(index, MUSIC.size())
	if index == music_index and _music[_active].playing:
		return
	var stream := _music_stream(index)
	if stream == null:
		return
	music_index = index
	var old := _music[_active]
	_active = 1 - _active
	var fresh := _music[_active]
	fresh.stream = stream
	fresh.volume_db = -30.0
	fresh.play()
	_fade_to(fresh, MUSIC_DB, old)


func stop_music() -> void:
	music_index = -1
	_fade_to(_music[_active], -60.0, _music[_active])


func is_music_playing() -> bool:
	return _music[_active].playing


func set_music_on(on: bool) -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Music"), not on)


func set_sfx_on(on: bool) -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index("SFX"), not on)


func duck(on: bool) -> void:
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), DUCK_DB if on else 0.0)


func _fade_to(player: AudioStreamPlayer, db: float, then_stop: AudioStreamPlayer) -> void:
	if _fade != null:
		_fade.kill()
	_fade = create_tween().set_parallel()
	_fade.tween_property(player, "volume_db", db, FADE)
	if then_stop != player:
		_fade.tween_property(then_stop, "volume_db", -60.0, FADE)
	_fade.chain().tween_callback(func() -> void:
		if then_stop.volume_db <= -59.0:
			then_stop.stop())


func _music_stream(index: int) -> AudioStream:
	var path := "res://audio/music/%s.wav" % MUSIC[index]
	if not ResourceLoader.exists(path):
		return null
	var wav := load(path) as AudioStreamWAV
	if wav != null and wav.loop_mode == AudioStreamWAV.LOOP_DISABLED:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = roundi(wav.get_length() * wav.mix_rate)
	return wav
