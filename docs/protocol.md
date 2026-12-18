# Protocol

Every message between the game and the server, one row each. Names live in
`client/core/net/protocol.gd` and `server/src/protocol.ts`; the room state layout in
`client/core/net/location_schema.gd` and `server/src/schema/LocationState.ts`.

Protocol version: **1**. Bump it on both sides when a message or the state changes in a way an
older game can't handle; the server then refuses older games with "please update".

## Joining

The game joins the room `location` with these options. Players asking for the same `location`
share a room (up to 50 players).

| Option | Type | Rule |
| --- | --- | --- |
| `location` | string | A built location from `locations.json` (refused: 4005) |
| `name` | string | 3 to 16 letters, numbers and spaces, no slurs (refused: 4002) |
| `guestKey` | string | 16 to 64 of `A-Z a-z 0-9 _ -`, a secret made once per device (refused: 4004); one game per key (refused: 4003) |
| `protocol` | number | Must equal the server's protocol version (refused: 4001) |

## Room state (everyone in the room sees it)

| Field | Type | Meaning |
| --- | --- | --- |
| `players` | map of player | Everyone here, by session id |
| `players.*.name` | string | Display name |
| `players.*.x`, `y`, `z` | number | Position (feet), metres |
| `players.*.yaw` | number | Facing, radians (the player visual's `rotation.y`) |
| `players.*.color` | uint8 | Index into the game's player colour palette (0 to 7) |
| `timeOfDay` | number | Hours since midnight, from the server's world clock (updated every second) |

## Messages

| Message | Direction | Data | What happens |
| --- | --- | --- | --- |
| `move` | game → server | `{x, y, z, yaw}` | About 10 per second while moving, 1 per second while still. Accepted if reachable at running speed (6.5 m/s, with leeway) and inside the location. |
| `move_rejected` | server → game | `{x, y, z}` | The last accepted position; the game puts the player back there. |
| `ping` | game → server | `{t}` | Every 2 seconds, `t` = the game's clock in ms. |
| `pong` | server → game | `{t}` | The same `t`, so the game can show the round trip. |

The server disconnects a game that sends more than 40 messages per second.
