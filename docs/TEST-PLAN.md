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

**Result (2026-12-12, mod 0.1.2 + add-on 0.1.0, locally hosted server + PC runner):** 11 pass, 2 fail. Every poster,
edit in place, Pantheon re-post after a manual delete, catch-up after a runner restart, Hall of Legends and the new
season's Pantheon work. D7 and D13 failed on the setup, not the add-on: the config template had no `feedKeep` line, so
the feed kept the default 100 (11 posts, nothing to delete). Fixed: `feedKeep` is now in the template and in the PC
config. D7 and D13 are repeated in batch 4.

## Batch 4: staff not tracked, new season window, D7 retest (Batch 3 notes), hosted game, mod 0.1.3 + add-on 0.1.0
Setup: mod 0.1.3 in `Zomboid/mods` (copied already, new season window included). In `%USERPROFILE%\.fmg-discord\config.json`
keep the `"test"` webhook and set `"feedKeep": 2`. Close any open runner, then start `tools/discord-local.cmd` (it
picks up the rebuilt add-on). Host a game with FMG-RNGesus and FMG Server Management, your admin account, debug mode,
a season running. Afterwards I read the runner window, `coop-console.txt` and `posted.json`.

| ID | Test | Expected |
|---|---|---|
| ST1 | Sandbox **Count staff achievements** is off (default). As admin, unlock a **Legendary** achievement with RNGesus debug | RNGesus shows it earned; **no** feed card; server log: `<you> has a staff role: achievements not tracked` |
| ST2 | Check The Pantheon after ST1 | Edited once: your name is gone from Most Aura, the title rankings and Firsts of the Season (batch 3 counts included) |
| ST3 | As admin, earn a server-first (Golem Breaker, Mark of Cain or Ten Plagues) with RNGesus debug | Server log: `server-first ... earned by staff (<you>): freed again for players`; RNGesus shows that first unclaimed again; no feed card |
| ST4 | Sandbox: turn **Count staff achievements** on; unlock another achievement | A feed card posts; you're back on The Pantheon (your batch 3 counts + this one; the ST1 achievement stays uncounted) |
| ST5 | Turn **Count staff achievements** off again | The next Pantheon edit drops you again |
| D7 | With `"feedKeep": 2`: after ST4 the feed has more than 2 posts | The oldest posts are deleted; only the last 2 stay |
| W1 | Right-click > **FMG Server Management** | The new window: tabs Season / Events / Status in the title bar, looks like the approved mockup |
| W2 | Season tab with a season running | Day, players, achievements, start date; Most Aura top 3; firsts; staff not tracked listed |
| W3 | **End season…**, confirm; then pick **+ New season** and start the next one (tick Free the 3 server-firsts) | Hall of Legends posts; the start form works; the green reply line shows; a new Pantheon posts |
| W4 | Events tab; **Send test event** | Latest events listed newest first with tier chips; the test post appears in Discord |
| W5 | Status tab | Every check shown with green / gold / grey dots; values match the old window's lines |
| W6 | Options > Display > Font Size one step larger, reopen the window | The whole window grows with the font; nothing overlaps or is cut off |
| D13 | After the tests: remove `"test"` and `"feedKeep"` from the config | Next runner start says `pantheon set, feed set, legends set` |

Staff as title holder (no crown, no handoff to staff) needs a second player: checked on the dedicated server (batch 5).

**Result (2026-12-12, mod 0.1.3 + add-on 0.1.0, locally hosted server + PC runner):** 13 pass after one round of fixes.
First round: the staff filter didn't work (the check looked RNGesus's player names up as account names), the board waited for the next achievement after a role or option change, the Events tab showed "?" for
the "·" character the game font lacks, and End season used the game's old pop-up behind the window. Fixed: players are
found the way RNGesus names them, server managers always count as staff, a role check line in the log, the board is
rebuilt within a minute of a change, plain separators, an in-window confirmation. Log: `role check: <admin> role
admin, manager true -> staff`, Ten Plagues freed again after a staff claim. D7 (feed trimmed to 2) passed.

## Batch 5: wide Pantheon and Hall of Legends (3 posts each), PC runner, hosted game, mod 0.1.3 + add-on 0.1.0
Setup: Workbench > Approvals > **Java posters (RM-2)**: the wide pairs are at the top of each theme. Put the `"test"`
webhook back in (batch 4 D13 took it out; without it everything posts to the real channels) `%USERPROFILE%\.fmg-discord\config.json`. Start `tools/discord-local.cmd`, host the game with a season running.
Afterwards I read the runner window and `posted.json`.

| ID | Test | Expected |
|---|---|---|
| WP1 | Workbench > Approvals > Java posters: compare the wide Java pictures with the approved design | Approve 4 (Pantheon and Hall of Legends, both themes) or note what differs |
| WP2 | Start the runner, then unlock an achievement | 3 wide Pantheon posts in order (1/3 Most Aura, 2/3 titles, 3/3 Firsts); any earlier Pantheon post the test webhook made (older season too) is deleted |
| WP3 | Unlock an achievement that changes Most Aura only | Only post 1/3 shows "(edited)"; window: `The Pantheon post 1 of 3 (Most Aura) updated` |
| WP4 | Delete Pantheon post 2/3 in Discord by hand; unlock an achievement that changes only Most Aura | All 3 posted again in order (the old 1/3 and 3/3 deleted); window: `post 2 of 3 was deleted in Discord; posting all 3 again` |
| WP5 | **End season** | Hall of Legends: 3 wide posts in a row, the "has ended" text with the names on the first |
| WP6 | Start a new season | 3 new Pantheon posts for the new season; the old season's 3 are deleted (the Hall of Legends keeps the history) |

**Result (2026-12-12, add-on 0.1.0 wide posts, PC runner + hosted game):** 6 pass after one round of fixes. First round:
the test webhook wasn't used (the config edit hadn't been saved), an older season's tall Pantheon stayed (by the old
rule), and a hand-deleted post went unnoticed while its own section didn't change. Fixed: a new set deletes every earlier
Pantheon post of that webhook (owner: the Hall of Legends keeps the history), and each board change checks the unchanged
posts still exist.

## Batch 6: live on the Thunderdome dedicated server, Workshop mod 0.1.3 + add-on 0.1.0
Setup: the server's `Mods=` has ZombieBuddy, FMG-RNGesus, FMG Server Management and FMG Server Management - Discord, and
`WorkshopItems=` has both Workshop IDs (3855306681, 3855307235). Close the PC runner (`tools/discord-local.cmd`) so only
the server posts. Sandbox: **Poster theme** = Thunderdome, **Time zone** = your hours from UTC, **Count staff
achievements** off. For L7 to L10 you need a second account with the normal player role (a friend, or a second PC).
Afterwards I read the server console log (panel > Console, or `server-console.txt`) and `posted.json`.

| ID | Test | Expected |
|---|---|---|
| L1 | Restart the server from the panel; read the console | `[FMGServerManagement] state loaded: ...` and `hooks installed: listening to FMG-RNGesus achievements`; `[FMGServerManagementDiscord] loaded (0.1.0)`, then `made .../config.json: paste the 3 webhook URLs there`; no errors from either mod |
| L2 | Panel file manager: open `.cache/FMGServerManagementDiscord/config.json` (or `Zomboid/FMGServerManagementDiscord/`), paste the 3 real webhook URLs, save; upload `thunderdome.png` to the same folder | Within 5 s: `config loaded: pantheon set, feed set, legends set` and `Thunderdome art loaded (WxH)`; no `FONTS FAILED` line |
| L3 | Join from your PC (Workshop copies, not `Zomboid/mods`) | ZombieBuddy asks once to approve the add-on's JAR; you get in normally; no error pop-ups |
| L4 | Right-click > **FMG Server Management**; Status tab | The window opens; within ~3 minutes "English names: 123 of 123"; the storage folder line shows where the server writes (`Zomboid/Lua` on 42.22, `mod_storage` on 42.23) |
| L5 | Season tab: **+ New season**, server name `Thunderdome`, the season number, Started on = the real start date, tick Free the 3 server-firsts, Start | Green reply line with the right season day; in **The Pantheon** channel 3 wide Thunderdome posts in order (1/3 Most Aura, 2/3 titles, 3/3 Firsts) |
| L6 | As admin, unlock a Legendary with RNGesus debug | Console: `role check: <you> ... -> staff` and `has a staff role: achievements not tracked`; no feed card; Pantheon unchanged |
| L7 | The player account earns (or gets from debug) a **Legendary** or **Mythic** | Feed channel: a Thunderdome card naming the player (and the item, if item-based); Pantheon post 1/3 shows "(edited)" (first edit on the dedicated server) |
| L8 | The player takes a title you (staff) held, or 2 players swap a title (RNGesus debug: "Leaderboard: check now") | A handoff card in the feed (none for a handoff to staff); Pantheon post 2/3 edited; staff shown without a crown |
| L9 | The player earns a server-first (Golem Breaker, Mark of Cain or Ten Plagues) | Feed card; Pantheon post 3/3 edited with the player's name under Firsts of the Season |
| L10 | Restart the server from the panel; check the window and Discord | Same season and day; console `state loaded: last event #N, ...`; nothing posted twice; no new Pantheon set |
| L11 | Delete Pantheon post 1/3 in Discord by hand; the player earns another posted achievement | All 3 Pantheon posts again in order; console `... was deleted in Discord; posting all 3 again` |
| L12 | Next real day (after midnight in your sandbox time zone) | The window's season day went up by 1 |

The Hall of Legends (end of season) is checked when the first real season ends; it passed in batches 3 and 5.

**Result (2026-12-12, Workshop mod 0.1.3 + add-on 0.1.0, Thunderdome dedicated server):** 12 pass, 0 fail. Both mods run
from the Workshop on the dedicated server: the add-on made its config, loaded the webhooks, the Thunderdome art and the
fonts on Linux; players approve the JAR once; the season started with 3 Pantheon posts; staff were skipped; feed cards,
Pantheon edits (first edit on the dedicated server), title handoffs and firsts posted; a restart posted nothing twice; a
hand-deleted Pantheon post came back; the season day rolled over at midnight. The Hall of Legends is checked at the first
real season end.

## Batch 7: error spam fix (0.1.4) + server profiler (RM-9), mod 0.1.5 + add-on 0.1.1
Part A runs on a hosted game with the local copy (both mods mirrored to `Zomboid\mods` **and** the Workshop upload
folders, so the game can't load an older copy). Part B runs on Thunderdome after the Workshop upload. The profiler is
switched in the sandbox options (FMG Server Management page): **Server profiler** (on/off, from the next restart) and
**Profiler report every** (30 s, 1, 2 or 5 min; default 2 min; applies from the next report). The mod keeps the file
`FMGServerManagement_profiler.txt` ("on" / "off") in its storage folder in step with the option, because the profiler
starts before the server reads its sandbox settings. Java mods don't run in a hosted game's server, so the Java recorder
is tested only on Thunderdome (PC test 2026-12-19: files every interval, CPU samples in each, the last one saved at exit;
no file and "off" both stay off). Afterwards I read `coop-console.txt` / `console.txt` (part A) and pull the server's
console and files over SFTP (part B). An earlier part A run with a hand-made switch file (2026-12-19) passed; it showed
2,903 hitch lines in 11 minutes (the server runs 10 ticks a second), so hitch lines now start at 250 ms.

| ID | Test | Expected |
|---|---|---|
| PA1 | Host a game (Server profiler off), join, stay 2 minutes | `coop-console.txt`: `[FMGServerManagement] state loaded ...`; no `[FMG-SM Profiler]` or `[LuaEventProfiler]` lines; no Lua errors from FMG Server Management |
| PA2 | Still in: admin > Sandbox Options > FMG Server Management: **Server profiler** on, **Profiler report every** 30 seconds; apply. Quit | `coop-console.txt`: `[FMG-SM Profiler] switched ON in the sandbox options: takes effect at the next restart`; `Zomboid\mod_storage\fmgservermanagement\FMGServerManagement_profiler.txt` says `on` |
| PA3 | Host again, join, stay 4 minutes; after 2 minutes set **Profiler report every** to 1 minute | `[FMG-SM Profiler] Lua profiler ON ...` near the top, `[LuaEventProfiler] active (2.5), report every 30 s ...`, reports 30 s apart, then 1 minute apart after the change; other mods named; few or no hitch lines; no Lua errors from FMG Server Management |
| PA4 | While in: `LuaEventProfiler.txt` in the same folder; your game's `console.txt` | The file is rewritten with each report and has the "whole session" lists; your `console.txt` has no `[FMG-SM Profiler]` or `[LuaEventProfiler]` lines |
| PA5 | Still in: **Server profiler** off; apply. Quit, host once more, join, stay 1 minute | `switched OFF in the sandbox options ...`; the file says `off`; the next hosted session has no profiler lines |
| PB1 | After the upload: restart Thunderdome (Server profiler off), join, stay 5 minutes | Server console: no `getDefaultForUser` lines and no Lua errors from FMG Server Management after you join; `[FMGServerManagementDiscord] loaded (0.1.1)`; no `[FMG-SM Profiler]` lines; ZombieBuddy asks you once to approve the add-on's new JAR |
| PB2 | In game: **Server profiler** on, **Profiler report every** 2 minutes; restart from the panel | Before the restart: `switched ON ...`. After: `[FMG-SM Profiler] Lua profiler ON ...` and `[FMG-SM Profiler] Java recording ON -> /home/container/.cache/FMGServerManagement/profiler/fmgsm_<date>_part01.jfr ...` |
| PB3 | Stay on (or let players play) for 35 minutes | `LuaEventProfiler.txt` in `.cache/mod_storage/fmgservermanagement/`, rewritten every 2 minutes; few hitch lines; console `[FMG-SM Profiler] saved .../part01.jfr (N MB); next -> .../part02.jfr` about 30 min after PB2 |
| PB4 | Players join and play as usual during PB3 | No one reports lag spikes beyond normal; your PC's `console.txt` has no profiler lines |
| PB5 | Restart from the panel | Console before the stop: `saved at shutdown: .../partNN.jfr` (or `... saved by Java's own exit hook`); after the restart a new `fmgsm_<new date>_part01.jfr`; every `.jfr` in the folder opens (`jfr summary`) |
| PB6 | In game: **Server profiler** off; restart | `switched OFF ...` before the restart; after it no `[FMG-SM Profiler]` or `[LuaEventProfiler]` lines; the `.jfr` files and `LuaEventProfiler.txt` stay until you delete them |

- Progress (2026-12-19, hosted game, mod 0.1.5): PA1–PA5 pass; PB1–PB6 open (Thunderdome, after the upload).
  Off: 0 profiler lines, no switch file written. On: `switched ON`, the file says `on`, the profiler starts at log line 5,766
  (before this mod's first line), reports every 30 s, then every 60 s from a restart with 1 minute saved, then 30 s again
  one report after a live change (the running window finishes first); each report 12–25 ms spread over ~15 ticks; hitch
  lines only during world start (8–11). Off again: `switched OFF`, reports go on until the restart, then 0 profiler lines.
  No Lua errors from this mod; the player's console never had profiler lines.
- Progress (2026-12-19, Thunderdome, mod 0.1.5 + add-on 0.1.1): PB1 pass; PB2 and PB3 pass except the switch; PB4–PB6 open.
  PB1: no `getDefaultForUser` lines or stack traces from this mod after joining. Startup lines (add-on `loaded`, profiler
  `ON`) are cut off in both logs by a vanilla `ZPOP: dropped a stale record` flood (30,000–150,000 lines in seconds).
  PB2: both parts started (Lua spike lines, `part01.jfr` at start), but at OnServerStarted the mod wrote `off`: after a
  restart SandboxVars held the defaults (Profiler false, report 2 min) while the sandbox file and the in-game panel said on
  / 30 s, until an admin applied the options in game. Fix 0.1.6: read `getSandboxOptions()` first (hosted check passed).
  PB3: `.jfr` parts saved every 30 min (8.7 MB, 9.1 MB), also while the server is paused (empty); LuaEventProfiler.txt
  every 2 min, reports 21–46 ms. Retest with 0.1.6: the file stays `on` after a restart and reports use the saved interval.
- Progress (2026-12-20, Thunderdome, mod 0.1.6 + add-on 0.1.1): PB5 and PB6 pass; PB4 open (owner's call).
  A day-long run (18 sessions, 82 recordings, 531 MB): the switch file stayed `on` through every restart (0.1.6 fix holds;
  start line `sandbox check: game settings say false, SandboxVars says true; using the game settings` after the switch-off),
  every session saved its last part at shutdown (18 of 18), after the switch-off and a restart there were no profiler lines.
  Players reported ~10 FPS near hordes in Louisville while the server held 9–10 ticks/s: see RM-10 / batch 8.

## Batch 8: player profiler (RM-10), mod 0.1.7 + add-on 0.1.2
The profiler from batch 7 on a player's own game, switched by the player: **Options > Mods > FMG Server Management >
Profile my game** (off by default) and **Profiler report every** (30 s, 1 (default), 2 or 5 min). It is independent of the
server profiler (owner, 2026-12-21). Pressing Apply writes `FMGServerManagement_playerprofiler.txt` ("on" / "off") in the
player's storage folder (`Zomboid\mod_storage\fmgservermanagement\`); the profiler reads it when the mod's Lua loads, so
it works **from the next join**. The Java part (add-on) reads it once per game launch, so for the Java recording **quit the
game to the desktop** before rejoining. Each profiler also prints a one-time `[LuaEventProfiler] loading report: N s ...`
when its session starts (server start, or a player's join). 2026-12-20: the owner uploads straight away and tests part B
on Thunderdome with Junk; part A (hosted game) is optional. Java player mode passed the PC test (2026-12-20: on, off, no
file, server mode unchanged). Afterwards I read your `console.txt`, `LuaEventProfiler_player.txt` and the
`fmgsm_player_*.jfr` files in `Zomboid\FMGServerManagement\profiler\`, and pull the server's logs.

| ID | Test | Expected |
|---|---|---|
| PL1 | Hosted game (optional): host, join, stay 2 minutes with Profile my game off | `console.txt`: no `player profiler` lines; no `FMGServerManagement_playerprofiler.txt` in the storage folder; no Lua errors from FMG Server Management |
| PL2 | Still in: Esc > Options > Mods > FMG Server Management: tick **Profile my game**, **Profiler report every** 1 minute; Apply | the page shows the section with both options and their tooltips; `console.txt`: `[FMG-SM Profiler] player profiler switched ON in Options > Mods ...`; the file says `on` |
| PL3 | Quit to the desktop, start the game, host again, join, stay 4 minutes | `console.txt`: `[FMG-SM Profiler] player profiler ON ...`, a `loading report: N s ...` block, `[LuaEventProfiler] active (2.5), report every 60 s`, a report each minute whose first line ends `N zombies loaded, at x,y,z`; `Java recording ON (this player's game) -> ...fmgsm_player_...jfr`; `LuaEventProfiler_player.txt` rewritten each minute; `coop-console.txt` has no `[LuaEventProfiler]` lines |
| PL4 | Still in: spawn a big horde near you (100 or more) and stand by it 2 minutes | the next report's zombie count goes up; `hitch` lines (100 ms or more) if your FPS drops; no Lua errors |
| PL5 | Untick **Profile my game**; Apply; quit to the desktop, start the game, host and join once more, stay 1 minute | before quitting: `player profiler switched OFF ...`; next session: no `player profiler ON`, `[LuaEventProfiler]` or `Java recording ON` lines; the `.jfr` files from PL3 open (I check them) |
| PM1 | After the upload: restart Thunderdome, join | ZombieBuddy asks you once to approve the add-on's new JAR; Options > Mods shows the FMG Server Management section; no Lua errors from FMG Server Management; no profiler lines in the server console (server profiler off) |
| PM2 | You and Junk: tick **Profile my game**, Apply; quit to the desktop, start the game, rejoin | each `console.txt`: `player profiler ON`, a `loading report` block (how long the join took in Lua, per mod) and `Java recording ON (this player's game)`; a player who didn't tick it gets neither |
| PM3 | Go to a Louisville horde / downtown, play 10 minutes, note the times FPS drops | reports with the zombie counts and positions around those times; hitch lines at the drops; then I read your files and the recordings |
| PM4 | Untick **Profile my game**, Apply; quit, start the game, rejoin | `switched OFF` before quitting; no player profiler lines after |
- Progress (2026-12-22, hosted game, mod 0.1.8): PL1 and PL2 pass (client log 07:19: switched ON; 08:25: player profiler ON at the next join); PL3–PL5 open (optional); PM1–PM4 open (Thunderdome).
- Progress (2026-12-23, hosted game and Thunderdome, mod 0.1.8): PL3–PL5 pass; PM1–PM3 pass (Thunderdome solo drive McCoy's to North Louisville, 26 min: whole-session Lua report and a 30-min Java recording read; your DebugLog kept only its last 8 minutes); PM4 open.

## Batch 9: item weights replace AbsWeight (RM-11), mod 0.1.8
Sandbox page **FMG Server Management: Item weights**: picking a **Weight preset** fills the options below it (Thunderdome:
containers 0.8, literature 0.5, vehicle parts 0.8, wood / metal / blacksmithing / concrete / walkie-talkies 0.75 on top,
`Base.LargeStone=0.5`; Vanilla (all 1.0): every multiplier 1.0, no overrides; Custom leaves them); the weights always come
from those options, which save with the server's settings (changed after IW2, 2026-12-21). The item scripts get their weights once
when the server starts and when a player joins; nothing runs per square, container or minute. A change takes effect at
the next restart. Each side prints one line: `[FMGServerManagement] item weights: preset ..., N of M item weights changed
(sum S) in X ms (server | player, ...)`; the server's and each player's N and S must match. While AbsWeight is in the mod
list it prints `AbsWeight is in the mod list ...` and changes nothing. Afterwards I read `console.txt` and
`coop-console.txt`. Expected Thunderdome weights (vanilla in brackets): Book 0.5 (1.0), School Bag 0.8 (1.0), Plank 2.25
(3.0), Large Stone 0.5 (40), Car Battery 4.0 (5.0), Hammer 1.5 (1.5, tools unchanged).

| ID | Test | Expected |
|---|---|---|
| IW1 | Hosted game (no AbsWeight), preset **Custom** (all 1.0): host, join; put a book, an empty school bag, a plank and a hammer in your inventory and a car battery in a crate; quit | weights as vanilla; both consoles: `item weights: preset Custom, every multiplier 1.0, no weights changed`; no Lua errors from FMG Server Management |
| IW2 | Host > Settings > Sandbox: pick **Weight preset** Thunderdome; the options below fill in (Containers 0.8, Literature 0.5, Vehicle parts 0.8, the 5 extras 0.75, overrides `Base.LargeStone=0.5`; if nothing fills here, enable FMG Server Management in the main menu Mods list too, or use the in-game admin panel); Save; host the same save again, join | both consoles: `preset Thunderdome, N of M item weights changed (sum S)`, same N and S on both (server start: 322 ms once, players ~80 ms; nothing after); the items kept from IW1 now weigh 0.5 / 0.8 / 2.25 / 1.5 and the crate's battery 4.0 |
| IW3 | Walk to unlooted houses; check a few books, bags and planks from containers and the floor; drop the book and pick it back up | new loot and dropped items show the new weights |
| IW4 | Fill the school bag to its limit with planks; move items between the bag, your inventory and a crate | the capacity bars match the shown weights; no transfer refused or snapped back (server and your game agree) |
| IW5 | Light a campfire (or a BBQ); add a book as fuel and note the fuel time it adds | same burn time as vanilla (a book at 0.5 weight burns like a 1.0 book) |
| IW6 | Pick Vanilla (all 1.0): every option goes back to 1.0 and the overrides empty; then set Literature 2.0 and Overrides `Base.Hammer=*2; tag:base:hammer=*0.5; Base.Axe=oops`; restart, join | Book 2.0; Hammer 3.0 (its own entry wins over the tag); Ball-peen Hammer 0.75 (tag); the rest vanilla; both consoles: `override not understood, skipped: Base.Axe=oops` |
| IW7 | Server profiler on (batch 7), run around new areas for 2 minutes | no FMG Server Management weight entries in the Lua report (nothing runs after the start) |
| IW8 | Thunderdome, after the upload, AbsWeight still in the mod list: restart, join | server console: `item weights: AbsWeight is in the mod list ...`; weights as before (AbsWeight's) |
| IW10 | Rules rebuilt without anything from AbsWeight (2026-12-23). Hosted game: Host > Settings > Sandbox > Item weights: pick Vanilla, then Thunderdome; Save; host, join | the page has 4 extras (Wood, Metal, Concrete and plaster, Walkie-talkies; no Blacksmithing), Thunderdome fills 16 options; both consoles: the same `N of M ... (sum S)` (about 1,207 vanilla items plus mod items); Book 0.5, School Bag 0.8, Plank 2.25, Large Stone 0.5, Car Battery 4.0, Jack 1.2, Iron Ingot 4.5, Box of Nails lighter by a quarter, Hammer 1.5, Gas Can 1.6 |
| IW11 | Overrides in the new format: `Base.Hammer=x2; tag:base:hammer=x0.5; category:Literature=x2; Base.Axe=oops`; restart, join | Hammer 3.0 (its own entry), Ball-peen Hammer 0.75 (tag), Book 2.0 (category), both consoles: `override not understood, skipped: Base.Axe=oops` |
| IW9 | Thunderdome switch: preset Thunderdome; remove `AbsWeight` from `Mods=` and `3780301677` from `WorkshopItems=`; restart; you and Junk join | server and each player: the same `N of M ... (sum S)` line; book, bag, plank, large stone as above; a player's own profiler shows no AbsWeight time; then I pull the server log |
- Progress (2026-12-21, hosted game, mod 0.1.8): IW1 pass; IW2 retest: the weights did apply (both consoles: preset Thunderdome, 858 of 6697 changed, sum 1648.084) but the preset didn't fill the options, so it now fills them and the options are what applies; IW3–IW9 open.
- Progress (2026-12-22, hosted game, mod 0.1.8): IW1–IW7 pass (logs: Thunderdome preset filled 17 options, then 858 of 6697 changed, sum 1648.084, on the server and your game alike; Vanilla + Literature 2.0 + overrides 372 changed, sum 713.600, Base.Axe=oops skipped on both; a book burns 15 min as in vanilla; Weights.lua only at server start, 426 ms once); IW8–IW9 open (Thunderdome, after the upload).
- Progress (2026-12-23, hosted game, mod 0.1.8 with the rebuilt rules): IW10 and IW11 pass (logs: Thunderdome filled 16 options; Thunderdome 1256 of 6697 changed, sum 1882.741, on the server and your game alike; with the IW11 overrides 1265, sum 2087.991, Base.Axe=oops skipped on both; old-format entries like Base.Hammer=*2 are refused with a log line); IW8–IW9 open (Thunderdome, after the upload).
- Progress (2026-12-23, Thunderdome, Workshop mod 0.1.8): IW8 and IW9 pass (server logs: 10:48 UTC `AbsWeight is in the mod list`; 11:26 Custom, no weights changed; 11:40 and 11:53 Thunderdome 3057 of 10581 changed, sum 16510.391, in 63–67 ms; solo test, Junk not on; your game's matching line was cut from its DebugLog, which kept only its last 8 minutes; your whole-session Lua report has no AbsWeight time and no FMG Server Management time at all).
