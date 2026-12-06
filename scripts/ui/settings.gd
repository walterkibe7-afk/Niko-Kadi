class_name SettingsScreen
extends Control

signal back_requested
signal navigate_requested(screen_id: String)
signal replay_tutorial_requested


func _ready() -> void:
	_build_ui()


func _build_ui() -> void:
	var main_vbox := UrbanTheme.make_root_shell(self, "settings", 58)
	var hdr := UrbanTheme.make_header_panel("SETTINGS", "Dashboard", "SYSTEM", func() -> void: back_requested.emit())
	main_vbox.add_child(hdr["panel"])

	var body := UrbanTheme.make_scroll_body(main_vbox)
	var prog := get_node("/root/Progression")

	var audio_card := UrbanTheme.make_glass_card("base", 20, 22)
	body.add_child(audio_card["panel"])
	audio_card["vbox"].add_child(UrbanTheme.make_label("AUDIO MIX", 22, UrbanTheme.INK_ESPRESSO, "ui"))
	_add_slider(audio_card["vbox"], "Music Volume", int(prog.music_volume), func(v: int) -> void:
		prog.music_volume = v
		prog.save_progress()
		_sync_audio_volumes(prog)
	)
	_add_slider(audio_card["vbox"], "Card & Clock SFX", int(prog.sfx_volume), func(v: int) -> void:
		prog.sfx_volume = v
		prog.save_progress()
		_sync_audio_volumes(prog)
	)

	var sfx_test_row := HBoxContainer.new()
	sfx_test_row.add_theme_constant_override("separation", 10)
	audio_card["vbox"].add_child(sfx_test_row)

	var test_sfx_btn := UrbanTheme.make_button("Test Card SFX", "secondary", 56, 20, 20, "card_play")
	test_sfx_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sfx_test_row.add_child(test_sfx_btn)

	var test_niko_btn := UrbanTheme.make_button("Test Niko Cue", "terracotta", 56, 20, 20, "niko_kadi")
	test_niko_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sfx_test_row.add_child(test_niko_btn)

	var pref_card := UrbanTheme.make_glass_card("base", 20, 22)
	body.add_child(pref_card["panel"])
	pref_card["vbox"].add_child(UrbanTheme.make_label("GRAPHICS QUALITY", 19, UrbanTheme.INK_MUTED, "ui"))
	_add_segmented(pref_card["vbox"], ["Performance", "Balanced", "High"], str(prog.graphics_quality), "primary", func(val: String) -> void:
		prog.graphics_quality = val
		prog.save_progress()
	)

	pref_card["vbox"].add_child(UrbanTheme.make_label("LANGUAGE", 19, UrbanTheme.INK_MUTED, "ui"))
	_add_segmented(pref_card["vbox"], ["English", "Swahili", "French"], str(prog.language_name), "oxblood", func(val: String) -> void:
		prog.language_name = val
		prog.save_progress()
	)

	var act_card := UrbanTheme.make_glass_card("elevated", 20, 22)
	body.add_child(act_card["panel"])

	var rules_btn := UrbanTheme.make_button("Open How to Play / Rules Guide", "terracotta", 62, 22, 22)
	rules_btn.pressed.connect(func() -> void: navigate_requested.emit("rules"))
	act_card["vbox"].add_child(rules_btn)

	var replay_welcome := UrbanTheme.make_button("Replay Welcome Screen", "secondary", 60, 21, 22)
	replay_welcome.pressed.connect(func() -> void: navigate_requested.emit("welcome"))
	act_card["vbox"].add_child(replay_welcome)

	var replay_tut := UrbanTheme.make_button("Replay Dashboard Tutorial", "secondary", 60, 21, 22)
	replay_tut.pressed.connect(func() -> void: replay_tutorial_requested.emit())
	act_card["vbox"].add_child(replay_tut)

	var reset_btn := UrbanTheme.make_button("Logout / Reset Onboarding", "oxblood", 60, 21, 22)
	reset_btn.pressed.connect(func() -> void:
		prog.reset_session()
		navigate_requested.emit("welcome")
	)
	act_card["vbox"].add_child(reset_btn)

	var footer := PanelContainer.new()
	footer.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(Color(UrbanTheme.BG_WARM_CREAM, 0.96), UrbanTheme.INK_ESPRESSO, 0, 2, 0.0))
	main_vbox.add_child(footer)
	var fm := MarginContainer.new()
	fm.add_theme_constant_override("margin_left", 20)
	fm.add_theme_constant_override("margin_right", 20)
	fm.add_theme_constant_override("margin_top", 14)
	fm.add_theme_constant_override("margin_bottom", 22)
	footer.add_child(fm)
	var ret := UrbanTheme.make_button("RETURN TO DASHBOARD", "primary", 66, 23, 24, "ui_back")
	ret.pressed.connect(func() -> void: back_requested.emit())
	fm.add_child(ret)


func _sync_audio_volumes(prog: Node) -> void:
	var audio := get_node_or_null("/root/Audio")
	if audio != null and audio.has_method("apply_volumes"):
		audio.apply_volumes(int(prog.music_volume), int(prog.sfx_volume))


func _add_slider(parent: VBoxContainer, label_txt: String, init_val: int, on_change: Callable) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var lbl := UrbanTheme.make_label(label_txt, 21, UrbanTheme.INK_UMBER, "body")
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)
	var pct := UrbanTheme.make_label("%d%%" % init_val, 22, UrbanTheme.INK_ESPRESSO, "condensed")
	row.add_child(pct)

	var slider := HSlider.new()
	slider.custom_minimum_size = Vector2(0, 44)
	slider.min_value = 0
	slider.max_value = 100
	slider.value = float(init_val)
	slider.value_changed.connect(func(v: float) -> void:
		pct.text = "%d%%" % int(v)
		on_change.call(int(v))
	)
	parent.add_child(slider)


func _add_segmented(parent: VBoxContainer, opts: Array, active_val: String, active_variant: String, on_pick: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var btns: Array[Button] = []
	for o in opts:
		var val: String = str(o)
		var btn := UrbanTheme.make_button(val, active_variant if val == active_val else "ghost", 56, 20, 20)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btns.append(btn)
		btn.pressed.connect(func() -> void:
			for b in btns:
				UrbanTheme.apply_button_variant(b, active_variant if b == btn else "ghost", 20)
			on_pick.call(val)
		)
		row.add_child(btn)
