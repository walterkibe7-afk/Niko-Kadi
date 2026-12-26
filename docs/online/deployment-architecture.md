# Deployment architecture

Reviewed: 2026-12-11. Provider-neutral. **Status:** only a match-server
`Containerfile` exists; everything else is proposed. No hosting provider,
budget, or orchestrator is assumed.

## 1. What exists

`Containerfile` (repository root): `debian:bookworm-slim`, installs runtime
libraries, copies prebuilt `build/server/Kadi.x86_64` and `Kadi.pck` into
`/app`, `EXPOSE 8080`, `ENTRYPOINT ["/app/Kadi.x86_64","--headless"]`. The server
reads `PORT` (required) and `PLAYER_COUNT`. Gaps: runs as root, no
`HEALTHCHECK`, no build stage (binary is committed/pre-exported), no image
tagging/CI, no configuration for managed mode.

## 2. Containers

| Image | Contents | Notes |
| --- | --- | --- |
| `kadi-backend` | The backend service (runtime per D-2) | Stateless; config via env/secret files. |
| `kadi-match-server` | Existing Godot headless export (see `Containerfile`) | Add non-root user, healthcheck, `MODE=managed` env. Image version must match the client's `rules_version` / protocol. |
| `postgres` | Operator-chosen PostgreSQL ≥ 15 | Container or externally managed. |
| `redis` | Operator-chosen Redis ≥ 7 | Persistence optional. |
| `proxy` | Any TLS-terminating reverse proxy with WebSocket support | Routes `/v1/*` → backend; `/m/<instance>/` → match server. |
| Observability | Prometheus-compatible scraper, log collector, dashboard tool | Optional but recommended from the first public release. |

## 3. Reference topologies

### 3.1 Single VPS (smallest viable)

```mermaid
flowchart TB
  Internet --> P[proxy :443]
  subgraph Host["One Linux host (container runtime, e.g. Podman/Docker + compose)"]
    P --> BE[backend]
    P --> MS1[match-server 1]
    P --> MS2[match-server 2]
    BE --> PG[(postgres)]
    BE --> RD[(redis)]
    MS1 -. control WSS .-> BE
    MS2 -. control WSS .-> BE
  end
```

- Compose-style definition; each match server container gets a distinct
  internal port and a proxy route.
- Fleet scaling is manual or scripted: start/stop containers; the backend
  only needs the instances to register.
- Limits: single point of failure; backup discipline matters most here.

### 3.2 Multi-host / cloud

```mermaid
flowchart TB
  Internet --> LB[Load balancer / proxy tier]
  LB --> BE1[backend replica 1]
  LB --> BE2[backend replica 2]
  LB --> MSA[match servers - host A]
  LB --> MSB[match servers - host B]
  BE1 & BE2 --> PG[(PostgreSQL primary + replica/backup)]
  BE1 & BE2 --> RD[(Redis)]
  MSA & MSB -. control WSS .-> LB
```

- Backend replicas are stateless; the control socket of each match server
  lands on one replica; Redis pub/sub routes `allocate` to the replica
  holding that socket.
- Match-server hosts can be added/removed independently of the backend.
- Works on bare metal, a VPS group, or any cloud, because only containers,
  a load balancer/proxy and two data stores are required. An orchestrator
  (Kubernetes, Nomad, etc.) is **optional** (D-open: choose only when manual
  fleet management stops being practical).

## 4. Match-server instance lifecycle

```mermaid
stateDiagram-v2
  [*] --> Starting: container started
  Starting --> Ready: register accepted, heartbeats flowing
  Ready --> Ready: allocate / matches run
  Ready --> Draining: drain command or SIGTERM
  Draining --> Offline: no active matches (drain_complete) or drain timeout
  Ready --> Offline: heartbeat lost (3 missed)
  Offline --> [*]
```

- **Allocation:** the backend picks a `ready` instance with
  `active_matches < capacity` (least loaded, region-preferred) and sends
  `allocate`. Capacity (`MAX_MATCHES`) is set from load testing, not guessed
  (roadmap milestone M7).
- **Monitoring:** 5 s heartbeats carry load figures; the process also exposes
  a health signal (HTTP or a local file/command, to be chosen because a pure
  `WebSocketPeer`/`TCPServer` server must add an HTTP responder or the
  container healthcheck can use a TCP connect + `ping` message).
- **Termination:** scale-in or deploy sets `draining`; the instance finishes
  active matches (bounded by a max match duration, e.g. clock total plus grace),
  sends `drain_complete`, and exits. On `SIGTERM` the server enters the same
  path; a hard deadline then force-voids remaining matches.
- **Crashes:** the supervisor (container restart policy) restarts the
  process; it re-registers with a **new** instance id; old matches are
  voided by the backend.
- **Rolling deploy:** start new-version instances, mark old ones `draining`,
  stop when empty. Clients on an older build are matched only to compatible
  `rules_version`/`protocol_version` instances.

## 5. Configuration and secrets

| Item | Mechanism |
| --- | --- |
| Backend config | Environment variables + mounted secret files (DB URL, Redis URL, token signing key, password pepper) |
| Match-server config | `PORT`, `PLAYER_COUNT` (existing); proposed `MODE`, `CONTROL_URL`, `INSTANCE_ID`, `INSTANCE_KEY`, `MAX_MATCHES`, `PUBLIC_URL`, `REGION` |
| Token signing keys | Asymmetric key pair; `kid` in the token header for rotation |
| Instance keys | Issued per instance by an operator command; stored hashed (`match_servers.key_hash`) |
| Client config | API base URL and build channel via export-time config; replaces the hard-coded `ServerConfig.SERVER_URL` |

Secrets never live in the repository or in container images.

## 6. Data stores operations

- PostgreSQL: continuous WAL archiving plus periodic base backups to
  operator-chosen storage; documented restore drill before launch; connection
  pooling; migrations run by the backend at deploy under an advisory lock.
- Redis: treat as disposable; persistence optional.
- Capacity notes: rating/leaderboard queries are index-backed
  (`season_ratings (season_id, rating DESC)`); the heaviest write path is
  result commit.

## 7. Networking

- Only the proxy is public (443). Match servers and the backend bind to
  private interfaces; match servers' egress is limited to the backend.
- WebSocket idle timeouts at the proxy must exceed the ping interval.
- Per-IP connection limits and header size limits at the proxy.

## 8. Environments and CI (proposed)

`dev` (standalone match server, local DB), `staging` (full topology,
synthetic load), `production`. CI should build both images, run the existing
Godot headless tests listed in `docs/PROJECT_STATUS.md`, backend unit and
integration tests, and publish immutable, versioned image tags. None of this
exists yet.
