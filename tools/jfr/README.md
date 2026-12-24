# JFR analysis scripts

Read the Java Flight Recorder files the Discord add-on's profiler writes (`Zomboid/FMGServerManagement/profiler/*.jfr`,
server or player). Each is a single-file Java program: run it with a JDK 21+ `java` (the game's `jre64` has no compiler),
for example `java JfrAnalyze.java <file.jfr>`. They read every recorded stack frame (up to 64), not the 5 `jfr print` shows.

| Script | What it prints |
|---|---|
| `JfrAnalyze.java <file> [thread]` | Samples per thread; the main thread's top frames, inclusive game methods, Java called from Lua, callers of `HashMap.getNode`; GC pauses, allocation by site and class, exceptions, Viewpoint events |
| `JfrSplit.java <file>` | Main thread by phase (chunk load, OnTick, UI, world render, ...) with Lua or Java on the stack; what runs inside chunk loading; which game code fired Lua events; Java mods on the stack; GC pauses over 50 ms |
| `JfrDebug.java <file>` | Share of the main thread spent on `-debug` work (Kahlua breakpoint and local-variable bookkeeping). Should be ~0% on a normal launch |
| `JfrCallers.java <file>` | Callers of the hot leaf frames, Viewpoint entry points, children of `GameWindow.logic`, and a per-minute view (find the in-game minutes) |
| `JfrLuaEntry.java <file> <fromMin> <toMin> [method]` | For those minutes: which game method started the Lua (event site), and what Java the Lua was calling; give a method suffix (e.g. `IngameState.updateInternal`) to expand its call path. Catches Lua the Lua report can't see (handlers added by mods that load before this one) |
| `JfrWindow.java <file> <fromMin> <toMin>` | One exclusive split of the main thread for those minutes (use the in-game minutes from `JfrCallers`) |

Main thread name: `MainThread` on a player's game.
