import jdk.jfr.consumer.*; import java.nio.file.*; import java.util.*; import java.time.*;
/** java JfrWindow.java file.jfr fromMin toMin — exclusive main-thread split for a time window */
public class JfrWindow {
  public static void main(String[] a) throws Exception {
    long from=Long.parseLong(a[1]), to=Long.parseLong(a[2]); Map<String,Long> cat=new LinkedHashMap<>(), tex=new HashMap<>(); long n=0; Instant t0=null;
    try (RecordingFile rf=new RecordingFile(Path.of(a[0]))) { while(rf.hasMoreEvents()){ RecordedEvent e=rf.readEvent();
      if(!e.getEventType().getName().equals("jdk.ExecutionSample")||e.getStackTrace()==null) continue;
      RecordedThread t=e.getThread("sampledThread"); if(t==null||!"MainThread".equals(t.getJavaName())) continue;
      if(t0==null) t0=e.getStartTime(); long m=Duration.between(t0,e.getStartTime()).toMinutes(); if(m<from||m>to) continue;
      List<String> s=new ArrayList<>(); for(RecordedFrame f:e.getStackTrace().getFrames()) s.add(f.getMethod().getType().getName()+"."+f.getMethod().getName());
      if(s.isEmpty()) continue; n++;
      boolean lua=false,vp=false; for(String x:s){ if(x.startsWith("se.krka")) lua=true; if(x.startsWith("viewpoint.")) vp=true; }
      String c;
      if(s.contains("zombie.core.textures.ImageData.generateMipMaps")||s.contains("zombie.core.textures.TextureID.limitMaxSize")||s.contains("zombie.core.textures.ImageData.performPreMultipliedAlpha")) {
        c="textures: CPU mipmaps / downscale"; for(int i=0;i<s.size();i++) if(s.get(i).equals("zombie.core.textures.TextureID.limitMaxSize")){ StringBuilder b=new StringBuilder(); for(int j=i+1;j<Math.min(s.size(),i+7);j++) b.append(" <- ").append(s.get(j)); tex.merge(b.toString(),1L,Long::sum); break; } }
      else if(s.contains("viewpoint.FixHooks.tableGet")) c="Viewpoint: hook on every Lua table read";
      else if(vp) c="Viewpoint: other (frame cap, world render, tick)";
      else if(s.contains("zombie.iso.IsoChunk.doLoadGridsquare")) c=lua?"chunk load: mod Lua (LoadGridsquare)":"chunk load: game";
      else if(s.contains("zombie.gameStates.IngameState.onTick")) c="Lua OnTick handlers";
      else if(s.contains("zombie.characters.IsoZombie.updateInternal")) c=lua?"zombie update: mod Lua":"zombie update: game";
      else if(s.contains("zombie.ui.UIManager.render")||s.contains("zombie.ui.UIManager.update")) c=lua?"UI: mod/vanilla Lua":"UI: game";
      else if(s.contains("zombie.fileSystem.FileSystemImpl.updateAsyncTransactions")) c="file loading callbacks (non-texture)";
      else if(s.contains("zombie.iso.IsoWorld.render")||s.contains("zombie.GameWindow.renderInternal")) c="world/scene render (game)";
      else if(s.contains("zombie.iso.IsoWorld.update")) c=lua?"world update: Lua events":"world update: game";
      else if(s.contains("java.lang.Thread.yield")) c="idle (yield to render thread)";
      else c=lua?"other Lua":"other game Java";
      cat.merge(c,1L,Long::sum); }}
    final long N=n; System.out.println("in-game window minutes "+from+"-"+to+": "+n+" main-thread samples");
    cat.entrySet().stream().sorted((x,y)->Long.compare(y.getValue(),x.getValue())).forEach(x->System.out.printf("  %5.1f%%  %s%n",100.0*x.getValue()/N,x.getKey()));
    System.out.println("== what asks for texture downscale"); tex.entrySet().stream().sorted((x,y)->Long.compare(y.getValue(),x.getValue())).limit(4).forEach(x->System.out.printf("  %5.1f%%%s%n",100.0*x.getValue()/N,x.getKey()));
  }
}
