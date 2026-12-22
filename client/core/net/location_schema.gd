class_name LocationSchema
extends RefCounted
## The game's copy of the location room's state layout (server/src/schema/LocationState.ts).
## Field names, types and order must match the server exactly.


class PlayerSchema extends Colyseus.Schema:
	static func definition() -> Array:
		return [
			Colyseus.Schema.Field.new("name", Colyseus.Schema.STRING),
			Colyseus.Schema.Field.new("x", Colyseus.Schema.NUMBER),
			Colyseus.Schema.Field.new("y", Colyseus.Schema.NUMBER),
			Colyseus.Schema.Field.new("z", Colyseus.Schema.NUMBER),
			Colyseus.Schema.Field.new("yaw", Colyseus.Schema.NUMBER),
			Colyseus.Schema.Field.new("species", Colyseus.Schema.STRING),
			Colyseus.Schema.Field.new("body", Colyseus.Schema.UINT8),
			Colyseus.Schema.Field.new("accent", Colyseus.Schema.UINT8),
			Colyseus.Schema.Field.new("fishing", Colyseus.Schema.UINT8),
			Colyseus.Schema.Field.new("bobberX", Colyseus.Schema.NUMBER),
			Colyseus.Schema.Field.new("bobberZ", Colyseus.Schema.NUMBER),
			Colyseus.Schema.Field.new("hat", Colyseus.Schema.STRING),
			Colyseus.Schema.Field.new("face", Colyseus.Schema.STRING),
			Colyseus.Schema.Field.new("neck", Colyseus.Schema.STRING),
			Colyseus.Schema.Field.new("bobberStyle", Colyseus.Schema.STRING),
			Colyseus.Schema.Field.new("pose", Colyseus.Schema.STRING),
			Colyseus.Schema.Field.new("title", Colyseus.Schema.STRING),
			Colyseus.Schema.Field.new("hair", Colyseus.Schema.STRING),
			Colyseus.Schema.Field.new("shirt", Colyseus.Schema.UINT8),
			Colyseus.Schema.Field.new("trousers", Colyseus.Schema.UINT8),
		]


class RoomState extends Colyseus.Schema:
	static func definition() -> Array:
		return [
			Colyseus.Schema.Field.new("players", Colyseus.Schema.MAP, PlayerSchema),
			Colyseus.Schema.Field.new("timeOfDay", Colyseus.Schema.NUMBER),
			Colyseus.Schema.Field.new("weather", Colyseus.Schema.STRING),
			Colyseus.Schema.Field.new("requestDay", Colyseus.Schema.NUMBER),
		]
