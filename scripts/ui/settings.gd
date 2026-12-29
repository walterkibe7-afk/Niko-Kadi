class_name SettingsScreen
extends Control

signal back_requested
signal navigate_requested(screen_id: String)
signal replay_tutorial_requested


func _ready() -> void:
	_build_ui()


func _build_ui() -> void:
	var main_vbox := UrbanTheme.make_root_shell(self, "settings")
	var hdr := UrbanTheme.make_header_panel("Settings", "Play", "", func() -> void: back_requested.emit())
	main_vbox.add_child(hdr["panel"])

	var body := UrbanTheme.make_scroll_body(main_vbox)
	var prog := get_node("/root/Progression")

	body.add_child(UrbanTheme.make_label("Sound", 30, UrbanTheme.INK_ESPRESSO, "display"))
	var audio_card := UrbanTheme.make_glass_card("elevated", 24, 24)
	body.add_child(audio_card["panel"])
	_add_slider(audio_card["vbox"], "Music", int(prog.music_volume), func(v: int) -> void:
		prog.music_volume = v
		_sync_audio_volumes(prog)
	, func() -> void: prog.save_progress())
	# Letting go of the slider plays a card, so the new volume can be heard
	_add_slider(audio_card["vbox"], "Cards and clock", int(prog.sfx_volume), func(v: int) -> void:
		prog.sfx_volume = v
		_sync_audio_volumes(prog)
	, func() -> void:
		prog.save_progress()
		UrbanTheme.play_ui_sfx(self, "card_play")
	)

	body.add_child(UrbanTheme.make_label("Help", 30, UrbanTheme.INK_ESPRESSO, "display"))
	var tips_card := UrbanTheme.make_glass_card("elevated", 20, 24)
	body.add_child(tips_card["panel"])
	var tips_row := HBoxContainer.new()
	tips_row.add_theme_constant_override("separation", 16)
	tips_card["vbox"].add_child(tips_row)
	var tips_col := VBoxContainer.new()
	tips_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tips_col.add_theme_constant_override("separation", 0)
	tips_row.add_child(tips_col)
	tips_col.add_child(UrbanTheme.make_label("Tips during matches", 27, UrbanTheme.INK_ESPRESSO, "ui"))
	var tips_desc := UrbanTheme.make_label("Each rule is explained the first time it comes up. Never in ranked.", 22, UrbanTheme.INK_MUTED, "body")
	tips_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tips_col.add_child(tips_desc)
	var tips_btn := UrbanTheme.make_button("", "primary", 64, 25, 22)
	tips_btn.custom_minimum_size.x = 112
	tips_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tips_row.add_child(tips_btn)
	var show_state := func() -> void:
		tips_btn.text = "On" if prog.match_tips else "Off"
		UrbanTheme.apply_button_variant(tips_btn, "terracotta" if prog.match_tips else "ghost", 22)
	show_state.call()
	tips_btn.pressed.connect(func() -> void:
		prog.match_tips = not prog.match_tips
		# Turning tips on again starts them from the beginning
		if prog.match_tips:
			prog.seen_tips = PackedStringArray()
		prog.save_progress()
		show_state.call()
	)

	body.add_child(UrbanTheme.make_link_card("bulb", "Play the guided match", "Learn the rules against an easy bot", func() -> void: navigate_requested.emit("guided_match")))
	body.add_child(UrbanTheme.make_link_card("book", "Rules", "What every card does", func() -> void: navigate_requested.emit("rules")))
	body.add_child(UrbanTheme.make_link_card("play", "Tour of the main screen", "Three quick stops", func() -> void: replay_tutorial_requested.emit()))


func _sync_audio_volumes(prog: Node) -> void:
	var audio := get_node_or_null("/root/Audio")
	if audio != null and audio.has_method("apply_volumes"):
		audio.apply_volumes(int(prog.music_volume), int(prog.sfx_volume))


func _add_slider(parent: VBoxContainer, label_txt: String, init_val: int, on_change: Callable, on_release: Callable) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var lbl := UrbanTheme.make_label(label_txt, 26, UrbanTheme.INK_ESPRESSO, "ui")
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)
	var pct := UrbanTheme.make_label("%d%%" % init_val, 26, UrbanTheme.ACCENT_TERRACOTTA, "condensed")
	row.add_child(pct)

	var slider := HSlider.new()
	slider.custom_minimum_size = Vector2(0, 64)
	slider.min_value = 0
	slider.max_value = 100
	slider.value = float(init_val)
	var track := UrbanTheme.make_panel_style(Color(UrbanTheme.INK_ESPRESSO, 0.16), Color.TRANSPARENT, 8, 0, 0.0)
	track.content_margin_top = 8
	track.content_margin_bottom = 8
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = UrbanTheme.ACCENT_TERRACOTTA
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill)
	var knob := _knob_texture()
	for icon_name in ["grabber", "grabber_highlight"]:
		slider.add_theme_icon_override(icon_name, knob)
	slider.value_changed.connect(func(v: float) -> void:
		pct.text = "%d%%" % int(v)
		on_change.call(int(v))
	)
	slider.drag_ended.connect(func(_changed: bool) -> void: on_release.call())
	parent.add_child(slider)


# The engine's default knob is too small to grab with a thumb.
func _knob_texture() -> Texture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.70, 0.74, 0.94, 1.0])
	gradient.colors = PackedColorArray([
		UrbanTheme.SURFACE_IVORY, UrbanTheme.SURFACE_IVORY, UrbanTheme.ACCENT_TERRACOTTA_LIP,
		UrbanTheme.ACCENT_TERRACOTTA_LIP, Color(UrbanTheme.ACCENT_TERRACOTTA_LIP, 0.0),
	])
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 44
	tex.height = 44
	return tex
