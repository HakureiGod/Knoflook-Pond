# 0003: Colyseus Godot SDK version and workarounds

Date: 2026-12-18 · Status: accepted

## Decision

- Use the official Colyseus Godot SDK **0.18.10** (GDExtension) with a **0.18** server.
- The SDK's compiled files (`client/addons/colyseus/bin/`, ~420 MB) are **not in Git**.
  `tools/install_colyseus_sdk.ps1` downloads the pinned version and checks its checksum.
- Only `client/core/net/network_client.gd` uses the SDK. It works around two SDK bugs that show
  up with Godot 4.8 (both are name clashes with methods every Godot object already has):

| SDK feature | Problem in Godot 4.8 | Workaround in NetworkClient |
| --- | --- | --- |
| `Room.connected` | SDK's `is_connected()` clashes with `Object.is_connected()`, so it is never registered | Track connection state from the `joined`, `left`, `dropped`, `reconnected` signals |
| `Colyseus.Callbacks.of()` | SDK's `get()` clashes with `Object.get()`, so add/change/remove callbacks never work | After every `state_changed`, compare watched collections with the last snapshot and emit added / changed / removed |

Godot prints two harmless errors at startup about these clashes
(`already has member 'is_connected'` and `already has member 'get'`).

## Why

Verified on 2026-12-18 with a server and two headless Godot 4.8 clients: joining, seeing each
other, movement updates, ping messages and leaving all work through `NetworkClient`.

## Follow-up

- Report both clashes upstream (colyseus/native-sdk). When a fixed SDK is released, the
  workarounds can be removed from `network_client.gd` without touching anything else.
- The state comparison is fine for small rooms (tens of players). Revisit if rooms grow large.

## Close codes and dropped connections (added 18 December 2026)

- The SDK treats close code **4010** as "may try to reconnect": it emits `dropped` (not `left`) and
  retries on its own, but only on native builds and only while the room still exists. A server
  shutdown is reported the same way, and the retries then never succeed.
- So the server closes a replaced connection with **4000** (a normal leave, reported as `left`),
  and the game handles every `dropped` itself: `NetworkAuthority` leaves that connection and
  rejoins with the same name and guest key for up to 20 seconds. This works the same on the web
  and after a server restart; the server keeps the player's progress either way.
- `NetworkClient` ignores signals from a room it already left, so a late `left` from an abandoned
  connection can't disturb the new one.
