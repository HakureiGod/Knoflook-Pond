# 0001: Technology stack

Date: 2026-12-18 · Status: accepted

## Decision

- **Engine:** Godot 4.8 (pinned; upgrade only between milestones), GDScript with static typing.
- **Renderer:** Compatibility (OpenGL ES 3 / WebGL 2) on every platform: PC, web and Android.
- **Multiplayer:** Colyseus (Node.js, TypeScript), reached through our own `NetworkClient` wrapper
  because the official Godot SDK is still in beta.
- **Persistence:** SQLite on the game server at first, behind a `Repository` interface. Supabase is
  an option once real accounts are needed (decided at Milestone 5).
- **Hosting:** PC during development; Raspberry Pi 3 behind a Cloudflare Tunnel for the alpha.
- **Distribution:** itch.io (web, Windows/Linux, Android APK).

## Why

Free, light enough for a Raspberry Pi, and every part exports to all three platforms.
Colyseus gives rooms, state sync and reconnection without writing them ourselves.

## Cost we accept

Rules that decide outcomes exist in GDScript (offline) and TypeScript (server).
We keep that small: numbers live in shared JSON, and both sides run the same test cases.

## Plan B

If the Colyseus Godot SDK fails the Milestone 0 test, use a headless Godot server behind the
same `GameAuthority` seam.
