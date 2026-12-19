// Serves the web version of Knoflook Pond to every device on your home network, so a phone on the
// same Wi-Fi can play it in its browser. Started by "Play on phone.bat"; plain Node, no packages.
//
// Export the web version first: in Godot, Project > Export > Web > Export Project
// (it saves to builds/web/index.html). Export again after changes, then refresh the phone.

import { createServer } from "node:http";
import { networkInterfaces } from "node:os";
import { existsSync, readFileSync, statSync } from "node:fs";
import { extname, join, normalize, resolve, sep } from "node:path";
import { fileURLToPath } from "node:url";

const PORT = Number(process.env.KP_WEB_PORT ?? 8080);
const GAME_SERVER_PORT = 2567;
const ROOT = resolve(fileURLToPath(new URL("..", import.meta.url)), "builds", "web");

const TYPES = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".wasm": "application/wasm",
  ".pck": "application/octet-stream",
  ".png": "image/png",
  ".svg": "image/svg+xml",
  ".ico": "image/x-icon",
  ".json": "application/json",
  ".webmanifest": "application/manifest+json",
};

/** The PC's addresses on the home network, the most likely one first. */
function homeAddresses() {
  const skip = /vethernet|wsl|virtualbox|vmware|hyper-v|loopback|docker|tailscale|zerotier|vpn/i;
  const found = [];
  for (const [name, list] of Object.entries(networkInterfaces())) {
    for (const a of list ?? []) {
      if (a.family !== "IPv4" || a.internal) continue;
      const home = /^(192\.168\.|10\.|172\.(1[6-9]|2\d|3[01])\.)/.test(a.address);
      found.push({ name, address: a.address, score: (home ? 2 : 0) + (skip.test(name) ? 0 : 1) + (/wi-?fi|wlan|wireless/i.test(name) ? 1 : 0) });
    }
  }
  return found.sort((a, b) => b.score - a.score);
}

const MISSING = `<!doctype html><meta name="viewport" content="width=device-width">
<body style="font-family:sans-serif;padding:2em;background:#1f2a30;color:#f2ede0">
<h2>Knoflook Pond isn't exported yet</h2>
<p>On the PC, in Godot: <b>Project &gt; Export &gt; Web &gt; Export Project</b>, then refresh this page.</p>`;

const server = createServer((req, res) => {
  let path = decodeURIComponent((req.url ?? "/").split("?")[0]);
  if (path.endsWith("/")) path += "index.html";
  const file = normalize(join(ROOT, path));
  if (!file.startsWith(ROOT + sep)) {
    res.writeHead(403).end();
    return;
  }
  const headers = {
    "Cache-Control": "no-store", // always the newest export
    "Cross-Origin-Opener-Policy": "same-origin",
    "Cross-Origin-Embedder-Policy": "require-corp",
  };
  if ((!existsSync(file) || !statSync(file).isFile()) && path.endsWith(".html") && path !== "/index.html") {
    // An old link (like an earlier export's name): always go to the current game.
    res.writeHead(302, { ...headers, Location: "/" });
    res.end();
    return;
  }
  if (!existsSync(file) || !statSync(file).isFile()) {
    const missingGame = path === "/index.html";
    res.writeHead(404, { ...headers, "Content-Type": "text/html; charset=utf-8" });
    res.end(missingGame ? MISSING : "Not found");
    if (missingGame) console.log("  A device asked for the game, but it isn't exported yet (see above).");
    return;
  }
  res.writeHead(200, { ...headers, "Content-Type": TYPES[extname(file).toLowerCase()] ?? "application/octet-stream" });
  res.end(readFileSync(file));
  if (path === "/index.html") console.log(`  ${new Date().toLocaleTimeString()}  ${req.socket.remoteAddress?.replace("::ffff:", "")} opened the game`);
});

server.on("error", (error) => {
  if (error.code === "EADDRINUSE") console.log(`\nPort ${PORT} is already in use: is "Play on phone" already open in another window?`);
  else console.log(`\nCould not start: ${error.message}`);
  process.exit(1);
});

server.listen(PORT, "0.0.0.0", () => {
  const addresses = homeAddresses();
  console.log("Knoflook Pond for phones is running. Close this window to stop it.\n");
  if (!existsSync(join(ROOT, "index.html"))) {
    console.log("  !! The web version isn't exported yet. In Godot: Project > Export > Web > Export Project");
    console.log(`     (it should save to ${join(ROOT, "index.html")}).\n`);
  }
  if (addresses.length === 0) {
    console.log("  No home network found: is this PC connected to Wi-Fi or a network cable?");
    return;
  }
  const best = addresses[0].address;
  console.log("  On your phone (same Wi-Fi), open:");
  console.log(`      http://${best}:${PORT}\n`);
  console.log("  To play online, also start server\\start_server.bat. The game finds it by itself;");
  console.log(`  if it asks, the server address is  ws://${best}:${GAME_SERVER_PORT}\n`);
  if (addresses.length > 1) {
    console.log("  If that doesn't open, try the other addresses of this PC:");
    for (const a of addresses.slice(1)) console.log(`      http://${a.address}:${PORT}   (${a.name})`);
    console.log("");
  }
  console.log("  Windows may ask about the firewall: allow Node.js on PRIVATE networks.");
  console.log("  Still nothing? Settings > Network > Wi-Fi > your network > set it to Private.\n");
});
