# Roadmap: FMG Server Management Tool
Stage: alpha
Current version: 0.1.8 (Discord add-on 0.1.2)

## In progress
- [ ] RM-1 RNGesus achievement seasons: counting, board, firsts, events outbox, season window (feature) – passed batches 1, 2 and 4 on a hosted game and batch 6 live on the dedicated server (0.1.3, 2026-12-12); 0.1.4 (2026-12-19) stops the staff check's error spam on the dedicated server (3 Lua stack traces per online player every in-game minute, `Roles` is not reachable there), to check on the dedicated server; open: first real season end
- [ ] RM-2 Discord add-on: separate Workshop add-on with a ZombieBuddy JAR that acts on the server only; reads the outbox, draws posters, posts / edits / deletes through webhooks (feature) – add-on 0.1.0 passed batches 3 to 5 (PC runner) and batch 6 live on the dedicated server from the Workshop (2026-12-12); open: Hall of Legends at the first real season end
- [ ] RM-9 Server profiler, off by default: Lua (bundled Lua Event Profiler 2 v2.5.0 by galaxy321, server only) + Java (Java Flight Recorder in the Discord add-on, a file every 30 min and at shutdown); sandbox options Server profiler (from the next restart, through a switch file the mod writes) and Profiler report every (30 s / 1 / 2 / 5 min) (feature) – built 2026-12-19 (mod 0.1.5, add-on 0.1.1); Java recorder passed PC tests; batch 7 part A (sandbox switch and report interval, hosted game) passed 2026-12-19; part B on Thunderdome: PB1–PB3 passed except the switch (sandbox values read as defaults after a restart; fixed in 0.1.6, reads the game's settings object); 2026-12-20: a day-long run on 0.1.6 (18 sessions): the switch held "on" through every restart, each session saved its recording at shutdown (PB5), switched off and gone after the restart (PB6), the sandbox check line confirmed the 0.1.6 fix; open: PB4 (owner)
- [ ] RM-10 Player profiler, off by default: the RM-9 profiler on players' own games for FPS drops near hordes; the player's own switch in Options > Mods (Profile my game + report interval, independent of the server profiler; from the next join, through a switch file on the player's PC); Lua report with zombies loaded and position, hitch lines from 100 ms; Java recording `fmgsm_player_` files (feature) – built 2026-12-20 (mod 0.1.7, add-on 0.1.2); Java player mode passed PC tests (LocalRun, 4 cases); to be uploaded for a direct Thunderdome test (owner skipped the hosted part, 2026-12-20, to narrow down the FPS and slow-join causes); 2026-12-21 the admin sandbox option became the player's own switch (owner); also adds a one-time loading report to both profilers; open: batch 8 part B (PM1–PM4), part A optional
## Planned
- [ ] RM-4 Discord tagging: in-game link code, `!link` in the Discord chat channel read by the helper (feature)
- [ ] RM-5 Replace PhunServer: scheduled restarts, mod-update check + restart + announcement, welcome / goodbye messages (feature)
- [ ] RM-6 Replace Safe User Login (feature)
- [ ] RM-7 Replace Map All Known Fix (feature)
- [ ] RM-8 Replace ForestClean: admin clears trees, bushes and loot in a radius (feature)
## Ideas
## Done
- [x] RM-12 Weekly zombie ramp (feature) – not built here: moved to the FMG Soft Reset Tool roadmap as RM-25 (owner, 2026-12-24), because that tool knows when a reset really ran
- [x] RM-11 Replace AbsWeight: item weights set once at start on the item scripts, on the server (OnGameBoot) and every player's game (OnInitGlobalModData); sandbox page Item weights: Weight preset Custom / Thunderdome / Vanilla fills 11 category + 4 group multipliers and the overrides (own format: `=2` sets, `=x0.8` multiplies; `tag:`, `category:`, `module:`); rules from the game's own item data, nothing from AbsWeight; fuel burn times stay vanilla; stands down while AbsWeight is in the mod list; no per-square, per-container or per-minute sweeps. Why: AbsWeight cost players ~37 ms of every second and part of the server's chunk-loading freezes (player profiler, 2026-12-21) (feature) – mod 0.1.8; batch 9 passed (hosted 2026-12-22/23, Thunderdome 2026-12-23: AbsWeight removed, server changed 3,057 of 10,581 weights in 63 ms at start)
- [x] RM-3 Discord poster designs: The Pantheon, feed and handoff cards, Hall of Legends, Default + Thunderdome themes (feature) – designs approved 2026-12-12 (Workbench); built by the helper, RM-2

## Mod compatibility
| Mod | Workshop ID | Status | Notes | Work item |
|---|---|---|---|---|
| Lua Event Profiler / Lua Event Profiler 2 (galaxy321) | – | Check needed | meant to be: only one profiler runs; with the switch on, ours loads first ("!!!F" sorts before "!!!L") and the standalone one stands down with a console line; with the switch off ours does nothing | RM-9 |
| FMG-RNGesus | 3842780032 | Check needed | achievements read from Aura.unlock / AuraAch.earnClaim / AuraAch.checkBoard (RNGesus 1.9.0) | RM-1 |
| PhunServer | 3623897097 | Check needed | to be replaced; remove from the server only after RM-5 passes on the dedicated server | RM-5 |
| Safe User Login | 3232993626 | Check needed | to be replaced | RM-6 |
| Map All Known Fix | 3785198639 | Check needed | to be replaced | RM-7 |
| ForestClean | 3676774513 | Check needed | to be replaced | RM-8 |
| AbsWeight | 3780301677 | Compatible | replaced by RM-11 and removed from Thunderdome (2026-12-23); if it is in the mod list, our item weights stand down with a console line (test IW8) | RM-11 |
