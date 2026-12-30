# Project status

Reviewed: 2026-12-11. Online server entries updated: 2026-12-29.

This is a source-based inventory of the project, not a release-readiness
assessment. “Implemented” means relevant code or content exists in this
repository; it does not mean the feature has been tested, deployed, or
verified on a device. Test results are only recorded when the listed test was
actually run.

## Implemented in the repository

- **Godot game shell and navigation:** Godot 4.7 project configuration,
  portrait-oriented main scene, onboarding, dashboard, rules/settings screens,
  and navigation between the main game screens.
- **Kadi game engine:** card/deck and game-state logic for 2–4 players,
  turn/action validation, card chains, special-card responses, suit choices,
  penalties, declarations, win conditions, and a chess clock. The current
  implementation is primarily the Classic mode.
- **Solo play:** Easy and Hard bot implementations, solo match setup, and
  bot/game simulation scripts.
- **Local quick play and room simulation:** quick-play state and bot
  auto-fill after a wait; a `LocalRoomService` supplies scripted sample
  friends and room behavior for the local UI.
- **LAN multiplayer:** LAN discovery, host/client transport, match state
  synchronization, and host-side action validation are implemented.
- **Dedicated WebSocket server path:** the Godot server accepts WebSocket
  clients, starts a public match when its configured player count connects,
  hosts private rooms with join codes, validates actions, sends snapshots,
  supports rematch requests, and tracks multiple rooms. `Containerfile`
  describes packaging the server binary.
- **Local progression and profile:** player preferences, match statistics,
  coins, XP/levels, daily rewards, ranked points, and cosmetic unlocks are
  saved to a local Godot `ConfigFile`.
- **Cosmetics and presentation:** catalog-driven card decks/backs, arenas,
  profile frames, table effects, card art, UI styling, and audio assets.
- **Game pass UI:** local XP progression and claimable coin tiers are present.
- **Android/package artifacts:** an APK and Godot export preset are in the
  repository. Their correspondence to the current source and device behavior
  has not been verified here.
- **Rules and test assets:** a written rules guide, automated test scripts,
  and network test/reproduction scripts are present. Their presence is not a
  test-pass claim.

## Partial, unavailable, or not verified

- **Online private rooms are now server-backed, with limits.** The dedicated
  WebSocket server supports private 2–4 player Classic rooms with
  server-generated 6-character join codes, synchronized room state, and
  server-authoritative matches. Clients create a room, share the code, and a
  second client can join by code. The friends list and invitations in the
  lobby are still simulated by `LocalRoomService`; there are no accounts,
  friend requests, persistent invitations, or a public room directory.
- **Private-room leave handling was changed but is unverified.** Code now
  guards the `Net.gd` packet loop against a null socket (the
  `get_available_packet_count` crash); the server tells the host the room is
  still open (`room_open`) when a guest leaves, so the host stays connected and
  returns to the same lobby (`room_screen.gd` resumes instead of reconnecting);
  and in 3–4 player matches the server sends `player_left` so remaining
  players see a "<name> left the game" popup. A host leaving still closes the
  room and sends guests to the dashboard. None of this has been run (Godot was
  not available to execute it); it needs a manual two-client check. Other
  paths (leaving a finished match as the host of a closed room) still create a
  fresh local room, and in-room rematch for private rooms is not wired
  end-to-end.
- **Online matchmaking is basic.** The dedicated server pairs connected
  clients in the public queue according to its configured player count and
  starts Classic mode. Several public matches and private rooms can run at the
  same time, and extra players wait in the queue. No account
  identity, persistent matchmaking queue, skill-based pairing, or public room
  browser is present. `ServerConfig.gd` currently points to
  `ws://192.168.1.65:8080`, a private-network address; it is not a public
  internet endpoint.
- **Ranked is local progression, not a server-backed competitive ladder.**
  The ranked screen connects through the general online match path. Ranked
  results update locally saved points by fixed amounts (+28 for a win and
  −14 for a loss). No server-authoritative rating, ranked-specific
  matchmaking, account-linked profile, or global leaderboard is present in
  the inspected code. **Connection verified 2026-12-11:** both ranked
  clients connected to the dedicated server and were paired into the same
  two-player match with distinct seats; see verification below.
- **Paid/premium pass functionality is not established.** The pass screen
  exposes local XP and coin rewards; no purchase or payment flow is present
  in the inspected implementation.
- **Some product/rules decisions remain open in `rules.md`.** The guide itself
  marks the draw-pile reshuffle and 2/3 stacking behavior as proposed, and
  declaration input behavior as undecided. Confirm the intended rules and
  keep the guide aligned with the game engine.
- **Settings coverage is partial or unverified.** Audio controls are wired to
  the audio manager and saved preferences, but this review did not establish
  that the graphics-quality and language selectors change rendering or
  provide translated UI throughout the app.
- **Build/deployment status is unverified.** Repository build and export
  artifacts exist, but no current-source Android build, server deployment, or
  CI result was verified for this review.

## Online platform architecture (documentation only)

Milestone 0 produced a design for accounts, backend-managed matchmaking,
server-authoritative results, ratings, leaderboards, reconnection and
deployment in [`docs/online/`](online/README.md). **No part of it is
implemented**; it also records unresolved decisions (D-1 to D-14) and a
dependency-ordered roadmap.

## Existing test coverage

These are existing test files. Runs completed for this review are recorded
under “Verification during this review” below; unlisted files were not run.

- Rules and game state: `tests/test_rules.gd`,
  `scripts/tests/rules_test.gd`, `scripts/tests/test_clock.gd`.
- Room and multiplayer logic: `tests/test_rooms.gd`,
  `tests/test_multiplayer.gd`, `tests/test_lan_match.gd`,
  `tests/test_action_validation.gd`, `tests/test_table_remote.gd`.
- Online UI and server behavior: `tests/test_online_wait.gd`,
  `tests/test_server_rematch.gd`, and the live/integration scripts under
  `tools/` such as `test_net_online.gd`, `test_net_two_clients.gd`,
  `test_server_two_clients.gd`, `test_server_four_clients.gd`,
  `test_server_friend_room.gd`, `test_server_niko_kadi.gd`, and
  `test_room_screen_friend_room.gd`.
- UI/art and repro helpers also exist under `scripts/tests/` and
  `scripts/sim/`.

**Verification during this review (2026-12-11):** Godot 4.7.2 was available
locally and the dedicated server was run headless from
`res://scenes/server/server_main.tscn` with `PORT=8080` and
`PLAYER_COUNT=2`. TCP reachability to the configured
`ws://192.168.1.65:8080` was confirmed from the host. The following commands
were run and passed:

- `godot --headless --path . --script res://tools/test_server_ws_ping.gd`
  — connected to `ws://localhost:8080` and received a `pong`.
- `godot --headless --path . --script res://tools/test_server_two_clients.gd`
  — client A received `waiting_for_opponent`; client B connected; both received
  `match_start` with distinct seats (0 and 1) and full 600000 ms clocks;
  out-of-turn actions were rejected; in-turn actions reached both clients; a
  third client was rejected mid-match; disconnect handling ended the match
  cleanly; and a new pair started a fresh match. Re-run after the private-room
  server change and passed again.
- `godot --headless --path . --script res://tools/test_server_friend_room.gd`
  — host created a 6-character room code and was seated at index 0; a bad code
  and a full room were rejected; the guest joined at index 1; both clients
  received a server-authoritative `match_start` with the same room code,
  `origin_mode=friends`, and `network_mode=online_server`; both received
  initial snapshots; an in-turn action was broadcast to both; and the host
  received `opponent_left` when the guest disconnected.
- `godot --headless --path . --script res://tools/test_room_screen_friend_room.gd`
  — the actual room screen hosted an online room, received a 6-character code,
  showed the guest in seat 1, enabled Start, and emitted a server-authoritative
  match setup when Start was pressed; a second phase opened the room screen as
  a guest, joined a raw host's room by code, showed seat 1, and received
  `match_start` when the host started.
- `godot --headless --path . --script res://tools/test_server_four_clients.gd`
  with the server started with `PLAYER_COUNT=4` — four clients received
  distinct seats and full clocks; a fifth client was rejected mid-match; after
  one client left, the remaining three continued playing; after a second left,
  two continued; the final disconnect ended the match and notified the
  remaining client.
- `godot --headless --path . --script res://tests/test_server_rematch.gd`
  — a single rematch request waited; a unanimous second request started a
  fresh authoritative match and cleared the votes.
- `godot --headless --path . --script res://tests/test_rooms.gd`,
  `res://tests/test_multiplayer.gd`, `res://tests/test_lan_match.gd`,
  `res://tests/test_action_validation.gd`, and
  `res://tests/test_table_remote.gd` — all passed.

This verifies the shared online connection and match-start path used by the
ranked screen, including two clients connecting into the same two-player
match, as well as the private-room create/join/start/action path and the room
screen's online host and guest flows driven headlessly against the live
server. A manual two-window GUI session with real mouse/touch input was not
performed. Ranked rating updates remain local and were not server-verified. No
Android device or public-internet deployment was tested.

**Server package verification (2026-12-29):** `build/server/Kadi.pck` was
rebuilt from the current code. The previous package dated from 2026-12-10. The
new one was run in the `debian:bookworm-slim` container image on a development
PC, and Godot 4.7.2 clients connected to it:

- `tools/test_server_niko_kadi.gd` — passed on three separate servers.
  Announcing Niko Kadi right after playing down to one card is accepted and the
  opponent is told; announcing on the turn the last card is played is refused.
  The previous package failed this test because it allowed the late
  announcement.
- `tools/test_server_friend_room.gd` — passed, with its address changed to
  `ws://127.0.0.1:8080` for the run.
- `tools/test_server_two_clients.gd` and `tools/test_server_four_clients.gd` —
  passed, each on two separate servers. Both were updated first: they expected
  extra players to be turned away, but the server now queues them, and it sends
  a refused player the current state again.

Not tested: ranked matches through the packaged server, building the image from
`Containerfile`, a server on the hosting computer, and online play from real
phones. The rebuilt server has not been deployed.

**Loading freeze, checked on a phone (2026-12-30):** on a TECNO SPARK 20 the
game sometimes stayed on the loading screen at 90%, because the single
background load of the main scene never finished. Commit `b30190b` loads the
screens one at a time instead. Exported release builds were closed and reopened
over USB, and each launch had 30 seconds to reach the first screen:

- Before the fix: 18 of 20 launches worked and 2 froze at 90%.
- With the fix: 56 of 56 launches worked, most in about 4 seconds. The last run
  was stopped after 36 of 40 planned launches.
- `tests/test_first_launch.gd` — passed on a development PC, in a copy of the
  project. It also passed before the fix, so it does not detect this freeze.

The installed app was checked to contain the fix before its launches were
counted. The phone was signed out, so these launches opened the sign-up page.
Not tested: other phone models, a launch after Android closes the game to free
memory, scrolling, and Niko Kadi over Wi-Fi between phones.

**Bot clocks (2026-12-30):** in games with two or more bots, only the first bot
to play in a run was timed, and it was charged for the others. The clock now
follows the turn from bot to bot, also after a player runs out of time.
`scripts/tests/table_clock_display_test.gd` passed on a development PC, in a
copy of the project, against 1, 2 and 3 easy and hard bots. Not yet checked on
a phone.

**Cancelling an Ace (2026-12-30):** the dialogs for choosing a suit and calling
a card have a Cancel button. The Aces stay in the hand until the choice is
confirmed. Exception: in Wi-Fi and online matches, an Ace that answers a Q or 8
is played at once and has no Cancel, because the host allows only 3 seconds for
an answer. `tests/test_ace_cancel.gd` passed on a development PC, in a copy of
the project, for bot games, a Wi-Fi host and a joined player. The rules, LAN,
remote table, Niko Kadi and declaration tests also passed. Not yet checked on a
phone or against a running server.

## Updating this document

When a project task is complete:

1. Update the relevant status entry to describe the behavior actually
   implemented; keep partial work and known limitations explicit.
2. Run the existing tests relevant to the changed behavior using the
   repository’s documented commands. Record the exact test file or command
   and the observed result only after it has actually run.
3. Mark verification as passed only when the relevant command completed
   successfully. If a test could not run, failed, or no relevant test exists,
   say so plainly and leave the item unverified/partial. Do not invent test
   names, test coverage, commands, or pass results.
4. If coverage is missing, record the gap. Add a test only when it checks real
   required behavior; never add a placeholder or fabricate a test merely to
   make the status look complete.
5. Keep this inventory and the README’s project-status link in sync when
   adding, removing, or materially changing project capabilities.
