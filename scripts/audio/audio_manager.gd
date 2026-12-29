class_name AudioManager
extends Node

const BUS_MUSIC := "Music"
const BUS_SFX := "SFX"

const TRACK_PATHS := {
	"lobby": ["res://assets/audio/bgm_lobby.ogg"],
	# In-match gameplay music: instrumental tracks labeled to play while playing.
	"table": [
		"res://Forward Motion.mp3",
		"res://Log Drums & Rhodes.mp3",
		"res://Platinum Plucks (2).mp3",
	],
}

const SFX_PATHS := {
	"ui_click": "res://assets/audio/sfx_ui_click.wav",
	"ui_back": "res://assets/audio/sfx_ui_back.wav",
	"card_play": "res://assets/audio/sfx_card_play.wav",
	"card_draw": "res://assets/audio/sfx_card_draw.wav",
	"card_shuffle": "res://assets/audio/sfx_card_shuffle.wav",
	"card_invalid": "res://assets/audio/sfx_card_invalid.wav",
	"niko_kadi": "res://assets/audio/sfx_niko_kadi.wav",
	"suit_pick": "res://assets/audio/sfx_suit_pick.wav",
	"clock_tick": "res://assets/audio/sfx_clock_tick.wav",
	"victory": "res://assets/audio/sfx_victory.wav",
	"defeat": "res://assets/audio/sfx_defeat.wav",
}

var _music_player: AudioStreamPlayer
var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_cursor: int = 0
var _current_track: String = ""
var _current_playlist: Array = []
var _playlist_index: int = 0
var _stream_cache: Dictionary = {}


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_ensure_audio_buses()
	_build_players()
	apply_volumes_from_progress()


func _ensure_audio_buses() -> void:
	if DisplayServer.get_name() == "headless":
		return
	for bus_name in [BUS_MUSIC, BUS_SFX]:
		if AudioServer.get_bus_index(bus_name) == -1:
			var idx := AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")


func _build_players() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MusicPlayer"
	_music_player.bus = BUS_MUSIC
	_music_player.finished.connect(_on_music_finished)
	add_child(_music_player)

	for i in range(8):
		var p := AudioStreamPlayer.new()
		p.name = "SfxPlayer_%d" % i
		p.bus = BUS_SFX
		add_child(p)
		_sfx_pool.append(p)


func apply_volumes_from_progress() -> void:
	var prog := get_node_or_null("/root/Progression")
	if prog == null:
		apply_volumes(70, 85)
		return
	apply_volumes(int(prog.music_volume), int(prog.sfx_volume))


func apply_volumes(music_pct: int, sfx_pct: int) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_set_bus_volume(BUS_MUSIC, music_pct)
	_set_bus_volume(BUS_SFX, sfx_pct)


func _set_bus_volume(bus_name: String, pct: int) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	var clamped := clampi(pct, 0, 100)
	AudioServer.set_bus_mute(idx, clamped == 0)
	if clamped > 0:
		AudioServer.set_bus_volume_db(idx, linear_to_db(float(clamped) / 100.0))


func play_music(track_id: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if track_id == _current_track and _music_player != null and _music_player.playing:
		return
	_current_track = track_id
	var tracks: Array = TRACK_PATHS.get(track_id, [])
	_current_playlist = tracks.duplicate()
	_playlist_index = 0
	if _current_playlist.size() > 1:
		_playlist_index = randi() % _current_playlist.size()
	_play_next_track()


func _play_next_track() -> void:
	if _music_player == null or _current_playlist.is_empty():
		return
	for offset in range(_current_playlist.size()):
		var index := (_playlist_index + offset) % _current_playlist.size()
		var stream := _load_stream(str(_current_playlist[index]))
		if stream != null:
			_playlist_index = (index + 1) % _current_playlist.size()
			_music_player.stream = stream
			_music_player.play()
			return
	_music_player.stop()


func _on_music_finished() -> void:
	if _current_track.is_empty():
		return
	_play_next_track()


func stop_music() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_current_track = ""
	_current_playlist = []
	_playlist_index = 0
	if _music_player != null:
		_music_player.stop()


func play_sfx(cue_id: String, pitch_variance: float = 0.04) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var path: String = str(SFX_PATHS.get(cue_id, ""))
	var stream := _load_stream(path)
	if stream == null or _sfx_pool.is_empty():
		return
	var player := _sfx_pool[_sfx_cursor]
	_sfx_cursor = (_sfx_cursor + 1) % _sfx_pool.size()
	player.stream = stream
	player.pitch_scale = randf_range(1.0 - pitch_variance, 1.0 + pitch_variance) if pitch_variance > 0.0 else 1.0
	player.play()


func _load_stream(path: String) -> AudioStream:
	if DisplayServer.get_name() == "headless":
		return null
	if path.is_empty():
		return null
	if _stream_cache.has(path):
		return _stream_cache[path] as AudioStream
	if not ResourceLoader.exists(path):
		return null
	var loaded := load(path) as AudioStream
	if loaded != null:
		_stream_cache[path] = loaded
	return loaded
