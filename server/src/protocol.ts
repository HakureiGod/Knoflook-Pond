// Message names and the protocol version shared with the game (client/core/net/protocol.gd).
// Every message is described in docs/protocol.md.

/** Bump when a message or the room state changes in a way old games can't handle. */
export const PROTOCOL_VERSION = 2;

/** The room the game joins, one per location (split by the `location` join option). */
export const LOCATION_ROOM = "location";

export const Msg = {
  // game -> server
  move: "move",
  ping: "ping",
  cast: "cast",
  cancelCast: "cancel_cast",
  hook: "hook",
  reel: "reel",
  probeReply: "probe_reply",
  // server -> game
  pong: "pong",
  moveRejected: "move_rejected",
  probe: "probe",
  castRefused: "cast_refused",
  bite: "bite",
  biteMissed: "bite_missed",
  reelStarted: "reel_started",
  catchResult: "catch_result",
  progress: "progress",
  // server -> everyone in the room
  caught: "caught",
} as const;

/** Join refusals (the game shows the message). */
export const JoinError = {
  outdated: 4001,
  badName: 4002,
  alreadyPlaying: 4003,
  badGuestKey: 4004,
  unknownLocation: 4005,
} as const;
