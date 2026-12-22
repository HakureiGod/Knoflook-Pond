class_name Protocol
extends RefCounted
## Message names and the protocol version shared with the server (server/src/protocol.ts).
## Every message is described in docs/protocol.md.

## Must equal PROTOCOL_VERSION on the server; a mismatch is refused with "please update".
const VERSION := 16
const LOCATION_ROOM := "location"
## Trades a move code for a character (OnlineMenu).
const MOVE_ROOM := "move"

# game -> server
const MOVE := "move"
const PING := "ping"
const CAST := "cast"
const CANCEL_CAST := "cancel_cast"
const HOOK := "hook"
const REEL := "reel"
const PROBE_REPLY := "probe_reply"
const SELL := "sell"
const TRAVEL := "travel"
const CHAT := "chat"
const APPEARANCE := "appearance"
const BUY := "buy"
const EQUIP := "equip"
const POSE := "pose"
const SKIP := "skip"
const PLACE_PROP := "place_prop"
const PICKUP_PROP := "pickup_prop"
const NOTE := "note"
## Asks for the record board; the server answers with the same name.
const RECORDS := "records"
const DELIVER := "deliver"
const TITLE := "title"
## Asks for a code to play on another device; the server answers with the same name.
const MOVE_CODE := "move_code"
# server -> game
const PONG := "pong"
const MOVE_REJECTED := "move_rejected"
const PROBE := "probe"
const CAST_REFUSED := "cast_refused"
const BITE := "bite"
const BITE_MISSED := "bite_missed"
const REEL_STARTED := "reel_started"
const CATCH_RESULT := "catch_result"
const PROGRESS := "progress"
const SOLD := "sold"
const SELL_REFUSED := "sell_refused"
const KICKED := "kicked"
const TRAVEL_APPROVED := "travel_approved"
const TRAVEL_REFUSED := "travel_refused"
const CHAT_REFUSED := "chat_refused"
const BOUGHT := "bought"
const BUY_REFUSED := "buy_refused"
const SKIP_REFUSED := "skip_refused"
const PROP_REFUSED := "prop_refused"
const DELIVERED := "delivered"
const DELIVER_REFUSED := "deliver_refused"
const ACHIEVED := "achieved"
const MOVED := "moved"
# server -> everyone in the room
const CAUGHT := "caught"
const SKIPPED := "skipped"
const PROPS := "props"
# server -> game, on every change
const CONTEST := "contest"
