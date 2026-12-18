// One fishing location shared by up to 50 players: who is here, where they stand, and the time
// of day. Joining checks the game version, the player's name and their guest key; moving checks
// speed and the location's edges. Fishing, selling and travel join this room in later steps.

import { createHash } from "node:crypto";
import { Room, ServerError, type Client } from "colyseus";
import { LocationState, PlayerSchema } from "../schema/LocationState.js";
import { JoinError, Msg, PROTOCOL_VERSION } from "../protocol.js";
import { checkName } from "../players/names.js";
import { timeOfDay } from "../systems/worldClock.js";
import { content } from "../content/shared.js";
import { isInBounds, type Layout } from "../content/layouts.js";

/** The game's running speed (client/features/player/player.gd RUN_SPEED), in m/s. */
export const RUN_SPEED = 6.5;
/** Leeway on top of the running speed, for network hiccups that bunch moves together. */
const SPEED_LEEWAY = 1.5;
const DISTANCE_LEEWAY = 0.75;
const MIN_Y = -5;
const MAX_Y = 30;
/** Number of player colours in the game's palette (client/features/multiplayer/remote_players.gd). */
export const COLOR_COUNT = 8;

/** Guest ids of everyone online, across all rooms (one game per guest key). */
const onlineGuests = new Set<string>();

interface Seat {
  guestId: string;
  lastX: number;
  lastY: number;
  lastZ: number;
  lastMoveAt: number;
}

export interface JoinOptions {
  location?: unknown;
  name?: unknown;
  guestKey?: unknown;
  protocol?: unknown;
}

/** A short public id from the secret guest key (the key itself never leaves the server). */
export function guestIdFor(guestKey: string): string {
  return createHash("sha256").update(guestKey).digest("hex").slice(0, 16);
}

export class LocationRoom extends Room {
  maxClients = 50;
  maxMessagesPerSecond = 40;
  state = new LocationState();

  locationId = "";
  layout!: Layout;
  private seats = new Map<string, Seat>();

  messages = {
    [Msg.move]: (client: Client, data: { x?: unknown; y?: unknown; z?: unknown; yaw?: unknown }) => {
      this.handleMove(client, data);
    },
    [Msg.ping]: (client: Client, data: { t?: unknown }) => {
      client.send(Msg.pong, { t: typeof data?.t === "number" ? data.t : 0 });
    },
  };

  onCreate(options: JoinOptions) {
    this.locationId = String(options?.location ?? "");
    const layout = content.layouts.get(this.locationId);
    if (!layout) throw new ServerError(JoinError.unknownLocation, `There is no place called '${this.locationId}'.`);
    this.layout = layout;
    this.state.timeOfDay = timeOfDay();
    this.clock.setInterval(() => {
      this.state.timeOfDay = timeOfDay();
    }, 1000);
  }

  onJoin(client: Client, options: JoinOptions) {
    if (options?.protocol !== PROTOCOL_VERSION) {
      throw new ServerError(JoinError.outdated, "Your game is out of date. Please update it.");
    }
    const name = checkName(options?.name);
    if (!name.ok) throw new ServerError(JoinError.badName, name.reason);
    const key = typeof options?.guestKey === "string" ? options.guestKey : "";
    if (!/^[A-Za-z0-9_-]{16,64}$/.test(key)) throw new ServerError(JoinError.badGuestKey, "Your guest key is invalid.");
    const guestId = guestIdFor(key);
    if (onlineGuests.has(guestId)) throw new ServerError(JoinError.alreadyPlaying, "You are already playing in another window.");
    onlineGuests.add(guestId);

    const player = new PlayerSchema();
    player.name = name.name;
    [player.x, player.y, player.z] = this.layout.spawn;
    player.color = parseInt(guestId.slice(0, 2), 16) % COLOR_COUNT;
    this.state.players.set(client.sessionId, player);
    this.seats.set(client.sessionId, { guestId, lastX: player.x, lastY: player.y, lastZ: player.z, lastMoveAt: Date.now() });
    console.log(`${player.name} joined ${this.locationId} (${this.state.players.size} here)`);
  }

  onLeave(client: Client) {
    const seat = this.seats.get(client.sessionId);
    if (seat) onlineGuests.delete(seat.guestId);
    this.seats.delete(client.sessionId);
    const player = this.state.players.get(client.sessionId);
    if (!player) return; // the join was refused, so there is nothing to clean up
    this.state.players.delete(client.sessionId);
    console.log(`${player.name} left ${this.locationId} (${this.state.players.size} here)`);
  }

  /** Accepts a position if it is reachable at running speed and inside the location. */
  handleMove(client: Client, data: { x?: unknown; y?: unknown; z?: unknown; yaw?: unknown }, now = Date.now()): boolean {
    const player = this.state.players.get(client.sessionId);
    const seat = this.seats.get(client.sessionId);
    if (!player || !seat) return false;
    const { x, y, z, yaw } = data ?? {};
    if (![x, y, z, yaw].every((v) => typeof v === "number" && Number.isFinite(v))) return false;
    const nx = x as number, ny = y as number, nz = z as number;
    const seconds = Math.max((now - seat.lastMoveAt) / 1000, 0.05);
    const distance = Math.hypot(nx - seat.lastX, nz - seat.lastZ);
    const reachable = distance <= RUN_SPEED * SPEED_LEEWAY * seconds + DISTANCE_LEEWAY;
    if (!reachable || !isInBounds(this.layout, nx, nz) || ny < MIN_Y || ny > MAX_Y) {
      client.send(Msg.moveRejected, { x: seat.lastX, y: seat.lastY, z: seat.lastZ });
      return false;
    }
    seat.lastX = nx;
    seat.lastY = ny;
    seat.lastZ = nz;
    seat.lastMoveAt = now;
    player.x = nx;
    player.y = ny;
    player.z = nz;
    player.yaw = yaw as number;
    return true;
  }
}
