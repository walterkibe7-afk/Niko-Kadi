# Niko Kadi

**A portrait-first mobile card game built with Godot Engine 4.7 and GDScript.**

Niko Kadi brings the traditional Kadi card game to mobile, combining a dedicated rules engine, AI opponents, multiplayer session flows, and a progression-focused presentation.

## Project highlights

- **Game rules engine:** Card legality, penalty stacking, special-card responses, declarations, turn order, and win conditions are handled in a dedicated game-state layer.
- **AI opponents:** Simple and strategic bots provide solo play and simulation coverage.
- **Multiplayer foundations:** Room/session management, LAN discovery, host-client match handling, and a relay service support multiplayer flows.
- **Mobile game UI:** Portrait-oriented table, menus, onboarding, card presentation, and match controls built as Godot scenes.
- **Progression and customization:** XP, levels, daily rewards, game-pass progression, arena themes, and deck skins.
- **Gameplay support systems:** Chess clock with Fischer increment, match setup, and reusable card/deck models.

## Engineering overview

The project separates core game rules from presentation so the same game state can be exercised by bots, UI flows, and tests. The codebase includes focused test scripts for rules, clocks, room behavior, multiplayer, and UI declarations.

| Area | Location | Responsibility |
| --- | --- | --- |
| Game domain | `scripts/core/` | Cards, decks, game state, rules, and clock |
| Bots | `scripts/bot/` | Simple and strategic opponents |
| Multiplayer | `scripts/net/`, `scripts/online/` | LAN transport, rooms, sessions, and match setup |
| User interface | `scripts/ui/`, `scenes/` | Gameplay table, menus, onboarding, and reusable screens |
| Progression and cosmetics | `scripts/progression/`, `scripts/cosmetics/` | Player rewards and visual customization |
| Tests and simulations | `scripts/tests/`, `tests/`, `scripts/sim/` | Rule checks, multiplayer tests, and repro tools |

The Node.js relay entry point is `kadi_relay_server.mjs`.

## Run locally

1. Install **Godot 4.7.x** (standard, non-.NET build).
2. Open `project.godot` in the Godot editor.
3. Run the project; it opens on `scenes/boot/loading.tscn`, which loads `scenes/main/main.tscn`.

Headless project scan:

```sh
godot --headless --path . --editor --quit
```

Run an individual script-based test or reproduction:

```sh
godot --headless --path . --script res://scripts/tests/opponent_finish_repro.gd
```

## Rules

The full rules reference is in [docs/rules.md](docs/rules.md).

## Current status

Playable project under active development. Core gameplay, bots, UI, progression, and multiplayer flows are implemented and continue to evolve.

See [docs/PROJECT_STATUS.md](docs/PROJECT_STATUS.md) for a source-based
inventory of implemented features, known gaps, existing test coverage, and
instructions for keeping the status current. The proposed online platform
design (documentation only) is in [docs/online/](docs/online/README.md).

---

Built as a personal game-development project. For questions or collaboration, reach out through the GitHub profile.
