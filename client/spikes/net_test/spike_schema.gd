class_name SpikeSchema
extends RefCounted
## Client-side copy of the test room's state layout (server/src/rooms/SpikeRoom.ts).
## Field names and types must match the server exactly.


class PlayerState extends Colyseus.Schema:
	static func definition() -> Array:
		return [
			Colyseus.Schema.Field.new("name", Colyseus.Schema.STRING),
			Colyseus.Schema.Field.new("x", Colyseus.Schema.NUMBER),
			Colyseus.Schema.Field.new("y", Colyseus.Schema.NUMBER),
		]


class RoomState extends Colyseus.Schema:
	static func definition() -> Array:
		return [
			Colyseus.Schema.Field.new("players", Colyseus.Schema.MAP, PlayerState),
		]
