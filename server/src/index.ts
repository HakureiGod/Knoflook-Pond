import { defineServer, defineRoom } from "colyseus";
import { SpikeRoom } from "./rooms/SpikeRoom";

/** Knoflook Pond multiplayer server. Start with `npm start`. */

const PORT = Number(process.env.PORT ?? 2567);

const server = defineServer({
  rooms: {
    spike_room: defineRoom(SpikeRoom),
  },
});

server.listen(PORT).then(() => {
  console.log(`Knoflook Pond server ready on ws://localhost:${PORT}`);
});
