import jdk.jfr.consumer.*; import java.nio.file.*; import java.util.*; import java.time.*;
/** java JfrCallers.java file.jfr — callers of hot self frames, viewpoint breakdown, children of GameWindow.logic, per-minute view */
public class JfrCallers {
  static String nm(RecordedFrame f){return f.getMethod().getType().getName()+"."+f.getMethod().getName();}
  static boolean jdk(String s){return s.startsWith("java.")||s.startsWith("jdk.")||s.startsWith("sun.");}
  static void add(Map<String,Long> m,String k){m.merge(k,1L,Long::sum);}
  public static void main(String[] a) throws Exception {
    Set<String> targets=Set.of("jdk.internal.foreign.MemorySessionImpl.checkValidStateRaw","java.util.ArrayList.indexOfRange","java.lang.StringBuilder.replace","java.util.HashMap.getNode","java.lang.Thread.yield");
    Map<String,Map<String,Long>> callers=new TreeMap<>(); Map<String,Long> vp=new HashMap<>(), vpEntry=new HashMap<>(), logic=new HashMap<>(), other=new HashMap<>();
    TreeMap<Long,long[]> minute=new TreeMap<>(); long n=0; Instant t0=null;
    try (RecordingFile rf=new RecordingFile(Path.of(a[0]))) { while(rf.hasMoreEvents()){ RecordedEvent e=rf.readEvent();
      if(!e.getEventType().getName().equals("jdk.ExecutionSample")||e.getStackTrace()==null) continue;
      RecordedThread t=e.getThread("sampledThread"); if(t==null||!"MainThread".equals(t.getJavaName())) continue;
      List<RecordedFrame> fr=e.getStackTrace().getFrames(); if(fr.isEmpty()) continue; n++;
      if(t0==null) t0=e.getStartTime(); long min=Duration.between(t0,e.getStartTime()).toMinutes();
      List<String> s=new ArrayList<>(); for(RecordedFrame f:fr) s.add(nm(f));
      boolean hasVp=false, hasLua=false; for(String x:s){ if(x.startsWith("viewpoint.")) hasVp=true; if(x.startsWith("se.krka")) hasLua=true; }
      long[] m=minute.computeIfAbsent(min,k->new long[4]); m[0]++; if(hasVp) m[1]++; if(hasLua) m[2]++; if(s.contains("zombie.iso.IsoChunk.doLoadGridsquare")) m[3]++;
      String top=s.get(0);
      if(targets.contains(top)){ StringBuilder b=new StringBuilder(); for(int i=1,k=0;i<s.size()&&k<5;i++){ if(jdk(s.get(i))) continue; b.append(k==0?"":" <- ").append(s.get(i)); k++; } callers.computeIfAbsent(top,x->new HashMap<>()).merge(b.toString(),1L,Long::sum); }
      if(hasVp){ for(String x:s) if(x.startsWith("viewpoint.")){ add(vp,x); } // inclusive per method (may double count recursion)
        for(int i=s.size()-1;i>=0;i--) if(s.get(i).startsWith("viewpoint.")){ add(vpEntry, s.get(i)+"  (called from "+(i+1<s.size()?s.get(i+1):"?")+")"); break; } }
      int li=s.indexOf("zombie.GameWindow.logic"); if(li>0){ String c=s.get(li-1); if(!c.equals("zombie.gameStates.GameStateMachine.update")) add(logic,c); else { int g=s.indexOf("zombie.gameStates.IngameState.updateInternal"); if(g>0) add(logic,"IngameState.updateInternal -> "+s.get(g-1)); else add(logic,"GameStateMachine.update -> "+(li>=2?s.get(li-2):"(self)")); } }
      if(li<0 && !s.contains("zombie.GameWindow.renderInternal")){ int fi=s.indexOf("zombie.GameWindow.frameStep"); add(other, fi>0? "frameStep -> "+s.get(fi-1) : "(outside frameStep) "+s.get(Math.max(0,s.size()-3))); }
    }}
    final long N=n;
    for(var en:callers.entrySet()){ System.out.println("== callers of "+en.getKey()); en.getValue().entrySet().stream().sorted((x,y)->Long.compare(y.getValue(),x.getValue())).limit(6).forEach(x->System.out.printf("  %5.1f%%  %s%n",100.0*x.getValue()/N,x.getKey())); }
    pr("viewpoint entry points (outermost viewpoint frame)",vpEntry,N,12); pr("viewpoint methods inclusive",vp,N,20);
    pr("GameWindow.logic children (IngameState.updateInternal split)",logic,N,20); pr("not in logic/render",other,N,8);
    System.out.println("== per minute: samples, viewpoint %, Lua %, chunk-load %");
    minute.forEach((k,v)->System.out.printf("  min %2d  %5d  vp %4.1f%%  lua %4.1f%%  chunk %4.1f%%%n",k,v[0],100.0*v[1]/v[0],100.0*v[2]/v[0],100.0*v[3]/v[0]));
  }
  static void pr(String t,Map<String,Long> m,long n,int k){System.out.println("== "+t); m.entrySet().stream().sorted((x,y)->Long.compare(y.getValue(),x.getValue())).limit(k).forEach(x->System.out.printf("  %5.1f%%  %s%n",100.0*x.getValue()/n,x.getKey()));}
}
