extends SceneTree

# One-shot generator: writes the synthesized UI and alert SFX to res://assets/audio/.
# Card movement recordings are sourced; see res://assets/audio/SFX_SOURCES.txt.
# Run: godot --headless --path . --script res://scripts/sim/gen_sfx.gd

const OUT_DIR := "res://assets/audio"
const MIX_RATE := 44100


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))

	_save("sfx_ui_click.wav", _tone_sweep(900.0, 1250.0, 0.045, 0.35, 18.0))
	_save("sfx_ui_back.wav", _tone_sweep(580.0, 340.0, 0.065, 0.32, 16.0))
	_save("sfx_card_invalid.wav", _double_buzz(175.0, 135.0, 0.16, 0.40))
	_save("sfx_niko_kadi.wav", _chime([523.25, 659.25, 783.99, 1046.5], 0.075, 0.28, 0.45))
	_save("sfx_suit_pick.wav", _chime([587.33, 880.0], 0.055, 0.16, 0.38))
	_save("sfx_clock_tick.wav", _tone_sweep(1400.0, 950.0, 0.025, 0.28, 30.0))
	_save("sfx_victory.wav", _chime([523.25, 659.25, 783.99, 1046.5], 0.11, 0.42, 0.45))
	_save("sfx_defeat.wav", _chime([392.0, 349.23, 311.13, 261.63], 0.13, 0.45, 0.40))

	print("SFX_GENERATED -> %s" % OUT_DIR)
	quit(0)


func _save(filename: String, samples: PackedFloat32Array) -> void:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		var clamped := clampf(samples[i], -1.0, 1.0)
		bytes.encode_s16(i * 2, roundi(clamped * 32767.0))

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = bytes

	var path := OUT_DIR.path_join(filename)
	var err := wav.save_to_wav(ProjectSettings.globalize_path(path))
	assert(err == OK, "Failed saving %s (err=%d)" % [path, err])


func _tone_sweep(f0: float, f1: float, dur: float, amp: float, decay: float) -> PackedFloat32Array:
	var n := int(dur * MIX_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / MIX_RATE
		var u := float(i) / float(maxi(1, n - 1))
		var freq := lerpf(f0, f1, u)
		phase += TAU * freq / MIX_RATE
		var env := exp(-t * decay) * minf(1.0, t * 200.0)
		out[i] = sin(phase) * env * amp
	return out


func _double_buzz(f0: float, f1: float, dur: float, amp: float) -> PackedFloat32Array:
	var n := int(dur * MIX_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / MIX_RATE
		var u := float(i) / float(maxi(1, n - 1))
		var freq := f0 if u < 0.45 else f1
		var gap := 0.0 if (u >= 0.40 and u < 0.50) else 1.0
		var wave := 0.6 * sin(TAU * freq * t) + 0.4 * sin(TAU * freq * 2.0 * t)
		out[i] = wave * gap * exp(-t * 8.0) * amp
	return out


func _chime(notes: Array, step_dur: float, tail_dur: float, amp: float) -> PackedFloat32Array:
	var total := float(notes.size() - 1) * step_dur + tail_dur
	var n := int(total * MIX_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for idx in notes.size():
		var start_s := float(idx) * step_dur
		var freq := float(notes[idx])
		var start_i := int(start_s * MIX_RATE)
		for i in range(start_i, n):
			var t := float(i - start_i) / MIX_RATE
			var env := exp(-t * 7.5) * minf(1.0, t * 140.0)
			var tone := 0.75 * sin(TAU * freq * t) + 0.25 * sin(TAU * freq * 2.0 * t)
			out[i] += tone * env * (amp / sqrt(float(notes.size())))
	return out
