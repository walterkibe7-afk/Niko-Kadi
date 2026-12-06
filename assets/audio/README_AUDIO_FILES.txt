Niko Kadi — Pre-Wired Audio Asset Checklist
===========================================
Place your custom audio files inside `res://assets/audio/` using the exact
filenames below. `AudioManager` (`scripts/audio/audio_manager.gd`) checks
`ResourceLoader.exists()` before loading, so missing files are safely ignored
until you drop them in.

Music Tracks (bus: Music — recommended looping .ogg)
----------------------------------------------------
- res://assets/audio/bgm_lobby.ogg       Warm acoustic / lounge loop for menus
- res://assets/audio/bgm_table.ogg       Focused rhythmic tabletop loop for matches

Sound Effects (bus: SFX — recommended .wav or .ogg)
---------------------------------------------------
- res://assets/audio/sfx_ui_click.wav    Crisp tactile button tap
- res://assets/audio/sfx_ui_back.wav     Soft back / dismiss tap
- res://assets/audio/sfx_card_play.wav   Card snap onto discard pile
- res://assets/audio/sfx_card_draw.wav   Card slide from draw pile
- res://assets/audio/sfx_card_shuffle.wav Initial deal / deck shuffle
- res://assets/audio/sfx_card_invalid.wav Subtle thud / shake on illegal move
- res://assets/audio/sfx_niko_kadi.wav   Bold chime when declaring Niko Kadi
- res://assets/audio/sfx_suit_pick.wav   Selection chime for Ace suit or call picker
- res://assets/audio/sfx_clock_tick.wav  Clock tick when active timer <= 15s
- res://assets/audio/sfx_victory.wav     Victory stinger on winning hand
- res://assets/audio/sfx_defeat.wav      Defeat stinger on match loss
