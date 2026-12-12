# FMG Server Management Tool

A Project Zomboid **Build 42** multiplayer mod with server tools in one place.

**Version 0.1.1 (alpha). Season tracking tested on a locally hosted server, Build 42.22.2 (2026-12-12); not yet on a dedicated server.**

## Season achievements (FMG-RNGesus)
With [FMG-RNGesus](https://steamcommunity.com/sharedfiles/filedetails/?id=3842780032) on the server, the mod counts every
achievement players earn during a season and keeps a board:

- **Most Aura**: the top 3 players by achievements (Normal 1, Rare 2, Legendary 4, Mythic 8 points; a leaderboard title
  counts only while it is held).
- **The 4 RNGesus titles**: the top 3 players for each.
- **Firsts of the Season**: who took the 3 server-first achievements.

Admins start and end seasons in-game: right-click the world → **FMG Server Management**. Ending a season saves its final
standings.

The mod writes its data to its own storage folder (`Zomboid/Lua` on 42.22, `Zomboid/mod_storage/fmgservermanagement` on
42.23). It never changes the world save or player files. A separate helper program (coming later) turns those files
into Discord posters.

### Sandbox options (FMG Server Management page)
- **Post Normal achievements** / **Post Rare achievements**: also send these tiers to the Discord feed (off by default).
- **Poster theme**: Default or Thunderdome.

## Requirements
- Multiplayer (hosted or dedicated server). Enable the mod on the server and on clients.
- FMG-RNGesus is optional; without it nothing is tracked.
