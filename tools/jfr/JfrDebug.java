import jdk.jfr.consumer.*; import java.nio.file.*; import java.util.*;
public class JfrDebug { public static void main(String[] a) throws Exception {
  long n=0, d=0; Map<String,Long> why=new HashMap<>();
  Set<String> marks=Set.of("se.krka.kahlua.vm.KahluaThread.hasReadDataBreakpoint","se.krka.kahlua.vm.KahluaThread.hasDataBreakpoint",
    "zombie.ui.UIManager.debugBreakpoint","se.krka.kahlua.vm.KahluaThread.setLocalVarToStack","se.krka.kahlua.vm.LuaCallFrame.setLocalVarToStack",
    "se.krka.kahlua.vm.LuaCallFrame.clearLocalVarToStack");
  try (RecordingFile rf = new RecordingFile(Path.of(a[0]))) { while (rf.hasMoreEvents()) { RecordedEvent e = rf.readEvent();
    if (!e.getEventType().getName().equals("jdk.ExecutionSample") || e.getStackTrace()==null) continue;
    RecordedThread t=e.getThread("sampledThread"); if(t==null||!"MainThread".equals(t.getJavaName())) continue;
    List<RecordedFrame> fr=e.getStackTrace().getFrames(); if(fr.isEmpty()) continue; n++;
    String hit=null;
    for (int i=0;i<fr.size()&&hit==null;i++){ String x=fr.get(i).getMethod().getType().getName()+"."+fr.get(i).getMethod().getName();
      if (marks.contains(x)) hit=x;
      else if (x.startsWith("java.")||x.startsWith("zombie.core.utils.HashMap")||x.startsWith("jdk.")) continue;
      else { if (i>0 && (x.equals("se.krka.kahlua.vm.KahluaThread.luaMainloop")||x.equals("se.krka.kahlua.vm.LuaCallFrame.setup"))) hit=x+" -> "+fr.get(0).getMethod().getType().getName()+"."+fr.get(0).getMethod().getName(); break; } }
    if (hit!=null){d++; why.merge(hit,1L,Long::sum);} }}
  System.out.printf("main thread %d samples, debug-only work %.1f%%%n", n, 100.0*d/n);
  final long N=n; why.entrySet().stream().sorted((x,y)->Long.compare(y.getValue(),x.getValue())).limit(10).forEach(x->System.out.printf("  %5.1f%%  %s%n",100.0*x.getValue()/N,x.getKey()));
}}
