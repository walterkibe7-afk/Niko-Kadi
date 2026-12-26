# Security and reliability

Reviewed: 2026-12-11. **Status:** none of the controls below exist today
unless stated. This document also lists the concrete weaknesses found in the
current code.

## 1. Findings in the current implementation

| # | Finding | Where | Severity | Addressed by |
| --- | --- | --- | --- | --- |
| F-1 | Plaintext transport: `ws://` to a private IP; no TLS anywhere | `scripts/net/ServerConfig.gd` | High for any internet exposure | §2 |
| F-2 | Identity is whatever the client sends; two clients can claim the same `user_id`; display names unvalidated | `server_main._remember_identity` | High | §3, §4 |
| F-3 | Client controls `lag_credit_ms` and the server passes it to the clock | `server_main._handle_action` → `LanMatchHost.handle_action` | Medium (client sends 0 today) | §5 |
| F-4 | Ranked outcome and rating are computed and stored on the client | `player_progress.gd` `record_ranked_result` | High for any competitive ladder | results flow, [lifecycle §9](matchmaking-and-match-lifecycle.md#9-match-completion-and-result-verification) |
| F-5 | Unauthenticated sockets can create unlimited rooms / spam messages; no rate limits, no max connections, no max message size handling | `server_main.gd` | High | §7 |
| F-6 | `assert`s and `OS.crash` in server paths; a malformed message that slips past validation could abort the process and every room on it | `LanMatchHost.handle_action`, `server_main._ready` | Medium | §5 |
| F-7 | No reconnection: any network blip eliminates the player | `handle_disconnect` | Reliability | [lifecycle §8](matchmaking-and-match-lifecycle.md#8-disconnect-and-reconnection) |
| F-8 | Room codes are 6 characters from a 32-char alphabet generated with non-cryptographic `randi()` and can be probed without a rate limit | `_generate_room_code` | Medium | §7 |
| F-9 | Unclassified connections are auto-queued after 3 s | `_classify_idle_peers` | Low (policy) | managed mode drops anonymous access |
| F-10 | The server never limits the total number of matches or connections | `server_main.gd` | Medium | capacity (`MAX_MATCHES`) |
| F-11 | No RNG seed recorded; matches cannot be audited by replay | `Deck.shuffle`, `GameState.start_game` | Low–Medium | seed in result |
| F-12 | Legacy relay accepts arbitrary JSON from anyone, no auth | `kadi_relay_server.mjs` | Medium if deployed | retire or isolate (D-9) |

## 2. Transport security (WSS/TLS)

- All client traffic uses HTTPS (REST) and WSS (gameplay). TLS 1.2+ (1.3
  preferred) terminates at the reverse proxy; the match server and backend
  listen on a private network only. `Net._connect_ws` already accepts
  `wss://` (assertion at the `server_url` check) so the client needs no new
  transport.
- Release builds reject `ws://` and `http://`; development builds may allow
  them behind an explicit flag.
- Certificates are managed by the operator (ACME or manual); the system does
  not assume a CA or DNS provider. Short-lived certs with automatic renewal.
- Optional hardening (decision for later): certificate/SPKI pinning for the
  API host in the mobile client; it adds rotation complexity.
- The backend ↔ match-server control channel is WSS as well, additionally
  restricted by network policy (match servers' egress to the backend only).

## 3. Authentication and authorization

- Passwords: argon2id with per-user salt and server-side pepper held outside
  the database; minimum length 10; breached-password check optional.
- Guest accounts: 256-bit device secret generated on first launch; only its
  SHA-256 is stored. Loss of the secret loses the account unless linked to an
  email (D-4).
- Tokens: see [lifecycle §2](matchmaking-and-match-lifecycle.md#2-token-issuance-validation-expiry-revocation).
  Refresh rotation with family revocation on reuse.
- Authorization is by `sub` ownership checks (tickets, sessions, matches) and
  role claims for ops endpoints. Ops/admin endpoints are not exposed on the
  public listener.
- Client token storage: D-12.

## 4. Match-specific session credentials

- **Match ticket:** 256-bit random, one per seat per match; backend stores
  its hash in `match_participants.ticket_hash`; the match server stores the
  same hash; the client holds the plaintext. Expires at `join_deadline_ms`
  and is invalidated on first successful `hello`, after which the
  **reconnect token** (rotating, same properties) takes over.
- Constant-time comparison on the hash. Failed `hello` attempts are counted per
  IP and per match; repeated failures close and ban the IP for a window.
- The match server derives identity **only** from the seat table the backend
  sent. In managed mode `user_id` / `display_name` fields from clients are
  ignored.
- Per-match `result_secret` signs the result message (see
  [api-specification §4](api-specification.md#4-backend--match-server-protocol)).

## 5. Server-side validation

Keep: every action goes through `LanMatchHost.validate_action` (turn order,
card ownership, rule legality), and hidden hands never leave the server
(`build_snapshot_for`).

Add:

- Ignore `lag_credit_ms` from the client; compute credit server-side from
  measured RTT with a cap.
- Bound message size, nesting and array lengths **before** parsing/dispatch
  (a card list longer than the hand, huge strings).
- Make the `assert`s in `handle_action` unreachable from the network: add
  tests that feed malformed payloads and verify an `error`, never an abort.
  Prefer returning errors to `assert` in network-facing paths.
- `client_seq` de-duplication so a replayed action packet is a no-op.
- Time-based sanity: reject actions older than the current snapshot version
  once a version counter exists.

## 6. Replay and duplicate-result protection

- `match_result` carries a server-generated `report_id`; DB uniqueness on
  `(match_id, report_id)` and a conditional status transition make resubmission
  a no-op (`ack_result duplicate`).
- Only the instance assigned to the match (`matches.server_id`) may report; a
  different instance's report is rejected and logged.
- Signature with the per-match secret; the secret is discarded after
  completion.
- `rating_events UNIQUE (match_id, account_id)` is a second line of defence
  against double application.
- Clients cannot report results at all.
- Control messages carry `id`; the backend keeps a short-lived seen-set to
  drop replayed control frames.

## 7. Rate limiting and abuse controls

| Surface | Limit (starting values, tunable) | Enforcement |
| --- | --- | --- |
| `POST /auth/login`, `/auth/register`, `/auth/guest` | per IP and per email; exponential backoff after repeated failures | Redis counters |
| Refresh | per session | Redis |
| Matchmaking tickets | 1 active ticket per account; create rate per minute | Redis + DB check |
| Room code probes (`join_room` / `POST /rooms/{code}/join`) | few failures per minute per IP and per account | Redis; generic `room_not_found` |
| WebSocket messages | per-seat messages/second and per-connection byte budget; excess → `error`, then close `4429` | match server |
| Connections | max pending (pre-`hello`) sockets per IP; `hello` timeout (e.g. 5 s) | match server + proxy |
| Room codes | use a CSPRNG (`Crypto.generate_random_bytes`) instead of `randi()` and keep codes short-lived | match server |

Abuse detection (flags, not automatic bans at first): repeated abandonment
in ranked, repeated pairing between the same accounts with consistent outcome
(win-trading), many accounts from one device/IP in one queue, extreme
action rates, impossible timing patterns. Flags go to `abuse_flags` for
review; suspension sets `accounts.status` and revokes sessions.

## 8. Reconnection security

- Reconnect tokens are bound to `(match_id, seat)`, rotate on every use, and
  only the latest is valid.
- Reconnect is accepted only during the grace window and only from the
  authenticated seat; seat takeover by a second connection requires the
  current token.
- A reconnecting client receives a **fresh snapshot** built for its own seat;
  no history of other players' hands is replayed.

## 9. Match-result integrity

Combines: authenticated instance channel, per-match HMAC, seat-table identity
(the server, not clients, names the players), one-way status transitions, DB
uniqueness constraints, structural validation, and optional action-log replay
audit (D-11). Residual risk: a compromised match server could lie about
results. Mitigations: per-instance keys that can be revoked, anomaly checks
(impossible durations, win rates), isolation of match servers from the
database, and fast key rotation.

## 10. Logging, monitoring, alerting

- **Logs:** structured JSON to stdout (container-friendly), with
  `request_id`, `account_id`, `match_id`, `instance_id`. No tokens, passwords
  or ticket plaintext are ever logged.
- **Metrics** (Prometheus text format, provider-neutral): API latency and
  error rate by route, auth failures, queue length and wait time, matches
  allocated/completed/voided, fleet capacity, heartbeat age, match-server tick
  time p99, snapshot bytes, active connections, result-commit latency,
  `result_reports` rejected count, DB pool saturation.
- **Alerts:** no ready match servers; allocation failure rate; heartbeat loss;
  rejected/duplicate result spikes; auth-failure spike; DB replication lag or
  backup failure; certificate expiry.
- **Audit:** `audit_log` for token reuse, suspensions, admin actions.
- **Tracing:** `request_id` propagated from REST into control-channel messages.

## 11. Reliability

| Risk | Mitigation |
| --- | --- |
| Match-server crash | Heartbeat detects; matches without a result are voided (no rating change); players returned to lobby; D-1 affects blast radius. |
| Backend restart | Stateless replicas; control sockets reconnect and `register` resyncs state; results buffered on the match server until acked. |
| Redis loss | Queues and caches rebuild; no results lost. |
| DB outage | Matches in progress continue (gameplay does not need the DB); results queue on match servers; API returns `503`. |
| Thundering reconnects | Jittered backoff on clients and instances. |
| Deploys | Drain match servers (no new matches, wait for completion); backend rolling restart. |
| Data loss | Backups and restore drills ([deployment](deployment-architecture.md)). |

## 12. Not assessed

Legal/privacy compliance (D-13), payment security (no payment flow exists),
device-integrity attestation (not assumed), and DDoS protection beyond rate
limits (depends on the hosting environment).
