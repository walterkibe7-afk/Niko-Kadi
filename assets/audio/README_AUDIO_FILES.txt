Niko Kadi — Pre-Wired Audio Asset Checklist
===========================================
Place your custom audio files inside `res://assets/audio/` using the exact
filenames below. `AudioManager` (`scripts/audio/audio_manager.gd`) checks
`ResourceLoader.exists()` before loading, so missing files are safely ignored
until you drop them in.

Music Tracks (bus: Music, folder: res://assets/audio/music/)
------------------------------------------------------------
Menus:
- kadi_moja.mp3               "Kadi Moja", the theme song. Always opens the game
- platinum_plucks.mp3         "Platinum Plucks"
Matches (shuffled, no repeats until all have played):
- forward_motion.mp3          "Forward Motion"
- log_drums_and_rhodes.mp3    "Log Drums & Rhodes"
- platinum_plucks_match.mp3   "Platinum Plucks (2)"

To add or swap a song, put the file in that folder and list it in PLAYLISTS in
audio_manager.gd. "gain" (in dB) evens out loudness between songs. Leave looping off
in the import settings: the game blends each song into the next by itself.

Sound Effects (bus: SFX — recommended .wav or .ogg)
---------------------------------------------------
- res://assets/audio/sfx_ui_click.wav    Crisp tactile button tap
- res://assets/audio/sfx_ui_back.wav     Soft back / dismiss tap
- res://assets/audio/sfx_card_play.wav   Recorded card deal / placement (CC0)
- res://assets/audio/sfx_card_draw.wav   Recorded card pickup (CC0)
- res://assets/audio/sfx_card_shuffle.wav Recorded deck shuffle (CC0)
- res://assets/audio/sfx_card_invalid.wav Subtle thud / shake on illegal move
- res://assets/audio/sfx_niko_kadi.wav   Bold chime when declaring Niko Kadi
- res://assets/audio/sfx_suit_pick.wav   Selection chime for Ace suit or call picker
- res://assets/audio/sfx_clock_tick.wav  Clock tick when active timer <= 15s
- res://assets/audio/sfx_victory.wav     Victory stinger on winning hand
- res://assets/audio/sfx_defeat.wav      Defeat stinger on match loss

The recorded card-movement SFX are CC0; see SFX_SOURCES.txt for source details.
Run scripts/sim/gen_sfx.gd to regenerate the other synthesized SFX. It leaves
the recorded card-movement files unchanged.
