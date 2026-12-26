# Matchmaking and match lifecycle

Reviewed: 2026-12-11. Flows below are **proposals** except where “today” is
stated. Message names refer to [api-specification.md](api-specification.md).

## 1. Registration and login

```mermaid
sequenceDiagram
  participant C as Client
  participant B as Backend (auth)
  participant DB as PostgreSQL
  C->>B: POST /v1/auth/guest {device_secret}
  B->>DB: find credential by hash(device_secret) or create account+profile
  B->>DB: insert auth_sessions (family F, refresh hash)
  B-->>C: access_token (15m), refresh_token
  Note over C: Later: POST /v1/auth/register {email, password, link_guest}
  C->>B: POST /v1/auth/register
  B->>DB: attach password credential to the same account (argon2id)
  B-->>C: new token pair
```

Today: none of this exists; identity is a client-generated string.

## 2. Token issuance, validation, expiry, revocation

| Stage | Rule |
| --- | --- |
| Issue | Access JWT (≈15 min, asymmetric signature, `sub`, `sid`, `exp`, `jti`). Refresh = 256-bit random, stored only as SHA-256, bound to `family_id`. |
| Validate | Backend verifies signature, `exp`, `aud/iss`, then checks `sid` against a Redis revocation set. Match servers do **not** validate access tokens. |
| Expire | Client refreshes on `401 token_expired` (once, then retries the request). |
| Rotate | Each refresh issues a new refresh token and marks the old one replaced. |
| Reuse detection | Presenting a replaced refresh token revokes the whole family and logs `audit_log` (`token_reuse`). |
| Revoke | Logout, “log out all devices”, password change, admin suspension → set `revoked_at`, add `sid` to the Redis denylist for the remaining access-token lifetime. |

## 3. Casual matchmaking

1. Client `POST /v1/matchmaking/tickets {queue:"casual", mode_id, player_count}`.
2. Backend checks the account is not already in a ticket or `in_progress`
   match (`409` otherwise), adds the ticket to the `casual` queue.
3. Pairing: FIFO per (`mode_id`, `player_count`). When enough tickets exist
   (or a wait threshold passes, see D-open below), group is formed.
4. `allocation` creates the match and reserves a server (§5).

Today: `server_main._try_match_queue` pairs the first `_target_players`
connected sockets, one active public match per process. Existing behavior is
preserved in `standalone` mode.

## 4. Ranked matchmaking

- Queue `ranked`, 2 players only (D-6), classic mode, 10-minute clock
  (the value shown in `ranked.gd`; the server's clock comes from
  `ModeCatalog`/`GameMode.rules.clock_ms`).
- Pair by rating window: start at ±100 around the searcher's rating,
  widen by +50 every 10 s up to a cap, favoring the oldest ticket. Provisional
  players (few ranked games) pair with a wider window. Exact numbers are
  tunables, not decisions made here.
- A ticket is matched only when **both** players' windows contain each
  other (symmetric rule) to prevent farming of lower-rated players.
- Ranked matches belong to the current season (`matches.season_id`).
- Anti-repeat: avoid pairing the same two accounts more than *k* times per
  hour (win-trading mitigation, see security doc).

```mermaid
sequenceDiagram
  participant A as Client A
  participant B as Client B
  participant BE as Backend (matchmaking)
  participant R as Redis
  A->>BE: POST /matchmaking/tickets (ranked)
  BE->>R: ZADD mmq:ranked (rating A)
  B->>BE: POST /matchmaking/tickets (ranked)
  BE->>R: ZADD mmq:ranked (rating B)
  loop every 1s
    BE->>R: scan windows, find mutual pair
  end
  BE->>BE: allocation.create_match(A,B)
  A->>BE: GET /matchmaking/tickets/{id}
  BE-->>A: matched + assignment
```

## 5. Match server allocation

```mermaid
sequenceDiagram
  participant BE as Backend (allocation)
  participant DB as PostgreSQL
  participant MS as Match server
  BE->>DB: txn: choose server with spare capacity, insert matches(allocating)+participants(ticket_hash), active_matches+1
  BE->>MS: allocate {match_id, queue_type, mode_id, player_count, seats, ticket hashes, result_secret, grace_ms, join_deadline_ms}
  alt accepted
    MS-->>BE: allocate_ack {status: "accepted", match_id}
    BE->>DB: matches.status = awaiting_players
    BE-->>BE: mark tickets matched (clients receive assignment)
  else rejected
    MS-->>BE: allocate_ack {status: "rejected", reason}
    BE->>DB: matches.status = voided, active_matches-1
    BE-->>BE: requeue players (keep original queue time), try another server
  end
```

**Implemented in `server_main.gd` (Batch 1):** The match server exposes `register_managed_allocation(allocation)` which validates the allocation (`protocol_version`, `match_id`, `mode`, `queue_type`, `player_count`, contiguous unique seats, unique account IDs and ticket hashes, `result_secret`, `grace_ms`, `join_deadline_ms`) and reserves capacity atomically only when accepted. Rejected allocations consume no capacity. Each accepted allocation emits a `match_allocated` control event retrievable via `get_pending_control_events()` and acknowledgeable via `acknowledge_control_event(event_id)`.

Server choice: lowest load among `ready` servers in the preferred region
(D-14), excluding `draining`. If none: `503 no_capacity` for the ticket, with
the player kept in queue until a timeout.

**Mode selection:** The `MODE` environment variable selects the server's operating mode. It defaults to `standalone` when absent and accepts only `standalone` or `managed`; any other value (including empty) fails startup. In `managed` mode, `PORT` and `MAX_MATCHES` are required and validated at startup. Existing standalone queue-based matchmaking is unchanged.

## 6. Joining a match securely

```mermaid
sequenceDiagram
  participant C as Client
  participant MS as Match server
  participant BE as Backend
  C->>MS: WSS connect (TLS)
  C->>MS: hello {match_id, match_ticket}
  MS->>MS: sha256(ticket) == seat.ticket_hash? seat not taken?
  alt valid
    MS-->>C: welcome {seat, reconnect_token}
    MS->>BE: player_joined
    Note over MS: when all seats connected: match_started
    MS->>BE: match_started {rng_seed}
    MS-->>C: match_start + snapshot (existing messages)
  else invalid / late
    MS-->>C: close 4401
  end
```

- The ticket is single-seat, single-match, expires at `join_deadline_ms`, and
  is useless for any other match. Only the hash exists on the server.
- If a seat is not connected by the deadline the backend cancels: casual →
  void and requeue connected players; ranked → void with no rating change
  (D-7 decides whether a no-show is penalized).

## 7. Gameplay communication

Unchanged: client sends `action`; server validates (`validate_action`),
applies (`handle_action`), runs `tick`, and broadcasts per-viewer snapshots.
Additions: bind seat to account at `hello`, ignore client `lag_credit_ms`,
per-seat rate limit, `client_seq` de-duplication. The backend is not
contacted per action.

## 8. Disconnect and reconnection

Today: `handle_disconnect` eliminates the player immediately; there is no
resume. The remaining players get `player_left` / `opponent_left`.

Target:

```mermaid
stateDiagram-v2
  [*] --> Connected
  Connected --> Disconnected: socket closed / missed pings
  Disconnected --> Connected: resume {reconnect_token} within grace
  Disconnected --> Forfeited: grace expired
  Connected --> Forfeited: player leaves explicitly
  Forfeited --> [*]
```

- On disconnect the server marks the seat `disconnected`, notifies others
  (`player_status`), **keeps the chess clock running** for that player
  (they lose by timeout if it elapses), and starts the grace timer
  (D-7: e.g. 30–60 s).
- `resume` with the current reconnect token restores the seat, resends
  `welcome` and a fresh snapshot, and rotates the token. Wrong/old token →
  `4401`; a second live connection for the seat → the **newer** connection
  wins after the token check and the old socket is closed.
- Grace expiry → `LanMatchHost.handle_disconnect` (existing behavior) and
  `outcome = abandon` in the result.
- If the **app was killed**, the client calls `GET /v1/matches/active`,
  obtains a fresh assignment/reconnect token and resumes.
- Match-server crash or backend outage: see
  [api-specification.md §4.3](api-specification.md#43-failure-semantics).
  A match with no result after heartbeat timeout becomes `voided` (no rating
  change, to be conservative).
- Private rooms: when the host leaves the room closes (as now); when a guest
  leaves the room stays open (implemented now via `room_open`).

## 9. Match completion and result verification

```mermaid
sequenceDiagram
  participant MS as Match server
  participant BE as Backend (results)
  participant DB as PostgreSQL
  participant R as Redis
  MS->>MS: game over (GameState.is_game_over() != 0) or abandonment
  MS->>BE: match_result {report_id, participants, end_reason, rng_seed, sig}
  BE->>BE: authenticate instance, verify HMAC, check instance == matches.server_id
  BE->>BE: validate participants == seats, placements unique, status transition legal
  BE->>DB: txn: result_reports, matches, match_participants, rating_events, season_ratings, player_stats
  alt first valid report
    BE-->>MS: ack_result accepted
    BE->>R: ZADD lb:{season} rating (post-commit)
  else duplicate report_id / already completed
    BE-->>MS: ack_result duplicate (no state change)
  else invalid
    BE->>DB: result_reports(accepted=false); abuse_flags / audit_log
    BE-->>MS: ack_result rejected
  end
```

The backend does not re-run gameplay. If D-11 retains action logs, a future
audit job can deterministically replay sampled matches.

## 10. Rating updates

- Triggered only inside the completion transaction for `queue_type = 'ranked'`
  matches with `status = completed` (and for `abandon` outcomes per D-7).
- Algorithm: pure function `(ratings, outcomes, provisional flags) →
  new ratings`, versioned by `algorithm_version`. The choice (Elo-style vs.
  Glicko-2) and the 3–4 player rule are **open (D-6)**. The existing
  client `+28/−14` is **not** reused.
- Inputs are read **inside** the transaction after locking the
  `season_ratings` rows in account-id order, so concurrent matches for the same
  player serialize correctly.
- Outputs: `rating_events` (ledger) + updated `season_ratings`.
- Clients are told the result via `GET /v1/matches/{id}` (or push);
  `Progression.rank_points` becomes a cache refreshed from `GET /v1/me`.

## 11. Leaderboard updates

- Source of truth: `season_ratings` (indexed by `season_id, rating DESC`).
- Cache: Redis sorted set `lb:{season}`, updated after commit with the
  committed rating (idempotent). A periodic job (and cold start) rebuilds it
  from Postgres; on cache miss/failure requests fall back to the indexed
  query.
- Provisional players are excluded from public ranks until they reach the
  threshold (D-6).

## 12. Rematch

Today: in a room the server holds `rematch_requests`; unanimous votes call
`_start_match(room, true)` and send `rematch_started`. Not wired end-to-end
for private rooms in the client UI (see `docs/PROJECT_STATUS.md`).

Target: a rematch is a **new** backend-registered match, because results and
ratings are per match.

1. After `match_over`, a client calls `POST /v1/matches/{id}/rematch`.
2. Backend records the vote (Redis, TTL ~60 s). When all seats voted it creates
   a new match with `rematch_of = id`, same seat accounts, allocated on the
   **same** server when capacity allows (fast path, same sockets continue via
   `rematch_started`), otherwise normally.
3. Ranked rematches are rated like any ranked match, but repeated rematches
   between the same pair are counted by the anti-repeat rule.
4. Timeout or any `no` closes the session; players return to the lobby.
5. Private rooms keep the room (and code) open after a match as now; the
   rematch/“return to lobby” choice is made in the room.

## Open tuning items (not decisions)

Queue wait thresholds, window growth, ticket lifetimes, grace period, vote
timeout. Defaults above are starting points to validate with load tests in
the corresponding milestone.
