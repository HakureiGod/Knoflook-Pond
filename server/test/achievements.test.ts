// Earning achievements and wearing their titles, on the server.

import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join as joinPath } from "node:path";
import { JsonProgressStore } from "../src/persistence/progressStore.js";
import { PlayerProgress } from "../src/players/progress.js";
import { LocationRoom } from "../src/rooms/LocationRoom.js";
import { PROTOCOL_VERSION } from "../src/protocol.js";
import { content } from "../src/content/shared.js";

test("achievements are earned once, bring their reward, and only earned titles can be worn", () => {
  LocationRoom.store = new JsonProgressStore(mkdtempSync(joinPath(tmpdir(), "kp-achievements-")));
  const room = new LocationRoom();
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  (room as any).clock = { setInterval: () => ({}) };
  room.onCreate({ location: "forest_pond" });
  const sent: Array<[string, any]> = []; // eslint-disable-line @typescript-eslint/no-explicit-any
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  const client = { sessionId: "a1", send: (type: string, data: unknown) => sent.push([type, data]), leave: () => {} } as any;
  room.clients.push(client);
  const join = () => room.onJoin(client, { location: "forest_pond", name: "Collector", guestKey: "test-guest-key-achieve-1", protocol: PROTOCOL_VERSION });
  const achieved = () => sent.filter(([type]) => type === "achieved").flatMap(([, data]) => data.ids);
  join();
  const progress = room.seatOf("a1")!.progress;
  room.handleTitle(client, { title: "all_pond" });
  assert.equal(room.state.players.get("a1")!.title, "", "not earned yet");
  for (const fish of content.allFish()) if (fish.locations.includes("forest_pond")) progress.recordCatch(fish.id, fish.weightKgMin, 0);
  room.saveProgress("a1");
  assert.deepEqual(achieved(), ["first_bite", "all_pond", "legendary_1"]);
  assert.ok(progress.owned.includes("lily_hat") && progress.owned.includes("star_glasses"));
  room.handleTitle(client, { title: "all_pond" });
  assert.equal(room.state.players.get("a1")!.title, "all_pond");
  assert.equal(sent.at(-1)![1].title, "all_pond");
  room.onLeave(client);

  sent.length = 0;
  join();
  assert.deepEqual(achieved(), [], "not again");
  assert.equal(room.state.players.get("a1")!.title, "all_pond", "the title is kept");
  room.handleTitle(client, { title: 5 });
  room.handleTitle(client, { title: "" });
  assert.equal(room.state.players.get("a1")!.title, "");
  room.onLeave(client);
});

test("a made-up title in a save is dropped", () => {
  const restored = PlayerProgress.fromSave({ achievements: ["first_bite"], title: "all_fish", stats: { requests: 3, hacks: 9 } }, 10, () => true);
  assert.equal(restored.title, "");
  assert.deepEqual(restored.stats, { requests: 3 });
});
