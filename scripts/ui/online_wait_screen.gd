class_name OnlineWaitScreen
extends Control

signal cancelled
signal match_requested(setup: MatchSetup)

const ServerConfig := preload("res://scripts/net/ServerConfig.gd")

var _net: Node
var _status_label: Label
var _back_button: Button


func _ready() -> void:
	_net = get_node("/root/Net")
	_net.server_url = ServerConfig.SERVER_URL
	_build_ui()
	_net.connection_status_changed.connect(_on_connection_status_changed)
	_net.waiting_for_opponent.connect(_on_waiting_for_opponent)
	_net.match_start_received.connect(_on_match_start_received)
	_net.network_error.connect(_on_network_error)
	_net.connect_online()


func _exit_tree() -> void:
	_net.connection_status_changed.disconnect(_on_connection_status_changed)
	_net.waiting_for_opponent.disconnect(_on_waiting_for_opponent)
	_net.match_start_received.disconnect(_on_match_start_received)
	_net.network_error.disconnect(_on_network_error)


func _build_ui() -> void:
	var main_vbox := UrbanTheme.make_root_shell(self, "quick_play", 56)
	var header := UrbanTheme.make_sub_header("PLAY ONLINE", "Cancel", "DEDICATED SERVER", _on_cancel_pressed)
	main_vbox.add_child(header["panel"])
	_back_button = header["back_button"]

	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vbox.add_child(center)

	var frame := Control.new()
	frame.custom_minimum_size = Vector2(600, 300)
	center.add_child(frame)

	var card := UrbanTheme.make_badged_card("MATCHMAKING", "terracotta", "elevated", 28, 26)
	card["root"].set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.add_child(card["root"])

	var box: VBoxContainer = card["vbox"]
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 18)

	var title := UrbanTheme.make_label("FINDING AN OPPONENT", 38, UrbanTheme.INK_ESPRESSO, "display")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	_status_label = UrbanTheme.make_label("Connecting...", 25, UrbanTheme.INK_UMBER, "ui")
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status_label)


func _on_connection_status_changed(status_text: String, connected: bool) -> void:
	if connected or status_text.begins_with("Connecting"):
		return
	_show_error(status_text)


func _on_waiting_for_opponent(message: String) -> void:
	_status_label.text = message


func _on_match_start_received(setup: MatchSetup) -> void:
	match_requested.emit(setup)


func _on_network_error(message: String) -> void:
	_show_error(message)


func _on_cancel_pressed() -> void:
	_net.disconnect_all()
	cancelled.emit()


func _show_error(message: String) -> void:
	_status_label.text = message
	_back_button.text = "‹ Back"
