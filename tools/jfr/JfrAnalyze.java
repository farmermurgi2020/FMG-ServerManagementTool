import jdk.jfr.consumer.*;
import java.nio.file.*;
import java.time.*;
import java.util.*;
import java.util.stream.*;

/** Usage: java JfrAnalyze.java <file.jfr> [mainThreadName] */
public class JfrAnalyze {
    static Map<String, long[]> threads = new HashMap<>();
    static Map<String, Long> self = new HashMap<>(), incl = new HashMap<>(), getNodeCaller = new HashMap<>(),
            getNodeChain = new HashMap<>(), luaJava = new HashMap<>(), topZomboid = new HashMap<>(),
            allocSite = new HashMap<>(), allocClass = new HashMap<>(), vp = new HashMap<>(), excSite = new HashMap<>(),
            luaCallTarget = new HashMap<>();
    static long mainSamples, truncated, getNodeSamples, kahluaSamples;
    static long gcCount; static double gcPauseMs, gcMax; static List<Double> pauses = new ArrayList<>();
    static long excCount;

    static void add(Map<String, Long> m, String k, long v) { m.merge(k, v, Long::sum); }
    static String name(RecordedFrame f) {
        RecordedMethod m = f.getMethod();
        return m.getType().getName() + "." + m.getName();
    }

    public static void main(String[] a) throws Exception {
        String main = a.length > 1 ? a[1] : null;
        // pass 1: thread counts, to pick the main game thread if not given
        try (RecordingFile rf = new RecordingFile(Path.of(a[0]))) {
            while (rf.hasMoreEvents()) {
                RecordedEvent e = rf.readEvent();
                String t = e.getEventType().getName();
                if (t.equals("jdk.ExecutionSample")) {
                    RecordedThread th = e.getThread("sampledThread");
                    String tn = th == null ? "?" : th.getJavaName();
                    threads.computeIfAbsent(tn, k -> new long[1])[0]++;
                }
            }
        }
        if (main == null) main = threads.entrySet().stream().max(Comparator.comparingLong(x -> x.getValue()[0])).get().getKey();
        final String mainT = main;

        try (RecordingFile rf = new RecordingFile(Path.of(a[0]))) {
            while (rf.hasMoreEvents()) {
                RecordedEvent e = rf.readEvent();
                String t = e.getEventType().getName();
                switch (t) {
                    case "jdk.ExecutionSample" -> {
                        RecordedThread th = e.getThread("sampledThread");
                        if (th == null || !mainT.equals(th.getJavaName())) break;
                        RecordedStackTrace st = e.getStackTrace();
                        if (st == null) break;
                        mainSamples++;
                        if (st.isTruncated()) truncated++;
                        List<RecordedFrame> fr = st.getFrames();
                        if (fr.isEmpty()) break;
                        add(self, name(fr.get(0)), 1);
                        Set<String> seen = new HashSet<>();
                        boolean kah = false;
                        for (RecordedFrame f : fr) { String n = name(f); if (seen.add(n)) add(incl, n, 1); if (n.startsWith("se.krka.kahlua")) kah = true; }
                        if (kah) kahluaSamples++;
                        // first zombie.* frame from the top = the game code that is running (excluding kahlua)
                        for (RecordedFrame f : fr) { String n = name(f); if (n.startsWith("zombie.") ) { add(topZomboid, n, 1); break; } }
                        // Java called from Lua: frame just below (callee side of) the first kahlua frame
                        for (int i = 0; i < fr.size(); i++) {
                            String n = name(fr.get(i));
                            if (n.startsWith("se.krka.kahlua")) {
                                // nearest non-kahlua, non-reflection frame above it
                                for (int j = i - 1; j >= 0; j--) {
                                    String m = name(fr.get(j));
                                    if (m.startsWith("jdk.internal.reflect") || m.startsWith("java.lang.reflect") || m.startsWith("java.lang.invoke") || m.startsWith("se.krka")) continue;
                                    add(luaJava, m, 1); break;
                                }
                                if (i == 0) add(luaJava, "(Lua interpreter itself) " + n, 1);
                                break;
                            }
                        }
                        if (name(fr.get(0)).equals("java.util.HashMap.getNode")) {
                            getNodeSamples++;
                            String c1 = null, chain = null;
                            for (int i = 1; i < fr.size(); i++) {
                                String n = name(fr.get(i));
                                if (n.startsWith("java.") || n.startsWith("jdk.") || n.startsWith("sun.")) continue;
                                c1 = n;
                                StringBuilder sb = new StringBuilder(n);
                                for (int j = i + 1, k = 0; j < fr.size() && k < 4; j++) {
                                    String m = name(fr.get(j));
                                    if (m.startsWith("java.") || m.startsWith("jdk.")) continue;
                                    sb.append("  <- ").append(m); k++;
                                }
                                chain = sb.toString();
                                break;
                            }
                            add(getNodeCaller, c1 == null ? "(only java.*)" : c1, 1);
                            add(getNodeChain, chain == null ? "(only java.*)" : chain, 1);
                        }
                    }
                    case "jdk.GarbageCollection" -> {
                        gcCount++; double ms = e.getDouble("sumOfPauses") / 1e6;
                        try { ms = ((Duration) e.getValue("sumOfPauses")).toNanos() / 1e6; } catch (Exception ex) {}
                        gcPauseMs += ms; gcMax = Math.max(gcMax, ms); pauses.add(ms);
                    }
                    case "jdk.ObjectAllocationSample" -> {
                        long w = e.getLong("weight");
                        RecordedClass c = e.getClass("objectClass");
                        add(allocClass, c == null ? "?" : c.getName(), w);
                        RecordedStackTrace st = e.getStackTrace();
                        if (st != null) for (RecordedFrame f : st.getFrames()) {
                            String n = name(f);
                            if (n.startsWith("java.") || n.startsWith("jdk.") || n.startsWith("sun.")) continue;
                            add(allocSite, n, w); break;
                        }
                    }
                    case "jdk.JavaExceptionThrow", "jdk.JavaErrorThrow" -> {
                        excCount++;
                        RecordedClass c = e.getClass("thrownClass");
                        RecordedStackTrace st = e.getStackTrace();
                        String site = "?";
                        if (st != null) for (RecordedFrame f : st.getFrames()) {
                            String n = name(f);
                            if (n.startsWith("java.") || n.startsWith("jdk.")) continue;
                            site = n; break;
                        }
                        add(excSite, (c == null ? "?" : c.getName()) + " @ " + site, 1);
                    }
                    default -> {
                        if (t.startsWith("Viewpoint")) {
                            StringBuilder k = new StringBuilder(t);
                            for (var f : e.getFields()) if (f.getTypeName().equals("java.lang.String")) k.append(" ").append(f.getName()).append("=").append(e.getString(f.getName()));
                            add(vp, k.toString(), 1);
                        }
                    }
                }
            }
        }
        System.out.println("== file " + a[0]);
        System.out.println("== threads by execution samples (top 12)");
        threads.entrySet().stream().sorted((x, y) -> Long.compare(y.getValue()[0], x.getValue()[0])).limit(12)
                .forEach(x -> System.out.printf("%8d  %s%n", x.getValue()[0], x.getKey()));
        System.out.printf("== main thread '%s': %d samples, %d truncated stacks, Kahlua on stack %.1f%%, HashMap.getNode self %.1f%%%n",
                mainT, mainSamples, truncated, 100.0 * kahluaSamples / mainSamples, 100.0 * getNodeSamples / mainSamples);
        top("self (top frame), main thread", self, mainSamples, 30);
        top("inclusive, main thread, zombie.* / kahlua methods", filter(incl, k -> k.startsWith("zombie.") || k.startsWith("se.krka")), mainSamples, 60);
        top("first zombie.* frame from top, main thread", topZomboid, mainSamples, 30);
        top("Java methods called from Lua (main thread)", luaJava, mainSamples, 30);
        top("HashMap.getNode: first non-java caller", getNodeCaller, getNodeSamples, 25);
        top("HashMap.getNode: caller chains", getNodeChain, getNodeSamples, 25);
        System.out.printf("== GC: %d collections, pauses total %.0f ms, longest %.0f ms, over 100 ms: %d%n", gcCount, gcPauseMs, gcMax,
                pauses.stream().filter(p -> p > 100).count());
        long allocTot = allocSite.values().stream().mapToLong(Long::longValue).sum();
        System.out.printf("== allocation (sampled weight) total %.1f GB%n", allocTot / 1e9);
        top("allocation by site (bytes)", allocSite, allocTot, 20);
        top("allocation by class (bytes)", allocClass, allocTot, 12);
        top("exceptions thrown (" + excCount + ")", excSite, excCount, 15);
        top("Viewpoint events", vp, vp.values().stream().mapToLong(Long::longValue).sum(), 10);
    }
    static Map<String, Long> filter(Map<String, Long> m, java.util.function.Predicate<String> p) {
        return m.entrySet().stream().filter(x -> p.test(x.getKey())).collect(Collectors.toMap(Map.Entry::getKey, Map.Entry::getValue));
    }
    static void top(String title, Map<String, Long> m, long total, int n) {
        System.out.println("== " + title);
        m.entrySet().stream().sorted((x, y) -> Long.compare(y.getValue(), x.getValue())).limit(n)
                .forEach(x -> System.out.printf("%6.1f%%  %12d  %s%n", 100.0 * x.getValue() / Math.max(1, total), x.getValue(), x.getKey()));
    }
}
