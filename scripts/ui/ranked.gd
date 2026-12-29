class_name RankedScreen
extends Control

signal back_requested
signal navigate_requested(screen_id: String)
signal solo_table_requested

const Ratings := preload("res://scripts/server/server_ranked_ratings.gd")

# Kept while the app runs, so "New opponent" looks for the same kind of table
static var _table_size: int = 2

# Set before the screen opens to go straight back into the queue after a match
var auto_queue: bool = false

var _searching: bool = false
var _size_buttons: Array[Button] = []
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
	if auto_queue:
		_on_toggle_queue()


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
	var main_vbox := UrbanTheme.make_root_shell(self, "ranked")
	var hdr := UrbanTheme.make_header_panel("Ranked", "Play", "", func() -> void: back_requested.emit())
	main_vbox.add_child(hdr["panel"])

	var body := UrbanTheme.make_scroll_body(main_vbox)
	var prog := get_node("/root/Progression")
	var rp := int(prog.rank_points)
	var r_matches := int(prog.ranked_matches)
	var r_wins := int(prog.ranked_wins)
	var streak := int(prog.best_win_streak)
	var tier := UrbanTheme.get_tier_for_rp(rp)
	var win_rate := int(round(float(r_wins) * 100.0 / float(r_matches))) if r_matches > 0 else 0

	var hero := UrbanTheme.make_glass_card("dark", 26, 26)
	body.add_child(hero["panel"])
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 16)
	hero["vbox"].add_child(hrow)

	var crest := PanelContainer.new()
	crest.custom_minimum_size = Vector2(110, 110)
	crest.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	crest.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(tier["bg"], tier["accent"], 55, 5, 0.0))
	hrow.add_child(crest)
	crest.add_child(UrbanTheme.make_icon("trophy", 58, tier["accent"]))

	var hcol := VBoxContainer.new()
	hcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hcol.add_theme_constant_override("separation", 6)
	hrow.add_child(hcol)
	var drow := HBoxContainer.new()
	hcol.add_child(drow)
	var div_lbl := UrbanTheme.make_label(str(tier["name"]), 48, UrbanTheme.SURFACE_IVORY, "display")
	div_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	drow.add_child(div_lbl)
	drow.add_child(UrbanTheme.make_label("%d points" % rp, 28, UrbanTheme.AMBER_TEXT, "condensed"))

	var span := float(maxi(1, int(tier["max_rp"]) - int(tier["min_rp"])))
	var bar := UrbanTheme.make_progress_bar(float(rp - int(tier["min_rp"])) * 100.0 / span, UrbanTheme.GOLD_BRIGHT, 18)
	bar.add_theme_stylebox_override("background", UrbanTheme.make_panel_style(Color(1, 1, 1, 0.16), Color.TRANSPARENT, 9, 0, 0.0))
	hcol.add_child(bar)
	hcol.add_child(UrbanTheme.make_label("%d points to the next rank" % maxi(0, int(tier["max_rp"]) + 1 - rp), 24, UrbanTheme.IVORY_MUTED, "body"))

	var size_lbl := UrbanTheme.make_label("Players at the table", 25, UrbanTheme.SURFACE_IVORY, "ui")
	hero["vbox"].add_child(size_lbl)
	var size_row := HBoxContainer.new()
	size_row.add_theme_constant_override("separation", 12)
	hero["vbox"].add_child(size_row)
	for size in [2, 3, 4]:
		var size_btn := UrbanTheme.make_button(str(size), "secondary", 72, 32, 22)
		size_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_btn.pressed.connect(_on_size_picked.bind(size))
		size_row.add_child(size_btn)
		_size_buttons.append(size_btn)

	_queue_btn = UrbanTheme.make_button("Find a ranked match", "gold", 92, 32, 28)
	_queue_btn.pressed.connect(_on_toggle_queue)
	hero["vbox"].add_child(_queue_btn)
	_queue_hint = UrbanTheme.make_label("", 24, UrbanTheme.IVORY_MUTED, "body")
	_queue_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_queue_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hero["vbox"].add_child(_queue_hint)
	_on_size_picked(_table_size)

	body.add_child(UrbanTheme.make_label("Ranks", 30, UrbanTheme.INK_ESPRESSO, "display"))
	var tgrid := GridContainer.new()
	tgrid.columns = 3
	tgrid.add_theme_constant_override("v_separation", 8)
	tgrid.add_theme_constant_override("h_separation", 8)
	body.add_child(tgrid)

	for t in UrbanTheme.RANKED_TIERS:
		var unlocked := rp >= int(t["min_rp"])
		var is_cur := str(t["id"]) == str(tier["id"])
		var tpanel := PanelContainer.new()
		tpanel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tpanel.custom_minimum_size = Vector2(0, 104)
		tpanel.add_theme_stylebox_override("panel", UrbanTheme.make_panel_style(
			UrbanTheme.SURFACE_IVORY if is_cur else (UrbanTheme.GLASS_CREAM if unlocked else Color(UrbanTheme.BG_WARM_CREAM, 0.65)),
			UrbanTheme.ACCENT_TERRACOTTA if is_cur else UrbanTheme.CARD_EDGE,
			16, 4 if is_cur else 2, 0.0
		))
		tgrid.add_child(tpanel)
		var tc := VBoxContainer.new()
		tc.alignment = BoxContainer.ALIGNMENT_CENTER
		tpanel.add_child(tc)
		var cl := UrbanTheme.make_label(str(t["name"]), 28, t["accent"], "ui")
		cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tc.add_child(cl)
		var nl := UrbanTheme.make_label("You are here" if is_cur else "%d points" % int(t["min_rp"]), 22, UrbanTheme.INK_UMBER if unlocked else UrbanTheme.INK_MUTED, "body")
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tc.add_child(nl)

	var stat_well := UrbanTheme.make_inset_well(16, 20)
	body.add_child(stat_well["panel"])
	var sgrid := GridContainer.new()
	sgrid.columns = 3
	sgrid.add_theme_constant_override("h_separation", 12)
	stat_well["vbox"].add_child(sgrid)
	for st in [["Win rate", "%d%%" % win_rate], ["Matches", str(r_matches)], ["Best streak", str(streak)]]:
		var box := VBoxContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		sgrid.add_child(box)
		var lbl_k := UrbanTheme.make_label(st[0], 16, UrbanTheme.INK_MUTED, "ui")
		lbl_k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(lbl_k)
		var lbl_v := UrbanTheme.make_label(st[1], 42, UrbanTheme.INK_ESPRESSO, "condensed")
		lbl_v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(lbl_v)

	main_vbox.add_child(UrbanTheme.make_bottom_nav("ranked", func(id: String) -> void: navigate_requested.emit(id)))


func _on_size_picked(size: int) -> void:
	_table_size = size
	for i in _size_buttons.size():
		UrbanTheme.apply_button_variant(_size_buttons[i], "terracotta" if i + 2 == size else "secondary", 22)
	_queue_hint.text = _idle_hint()


func _idle_hint() -> String:
	return "Win: +%d points. Lose: %d." % [Ratings.win_delta(_table_size), Ratings.LOSS_DELTA]


func _set_searching(searching: bool) -> void:
	_searching = searching
	for btn in _size_buttons:
		btn.disabled = searching


func _on_toggle_queue() -> void:
	if _searching:
		_set_searching(false)
		_net.disconnect_all()
		_stop_search(_idle_hint())
		return

	_set_searching(true)
	_queue_btn.text = "Stop searching"
	UrbanTheme.apply_button_variant(_queue_btn, "secondary", 28)
	_queue_hint.text = "Connecting..."
	_net.connect_online("ranked", _table_size)


func _stop_search(hint: String) -> void:
	_set_searching(false)
	_queue_btn.text = "Find a ranked match"
	UrbanTheme.apply_button_variant(_queue_btn, "gold", 28)
	_queue_hint.text = hint


func _on_connection_status_changed(status_text: String, is_connected: bool) -> void:
	if not _searching:
		return
	if is_connected:
		_queue_hint.text = "Looking for ranked players..."


func _on_waiting_for_opponent(message: String) -> void:
	if _searching:
		_queue_hint.text = message


func _on_network_error(message: String) -> void:
	if _searching:
		_stop_search(OnlineWaitScreen.friendly_error(message))


func _on_match_start_received(setup: MatchSetup) -> void:
	_searching = false
	if setup.is_ranked:
		setup.bot_difficulty = "hard"
	Dashboard.set_match_setup(setup)
	solo_table_requested.emit()
