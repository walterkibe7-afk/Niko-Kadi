# Online platform documentation

Reviewed: 2026-12-11

Status: **Milestone 0 — architecture and specification only.** Nothing in this
directory describes implemented behavior unless it is under a heading named
“Current state” or marked **Implemented** / **Partial** / **Missing**. Everything
else is a proposal. No code was changed for this milestone.

Status vocabulary used throughout:

- **Implemented** — code exists in the repository (not necessarily tested; see
  [../PROJECT_STATUS.md](../PROJECT_STATUS.md) for what was actually run).
- **Partial** — code exists but is simulated, local-only, or incomplete.
- **Missing** — nothing exists.

## Documents

| Document | Contents |
| --- | --- |
| [architecture-overview.md](architecture-overview.md) | Current state, target architecture, decisions and trade-offs, unresolved decisions |
| [service-responsibilities.md](service-responsibilities.md) | Backend modules, match-server responsibilities, what is reused or changed |
| [database-design.md](database-design.md) | PostgreSQL schema, ER diagram, constraints, transactions, Redis usage |
| [api-specification.md](api-specification.md) | Client REST API, WebSocket gameplay protocol additions, backend ↔ match-server protocol |
| [matchmaking-and-match-lifecycle.md](matchmaking-and-match-lifecycle.md) | Casual/ranked queues, allocation, join, play, result, rating, reconnection, rematch |
| [security-and-reliability.md](security-and-reliability.md) | TLS, tokens, match credentials, validation, anti-abuse, monitoring |
| [deployment-architecture.md](deployment-architecture.md) | Provider-neutral container deployment, match-server lifecycle |
| [implementation-roadmap.md](implementation-roadmap.md) | Dependency-ordered milestones with acceptance criteria |

## Conventions

- Diagrams are Mermaid fenced blocks.
- Identifiers in `code font` refer to real repository paths unless the text
  says “proposed”.
- Unresolved choices are recorded as **D-n** in
  [architecture-overview.md](architecture-overview.md#unresolved-decisions)
  and referenced by number elsewhere; they are not guessed.
