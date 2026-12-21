package fmg.smdiscord;

import java.nio.file.*;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.List;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.TimeUnit;
import java.util.stream.Stream;
import jdk.jfr.Configuration;
import jdk.jfr.Recording;

/**
 * FMG Server Management: server profiler, Java part (2026-12-19). OFF unless the sandbox option "Server profiler" is on:
 * the main mod writes it into FMGServerManagement_profiler.txt in its storage folder ("on" / "off"), and this reads that
 * file when the server starts (the same file turns on the Lua part, the bundled Lua Event Profiler 2), so a change takes
 * effect at the next restart. When on, Java Flight Recorder records the whole game server with the JDK's
 * "profile" settings, into <Zomboid>/FMGServerManagement/profiler/: a new .jfr file every PART_MINUTES (the finished one
 * is saved, so a hard stop loses at most that much) and the last one at shutdown. When off: nothing is started.
 * Open the files with JDK Mission Control (or `jfr print`). Runs on the game server (Main waits for it).
 * Player mode (add-on 0.1.2, 2026-12-20): on a player's game in multiplayer the same recorder runs when the player's own
 * switch file FMGServerManagement_playerprofiler.txt says on (written by the main mod from the player's own Options > Mods
 * tick box "Profile my game", so from the next game start); its files are fmgsm_player_<date>_partNN.jfr in the player's own
 * Zomboid/FMGServerManagement/profiler/. Nothing leaves the player's PC.
 */
final class Profiler {
    static final String TAG = "[FMG-SM Profiler] ";
    /** written by the main mod from the sandbox option "Server profiler": "on" / "off" (empty, made by hand = on) */
    static final String FLAG = "FMGServerManagement_profiler.txt";
    /** written on a player's game by the main mod from the player's Options > Mods tick box "Profile my game": "on" / "off" */
    static final String PLAYER_FLAG = "FMGServerManagement_playerprofiler.txt";
    /** minutes per file; -Dfmgsm.profiler.partSeconds=N overrides it for the PC test (LocalRun --profiler-test) */
    static final long PART_SECONDS = Long.getLong("fmgsm.profiler.partSeconds", 30 * 60);
    /** the recording stops (files kept) once the folder holds this much, so a forgotten switch can't fill the disk */
    static final long MAX_FOLDER_BYTES = Long.getLong("fmgsm.profiler.maxFolderMB", 4096) << 20;  // property: PC test only
    /** one part never holds more than this (JFR drops its oldest data instead), so the cap check can count ahead */
    static final long MAX_PART_BYTES = 512L << 20;

    private static Path dir;
    private static String prefix = "fmgsm";
    private static String stamp;
    private static int part;
    private static Recording current;
    private static Path currentFile;
    private static ScheduledExecutorService timer;

    static void log(String s) { System.out.println(TAG + s); }

    /** the switch file when it says on: the 42.23 storage folder first, then 42.22's Zomboid/Lua (the game reads them in
     *  that order, so the first one found decides) */
    static Path switchFile(Path cache, String flagName) {
        for (Path d : List.of(cache.resolve("mod_storage").resolve("fmgservermanagement"), cache.resolve("Lua"))) {
            Path f = d.resolve(flagName);
            if (!Files.isRegularFile(f)) continue;
            try {
                String first = Files.readAllLines(f).stream().findFirst().orElse("").trim().toLowerCase();
                return first.startsWith("off") ? null : f;
            } catch (Exception e) {
                log("can't read " + f + " (" + e + "); the Java recording stays off");
                return null;
            }
        }
        return null;
    }

    /** the game server's recording (FLAG) */
    static boolean startIfOn(Path cache) { return startIfOn(cache, false); }

    /** starts the recording when the switch file says on; does nothing (and prints nothing) when it doesn't.
     *  player = a player's game: PLAYER_FLAG and fmgsm_player_ files. One recording per game at most. */
    static synchronized boolean startIfOn(Path cache, boolean player) {
        if (current != null) return false;
        Path flag = switchFile(cache, player ? PLAYER_FLAG : FLAG);
        if (flag == null) return false;
        try {
            dir = cache.resolve("FMGServerManagement").resolve("profiler");
            Files.createDirectories(dir);
            prefix = player ? "fmgsm_player" : "fmgsm";
            stamp = LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyy-MM-dd_HH-mm-ss"));
            current = newPart();
            log("Java recording ON" + (player ? " (this player's game)" : "") + " -> " + currentFile
                + " (Java Flight Recorder, \"profile\" settings; a new file every "
                + describe(PART_SECONDS) + " and at shutdown; switch: " + flag + ")");
            timer = Executors.newSingleThreadScheduledExecutor(r -> {
                Thread t = new Thread(r, "FMG-SM Profiler");
                t.setDaemon(true);
                return t;
            });
            timer.scheduleAtFixedRate(Profiler::rotate, PART_SECONDS, PART_SECONDS, TimeUnit.SECONDS);
            Runtime.getRuntime().addShutdownHook(new Thread(Profiler::saveAtShutdown, "FMG-SM Profiler shutdown"));
            return true;
        } catch (Throwable e) {
            // nothing may keep recording unrotated after a failed start (code review, 2026-12-19)
            if (timer != null) timer.shutdown();
            if (current != null) {
                try { current.stop(); } catch (Throwable ignored) { }
                try { current.close(); } catch (Throwable ignored) { }
                current = null;
            }
            log("Java recording could not start: " + e);
            return false;
        }
    }

    private static Recording newPart() throws Exception {
        part++;
        Path f = dir.resolve(String.format("%s_%s_part%02d.jfr", prefix, stamp, part));
        Recording r = new Recording(Configuration.getConfiguration("profile"));
        try {
            r.setName("FMG-SM Profiler part " + part);
            r.setToDisk(true);
            r.setMaxSize(MAX_PART_BYTES); // bounds JFR's own working files too: a part never grows past this
            r.setDestination(f);    // stop() writes the file here
            r.setDumpOnExit(true);  // and JFR's own exit hook writes it here too if ours doesn't run first
            r.start();
        } catch (Throwable e) {
            try { r.close(); } catch (Throwable ignored) { }
            throw e;
        }
        currentFile = f;
        return r;
    }

    /** every PART_SECONDS: start the next file first (no gap), then save the finished one. The old recording is always
     *  closed, and if the next one can't start or the folder would pass the cap, the recording stops for good. */
    static synchronized void rotate() {
        if (current == null) return;
        Recording old = current;
        Path oldFile = currentFile;
        current = null;
        String why = null;
        long used = folderBytes();
        // the part being saved (its file is written by stop()) and the next part each count at their maximum size,
        // so the folder never passes the cap, shutdown save included
        if (used + 2 * MAX_PART_BYTES > MAX_FOLDER_BYTES) {
            why = "the profiler folder would pass " + (MAX_FOLDER_BYTES >> 20) + " MB";
        } else {
            try { current = newPart(); } catch (Throwable e) { why = "the next file could not start (" + e + ")"; }
        }
        try {
            old.stop();
            log("saved " + oldFile + " (" + mb(oldFile) + ")" + (current != null ? "; next -> " + currentFile : ""));
        } catch (Throwable e) {
            log("saving " + oldFile + " failed: " + e);
        } finally {
            try { old.close(); } catch (Throwable ignored) { }
        }
        if (current == null) {
            timer.shutdown();
            log("Java recording stopped: " + why + ". Download the files, delete them, and switch the profiler off");
        }
    }

    static synchronized void saveAtShutdown() {
        if (current == null) return;
        Recording r = current;
        current = null;
        try {
            r.stop();
            r.close();
            log("saved at shutdown: " + currentFile + " (" + mb(currentFile) + ")");
        } catch (Throwable e) {
            // JFR's own exit hook got there first; it writes the same file (dumpOnExit)
            log("shutdown: " + currentFile + " saved by Java's own exit hook (" + e.getClass().getSimpleName() + ")");
        }
    }

    private static long folderBytes() {
        try (Stream<Path> s = Files.list(dir)) {
            return s.filter(p -> p.toString().endsWith(".jfr")).mapToLong(p -> {
                try { return Files.size(p); } catch (Exception e) { return 0L; }
            }).sum();
        } catch (Exception e) { return 0L; }
    }

    private static String mb(Path f) {
        try { return String.format("%.1f MB", Files.size(f) / 1048576.0); } catch (Exception e) { return "size unknown"; }
    }

    private static String describe(long seconds) {
        return seconds % 60 == 0 ? (seconds / 60) + " min" : seconds + " s";
    }
}
