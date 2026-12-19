# FMG Server Management Tool

A Project Zomboid **Build 42** multiplayer mod with server tools in one place.

**Version 0.1.6 (alpha). Season tracking, the season window and the Discord add-on (0.1.0) passed on a locally hosted server (Build 42.22.2) and live on a dedicated server from the Workshop (2026-12-12). 0.1.4 fixes error spam from the staff check on dedicated servers; 0.1.5 (add-on 0.1.1) adds the server profiler (off by default, passed on a hosted game; the 0.1.4 fix passed live); 0.1.6 reads the sandbox options from the game's settings object, because on a dedicated server the Lua copy held the defaults after a restart.**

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
  `[FMG-SM Profiler] Lua profiler ON ...`. Server only; players' games never run it.
- **Java part** (in the Discord add-on, needs ZombieBuddy): Java Flight Recorder with the JDK's `profile` settings,
  a new `.jfr` file every 30 minutes and at shutdown in `Zomboid/FMGServerManagement/profiler/` (a hard stop loses at
  most 30 minutes). Start line: `[FMG-SM Profiler] Java recording ON -> <file>`. A file holds at most 512 MB (JFR drops
  its oldest data first), and the recording stops for good before that folder would pass 4 GB. Open the files with JDK Mission Control (or `jfr summary` / `jfr print`). Java mods don't run in a
  locally hosted game's server, so this part works on dedicated servers only.
- **Credit**: the Lua part is [Lua Event Profiler 2](https://github.com/galaxy321/pz-optimization-mods) v2.5.0 by
  **galaxy321** (public domain, The Unlicense), bundled with thanks. Changes: server only, the sandbox switch and report interval,
  session start at OnServerStarted, no UI wrapping, a guarded fps lookup, hitch lines from 250 ms, its own hooks reported
  as "FMG-SM Profiler" (listed in the file's header).

## Requirements
- Multiplayer (hosted or dedicated server). Enable the mod on the server and on clients.
- FMG-RNGesus is optional; without it nothing is tracked.

## Discord add-on (FMG Server Management - Discord)
A separate mod, `FMGServerManagementDiscord` (0.1.1, Workshop 3855307235), that lets the game server post to Discord
through webhooks. It needs **ZombieBuddy** and this mod. It does nothing on players' games, but every mod in `Mods=`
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
