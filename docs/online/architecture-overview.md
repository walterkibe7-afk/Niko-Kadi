# Architecture overview

Reviewed: 2026-12-11. Scope: architecture only; no implementation.

## 1. Current state (inspected, not assumed)

| Area | Status | Evidence |
| --- | --- | --- |
| Authoritative match logic | **Implemented** | `scripts/net/LanMatchHost.gd` owns a `GameState` and `ChessClock`, validates actions (`validate_action`), applies them (`handle_action`), advances timeouts (`tick`), and builds per-viewer snapshots (`build_snapshot_for`, hidden hands). Reused by both the LAN host and the dedicated server. |
| Dedicated WebSocket server | **Implemented** | `scripts/server/server_main.gd` (scene `scenes/server/server_main.tscn`, set as `run/main_scene.dedicated_server` in `project.godot`). Raw `TCPServer` + `WebSocketPeer`, JSON messages, 16 ms tick. Configured only by `PORT` and `PLAYER_COUNT` env vars. Hosts many `ServerRoom`s in one process. |
| Public queue | **Partial** | One casual queue plus one ranked queue per table size (2, 3, 4). Any number of public matches run side by side. No skill matching. Idle unclassified peers are auto-queued after 3 s. |
| Private rooms | **Implemented, limited** | 6-char codes, host/guests, configure, ready, start, rematch votes. Room state lives only in server memory. |
| Rematch | **Implemented** | `_handle_rematch_request`: unanimous votes restart a match in the same room. |
| Disconnect handling | **Partial** | `LanMatchHost.handle_disconnect` immediately retires/eliminates the player (timeout). **No reconnection**; peer ids are connection-scoped counters (`_peer_counter`). The server now tells remaining players who left (`player_left`) and whether a friend room stays open (`room_open`). |
| Identity | **Missing (trusted client input)** | `user_id` / `display_name` are copied from any client message (`_remember_identity`). The client generates `player_<usec>_<rand>` in `room_screen.gd`. Spoofable. |
| Authentication / tokens | **Missing** | No code found (searched for token, jwt, login, password, oauth). |
| Persistence | **Missing server-side** | The server keeps no durable data. Client profile and ranked data are a local `ConfigFile` (`scripts/progression/player_progress.gd`, `user://kadi_player_progress.cfg`, autoload `Progression`). |
| Ranking | **Partial** | The server decides results and stores points in `user://ranked_ratings.json` (`server_ranked_ratings.gd`): winner +28 / +42 / +56 with 2 / 3 / 4 players, everyone else −14, never below 0. Sent to clients as `match_result`. |
| Match results | **Missing** | `GameState.is_game_over()` / `winner` exist, but the server emits no result event and stores nothing. Clients decide their own “won”. |
| Leaderboards, history, seasons | **Missing** | `ranked.gd` shows a static “SEASON 01” label. |
| Friends | **Partial, simulated** | `scripts/online/LocalRoomService.gd` scripts four fake friends against the `RoomService` base class. |
| Transport security | **Missing** | `ServerConfig.SERVER_URL = "ws://192.168.1.65:8080"` (private LAN, plaintext). `Net.gd` accepts `wss://` URLs but nothing terminates TLS. |
| Client-trusted lag credit | **Risk** | `server_main._handle_action` passes the client's `lag_credit_ms` straight into the clock. The shipped client sends 0, but the server does not enforce it. |
| Randomness | **Note** | `Deck.shuffle` / `GameState.start_game` use Godot's global RNG; no recorded seed, so a match cannot be replayed deterministically. |
| Legacy relay | **Orphaned** | `kadi_relay_server.mjs` (Node `ws`, path `/ws/kadi`) uses a different protocol than `Net.gd` → `server_main.gd`. `Net.gd` has no reference to `/ws/kadi`. Treated as legacy; see D-9. |
| Packaging | **Partial** | `Containerfile`: `debian:bookworm-slim`, copies prebuilt `build/server/Kadi.x86_64` + `Kadi.pck`, `EXPOSE 8080`, `ENTRYPOINT --headless`. No health check, non-root user, or orchestration. |
| Observability | **Missing** | `print` / `push_warning` only. |

The existing gameplay engine and the dedicated server are the most valuable
assets. The target architecture **keeps them** and wraps them with identity,
persistence, orchestration, and result reporting.

## 2. Target architecture

### 2.1 Principles

1. **The match server stays authoritative for gameplay** (it already is). The
   backend is authoritative for identity, matchmaking decisions, ratings, and
   history. Clients are authoritative for nothing durable.
2. **Modular monolith first.** One backend deployable with internal modules.
   Microservices are not introduced (see §4).
3. **Match servers never hold secrets that grant rating.** They report
   results over an authenticated channel; the backend verifies and applies.
4. **Provider-neutral.** Only containers, PostgreSQL, Redis, and a TLS
   reverse proxy are assumed. No managed-service SDKs.
5. **Incremental.** Each milestone leaves casual play working.

### 2.2 Component diagram

```mermaid
flowchart LR
  subgraph Client["Godot client (mobile)"]
    UI[Menus / Table UI]
    NET[Net autoload]
    PROG[Progression autoload]
  end

  PX[TLS reverse proxy<br/>HTTPS / WSS termination]

  subgraph Backend["Kadi Platform backend (modular monolith)"]
    AUTH[auth]
    PROF[profiles + stats]
    MM[matchmaking]
    ORCH[allocation / fleet]
    RES[results + ratings]
    LB[leaderboards + seasons]
    HIST[match history]
    OPS[ops / abuse]
  end

  PG[(PostgreSQL)]
  RD[(Redis)]

  subgraph Fleet["Godot dedicated match servers (N instances)"]
    MS1[Match server A<br/>rooms 1..k]
    MS2[Match server B<br/>rooms 1..k]
  end

  UI --> NET
  NET -- "HTTPS REST (access token)" --> PX
  NET -- "WSS gameplay (match ticket)" --> PX
  PX --> Backend
  PX --> Fleet

  Backend --> PG
  Backend --> RD
  MS1 -- "outbound WSS control channel (instance key)" --> Backend
  MS2 -- "outbound WSS control channel (instance key)" --> Backend
```

Key topology choices:

- Gameplay traffic goes **client → match server directly** over WSS. The
  backend is not in the per-action path (latency and load).
- Match servers **dial out** to the backend (control channel). The backend
  never needs inbound access to match servers, which simplifies NAT/firewalls
  and works the same on a VPS or a cloud.
- Redis holds only ephemeral, high-churn state (queues, rate limits,
  presence, tickets, leaderboard cache). PostgreSQL is the only durable store.

### 2.3 Match-server shape

Preserved: `LanMatchHost`, `GameState`, `ChessClock`, the JSON message types
(`queue`, `create_room`, `join_room`, `action`, `rematch`, `ping`,
`snapshot`, `match_start`, …) and the snapshot-per-viewer model.

Changed (proposed): in backend-managed mode the server no longer decides *who*
plays together. It only accepts a connection that presents a **match ticket**
for a match the backend pre-created (see
[api-specification.md](api-specification.md#4-backend--match-server-protocol)).
The legacy anonymous queue/room mode stays behind a config flag so
development and the existing tests (`tools/test_server_*.gd`) keep working.

**D-1** (below): one process hosts many matches (as today) vs. one process per
match. This design assumes *many matches per process with a declared
capacity*, because that is what exists.

### 2.4 Identity model

- `account` = durable identity (UUID). One account may have several
  credentials (guest device secret, email/password, later OAuth).
- The client holds a short-lived **access token** (JWT, ~15 min) and a
  rotating **refresh token** (opaque, hashed at rest).
- Display name is a profile attribute; it is **never** an identity key.
  `MatchSetup.user_ids` becomes the backend-issued account id, written into the
  match by the backend, not supplied by the client.

### 2.5 Match lifecycle (summary)

`matchmaking ticket → match row (ALLOCATING) → match server reserves room →
clients receive {endpoint, match_ticket} → connect/auth → IN_PROGRESS →
server reports result → backend verifies and commits result + rating changes
in one transaction → leaderboard update → COMPLETED`. Detail:
[matchmaking-and-match-lifecycle.md](matchmaking-and-match-lifecycle.md).

## 3. What can be reused / modified / built

| Reuse as-is | Modify | Build new |
| --- | --- | --- |
| `GameState`, `ChessClock`, `LanMatchHost` | `server_main.gd`: ticket auth, result emission, reconnect grace, env config (capacity, control URL), ignore client `lag_credit_ms`, record RNG seed, graceful drain | Backend service (auth, profiles, matchmaking, allocation, results, ratings, leaderboards, history, seasons, ops) |
| Snapshot/hidden-hand model | `Net.gd`: attach tokens, REST client, reconnect, secure token storage | PostgreSQL schema + migrations |
| Private-room protocol and rematch votes | `ServerConfig.gd`: environment-selectable base URLs (no hard-coded LAN IP) | Control-channel protocol + match-server agent code |
| `RoomService` abstraction (`scripts/online/RoomService.gd`) | `player_progress.gd`: ranked fields become a cache of server data; server wins on conflict | Redis-backed queue/rate limit |
| Server-flow tests in `tools/` and `tests/` | `Containerfile`: non-root user, healthcheck, documented env | Observability config, CI image build, load/soak tools |
| Server-side chess clock and lag-credit design | `ranked.gd`, `room_screen.gd`: call REST, show real rating/seasons | Server-backed friends/invites (later milestone) |

## 4. Major decisions and trade-offs

| Decision | Choice | Trade-off / why |
| --- | --- | --- |
| Backend shape | **Modular monolith** | One deploy and one transaction scope for result + rating + leaderboard. A split adds distributed-transaction problems with no demonstrated scale pressure. Revisit only if a module needs independent scaling (likely first candidate: matchmaking) or a separate release cadence. |
| Gameplay path | Client ↔ match server direct | Lowest latency, reuses the existing server. Cost: the match server must check tickets itself. |
| Match-server ↔ backend link | Match server dials **out** (WSS control channel) | No inbound exposure of match servers; the backend can push `allocate` over the same socket. Cost: backend must tolerate reconnecting instances and re-sync state. |
| Join credential | Opaque random match ticket; the match server stores only its SHA-256 hash | Implementable with Godot `HashingContext`; no asymmetric crypto in GDScript; per-match scope; revocable. Cost: the backend delivers hashes at allocation. |
| Access tokens | JWT (asymmetric signing, verified only by the backend) + opaque rotating refresh | Match servers never verify JWTs, so no JWT library is needed in GDScript. |
| Result trust | Match server reports; backend validates structure and state machine, not gameplay | The match server is the only party that ran the game. Integrity comes from an authenticated channel, idempotency, a single-reporter rule, and sanity checks. |
| Rating storage | Append-only `rating_events` ledger + current value on `season_ratings` updated in the same transaction | Ledger is the audit source; the current row is a documented, reconcilable denormalization. |
| Redis | Queues, rate limits, presence, caches | Justified by churn/TTL needs; never a source of truth. A Postgres-only start is feasible (D-3). |
| Reconnection | Seat held for a grace period with a rotating reconnect token | Fairness vs. stalling; the chess clock keeps running, which bounds stalling. |
| Ranked mode | 2, 3 or 4 players | The player picks the table size and only meets others who picked it (D-6). |

## Unresolved decisions

Need a product/owner decision; the documents do not guess.

| # | Decision | Options / notes |
| --- | --- | --- |
| D-1 | Match servers: many matches per process or one per match | Many (current code, cheaper) vs. one (stronger fault isolation; needs fast cold start). A crash today ends every room on that process. |
| D-2 | Backend language/runtime | The repo has Node code (`kadi_relay_server.mjs`) but it is legacy; the team works in GDScript. Not chosen here. |
| D-3 | Redis at launch or later | Queue/rate limit can start in Postgres (`SELECT … FOR UPDATE SKIP LOCKED`); Redis is justified as queue size or request rate grows. |
| D-4 | Account creation policy | Guest-first (device secret) vs. mandatory email. Affects abuse resistance and account recovery. |
| D-5 | Third-party identity (OAuth/platform sign-in) | Not assumed; `auth_identities` allows it later. |
| D-6 | Rating system and multi-player ranked | **Decided:** ranked has 2, 3 and 4 player tables with one winner each, +28 / +42 / +56, and −14 for everyone else. Still open: whether to move to Elo-style or Glicko-2. |
| D-7 | Disconnect grace length and ranked abandon penalty | e.g. 30–60 s grace; RP/cooldown penalty. |
| D-8 | Which progression becomes server-owned | Ranked RP/stats: yes (this plan). Coins/XP/cosmetics/pass: unspecified; spoofable local data today. |
| D-9 | Fate of `kadi_relay_server.mjs` | Delete, archive, or keep as a dev tool. Not on the current client path. |
| D-10 | Seasons: length and reset rule | Hard vs. soft reset; reward policy. |
| D-11 | Action-log retention | Store full per-match action logs (replay/dispute) or only results; retention period. |
| D-12 | Secure client-side token storage | `ConfigFile` under `user://` is plaintext; need a keystore or encrypted-file approach. |
| D-13 | Data-protection/legal requirements | Retention, deletion, minors, region. Not assessed. |
| D-14 | Region strategy | Single region at launch vs. multi-region fleet with latency-based allocation. |
