import jdk.jfr.consumer.*;
import java.nio.file.*;
import java.util.*;

/** Usage: java JfrSplit.java <file.jfr> — main-thread breakdown by phase, debug-mode share, Java mods, HashMap.clear chains, GC timeline */
public class JfrSplit {
    static Map<String, Long> phase = new LinkedHashMap<>(), mods = new HashMap<>(), clearChain = new HashMap<>(),
            loadGs = new HashMap<>(), trigSite = new HashMap<>(), gcBig = new LinkedHashMap<>();
    static long n, debug;
    static void add(Map<String, Long> m, String k, long v) { m.merge(k, v, Long::sum); }
    static String nm(RecordedFrame f) { return f.getMethod().getType().getName() + "." + f.getMethod().getName(); }
    static boolean jdk(String s) { return s.startsWith("java.") || s.startsWith("jdk.") || s.startsWith("sun."); }

    public static void main(String[] a) throws Exception {
        try (RecordingFile rf = new RecordingFile(Path.of(a[0]))) {
            while (rf.hasMoreEvents()) {
                RecordedEvent e = rf.readEvent();
                String t = e.getEventType().getName();
                if (t.equals("jdk.GarbageCollection")) {
                    double ms = e.getDuration("sumOfPauses").toNanos() / 1e6;
                    if (ms > 50) gcBig.put(e.getStartTime() + " " + e.getString("name") + " cause=" + e.getString("cause"), (long) ms);
                    continue;
                }
                if (!t.equals("jdk.ExecutionSample")) continue;
                RecordedThread th = e.getThread("sampledThread");
                if (th == null || !"MainThread".equals(th.getJavaName()) || e.getStackTrace() == null) continue;
                List<RecordedFrame> fr = e.getStackTrace().getFrames();
                if (fr.isEmpty()) continue;
                n++;
                List<String> s = new ArrayList<>(fr.size());
                for (RecordedFrame f : fr) s.add(nm(f));
                // debug-mode work: breakpoint lookups
                boolean dbg = s.contains("se.krka.kahlua.vm.KahluaThread.hasReadDataBreakpoint") || s.contains("se.krka.kahlua.vm.KahluaThread.hasDataBreakpoint")
                        || s.contains("zombie.ui.UIManager.debugBreakpoint");
                if (!dbg && jdk(s.get(0))) { for (String x : s) { if (jdk(x)) continue; dbg = x.equals("se.krka.kahlua.vm.KahluaThread.luaMainloop"); break; } }
                if (dbg) debug++;
                // phase: outermost recognisable activity (scan from bottom)
                String p = "other";
                if (s.contains("zombie.iso.IsoChunk.doLoadGridsquare")) p = "chunk load (IsoChunk.doLoadGridsquare)";
                else if (s.contains("zombie.gameStates.IngameState.onTick")) p = "OnTick event (IngameState.onTick)";
                else if (s.contains("zombie.ui.UIManager.render")) p = "UI render";
                else if (s.contains("zombie.ui.UIManager.update")) p = "UI update";
                else if (s.contains("zombie.iso.IsoWorld.render")) p = "world render";
                else if (s.contains("zombie.characters.IsoZombie.update") || s.contains("zombie.characters.IsoZombie.updateInternal")) p = "zombie update";
                else if (s.contains("zombie.iso.IsoWorld.update")) p = "world update (other)";
                else if (s.contains("zombie.GameWindow.renderInternal")) p = "render (other)";
                else if (s.contains("zombie.GameWindow.logic")) p = "logic (other)";
                boolean lua = false; for (String x : s) if (x.startsWith("se.krka.kahlua")) { lua = true; break; }
                add(phase, p + (lua ? " | Lua" : " | Java"), 1);
                if (p.startsWith("chunk load")) {
                    int i = s.indexOf("zombie.iso.IsoChunk.doLoadGridsquare");
                    String child = i > 0 ? s.get(i - 1) : "(self)";
                    add(loadGs, child + (lua ? " [Lua]" : ""), 1);
                }
                // Java mod code on the stack (non-game packages)
                Set<String> seen = new HashSet<>();
                for (String x : s) {
                    if (jdk(x) || x.startsWith("zombie.") || x.startsWith("se.krka") || x.startsWith("org.lwjgl") || x.startsWith("com.")) continue;
                    String pkg = x.contains(".") ? x.substring(0, x.indexOf('.')) : x;
                    if (seen.add(pkg)) add(mods, pkg, 1);
                }
                // who reaches zombie.core.utils.HashMap.clear
                int c = s.indexOf("zombie.core.utils.HashMap.clear");
                if (c >= 0) {
                    StringBuilder b = new StringBuilder();
                    for (int j = c + 1, k = 0; j < s.size() && k < 6; j++) { String x = s.get(j); if (jdk(x) || x.startsWith("se.krka")) continue; b.append(" <- ").append(x); k++; }
                    add(clearChain, b.toString(), 1);
                }
                int tr = s.indexOf("zombie.Lua.LuaEventManager.triggerEvent");
                if (tr >= 0) { for (int j = tr + 1; j < s.size(); j++) { String x = s.get(j); if (x.startsWith("zombie.Lua.") ) continue; add(trigSite, x, 1); break; } }
            }
        }
        System.out.printf("main-thread samples %d; debug-mode breakpoint lookups %.1f%%%n", n, 100.0 * debug / n);
        top("phase | Lua or Java on stack", phase, n, 40);
        top("inside doLoadGridsquare: direct child", loadGs, n, 15);
        top("Lua events: Java site that fired them", trigSite, n, 15);
        top("Java mods on the stack (inclusive)", mods, n, 15);
        top("zombie.core.utils.HashMap.clear callers", clearChain, n, 10);
        System.out.println("== GC pauses over 50 ms"); gcBig.forEach((k, v) -> System.out.println("  " + v + " ms  " + k));
    }
    static void top(String title, Map<String, Long> m, long tot, int k) {
        System.out.println("== " + title);
        m.entrySet().stream().sorted((x, y) -> Long.compare(y.getValue(), x.getValue())).limit(k)
                .forEach(x -> System.out.printf("%6.1f%%  %8d  %s%n", 100.0 * x.getValue() / tot, x.getValue(), x.getKey()));
    }
}
