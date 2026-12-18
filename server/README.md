# Server

The Knoflook Pond multiplayer server: [Colyseus](https://colyseus.io) 0.18 on Node.js, written in TypeScript.

Rooms: `location`, one per fishing location (up to 50 players: join checks, positions, the world
clock, and fishing decided in `src/systems/fishing.ts`; see `docs/protocol.md`). It also has the
game's rules in `src/rules/` (a TypeScript copy of `client/core/rules/`, reading `client/data/`),
and location layouts in `src/content/layouts.ts` (where spots, stalls and water are, from
`client/data/layouts/`).
Online progress (bag, coins, XP) is saved per player in `saves/` (one JSON file each; git ignores the
folder), and selling happens at the stall. Players travel between location rooms with `travel`
(level checked here, and again when joining a room). `start_server_dev.bat` starts it with
`KP_DEV_UNLOCKS=1`, which also accepts the game's Shift+E "skip the level" shortcut; never use it for a
server other people play on. The weather is picked from a random seed each time the server starts;
set `KP_WEATHER_SEED=<number>` to get the same weather every run (handy for testing rain fish).

## Run (easiest)

Double-click **`start_server.bat`** in this folder. The first time it installs the packages.

## Run from a terminal

```
cd server
npm install
npm start
```

In PowerShell, if `npm` says running scripts is disabled, use `npm.cmd install` and `npm.cmd start`
or use Command Prompt (`cmd`) instead.

The server listens on `ws://localhost:2567` and restarts by itself when you save a file.
Stop it with **Ctrl+C**.

The first time, Windows may ask whether Node.js may use the network: allow it for **private** networks.

## Run the tests

```
npm test
```

They check that the server's rules give exactly the same answers as the game's
(`client/tests/vectors/rule_vectors.json`).

## Check types

```
npm run check
```
