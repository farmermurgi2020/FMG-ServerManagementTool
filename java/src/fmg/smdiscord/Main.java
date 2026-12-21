package fmg.smdiscord;

import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.time.LocalTime;
import java.util.List;

/**
 * FMG Server Management - Discord (RM-2). Started by ZombieBuddy on every game that has the mod (plain JAR path:
 * ZombieBuddy's server-only path is skipped on dedicated servers, probe 2026-12-12). On the game server it reads the main
 * mod's files and posts to Discord (Herald), and runs the server profiler's Java recorder when its switch file says on
 * (Profiler, 0.1.1). On a player's game it posts nothing; it only runs the player profiler's Java recorder when that
 * player's own switch file says on (0.1.2). Main runs once per game launch, so the player recorder follows the switch
 * file as it was at the first join after the game started.
 * Server folder: <Zomboid>/FMGServerManagementDiscord/ holds config.json (webhook URLs), posted.json and
 * thunderdome.png. Nothing in it is ever logged or shipped with the mod.
 * Uses no game classes at compile time (reflection only), so the same JAR also runs on a PC (LocalRun) for tests.
 */
public class Main {
    /** the add-on version of the last Java change (tools/build-java.sh checks it against mod.info) */
    public static final String VERSION = "0.1.2";
    static final String TAG = "[FMGServerManagementDiscord] ";
    static volatile boolean local;

    static void log(String s) {
        System.out.println((local ? LocalTime.now().withNano(0) + " " : "") + TAG + s);
    }

    public static void main(String[] args) {
        Thread t = new Thread(Main::serverRun, "FMGServerManagementDiscord");
        t.setDaemon(true);
        t.start();
        log("loaded (" + VERSION + "); it posts only from the game server");
    }

    private static boolean flag(String cls) throws Exception {
        return Class.forName(cls).getField(cls.endsWith("GameServer") ? "server" : "client").getBoolean(null);
    }

    static final int NEITHER = 0, SERVER = 1, PLAYER = 2;

    /** neither flag is set yet when Main runs: wait until the game says what it is. A game server sets its flag within
     *  seconds of starting, a player's game when it joins a server; a game that is still neither after 10 minutes (main
     *  menu, singleplayer) is neither. */
    static int waitForRole() {
        for (int i = 0; i < 120; i++) {
            try {
                if (flag("zombie.network.GameServer")) return SERVER;
                if (flag("zombie.network.GameClient")) return PLAYER;
            } catch (Throwable e) { log("can't tell server from player (" + e + "); doing nothing"); return NEITHER; }
            try { Thread.sleep(5000); } catch (InterruptedException e) { return NEITHER; }
        }
        return NEITHER;
    }

    static Path cacheDir() {
        try {
            Class<?> fs = Class.forName("zombie.ZomboidFileSystem");
            Object inst = fs.getField("instance").get(null);
            String c = (String) fs.getMethod("getCacheDir").invoke(inst);
            if (c != null && !c.isEmpty()) return Paths.get(c);
        } catch (Throwable e) { log("game folder lookup failed (" + e + "); using ~/Zomboid"); }
        return Paths.get(System.getProperty("user.home"), "Zomboid");
    }

    static final String TEMPLATE = """
        {
          "_help": "FMG Server Management Discord add-on. Paste each webhook URL between the quotes. Never share this file.",
          "enabled": true,
          "webhooks": {
            "pantheon": "",
            "feed": "",
            "legends": ""
          },
          "_feedKeep_help": "How many feed posts are kept; older ones this add-on posted are deleted (oldest first). Smallest 2.",
          "feedKeep": 100,
          "_test_help": "Optional: a test channel's webhook. When filled, EVERY post goes there instead of the 3 channels above.",
          "test": ""
        }
        """;

    private static void serverRun() {
        int role = waitForRole();
        if (role == PLAYER) {
            // player profiler, Java part (0.1.2): off unless this player's switch file says on; prints nothing when off
            try { Profiler.startIfOn(cacheDir(), true); } catch (Throwable e) { log("player profiler: not available here (" + e + ")"); }
        }
        if (role != SERVER) { log("not the game server: the Discord add-on posts nothing here"); return; }
        Path cache = cacheDir();
        // server profiler, Java part (off unless its switch file exists; prints nothing when off)
        try { Profiler.startIfOn(cache); } catch (Throwable e) { log("server profiler: not available here (" + e + ")"); }
        try { Thread.sleep(5000); } catch (InterruptedException e) { return; }
        Path base = cache.resolve("FMGServerManagementDiscord");
        try {
            Files.createDirectories(base);
            Path cfg = base.resolve("config.json");
            if (!Files.exists(cfg)) {
                Files.writeString(cfg, TEMPLATE, StandardCharsets.UTF_8);
                log("made " + cfg + ": paste the 3 webhook URLs there; nothing is posted until then");
            }
        } catch (Exception e) { log("can't make the folder " + base + ": " + e); }
        new Herald(base.resolve("config.json"), base.resolve("posted.json"), base.resolve("thunderdome.png"),
            List.of(cache.resolve("Lua"), cache.resolve("mod_storage").resolve("fmgservermanagement"))).run();
    }
}
