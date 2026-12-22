// The state every player in a location room sees. The game has a copy of this layout in
// client/core/net/location_schema.gd: field names, types and order must match exactly.

import { MapSchema, Schema, type } from "@colyseus/schema";

/** One player as everyone sees them. */
export class PlayerSchema extends Schema {
  @type("string") name = "";
  @type("number") x = 0;
  @type("number") y = 0;
  @type("number") z = 0;
  /** Facing, in radians (Godot's rotation.y of the player's visual). */
  @type("number") yaw = 0;
  /** Their character: a type from data/characters.json and two palette colours. */
  @type("string") species = "human";
  @type("uint8") body = 0;
  @type("uint8") accent = 0;
  /** 0 not fishing, 1 bobber out, 2 a fish is biting, 3 reeling one in (FishingState). */
  @type("uint8") fishing = 0;
  /** Where the bobber is, while fishing. */
  @type("number") bobberX = 0;
  @type("number") bobberZ = 0;
  /** Cosmetic item ids worn ("" = nothing), from data/cosmetics.json. */
  @type("string") hat = "";
  @type("string") face = "";
  @type("string") neck = "";
  /** The bobber they use, from data/gear.json (others see its colour). */
  @type("string") bobberStyle = "";
  /** Sitting or an emote ("" = standing): wave, cheer, dance, nap, sit_log, sit_bench, sit_edge, play_*, crouch, dash. */
  @type("string") pose = "";
  /** The achievement whose title they wear under their name ("" = none), from data/achievements.json. */
  @type("string") title = "";
  /** Hairstyle and clothes colours, for types that are dressed (data/characters.json). */
  @type("string") hair = "";
  @type("uint8") shirt = 0;
  @type("uint8") trousers = 0;
}

export class LocationState extends Schema {
  @type({ map: PlayerSchema }) players = new MapSchema<PlayerSchema>();
  /** Hours since midnight, from the server's world clock. */
  @type("number") timeOfDay = 9;
  /** clear, cloudy, rain or fog, from the server's weather (WeatherRules). */
  @type("string") weather = "clear";
  /** Which day it is for the daily requests (RequestRules day number, the server's calendar). */
  @type("number") requestDay = 0;
}
