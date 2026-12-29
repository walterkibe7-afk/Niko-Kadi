class_name AudioManager
extends Node

## Music and sound effects.
##
## Music is grouped by place ("lobby" for the menus, "table" for matches). Songs blend into
## each other instead of stopping and starting, sit at the same loudness, and dip for a
## moment when a big sound such as "Niko Kadi" plays.

const BUS_MUSIC := "Music"
const BUS_SFX := "SFX"

const MUSIC_DIR := "res://assets/audio/music/"

# "gain" evens out how loud each recording is (measured average brought to -16 dB; the match
# songs sit another 2 dB lower so cards and the clock stay clear). "shuffle" off keeps the
# listed order, so the game always opens on its theme song.
const PLAYLISTS := {
	"lobby": {
		"shuffle": false,
		"songs": [
			{"file": "kadi_moja.mp3", "gain": -1.0},
			{"file": "platinum_plucks.mp3", "gain": 0.0},
		],
	},
	"table": {
		"shuffle": true,
		"songs": [
			{"file": "forward_motion.mp3", "gain": -1.5},
			{"file": "log_drums_and_rhodes.mp3", "gain": -3.5},
			{"file": "platinum_plucks_match.mp3", "gain": -5.5},
		],
	},
}

const FADE_FIRST := 2.0  # music arriving out of silence
const FADE_PLACE := 1.5  # menu to match and back
const FADE_SONG := 5.0  # the end of one song into the next
const PREPARE_SECONDS := 15.0  # load the next song this long before it is needed

# Sounds the music makes room for, and by how many dB
const DUCK_DB := {"niko_kadi": -8.0, "victory": -12.0, "defeat": -12.0}
const DUCK_ATTACK := 0.08
const DUCK_RELEASE := 0.9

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

# One song being played. Three of them, so quickly leaving a match in the middle of a
# blend still fades instead of cutting off.
class MusicDeck:
	var player: AudioStreamPlayer
	var song := ""
	var gain := 0.0
	var level := 0.0
	var target := 0.0
	var fade_seconds := 1.0


var _decks: Array[MusicDeck] = []
var _active: MusicDeck = null
var _place: String = ""
var _queues: Dictionary = {}  # place -> songs still to play this round
var _last_song: Dictionary = {}  # place -> file name
var _resume: Dictionary = {}  # place -> {"song", "position"}
var _next_song: Dictionary = {}  # chosen and loading ahead of the blend
var _waiting: Dictionary = {}  # {"song", "fade", "position"}: starts as soon as its file is loaded
var _duck_db := 0.0
var _duck_target := 0.0
var _duck_hold := 0.0

var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_cursor: int = 0
var _stream_cache: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if DisplayServer.get_name() == "headless":
		set_process(false)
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
	for i in range(3):
		var deck := MusicDeck.new()
		deck.player = AudioStreamPlayer.new()
		deck.player.name = "MusicDeck_%d" % i
		deck.player.bus = BUS_MUSIC
		add_child(deck.player)
		_decks.append(deck)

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


# Moves the music to a place. Asking for the place already playing changes nothing, so a
# rematch or a new menu page never restarts the song.
func play_music(place: String) -> void:
	if _decks.is_empty() or place == _place or not PLAYLISTS.has(place):
		return
	var fade := FADE_FIRST if _active == null else FADE_PLACE
	_remember_position()
	_return_next_song()
	_place = place
	# The menus pick up where they left off. Every match starts on a fresh song.
	var saved: Dictionary = _resume.get(place, {})
	if place == "lobby" and not saved.is_empty():
		_start_song(saved["song"], fade, float(saved["position"]))
	else:
		_start_song(_take_next_song(place), fade)


func stop_music() -> void:
	_remember_position()
	_return_next_song()
	_waiting = {}
	_place = ""
	_active = null
	for deck in _decks:
		deck.target = 0.0
		deck.fade_seconds = FADE_PLACE


func _remember_position() -> void:
	if _active == null or not _active.player.playing:
		return
	for song: Dictionary in PLAYLISTS[_place]["songs"]:
		if song["file"] == _active.song:
			_resume[_place] = {"song": song, "position": _active.player.get_playback_position()}


# A song picked but never heard goes back to the front of its list.
func _return_next_song() -> void:
	if not _waiting.is_empty():
		# A song picking up where it left off never came from the list
		if float(_waiting["position"]) == 0.0:
			(_queues[_place] as Array).push_front(_waiting["song"])
		_waiting = {}
	if not _next_song.is_empty():
		(_queues[_place] as Array).push_front(_next_song)
		_next_song = {}


# Every song once before any repeats, and never the same one twice in a row.
func _take_next_song(place: String) -> Dictionary:
	var queue: Array = _queues.get(place, [])
	if queue.is_empty():
		queue = (PLAYLISTS[place]["songs"] as Array).duplicate()
		if PLAYLISTS[place]["shuffle"]:
			queue.shuffle()
			if queue.size() > 1 and queue[0]["file"] == _last_song.get(place, ""):
				queue.push_back(queue.pop_front())
	var song: Dictionary = queue.pop_front()
	_queues[place] = queue
	_last_song[place] = song["file"]
	return song


# Songs are several megabytes, so they load in the background instead of freezing the game.
func _start_song(song: Dictionary, fade_seconds: float, from_position: float = 0.0) -> void:
	_waiting = {"song": song, "fade": fade_seconds, "position": from_position}
	var path := MUSIC_DIR + str(song["file"])
	if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		ResourceLoader.load_threaded_request(path)


func _start_waiting_song() -> void:
	if _waiting.is_empty():
		return
	var song: Dictionary = _waiting["song"]
	if ResourceLoader.load_threaded_get_status(MUSIC_DIR + str(song["file"])) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	var fade_seconds: float = _waiting["fade"]
	var from_position: float = _waiting["position"]
	_waiting = {}
	for other in _decks:
		other.target = 0.0
		other.fade_seconds = fade_seconds
	_active = null
	var stream := _load_song(MUSIC_DIR + str(song["file"]))
	if stream == null:
		push_warning("Music file missing: " + str(song["file"]))
		return
	var deck := _decks[0]
	for other in _decks:
		if other.level < deck.level:
			deck = other
	deck.song = song["file"]
	deck.gain = song["gain"]
	deck.level = 0.0
	deck.target = 1.0
	deck.player.stream = stream
	deck.player.volume_db = -80.0
	deck.player.play(from_position)
	_active = deck


# Not kept in _stream_cache: only the songs in use stay in memory.
func _load_song(path: String) -> AudioStream:
	if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		return ResourceLoader.load_threaded_get(path) as AudioStream
	return load(path) as AudioStream if ResourceLoader.exists(path) else null


func _process(delta: float) -> void:
	_start_waiting_song()
	_blend_into_next_song()
	_update_duck(delta)
	for deck in _decks:
		if not deck.player.playing:
			deck.level = 0.0
			continue
		deck.level = move_toward(deck.level, deck.target, delta / deck.fade_seconds)
		if deck.level <= 0.0 and deck.target <= 0.0:
			deck.player.stop()
			deck.player.stream = null
			continue
		# A sine curve keeps the total loudness steady while two songs overlap
		deck.player.volume_db = linear_to_db(maxf(sin(deck.level * PI / 2.0), 0.0001)) + deck.gain + _duck_db


func _blend_into_next_song() -> void:
	if _active == null or not _waiting.is_empty():
		return
	var left := 0.0
	if _active.player.playing:
		left = _active.player.stream.get_length() - _active.player.get_playback_position()
	if left <= PREPARE_SECONDS and _next_song.is_empty():
		_next_song = _take_next_song(_place)
		ResourceLoader.load_threaded_request(MUSIC_DIR + str(_next_song["file"]))
	if left <= FADE_SONG:
		var song := _next_song
		_next_song = {}
		_start_song(song, FADE_SONG)


func _update_duck(delta: float) -> void:
	if _duck_hold > 0.0:
		_duck_hold -= delta
		_duck_db = move_toward(_duck_db, _duck_target, absf(_duck_target) * delta / DUCK_ATTACK)
	elif _duck_db < 0.0:
		_duck_db = move_toward(_duck_db, 0.0, absf(_duck_target) * delta / DUCK_RELEASE)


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
	if DUCK_DB.has(cue_id):
		_duck_target = minf(float(DUCK_DB[cue_id]), _duck_target if _duck_hold > 0.0 else 0.0)
		_duck_hold = maxf(_duck_hold, stream.get_length())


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
