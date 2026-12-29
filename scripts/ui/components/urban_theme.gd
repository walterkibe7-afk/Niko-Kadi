class_name UrbanTheme
extends RefCounted

## Design system for Niko Kadi: ivory cards on a cream ground, framed by the same dark
## espresso and brass as the match table. Sized for 720x1280 portrait viewports (shown at
## half size on a 360 px wide phone, so no text goes below MIN_FONT_PX), with click sounds
## already wired to every button.

const UiIcon := preload("res://scripts/ui/components/ui_icon.gd")

const MIN_FONT_PX := 21
const SCREEN_MARGIN := 20

const BG_DIRTY_CREAM := Color("#DDD3C1")
const BG_WARM_CREAM := Color("#EFE8DA")
const BG_INSET := Color("#EAE1D2")
const SURFACE_IVORY := Color("#FAF6EE")
const GLASS_CREAM := Color(0.957, 0.937, 0.902, 0.94)
const GLASS_ELEVATED := Color(0.980, 0.965, 0.933, 0.97)
const GLASS_OXBLOOD := Color(0.965, 0.914, 0.906, 0.95)
const GLASS_SLATE := Color(0.925, 0.910, 0.882, 0.95)
const INK_ESPRESSO := Color("#1A1612")
const INK_UMBER := Color("#4A4036")
const INK_MUTED := Color("#6D6153")
const ACCENT_OXBLOOD := Color("#8E1F27")
const ACCENT_OXBLOOD_BRIGHT := Color("#9E222B")
const ACCENT_OXBLOOD_LIP := Color("#470B10")
const ACCENT_TERRACOTTA := Color("#C85A17")
const ACCENT_TERRACOTTA_LIP := Color("#692805")
const ACCENT_SLATE := Color("#2D3A4B")
const BORDER_INK := Color("#1A1612")
const LIP_NEUTRAL := Color("#B8AE9A")
const CARD_EDGE := Color("#CDBFA6")
const PANEL_DARK := Color("#1F1711")
const WOOD_DARK := Color("#33221A")
const GOLD := Color("#D9A441")
const GOLD_BRIGHT := Color("#FFC24A")
const AMBER_TEXT := Color("#F2B65A")
const IVORY_MUTED := Color("#CDBFA9")

const RANKED_TIERS := [
	{"id": "bronze", "name": "Bronze", "code": "I", "min_rp": 0, "max_rp": 499, "accent": Color("#8A5A36"), "bg": Color("#EFE3D5")},
	{"id": "silver", "name": "Silver", "code": "II", "min_rp": 500, "max_rp": 999, "accent": Color("#556270"), "bg": Color("#E6EBEF")},
	{"id": "gold", "name": "Gold", "code": "III", "min_rp": 1000, "max_rp": 1499, "accent": Color("#8E1F27"), "bg": Color("#F3E2E0")},
	{"id": "platinum", "name": "Platinum", "code": "IV", "min_rp": 1500, "max_rp": 2199, "accent": Color("#2E4A62"), "bg": Color("#E3EAF0")},
	{"id": "diamond", "name": "Diamond", "code": "V", "min_rp": 2200, "max_rp": 2999, "accent": Color("#463566"), "bg": Color("#EAE5F2")},
	{"id": "master", "name": "Master", "code": "M", "min_rp": 3000, "max_rp": 4500, "accent": Color("#1A1612"), "bg": Color("#E4DDD0")},
]

const AVATAR_OPTIONS := [
	{"id": "ace", "glyph": "A", "label": "Ace Crest"},
	{"id": "spade", "glyph": "♠", "label": "Spade Ink"},
	{"id": "crown", "glyph": "★", "label": "Circuit Star"},
	{"id": "king", "glyph": "K", "label": "Sovereign"},
]

static var _font_display: Font = null
static var _font_condensed: Font = null
static var _font_ui: Font = null
static var _font_body: Font = null


# The first names are design fonts the project could ship one day, then what Windows has,
# then what every Android phone has. Android's plain "Sans-Serif" alone looked thin and wide.
const FONT_DIR := "res://assets/fonts/"


# The fonts ship with the game, so lettering is the same on every phone. The system font
# only fills in signs they lack, such as card suits.
static func _bundled_font(file_name: String, weight: int = 0) -> Font:
	var symbols := SystemFont.new()
	symbols.font_names = PackedStringArray(["Segoe UI Symbol", "Noto Sans Symbols2", "Noto Sans Symbols", "Roboto", "Sans-Serif"])
	var f := FontVariation.new()
	f.base_font = load(FONT_DIR + file_name)
	f.fallbacks = [symbols]
	if weight > 0:
		f.variation_opentype = {"wght": weight}
	return f


static func font_display() -> Font:
	if _font_display == null:
		_font_display = _bundled_font("Anton-Regular.ttf")
	return _font_display


static func font_condensed() -> Font:
	if _font_condensed == null:
		_font_condensed = _bundled_font("BebasNeue-Regular.ttf")
	return _font_condensed


static func font_ui() -> Font:
	if _font_ui == null:
		_font_ui = _bundled_font("Rajdhani-Bold.ttf")
	return _font_ui


static func font_body() -> Font:
	if _font_body == null:
		_font_body = _bundled_font("PlusJakartaSans-Variable.ttf", 500)
	return _font_body


static func play_ui_sfx(node: Node, cue_id: String = "ui_click") -> void:
	if node == null or not node.is_inside_tree():
		return
	var audio := node.get_tree().root.get_node_or_null("Audio")
	if audio != null and audio.has_method("play_sfx"):
		audio.play_sfx(cue_id)


static func clear_old_children(root: Node) -> void:
	for child in root.get_children():
		root.remove_child(child)
		child.queue_free()


# Room for a front camera or status bar, in layout units (same rule as the match table).
static func safe_top(root: Control) -> float:
	if not OS.has_feature("mobile"):
		return 40.0
	var window_height := float(DisplayServer.window_get_size().y)
	if window_height <= 0.0:
		return 88.0
	var inset := float(DisplayServer.get_display_safe_area().position.y)
	return clampf(inset * root.get_viewport_rect().size.y / window_height + 12.0, 40.0, 100.0)


static func make_root_shell(root: Control, preset: String, dark_top: bool = true) -> VBoxContainer:
	clear_old_children(root)
	var top := safe_top(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var backdrop := CardBackdropCanvas.new()
	backdrop.name = "CardBackdrop"
	backdrop.preset_id = preset
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(backdrop)

	# The header colour continues behind the status bar
	if dark_top:
		var strip := ColorRect.new()
		strip.color = PANEL_DARK
		strip.set_anchors_preset(Control.PRESET_TOP_WIDE)
		strip.offset_bottom = top + 4.0
		strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(strip)

	var safe := MarginContainer.new()
	safe.name = "SafeMargin"
	safe.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	safe.add_theme_constant_override("margin_top", int(top))
	safe.add_theme_constant_override("margin_left", 0)
	safe.add_theme_constant_override("margin_right", 0)
	safe.add_theme_constant_override("margin_bottom", 0)
	root.add_child(safe)

	var main_vbox := VBoxContainer.new()
	main_vbox.name = "MainVBox"
	main_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vbox.add_theme_constant_override("separation", 0)
	safe.add_child(main_vbox)
	return main_vbox


static func get_tier_for_rp(rp: int) -> Dictionary:
	var best: Dictionary = RANKED_TIERS[0]
	for t in RANKED_TIERS:
		if rp >= int(t["min_rp"]):
			best = t
	return best


static func get_avatar_glyph(avatar_id: String) -> String:
	for av in AVATAR_OPTIONS:
		if str(av["id"]) == avatar_id:
			return str(av["glyph"])
	return "A"


# Rajdhani draws smaller than other fonts at the same size, so its text is set larger
static func ui_px(size_px: int) -> int:
	return roundi(size_px * 1.14)


static func make_label(text_val: String, size_px: int = 21, col: Color = INK_ESPRESSO, kind: String = "body") -> Label:
	var lbl := Label.new()
	lbl.text = text_val
	lbl.add_theme_font_size_override("font_size", ui_px(maxi(size_px, MIN_FONT_PX)) if kind == "ui" else maxi(size_px, MIN_FONT_PX))
	lbl.add_theme_color_override("font_color", col)
	match kind:
		"display":
			lbl.add_theme_font_override("font", font_display())
		"condensed":
			lbl.add_theme_font_override("font", font_condensed())
		"ui":
			lbl.add_theme_font_override("font", font_ui())
		_:
			lbl.add_theme_font_override("font", font_body())
	return lbl


static func make_panel_style(bg: Color, border: Color = BORDER_INK, radius: int = 22, border_w: int = 2, shadow_alpha: float = 0.14) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = border_w
	sb.border_width_top = border_w
	sb.border_width_right = border_w
	sb.border_width_bottom = border_w
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	if shadow_alpha > 0.0:
		sb.shadow_size = 10
		sb.shadow_offset = Vector2(0, 5)
		sb.shadow_color = Color(0.102, 0.086, 0.071, shadow_alpha)
	return sb


static func make_glass_card(variant: String = "base", pad: int = 20, radius: int = 24) -> Dictionary:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bg := GLASS_CREAM
	var border := CARD_EDGE
	match variant:
		"elevated":
			bg = GLASS_ELEVATED
		"dark":
			bg = WOOD_DARK
			border = GOLD
		"oxblood":
			bg = GLASS_OXBLOOD
			border = ACCENT_OXBLOOD
		"slate":
			bg = GLASS_SLATE
			border = ACCENT_SLATE
	panel.add_theme_stylebox_override("panel", make_panel_style(bg, border, radius, 3 if variant == "dark" else 2, 0.16))

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", pad)
	margin.add_theme_constant_override("margin_top", pad)
	margin.add_theme_constant_override("margin_right", pad)
	margin.add_theme_constant_override("margin_bottom", pad)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)
	return {"panel": panel, "vbox": vbox, "margin": margin}


static func make_badged_card(badge_text: String, badge_tone: String = "espresso", variant: String = "elevated", pad: int = 20, radius: int = 24) -> Dictionary:
	var card_wrapper := VBoxContainer.new()
	card_wrapper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_wrapper.add_theme_constant_override("separation", -16)

	var pill := PanelContainer.new()
	pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pill.z_index = 2
	var pill_bg := INK_ESPRESSO
	match badge_tone:
		"oxblood":
			pill_bg = ACCENT_OXBLOOD_BRIGHT
		"terracotta":
			pill_bg = ACCENT_TERRACOTTA
		"slate":
			pill_bg = ACCENT_SLATE
	var pill_sb := make_panel_style(pill_bg, INK_ESPRESSO, 18, 2, 0.10)
	pill_sb.content_margin_left = 22
	pill_sb.content_margin_right = 22
	pill_sb.content_margin_top = 7
	pill_sb.content_margin_bottom = 7
	pill.add_theme_stylebox_override("panel", pill_sb)
	var badge_lbl := make_label(badge_text.to_upper(), 18, SURFACE_IVORY, "ui")
	pill.add_child(badge_lbl)
	card_wrapper.add_child(pill)

	var card := make_glass_card(variant, pad, radius)
	var card_margin: MarginContainer = card["margin"]
	card_margin.add_theme_constant_override("margin_top", pad + 14)
	card_wrapper.add_child(card["panel"])
	return {"root": card_wrapper, "panel": card["panel"], "vbox": card["vbox"], "badge": pill}


static func make_inset_well(pad: int = 16, radius: int = 18) -> Dictionary:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", make_panel_style(BG_INSET, Color(INK_ESPRESSO, 0.16), radius, 1, 0.0))
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", pad)
	margin.add_theme_constant_override("margin_top", pad)
	margin.add_theme_constant_override("margin_right", pad)
	margin.add_theme_constant_override("margin_bottom", pad)
	panel.add_child(margin)
	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)
	return {"panel": panel, "vbox": vbox}


static func make_button(text_val: String, variant: String = "secondary", height: int = 66, font_px: int = 23, radius: int = 24, sfx_cue: String = "ui_click") -> Button:
	var btn := Button.new()
	btn.text = text_val
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(0, maxi(height, 60))
	btn.add_theme_font_override("font", font_ui())
	btn.add_theme_font_size_override("font_size", ui_px(maxi(font_px, 23)))
	apply_button_variant(btn, variant, radius)
	if not sfx_cue.is_empty():
		btn.pressed.connect(func() -> void: play_ui_sfx(btn, sfx_cue))
	return btn


static func apply_button_variant(btn: Button, variant: String = "secondary", radius: int = 24) -> void:
	var bg := SURFACE_IVORY
	var border := INK_ESPRESSO
	var fg := INK_ESPRESSO
	match variant:
		"primary":
			bg = INK_ESPRESSO
			border = Color("#080604")
			fg = SURFACE_IVORY
		"oxblood":
			bg = ACCENT_OXBLOOD_BRIGHT
			border = ACCENT_OXBLOOD_LIP
			fg = SURFACE_IVORY
		"terracotta":
			bg = ACCENT_TERRACOTTA
			border = ACCENT_TERRACOTTA_LIP
			fg = SURFACE_IVORY
		"ghost":
			bg = BG_INSET
			border = LIP_NEUTRAL
			fg = INK_UMBER
		"gold":
			bg = Color("#F0AE3C")
			border = Color("#8A5A12")

	var normal := make_panel_style(bg, border, radius, 2, 0.08)
	normal.border_width_bottom = 5
	normal.content_margin_left = 18
	normal.content_margin_right = 18
	normal.content_margin_top = 8
	normal.content_margin_bottom = 10

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = bg.lightened(0.06) if variant != "secondary" else BG_WARM_CREAM

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.border_width_bottom = 2
	pressed.shadow_size = 2
	pressed.content_margin_top = 11

	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(bg, 0.50)
	disabled.border_width_bottom = 3

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_color_override("font_color", fg)
	btn.add_theme_color_override("font_hover_color", fg)
	btn.add_theme_color_override("font_pressed_color", fg)
	btn.add_theme_color_override("font_disabled_color", Color(fg, 0.55))


static func style_line_edit(input: LineEdit) -> void:
	for state in ["normal", "focus"]:
		var sb := make_panel_style(Color.WHITE, ACCENT_TERRACOTTA if state == "focus" else INK_MUTED, 16, 3 if state == "focus" else 2, 0.0)
		sb.content_margin_left = 18
		sb.content_margin_right = 18
		input.add_theme_stylebox_override(state, sb)
	input.add_theme_font_override("font", font_ui())
	input.add_theme_color_override("font_color", INK_ESPRESSO)
	input.add_theme_color_override("caret_color", INK_ESPRESSO)
	input.add_theme_color_override("font_placeholder_color", INK_MUTED)


static func make_progress_bar(pct: float, fill_col: Color = ACCENT_OXBLOOD, height: int = 14) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = clampf(pct, 0.0, 100.0)
	bar.custom_minimum_size = Vector2(0, height)
	var track := make_panel_style(Color(INK_ESPRESSO, 0.14), Color(0, 0, 0, 0), 7, 0, 0.0)
	var fill := make_panel_style(fill_col, Color(0, 0, 0, 0), 7, 0, 0.0)
	bar.add_theme_stylebox_override("background", track)
	bar.add_theme_stylebox_override("fill", fill)
	return bar


static func make_sub_header(title: String, back_label: String, right_text: String, on_back: Callable) -> Dictionary:
	var bar_panel := PanelContainer.new()
	bar_panel.add_theme_stylebox_override("panel", make_bar_style(true))

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 18)
	m.add_theme_constant_override("margin_right", 18)
	m.add_theme_constant_override("margin_top", 12)
	m.add_theme_constant_override("margin_bottom", 12)
	bar_panel.add_child(m)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	m.add_child(row)

	var back_btn := make_button("‹ " + back_label, "secondary", 62, 24, 20, "ui_back")
	back_btn.pressed.connect(on_back)
	row.add_child(back_btn)

	var title_lbl := make_label(title, 34, SURFACE_IVORY, "display")
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_lbl.clip_text = true
	row.add_child(title_lbl)

	var right_lbl := make_label(right_text, 26, AMBER_TEXT, "condensed")
	right_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(right_lbl)

	return {"panel": bar_panel, "right_label": right_lbl, "row": row, "back_button": back_btn}


# Dark bar with a brass line on the side that faces the page.
static func make_bar_style(at_top: bool) -> StyleBoxFlat:
	var sb := make_panel_style(PANEL_DARK, GOLD, 0, 0, 0.0)
	if at_top:
		sb.border_width_bottom = 3
	else:
		sb.border_width_top = 3
	return sb


# Bar fixed to the bottom of a screen, for its main action.
static func make_footer(parent: VBoxContainer) -> VBoxContainer:
	var footer := PanelContainer.new()
	footer.add_theme_stylebox_override("panel", make_bar_style(false))
	parent.add_child(footer)
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", SCREEN_MARGIN)
	m.add_theme_constant_override("margin_right", SCREEN_MARGIN)
	m.add_theme_constant_override("margin_top", 16)
	m.add_theme_constant_override("margin_bottom", 34)
	footer.add_child(m)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	m.add_child(col)
	return col


static func make_icon(icon_name: String, px: float, col: Color) -> Control:
	return UiIcon.new(icon_name, px, col)


# Icon, title and one line of text that open something when tapped.
static func make_link_card(icon_name: String, title: String, subtitle: String, on_press: Callable, dark: bool = false) -> Button:
	var btn := make_button("", "secondary", 104, 23, 22)
	if dark:
		for state in ["normal", "hover", "pressed"]:
			var sb := btn.get_theme_stylebox(state).duplicate() as StyleBoxFlat
			sb.bg_color = WOOD_DARK if state != "hover" else WOOD_DARK.lightened(0.06)
			sb.border_color = GOLD
			btn.add_theme_stylebox_override(state, sb)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.pressed.connect(on_press)
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_theme_constant_override("margin_left", 18)
	m.add_theme_constant_override("margin_right", 14)
	btn.add_child(m)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 16)
	m.add_child(row)
	row.add_child(make_icon(icon_name, 42, GOLD_BRIGHT if dark else ACCENT_TERRACOTTA))
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", -2)
	row.add_child(col)
	var title_lbl := make_label(title, 27, SURFACE_IVORY if dark else INK_ESPRESSO, "ui")
	title_lbl.clip_text = true
	col.add_child(title_lbl)
	if not subtitle.is_empty():
		var sub_lbl := make_label(subtitle, 22, IVORY_MUTED if dark else INK_MUTED, "body")
		sub_lbl.clip_text = true
		sub_lbl.name = "Subtitle"
		col.add_child(sub_lbl)
	row.add_child(make_icon("next", 26, IVORY_MUTED if dark else INK_MUTED))
	return btn


# Short message that slides in at the top and leaves by itself.
static func show_toast(host: Node, text: String) -> void:
	var toast := PanelContainer.new()
	toast.z_index = 150
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := make_panel_style(PANEL_DARK, GOLD, 22, 3, 0.35)
	sb.set_content_margin_all(18)
	toast.add_theme_stylebox_override("panel", sb)
	var lbl := make_label(text, 25, SURFACE_IVORY, "ui")
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.custom_minimum_size.x = 560.0
	toast.add_child(lbl)
	host.add_child(toast)
	toast.position = Vector2(62.0, 120.0)
	toast.modulate.a = 0.0
	var tween := toast.create_tween()
	tween.tween_property(toast, "modulate:a", 1.0, 0.2)
	tween.tween_interval(3.2)
	tween.tween_property(toast, "modulate:a", 0.0, 0.3)
	tween.tween_callback(toast.queue_free)


static func make_header_panel(title: String, back_label: String, right_text: String, on_back: Callable) -> Dictionary:
	return make_sub_header(title, back_label, right_text, on_back)


static func make_scroll_body(parent: VBoxContainer) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 12
	parent.add_child(scroll)

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 28)
	scroll.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	vbox.add_theme_constant_override("separation", 18)
	margin.add_child(vbox)
	_let_drags_through(margin)
	return vbox


# Cards and buttons normally keep a finger drag to themselves, so the page under them never
# scrolled on a phone (a mouse wheel gets through anyway). Also covers anything added later.
# Sliders keep their drags.
static func _let_drags_through(node: Node) -> void:
	if node is Control and not node is Slider and node.mouse_filter == Control.MOUSE_FILTER_STOP:
		node.mouse_filter = Control.MOUSE_FILTER_PASS
	if not node.child_entered_tree.is_connected(_let_drags_through):
		node.child_entered_tree.connect(_let_drags_through)
	for child in node.get_children():
		_let_drags_through(child)


# Rewards waiting to be collected put a dot on the Rewards tab.
static func _has_unclaimed_reward() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	var prog := tree.root.get_node_or_null("Progression") if tree != null else null
	if prog == null:
		return false
	for tier_info in CosmeticsCatalog.get_pass_tiers():
		if prog.can_claim_tier(int(tier_info["tier"])):
			return true
	return false


static func make_bottom_nav(active_id: String, on_navigate: Callable) -> PanelContainer:
	var nav := PanelContainer.new()
	nav.add_theme_stylebox_override("panel", make_bar_style(false))

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 10)
	m.add_theme_constant_override("margin_right", 10)
	m.add_theme_constant_override("margin_top", 8)
	m.add_theme_constant_override("margin_bottom", 26)
	nav.add_child(m)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	m.add_child(row)

	for t in [
		{"id": "dashboard", "label": "Play", "icon": "play"},
		{"id": "ranked", "label": "Ranked", "icon": "trophy"},
		{"id": "game_pass", "label": "Rewards", "icon": "gift"},
		{"id": "collection", "label": "Collection", "icon": "cards"},
		{"id": "profile", "label": "Profile", "icon": "person"},
	]:
		var tab_id: String = str(t["id"])
		var is_active := tab_id == active_id
		var btn := Button.new()
		btn.focus_mode = Control.FOCUS_NONE
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.size_flags_stretch_ratio = 1.0
		btn.custom_minimum_size = Vector2(0, 92)
		var sb := make_panel_style(Color(GOLD, 0.20) if is_active else Color(GOLD, 0.0), GOLD, 18, 0, 0.0)
		var hover := sb.duplicate() as StyleBoxFlat
		hover.bg_color = Color(GOLD, 0.26 if is_active else 0.10)
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", hover)
		btn.add_theme_stylebox_override("pressed", hover)
		var fg := GOLD_BRIGHT if is_active else IVORY_MUTED
		var col := VBoxContainer.new()
		col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_theme_constant_override("separation", 2)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(col)
		var icon := make_icon(str(t["icon"]), 38, fg)
		col.add_child(icon)
		var lbl := make_label(str(t["label"]), 23, fg, "ui")
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.clip_text = true
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(lbl)
		if tab_id == "game_pass" and _has_unclaimed_reward():
			var dot := Panel.new()
			dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			dot.add_theme_stylebox_override("panel", make_panel_style(Color("#E5483A"), PANEL_DARK, 10, 3, 0.0))
			dot.position = Vector2(30, -6)
			dot.size = Vector2(20, 20)
			icon.add_child(dot)
		btn.pressed.connect(func() -> void:
			play_ui_sfx(btn, "ui_click")
			on_navigate.call(tab_id)
		)
		row.add_child(btn)
	return nav


static func make_deck_svg_thumb(skin: DeckSkinData, is_back: bool, suit: int, rank: int, min_size: Vector2, rot_deg: float = 0.0) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = min_size
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER  # rows must not stretch a card
	holder.pivot_offset = min_size * 0.5
	holder.rotation_degrees = rot_deg
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var path := ""
	if is_back:
		path = CardArt.back_path_for(skin)
	else:
		path = CardArt.face_path_for_skin(skin, suit, rank)
		if path == "" and CardArt.has_deck_art(skin):
			var rank_str: String = str({11: "J", 12: "Q", 13: "K", 14: "A"}.get(rank, str(rank).pad_zeros(2)))
			var svg_path := skin.asset_dir.path_join("card_%s_%s.svg" % [CardArt.SUIT_NAMES[suit], rank_str])
			if CardArt.file_exists(svg_path):
				path = svg_path
		if path == "":
			path = CardArt.card_path_for(Card.new(rank, suit), skin)

	holder.set_meta("art_path", path)
	var tex: Texture2D = SvgTextureCache.get_texture(path, Vector2i(220, 308)) if path.ends_with(".svg") else load(path) as Texture2D

	var frame := PanelContainer.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override("panel", make_panel_style(SURFACE_IVORY, INK_ESPRESSO, 10, 2, 0.14))
	holder.add_child(frame)

	if tex != null:
		var texture_rect := TextureRect.new()
		texture_rect.texture = tex
		texture_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		texture_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(texture_rect)

	return holder
