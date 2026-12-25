// node tools/ios-pitch-rewards.mjs <locally built web checkout> <booted iPhone UDID>
// A browser on Team A resigns after the phone on Team B has read its badge
// counts. The local account service then includes the win, as if verification
// finished immediately. Reading the counts again would lose the new level.
import { execFileSync, spawn } from "node:child_process";
import { once } from "node:events";
import { createServer } from "node:http";
import { resolve } from "node:path";
import { pathToFileURL } from "node:url";
import { webFile } from "./web-file.mjs";

const [web, device] = process.argv.slice(2);
if (!web || !device) throw Error("Expected a local web checkout and a booted iPhone simulator UDID");
const devices = JSON.parse(execFileSync("xcrun", ["simctl", "list", "devices", "booted", "--json"])).devices;
if (!Object.values(devices).flat().some((d) => d.udid === device && d.state === "Booted" && d.name.includes("iPhone")))
  throw Error("Choose an already booted iPhone simulator");

const apple = process.cwd();
process.chdir(web);
const fromWeb = (name) => import(pathToFileURL(webFile(resolve(name))));
const { joinPitch, serve, sit } = await fromWeb("tests/game/browser.mjs");
const { startPitchServer } = await fromWeb("tools/pitch-dev.mjs");
const { makePitchCode } = await fromWeb("src/net/pitch-client.js");

let started = false, finished = false;
const baseline = Promise.withResolvers();
const api = createServer((req, res) => {
  req.resume();
  let body = {};
  if (req.url === "/api/account/badges") {
    if (started) baseline.resolve();
    body = finished
      ? { badges: [{ id: "winner", count: 1, level: "beginner" }], levels: 1, adornment: 0 }
      : { badges: [], levels: 0, adornment: 0 };
  }
  res.writeHead(200, { "content-type": "application/json", connection: "close" }).end(JSON.stringify(body));
});

let env, rooms, test;
try {
  api.listen(0, "127.0.0.1");
  await once(api, "listening");
  rooms = await startPitchServer();
  env = await serve({ build: false });
  const code = makePitchCode();
  const host = await joinPitch(env, rooms, code);
  await sit(host, "A");
  const output = process.env.TEST_OUTPUT;
  test = spawn("xcodebuild", [
    "-quiet", "-project", "ThrowingWood.xcodeproj", "-scheme", "ThrowingWood",
    "-destination", "platform=iOS Simulator,id=" + device, "-parallel-testing-enabled", "NO",
    "-only-testing:ThrowingWoodUITests/LobbyTests/testFirstOnlineWinUsesTheStartingBadgeCounts",
    ...(output ? ["-derivedDataPath", output + "/DerivedData", "-resultBundlePath", output + "/Pitch.xcresult",
      "-enableCodeCoverage", "YES"] : []),
    // signed for this Mac only: an unsigned app has no keychain, so it comes back as a stranger
    "CODE_SIGN_IDENTITY=-", "CODE_SIGN_STYLE=Manual", "DEVELOPMENT_TEAM=", "test",
  ], {
    cwd: apple, stdio: "inherit",
    env: { ...process.env, TEST_RUNNER_PITCH_DEV_PORT: String(rooms.port),
      TEST_RUNNER_REWARD_API_PORT: String(api.address().port), TEST_RUNNER_REWARD_PITCH: code },
  });
  const phone = once(test, "exit").then(([result]) => {
    if (result !== 0 || !finished) throw Error("The phone did not finish the online reward test");
  });
  async function play() {
    await host.waitForFunction(() => window.__kubb.pitch.room.doc?.teams.B.length === 1, null, { timeout: 300000 });
    started = true;
    await host.click("[data-test=lobby-start]");
    await host.waitForFunction(() => {
      const g = window.__kubb.game;
      if (g.phase === "play") g.skip();
      return g.phase === "aim" && g.need?.kind === "throw" && g.mayAct() && !g.modal;
    });
    await baseline.promise;
    finished = true;
    await host.evaluate(() => window.__kubb.game.resign("A"));
    await host.waitForSelector("[data-test=winner]");
  }
  await Promise.all([phone, play()]);
  console.log("Both winner cards reached. The phone showed Winner, Beginner.");
} finally {
  if (test?.exitCode === null) test.kill();
  if (env) await env.close();
  if (rooms) await rooms.close();
  api.close();
}
