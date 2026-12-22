# Knoflook Pond

A cozy, relaxing multiplayer fishing game made with Godot 4.8.

Status: **0.0.57-alpha**, Milestone 7 (reasons to come back) in progress.

## What's in this repository

| Folder | What it is |
| --- | --- |
| `client/` | The Godot project (the game itself). Open `client/project.godot` in Godot. |
| `server/` | The Colyseus multiplayer server (Node.js + TypeScript). See `server/README.md`. |
| `docs/` | Conventions and decision records. The full technical blueprint lives in Claude Docs. |
| `tools/` | Small helper scripts. |

## First-time setup on a new computer

1. Install Godot 4.8 (standard version, not .NET) and Node.js 20 or newer.
2. Install the Colyseus Godot SDK (too big for Git), from the repository root:
   `powershell -ExecutionPolicy Bypass -File tools\install_colyseus_sdk.ps1`
3. Install the server's packages: `cd server` then `npm install`.

## Running the game

1. Open Godot 4.8.
2. Click **Import**, choose `client/project.godot`, then **Import & Edit**.
3. Press **F5** (Run Project).

You should see the boot screen listing how many fish and locations were loaded.
If the game data has a mistake, the boot screen shows it in red and the Output panel lists every problem.

## Running the tests

From the `client` folder (with Godot on your PATH, or the full path to the Godot executable):

```
godot --headless --path . -s res://tests/run_tests.gd
```

It prints how many tests ran and lists any failures. Tests live in `client/tests/test_*.gd`.

The server has its own tests, which check that its copy of the rules gives exactly the same answers
as the game (see `docs/decisions/0005-shared-rules-and-test-vectors.md`). From the `server` folder:

```
npm test
```

After changing a rule or the data on purpose, rebuild the shared answers first, from the `client`
folder: `godot --headless --path . -s res://tests/tools/export_rule_vectors.gd`.

The server also reads each location's layout (fishing spots, stalls, signposts and a water map) from
`client/data/layouts/`. After changing a location, rebuild them from the `client` folder:
`godot --headless --path . -s res://tests/tools/export_layouts.gd` (a test reminds you if you forget).

## Playing online (testing on one PC)

1. Start the server: double-click `server/start_server.bat` (leave the window open).
2. In Godot, press F5, choose **Play online**, type a name and press **Join**.
3. For a second player on the same PC: in Godot open **Debug > Customize Run Instances...**,
   tick **Enable Multiple Instances** and set the count to 2, then press F5 again. In the second
   window tick **New test guest** before joining (each window needs its own guest key).

Fishing and selling work online (the server decides every catch and sale). Online progress is
saved by the server in `server/saves/`, one file per player; delete a file to reset that player.
If the connection drops, the game reconnects by itself for up to 20 seconds. Signposts work online
too; the server checks the level. To try Quiet Lake online before level 5, start the server with
`server/start_server_dev.bat` instead and use **Shift+E** at the signpost (a normal server ignores
the shortcut). Make your character the first time you play (8 types, two colours); change it any time with the **Character** button. Buy clothes (hats, glasses, scarves) at the clothes stall at Forest Pond and wear them from the Character screen's **Clothes** tab. Buy rods, bobbers, bait and bigger bags at the tackle stall, and choose what to fish with at the bottom of the **Bag**. The weather changes every couple of minutes (clear, cloudy, rain, fog); some fish only bite in the rain. Sounds and ambience follow the time and weather; volumes are under **Settings**. Press E at a log, bench or the end of a pier to sit (you can fish while sitting at the pier end), and use **Emotes** or the keys 1 to 4 to wave, cheer, dance or nap (online, /wave and friends work in chat too). Ducks paddle on the water (throw bread with **Emotes → Bread** or key 5), birds hop on the grass and fly off when you come close, butterflies come out by day, fireflies at night, and fish jump now and then. At the piles of flat stones by the shore (two at each place), press **E** to skip stones: press F or click once when the needle is at the green angle, then again when the marker is in the middle. Better timing means more skips (up to 13), with a little luck; your best is kept, and online everyone sees your stone and hears about new bests. At level 10 a new signpost at Quiet Lake leads to **Mountain Lake and Stream**: a cold lake under snowy peaks, with a stream, a waterfall and a footbridge, and five mountain fish. At level 15 a signpost there leads on to **Coast and Pier**: a beach on the open sea with a long pier, a lighthouse that shines at night, and seven sea fish. The **General Store** at Forest Pond sells props (a campfire, deck chair, lantern, picnic blanket, beach umbrella and cooler): put them down from **Emotes → Props** (key 6), up to three at once; they go back in your bag when you leave. It also sells a **guitar** and an **ocarina**: choose **Play** in the Props panel and press **1 to 8** (or tap the note buttons) to play; others nearby hear you. On a phone, a **USE** button pops up whenever there's something to use (the E key). The **fish journal** (**J**, or Journal in the bag) shows every fish by place: how many you caught and your heaviest, or a silhouette with a hint for the ones still missing. Press **Enter** to chat online (Enter sends, Esc cancels).

## Development shortcuts

Only in development builds (running from the Godot editor):
- Hold **T** to speed up time (a whole day in about 12 seconds).
- **Shift+E** at a signpost travels even if your level is too low (online only with `start_server_dev.bat`).

## Sound and music

Every sound is a file with a fixed name, so you can replace a placeholder with a real recording
file for file (keep the name, .wav or .ogg both work):

- `client/assets/audio/sfx/`: effects such as `bobber_splash.wav`, `catch.wav`, `step_wood.wav`
- `client/assets/audio/ambience/`: loops `birds`, `crickets`, `water`, `wind`, `rain`
- `client/assets/music/`: your music tracks (.ogg, .mp3 or .wav), shuffled with a pause between them

The placeholders are made by `tools/make_sounds.py` (Python with numpy, scipy and ffmpeg).
Volumes (master, music, ambience, effects) are under **Settings** and saved in `settings.cfg` in
Godot's user folder.

## Save file

Offline progress (bag, coins, XP) is saved automatically to `save.json` in Godot's user folder:
on Windows `%APPDATA%\Godot\app_userdata\Knoflook Pond\`. A backup of the previous save sits
next to it (`save.json.bak`). To start over, close the game and delete both files. A damaged or
hand-edited save is set aside as `save.json.broken` and the backup is loaded instead.

## Key ideas (short version)

- **The game never decides outcomes itself.** Features ask `GameSession.authority` (a `GameAuthority`).
  Offline that is `LocalAuthority`; online it will be `NetworkAuthority`, talking to the server.
- **Game data lives once**, as JSON in `client/data/`. Code looks things up by ID: `ContentDB.fish(&"pike")`.
- **Offline and online progress are separate** save files. Nothing crosses between them.

See `docs/conventions.md` before writing code.

## Version numbers

`MAJOR.MINOR.PATCH-stage`, set in `client/project.godot` (`config/version`).
During alpha: PATCH goes up for small changes and fixes, MINOR goes up when a milestone is finished.

## Play on your phone (same Wi-Fi)

1. In Godot: **Project → Export → Web → Export Project** (it saves to `play/index.html`; export again after changes).
2. Double-click **Play on phone.bat**. It shows the link to open on your phone, like `http://192.168.1.23:8080`.
3. To play online too, also start `server/start_server.bat`. The phone finds the server by itself.

If Windows asks about the firewall, allow Node.js on **private** networks. If the phone still can't open the page, set your Wi-Fi to **Private** in Windows (Settings → Network → Wi-Fi → your network).

## Play in the browser (GitHub Pages)

The web version in `play/` is what GitHub Pages serves: https://hakureigod.github.io/Knoflook-Pond/ (the `index.html` at the top opens `play/`). To update it, export the web version (it saves to `play/`), commit and push. In the repository's **Settings → Pages**, the source is **Deploy from a branch**, branch **main**, folder **/ (root)**.

Online play from GitHub Pages needs a secure (`wss://`) server: see the next section. Once one is hosted, the web page offers it by itself.

## Host online for everyone (internet)

**Host online.bat** starts the server and opens it to the internet with [Tailscale Funnel](https://tailscale.com/kb/1223/funnel), which gives this PC a fixed, secure address like `wss://shiro-pc.tail1234.ts.net`. Friends anywhere, and the GitHub Pages version, can then play online.

One-time setup:

1. Install Tailscale from https://tailscale.com/download and sign in (a free personal account).
2. Double-click **Host online.bat**. The first time, Tailscale shows a link to switch Funnel on for your account: open it and allow it.
3. The window shows the address. It also saves it in `client/data/online.json`, so the next exports offer **Use the shared server** under Play online. Export the web version again and push it, so the website uses it too.

Friends can type the address with or without `wss://`. The server is reachable only while the window is open; closing it switches Funnel off again. Anyone with the address can join, the same as a public game server: the server decides every outcome, and progress is tied to each player's own guest key.

## Art

The ground uses the tileset from Knoflook Idle (`client/assets/art/knoflook_idle/`). `tools/make_ground_tiles.py` packs it into `client/assets/art/ground/ground_tiles.png` (with sand, rock, snow and lake-bed versions of the dirt patch); run it again after changing a tile. Each place paints its ground (grass, short grass, dirt paths, sand, rock, snow) with `GroundPaint`, and `assets/shaders/ground.gdshader` draws it in the tiles' colours, with smooth edges at any angle: hard pixels with a ragged one-pixel line of dark tufts, after the tiles' own edges (the edge and corner pieces in the sheet are no longer drawn). Built things get small grey detail textures (`client/assets/art/detail/`: planks, wood grain, bark, stone, leaves, made by `tools/make_detail_textures.py`) that tint their own colours, through `LowPoly.planks_material()`, `wood_material()`, `bark_material()`, `stone_material()` and `leaves_material()`. Lighting is flat toon shading tuned so a sunlit tile shows exactly its own colours, with 1-pixel outlines drawn over the low-resolution picture.
