extends SceneTree

# Checks the song lists: every file is there and does not loop (a looping song would never
# hand over to the next), and the match shuffle never plays a song twice in a row.

const AudioScript := preload("res://scripts/audio/audio_manager.gd")

var _passed := true


func _ok(condition: bool, label: String) -> void:
	print(("PASS: " if condition else "FAIL: ") + label)
	_passed = _passed and condition


func _init() -> void:
	for place: String in AudioScript.PLAYLISTS:
		for song: Dictionary in AudioScript.PLAYLISTS[place]["songs"]:
			var stream := load(AudioScript.MUSIC_DIR + str(song["file"])) as AudioStreamMP3
			_ok(stream != null and not stream.loop and stream.get_length() > 30.0, "%s song %s is ready" % [place, song["file"]])

	var audio = AudioScript.new()
	_ok(audio._take_next_song("lobby")["file"] == "kadi_moja.mp3", "the game opens on its theme song")
	var last := ""
	var repeats := 0
	var uneven := 0
	for round_index in 200:
		var heard := {}
		for i in 3:
			var file: String = audio._take_next_song("table")["file"]
			repeats += int(file == last)
			heard[file] = true
			last = file
		uneven += int(heard.size() != 3)
	_ok(repeats == 0, "no match song plays twice in a row")
	_ok(uneven == 0, "every match song plays once before any repeats")
	audio.free()
	quit(0 if _passed else 1)
