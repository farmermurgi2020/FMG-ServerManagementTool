package fmg.smdiscord;

import java.awt.image.BufferedImage;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.*;
import javax.imageio.ImageIO;

/**
 * Runs the add-on on a PC, outside the game (tests only):
 *   java -cp <jar> fmg.smdiscord.LocalRun [--dir <folder>] [--zomboid <folder>] [--once]
 *       watches <zomboid>/Lua and <zomboid>/mod_storage/fmgservermanagement (a hosted game writes there) and posts with
 *       <dir>/config.json (default %USERPROFILE%\.fmg-discord); state in <dir>/posted.json, art <dir>/thunderdome.png
 *   java -cp <jar> fmg.smdiscord.LocalRun --render <samples.json> <out folder> [--art <png>]
 *       draws every poster from the sample data for the Workbench (no Discord)
 *   java -Dfmgsm.profiler.partSeconds=60 -cp <jar> fmg.smdiscord.LocalRun --profiler-test <zomboid folder> <seconds> [player]
 *       runs the server profiler's Java recorder in this JVM for <seconds>, then exits normally (shutdown save);
 *       with "player", the player mode (player switch file, fmgsm_player_ files)
 */
public final class LocalRun {
    static volatile double sink;
    public static void main(String[] a) throws Exception {
        Main.local = true;
        if ((a.length == 3 || (a.length == 4 && a[3].equals("player"))) && a[0].equals("--profiler-test")) {
            Path z = Paths.get(a[1]);
            boolean player = a.length == 4;
            if (!Profiler.startIfOn(z, player)) {
                Main.log("profiler off: no " + (player ? Profiler.PLAYER_FLAG : Profiler.FLAG) + " saying on in " + z + " (Lua or mod_storage)");
                return;
            }
            // some work for the recorder to see
            long end = System.currentTimeMillis() + Long.parseLong(a[2]) * 1000;
            double x = 0;
            while (System.currentTimeMillis() < end) { for (int i = 0; i < 1_000_000; i++) x += Math.sqrt(i); Thread.sleep(50); }
            sink = x;   // keeps the busy loop from being optimized away
            Main.log("profiler test done; exiting normally");
            return;
        }
        Map<String, String> o = new HashMap<>();
        List<String> rest = new ArrayList<>();
        for (int i = 0; i < a.length; i++) {
            if (a[i].equals("--once")) o.put("once", "1");
            else if (a[i].startsWith("--") && i + 1 < a.length) o.put(a[i].substring(2), a[++i]);
            else rest.add(a[i]);
        }
        if (o.containsKey("render")) {
            if (rest.isEmpty()) { System.out.println("usage: --render <samples.json> <out folder> [--art <png>]"); return; }
            render(Paths.get(o.get("render")), Paths.get(rest.get(0)), o.get("art"));
            return;
        }
        Path home = Paths.get(System.getProperty("user.home"));
        Path dir = Paths.get(o.getOrDefault("dir", home.resolve(".fmg-discord").toString()));
        Path zomboid = Paths.get(o.getOrDefault("zomboid", home.resolve("Zomboid").toString()));
        Herald h = new Herald(dir.resolve("config.json"), dir.resolve("posted.json"),
            o.containsKey("art") ? Paths.get(o.get("art")) : dir.resolve("thunderdome.png"),
            List.of(zomboid.resolve("Lua"), zomboid.resolve("mod_storage").resolve("fmgservermanagement")));
        Main.log("LOCAL TEST RUN (not the game server). Close this window or press Ctrl+C to stop.");
        if (o.containsKey("once")) { Poster.init(); h.tick(); } else h.run();
    }

    static void render(Path samples, Path out, String artPath) throws Exception {
        Poster.init();
        Map<String, Object> s = Json.map(Json.parse(Files.readString(samples, StandardCharsets.UTF_8)));
        Poster.Names n = new Poster.Names(Json.map(s, "names"));
        BufferedImage art = artPath != null && Files.exists(Paths.get(artPath)) ? ImageIO.read(Paths.get(artPath).toFile()) : null;
        Files.createDirectories(out);
        for (String theme : new String[]{"Thunderdome", "Default"}) {
            String p = theme.equals("Thunderdome") ? "thunder" : "default";
            Poster.Theme t = Poster.theme(theme, art);
            long t0 = System.currentTimeMillis();
            for (int i = 0; i < 3; i++) {
                write(out.resolve(p + "-pantheon-" + (i + 1) + ".png"), Poster.pantheonPart(Json.map(s, "board"), n, t, i));
                write(out.resolve(p + "-legends-" + (i + 1) + ".png"), Poster.legendsPart(Json.map(s, "final"), n, t, i));
            }
            for (Object e : Json.list(s, "events")) {
                Map<String, Object> ev = Json.map(e);
                String kind = Json.str(ev, "kind");
                if ("handoff".equals(kind)) write(out.resolve(p + "-handoff.png"), Poster.handoff(ev, n, t));
                else write(out.resolve(p + "-feed-" + Poster.letter(Json.str(ev, "tier")) + ".png"), Poster.unlock(ev, n, t));
            }
            Main.log(theme + ": drawn in " + (System.currentTimeMillis() - t0) + " ms");
        }
        // the text that goes above each picture in Discord
        Map<String, Object> texts = new LinkedHashMap<>();
        for (Object e : Json.list(s, "events")) {
            Map<String, Object> ev = Json.map(e);
            String kind = Json.str(ev, "kind");
            texts.put("handoff".equals(kind) ? "handoff" : "feed-" + Poster.letter(Json.str(ev, "tier")),
                "handoff".equals(kind) ? Herald.handoffText(ev, n) : Herald.unlockText(ev, n));
        }
        texts.put("legends", Herald.legendsText(Json.map(s, "final")));
        Files.writeString(out.resolve("texts.json"), Json.write(texts), StandardCharsets.UTF_8);
        if (art == null) Main.log("no Thunderdome art given (--art): the Thunderdome posters are drawn without it");
    }

    private static void write(Path f, BufferedImage img) throws Exception {
        ImageIO.write(img, "png", f.toFile());
        Main.log("wrote " + f.getFileName() + " (" + Files.size(f) / 1024 + " KB)");
    }
}
