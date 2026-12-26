// The phones in the room for the Apple TV's test (ThrowingWoodTVUITests/KioskTests,
// docs/TVOS.md "Verify"). Everything stays on 127.0.0.1: the web checkout's in-memory
// pitch server and api (tools/pitch-dev.mjs) and its built site (tools/preview.mjs), and
// a Playwright browser, each phone a guest in a context of its own.
//
//   node tools/tv-crossplay.mjs <web checkout> <site port> <pitch port> <peer port>
//
// The web checkout needs `npm ci` and a built dist/ (`node tools/build.mjs`). The TV shows
// its pitch's code; the test posts it here for each phone:
//   POST /join?code=<code>&side=B&slot=2   phone 2 joins Team B and throws every throw of its
//                                          side with an honest throw (THROW, then two taps);
//                                          the first phone on a pitch is its host, and presses
//                                          START MATCH once another has a seat
//   POST /leave?slot=<n>                   that phone closes its page (as a phone put away)
//   POST /restart                          the pitch server stops, and starts again empty on
//                                          the same port 3 s later (a crash and a restart)
//   GET /state                             the pitch server's port, each phone's { code, side,
//                                          joined, seq, thrown, over, error }, and every action
//                                          the phones saw committed on each pitch,
//                                          `{ code: { seq: hash } }`, for the TV to be held to
// Stop it with Ctrl-C.
import { spawn } from "node:child_process";
import { createServer } from "node:http";
import { createRequire } from "node:module";
import { join, resolve } from "node:path";
import { pathToFileURL } from "node:url";

const [webRoot, site, worker, peer] = process.argv.slice(2);
for (const value of [site, worker, peer]) {
  if (!/^\d+$/.test(value ?? "") || +value < 1 || +value > 65535) throw Error("Expected three local port numbers");
}
const web = resolve(webRoot);
const fromWeb = (file) => pathToFileURL(join(web, file));
const { chromium } = createRequire(fromWeb("package.json"))("playwright");
const { played, powerAt, sit, tapAt } = await import(fromWeb("tests/game/browser.mjs"));
const { startPitchServer } = await import(fromWeb("tools/pitch-dev.mjs"));

let server = await startPitchServer({ port: Number(worker), pitches: true });
const preview = spawn(process.execPath, ["tools/preview.mjs"], {
  cwd: web,
  env: { ...process.env, PORT: site },
  stdio: ["ignore", "inherit", "inherit"],
});
const browser = await chromium.launch({ channel: process.env.CHROME_CHANNEL || undefined });
// the page's CSP names the default local ports; these are the harness's own. Each phone is
// a browser context of its own: tabs of one browser are one member of a pitch (the web keeps
// the member in localStorage), so a second phone needs a second context.
async function newContext() {
  const c = await browser.newContext({ viewport: { width: 1280, height: 768 }, bypassCSP: true });
  await c.route("**/*", (route) => {
    const url = new URL(route.request().url());
    return url.hostname === "127.0.0.1" ? route.continue() : route.abort();
  });
  await c.routeWebSocket("**/*", (socket) => {
    if (new URL(socket.url()).hostname === "127.0.0.1") socket.connectToServer();
    else socket.close();
  });
  await played(c);
  return c;
}
const contexts = new Map();
const contextFor = async (slot) => {
  if (!contexts.has(slot)) contexts.set(slot, await newContext());
  return contexts.get(slot);
};

const state = { port: Number(worker), slots: {}, histories: {} };
const slots = new Map();
const CODE = /^[2-9a-hjkmnp-z]{8,24}$/;
const http = createServer(async (req, res) => {
  const url = new URL(req.url, "http://127.0.0.1");
  const slot = Number(url.searchParams.get("slot") ?? 1);
  if (req.method === "GET" && url.pathname === "/state") {
    res.writeHead(200, { "content-type": "application/json", "cache-control": "no-store" }).end(JSON.stringify(state));
  } else if (req.method === "POST" && url.pathname === "/join" && CODE.test(url.searchParams.get("code") ?? "")) {
    const side = url.searchParams.get("side") === "B" ? "B" : "A";
    if (!slots.has(slot)) slots.set(slot, play(url.searchParams.get("code"), side, slot));
    res.writeHead(204).end();
  } else if (req.method === "POST" && url.pathname === "/leave") {
    const s = slots.get(slot);
    slots.delete(slot);
    if (s) await (await s.page).close().catch(() => {});
    if (state.slots[slot]) state.slots[slot].left = true;
    console.log(`Browser ${slot} left.`);
    res.writeHead(204).end();
  } else if (req.method === "POST" && url.pathname === "/restart") {
    res.writeHead(204).end();
    console.log("Pitch server stopping.");
    await server.close();
    await new Promise((ok) => setTimeout(ok, 3000));
    server = await startPitchServer({ port: Number(worker), pitches: true });
    console.log("Pitch server started again, empty.");
  } else res.writeHead(404).end();
});
const query = () => `nohowto=1&pitchserver=ws://127.0.0.1:${worker}&api=${encodeURIComponent(server.apiUrl)}`;
await new Promise((ok, fail) => http.once("error", fail).listen(Number(peer), "127.0.0.1", ok));
console.log(`Browser ready on ${peer}. Pitch server ws://127.0.0.1:${worker}, site http://127.0.0.1:${site}.`);

// One browser on `code`, on `side`, throwing every throw of its side until its page closes.
function play(code, side, slot) {
  const page = contextFor(slot).then((c) => c.newPage());
  const mine = { code, side, joined: false, seq: 0, thrown: 0, over: false, error: null, left: false };
  state.slots[slot] = mine;
  return { page, done: run(code, side, slot, mine, page) };
}

async function run(code, side, slot, mine, pageReady) {
  const page = await pageReady;
  try {
    // the pitch server's port and its api on the same address (pitch-dev.mjs)
    await page.goto(`http://127.0.0.1:${site}/p/${code}?${query()}`);
    // the lobby draws its open seats once the pitch's document is in
    await page.waitForSelector(`[data-test=seat-open-${side}]`, { timeout: 60000 });
    await sit(page, side);
    mine.joined = true;
    console.log(`Browser ${slot} joined ${code} on Team ${side}.`);
    let last = null;
    for (;;) {
      if (page.isClosed()) return;
      // the host starts once somebody else has a seat
      const others = Object.values(state.slots).some((o) => o !== mine && o.code === code && o.joined && !o.left);
      const start = page.locator("[data-test=lobby-start]");
      if (others && (await start.isVisible()) && (await start.isEnabled())) await start.click().catch(() => {});
      const s = await page.evaluate(() => {
        const g = window.__kubb?.game;
        const p = window.__kubb?.pitch?.state?.();
        if (!g || !p) return null;
        const may = g.mayAct();
        // this side's cards (the hand-off, the throw to go's): their go button
        let card = null;
        if (may && g.modal) {
          card = document.querySelector(".scrim")?.innerText?.slice(0, 80) ?? null;
          document.querySelector("[data-test=handoff-go], [data-test=pass] .btn, .scrim [data-default]")?.click();
        }
        const n = g.need;
        const out = {
          phase: g.phase, kind: n?.kind, may, modal: !!g.modal, card, over: n?.kind === "over" || !!n?.winner,
          seq: p.local?.seq, docSeq: p.docSeq, hash: p.hash, docHash: p.docHash, plan: g.out?.aim?.plan ?? null,
        };
        if (may && n?.kind === "raise" && g.phase === "raise") g.applyOwn({ type: "raise" });
        else if (may && n?.kind === "punish" && g.phase === "punish" && n.cursor)
          g.applyOwn({ type: "punish", x: n.cursor.x, y: n.cursor.y });
        return out;
      });
      const seen = s && JSON.stringify({ ...s, plan: !!s.plan, hash: undefined, docHash: undefined });
      if (seen !== last && process.env.TV_CROSSPLAY_LOG) console.log(seen);
      last = seen;
      if (s) {
        // each pitch's own record of committed actions (a kiosk test plays on several)
        const kept = (state.histories[code] ??= {});
        if (s.seq != null && s.seq === s.docSeq && s.hash && s.hash === s.docHash && !(s.seq in kept)) {
          kept[s.seq] = s.hash;
          console.log(`Action ${s.seq} on ${code} committed at ${s.hash} (browser ${slot}).`);
        }
        if (s.seq != null && s.seq === s.docSeq) mine.seq = s.seq;
        if (s.over) mine.over = true;
        else if (s.may && s.phase === "aim" && (s.kind === "throw" || s.kind === "togo") && !s.modal && s.plan) {
          const plan = s.plan;
          // THROW as a player presses it (only the button starts a throw), then the page's own
          // two taps at the plan's power and release; the ring falls slowly for a busy browser
          await page.evaluate(() => {
            const t = window.__kubb.timedTune;
            t.descent = Object.fromEntries(Object.keys(t.descent).map((k) => [k, 60]));
          });
          const pressed = await page.locator("[data-test=look-hint].act").click({ timeout: 2000 }).then(() => true, () => false);
          // counted only when a baton left the hand
          if (pressed && (await powerAt(page, (plan.powerLo + plan.powerHi) / 2)) && (await tapAt(page, plan.release))) mine.thrown += 1;
        }
      }
      await page.waitForTimeout(100);
    }
  } catch (error) {
    // a page this harness closed (/leave) ends its loop quietly
    if (page.isClosed()) return;
    mine.error = String(error);
    console.error(error);
  }
}

await new Promise((ok) => {
  process.once("SIGINT", ok);
  process.once("SIGTERM", ok);
});
http.close();
preview.kill();
for (const s of slots.values()) await (await s.page).close().catch(() => {});
for (const c of contexts.values()) await c.close().catch(() => {});
await browser.close();
await server.close();
