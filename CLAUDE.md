# FMG Server Management Tool

Project Zomboid Build 42 server mod. Conventions and workflow: the owner's `pz-b42-modding` skill.

- Mod ID: `FMGServerManagement` (never change it). Workshop IDs (Unlisted, 2026-12-12): main mod 3855306681, Discord add-on `FMGServerManagementDiscord` 3855307235.
- Repo layout: `FMGServerManagement/` is the mod (copy it to `Zomboid/mods` to test); `FMGServerManagementDiscord/` is the Discord add-on (RM-2; Java source in
  `java/src`, built by `tools/build-java.sh`, PC test runner `tools/discord-local.cmd`); `tools/workbench.js` is the
  local Workbench (`tools/workbench.cmd`, port 4321), laid out like the FMG-RNGesus one: Approvals (poster designs),
  Tests Pending (open tests from `docs/TEST-PLAN.md`, marks in git-ignored `docs/test-results.json`), Test History
  (`docs/test-history.json`). `docs/` holds approvals, the test plan and history. Server art (`tools/workbench/local-art/`) is git-ignored: never commit it.
- Public repo: no server names, addresses, passwords, Discord IDs or webhook URLs anywhere in it.
- Tested build: 42.22.2, locally hosted server (test batches 1 and 2, 2026-12-12, mod 0.1.1); dedicated server: see next line. Storage calls work on 42.23 too.
  Mod 0.1.3 (staff not tracked, RNGesus-style season window) and the Discord add-on 0.1.0 passed test batches 3 to 5 on a hosted game with the PC runner and batch 6 live on the Thunderdome dedicated server from the Workshop (2026-12-12, 12 of 12). Hall of Legends on the dedicated server: at the first real season end.
  Mod 0.1.4 (2026-12-19): the staff check no longer asks `Roles` when it's missing (dedicated server: it is, and every
  caught failure still printed a stack trace, ~4,900 in one session). A hosted game can't show this bug (`Roles` works there); check the dedicated server's log after the upload.
- Needs multiplayer (hosted or dedicated). FMG-RNGesus is optional: without it, achievements are not tracked.

## How it fits together
- The mod is Lua only (no Java). It counts FMG-RNGesus achievements per season, keeps the board (Most Aura top 3,
  4 titles top 3, Firsts of the Season) and writes events to files in its storage folder
  (42.22: `Zomboid/Lua`, 42.23: `Zomboid/mod_storage/fmgservermanagement`).
- Discord (RM-2, add-on 0.1.0, passed on a hosted game): the separate add-on mod `FMGServerManagementDiscord` (ZombieBuddy JAR,
  Java source `java/src/fmg/smdiscord`) reads those files on the game server every 5 s, draws the posters (Java
  redraw of the Workbench designs, `Poster.java`) and posts them through 3 webhooks (`Herald.java`); config, art and
  `posted.json` live in `Zomboid/FMGServerManagementDiscord/` on the server. Events wait (in order) while a webhook
  is missing or refused, so nothing is lost. The probe passed on the dedicated server (2026-12-12); see Decisions.
- RNGesus is hooked from outside (Aura.unlock, AuraAch.earnClaim, AuraAch.checkBoard), from OnServerStarted.

## Decisions
- 2026-12-12: Discord through webhooks, 3 channels: The Pantheon (leaderboard), the achievement feed, Hall of Legends (one poster per finished season; renamed 2026-12-12, was The Ascendants). Why: owner's design.
- 2026-12-12: No Java in this mod. Lua can't post to Discord, draw pictures or read Discord, so an outside helper does that (posts within a few minutes). Why: owner doesn't want the mod to depend on Java. Rejected: ZombieBuddy JAR inside the mod. **Narrowed the same day (RM-2): the main mod stays Lua only; Discord moves to a separate Java add-on, see below.**
- 2026-12-12: Helper set up like the Soft Reset Tool: public template + private copy for the owner's server. Why: owner's call, proven setup. **Replaced the same day, see next line.**
- 2026-12-12 (RM-2): Java allowed for Discord only, as a separate add-on mod on the Workshop (players need every mod in `Mods=`), JAR in the plain `media/java/` path; its Main waits for `GameServer.server` / `GameClient.client` and does nothing on players' PCs (players get ZombieBuddy's approval pop-up per JAR version, like RNGesus). Not `media/java/server/`: ZombieBuddy checks isServer() before the game sets it and skips that path on a dedicated server (probe, 2026-12-12). The main mod stays Lua only. Posters are redrawn in Java and re-approved in the Workbench next to the HTML designs. Webhook URLs and private art live in a folder on the server, never in the mod, sandbox options or repo. Why: owner doesn't want to spend GitHub Actions minutes (Soft Reset uses them; a 5-minute cadence would need ~8,640 min/month); posts go out in seconds. Rejected: GitHub Actions helper every 30 min, a Windows scheduled task on the owner's PC. Probe passed on the dedicated server 2026-12-12: webhook post with picture (200) and delete (204) work, Java draws headless on Linux with a bundled font (server has only 8 system fonts, so bundle all 4 design fonts); edit untested (probe read the wrong message ID). Discord let about 5 webhook calls through in a burst.
- 2026-12-12: Posters are drawn only when something changes them (handoff, Most Aura top 3, a first, season end), never on a timer. Why: owner's call.
- 2026-12-12: Leaderboard: Most Aura top 3 on top (achievement counts with N grey, R blue, L orange, M purple; points not shown), 4 RNGesus titles top 3 each with the holder crowned, Firsts of the Season. Why: owner's design.
- 2026-12-12: Most Aura points: Normal 1, Rare 2, Legendary 4, Mythic 8; a title counts only while held. Why: owner's call.
- 2026-12-12 (Batch 1 S7): item achievements count and post once per item (Age of Copper on 10 weapons = 10 points, 10 feed posts); other achievements once per player per season. Why: owner, each item earns its own achievement. Replaces "each achievement once per player per season".
- 2026-12-12 (Batch 1 S4): a season can start mid-season with its real start date (YYYY-MM-DD); season day N = real-world days (time zone sandbox option), not in-game days; achievements from before the mod was added are not rebuilt. Why: owner, the helper posts at the end of each real day.
- 2026-12-12: Firsts of the Season = only the 3 server-first achievements (Golem Breaker, Mark of Cain, Ten Plagues). Why: owner's call. Rejected: first of every achievement.
- 2026-12-12: Feed keeps the last 100 posts (unlocks and handoffs together) and deletes older ones. Legendary / Mythic always post; Normal and Rare only by sandbox option (default off). Why: owner's call.
- 2026-12-12: Achievement text = title + requirement only, never the Aura FX rewards; achievements earned on an item name the item (its custom name when renamed). Why: owner's call.
- 2026-12-12: Season start asks for server name and season number; a checkbox also frees the 3 server-firsts (Golem Breaker too). Why: owner's call.
- 2026-12-12: Themes: Default (ships with the mod) and Thunderdome; the Thunderdome art stays on the server, not in the mod or repo. Why: public repo, owner's images. **Changed for the FMG brand art, see 2026-12-12 (brand art).**
- 2026-12-12: Feed and handoff cards show the RNGesus socket of the tier with a gem of the tier colour (Normal diamond, Rare circle, Legendary triangle, Mythic hexagon). Why: owner, Workbench notes.
- 2026-12-12: Absorb PhunServer, Safe User Login, Map All Known Fix and ForestClean into this mod; keep PhunLib (PhunSprinters uses it); don't merge FMG Vehicle Zoning or the Soft Reset Tool. Why: owner's call.
- 2026-12-12: Admin rights = role capability ChangeAndReloadServerOptions (or access level "admin"). Why: custom roles fail an access-level compare in 42.22.
- 2026-12-12: The Thunderdome theme ships in the public mod; any server can use it, the poster name is the server name typed at season start. The server name may appear in the public repo, never IPs or credentials. Why: owner's call. Rejected: renaming the public theme to Arena.
- 2026-12-12 (RM-2 build): Add-on name "FMG Server Management - Discord", ID `FMGServerManagementDiscord`. On its first start on a server it skips the events already in the outbox and posts only the board. Webhook names and pictures are set by the owner in Discord (the add-on never overrides them; owner named them after the three Fates). Fonts Anton, Oswald, Cinzel, Inter (OFL) are committed in `java/res/fonts` and bundled in the JAR. Webhook URLs live only in config files outside the repo: the PC test copy at `%USERPROFILE%\.fmg-discord\config.json`, the server copy in `Zomboid/FMGServerManagementDiscord/`. Why: owner's answers, 2026-12-12.
- 2026-12-12 (brand art): The FMG brand art may be in the public repo and mod: the FMG badge (hard-hat chicken from the mod thumbnails) and the three Fates witch chickens (the webhook pictures). The Default theme uses them, bundled in the add-on's JAR (`java/res/art`): the Fates joined by their thread (Atropos | Lachesis | Clotho) as the poster's top art, Clotho faded on achievement cards, Lachesis on handoff cards, the FMG badge in the footers instead of the stand-in chicken. Thunderdome keeps its approved look, except the FMG badge in its footers too (owner, same day). Why: owner, "the FMG logo is fine for the public repo, it is my brand". The Thunderdome art still stays off the repo.
- 2026-12-12 (Batch 3 notes): Staff accounts (every role other than the default player role) are not tracked: no Most Aura, title rankings, Firsts of the Season or feed posts (handoffs to staff included); they still earn the achievements in RNGesus for testing. Sandbox option "Count staff achievements" (default off) turns tracking back on. A server-first earned by staff is freed again in RNGesus at once, so a player can still be first. Why: owner, admins test with their own accounts.
- 2026-12-12 (Batch 3 notes): The season window gets the RNGesus admin panel look (RNGesus's UI kit copied into this mod, no RNGesus dependency); a Workbench mockup is approved first, then built in Lua. Why: owner, "the UI is very mundane".
- 2026-12-12: Poster designs approved in the Workbench (both themes: The Pantheon, feed cards, handoff card, Hall of Legends). The helper (RM-2) draws exactly these designs. Why: owner's approval.
- 2026-12-12: The Discord add-on's Workshop poster keeps the Discord logo (owner's call after the pre-publish check flagged other brands' logos in thumbnails).
- 2026-12-12: The Pantheon and the Hall of Legends become 3 wide posts each (1200x675: Most Aura, the 4 titles, Firsts of the Season); each Pantheon post is edited only when its own section changes, all 3 reposted if one is deleted. Feed cards unchanged. Why: owner, the tall poster shows too small in Discord (about 240x350). Mockup: Workbench > Wide posts.
- 2026-12-12 (Batch 5 notes): A new Pantheon set (new season too) deletes the add-on's earlier Pantheon posts; the Hall of Legends keeps the history. Each board change also checks that the unchanged Pantheon posts still exist (a hand-deleted one brings all 3 back). Why: owner, tests WP4 and WP6. Replaces "the old season's Pantheon stays" (batch 3 D12).
