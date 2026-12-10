extends SceneTree

const NetScript := preload("res://scripts/net/Net.gd")

func _init() -> void:
	var mode := OS.get_environment("TEST_MODE")
	assert(mode == "fail" or mode == "live", "TEST_MODE must be 'fail' or 'live'")

	var net := NetScript.new()
	var env_url := OS.get_environment("SERVER_URL")
	assert(not env_url.is_empty(), "SERVER_URL environment variable is required")
	net.server_url = env_url
	net.init("test_user", "Test Player")

	var errors: Array[String] = []
	var setups: Array[MatchSetup] = []
	var snapshots: Array[Dictionary] = []
	var pongs := [0]

	net.network_error.connect(func(msg: String) -> void:
		errors.append(msg)
	)
	net.match_start_received.connect(func(setup: MatchSetup) -> void:
		setups.append(setup)
	)
	net.match_snapshot_received.connect(func(snap: Dictionary) -> void:
		snapshots.append(snap)
	)
	net.pong_received.connect(func() -> void:
		pongs[0] += 1
	)

	if mode == "fail":
		net.connect_online()
		var start_ms := Time.get_ticks_msec()
		while errors.is_empty() and Time.get_ticks_msec() - start_ms < 7000:
			net._process(0.016)
			OS.delay_msec(16)
		if errors.is_empty():
			assert(false, "Expected network_error when server is unreachable")
			quit(1)
			return
		print("PASS (fail mode): network_error emitted: %s" % errors[0])
		net.disconnect_all()
		net.free()
		quit(0)
		return

	# Live mode against the server configured by SERVER_URL.
	net.connect_online()
	var start_ms := Time.get_ticks_msec()
	while setups.is_empty() and errors.is_empty() and Time.get_ticks_msec() - start_ms < 10000:
		net._process(0.016)
		OS.delay_msec(16)

	if not errors.is_empty() or setups.is_empty():
		assert(errors.is_empty(), "Unexpected network_error in live mode: %s" % str(errors))
		assert(not setups.is_empty(), "Timed out waiting for match_start_received")
		quit(1)
		return
	assert(RoomSession.last_setup != null, "RoomSession.last_setup must be populated on match_start")
	print("PASS: match_start_received (mode=%s, origin=%s)" % [setups[0].mode_id, setups[0].origin_mode])

	net.send_online_ping()
	start_ms = Time.get_ticks_msec()
	while pongs[0] == 0 and errors.is_empty() and Time.get_ticks_msec() - start_ms < 5000:
		net._process(0.016)
		OS.delay_msec(16)
	if pongs[0] < 1:
		assert(pongs[0] >= 1, "Timed out waiting for pong_received")
		quit(1)
		return
	print("PASS: pong_received (count=%d, rtt=%d ms)" % [pongs[0], net.last_rtt_ms])

	start_ms = Time.get_ticks_msec()
	while snapshots.is_empty() and errors.is_empty() and Time.get_ticks_msec() - start_ms < 5000:
		net._process(0.016)
		OS.delay_msec(16)
	if snapshots.is_empty():
		assert(not snapshots.is_empty(), "Timed out waiting for initial match_snapshot_received")
		quit(1)
		return

	var initial_snap: Dictionary = snapshots.back()
	var is_my_turn := int(initial_snap.get("current_player", -1)) == 0
	var prev_snap_count := snapshots.size()
	var prev_err_count := errors.size()
	net.send_match_action("pick_up", {})

	if is_my_turn:
		start_ms = Time.get_ticks_msec()
		while snapshots.size() == prev_snap_count and errors.is_empty() and Time.get_ticks_msec() - start_ms < 5000:
			net._process(0.016)
			OS.delay_msec(16)
		if snapshots.size() <= prev_snap_count:
			assert(snapshots.size() > prev_snap_count, "Timed out waiting for match_snapshot_received after pick_up action")
			quit(1)
			return
		assert(snapshots.back().has("clock_remaining_ms"), "Snapshot missing clock_remaining_ms")
		print("PASS: match_snapshot_received after pick_up action (keys=%d)" % snapshots.back().size())
	else:
		start_ms = Time.get_ticks_msec()
		while errors.size() == prev_err_count and Time.get_ticks_msec() - start_ms < 5000:
			net._process(0.016)
			OS.delay_msec(16)
		if errors.size() <= prev_err_count:
			assert(errors.size() > prev_err_count, "Expected out-of-turn rejection error for pick_up action")
			quit(1)
			return
		print("PASS: out-of-turn pick_up rejected: %s" % errors.back())

	net.disconnect_all()
	net.free()
	quit(0)
