# Test plan

## Batch 1: season tracking (RM-1), hosted game, mod 0.1.0
Setup: host a multiplayer game with FMG-RNGesus and FMG Server Management enabled (both in the server's Mods list),
your admin account, debug mode on (to use the RNGesus Aura debug menu). Afterwards I read `coop-console.txt` and the
files in `Zomboid/Lua` (`FMGServerManagement_*.json`).

| ID | Test | Expected |
|---|---|---|
| S1 | Host the game, join | Server console has `[FMGServerManagement] state loaded ...` and `hooks installed: listening to FMG-RNGesus achievements` |
| S2 | Right-click the ground | "FMG Server Management" in the menu; the window opens and shows "No season running" |
| S3 | Wait about a minute, press Refresh | "English names: 203 of 203 achievements" (your game sent the names) |
| S4 | Server name `Test Server`, season `1`, tick "free the 3 server-firsts", Start season | Green message "Season 1 of Test Server started (server-first achievements freed)."; top line shows the season |
| S5 | RNGesus Aura debug: unlock a **Legendary** achievement on the item in your hand | Window (Refresh): a Legendary line in "Latest events", players 1, achievements 1 |
| S6 | Unlock a **Normal** achievement | Achievements count goes up, but no new event line (Normal posts are off by default) |
| S7 | Sandbox: turn **Post Normal achievements** on (admin panel, server options), unlock another Normal one | It now shows in "Latest events" |
| S8 | RNGesus debug: unlock **Mark of Cain** (first player kill) | Event line starts with `FIRST` |
| S9 | RNGesus debug: "Leaderboard: check now (everyone, on the server)" | A `Title ... -> <you>` line for each title you now hold |
| S10 | Press **Test event** | "Test event #N written to the outbox." |
| S11 | Quit, host again, open the window | Same season still running, same counts |
| S12 | **End season**, confirm | Message about final standings; no season running; "Seasons" lists `Test Server #1 (ended)` |
| S13 | Start season 2 without ticking the box | Season 2 running, counts start from 0 |
