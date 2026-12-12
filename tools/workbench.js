// FMG Server Management Tool Workbench: poster approvals and tests, laid out like the FMG-RNGesus Workbench.
//   node tools/workbench.js        (or double-click tools/workbench.cmd)
// Opens http://127.0.0.1:4321 in the browser. Only this PC can reach it. Tabs (tools/workbench/shell.html):
//   Approvals      poster mockups (tools/workbench/mockups.html at /approvals/), both themes
//   Tests Pending  the open tests from docs/TEST-PLAN.md (tools/workbench/tests.js; results to docs/test-results.json,
//                  git-ignored)
//   Test History   one line per closed test batch (docs/test-history.json)
// tests.js is loaded fresh on every request, so a Workbench left running picks up changes without a restart.
//   /art/<file>       server art kept out of the repo (tools/workbench/local-art/, git-ignored)
//   /java/<file>      the add-on's Java posters (tools/workbench/java-previews/, drawn by tools/build-java.sh)
//   /api/approvals    GET / POST the owner's verdicts and notes (docs/approvals.json)
const http = require("http");
const fs = require("fs");
const path = require("path");
const { exec } = require("child_process");

const PORT = +process.env.WORKBENCH_PORT || 4321;
const PAGE = path.join(__dirname, "workbench", "mockups.html");
const ART = path.join(__dirname, "workbench", "local-art");
// RNGesus gem socket layers (FMG's own art, copied from FMG_RNGesus media/ui/FMG_RNGesus/aura_*.png)
const GEMS = path.join(__dirname, "workbench", "gems");
// the Java posters (RM-2) drawn from tools/poster-samples.json by tools/build-java.sh (git-ignored)
const JAVA = path.join(__dirname, "workbench", "java-previews");
const APPROVALS = path.join(__dirname, "..", "docs", "approvals.json");
const SHELL = path.join(__dirname, "workbench", "shell.html");
const TESTS = path.join(__dirname, "workbench", "tests.js");
const HISTORY = path.join(__dirname, "..", "docs", "test-history.json");
function fresh(file) {
  delete require.cache[require.resolve(file)];
  return require(file);
}
const log = (...a) => console.log("[workbench]", ...a);
const TYPES = { ".png": "image/png", ".jpg": "image/jpeg", ".jpeg": "image/jpeg", ".svg": "image/svg+xml", ".webp": "image/webp" };

function send(res, code, type, body) {
  res.writeHead(code, { "Content-Type": type, "Cache-Control": "no-store" });
  res.end(body);
}
function readApprovals() {
  try { return JSON.parse(fs.readFileSync(APPROVALS, "utf8")); } catch { return { items: {} }; }
}

const server = http.createServer(async (req, res) => {
  const url = decodeURIComponent(req.url.split("?")[0]);
  try {
    if (url === "/") return send(res, 200, "text/html; charset=utf-8", fs.readFileSync(SHELL));
    if (url === "/approvals/" || url === "/approvals") return send(res, 200, "text/html; charset=utf-8", fs.readFileSync(PAGE));
    if (url === "/api/history") {
      let h = { batches: [] };
      try { h = JSON.parse(fs.readFileSync(HISTORY, "utf8")); } catch (e) { log("no history yet:", e.message); }
      return send(res, 200, "application/json", JSON.stringify(h));
    }
    if (url === "/tests/" || url === "/tests" || url === "/api/plan" || url === "/api/result") {
      const handled = await fresh(TESTS).handle(req, res);
      if (handled !== false) return;
    }
    if (url.startsWith("/art/") || url.startsWith("/gems/") || url.startsWith("/java/")) {
      const name = path.basename(url);
      const file = path.join(url.startsWith("/gems/") ? GEMS : url.startsWith("/java/") ? JAVA : ART, name);
      if (!fs.existsSync(file)) return send(res, 404, "text/plain", "no art file " + name);
      return send(res, 200, TYPES[path.extname(name).toLowerCase()] || "application/octet-stream", fs.readFileSync(file));
    }
    if (url === "/api/approvals" && req.method === "GET") return send(res, 200, "application/json", JSON.stringify(readApprovals()));
    if (url === "/api/approvals" && req.method === "POST") {
      let body = "";
      req.on("data", c => { body += c; if (body.length > 1e6) req.destroy(); });
      req.on("end", () => {
        try {
          const { id, verdict, note } = JSON.parse(body);
          if (typeof id !== "string" || !/^[\w.-]{1,80}$/.test(id)) return send(res, 400, "text/plain", "bad id");
          const data = readApprovals();
          data.items[id] = { verdict: String(verdict || ""), note: String(note || "").slice(0, 4000), at: new Date().toISOString() };
          fs.mkdirSync(path.dirname(APPROVALS), { recursive: true });
          fs.writeFileSync(APPROVALS, JSON.stringify(data, null, 2));
          log("saved", id, verdict);
          send(res, 200, "application/json", JSON.stringify({ ok: true }));
        } catch (e) { send(res, 400, "text/plain", "bad body: " + e.message); }
      });
      return;
    }
    send(res, 404, "text/plain", "not found");
  } catch (e) {
    log("error", url, e.message);
    send(res, 500, "text/plain", e.message);
  }
});

server.listen(PORT, "127.0.0.1", () => {
  const u = "http://127.0.0.1:" + PORT + "/";
  log("running at " + u + " (close this window to stop)");
  if (!process.env.NO_OPEN) exec('start "" "' + u + '"');
});
