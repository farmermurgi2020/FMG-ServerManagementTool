package fmg.smdiscord;

import java.awt.image.BufferedImage;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.*;
import javax.imageio.ImageIO;

/**
 * Reads the main mod's outbox (FMGServerManagement_events.json) and board (FMGServerManagement_board.json) every 5 s
 * and posts to Discord through 3 webhooks (owner's design, 2026-12-12):
 *   pantheon  The Pantheon leaderboard: 3 wide posts per season (Most Aura, the titles, Firsts), each edited in place
 *             only when its own picture changes; if one is deleted by hand, all 3 are posted again to keep the order.
 *             A new set (new season too) replaces the add-on's earlier Pantheon posts: the history lives in the Hall of
 *             Legends (owner, 2026-12-12, test WP6)
 *   feed      achievement unlocks and title handoffs; keeps the last 100 posts and deletes older ones
 *   legends   Hall of Legends: 3 wide posts per finished season, never deleted
 * First start (no posted.json yet): the events already in the outbox are skipped (owner, 2026-12-12), only the board
 * is posted. Events are posted in order; one that is still missing its English names waits up to 30 minutes.
 */
final class Herald {
    static final String EVENTS = "FMGServerManagement_events.json", BOARD = "FMGServerManagement_board.json";
    static final long NAME_WAIT_MS = 30 * 60_000L, TICK_MS = 5000;
    static final int MAX_FAILS = 8, DELETES_PER_TICK = 5;

    private final Path configFile, stateFile, artFile;
    private final List<Path> storage;
    private final Discord dc = new Discord(Main.VERSION);

    // config.json
    private long cfgStamp = Long.MIN_VALUE;
    private boolean enabled;
    private String hookBoard, hookFeed, hookLegends;
    private int feedKeep = 100;

    // files and state
    private record Cached(Path path, long mtime, long size, Map<String, Object> data) {}
    private Cached events, board;
    private final Map<String, Long> unreadable = new HashMap<>();
    private Map<String, Object> st;
    private long nextTry, boardNextTry;
    private int fails, boardFails;
    private long boardNamesMissingSince;
    private final Set<String> said = new HashSet<>();   // one-time log lines
    private BufferedImage art;
    private long artStamp = Long.MIN_VALUE;

    Herald(Path configFile, Path stateFile, Path artFile, List<Path> storage) {
        this.configFile = configFile;
        this.stateFile = stateFile;
        this.artFile = artFile;
        this.storage = storage;
    }

    void run() {
        try { Poster.init(); } catch (Exception e) { Main.log("FONTS FAILED TO LOAD, posters can't be drawn: " + e); return; }
        Main.log("watching " + storage + " every " + TICK_MS / 1000 + " s; config: " + configFile);
        while (!Thread.currentThread().isInterrupted()) {
            try { tick(); } catch (Throwable e) { Main.log("ERROR (will try again): " + e); }
            try { Thread.sleep(TICK_MS); } catch (InterruptedException e) { return; }
        }
    }

    private void once(String key, String line) { if (said.add(key)) Main.log(line); }

    // ---- one round ---------------------------------------------------------------------------------------------------
    void tick() throws Exception {
        loadConfig();
        events = read(EVENTS, events);
        board = read(BOARD, board);
        if (st == null) loadState();
        doEvents();
        doBoard();
        trimFeed();
    }

    // ---- config ------------------------------------------------------------------------------------------------------
    private void loadConfig() {
        long stamp;
        try { stamp = Files.exists(configFile) ? Files.getLastModifiedTime(configFile).toMillis() : -1; } catch (Exception e) { stamp = -1; }
        if (stamp == cfgStamp) return;
        cfgStamp = stamp;
        enabled = false;
        hookBoard = hookFeed = hookLegends = null;
        if (stamp < 0) { Main.log("no config file (" + configFile.getFileName() + "): nothing is posted until it exists"); return; }
        Map<String, Object> c;
        try { c = Json.map(Json.parse(Files.readString(configFile, StandardCharsets.UTF_8))); }
        catch (Exception e) { Main.log("config file unreadable (" + e.getMessage() + "): nothing is posted until it's fixed"); return; }
        enabled = !Boolean.FALSE.equals(c.get("enabled"));
        feedKeep = (int) Math.max(2, Math.min(1000, Json.num(c, "feedKeep", 100)));   // 100 (owner); a small number tests the trimming
        String test = Json.str(c, "test");
        if (test != null && !test.isBlank()) {
            if (Discord.hookId(test) == null) { Main.log("config: 'test' is not a Discord webhook URL; nothing is posted"); return; }
            hookBoard = hookFeed = hookLegends = test.trim();
            Main.log("config loaded: TEST MODE, every post goes to the test webhook" + (enabled ? "" : " (disabled: enabled = false)"));
            return;
        }
        Map<String, Object> w = Json.map(c, "webhooks");
        hookBoard = hook(w, "pantheon");
        hookFeed = hook(w, "feed");
        hookLegends = hook(w, "legends");
        Main.log("config loaded: pantheon " + (hookBoard != null ? "set" : "NOT SET") + ", feed " + (hookFeed != null ? "set" : "NOT SET")
            + ", legends " + (hookLegends != null ? "set" : "NOT SET") + ", feed keeps " + feedKeep + " posts" + (enabled ? "" : " (disabled: enabled = false)"));
    }

    private static String hook(Map<String, Object> w, String name) {
        String u = Json.str(w, name);
        if (u == null || u.isBlank()) return null;
        if (Discord.hookId(u) == null) { Main.log("config: webhooks." + name + " is not a Discord webhook URL; ignored"); return null; }
        return u.trim();
    }

    // ---- files -------------------------------------------------------------------------------------------------------
    /** the newest copy among the storage folders (42.22: Zomboid/Lua, 42.23: mod_storage/fmgservermanagement) */
    private Cached read(String name, Cached old) {
        Path best = null;
        long bt = Long.MIN_VALUE;
        for (Path d : storage) {
            Path f = d.resolve(name);
            try {
                if (Files.isRegularFile(f)) {
                    long t = Files.getLastModifiedTime(f).toMillis();
                    if (t > bt) { bt = t; best = f; }
                }
            } catch (Exception ignored) {}
        }
        if (best == null) { once("nofile" + name, "waiting for " + name + " (the main mod writes it once a season runs)"); return old; }
        long size;
        try { size = Files.size(best); } catch (Exception e) { return old; }
        if (old != null && old.path.equals(best) && old.mtime == bt && old.size == size) return old;
        if (Long.valueOf(bt).equals(unreadable.get(best.toString()))) return old;
        try {
            Map<String, Object> data = Json.map(Json.parse(Files.readString(best, StandardCharsets.UTF_8)));
            if (old == null || !old.path.equals(best)) Main.log("reading " + best);
            return new Cached(best, bt, size, data);
        } catch (Exception e) {
            unreadable.put(best.toString(), bt);   // half-written: read again when it changes
            Main.log(name + " unreadable (" + e.getMessage() + "); trying again when it changes");
            return old;
        }
    }

    private BufferedImage art() {
        long stamp;
        try { stamp = Files.exists(artFile) ? Files.getLastModifiedTime(artFile).toMillis() : -1; } catch (Exception e) { stamp = -1; }
        if (stamp != artStamp) {
            artStamp = stamp;
            art = null;
            if (stamp >= 0) {
                try { art = ImageIO.read(artFile.toFile()); Main.log("Thunderdome art loaded (" + art.getWidth() + "x" + art.getHeight() + ")"); }
                catch (Exception e) { Main.log("Thunderdome art unreadable: " + e.getMessage()); }
            }
        }
        return art;
    }

    private Poster.Theme theme(String name) {
        boolean thunder = "Thunderdome".equalsIgnoreCase(name);
        BufferedImage a = thunder ? art() : null;
        if (thunder && a == null) once("noart", "Thunderdome theme without its art: put thunderdome.png next to the config file");
        return Poster.theme(name, a);
    }

    // ---- state (posted.json) -----------------------------------------------------------------------------------------
    private void loadState() throws Exception {
        if (Files.exists(stateFile)) {
            try {
                st = Json.map(Json.parse(Files.readString(stateFile, StandardCharsets.UTF_8)));
                Main.log("state loaded: last event #" + (long) Json.num(st, "lastSeq", 0) + ", " + feed().size() + " feed post(s) kept");
                return;
            } catch (Exception e) {
                Path bad = stateFile.resolveSibling(stateFile.getFileName() + ".bad");
                Files.move(stateFile, bad, StandardCopyOption.REPLACE_EXISTING);
                Main.log("state file unreadable (" + e.getMessage() + "), kept as " + bad.getFileName() + "; starting fresh");
            }
        }
        st = new LinkedHashMap<>();
        st.put("version", 1);
        long last = 0;
        if (events != null) {
            for (Object o : Json.list(events.data, "events")) last = Math.max(last, (long) Json.num(Json.map(o), "seq", 0));
            last = Math.max(last, (long) Json.num(events.data, "rev", 0));
        }
        st.put("lastSeq", last);
        st.put("boardRev", -1);
        st.put("feed", new ArrayList<>());
        save();
        Main.log("first start: " + last + " earlier event(s) skipped; the board is posted as it is now");
    }

    /** saves posted.json; a failure is logged, the in-memory state stays ahead and the next save catches up */
    private void save() {
        try { write(); }
        catch (Exception e) { once("savefail" + System.currentTimeMillis() / 600_000, "couldn't save " + stateFile.getFileName() + " (" + e.getMessage() + "); a post may repeat if the server stops before the next save"); }
    }

    private void write() throws Exception {
        Files.createDirectories(stateFile.toAbsolutePath().getParent());
        Path tmp = stateFile.resolveSibling(stateFile.getFileName() + ".tmp");
        Files.writeString(tmp, Json.write(st), StandardCharsets.UTF_8);
        try { Files.move(tmp, stateFile, StandardCopyOption.REPLACE_EXISTING, StandardCopyOption.ATOMIC_MOVE); }
        catch (AtomicMoveNotSupportedException e) { Files.move(tmp, stateFile, StandardCopyOption.REPLACE_EXISTING); }
    }

    @SuppressWarnings("unchecked")
    private List<Object> feed() {
        if (!(st.get("feed") instanceof List)) st.put("feed", new ArrayList<>());
        return (List<Object>) st.get("feed");
    }

    // ---- events ------------------------------------------------------------------------------------------------------
    /** DONE posted; WAIT names missing; FAIL try again later (counted); SKIP Discord refused this post for good;
     *  HOLD the webhook is missing or refused: keep the event until the config file is fixed (not counted) */
    private enum R { DONE, WAIT, FAIL, SKIP, HOLD }

    private void doEvents() throws Exception {
        if (events == null) return;
        long last = (long) Json.num(st, "lastSeq", 0);
        long rev = (long) Json.num(events.data, "rev", 0);
        if (rev < last) {
            Main.log("the outbox numbering started over (" + rev + " < " + last + "; the main mod's files were reset?): posting from its start");
            last = 0;
            st.put("lastSeq", 0);
            save();
        }
        Poster.Names names = new Poster.Names(Json.map(events.data, "names"));
        int skipped = 0;
        for (Object o : Json.list(events.data, "events")) {
            Map<String, Object> ev = Json.map(o);
            long seq = (long) Json.num(ev, "seq", 0);
            if (seq <= last) continue;
            if (!enabled) { skipped++; last = seq; st.put("lastSeq", seq); continue; }
            if (System.currentTimeMillis() < nextTry) break;
            R r;
            try { r = handle(ev, seq, names); }
            catch (Exception e) { Main.log("event #" + seq + " failed to draw or post: " + e); r = R.FAIL; }
            if (r == R.WAIT) break;
            if (r == R.HOLD) { nextTry = System.currentTimeMillis() + 60_000L; break; }
            if (r == R.FAIL) {
                fails++;
                if (fails < MAX_FAILS) {
                    long wait = Math.min(300_000L, 15_000L << Math.min(fails - 1, 5));
                    nextTry = System.currentTimeMillis() + wait;
                    Main.log("event #" + seq + " will be tried again in " + wait / 1000 + " s (try " + fails + " of " + MAX_FAILS + ")");
                    break;
                }
                Main.log("event #" + seq + " SKIPPED after " + MAX_FAILS + " failed tries");
            }
            fails = 0;
            last = seq;
            st.put("lastSeq", seq);
            save();
        }
        if (skipped > 0) { save(); Main.log(skipped + " event(s) skipped (disabled in the config file)"); }
    }

    private R handle(Map<String, Object> ev, long seq, Poster.Names n) throws Exception {
        String kind = String.valueOf(ev.get("kind"));
        switch (kind) {
            case "unlock", "handoff" -> {
                if (hookFeed == null) return hold("feed");
                String id = Json.str(ev, "ach");
                Map<String, Object> item = Json.map(ev, "item");
                String type = Json.str(item, "type");
                boolean missing = !n.hasAch(id) || (type != null && Json.str(item, "custom") == null && !n.hasItem(type));
                if (missing && waiting(ev, "event #" + seq)) return R.WAIT;
                Poster.Theme t = theme(Json.str(ev, "theme"));
                BufferedImage img = kind.equals("unlock") ? Poster.unlock(ev, n, t) : Poster.handoff(ev, n, t);
                String text = kind.equals("unlock") ? unlockText(ev, n) : handoffText(ev, n);
                Discord.Reply r = dc.post(hookFeed, text, Poster.png(img), kind + ".png");
                if (r.ok()) {
                    if (r.id() != null) feed().add(Discord.hookId(hookFeed) + "/" + r.id());
                    Main.log("posted " + kind + " #" + seq + " to the feed (" + n.title(id) + ")");
                    return R.DONE;
                }
                return failed(r, "event #" + seq + " (" + kind + ")", "feed");
            }
            case "seasonEnd" -> {
                if (hookLegends == null) return hold("legends");
                Map<String, Object> fin = Json.map(ev, "final");
                if (missingBoardNames(fin, n) && waiting(ev, "Hall of Legends poster")) return R.WAIT;
                Poster.Theme t = theme(Json.str(fin, "theme"));
                // 3 posts; the ones already posted are remembered, so a failure halfway never posts a part twice
                int done = (long) Json.num(st, "legendsSeq", -1) == seq ? (int) Json.num(st, "legendsParts", 0) : 0;
                for (int i = done; i < 3; i++) {
                    Discord.Reply r = dc.post(hookLegends, i == 0 ? legendsText(fin) : "", Poster.png(Poster.legendsPart(fin, n, t, i)),
                        "hall-of-legends-" + (i + 1) + ".png");
                    if (!r.ok()) return failed(r, "Hall of Legends post " + (i + 1) + " of 3", "legends");
                    st.put("legendsSeq", seq);
                    st.put("legendsParts", i + 1);
                    save();
                }
                Main.log("posted the Hall of Legends (3 posts) for season " + Json.str(fin, "season"));
                return R.DONE;
            }
            case "test" -> {
                if (hookFeed == null) return hold("feed");
                Discord.Reply r = dc.post(hookFeed, "Test from " + bold(Json.str(ev, "by")) + ": the Discord add-on reads the game's outbox.", null, null);
                if (r.ok()) {
                    if (r.id() != null) feed().add(Discord.hookId(hookFeed) + "/" + r.id());
                    Main.log("posted test event #" + seq + " to the feed");
                    return R.DONE;
                }
                return failed(r, "test event #" + seq, "feed");
            }
            default -> { return R.DONE; }   // seasonStart: the new season's board is posted from the board file
        }
    }

    /** true while the event is younger than 30 minutes (names are on their way from a player's game) */
    private boolean waiting(Map<String, Object> ev, String what) {
        double ms = Json.num(ev, "ms", 0);
        if (System.currentTimeMillis() - ms < NAME_WAIT_MS) {
            once("wait" + what + ms, what + " waits for its English names (sent by a player's game; up to 30 minutes)");
            return true;
        }
        once("nowait" + what + ms, what + ": names still missing after 30 minutes; posting with plain names");
        return false;
    }

    private R hold(String hookName) {
        once("hold" + hookName + cfgStamp, "events wait: no " + hookName + " webhook in the config file yet (they post once it's added)");
        return R.HOLD;
    }

    private R failed(Discord.Reply r, String what, String hookName) {
        if (r.webhookGone() || r.status() == 403 || (r.status() == 404 && r.code() != 10008)) {
            once("gone" + hookName + cfgStamp, what + " NOT posted (" + r.why() + "): the " + hookName
                + " webhook was deleted or its URL is wrong. Events wait until the config file is fixed.");
            return R.HOLD;
        }
        Main.log(what + " NOT posted: " + r.why());
        if (r.status() >= 400 && r.status() < 500 && r.status() != 429) return R.SKIP;   // Discord refused this post (e.g. too large); retrying won't help
        return R.FAIL;
    }

    private static boolean missingBoardNames(Map<String, Object> b, Poster.Names n) {
        for (Object o : Json.list(b, "titles")) if (!n.hasAch(Json.str(Json.map(o), "id"))) return true;
        for (Object o : Json.list(b, "firsts")) if (!n.hasAch(Json.str(Json.map(o), "id"))) return true;
        return false;
    }

    // ---- message text above the picture (names in bold; nobody is pinged; tags come with RM-4) ----------------------
    static String esc(String s) { return s == null ? "?" : s.replaceAll("([\\\\*_~`|>\\[\\]])", "\\\\$1"); }

    static String bold(String s) { return "**" + esc(s) + "**"; }

    static String boldList(List<String> l) {
        List<String> b = new ArrayList<>();
        for (String s : l) b.add(bold(s));
        return String.join(", ", b);
    }

    static String unlockText(Map<String, Object> ev, Poster.Names n) {
        String who = bold(Json.str(ev, "player")), what = bold(n.title(Json.str(ev, "ach")));
        return Boolean.TRUE.equals(ev.get("first")) ? who + " is the first this season to earn " + what : who + " earned " + what;
    }

    static String handoffText(Map<String, Object> ev, Poster.Names n) {
        List<String> to = Json.strings(ev.get("to")), from = Json.strings(ev.get("from"));
        String what = bold(n.title(Json.str(ev, "ach")));
        if (!from.isEmpty()) return boldList(to) + " took " + what + " from " + boldList(from);
        return boldList(to) + (to.size() > 1 ? " now share " : " now holds ") + what;
    }

    static String legendsText(Map<String, Object> fin) {
        LinkedHashSet<String> who = new LinkedHashSet<>();
        for (Object o : Json.list(fin, "aura")) { String s = Json.str(Json.map(o), "name"); if (s != null) who.add(s); }
        for (Object o : Json.list(fin, "titles")) who.addAll(Json.strings(Json.map(o).get("holders")));
        for (Object o : Json.list(fin, "firsts")) { String s = Json.str(Json.map(o), "player"); if (s != null) who.add(s); }
        String head = "Season " + Json.str(fin, "season") + " of " + bold(Json.str(fin, "server")) + " has ended.";
        if (who.isEmpty()) return head;
        String text = head + " The legends: " + boldList(new ArrayList<>(who));
        return text.length() > 1900 ? text.substring(0, 1900) + "..." : text;
    }

    // ---- The Pantheon ------------------------------------------------------------------------------------------------
    private void doBoard() throws Exception {
        if (board == null || !enabled || hookBoard == null) return;
        Map<String, Object> b = board.data;
        long rev = (long) Json.num(b, "rev", -1);
        String key = Json.str(b, "server") + "#" + Json.str(b, "season");
        String hid = Discord.hookId(hookBoard);
        if (rev == (long) Json.num(st, "boardRev", -2) && hid.equals(Json.str(st, "boardHook"))) return;
        if (System.currentTimeMillis() < boardNextTry) return;
        Poster.Names n = events == null ? new Poster.Names(null) : new Poster.Names(Json.map(events.data, "names"));
        if (missingBoardNames(b, n)) {
            if (boardNamesMissingSince == 0) boardNamesMissingSince = System.currentTimeMillis();
            if (System.currentTimeMillis() - boardNamesMissingSince < NAME_WAIT_MS) {
                once("boardwait" + boardNamesMissingSince, "The Pantheon waits for its English names (sent by a player's game; up to 30 minutes)");
                return;
            }
            once("boardnowait" + boardNamesMissingSince, "The Pantheon: names still missing after 30 minutes; posting with plain names");
        } else boardNamesMissingSince = 0;
        Poster.Theme th = theme(Json.str(b, "theme"));
        byte[][] png = new byte[3][];
        String[] sum = new String[3];
        for (int i = 0; i < 3; i++) { png[i] = Poster.png(Poster.pantheonPart(b, n, th, i)); sum[i] = sha(png[i]); }
        List<Object> msgs = new ArrayList<>(Json.list(st, "boardMsgs")), sums = new ArrayList<>(Json.list(st, "boardSums"));
        boolean sameSeason = key.equals(Json.str(st, "boardKey")) && hid.equals(Json.str(st, "boardHook"));
        boolean complete = msgs.size() == 3 && !msgs.contains(null) && sums.size() == 3;
        if (sameSeason && complete) {
            boolean gone = false;
            // a post deleted by hand is noticed on the next board change even when its own section didn't change (test WP4)
            for (int i = 0; i < 3 && !gone; i++) {
                if (!sum[i].equals(String.valueOf(sums.get(i)))) continue;   // changed sections are edited below; an edit notices it too
                Discord.Reply r = dc.get(hookBoard, String.valueOf(msgs.get(i)));
                if (r.messageGone()) { gone = true; Main.log("The Pantheon post " + (i + 1) + " of 3 was deleted in Discord; posting all 3 again"); }
            }
            for (int i = 0; i < 3 && !gone; i++) {
                if (sum[i].equals(String.valueOf(sums.get(i)))) continue;   // this section looks the same: no edit
                Discord.Reply r = dc.edit(hookBoard, String.valueOf(msgs.get(i)), "", png[i], "the-pantheon-" + (i + 1) + ".png");
                if (r.messageGone()) { gone = true; Main.log("The Pantheon post " + (i + 1) + " of 3 was deleted in Discord; posting all 3 again"); break; }
                if (!r.ok()) { boardFailed(r); return; }
                sums.set(i, sum[i]);
                st.put("boardSums", sums);
                save();
                Main.log("The Pantheon post " + (i + 1) + " of 3 (" + Poster.SECTION[i][0] + ") updated (board rev " + rev + ")");
            }
            if (!gone) { boardDone(rev); return; }
        }
        // posting all 3 (new season, new webhook, a post deleted by hand, or an earlier try that stopped halfway): the add-on's
        // earlier Pantheon posts go first, an older season's too (owner, test WP6), so the channel holds only the current 3.
        // A webhook can delete only its own posts: after a webhook change the old ones stay and are named in the log.
        String single = Json.str(st, "boardMsg");   // the tall poster of the first 0.1.0 builds
        if (hid.equals(Json.str(st, "boardHook"))) {
            for (Object m : msgs) if (m != null) dc.delete(hookBoard, String.valueOf(m));
            if (single != null) dc.delete(hookBoard, single);
        } else if (!msgs.isEmpty() || single != null) {
            Main.log("The Pantheon moved to another webhook: its earlier posts were made by the old one and must be deleted by hand");
        }
        st.remove("boardMsg");
        List<Object> ids = new ArrayList<>(), sums2 = new ArrayList<>();
        st.put("boardMsgs", ids);
        st.put("boardSums", sums2);
        st.put("boardKey", key);
        st.put("boardHook", hid);
        for (int i = 0; i < 3; i++) {
            Discord.Reply r = dc.post(hookBoard, "", png[i], "the-pantheon-" + (i + 1) + ".png");
            if (!r.ok()) { save(); boardFailed(r); return; }
            if (r.id() == null) Main.log("The Pantheon post " + (i + 1) + " posted, but Discord sent no message id: the next change posts all 3 again");
            ids.add(r.id());
            sums2.add(sum[i]);
            save();
        }
        Main.log("The Pantheon posted (3 posts) for " + Json.str(b, "server") + " season " + Json.str(b, "season") + " (board rev " + rev + ")");
        boardDone(rev);
    }

    private void boardDone(long rev) {
        st.put("boardRev", rev);
        boardFails = 0;
        save();
    }

    private void boardFailed(Discord.Reply r) {
        boardFails++;
        long wait = Math.min(300_000L, 15_000L << Math.min(boardFails - 1, 5));
        boardNextTry = System.currentTimeMillis() + wait;
        if (boardFails == 1 || boardFails % 10 == 0) Main.log("The Pantheon NOT updated (" + r.why() + "); trying again in " + wait / 1000 + " s");
    }

    static String sha(byte[] b) throws Exception {
        StringBuilder s = new StringBuilder();
        for (byte x : java.security.MessageDigest.getInstance("SHA-1").digest(b)) s.append(String.format("%02x", x));
        return s.toString();
    }

    // ---- feed: keep the last N posts --------------------------------------------------------------------------------
    private void trimFeed() throws Exception {
        if (!enabled || hookFeed == null) return;
        List<Object> f = feed();
        String hid = Discord.hookId(hookFeed);
        int done = 0;
        boolean changed = false;
        while (f.size() > feedKeep && done < DELETES_PER_TICK) {
            String entry = String.valueOf(f.get(0));
            int slash = entry.indexOf('/');
            if (slash < 0 || !entry.substring(0, slash).equals(hid)) { f.remove(0); changed = true; continue; }   // posted by an older webhook
            Discord.Reply r = dc.delete(hookFeed, entry.substring(slash + 1));
            done++;
            if (r.ok() || r.messageGone()) { f.remove(0); changed = true; continue; }
            once("delfail" + entry, "couldn't delete an old feed post (" + r.why() + "); trying again later");
            break;
        }
        if (changed) save();
    }
}
