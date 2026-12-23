# FMG Server Management Tool

A Project Zomboid **Build 42** multiplayer mod with server tools in one place.

**Version 0.1.8 (alpha). Season tracking, the season window and the Discord add-on (0.1.0) passed on a locally hosted server (Build 42.22.2) and live on a dedicated server from the Workshop (2026-12-12). 0.1.4 fixes error spam from the staff check on dedicated servers; 0.1.5 (add-on 0.1.1) adds the server profiler (off by default, passed on a hosted game; the 0.1.4 fix passed live); 0.1.6 reads the sandbox options from the game's settings object, because on a dedicated server the Lua copy held the defaults after a restart. 0.1.7 (add-on 0.1.2) adds the player profiler (off by default) for FPS drops and slow joins on players' own games, and a loading report; its Java part passed PC tests, the in-game test runs on the dedicated server. 0.1.8 adds item weights (replaces AbsWeight; passed on a hosted game 2026-12-22, dedicated server next).**

## Season achievements (FMG-RNGesus)
With [FMG-RNGesus](https://steamcommunity.com/sharedfiles/filedetails/?id=3842780032) on the server, the mod counts every
achievement players earn during a season and keeps a board:

- **Most Aura**: the top 3 players by achievements (Normal 1, Rare 2, Legendary 4, Mythic 8 points; a leaderboard title
  counts only while it is held).
- **The 4 RNGesus titles**: the top 3 players for each.
- **Firsts of the Season**: who took the 3 server-first achievements.

Admins start and end seasons in-game: right-click the world → **FMG Server Management**. The window has three tabs:
**Season** (the running season, past seasons, start a new one), **Events** (the latest events for Discord) and **Status**
(every check in one table). Ending a season saves its final standings.

Staff accounts (every role other than the player roles, and anyone with server-manager rights) still earn achievements
in RNGesus but are not tracked: no Most Aura, title rankings, Firsts of the Season or Discord posts. A server-first a
staff account earns is freed again at once, so a player can still be first.

The mod writes its data to its own storage folder (`Zomboid/Lua` on 42.22, `Zomboid/mod_storage/fmgservermanagement` on
42.23). It never changes the world save or player files. The optional **Discord add-on** (below) turns those files into
Discord posters.

### Sandbox options (FMG Server Management page)
- **Post Normal achievements** / **Post Rare achievements**: also send these tiers to the Discord feed (off by default).
- **Poster theme**: Default or Thunderdome.
- **Time zone**: hours from UTC; the season's days and the posters' dates follow it.
- **Count staff achievements**: track staff accounts like players (off by default).
- **Server profiler** (off by default, from the next restart) and **Profiler report every** (30 s, 1, 2 or 5 min): see
  Server profiler below.
- Item weights have their own page: see Item weights below.

## Server profiler (off by default)
For one evening of measurements: which mods cost the server the most time, in Lua and in Java. **Off by default**; when
off nothing is wrapped, recorded or printed.
- **Sandbox options** (FMG Server Management page, also from the in-game admin Sandbox Options):
  - **Server profiler**: on / off, **from the next restart**. The profiler has to start before other mods load, and the
    server loads every mod's Lua before it reads its sandbox settings (decompiled `GameServer.main`, 42.22.2). So the mod
    writes the setting into `FMGServerManagement_profiler.txt` ("on" / "off") in its storage folder (42.23:
    `Zomboid/mod_storage/fmgservermanagement/`, 42.22: `Zomboid/Lua/`), checked every in-game minute, and both parts
    read that file at the next start. Without game access, writing `on` or `off` in that file by hand does the same.
  - **Profiler report every**: 30 seconds, 1, 2 (default) or 5 minutes; applies from the next report, no restart.
    About 45 console lines per report whatever the number of mods; the whole-session totals don't depend on it.
- **Lua part**: `!!!FMGServerManagement_Profiler.lua` (shared, loads before other mods' files and times every
  `Events.X.Add` handler). At each report it prints the costliest mods, categories and handlers to the server console and
  rewrites `LuaEventProfiler.txt` in the storage folder (with whole-session totals). Hitch lines (a tick gap of 250 ms or
  more; the server normally runs 10 ticks a second) and spike lines (one handler call of 8 ms or more) are printed as
  they happen. Start line:
  `[FMG-SM Profiler] Lua profiler ON ...`. Players' games run it only in player mode (below). At the start of a session
  it prints a one-time **loading report** (`[LuaEventProfiler] loading report: N s ...`): each mod's Lua total while the
  server started (or, in player mode, while the player joined).
- **Java part** (in the Discord add-on, needs ZombieBuddy): Java Flight Recorder with the JDK's `profile` settings,
  a new `.jfr` file every 30 minutes and at shutdown in `Zomboid/FMGServerManagement/profiler/` (a hard stop loses at
  most 30 minutes). Start line: `[FMG-SM Profiler] Java recording ON -> <file>`. A file holds at most 512 MB (JFR drops
  its oldest data first), and the recording stops for good before that folder would pass 4 GB. Open the files with JDK Mission Control (or `jfr summary` / `jfr print`). Java mods don't run in a
  locally hosted game's server, so this part works on dedicated servers only (the host's own game runs the player part).
- **Credit**: the Lua part is [Lua Event Profiler 2](https://github.com/galaxy321/pz-optimization-mods) v2.5.0 by
  **galaxy321** (public domain, The Unlicense), bundled with thanks. Changes: server and player modes with the sandbox switches and report interval,
  session start at OnServerStarted (server, no UI wrapping) or OnGameStart (player), a guarded fps lookup, hitch lines from
  250 ms on the server, zombies and position in player reports, a loading report, its own hooks reported as
  "FMG-SM Profiler" (listed in the file's header).

## Player profiler (off by default)
The same two parts, on players' own games, for slowdowns the server can't see (low FPS near hordes). Off by default.
- **The player's own switch**, independent of the server profiler: **Options > Mods > FMG Server Management > Profile
  my game** (off by default) and **Profiler report every** (30 s, 1 (default), 2 or 5 min). A player who hits a problem
  turns it on, plays, and sends the files; admins can turn on the server profiler as well to compare. Pressing Apply writes
  `FMGServerManagement_playerprofiler.txt` ("on" / "off") in the player's storage folder; the profiler reads it when the
  mod's Lua loads, so it takes effect **from the next join**. The Java part reads it when the add-on starts, once per game
  launch, so for the recording the player quits to the desktop once.
- **Lua part**: reports in the player's `console.txt` and `LuaEventProfiler_player.txt`; each report header names the
  zombies loaded around the player and where they stand. Hitch lines from 100 ms (a frame under 10 fps); mod UI
  render / update methods are timed too. Start line: `[FMG-SM Profiler] player profiler ON ...`. Multiplayer only.
- **Java part** (Discord add-on 0.1.2): `fmgsm_player_<date>_partNN.jfr` in the player's
  `Zomboid/FMGServerManagement/profiler/`, the same rotation and 4 GB stop as the server's. Start line:
  `[FMG-SM Profiler] Java recording ON (this player's game) -> <file>`.
- Everything stays on the player's PC: nothing is sent to the server or anywhere else. Players send you the files.

## Item weights (replaces AbsWeight)
Change item weights by category, by group or per item, from the sandbox page **FMG Server Management: Item weights**.
All options are 1.0 by default (vanilla weights). Every rule uses the game's own item data.

- **Weight preset**: picking one fills the options below it (you can change them afterwards): **Thunderdome**
  (containers 0.8, literature 0.5, vehicle parts 0.8, wood / metal / concrete and plaster / walkie-talkies 0.75 on top,
  `Base.LargeStone=0.5`), **Vanilla (all 1.0)**, or **Custom** (leaves them as they are).
- **11 categories**, decided by the game's item type (weapon, food, clothing, container, reading matter, radio), with
  bandages counted as medical, explosives as ammo and the game's vehicle maintenance items (fuel cans aside) as vehicle
  parts; plain items go by their display category: weapons, food, clothing, ammo, containers, literature, materials,
  medical, tools, vehicle parts, everything else.
- **4 groups** on top of the category: **wood** (planks, logs, branches, sticks, twigs, firewood, splinters),
  **metal** (material and junk items the game marks as metal or smeltable: sheet and scrap metal, pipes, bars, wire,
  ores, ingots, blades and tool heads, nails, screws), **concrete and plaster**, **walkie-talkies**.
- **Weight overrides**: entries separated by `;`. Left of `=`: an item (`Base.Axe`), `tag:base:hammer`,
  `category:Literature` (display category) or `module:Base`. Right: a weight (`2`) or a multiplier (`x0.8`). An
  item's own entry beats everything; the others replace the category multiplier, the group still applies.
- **How it works**: the weights are set once on the item scripts, when the server starts and when a player joins.
  Items don't store their own weight (unless an admin gave one a custom weight), so items already in the world and in
  saves take the new weight too. Nothing runs per loaded square, container or minute. Each side logs one line:
  `[FMGServerManagement] item weights: preset ..., N of M item weights changed (sum S) in X ms`; the server's and the
  players' N and S match.
- A change takes effect at the **next server restart**. Fuel burn times stay vanilla.
- **Switching from AbsWeight**: while AbsWeight is in the mod list these options do nothing (one log line says so), so
  you can add this version first. Then set the options (or pick the Thunderdome preset), remove `AbsWeight` from
  `Mods=` and `3780301677` from `WorkshopItems=`, and restart.

## Requirements
- Multiplayer (hosted or dedicated server). Enable the mod on the server and on clients.
- FMG-RNGesus is optional; without it nothing is tracked.

## Discord add-on (FMG Server Management - Discord)
A separate mod, `FMGServerManagementDiscord` (0.1.2, Workshop 3855307235), that lets the game server post to Discord
through webhooks. It needs **ZombieBuddy** and this mod. It posts nothing from players' games (there it only runs the player profiler when an admin turns it on), but every mod in `Mods=`
must be on players' PCs too, so players load it and ZombieBuddy asks them once to approve its JAR.

What it posts (drawn on the server, in the poster theme of the sandbox option):
- **The Pantheon**: the leaderboard as 3 wide posts per season (Most Aura, the titles, Firsts of the Season), each
  edited in place when its section changes.
- **Achievement feed**: a card for each posted achievement and title handoff; keeps the last 100 posts.
- **Hall of Legends**: the final standings as 3 wide posts when a season ends; never deleted.

Nobody is pinged: names are shown in bold.

### Setup
1. In Discord make 3 text channels (for example `the-pantheon`, `aura-chronicle`, `hall-of-legends`). In each:
   channel settings > Integrations > Webhooks > New Webhook, give it a name and picture, **Copy Webhook URL**.
   Treat the URLs like passwords. Don't delete or recreate The Pantheon's webhook during a season: only the webhook
   that posted a message can edit it.
2. Add ZombieBuddy, FMG Server Management and FMG Server Management - Discord to the server's mods.
3. Start the server once. The add-on makes `Zomboid/FMGServerManagementDiscord/config.json` (on hosting panels
   usually `.cache/FMGServerManagementDiscord/`). Paste the 3 URLs into it (`pantheon`, `feed`, `legends`); it is read again
   within 5 seconds, no restart needed.
4. Thunderdome theme: put the server's art as `thunderdome.png` in the same folder. The art is never shipped with the mod.

Config options: `"enabled": false` stops all posting (events in the meantime are skipped); `"test"`: one webhook
that gets every post instead of the 3 channels; `"feedKeep"`: feed posts kept (default 100).

On its first start the add-on skips the events already in the outbox and posts only the current board. After that it
posts every event in order; an event whose English names haven't arrived yet (they come from a player's game) waits
up to 30 minutes. While a channel's webhook is missing from the config or refused by Discord, events wait and are
posted once the config is fixed. It remembers what it posted in `posted.json` in the same folder. Log lines start with
`[FMGServerManagementDiscord]`.

### For developers
- Java source: `java/src/fmg/smdiscord`; build with `tools/build-java.sh` (JDK 25); fonts in `java/res/fonts` (OFL).
- `tools/discord-local.cmd` runs the add-on on a PC against a hosted game (test batch 3).
- `tools/build-java.sh` also draws the posters from `tools/poster-samples.json` for the Workbench (Approvals > Java posters).
