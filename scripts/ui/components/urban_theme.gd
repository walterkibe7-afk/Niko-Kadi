class_name UrbanTheme
extends RefCounted

## Complete Cream / Dirty Cream Tactile Design System for Niko Kadi (zero green / zero gold).
## Scaled up for effortless readability on 720x1280 portrait viewports (including 360x640 window overrides),
## with pre-wired AudioManager click SFX hooks on interactive buttons.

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


static func font_display() -> Font:
	if _font_display == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Anton", "Impact", "Arial Black", "Sans-Serif"])
		f.font_weight = 800
		_font_display = f
	return _font_display


static func font_condensed() -> Font:
	if _font_condensed == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Bebas Neue", "Oswald", "Arial Narrow", "Sans-Serif"])
		f.font_weight = 700
		_font_condensed = f
	return _font_condensed


static func font_ui() -> Font:
	if _font_ui == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Rajdhani", "Segoe UI Semibold", "Sans-Serif"])
		f.font_weight = 700
		_font_ui = f
	return _font_ui


static func font_body() -> Font:
	if _font_body == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Plus Jakarta Sans", "Segoe UI", "Sans-Serif"])
		f.font_weight = 400
		_font_body = f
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


static func make_root_shell(root: Control, preset: String, top_safe: int = 56) -> VBoxContainer:
	clear_old_children(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var backdrop := CardBackdropCanvas.new()
	backdrop.name = "CardBackdrop"
	backdrop.preset_id = preset
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(backdrop)

	var safe := MarginContainer.new()
	safe.name = "SafeMargin"
	safe.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	safe.add_theme_constant_override("margin_top", top_safe)
	safe.add_theme_constant_override("margin_left", 0)
	safe.add_theme_constant_override("margin_right", 0)
	safe.add_theme_constant_override("margin_bottom", 24)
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


static func make_label(text_val: String, size_px: int = 21, col: Color = INK_ESPRESSO, kind: String = "body") -> Label:
	var lbl := Label.new()
	lbl.text = text_val
	lbl.add_theme_font_size_override("font_size", size_px)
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
	var border := BORDER_INK
	match variant:
		"elevated":
			bg = GLASS_ELEVATED
			border = INK_ESPRESSO
		"oxblood":
			bg = GLASS_OXBLOOD
			border = ACCENT_OXBLOOD
		"slate":
			bg = GLASS_SLATE
			border = ACCENT_SLATE
	panel.add_theme_stylebox_override("panel", make_panel_style(bg, border, radius, 2, 0.12))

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
	btn.custom_minimum_size = Vector2(0, maxi(height, 52))
	btn.add_theme_font_override("font", font_ui())
	btn.add_theme_font_size_override("font_size", maxi(font_px, 19))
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
	bar_panel.add_theme_stylebox_override("panel", make_panel_style(Color(BG_WARM_CREAM, 0.96), Color(INK_ESPRESSO, 0.24), 0, 2, 0.0))

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 18)
	m.add_theme_constant_override("margin_right", 18)
	m.add_theme_constant_override("margin_top", 12)
	m.add_theme_constant_override("margin_bottom", 12)
	bar_panel.add_child(m)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	m.add_child(row)

	var back_btn := make_button("‹ " + back_label, "secondary", 56, 22, 18, "ui_back")
	back_btn.custom_minimum_size = Vector2(138, 56)
	back_btn.pressed.connect(on_back)
	row.add_child(back_btn)

	var title_lbl := make_label(title.to_upper(), 28, INK_ESPRESSO, "display")
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_lbl.clip_text = true
	row.add_child(title_lbl)

	var right_lbl := make_label(right_text, 22, ACCENT_OXBLOOD, "condensed")
	right_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	right_lbl.custom_minimum_size = Vector2(118, 0)
	row.add_child(right_lbl)

	return {"panel": bar_panel, "right_label": right_lbl, "row": row, "back_button": back_btn}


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
	return vbox


static func make_bottom_nav(active_id: String, on_navigate: Callable) -> PanelContainer:
	var nav := PanelContainer.new()
	nav.add_theme_stylebox_override("panel", make_panel_style(Color(BG_WARM_CREAM, 0.96), Color(INK_ESPRESSO, 0.22), 0, 2, 0.0))

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 10)
	m.add_theme_constant_override("margin_right", 10)
	m.add_theme_constant_override("margin_top", 10)
	m.add_theme_constant_override("margin_bottom", 14)
	nav.add_child(m)

	var grid := GridContainer.new()
	grid.columns = 6
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 6)
	m.add_child(grid)

	var tabs := [
		{"id": "dashboard", "label": "Hub", "glyph": "▣"},
		{"id": "ranked", "label": "Ranked", "glyph": "♛"},
		{"id": "game_pass", "label": "Pass", "glyph": "✦"},
		{"id": "arenas", "label": "Arenas", "glyph": "◈"},
		{"id": "collection", "label": "Decks", "glyph": "♠"},
		{"id": "profile", "label": "Profile", "glyph": "◉"},
	]
	for t in tabs:
		var tab_id: String = str(t["id"])
		var is_active := tab_id == active_id
		var btn := Button.new()
		btn.focus_mode = Control.FOCUS_NONE
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 84)
		var sb := make_panel_style(
			INK_ESPRESSO if is_active else Color(0, 0, 0, 0),
			Color("#080604") if is_active else Color(0, 0, 0, 0),
			16,
			2 if is_active else 0,
			0.0
		)
		if is_active:
			sb.border_width_bottom = 4
		var hover := sb.duplicate() as StyleBoxFlat
		hover.bg_color = INK_ESPRESSO if is_active else Color(INK_ESPRESSO, 0.08)
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", hover)
		btn.add_theme_stylebox_override("pressed", sb)
		var fg := SURFACE_IVORY if is_active else INK_UMBER
		# Glyphs come from different fallback fonts, so each gets a fixed-height slot
		# to keep every tab's label on the same line
		var col := VBoxContainer.new()
		col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_theme_constant_override("separation", 0)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(col)
		for part in [str(t["glyph"]), str(t["label"])]:
			var lbl := make_label(part, 20, fg, "ui")
			lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			lbl.custom_minimum_size = Vector2(0, 30)
			lbl.clip_text = true
			lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			col.add_child(lbl)
		btn.pressed.connect(func() -> void:
			play_ui_sfx(btn, "ui_click")
			on_navigate.call(tab_id)
		)
		grid.add_child(btn)
	return nav


static func make_deck_svg_thumb(skin: DeckSkinData, is_back: bool, suit: int, rank: int, min_size: Vector2, rot_deg: float = 0.0) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = min_size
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
