# Knoflook Pond

A cozy, relaxing multiplayer fishing game made with Godot 4.8.

Status: **0.0.3-alpha**, Milestone 0 (foundation). Nothing is playable yet.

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

## Key ideas (short version)

- **The game never decides outcomes itself.** Features ask `GameSession.authority` (a `GameAuthority`).
  Offline that is `LocalAuthority`; online it will be `NetworkAuthority`, talking to the server.
- **Game data lives once**, as JSON in `client/data/`. Code looks things up by ID: `ContentDB.fish(&"pike")`.
- **Offline and online progress are separate** save files. Nothing crosses between them.

See `docs/conventions.md` before writing code.

## Version numbers

`MAJOR.MINOR.PATCH-stage`, set in `client/project.godot` (`config/version`).
During alpha: PATCH goes up for small changes and fixes, MINOR goes up when a milestone is finished.
