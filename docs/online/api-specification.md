# API specification

Reviewed: 2026-12-11. **Status: Missing** for everything except the match-server
gameplay messages in §3.1, which are **Implemented** in
`scripts/server/server_main.gd` / `scripts/net/Net.gd`. All other endpoints and
messages are proposals.

## 1. Conventions

- Base path `/v1`, JSON bodies (`Content-Type: application/json`), UTF-8, HTTPS only.
- Auth header: `Authorization: Bearer <access_token>` unless marked **public**.
- Ids are UUID strings; times are RFC 3339 UTC.
- Mutating requests that must be safe to retry accept an
  `Idempotency-Key` header (matchmaking ticket creation, registration).
- Pagination: cursor-based, `?limit=` (default 20, max 100) and `?cursor=`;
  responses carry `next_cursor` or `null`.

### Error format

```json
{ "error": { "code": "token_expired", "message": "Access token expired", "request_id": "…", "details": {} } }
```

| HTTP | Typical `code` values |
| --- | --- |
| 400 | `invalid_request`, `invalid_display_name` |
| 401 | `unauthenticated`, `token_expired`, `token_revoked`, `invalid_credentials` |
| 403 | `forbidden`, `account_suspended` |
| 404 | `not_found`, `room_not_found` |
| 409 | `already_in_queue`, `already_in_match`, `email_taken`, `name_taken`, `stale_state` |
| 422 | `validation_failed` |
| 429 | `rate_limited` (with `Retry-After`) |
| 503 | `no_capacity`, `maintenance` |

Clients must treat unknown `code`s as generic failures of the HTTP class.
Responses never reveal whether an email exists on login/recovery paths.

## 2. Client REST API

### 2.1 Authentication

| Method & path | Auth | Request | Response |
| --- | --- | --- | --- |
| `POST /v1/auth/guest` | public, rate-limited per IP | `{ "device_secret": "<32+ random bytes b64>", "display_name"?: string }` — first call creates the account; later calls with the same secret log in | `201/200` `{ "account_id", "access_token", "refresh_token", "expires_in": 900 }` |
| `POST /v1/auth/register` | public | `{ "email", "password", "display_name" }`, optionally `{ "link_guest": true }` with a valid access token to upgrade a guest account | `201` same token payload |
| `POST /v1/auth/login` | public, rate-limited per IP+email | `{ "email", "password" }` | `200` token payload; uniform `invalid_credentials` on any failure |
| `POST /v1/auth/refresh` | refresh token in body | `{ "refresh_token" }` | `200` new token pair; old refresh token invalidated. Reuse of an invalidated token → `401 token_revoked` and revokes the whole family |
| `POST /v1/auth/logout` | bearer | `{ "all_devices"?: bool }` | `204`; revokes current (or all) refresh families |
| `GET /v1/auth/sessions` | bearer | — | list of device sessions |
| `DELETE /v1/auth/sessions/{id}` | bearer | — | `204` |

Access token claims: `sub` (account id), `sid` (session id), `iat`, `exp`,
`iss`, `aud`, `jti`. Lifetime ≈ 15 min (tunable). Refresh lifetime e.g.
30 days sliding. Revocation of access tokens before `exp` is by `sid`
denylist in Redis (TTL = remaining lifetime) checked on every request.

### 2.2 Profiles and statistics

| Method & path | Auth | Notes |
| --- | --- | --- |
| `GET /v1/me` | bearer | `{ account_id, display_name, avatar_id, created_at, ranked: {rating, provisional, season_id, rank?}, stats }` |
| `PATCH /v1/me/profile` | bearer | `{ display_name?, avatar_id? }`; server validates length/charset/profanity policy; `409 name_taken` per policy D-4 |
| `GET /v1/players/{account_id}` | bearer | Public subset only: name, avatar, rating, public stats |
| `GET /v1/players/{account_id}/stats` | bearer | `{ ranked_games, ranked_wins, casual_games, casual_wins, best_streak, … }` computed from `player_stats` |

### 2.3 Matchmaking

| Method & path | Auth | Request | Response |
| --- | --- | --- | --- |
| `POST /v1/matchmaking/tickets` | bearer + `Idempotency-Key` | `{ "queue": "casual" \| "ranked", "mode_id": "classic", "player_count": 2..4 }` (ranked: 2 only until D-6) | `201 { ticket_id, status: "searching", expires_at }` — `409 already_in_queue/already_in_match` |
| `GET /v1/matchmaking/tickets/{id}` | bearer (owner) | — | `{ status: "searching" \| "matched" \| "cancelled" \| "expired", assignment? }` |
| `DELETE /v1/matchmaking/tickets/{id}` | bearer (owner) | — | `204`; no-op if already matched |
| `GET /v1/matchmaking/events` | bearer, WebSocket (optional optimization) | — | pushes the same status objects; polling remains the baseline |

`assignment`:

```json
{ "match_id": "uuid", "endpoint": "wss://play.example.net/m/ab12", "match_ticket": "opaque", "seat": 1, "expires_at": "…", "queue": "ranked" }
```

Private rooms:

| Method & path | Notes |
| --- | --- |
| `POST /v1/rooms` | `{ mode_id, player_count }` → allocates a private room on a match server; response is an `assignment` plus `room_code`. |
| `POST /v1/rooms/{code}/join` | → `assignment` for the joiner, or `404 room_not_found` / `409 room_full`. Replaces the client-supplied identity in today's `join_room`. |

### 2.4 Match sessions

| Method & path | Auth | Notes |
| --- | --- | --- |
| `GET /v1/matches/active` | bearer | The caller's in-progress match, if any, with a **fresh** `assignment` and `reconnect_token` — the client's recovery entry point after an app kill. |
| `POST /v1/matches/{id}/reconnect-token` | bearer | Issues a new reconnect token for the caller's seat (invalidates the previous one). |
| `POST /v1/matches/{id}/rematch` | bearer | Ranked/casual rematch is a **new** match created by the backend (see lifecycle §9). Returns `202` when waiting on other seats, or the new `assignment`. |

There is **no** endpoint to submit a result from a client. Results come only
from match servers (§4).

### 2.5 Results, ratings, history

| Method & path | Auth | Notes |
| --- | --- | --- |
| `GET /v1/matches/{id}` | bearer (participant or public per policy) | Final result: mode, queue, `ended_at`, `end_reason`, participants with `placement`, `outcome`, and `rating_change {before, after, delta}` for ranked. 404 until the result is committed (`status` field shows `in_progress`). |
| `GET /v1/me/matches` | bearer | Cursor-paged history, newest first; filters `queue`, `season_id`. |
| `GET /v1/me/rating` | bearer | Current season rating; `GET /v1/me/rating/history?season_id=` returns the `rating_events` ledger (paged). |

### 2.6 Leaderboards and seasons

| Method & path | Auth | Notes |
| --- | --- | --- |
| `GET /v1/seasons/current` | bearer | `{ id, name, starts_at, ends_at }` |
| `GET /v1/leaderboards/{season_id}` | bearer | Top N (paged), `{ rank, account_id, display_name, rating, games }`; ties broken by rating then earliest `updated_at`, then account id. |
| `GET /v1/leaderboards/{season_id}/me` | bearer | Caller's rank and ±k neighbours; `404` if not ranked yet or still provisional (policy D-6). |

Leaderboard responses may be served from the Redis cache (staleness bound
documented to the client by `generated_at`).

### 2.7 Operational (not client-facing)

`GET /healthz` (liveness), `GET /readyz` (DB + Redis), `GET /metrics`
(Prometheus text format; internal network only).

## 3. Match-server gameplay protocol (client ↔ match server, WSS)

### 3.1 Implemented messages (current, JSON over WebSocket)

Client → server: `queue`, `create_room`, `join_room`, `configure_room`,
`request_start`, `guest_ready`, `leave_room`, `action`
(`{action, payload, lag_credit_ms}`), `rematch`, `ping`.

Server → client: `waiting_for_opponent`, `room_created`, `room_state`,
`match_start` / `rematch_started` (`{seat, user_id, setup}`), `snapshot`,
`rematch_waiting`, `opponent_left` (`{message, room_open}`), `player_left`
(`{name}`), `error`, `pong`.

(`room_closed` is also handled by `Net.gd` but `server_main.gd` does not send
it today; it sends `opponent_left` instead.)

Actions accepted by `LanMatchHost.validate_action`: `play_cards`, `pick_up`,
`choose_suit`, `choose_call`, `accept_jump`, `declare_now`, `declare_late`.

### 3.2 Proposed additions (managed mode)

| Direction | Message | Purpose |
| --- | --- | --- |
| C→S | `hello { match_id, match_ticket }` | **First** message after the TLS WebSocket opens; anything else before it closes the socket (`4401`). On success the server binds the socket to the seat. Replaces `user_id`/`display_name` in the other messages (ignored in managed mode). |
| S→C | `welcome { seat, reconnect_token, protocol_version, server_time_ms }` | Ack. `reconnect_token` is single-active, rotated on each successful (re)connect. |
| C→S | `resume { match_id, reconnect_token }` | Reconnect (instead of `hello`) when a seat is in its grace window. |
| S→C | `player_status { seat, state: "connected" \| "disconnected" \| "forfeited", grace_ms? }` | Replaces the name-only `player_left` for managed matches; clients may keep showing the name popup using the seat table from `match_start`. |
| S→C | `match_over { winner_seat?, placements[], end_reason }` | Informational; authoritative result goes to the backend. Rating deltas arrive from the REST API after commit (client polls `GET /v1/matches/{id}`) or via a `rating_update` push. |
| C→S | `action` | Same shape. The server **ignores** `lag_credit_ms` (see security doc). Adds optional `client_seq` (monotonic) for duplicate suppression. |
| S→C | `error { code, message }` | Codes become machine-readable (`out_of_turn`, `invalid_action`, `rate_limited`, …); `message` stays for the existing UI. |

Close codes: `4401` unauthenticated/bad ticket, `4403` seat taken, `4408`
hello timeout, `4429` rate limit, `4000` normal match end, `1008` policy.

## 4. Backend ↔ match-server protocol

Transport: the match server opens a **WSS** connection **to** the backend
(`/internal/v1/fleet`). Messages are JSON, each with `type`, `id` (uuid) and,
for requests, `reply_to` on responses.
Authentication: `Authorization: Bearer <instance_key>` on the upgrade; keys are
per-instance random secrets issued at provisioning and stored hashed
(`match_servers.key_hash`). Messages that grant rating (`match_result`) are
additionally HMAC-SHA256 signed with a per-match secret handed over in
`allocate` (a leaked instance key alone cannot forge another instance's match).

### 4.1 Instance → backend

| Message | Fields | Notes |
| --- | --- | --- |
| `register` | `instance_id, build_version, rules_version, capacity, public_url, region` | Sent on (re)connect. Backend replies `registered { heartbeat_interval_ms }` and replays any matches it believes are allocated to this instance so the instance can confirm or deny them (`resync`). |
| `heartbeat` | `active_matches, connected_players, cpu, mem, tick_ms_p99, draining` | Every 5 s. Missing 3 → instance `offline`; its `in_progress` matches go to recovery (§ lifecycle 8). |
| `allocate_ack` | `match_id, status: "accepted" \| "rejected", reason?` | Reply to `allocate`. `status` is `"accepted"` when the instance reserved capacity and stored the allocation; `"rejected"` with a machine-readable `reason` when validation or capacity checks fail. Rejected allocations consume no capacity. |
| `player_joined` / `player_left` | `match_id, seat, at_ms` | Drives `joined_at/left_at` and presence. |
| `match_started` | `match_id, started_at, rng_seed` | Moves the match to `in_progress`. |
| `match_result` | `match_id, report_id, ended_at, end_reason, participants: [{seat, account_id, outcome, placement, eliminated_reason?}], rng_seed, duration_ms, rules_version, sig` | Exactly once per match; `report_id` is generated by the server so retries are identical. |
| `drain_complete` | — | Sent when `draining` and no matches remain. |

#### `allocate` validation (implemented by `register_managed_allocation`)

The match server validates every `allocate` before accepting. Rejection reasons are machine-readable:

| Reason | Meaning |
| --- | --- |
| `not_managed_mode` | Instance is running in `standalone` mode; managed allocations are not accepted. |
| `invalid_protocol_version` | `protocol_version` missing or empty. |
| `invalid_match_id` | `match_id` missing or empty. |
| `duplicate_match_id` | `match_id` already allocated and tracked by this instance. |
| `invalid_mode` | `mode` is not a registered mode ID (see `ModeCatalog.ids()`). |
| `invalid_queue_type` | `queue_type` is not `casual` or `ranked`. |
| `invalid_player_count` | `player_count` missing or outside the mode's allowed range. |
| `invalid_seats` / `invalid_seat_count` | `seats` missing, not an array, or length != `player_count`. |
| `invalid_seat` | Seat index outside `0..player_count-1` or seat entry is not an object. |
| `duplicate_seat` | Same seat index appears more than once. |
| `non_contiguous_seats` | Seats are not exactly `0..player_count-1`. |
| `invalid_account_id` / `duplicate_account_id` | Account ID missing or repeated across seats. |
| `invalid_ticket_hash` / `duplicate_ticket_hash` | Ticket hash missing or repeated across seats. |
| `invalid_result_secret` | `result_secret` missing or empty. |
| `invalid_grace_period` | `grace_ms` missing or not a positive integer. |
| `invalid_join_deadline` | `join_deadline_ms` missing or not a positive integer. |
| `no_capacity` | `MAX_MATCHES` concurrent allocations already reserved. |

Control events: every accepted allocation emits a `match_allocated` control event with a stable ID (`evt_1`, `evt_2`, …). Events remain in memory for the process lifetime and can be retrieved with `get_pending_control_events()` and acknowledged with `acknowledge_control_event(event_id)`. Duplicate acknowledgements return `false`.

### 4.2 Backend → instance

| Message | Fields | Notes |
| --- | --- | --- |
| `allocate` | `match_id, queue_type, mode_id, player_count, seats: [{seat, account_id, display_name, ticket_hash}], result_secret, grace_ms, join_deadline_ms` | Seat table is authoritative: the server never takes identity from clients. Tickets are delivered **hashed**. |
| `cancel_match` | `match_id, reason` | e.g. a player never connected before `join_deadline_ms`; server tears down and reports `end_reason = voided`. |
| `rotate_ticket` | `match_id, seat, ticket_hash` | Used by reconnect-token issuance. |
| `drain` | — | Stop accepting allocations. |
| `ack_result` | `match_id, report_id, status: accepted \| duplicate \| rejected, reason?` | The server retries `match_result` (same `report_id`) with backoff, persisting it to local disk (`user://`) until acked, so a backend outage does not lose results. |

### 4.3 Failure semantics

- Backend unreachable: the instance keeps running existing matches, refuses
  new `allocate` (it can't get any), buffers results to disk, and reconnects
  with jittered backoff.
- Instance crash: matches on it have no result; the backend marks them
  `voided` after the heartbeat timeout (no rating change) unless the instance
  re-registers and reports (D-1/D-7 determine policy for abandonment).
- Protocol versions: `protocol_version` in `register`/`allocate`; the backend
  refuses incompatible instances.
