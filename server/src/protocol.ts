// Message names and the protocol version shared with the game (client/core/net/protocol.gd).
// Every message is described in docs/protocol.md.

/** Bump when a message or the room state changes in a way old games can't handle. */
export const PROTOCOL_VERSION = 17;

/** The room the game joins, one per location (split by the `location` join option). */
export const LOCATION_ROOM = "location";
/** The room that trades a move code for a character. */
export const MOVE_ROOM = "move";

export const Msg = {
  // game -> server
  move: "move",
  ping: "ping",
  cast: "cast",
  cancelCast: "cancel_cast",
  hook: "hook",
  reel: "reel",
  probeReply: "probe_reply",
  sell: "sell",
  travel: "travel",
  chat: "chat",
  appearance: "appearance",
  buy: "buy",
  equip: "equip",
  pose: "pose",
  skip: "skip",
  placeProp: "place_prop",
  pickupProp: "pickup_prop",
  note: "note",
  records: "records",
  deliver: "deliver",
  title: "title",
  moveCode: "move_code", // answered with the same name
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
  sold: "sold",
  sellRefused: "sell_refused",
  kicked: "kicked",
  travelApproved: "travel_approved",
  travelRefused: "travel_refused",
  chatRefused: "chat_refused",
  bought: "bought",
  buyRefused: "buy_refused",
  skipRefused: "skip_refused",
  propRefused: "prop_refused",
  delivered: "delivered",
  deliverRefused: "deliver_refused",
  achieved: "achieved",
  moved: "moved",
  // server -> everyone in the room
  caught: "caught",
  skipped: "skipped",
  props: "props",
  // server -> game, on every change
  contest: "contest",
} as const;

/** Close code for a connection replaced by a newer join with the same guest key. 4000 is Colyseus's
 *  normal "left" code; 4010 would mean "may try to reconnect" and make the SDK retry. */
export const KICKED_CLOSE_CODE = 4000;

/** Join refusals (the game shows the message). */
export const JoinError = {
  outdated: 4001,
  badName: 4002,
  alreadyPlaying: 4003, // no longer used: a second join takes over (see LocationRoom)
  badGuestKey: 4004,
  unknownLocation: 4005,
  locationLocked: 4006,
  badMoveCode: 4007,
} as const;
