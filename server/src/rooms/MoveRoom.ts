// Where a device trades a move code for a character: join with {protocol, code}, get one `moved`
// message with the guest key, leave. See systems/moveCodes.ts.

import { Room, ServerError, type Client } from "colyseus";
import { JoinError, Msg, PROTOCOL_VERSION } from "../protocol.js";
import { moveCodes } from "../systems/moveCodes.js";

export class MoveRoom extends Room {
  maxClients = 20;

  onJoin(client: Client, options: { protocol?: unknown; code?: unknown }) {
    if (options?.protocol !== PROTOCOL_VERSION) throw new ServerError(JoinError.outdated, "Your game is out of date. Please update it.");
    const character = moveCodes.redeem(options?.code);
    if (!character) throw new ServerError(JoinError.badMoveCode, "That code doesn't work. It may be used or older than 10 minutes: get a new one.");
    client.send(Msg.moved, { key: character.guestKey, name: character.name, location: character.location });
    console.log(`${character.name} moved to another device`);
  }
}
