# Implementation roadmap

Reviewed: 2026-12-11. Dependency-ordered milestones. Nothing here is started.
Each milestone leaves existing standalone/LAN/private-room play working and
passes the existing Godot tests listed in `docs/PROJECT_STATUS.md`.

```mermaid
flowchart LR
  M1[M1 Backend foundation<br/>+ DB + auth] --> M2[M2 Match-server<br/>managed mode + hardening]
  M1 --> M3[M3 Allocation +<br/>control channel]
  M2 --> M3
  M3 --> M4[M4 Casual matchmaking<br/>+ private rooms via backend]
  M3 --> M5[M5 Results + history]
  M5 --> M6[M6 Ratings, ranked queue,<br/>leaderboards, seasons]
  M4 --> M6
  M2 --> M7[M7 Reconnection]
  M4 --> M8[M8 Rematch + room continuity]
  M7 --> M8
  M6 --> M9[M9 Anti-abuse + ops]
  M7 --> M10[M10 Load test + launch hardening]
  M9 --> M10
```

## M1 — Backend foundation, database, authentication

- **Objective:** accounts, tokens and profiles; the database and migration system.
- **Existing files affected:** none required. Optional: `ServerConfig.gd`
  (API base URL), `Net.gd` (HTTP client), `player_progress.gd` (store tokens).
- **New components:** backend service skeleton (runtime per D-2), schema
  (`accounts`, `credentials`, `auth_identities`, `auth_sessions`, `profiles`,
  `player_stats`), `auth` and `profiles` modules, `/healthz`, structured
  logging, rate limiter, container image, CI job.
- **Dependencies:** decisions D-2, D-4, D-12.
- **Acceptance criteria:** guest and email registration/login; access token
  expiry; refresh rotation; reuse of an old refresh token revokes the family;
  logout revokes; profile edit validated; all endpoints in
  [api-specification §2.1–2.2](api-specification.md) behave as specified.
- **Testing:** unit tests (password hashing, token claims), integration tests
  against a real PostgreSQL, rate-limit tests, security tests for token reuse.
- **Risks:** secure token storage on mobile (D-12); account-recovery policy
  for guests (D-4).

## M2 — Match-server managed mode and hardening

- **Objective:** make `server_main.gd` usable under backend control without
  breaking standalone mode.
- **Existing files affected:** `scripts/server/server_main.gd`,
  `scripts/net/LanMatchHost.gd` (lag credit, seed), `scripts/net/Net.gd`
  (hello/welcome), `Containerfile`.
- **New components:** config parsing (`MODE`, …), `hello`/ticket admission,
  seat table identity, per-seat rate limits and size bounds, server-computed
  lag credit, RNG seed recording, structured logs, `max_matches`, drain
  support; fuzz/malformed-input tests.
- **Dependencies:** none for the server side (can proceed in parallel with M1);
  the protocol in [api-specification §3.2](api-specification.md#32-proposed-additions-managed-mode).
- **Acceptance criteria:** in `standalone` mode all existing tests still pass
  unchanged; in `managed` mode a connection without a valid ticket is
  rejected; client-supplied identity and `lag_credit_ms` are ignored; malformed
  payloads yield `error` and never abort the process.
- **Testing:** the existing `tools/test_server_*.gd` and `tests/test_server_rematch.gd`
  as regressions; new tests for ticket admission, rate limiting, malformed
  input; a test that two sockets cannot take one seat.
- **Risks:** `assert`-driven code paths (F-6); a deterministic-RNG change in
  `GameState` must not alter rules behavior (covered by `tests/test_rules.gd`).

## M3 — Allocation and control channel

- **Objective:** backend knows the fleet and can create matches on it.
- **Existing files affected:** `server_main.gd` (control client).
- **New components:** `allocation` module, `match_servers`, `matches`,
  `match_participants`, `private_rooms` tables; control channel (register,
  heartbeat, allocate, ack, cancel, drain); fleet reconciliation.
- **Dependencies:** M1, M2.
- **Acceptance criteria:** instance registers and heartbeats; backend
  allocates a match with ticket hashes; capacity is never exceeded under
  concurrent allocations; heartbeat loss marks the instance offline and voids
  its matches; reconnecting instance resyncs.
- **Testing:** integration tests with a scripted fake instance, then real
  headless Godot instance; concurrency test on capacity accounting.
- **Risks:** control-socket routing across backend replicas; protocol
  versioning discipline.

## M4 — Casual matchmaking and backend-managed private rooms

- **Objective:** casual queue and private rooms go through the backend.
- **Existing files affected:** `Net.gd`, `scripts/ui/room_screen.gd`,
  `scripts/ui/quick_play_screen` / `online_wait` flow, `ranked.gd` (later),
  `scripts/online/RoomSession.gd`.
- **New components:** `matchmaking` module (queue, tickets), REST endpoints
  in [api §2.3](api-specification.md), client matchmaking flow, a
  server-backed `RoomService` implementation for rooms.
- **Dependencies:** M1, M3 (and M2 for tickets).
- **Acceptance criteria:** two authenticated clients are paired and join the
  allocated match; ticket cannot be used by another account or match; leaving
  the queue works; multiple simultaneous matches run independently (the old
  one-public-match limit no longer applies in managed mode); private-room
  create/join by code works with real identities.
- **Testing:** headless multi-client integration tests (extend
  `tools/test_server_two_clients.gd` / `test_server_four_clients.gd` patterns),
  queue race tests, UI test for the room screen.
- **Risks:** client UX for assignment timing; D-3 (Redis vs. Postgres queue).

## M5 — Authoritative results and match history

- **Objective:** server-reported, idempotent result storage and history.
- **Existing files affected:** `server_main.gd`, `LanMatchHost.gd`
  (result extraction from `GameState`), `Net.gd`/UI to display results.
- **New components:** `results` module, `result_reports`, report signing,
  disk-buffered retry on the match server, `history` endpoints,
  `player_stats` updates; client history screen.
- **Dependencies:** M3 (M4 for realistic flows).
- **Acceptance criteria:** exactly one committed result per match even with
  duplicate/replayed reports; result from the wrong instance is rejected;
  backend outage during completion does not lose the result; abandonment is
  recorded as such; history pagination correct.
- **Testing:** duplicate/replay/forged report tests, outage-and-recover test,
  transaction rollback test.
- **Risks:** mapping `GameState` outcomes (winner, eliminations,
  `OutReason`) to placements for 3–4 players (D-6).

## M6 — Ratings, ranked queue, leaderboards, seasons

- **Objective:** replace local ranked with server-authoritative ranking.
- **Existing files affected:** `scripts/ui/ranked.gd`,
  `scripts/progression/player_progress.gd` (ranked fields become a cache;
  `record_ranked_result` retired for online ranked), `table.gd` (stop calling
  local ranked recording for online matches), dashboard ranked widgets.
- **New components:** `ratings`, `seasons`, `leaderboards` modules;
  `season_ratings`, `rating_events`, `seasons`; ranked queue rules;
  leaderboard cache.
- **Dependencies:** M4, M5; decisions D-6, D-10.
- **Acceptance criteria:** rating changes appear only via committed results;
  the ledger reconciles with `season_ratings`; concurrent matches for one
  player serialize correctly; leaderboard order and tie-breaks match the
  spec; season rollover works without data loss.
- **Testing:** pure-function tests for the rating algorithm with fixed
  vectors; reconciliation test; concurrency test; season boundary tests.
- **Risks:** rating-system choice (D-6); migration of existing local
  `rank_points` (decide whether to ignore or import — not trusted).

## M7 — Disconnect handling and reconnection

- **Objective:** grace window and secure resume.
- **Existing files affected:** `server_main.gd`, `LanMatchHost.gd`
  (`handle_disconnect` split into *disconnect* and *forfeit*), `Net.gd`,
  `table.gd`.
- **New components:** reconnect tokens, `resume`, `player_status`,
  `GET /v1/matches/active`, client resume flow.
- **Dependencies:** M2, M3 (M5 for abandonment recording).
- **Acceptance criteria:** a client reconnecting within grace regains its seat
  and a correct snapshot; clock keeps running; grace expiry forfeits; an old
  token/second connection cannot hijack a seat; app-kill recovery works.
- **Testing:** headless tests that kill and restore sockets; token reuse
  tests; four-player continuation tests (extend `test_server_four_clients.gd`).
- **Risks:** interaction with the existing UI exit/lobby flows; D-7.

## M8 — Rematch and room continuity

- **Objective:** backend-registered rematches; private rooms survive a match.
- **Existing files affected:** `server_main.gd` (`_handle_rematch_request`),
  `Net.gd`, `main.gd`, `room_screen.gd`, `table.gd`.
- **New components:** rematch vote endpoint, `rematch_of` linkage, same-server
  fast path.
- **Dependencies:** M4, M5, M7.
- **Acceptance criteria:** rematch creates a new rated match; host stays in a
  still-open room after a match; unanimous-vote and timeout paths tested.
- **Testing:** extend `tests/test_server_rematch.gd`; room-screen flow tests.
- **Risks:** race between rematch votes and disconnects.

## M9 — Anti-abuse and operations

- **Objective:** detection, moderation hooks, observability.
- **Existing files affected:** none required.
- **New components:** `abuse_flags`, `audit_log`, repeat-pairing and
  abandonment detectors, suspension flow, metrics/alerts/dashboards, admin
  tooling (private listener).
- **Dependencies:** M5, M6.
- **Acceptance criteria:** documented alerts fire in test; suspended accounts
  cannot log in, queue, or refresh; detectors produce flags on seeded
  scenarios without auto-banning.
- **Testing:** scenario tests with synthetic matches; alert dry-runs.
- **Risks:** false positives; moderation workload and policy (needs owner).

## M10 — Load testing and launch hardening

- **Objective:** determine capacities and prove the deployment.
- **Existing files affected:** `Containerfile`, `ServerConfig.gd` (production
  URLs via config).
- **New components:** load tools (simulated clients), chaos tests (kill
  server/backend/Redis), backup/restore drill, runbook, TLS setup, CI image
  pipeline.
- **Dependencies:** M7, M9.
- **Acceptance criteria:** measured `MAX_MATCHES` per instance size, queue
  throughput, result-commit latency, and recovery behavior documented; restore
  drill succeeds; a Debian-based image runs the non-root headless server and
  passes the healthcheck.
- **Testing:** soak test (hours), failure injection, rollback drill.
- **Risks:** discovering Godot headless performance limits (D-1); mobile
  network variability.

## Recommended first milestone

**M2 — match-server managed mode and hardening**, started in parallel with
M1 if resources allow, because it:

1. touches only existing, already-tested server code and is guarded by a mode
   flag (no behavior change for current players);
2. removes concrete current weaknesses (client-controlled `lag_credit_ms`,
   spoofable identity, assert-reachable crashes) before anything depends on
   the server;
3. fixes the protocol (`hello`, seat table, result message) that M3–M5 build on.

If only one track can proceed, start with **M1** for the longest-lead items
(auth, schema, deployment pipeline) — but the owner must first settle
D-2, D-4 and D-12.
