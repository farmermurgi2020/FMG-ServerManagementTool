# Roadmap: FMG Server Management Tool
Stage: alpha
Current version: 0.1.0

## In progress
- [ ] RM-1 RNGesus achievement seasons: counting, board, firsts, events outbox, season window (feature) – Lua part written, test batch 1
- [ ] RM-3 Discord poster designs: The Pantheon, feed and handoff cards, Hall of Legends, two themes (feature) – Workbench: leaderboards and feed cards approved 2026-12-12; Hall of Legends rename and Thunderdome handoff card open
## Planned
- [ ] RM-2 Discord helper: reads the outbox over SFTP, draws posters, posts / edits / deletes through webhooks; public template + private copy (feature)
- [ ] RM-4 Discord tagging: in-game link code, `!link` in the Discord chat channel read by the helper (feature)
- [ ] RM-5 Replace PhunServer: scheduled restarts, mod-update check + restart + announcement, welcome / goodbye messages (feature)
- [ ] RM-6 Replace Safe User Login (feature)
- [ ] RM-7 Replace Map All Known Fix (feature)
- [ ] RM-8 Replace ForestClean: admin clears trees, bushes and loot in a radius (feature)
## Ideas
## Done

## Mod compatibility
| Mod | Workshop ID | Status | Notes | Work item |
|---|---|---|---|---|
| FMG-RNGesus | 3842780032 | Check needed | achievements read from Aura.unlock / AuraAch.earnClaim / AuraAch.checkBoard (RNGesus 1.9.0) | RM-1 |
| PhunServer | 3623897097 | Check needed | to be replaced; remove from the server only after RM-5 passes on the dedicated server | RM-5 |
| Safe User Login | 3232993626 | Check needed | to be replaced | RM-6 |
| Map All Known Fix | 3785198639 | Check needed | to be replaced | RM-7 |
| ForestClean | 3676774513 | Check needed | to be replaced | RM-8 |
