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

**Result (2026-12-12, v0.1.0, locally hosted server):** 11 pass, 2 fail. Season start / end, counting, firsts, the
restart and the outbox work. S3 failed: no English names arrived (0 of 123; the plan's "203" was wrong, RNGesus has
123 counted achievements) because `next()` doesn't exist in the game's Lua, so the name request crashed every 4 s
(544 errors in the server log, the mod's only errors). S7 failed: Age of Copper on a second weapon posted nothing,
because each achievement counts once per player per season, so a repeat on another item never reached the feed.
S9: the debug board check made no handoff lines because you already held the 3 Mythic titles before the season
(the board lists you as holder). S4 note: a mid-season start option is needed, with the date the season started.

## Batch 2: fixes from batch 1 and mid-season start (RM-1), hosted game, mod 0.1.1
Setup: same as batch 1 (FMG-RNGesus + FMG Server Management, admin, debug mode). The updated mod is already copied
to `Zomboid/mods`. Season 2 from batch 1 is still running. Afterwards I read `coop-console.txt` and the mod's files.

| ID | Test | Expected |
|---|---|---|
| N1 | Host the game, join, open the window, wait 3 minutes, press Refresh | "English names: 123 of 123 achievements" (60 arrive each minute) |
| N2 | Admin panel, sandbox options, FMG Server Management: set **Time zone** to `-5`; restart the host | Next to "Started on" the window shows today's date and `UTC-5` |
| N3 | **End season**, then type `2026-02-30` in Started on and press Start season | Red message: the start date must be a real date |
| N4 | Started on = a date in the future (e.g. tomorrow) | Red message: the start date can't be in the future |
| N5 | Server name `Test Server`, season `3`, Started on = 3 days ago (e.g. `2026-12-09`), Start season | Green message "... started (began 2026-12-09, today is day 4)"; the top line says season day 4 (began 2026-12-09) |
| N6 | Post Normal achievements on. RNGesus debug: Age of Copper on weapon A, then on weapon B | Two Age of Copper event lines (one per weapon); "achievements counted" goes up by 2 |
| N7 | Earn a Level 10 skill achievement (Normal) twice for the same skill (if the debug menu allows) | Counts and posts only once |
| N8 | Quit, host again, open the window | Still season 3, still day 4 (began 2026-12-09), same counts |

**Result (2026-12-12, v0.1.1, locally hosted server):** 8 pass, 0 fail. All 123 English names arrived (60 + 60 + 3
within 8 s of joining), plus item names as items earned achievements. Wrong and future dates were refused; season 3
started with day 1 = 2026-12-09 and kept it over the restart. Age of Copper on two weapons counted twice (two feed
posts, two counted entries); Butchering 10 once. No errors from this mod in either session's log.

## Batch 3: Discord add-on from this PC (RM-2), hosted game, mod 0.1.2 + add-on 0.1.0
Setup: Workbench open (`tools/workbench.cmd`). In `%USERPROFILE%\.fmg-discord\config.json` put a private test channel's
webhook under `"test"` (recommended: everything then goes there) and, for D11, `"feedKeep": 2`. Host a game with
FMG-RNGesus and FMG Server Management (copied to `Zomboid/mods`, version 0.1.2), admin, debug mode. **Do not enable the
Discord add-on mod in the hosted game**: the PC runner below does its job. Start the runner by double-clicking
`tools/discord-local.cmd` and leave its window open. Afterwards I read the runner window, `coop-console.txt` and
`posted.json`.

| ID | Test | Expected |
|---|---|---|
| D1 | Workbench > Approvals > **Java posters (RM-2)**: compare each Java poster with the approved HTML one | Approve all 8 (or note what differs) |
| D2 | Start the runner (game not running yet) | Window: `config loaded: TEST MODE ...`, `first start: N earlier event(s) skipped`; within 10 s **The Pantheon** for Test Server season 3 appears in Discord |
| D3 | Host the game, join; FMG Server Management window: **Test event** | Within ~15 s a text post "Test from **you**: the Discord add-on reads the game's outbox." |
| D4 | RNGesus debug: unlock a **Legendary** achievement on the item in your hand | A Legendary card naming the item; text "**you** earned **...**"; The Pantheon message is **edited** (same message, counts change, "(edited)") |
| D5 | Unlock a **Mythic** achievement | Mythic card (purple, double frame, corner studs) |
| D6 | Sandbox: **Post Normal achievements** on; unlock a Normal one | Normal card (thin grey frame) |
| D7 | With `"feedKeep": 2` set: after D3 to D6 the feed has had 4 posts | The 2 oldest posts are deleted; only the last 2 stay |
| D8 | Sandbox: **Poster theme** = Thunderdome; unlock another achievement | Thunderdome card with the art faded top right; The Pantheon redrawn in Thunderdome |
| D9 | Delete The Pantheon message in Discord by hand; unlock another achievement | A new Pantheon message; window says "was deleted in Discord; posting a new one" |
| D10 | Close the runner window; unlock an achievement; start the runner again | The missed card is posted after the restart (nothing posted twice) |
| D11 | **End season** | **Hall of Legends** poster with dates and days; text "Season 3 of **Test Server** has ended. The legends: ..." |
| D12 | Start season 4 | A **new** Pantheon message for season 4 (season 3's stays as it was) |
| D13 | After the tests: remove `"test"` and `"feedKeep"` from the config (the real channels are used from batch 4 on) | Next runner start says `pantheon set, feed set, legends set` |

Title handoff cards need a second player taking a title: checked on the dedicated server (batch 4).
