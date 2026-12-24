import jdk.jfr.consumer.*; import java.nio.file.*; import java.util.*; import java.time.*;
/** java JfrLuaEntry.java file.jfr <fromMin> <toMin> [entryMethodSuffix to expand] — for main-thread samples running Lua in those minutes:
 *  the game (Java) method that entered Lua (the frame just below the outermost Kahlua frame), plus the
 *  Java method Lua itself was calling at the sample (first non-Kahlua frame above the innermost Kahlua frame). */
public class JfrLuaEntry {
  static String nm(RecordedFrame f){return f.getMethod().getType().getName()+"."+f.getMethod().getName();}
  static boolean kahlua(String s){return s.startsWith("se.krka.")||s.startsWith("zombie.Lua.LuaEventManager")||s.startsWith("zombie.Lua.Event")||s.startsWith("viewpoint.")||s.startsWith("jdk.internal.reflect")||s.startsWith("java.lang.invoke")||s.contains("$$Lambda")||s.contains("LambdaForm");}
  public static void main(String[] a) throws Exception {
    long from=Long.parseLong(a[1]), to=Long.parseLong(a[2]); Map<String,Long> entry=new HashMap<>(), callee=new HashMap<>(); long n=0, lua=0; Instant t0=null;
    try (RecordingFile rf=new RecordingFile(Path.of(a[0]))) { while(rf.hasMoreEvents()){ RecordedEvent e=rf.readEvent();
      if(!e.getEventType().getName().equals("jdk.ExecutionSample")||e.getStackTrace()==null) continue;
      RecordedThread t=e.getThread("sampledThread"); if(t==null||!"MainThread".equals(t.getJavaName())) continue;
      if(t0==null) t0=e.getStartTime(); long min=Duration.between(t0,e.getStartTime()).toMinutes(); if(min<from||min>to) continue;
      List<RecordedFrame> fr=e.getStackTrace().getFrames(); if(fr.isEmpty()) continue; n++;
      List<String> s=new ArrayList<>(); for(RecordedFrame f:fr) s.add(nm(f));
      int outer=-1, inner=-1; for(int i=0;i<s.size();i++) if(s.get(i).startsWith("se.krka.kahlua.vm.KahluaThread")){ if(inner<0) inner=i; outer=i; }
      if(outer<0) continue; lua++;
      String ent="?"; for(int i=outer+1;i<s.size();i++) if(!kahlua(s.get(i))){ ent=s.get(i); break; }
      int ei=s.indexOf(ent); String via=(ei>0?s.get(ei-1):"");
      if(a.length>3 && ent.endsWith(a[3])) { StringBuilder b=new StringBuilder(); for(int i=ei-1,k=0;i>outer && k<4;i--){ if(kahlua(s.get(i))) continue; b.append(" -> ").append(s.get(i)); k++; } ent=ent+"  via "+via+b; }
      entry.merge(ent,1L,Long::sum);
      String cal="(Lua itself)"; for(int i=inner-1;i>=0;i--){ String x=s.get(i); if(!kahlua(x)){ cal=x; break; } }
      callee.merge(cal,1L,Long::sum);
    }}
    System.out.printf("minutes %d-%d: %d main-thread samples, %d with Lua (%.1f%%)%n",from,to,n,lua,100.0*lua/n);
    pr("game method that entered Lua",entry,n,25); pr("Java that Lua was calling at the sample (innermost)",callee,n,25);
  }
  static void pr(String t,Map<String,Long> m,long n,int k){System.out.println("== "+t); m.entrySet().stream().sorted((x,y)->Long.compare(y.getValue(),x.getValue())).limit(k).forEach(x->System.out.printf("  %5.1f%%  %s%n",100.0*x.getValue()/n,x.getKey()));}
}
