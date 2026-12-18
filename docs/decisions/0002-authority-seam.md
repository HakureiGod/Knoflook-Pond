# 0002: The GameAuthority seam

Date: 2026-12-18 · Status: accepted

## Decision

Every outcome that has value (which fish bites, whether it is landed, money, XP, items, cosmetics)
is decided by a `GameAuthority`. Game features only send intents and react to its signals.

- `LocalAuthority`: offline play, runs the rules on the device, saves to an offline save file.
- `NetworkAuthority`: online play, forwards intents to the Colyseus server, which decides.

`GameSession.authority` holds whichever one is active.

## Why

Multiplayer can then be added without rewriting fishing, UI or world code, and online play stays
server-authoritative (a modified client cannot grant itself fish or money).

## Consequences

- Offline and online progress are separate. Nothing is imported from offline into online.
- `LocalAuthority` stays in the game permanently, so the rules exist twice (see 0001).
