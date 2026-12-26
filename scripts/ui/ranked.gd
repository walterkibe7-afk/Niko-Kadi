class_name RankedScreen
extends Control

signal back_requested
signal navigate_requested(screen_id: String)
signal solo_table_requested

var _searching: bool = false
var _queue_btn: Button
var _queue_hint: Label
var _net: Node


func _ready() -> void:
	_net = get_node("/root/Net")
	_build_ui()
	_net.connection_status_changed.connect(_on_connection_status_changed)
	_net.waiting_for_opponent.connect(_on_waiting_for_opponent)
	_net.match_start_received.connect(_on_match_start_received)
	_net.network_error.connect(_on_network_error)


func _exit_tree() -> void:
	if _net == null:
		return
	if _searching:
		_net.disconnect_all()
	if _net.connection_status_changed.is_connected(_on_connection_status_changed):
		_net.connection_status_changed.disconnect(_on_connection_status_changed)
	if _net.waiting_for_opponent.is_connected(_on_waiting_for_opponent):
		_net.waiting_for_opponent.disconnect(_on_waiting_for_opponent)
	if _net.match_start_received.is_connected(_on_match_start_received):
		_net.match_start_received.disconnect(_on_match_start_received)
	if _net.network_error.is_connected(_on_network_error):
		_net.network_error.disconnect(_on_network_error)


func _build_ui() -> void:
	var main_vbox := UrbanTheme.make_root_shell(self, "ranked", 56)
	var hdr := UrbanTheme.make_header_panel("RANKED CIRCUIT", "Hub", "SEASON 01", func() -> void: back_requested.emit())
	main_vbox.add_child(hdr["panel"])

	var body := UrbanTheme.make_scroll_body(main_vbox)
	var prog := get_node("/root/Progression")
	var rp := int(prog.rank_points)
	var r_matches := int(prog.ranked_matches)
	var r_wins := int(prog.ranked_wins)
	var streak := int(prog.best_win_streak)
	var tier := UrbanTheme.get_tier_for_rp(rp)
	var win_rate := int(round(float(r_wins) * 100.0 / float(r_matches))) if r_matches > 0 else 0

	var hero := UrbanTheme.make_badged_card("CURRENT DIVISION", "oxblood", "oxblood", 22, 24)
	body.add_child(hero["root"])
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 16)
	hero["vbox"].add_child(hrow)

	var crest := PanelContainer.new()
	crest.custom_minimum_size = Vector2(84, 84)
	crest.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(tier["bg"], tier["accent"], 42, 3, 0.0))
	hrow.add_child(crest)
	var crest_lbl := UrbanTheme.make_label("♛\n%s" % str(tier["code"]), 24, tier["accent"], "condensed")
	crest_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crest_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	crest.add_child(crest_lbl)

	var hcol := VBoxContainer.new()
	hcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hcol.add_theme_constant_override("separation", 6)
	hrow.add_child(hcol)
	var drow := HBoxContainer.new()
	hcol.add_child(drow)
	var div_lbl := UrbanTheme.make_label(str(tier["name"]).to_upper(), 36, UrbanTheme.INK_ESPRESSO, "display")
	div_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	drow.add_child(div_lbl)
	drow.add_child(UrbanTheme.make_label("%d RP" % rp, 28, UrbanTheme.INK_ESPRESSO, "condensed"))

	var span := float(maxi(1, int(tier["max_rp"]) - int(tier["min_rp"])))
	hcol.add_child(UrbanTheme.make_progress_bar(float(rp - int(tier["min_rp"])) * 100.0 / span, UrbanTheme.ACCENT_OXBLOOD, 14))
	hcol.add_child(UrbanTheme.make_label("%d RP TO PROMOTION" % maxi(0, int(tier["max_rp"]) + 1 - rp), 18, UrbanTheme.INK_MUTED, "condensed"))

	body.add_child(UrbanTheme.make_label("TIER PROGRESSION", 20, UrbanTheme.INK_UMBER, "ui"))
	var tgrid := GridContainer.new()
	tgrid.columns = 6
	tgrid.add_theme_constant_override("h_separation", 8)
	body.add_child(tgrid)

	for t in UrbanTheme.RANKED_TIERS:
		var unlocked := rp >= int(t["min_rp"])
		var is_cur := str(t["id"]) == str(tier["id"])
		var tpanel := PanelContainer.new()
		tpanel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tpanel.custom_minimum_size = Vector2(0, 84)
		tpanel.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(
			UrbanTheme.SURFACE_IVORY if is_cur else (UrbanTheme.GLASS_CREAM if unlocked else Color(UrbanTheme.BG_WARM_CREAM, 0.65)),
			UrbanTheme.ACCENT_OXBLOOD if is_cur else UrbanTheme.INK_ESPRESSO,
			16, 2, 0.0
		))
		tgrid.add_child(tpanel)
		var tc := VBoxContainer.new()
		tc.alignment = BoxContainer.ALIGNMENT_CENTER
		tpanel.add_child(tc)
		var cl := UrbanTheme.make_label(str(t["code"]), 22, t["accent"], "condensed")
		cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tc.add_child(cl)
		var nl := UrbanTheme.make_label(str(t["name"]), 16, UrbanTheme.INK_ESPRESSO if unlocked else UrbanTheme.INK_MUTED, "ui")
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tc.add_child(nl)

	var stat_well := UrbanTheme.make_inset_well(16, 20)
	body.add_child(stat_well["panel"])
	var sgrid := GridContainer.new()
	sgrid.columns = 3
	sgrid.add_theme_constant_override("h_separation", 12)
	stat_well["vbox"].add_child(sgrid)
	for st in [["WIN RATE", "%d%%" % win_rate], ["MATCHES", str(r_matches)], ["BEST STREAK", str(streak)]]:
		var box := VBoxContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		sgrid.add_child(box)
		var lbl_k := UrbanTheme.make_label(st[0], 16, UrbanTheme.INK_MUTED, "ui")
		lbl_k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(lbl_k)
		var lbl_v := UrbanTheme.make_label(st[1], 34, UrbanTheme.INK_ESPRESSO, "condensed")
		lbl_v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(lbl_v)

	var qcard := UrbanTheme.make_glass_card("elevated", 20, 24)
	body.add_child(qcard["panel"])
	_queue_btn = UrbanTheme.make_button("⚔  FIND RANKED MATCH", "oxblood", 68, 24, 26)
	_queue_btn.pressed.connect(_on_toggle_queue)
	qcard["vbox"].add_child(_queue_btn)

	_queue_hint = UrbanTheme.make_label("10:00 ChessClock · Lag Credit · Competitive RP Ladder", 19, UrbanTheme.INK_MUTED, "body")
	_queue_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	qcard["vbox"].add_child(_queue_hint)

	main_vbox.add_child(UrbanTheme.make_bottom_nav("ranked", func(id: String) -> void: navigate_requested.emit(id)))


func _on_toggle_queue() -> void:
	if _searching:
		_searching = false
		_net.disconnect_all()
		_queue_btn.text = "⚔  FIND RANKED MATCH"
		UrbanTheme.apply_button_variant(_queue_btn, "oxblood", 26)
		_queue_hint.text = "10:00 ChessClock · Lag Credit · Competitive RP Ladder"
		return

	_searching = true
	_queue_btn.text = "Cancel Queue"
	UrbanTheme.apply_button_variant(_queue_btn, "ghost", 26)
	_queue_hint.text = "Connecting to ranked matchmaking..."
	_net.connect_online("ranked")


func _on_connection_status_changed(status_text: String, is_connected: bool) -> void:
	if not _searching:
		return
	if is_connected:
		_queue_hint.text = "Connected — searching for a ranked opponent..."
	elif not status_text.begins_with("Connecting"):
		_queue_hint.text = status_text


func _on_waiting_for_opponent(message: String) -> void:
	if _searching:
		_queue_hint.text = message


func _on_network_error(message: String) -> void:
	if _searching:
		_queue_hint.text = message


func _on_match_start_received(setup: MatchSetup) -> void:
	_searching = false
	if setup.is_ranked:
		setup.bot_difficulty = "hard"
	Dashboard.set_match_setup(setup)
	solo_table_requested.emit()
