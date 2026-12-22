import { defineServer, defineRoom } from "colyseus";
import { LocationRoom } from "./rooms/LocationRoom.js";
import { MoveRoom } from "./rooms/MoveRoom.js";
import { LOCATION_ROOM, MOVE_ROOM, PROTOCOL_VERSION } from "./protocol.js";
import { content } from "./content/shared.js";

/** Knoflook Pond multiplayer server. Start with `npm start`. */

const PORT = Number(process.env.PORT ?? 2567);

const server = defineServer({
  rooms: {
    // One room per location: players asking for the same `location` share a room.
    [LOCATION_ROOM]: defineRoom(LocationRoom).filterBy(["location"]),
    [MOVE_ROOM]: defineRoom(MoveRoom),
  },
});

server.listen(PORT).then(() => {
  LocationRoom.recordBook(); // read everyone's records from the saves now, not at the first join
  console.log(`Knoflook Pond server ready on ws://localhost:${PORT} (protocol ${PROTOCOL_VERSION}, ` +
    `${content.fish.size} fish, locations: ${[...content.layouts.keys()].join(", ")})`);
});
