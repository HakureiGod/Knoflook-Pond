class_name Protocol
extends RefCounted
## Message names and the protocol version shared with the server (server/src/protocol.ts).
## Every message is described in docs/protocol.md.

## Must equal PROTOCOL_VERSION on the server; a mismatch is refused with "please update".
const VERSION := 1
const LOCATION_ROOM := "location"

# game -> server
const MOVE := "move"
const PING := "ping"
# server -> game
const PONG := "pong"
const MOVE_REJECTED := "move_rejected"
