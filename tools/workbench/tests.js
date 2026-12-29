// FMG Workbench, Tests Pending tab. SHARED COPY from the pz-b42-modding skill (scripts/workbench/tests.js): edit it there, then
// run scripts/workbench/setup.js on each mod. (Started in FMG-RNGesus as tools/testboard.js, 2026-11-25.)
// Shows the open tests from docs/TEST-PLAN.md live and records results.
// What counts as open: in each "## " section, the test tables (header row starting "| ID |") that come after the
// section's last "Result"/"Results" line. A section with no such line is open in full. A "- Progress ..." line closes
// only the tests it names (e.g. "VL1–VL4, UI2 pass"), for a batch done in parts.
// Results are saved to docs/test-results.json (git-ignored). When the owner says the tests are updated, Claude copies
// them into TEST-PLAN.md's Result lines, adds the batch to docs/test-history.json and clears the entries it copied.
// Screenshots (owner, 2026-12-27): paste (Ctrl+V), drop or choose pictures per test and per batch note. Files go to
// docs/test-shots/ (git-ignored); their paths are kept on the same entry as "shots": ["docs/test-shots/x.png", ...].
// Three tabs (owner, 2026-12-29): Single player, Local hosted, Dedicated. A section says where it belongs with a line "Where: single",
// "Where: hosted" or "Where: dedicated"; without one the first place its heading names counts, else single player.
// Who does a test: an optional "Who" column with Claude, Together or You (none = You; a section "... by Claude" = Claude). Together = the owner
// marks it as always, Claude's part is kept beside it: "claude": { status, note, at } on the same entry (pz-hosted-test's run.js writes it).
// "=CL1" in the Steps column stands for the steps of the newest CL1 further up; text after it is added, an empty Expected is filled in too.
// Loaded fresh on every request by tools/workbench.js.
const fs = require("fs");
const path = require("path");

const ROOT = path.join(__dirname, "..", "..");
const PLAN = path.join(ROOT, "docs", "TEST-PLAN.md");
const RESULTS = path.join(ROOT, "docs", "test-results.json");
const SHOTS = path.join(ROOT, "docs", "test-shots");
const SHOT_TYPES = { "image/png": "png", "image/jpeg": "jpg", "image/webp": "webp", "image/gif": "gif" };
const log = (...a) => console.log("[workbench tests]", ...a);

function readResults() {
  try { return JSON.parse(fs.readFileSync(RESULTS, "utf8")); } catch { return { tests: {}, sections: {} }; }
}
function writeResults(r) {
  r.tests = r.tests || {}; r.sections = r.sections || {};
  fs.writeFileSync(RESULTS, JSON.stringify(r, null, 2) + "\n");
}

const cells = (line) => line.trim().replace(/^\|/, "").replace(/\|$/, "").split("|").map((c) => c.trim());
const isResultLine = (l) => /^\s*-?\s*\**Results?\b/i.test(l) || /\bclosed\.?\**\s*$/i.test(l);

const WHERE = { single: /single ?player/i, hosted: /\bhost(ed)?\b/i, dedicated: /dedicated|thunderdome|(two|second|another|other) players?/i };
function whereOf(title) {
  let best = "single", at = Infinity;
  for (const k in WHERE) { const m = WHERE[k].exec(title); if (m && m.index < at) { best = k; at = m.index; } }
  return best;
}
const whoOf = (c) => /^claude/i.test(c) ? "claude" : /^(together|both)/i.test(c) ? "both" : "you";

function parsePlan() {
  const lines = fs.readFileSync(PLAN, "utf8").split(/\r?\n/);
  const sections = [];
  let sec = null;
  const known = {};   // the newest row of each ID so far, for "=CL1"
  for (let i = 0; i < lines.length; i++) {
    const l = lines[i];
    const h = l.match(/^##\s+(.*)/);
    if (h) { sec = { title: h[1].trim(), line: i + 1, intro: [], tables: [], lastResult: -1 }; sections.push(sec); continue; }
    if (!sec) continue;
    const w = /^\**Where:?\**:?\s*\**(single|hosted|dedicated)/i.exec(l);
    if (w) { sec.where = w[1].toLowerCase(); continue; }
    if (/^\s*-\s*\**Progress\b/i.test(l)) { sec.progress = (sec.progress || "") + " " + l; continue; }
    if (isResultLine(l)) { sec.lastResult = sec.tables.length; sec.resultText = l.trim(); continue; }
    if (/^\|/.test(l) && /^\|\s*:?-{3}/.test(lines[i + 1] || "")) {
      const head = cells(l);
      if (!/^id$/i.test(head[0])) continue;
      const whoAt = head.findIndex((h) => /^who$/i.test(h)) - 1;   // counted without the ID column
      if (whoAt >= 0) head.splice(whoAt + 1, 1);
      const expAt = head.findIndex((h) => /^expected/i.test(h)) - 1;
      const rows = [];
      let j = i + 2;
      for (; j < lines.length && /^\|/.test(lines[j]); j++) {
        const c = cells(lines[j]);
        const cols = c.slice(1);
        const who = whoAt >= 0 ? whoOf(cols.splice(whoAt, 1)[0] || "") : /\bby Claude\b/i.test(sec.title) ? "claude" : "you";
        const ref = /^=([A-Z]+\d+[a-z]?)\b[.:]?\s*(.*)$/.exec(cols[0] || "");
        if (ref) {
          const k = known[ref[1]];
          cols[0] = k ? `**${ref[1]}** (${k.from}): ${k.steps}${ref[2] ? " **" + ref[2] + "**" : ""}` : `!! the plan has no test ${ref[1]} above this one`;
          if (k && expAt >= 0 && !cols[expAt]) cols[expAt] = k.expected;
        } else known[c[0]] = { steps: cols[0] || "", expected: (expAt >= 0 ? cols[expAt] : cols[1]) || "", from: sec.title.split(/[:(]/)[0].trim() };
        rows.push({ id: c[0], cols, who, line: j + 1 });
      }
      sec.tables.push({ head: head.slice(1), rows, intro: sec.pendingIntro || "" });
      sec.pendingIntro = "";
      i = j - 1;
      continue;
    }
    if (l.trim() && !/^#/.test(l)) {
      if (!sec.tables.length) sec.intro.push(l.trim());
      else sec.pendingIntro = l.trim();   // e.g. "Round 2 retests:" above the next table
    }
  }
  return sections.filter((s) => s.tables.length).map((s) => {
    const seen = {}, done = progressIds(s.progress || "");
    const tables = s.tables.map((t, ti) => ({
      head: t.head, intro: t.intro,
      open: ti >= s.lastResult,
      rows: t.rows.map((r) => {
        seen[r.id] = (seen[r.id] || 0) + 1;
        return { ...r, done: done.has(r.id), key: `${s.title} :: ${r.id}${seen[r.id] > 1 ? " #" + seen[r.id] : ""}` };
      }),
    }));
    // a section whose open tables are all done (Progress names every ID) is closed too (owner, 2026-12-20: Things in
    // the Dark Batch 2 stayed on the board with no tests left in it)
    return { title: s.title, line: s.line, where: s.where || whereOf(s.title), intro: s.intro.join(" "),
      open: tables.some((t) => t.open && t.rows.some((r) => !r.done)), tables };
  });
}

// IDs named in Progress lines; "VL1–VL4" (en dash or hyphen) expands to VL1, VL2, VL3, VL4.
// Only clauses that say "pass" count (owner, 2026-12-16): "Singleplayer done; EL5 on the dedicated server" named EL5 as
// still open, and the board took it as done, so the Electrical section showed with no tests in it.
function progressIds(text) {
  const ids = new Set();
  for (const clause of text.split(/[.;](?:\s|$)/)) {
    if (!/\bpass(ed)?\b/i.test(clause)) continue;
    for (const m of clause.matchAll(/\b([A-Z]+)(\d+)([a-z]?)(?:\s*[–-]\s*(?:[A-Z]+)?(\d+))?\b/g)) {
      if (m[4] && !m[3]) for (let n = +m[2]; n <= +m[4]; n++) ids.add(m[1] + n);
      else ids.add(m[1] + m[2] + m[3]);
    }
  }
  return ids;
}

function body(req, max = 1e6) {
  return new Promise((ok, bad) => {
    let d = "";
    req.on("data", (c) => { d += c; if (d.length > max) { req.destroy(); bad(new Error("too large")); } });
    req.on("end", () => { try { ok(JSON.parse(d || "{}")); } catch (e) { bad(e); } });
  });
}
const send = (res, code, type, data) => { res.writeHead(code, { "Content-Type": type, "Cache-Control": "no-store" }); res.end(data); };

async function handle(req, res) {
  try {
    if (req.method === "GET" && (req.url === "/tests/" || req.url === "/tests")) return send(res, 200, "text/html; charset=utf-8", PAGE);
    if (req.method === "GET" && req.url === "/api/plan") {
      const mtime = fs.statSync(PLAN).mtimeMs;
      return send(res, 200, "application/json", JSON.stringify({ mtime, sections: parsePlan(), results: readResults() }));
    }
    if (req.method === "POST" && req.url === "/api/result") {
      const { key, status, note, kind } = await body(req);
      if (typeof key !== "string" || key.length > 300) return send(res, 400, "text/plain", "bad key");
      const r = readResults();
      const bucket = kind === "section" ? (r.sections = r.sections || {}) : (r.tests = r.tests || {});
      const s = ["pass", "fail", "skip", ""].includes(status) ? status : "";
      const n = typeof note === "string" ? note : "";   // no length cap (owner, 2026-11-22: a 4000 cap cut a note); body() still caps a request at 1 MB
      const shots = (bucket[key] || {}).shots || [], claude = (bucket[key] || {}).claude;
      if (!s && !n.trim() && !shots.length && !claude) delete bucket[key];
      else bucket[key] = { status: s, note: n, at: new Date().toISOString(), ...(shots.length ? { shots } : {}), ...(claude ? { claude } : {}) };
      writeResults(r);
      log(kind === "section" ? "section note" : (s || "note"), "-", key);
      return send(res, 200, "application/json", "{}");
    }
    if (req.method === "POST" && req.url === "/api/shot") {   // add one picture: { key, kind, data: "data:image/png;base64,..." }
      const { key, kind, data } = await body(req, 40e6);
      const m = /^data:(image\/[a-z]+);base64,/.exec(typeof data === "string" ? data.slice(0, 60) : "");
      const ext = m && SHOT_TYPES[m[1]];
      if (typeof key !== "string" || !key || key.length > 300 || !ext) return send(res, 400, "text/plain", "not a png, jpg, webp or gif picture");
      fs.mkdirSync(SHOTS, { recursive: true });
      const id = (kind === "section" ? "batch-" + key : key.split(" :: ").pop()).replace(/[^A-Za-z0-9]+/g, "-").replace(/^-|-$/g, "").slice(0, 40) || "shot";
      const stamp = new Date().toISOString().replace(/[-:]/g, "").replace("T", "-").replace(/\.(\d+)Z$/, "-$1");
      let file = `${id}_${stamp}.${ext}`;
      for (let n = 2; fs.existsSync(path.join(SHOTS, file)); n++) file = `${id}_${stamp}_${n}.${ext}`;
      fs.writeFileSync(path.join(SHOTS, file), Buffer.from(data.slice(m[0].length), "base64"));
      const r = readResults();
      const bucket = kind === "section" ? (r.sections = r.sections || {}) : (r.tests = r.tests || {});
      const e = bucket[key] = bucket[key] || { status: "", note: "" };
      e.shots = [...(e.shots || []), "docs/test-shots/" + file]; e.at = new Date().toISOString();
      writeResults(r);
      log("screenshot -", file);
      return send(res, 200, "application/json", JSON.stringify({ shots: e.shots }));
    }
    if (req.method === "POST" && req.url === "/api/shot-remove") {   // { key, kind, shot }: only a picture listed on that entry
      const { key, kind, shot } = await body(req);
      const r = readResults();
      const bucket = (kind === "section" ? r.sections : r.tests) || {}, e = bucket[key];
      if (!e || !(e.shots || []).includes(shot)) return send(res, 404, "text/plain", "no such picture");
      e.shots = e.shots.filter((x) => x !== shot);
      const left = e.shots;
      if (!left.length) { delete e.shots; if (!e.status && !(e.note || "").trim() && !e.claude) delete bucket[key]; }
      writeResults(r);
      try { fs.unlinkSync(path.join(SHOTS, path.basename(shot))); } catch {}
      log("screenshot removed -", path.basename(shot));
      return send(res, 200, "application/json", JSON.stringify({ shots: left }));
    }
    if (req.method === "GET" && req.url.startsWith("/test-shots/")) {
      const file = path.basename(decodeURIComponent(req.url.split("?")[0]));
      const type = Object.keys(SHOT_TYPES).find((t) => file.endsWith("." + SHOT_TYPES[t]));
      if (!type || !fs.existsSync(path.join(SHOTS, file))) return send(res, 404, "text/plain", "not found");
      return send(res, 200, type, fs.readFileSync(path.join(SHOTS, file)));
    }
    return false;   // not a tests route
  } catch (e) {
    log("error:", e.message);
    send(res, 500, "text/plain", e.message);
  }
}

const PAGE = `<!doctype html><html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>Tests Pending</title>
<style>
:root{--bg:#f6f6f4;--card:#fff;--ink:#1d1f22;--mute:#6a6f76;--line:#dcdcd8;--pass:#1f8a4c;--fail:#c53a32;--skip:#8a6d1f;--acc:#3d5afe}
@media (prefers-color-scheme:dark){:root{--bg:#16181b;--card:#1f2226;--ink:#e6e6e3;--mute:#9aa0a7;--line:#33373d;--pass:#4cc57e;--fail:#ff7468;--skip:#d9b55a;--acc:#8c9eff}}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--ink);font:14px/1.45 "Segoe UI",system-ui,sans-serif}
header{position:sticky;top:0;z-index:2;background:var(--bg);border-bottom:1px solid var(--line);padding:10px 16px;display:flex;flex-wrap:wrap;gap:12px;align-items:center}
h1{font-size:16px;margin:0}.stat{color:var(--mute)}.stat b{color:var(--ink)}label{color:var(--mute);cursor:pointer}
main{padding:12px 16px 60px;max-width:1500px;margin:0 auto}
section{background:var(--card);border:1px solid var(--line);border-radius:8px;margin:0 0 16px;padding:12px 14px}
h2{font-size:15px;margin:0 0 4px}.intro{color:var(--mute);margin:0 0 8px;font-size:13px}.closed{opacity:.6}
table{width:100%;border-collapse:collapse;font-size:13px}th,td{text-align:left;vertical-align:top;padding:6px;border-top:1px solid var(--line)}
th{color:var(--mute);font-weight:600}td.id{font-weight:700;white-space:nowrap}
td.res{width:300px}.btns{display:flex;gap:4px;margin-bottom:4px}
button{font:inherit;font-size:12px;padding:3px 9px;border:1px solid var(--line);background:transparent;color:var(--ink);border-radius:5px;cursor:pointer}
button.on.pass{background:var(--pass);border-color:var(--pass);color:#fff}button.on.fail{background:var(--fail);border-color:var(--fail);color:#fff}button.on.skip{background:var(--skip);border-color:var(--skip);color:#fff}
textarea{width:100%;min-height:34px;resize:vertical;font:inherit;font-size:12px;padding:4px 6px;border:1px solid var(--line);border-radius:5px;background:var(--bg);color:var(--ink)}
tr.pass td.id{color:var(--pass)}tr.fail td.id{color:var(--fail)}tr.skip td.id{color:var(--skip)}
code{font:12px Consolas,monospace;background:var(--bg);padding:0 3px;border-radius:3px}.round{font-weight:600;margin:10px 0 4px}
.shots{display:flex;flex-wrap:wrap;gap:5px;align-items:center;margin-top:4px}.shot{position:relative;line-height:0}.shot img{height:58px;max-width:130px;object-fit:cover;border:1px solid var(--line);border-radius:4px}
.shot button{position:absolute;top:-6px;right:-6px;width:19px;height:19px;padding:0;line-height:16px;border-radius:50%;background:var(--card)}.add{color:var(--mute);font-size:12px;border:1px dashed var(--line);border-radius:5px;padding:3px 8px}.add:hover{color:var(--ink)}
.zone.over{outline:2px dashed var(--acc);outline-offset:-2px}
.tabs{display:flex;flex-wrap:wrap;gap:4px}.tabs button{font-size:13px;padding:5px 12px}.tabs button.on{border-color:var(--acc);color:var(--acc);font-weight:600}.tabs i{font-style:normal;color:var(--mute);margin-left:6px;font-weight:400}
.who{display:block;margin-top:3px;font-size:11px;font-weight:600;color:var(--mute)}.who.both{color:var(--acc)}.who.you{color:var(--ink)}
.cl{font-size:12px;border-left:3px solid var(--line);padding:1px 0 1px 7px;margin-bottom:5px;color:var(--mute)}.cl.pass{border-color:var(--pass)}.cl.fail{border-color:var(--fail)}.cl.skip{border-color:var(--skip)}
.hint{color:var(--mute);margin:0 0 12px}
.secnote{margin-top:8px}.secnote span{color:var(--mute);font-size:12px}#saved{color:var(--pass);font-size:12px;min-width:60px}
@media (max-width:800px){table,tbody,tr,td{display:block}thead{display:none}td.res{width:auto}tr{border-top:1px solid var(--line);padding:4px 0}td{border:0;padding:2px 0}}
</style></head><body>
<header><h1 id="tbh">Tests Pending</h1><div class="tabs" id="where"></div><div class="tabs" id="who"></div><span class="stat" id="stat"></span>
<label><input type="checkbox" id="all"> show closed sections</label><span id="saved"></span></header>
<main id="main">Loading…</main>
<script>
let data=null,mtime=0;if(window.self!==window.top)document.addEventListener('DOMContentLoaded',()=>{const h=document.getElementById('tbh');if(h)h.remove()});const $=s=>document.querySelector(s);
const esc=s=>String(s).replace(/[&<>"]/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;"}[c]));
const md=s=>esc(s).replace(/\\*\\*(.+?)\\*\\*/g,"<b>$1</b>").replace(/\`(.+?)\`/g,"<code>$1</code>");
try{$("#all").checked=localStorage.getItem("tb-all")==="1"}catch(e){}
$("#all").onchange=()=>{try{localStorage.setItem("tb-all",$("#all").checked?"1":"0")}catch(e){}render()};
async function save(key,status,note,kind){
  await fetch("/api/result",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({key,status,note,kind})});
  $("#saved").textContent="saved";setTimeout(()=>$("#saved").textContent="",1200);
}
// screenshots: one strip per test and per batch note; the picture goes to the box you type in, else the row under the mouse
let hover=null;const bucketOf=k=>k==="section"?data.results.sections:data.results.tests;
async function post(url,o){const r=await fetch(url,{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify(o)});
  if(!r.ok)throw new Error(await r.text());return r.json()}
function say(t){$("#saved").textContent=t;setTimeout(()=>$("#saved").textContent="",t==="saved"?1200:5000)}
function strip(zone,holder,key,kind){
  const el=document.createElement("div");el.className="shots";holder.appendChild(el);zone.classList.add("zone");
  const set=shots=>{const b=bucketOf(kind);b[key]=Object.assign({status:"",note:""},b[key],{shots});draw()};
  const draw=()=>{el.innerHTML="";
    for(const s of (bucketOf(kind)[key]||{}).shots||[]){const u="/test-shots/"+encodeURIComponent(s.split("/").pop());
      const d=document.createElement("div");d.className="shot";d.innerHTML='<a href="'+u+'" target="_blank"><img src="'+u+'" alt="screenshot"></a><button title="Remove this screenshot">×</button>';
      d.querySelector("button").onclick=()=>post("/api/shot-remove",{key,kind,shot:s}).then(r=>{set(r.shots);say("saved")}).catch(e=>say("Not removed: "+e.message));
      el.appendChild(d)}
    const l=document.createElement("label");l.className="add";l.innerHTML='+ screenshot (paste, drop or click)<input type="file" accept="image/*" multiple hidden>';
    l.querySelector("input").onchange=e=>zone.addShots(e.target.files);el.appendChild(l)};
  zone.addShots=async files=>{for(const f of files){if(!f.type.startsWith("image/"))continue;
    try{const src=await new Promise((ok,no)=>{const r=new FileReader();r.onload=()=>ok(r.result);r.onerror=no;r.readAsDataURL(f)});
      set((await post("/api/shot",{key,kind,data:src})).shots);say("saved")}catch(e){say("Screenshot not saved: "+e.message)}}};
  zone.onmouseenter=()=>{hover=zone;if(!document.activeElement||document.activeElement.tagName!=="TEXTAREA")window.focus()};
  zone.ondragover=e=>{e.preventDefault();zone.classList.add("over")};zone.ondragleave=e=>{if(!zone.contains(e.relatedTarget))zone.classList.remove("over")};
  zone.ondrop=e=>{e.preventDefault();e.stopPropagation();zone.classList.remove("over");zone.addShots(e.dataTransfer.files)};
  draw();
}
document.addEventListener("paste",e=>{const f=[...(e.clipboardData||{}).files||[]].filter(x=>x.type.startsWith("image/"));if(!f.length)return;
  const a=document.activeElement,z=(a&&a.closest&&a.closest(".zone"))||(hover&&hover.isConnected?hover:null);e.preventDefault();
  if(z)z.addShots(f);else say("Point at a test first, then paste")});
for(const t of ["dragover","drop"])document.addEventListener(t,e=>e.preventDefault());
const WHERES=[["single","Single player"],["hosted","Local hosted"],["dedicated","Dedicated"]],WHOS=[["mine","Yours"],["claude","Claude's"],["all","All"]],WHO={you:"You",both:"Together",claude:"Claude"};
const get=(k,list,d)=>{try{const v=localStorage.getItem(k);return list.some(x=>x[0]===v)?v:d}catch(e){return d}};
const asked=location.hash.slice(1);let where=WHERES.some(w=>w[0]===asked)?asked:get("tb-where",WHERES,""),who=get("tb-who",WHOS,"mine");
const fits=(r,w)=>w==="all"||(w==="claude")===(r.who==="claude");
const openRows=(p,w)=>data.sections.filter(s=>s.open&&s.where===p).flatMap(s=>s.tables.filter(t=>t.open).flatMap(t=>t.rows.filter(r=>!r.done&&fits(r,w))));
function bar(id,list,cur,count,pick){const el=$(id);el.innerHTML="";for(const [k,n] of list){const b=document.createElement("button");b.className=k===cur?"on":"";
  b.innerHTML=esc(n)+"<i>"+count(k)+"</i>";b.onclick=()=>{pick(k);render()};el.appendChild(b)}}
function row(r,head){
  const res=data.results.tests[r.key]||{status:"",note:""};
  const tr=document.createElement("tr");tr.className=res.status;
  tr.innerHTML='<td class="id">'+esc(r.id)+(r.who==="you"&&where==="single"?"":'<span class="who '+r.who+'">'+WHO[r.who]+'</span>')+'</td>'+r.cols.map(c=>'<td>'+md(c)+'</td>').join("")+
    '<td class="res">'+(res.claude?'<div class="cl '+esc(res.claude.status)+'"><b>Claude: '+esc(res.claude.status||"note")+'</b> '+esc(res.claude.note||"")+'</div>':"")+'<div class="btns">'+["pass","fail","skip"].map(s=>'<button class="'+s+(res.status===s?" on":"")+'" data-s="'+s+'">'+s+'</button>').join("")+
    '</div><textarea placeholder="What you saw / why it failed">'+esc(res.note)+'</textarea></td>';
  const ta=tr.querySelector("textarea");let t;
  tr.querySelectorAll("button").forEach(b=>b.onclick=()=>{
    const cur=(data.results.tests[r.key]||{}).status, s=cur===b.dataset.s?"":b.dataset.s;
    data.results.tests[r.key]={...data.results.tests[r.key],status:s,note:ta.value};save(r.key,s,ta.value);render();
  });
  ta.oninput=()=>{clearTimeout(t);t=setTimeout(()=>{const s=(data.results.tests[r.key]||{}).status||"";
    data.results.tests[r.key]={...data.results.tests[r.key],status:s,note:ta.value};save(r.key,s,ta.value)},500)};
  strip(tr,tr.querySelector("td.res"),r.key,"test");
  return tr;
}
function render(){
  const all=$("#all").checked,main=$("#main");main.innerHTML="";let open=0,done=0;
  if(!where)where=(WHERES.find(w=>openRows(w[0],"mine").length)||WHERES[0])[0];   // first visit: the first tab with something to do
  bar("#where",WHERES,where,k=>openRows(k,"mine").length,k=>{where=k;try{localStorage.setItem("tb-where",k)}catch(e){}});
  bar("#who",WHOS,who,k=>openRows(where,k).length,k=>{who=k;try{localStorage.setItem("tb-who",k)}catch(e){}});
  for(const s of data.sections.slice().reverse()){   // newest batch first
    if(s.where!==where||(!s.open&&!all))continue;
    if(!s.tables.some(t=>(t.open||all)&&t.rows.some(r=>(!r.done||all)&&fits(r,who))))continue;
    const el=document.createElement("section");if(!s.open)el.className="closed";
    el.innerHTML='<h2>'+md(s.title)+'</h2>'+(s.intro?'<p class="intro">'+md(s.intro)+'</p>':"");
    for(const t of s.tables){
      if((!t.open&&!all)||!t.rows.some(r=>(!r.done||all)&&fits(r,who)))continue;
      if(t.intro)el.insertAdjacentHTML("beforeend",'<div class="round">'+md(t.intro)+'</div>');
      const tb=document.createElement("table");
      tb.innerHTML='<thead><tr><th>ID</th>'+t.head.map(h=>'<th>'+md(h)+'</th>').join("")+'<th>Result</th></tr></thead>';
      const body=document.createElement("tbody");
      for(const r of t.rows){if((r.done&&!all)||!fits(r,who))continue;body.appendChild(row(r,t.head));if(t.open&&s.open&&!r.done){open++;if((data.results.tests[r.key]||{}).status)done++;}}
      tb.appendChild(body);el.appendChild(tb);
    }
    const sk=s.title,sn=(data.results.sections[sk]||{}).note||"";
    el.insertAdjacentHTML("beforeend",'<div class="secnote"><span>Notes for this batch (polish, ideas, anything not tied to one test)</span><textarea>'+esc(sn)+'</textarea></div>');
    const ta=el.querySelector(".secnote textarea");let tm;
    ta.oninput=()=>{clearTimeout(tm);tm=setTimeout(()=>{data.results.sections[sk]={...data.results.sections[sk],note:ta.value};save(sk,"",ta.value,"section")},500)};
    const sec=el.querySelector(".secnote");strip(sec,sec,sk,"section");
    main.appendChild(el);
  }
  if(!main.children.length){   // say where the open ones are (owner, 2026-12-29: "Claude's" under Single player looked as if the tests were gone)
    const hers=openRows(where,"claude").length,else_=WHERES.filter(w=>w[0]!==where&&openRows(w[0],who).length).map(w=>openRows(w[0],who).length+" under "+w[1]);
    main.textContent=(who==="mine"&&hers?"Nothing for you here. Claude has "+hers+" open here.":who==="claude"?"No tests for Claude alone here.":"No open tests here.")+(else_.length?" "+(who==="mine"?"Yours: ":who==="claude"?"Claude's: ":"Open: ")+else_.join(", ")+".":"");
  }
  $("#stat").innerHTML="<b>"+done+"</b> of <b>"+open+"</b> open tests marked";
}
async function poll(){
  try{
    const busy=document.activeElement&&document.activeElement.tagName==="TEXTAREA";
    const d=await (await fetch("/api/plan")).json();
    if(!data||(d.mtime!==mtime&&!busy)){data=d;mtime=d.mtime;render();}
  }catch(e){$("#stat").textContent="Workbench stopped (run tools/workbench.cmd again)";}
  setTimeout(poll,2000);
}
poll();
</script></body></html>`;

module.exports = { handle, parsePlan, readResults };
