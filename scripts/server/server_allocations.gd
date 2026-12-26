class_name ServerAllocations
extends RefCounted

# Managed-mode match allocations and the internal control-event log.
# Extracted from ServerMain. No dependency on sockets, rooms or the queue.
# Only external dependency: ModeCatalog (ids / min_players / max_players).

const PROTOCOL_VERSION := "1.0"
const VALID_QUEUE_TYPES := ["casual", "ranked"]
const TICKET_LENGTH := 43

const RELEASE_MATCH_ENDED := "match_ended"
const RELEASE_EXPIRED := "expired"

var _mode: String = "standalone"
var _max_matches: int = 0
# Active allocations only: match_id -> allocation record.
# Capacity in use is always _allocations.size(); there is no separate counter.
var _allocations: Dictionary = {}
# Released allocations: match_id -> release reason. Keeps ids unusable after
# release, matching the original behaviour where ids could never be reused.
var _released: Dictionary = {}
var _control_events: Array[Dictionary] = []
var _event_counter: int = 0


func configure(p_mode: String, p_max_matches: int) -> void:
	_mode = p_mode
	_max_matches = p_max_matches


# Number of allocations currently holding capacity.
func active_count() -> int:
	return _allocations.size()


# Deep copy of an active allocation record, or {} if unknown / released.
func get_allocation(match_id: String) -> Dictionary:
	if not _allocations.has(match_id):
		return {}
	return (_allocations[match_id] as Dictionary).duplicate(true)


# Release reason ("match_ended" / "expired") or "" if not released.
func get_release_reason(match_id: String) -> String:
	return str(_released.get(match_id, ""))


# Validates a managed allocation request without consuming capacity.
# Returns an empty string when valid, or a machine-readable rejection reason.
# Body is unchanged from ServerMain except that duplicate detection also
# covers released ids.
func _validate_managed_allocation(allocation: Dictionary) -> String:
	# Protocol version
	var protocol_version := str(allocation.get("protocol_version", ""))
	if protocol_version.is_empty():
		return "invalid_protocol_version"

	# Match ID
	var match_id := str(allocation.get("match_id", ""))
	if match_id.is_empty():
		return "invalid_match_id"
	if _allocations.has(match_id) or _released.has(match_id):
		return "duplicate_match_id"

	# Mode
	var mode := str(allocation.get("mode", ""))
	if not ModeCatalog.ids().has(mode):
		return "invalid_mode"

	# Queue type
	var queue_type := str(allocation.get("queue_type", ""))
	if not VALID_QUEUE_TYPES.has(queue_type):
		return "invalid_queue_type"

	# Player count
	if not allocation.has("player_count"):
		return "invalid_player_count"
	var player_count := int(allocation.get("player_count"))
	var min_p := ModeCatalog.min_players(mode)
	var max_p := ModeCatalog.max_players(mode)
	if player_count < min_p or player_count > max_p:
		return "invalid_player_count"

	# Seats
	if not allocation.has("seats"):
		return "invalid_seats"
	var seats: Variant = allocation.get("seats")
	if not (seats is Array):
		return "invalid_seats"
	if seats.size() != player_count:
		return "invalid_seat_count"

	var seen_seats: Array[int] = []
	var seen_accounts: Array[String] = []
	var seen_tickets: Array[String] = []

	for seat_entry in seats:
		if not (seat_entry is Dictionary):
			return "invalid_seat"
		var seat := int(seat_entry.get("seat", -1))
		var account_id := str(seat_entry.get("account_id", ""))
		var ticket_hash := str(seat_entry.get("ticket_hash", ""))

		if seat < 0 or seat >= player_count:
			return "invalid_seat"
		if seen_seats.has(seat):
			return "duplicate_seat"
		seen_seats.append(seat)

		if account_id.is_empty():
			return "invalid_account_id"
		if seen_accounts.has(account_id):
			return "duplicate_account_id"
		seen_accounts.append(account_id)

		if not _is_sha256_hex(ticket_hash):
			return "invalid_ticket_hash"
		var normalized_ticket_hash := ticket_hash.to_lower()
		if seen_tickets.has(normalized_ticket_hash):
			return "duplicate_ticket_hash"
		seen_tickets.append(normalized_ticket_hash)

	# Contiguity: seats must be exactly 0..player_count-1
	# (unreachable in practice given the checks above; preserved as-is)
	seen_seats.sort()
	for i in player_count:
		if seen_seats[i] != i:
			return "non_contiguous_seats"

	# Result secret
	var result_secret := str(allocation.get("result_secret", ""))
	if result_secret.is_empty():
		return "invalid_result_secret"

	# Grace period
	if not allocation.has("grace_ms"):
		return "invalid_grace_period"
	var grace_ms := int(allocation.get("grace_ms"))
	if grace_ms <= 0:
		return "invalid_grace_period"

	# Join deadline
	if not allocation.has("join_deadline_ms"):
		return "invalid_join_deadline"
	var join_deadline_ms := int(allocation.get("join_deadline_ms"))
	if join_deadline_ms <= 0:
		return "invalid_join_deadline"

	return ""


# Registers a managed allocation received from the backend.
# Returns an allocate_ack dictionary: { status: "accepted"|"rejected", match_id, reason? }.
# Capacity is reserved only for accepted allocations; rejected allocations consume nothing.
# now_ms is optional (defaults to Time.get_ticks_msec()); the ServerMain
# delegate does not pass it.
func register_managed_allocation(allocation: Dictionary, now_ms: int = -1) -> Dictionary:
	var match_id := str(allocation.get("match_id", ""))

	if _mode != "managed":
		return {
			"status": "rejected",
			"reason": "not_managed_mode",
			"match_id": match_id
		}

	var reason := _validate_managed_allocation(allocation)
	if not reason.is_empty():
		return {
			"status": "rejected",
			"reason": reason,
			"match_id": match_id
		}

	if _allocations.size() >= _max_matches:
		return {
			"status": "rejected",
			"reason": "no_capacity",
			"match_id": match_id
		}

	var created_ms := now_ms if now_ms >= 0 else Time.get_ticks_msec()

	# Accept: recording the allocation is what reserves capacity.
	_allocations[match_id] = {
		"mode": str(allocation.get("mode", "")),
		"queue_type": str(allocation.get("queue_type", "")),
		"player_count": int(allocation.get("player_count", 0)),
		"seats": allocation.get("seats", []).duplicate(),
		"result_secret": str(allocation.get("result_secret", "")),
		"grace_ms": int(allocation.get("grace_ms", 0)),
		"join_deadline_ms": int(allocation.get("join_deadline_ms", 0)),
		"allocated_at_ms": created_ms,
		"joined_seats": {}  # seat index -> true; also the consumed-ticket marker
	}

	# Emit a control event with a stable ID.
	_event_counter += 1
	var event_id := "evt_%d" % _event_counter
	var event: Dictionary = {
		"id": event_id,
		"type": "match_allocated",
		"match_id": match_id,
		"acked": false,
		"created_at_ms": created_ms
	}
	_control_events.append(event)

	return {
		"status": "accepted",
		"match_id": match_id
	}


# Verifies a presented ticket against the allocation without consuming it.
# The caller consumes the seat only after attaching the peer to its room.
func authorize_ticket(match_id: String, ticket: String, now_ms: int) -> Dictionary:
	if match_id.is_empty() or not _is_well_formed_ticket(ticket):
		return _denied("invalid_ticket")
	if not _allocations.has(match_id):
		return _denied("unknown_match")

	var presented_hash := ticket.sha256_text()
	var record: Dictionary = _allocations[match_id]
	var matched_seat := -1
	var matched_account := ""
	for seat_entry in record["seats"]:
		var stored_hash := str(seat_entry.get("ticket_hash", "")).to_lower()
		if _constant_time_equals(presented_hash, stored_hash):
			matched_seat = int(seat_entry.get("seat", -1))
			matched_account = str(seat_entry.get("account_id", ""))
	if matched_seat < 0:
		return _denied("invalid_ticket")

	var deadline := int(record["allocated_at_ms"]) + int(record["join_deadline_ms"])
	if now_ms >= deadline:
		return _denied("ticket_expired")

	var joined: Dictionary = record["joined_seats"]
	if joined.has(matched_seat):
		return _denied("ticket_consumed")

	return {
		"ok": true,
		"match_id": match_id,
		"seat": matched_seat,
		"account_id": matched_account,
		"mode": str(record["mode"]),
		"queue_type": str(record["queue_type"]),
		"player_count": int(record["player_count"])
	}


# Records that a seat has joined. Returns true only the first time a valid seat
# of an active allocation is marked. An allocation whose seats have all joined
# is "complete" and never expires.
func mark_seat_joined(match_id: String, seat: int) -> bool:
	if not _allocations.has(match_id):
		return false
	var record: Dictionary = _allocations[match_id]
	if seat < 0 or seat >= int(record["player_count"]):
		return false
	var joined: Dictionary = record["joined_seats"]
	if joined.has(seat):
		return false
	joined[seat] = true
	return true


# Releases the capacity held by an allocation because its match ended.
# Returns true exactly once per allocation; false if unknown or already released.
# Read anything you still need from get_allocation() (e.g. result_secret) BEFORE
# calling this: the record, including secrets, is discarded on release.
func release_match(match_id: String) -> bool:
	return _release(match_id, RELEASE_MATCH_ENDED)


# Releases every active allocation that is not complete and whose join deadline
# has passed. join_deadline_ms is a duration relative to allocated_at_ms.
# Returns the expired match ids.
func expire_incomplete(now_ms: int) -> Array[String]:
	var expired: Array[String] = []
	for match_id in _allocations.keys():
		var record: Dictionary = _allocations[match_id]
		var joined: Dictionary = record["joined_seats"]
		if joined.size() >= int(record["player_count"]):
			continue
		var deadline := int(record["allocated_at_ms"]) + int(record["join_deadline_ms"])
		if now_ms < deadline:
			continue
		if _release(str(match_id), RELEASE_EXPIRED):
			expired.append(str(match_id))
	return expired


func _release(match_id: String, reason: String) -> bool:
	if not _allocations.has(match_id):
		return false
	_allocations.erase(match_id)
	_released[match_id] = reason
	return true


static func _denied(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}


static func _is_well_formed_ticket(ticket: String) -> bool:
	if ticket.length() != TICKET_LENGTH:
		return false
	for i in ticket.length():
		var c := ticket.unicode_at(i)
		var is_alphanumeric := (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122)
		if not is_alphanumeric and c != 45 and c != 95:
			return false
	return true


static func _is_sha256_hex(value: String) -> bool:
	if value.length() != 64:
		return false
	for i in value.length():
		var c := value.unicode_at(i)
		var is_hex := (c >= 48 and c <= 57) or (c >= 65 and c <= 70) or (c >= 97 and c <= 102)
		if not is_hex:
			return false
	return true


static func _constant_time_equals(a: String, b: String) -> bool:
	var a_bytes := a.to_utf8_buffer()
	var b_bytes := b.to_utf8_buffer()
	var diff := a_bytes.size() ^ b_bytes.size()
	var shared_length := mini(a_bytes.size(), b_bytes.size())
	for i in shared_length:
		diff |= int(a_bytes[i]) ^ int(b_bytes[i])
	return diff == 0


# Returns all control events that have not yet been acknowledged.
# Events are returned as copies so callers cannot mutate internal state.
func get_pending_control_events() -> Array[Dictionary]:
	var pending: Array[Dictionary] = []
	for event in _control_events:
		if not bool(event.get("acked", false)):
			pending.append(event.duplicate())
	return pending


# Acknowledges a control event by its stable ID.
# Returns true if the event was found and acknowledged for the first time.
# Returns false if the event is unknown or was already acknowledged.
func acknowledge_control_event(event_id: String) -> bool:
	for event in _control_events:
		if event.get("id", "") == event_id:
			if bool(event.get("acked", false)):
				return false
			event["acked"] = true
			return true
	return false
