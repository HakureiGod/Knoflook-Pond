import { defineServer, defineRoom } from "colyseus";
import { SpikeRoom } from "./rooms/SpikeRoom.js";
import { LocationRoom } from "./rooms/LocationRoom.js";
import { LOCATION_ROOM, PROTOCOL_VERSION } from "./protocol.js";
import { content } from "./content/shared.js";

/** Knoflook Pond multiplayer server. Start with `npm start`. */

const PORT = Number(process.env.PORT ?? 2567);

const server = defineServer({
  rooms: {
    // One room per location: players asking for the same `location` share a room.
    [LOCATION_ROOM]: defineRoom(LocationRoom).filterBy(["location"]),
    // Milestone 0 connection test (removed later in Milestone 4).
    spike_room: defineRoom(SpikeRoom),
  },
});

server.listen(PORT).then(() => {
  console.log(`Knoflook Pond server ready on ws://localhost:${PORT} (protocol ${PROTOCOL_VERSION}, ` +
    `${content.fish.size} fish, locations: ${[...content.layouts.keys()].join(", ")})`);
});
