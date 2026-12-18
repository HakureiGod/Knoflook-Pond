import { Room, Client } from "colyseus";
import { Schema, MapSchema, type } from "@colyseus/schema";

/**
 * Milestone 0 connection test room.
 * Every client sees every player as a dot; positions are checked so a client cannot teleport.
 * Throwaway: replaced by LocationRoom in Milestone 4.
 */

/** One connected player, as every client sees it. */
export class PlayerState extends Schema {
  @type("string") name = "";
  @type("number") x = 0;
  @type("number") y = 0;
}

export class SpikeState extends Schema {
  @type({ map: PlayerState }) players = new MapSchema<PlayerState>();
}

/** Side length of the square test area, in units. */
const AREA = 400;
/** Largest move accepted in one message. Clients send ~10 moves a second. */
const MAX_STEP = 40;

export class SpikeRoom extends Room {
  maxClients = 16;
  state = new SpikeState();

  messages = {
    move: (client: Client, data: { x?: unknown; y?: unknown }) => {
      const player = this.state.players.get(client.sessionId);
      if (!player || typeof data?.x !== "number" || typeof data?.y !== "number") return;
      const x = clamp(data.x, 0, AREA);
      const y = clamp(data.y, 0, AREA);
      if (Math.hypot(x - player.x, y - player.y) > MAX_STEP) return; // too far in one step: ignore
      player.x = x;
      player.y = y;
    },
    // Echo the client's timestamp back so it can measure the round trip.
    ping: (client: Client, data: { t?: unknown }) => {
      client.send("pong", { t: typeof data?.t === "number" ? data.t : 0 });
    },
  };

  onJoin(client: Client, options: { name?: unknown }) {
    const player = new PlayerState();
    player.name = String(options?.name ?? "Player").slice(0, 16);
    player.x = 50 + Math.random() * (AREA - 100);
    player.y = 50 + Math.random() * (AREA - 100);
    this.state.players.set(client.sessionId, player);
    console.log(`${player.name} joined (${client.sessionId}), ${this.state.players.size} online`);
  }

  onLeave(client: Client) {
    this.state.players.delete(client.sessionId);
    console.log(`${client.sessionId} left, ${this.state.players.size} online`);
  }
}

function clamp(value: number, min: number, max: number): number {
  return Math.min(max, Math.max(min, value));
}
