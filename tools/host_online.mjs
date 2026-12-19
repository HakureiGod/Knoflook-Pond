// Hosts Knoflook Pond for everyone: starts the game server on this PC and opens it to the internet
// through Tailscale Funnel, which gives a fixed, secure address (wss://<this-pc>.<name>.ts.net).
// Started by "Host online.bat"; plain Node, no packages. Close the window (or Ctrl+C) to stop.
//
// One-time setup: install Tailscale (https://tailscale.com/download), sign in, then run this.
// The first time, Tailscale shows a link to switch Funnel on for your account: open it and allow.

import { spawn, spawnSync } from "node:child_process";
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const GAME_SERVER_PORT = 2567;
const ROOT = resolve(fileURLToPath(new URL("..", import.meta.url)));
const SERVER_DIR = join(ROOT, "server");
const CONFIG = join(ROOT, "client", "data", "online.json");
const WINDOWS = process.platform === "win32";

function findTailscale() {
  const candidates = WINDOWS
    ? ["tailscale", "C:\\Program Files\\Tailscale\\tailscale.exe", "C:\\Program Files (x86)\\Tailscale\\tailscale.exe"]
    : ["tailscale", "/Applications/Tailscale.app/Contents/MacOS/Tailscale"];
  for (const path of candidates) {
    const result = spawnSync(path, ["version"], { encoding: "utf8" });
    if (result.status === 0) return path;
  }
  return null;
}

function stop(message) {
  console.log("\n" + message);
  process.exit(1);
}

const tailscale = findTailscale();
if (!tailscale) {
  stop("Tailscale was not found. Install it from https://tailscale.com/download, sign in, and run this again.");
}

const statusRun = spawnSync(tailscale, ["status", "--json"], { encoding: "utf8" });
let status = null;
try { status = JSON.parse(statusRun.stdout); } catch { /* handled below */ }
if (!status || status.BackendState !== "Running") {
  stop("Tailscale is installed but not signed in or not running. Open Tailscale, sign in, and run this again.");
}
const host = String(status.Self?.DNSName ?? "").replace(/\.$/, "");
if (!host) stop("Tailscale didn't report this PC's name. Check that MagicDNS is on in the Tailscale admin page.");
const address = `wss://${host}`;

// The game server, in this window.
if (!existsSync(join(SERVER_DIR, "node_modules"))) {
  console.log("Installing server packages - first time only...");
  const install = spawnSync(WINDOWS ? "npm.cmd" : "npm", ["install"], { cwd: SERVER_DIR, stdio: "inherit", shell: WINDOWS });
  if (install.status !== 0) stop("Installing the server packages failed. Scroll up to see why.");
}
const server = spawn(WINDOWS ? "npm.cmd" : "npm", ["start"], { cwd: SERVER_DIR, stdio: ["ignore", "pipe", "inherit"], shell: WINDOWS });
server.on("exit", (code) => { closeFunnel(); process.exit(code ?? 0); });
let serverReady = false;
let funnelOpen = false;
server.stdout.on("data", (chunk) => {
  process.stdout.write(chunk);
  if (!serverReady && String(chunk).includes("server ready")) {
    serverReady = true;
    showAddress();
  }
});

// Open the server to the internet. The first time this prints a link to allow Funnel.
console.log("Opening the server to the internet with Tailscale Funnel...");
const funnel = spawnSync(tailscale, ["funnel", "--bg", String(GAME_SERVER_PORT)], { stdio: "inherit" });
if (funnel.status !== 0) {
  server.kill();
  stop("Tailscale Funnel didn't start. If it showed a link, open it, allow Funnel, and run this again.");
}

// Remember the address in the game, so its builds offer "Use the shared server".
let config = {};
try { config = JSON.parse(readFileSync(CONFIG, "utf8")); } catch { /* new file */ }
const changed = config.public_server !== address;
if (changed) {
  config.public_server = address;
  writeFileSync(CONFIG, JSON.stringify(config, null, "\t") + "\n");
}

funnelOpen = true;
showAddress();

/** The address box, shown once both the server and the funnel are up (so it ends up last). */
function showAddress() {
  if (!serverReady || !funnelOpen) return;
  console.log("");
  console.log("=".repeat(64));
  console.log(" Knoflook Pond is online for everyone at:");
  console.log("");
  console.log("     " + address);
  console.log("");
  console.log(" Friends type that address under Play online > Server.");
  if (changed) {
    console.log(" It was saved in client/data/online.json: export the game again (and");
    console.log(" push the web version) so the website finds this server by itself.");
  }
  console.log(" Close this window or press Ctrl+C to stop hosting.");
  console.log("=".repeat(64));
  console.log("");
}

let closed = false;
function closeFunnel() {
  if (closed) return;
  closed = true;
  spawnSync(tailscale, ["funnel", "reset"], { stdio: "ignore" });
}
for (const signal of ["SIGINT", "SIGTERM", "SIGHUP", "SIGBREAK"]) {
  process.on(signal, () => { closeFunnel(); server.kill(); process.exit(0); });
}
