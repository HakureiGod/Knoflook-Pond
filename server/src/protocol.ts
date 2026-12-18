// Message names and the protocol version shared with the game (client/core/net/protocol.gd).
// Every message is described in docs/protocol.md.

/** Bump when a message or the room state changes in a way old games can't handle. */
export const PROTOCOL_VERSION = 1;

/** The room the game joins, one per location (split by the `location` join option). */
export const LOCATION_ROOM = "location";

export const Msg = {
  // game -> server
  move: "move",
  ping: "ping",
  // server -> game
  pong: "pong",
  moveRejected: "move_rejected",
} as const;

/** Join refusals (the game shows the message). */
export const JoinError = {
  outdated: 4001,
  badName: 4002,
  alreadyPlaying: 4003,
  badGuestKey: 4004,
  unknownLocation: 4005,
} as const;
