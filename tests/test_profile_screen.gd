extends SceneTree

# Headless checks for the slimmed Profile screen: identity + core stats +
# achievements summary, callsign edit modal, and handoff to Collection/Achievements.

var passed := true


func _initialize() -> void:
	call_deferred("_run")


func _ok(condition: bool, label: String) -> void:
	if condition:
		print("PASS: %s" % label)
	else:
		passed = false
		print("FAIL: %s" % label)


func _find_button(node: Node, label_text: String) -> Button:
	if node is Button and (node as Button).text == label_text:
		return node as Button
	for child in node.get_children():
		var found := _find_button(child, label_text)
		if found != null:
			return found
	return null


func _has_label(node: Node, label_text: String) -> bool:
	if node is Label and (node as Label).text == label_text:
		return true
	for child in node.get_children():
		if _has_label(child, label_text):
			return true
	return false


func _run() -> void:
	var prog := root.get_node("Progression")
	prog.player_name = "Original"
	prog.matches_played = 10
	prog.matches_won = 4
	prog.rank_points = 120
	prog.season_level = 3

	var profile := ProfileScreen.new()
	root.add_child(profile)
	await process_frame

	# Duplicated controls and secondary lists are gone from Profile.
	_ok(profile.get("_avatar_picker") == null, "avatar picker removed from Profile")
	_ok(profile.get("_name_input") == null, "always-open name input removed from Profile")
	_ok(profile.get("_xp_bar") == null, "xp bar removed from Profile")
	_ok(profile.get("_fav_arena_lbl") == null, "favorite arena removed from Profile")
	_ok(profile.get("_fav_deck_lbl") == null, "favorite deck removed from Profile")
	_ok(profile.get("_achievements_vbox") == null, "full achievements list removed from Profile")
	_ok(profile.get("_coins_lbl") == null, "coins badge removed from Profile header")

	# Identity, compact badge, core stats, and achievements summary remain.
	_ok(profile._avatar_btn.text == "A", "equipped avatar glyph is displayed")
	_ok(profile._name_lbl.text == "Original", "callsign is displayed")
	_ok(profile._rank_badge_lbl.text == "LVL 3  ·  BRONZE", "compact level and tier badge")
	_ok(profile._stat_labels.size() == 4, "four lifetime core stats shown")
	_ok(profile._stat_labels[0].text == "10", "matches stat")
	_ok(profile._stat_labels[1].text == "4", "wins stat")
	_ok(profile._stat_labels[2].text == "6", "losses stat")
	_ok(profile._stat_labels[3].text == "40%", "win rate stat")
	_ok(profile._achievements_lbl.text == "2 / 5 UNLOCKED", "achievements summary count")
	_ok(not profile._name_modal.visible, "callsign editor starts closed")

	# Avatar and achievements summary navigate to their new homes.
	var visited: Array[String] = []
	profile.navigate_requested.connect(func(screen_id: String) -> void: visited.append(screen_id))
	profile._avatar_btn.pressed.emit()
	_ok(visited == ["collection_avatars"], "avatar tap jumps to Collection avatars")
	var view_all := _find_button(profile, "View all")
	_ok(view_all != null, "achievements summary has View all action")
	if view_all != null:
		view_all.pressed.emit()
		_ok(visited.back() == "achievements", "View all opens Achievements screen")

	# Compact callsign editor saves through Progression and refreshes.
	profile._open_name_modal()
	_ok(profile._name_modal.visible, "Edit opens callsign modal")
	_ok(profile._name_input.text == "Original", "callsign modal starts with current name")
	profile._name_input.text = "  Renamed  "
	profile._on_save_name()
	_ok(prog.player_name == "Renamed", "callsign modal saves trimmed name")
	_ok(not profile._name_modal.visible, "callsign modal closes after save")
	_ok(profile._name_lbl.text == "Renamed", "callsign label refreshes after save")

	profile.queue_free()
	await process_frame

	# Collection can open directly on the Avatars tab.
	var collection := CollectionScreen.new()
	collection.initial_tab = "avatars"
	root.add_child(collection)
	await process_frame
	_ok(collection._tab == "avatars", "Collection honors initial Avatars tab")
	collection.queue_free()
	await process_frame

	# Dedicated Achievements screen lists the full achievement list.
	var achievements := AchievementsScreen.new()
	root.add_child(achievements)
	await process_frame
	_ok(_has_label(achievements, "2 OF 5 ACHIEVEMENTS UNLOCKED"), "Achievements screen summary label")
	_ok(_has_label(achievements, "First Deal"), "Achievements screen lists unlocked title")
	_ok(_has_label(achievements, "Card Shark"), "Achievements screen lists locked title")
	_ok(_has_label(achievements, "UNLOCKED"), "Achievements screen shows unlocked status")
	_ok(_has_label(achievements, "LOCKED"), "Achievements screen shows locked status")
	achievements.queue_free()
	await process_frame

	print("PASS: profile screen refactor and destinations" if passed else "FAIL: profile screen refactor and destinations")
	quit(0 if passed else 1)
