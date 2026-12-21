// Handing daily requests over at the stalls (the `deliver` message).

import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join as joinPath } from "node:path";
import { JsonProgressStore } from "../src/persistence/progressStore.js";
import { PlayerProgress } from "../src/players/progress.js";
import { LocationRoom } from "../src/rooms/LocationRoom.js";
import { PROTOCOL_VERSION } from "../src/protocol.js";
import { dayNumber, requestsFor } from "../src/rules/requestRules.js";
import { content } from "../src/content/shared.js";

test("a request is filled once a day, at the right stall, with the lightest fish", () => {
  LocationRoom.store = new JsonProgressStore(mkdtempSync(joinPath(tmpdir(), "kp-requests-")));
  const room = new LocationRoom();
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  (room as any).clock = { setInterval: () => ({}) };
  room.onCreate({ location: "forest_pond" });
  assert.equal(room.state.requestDay, dayNumber(new Date()));
  const sent: Array<[string, any]> = []; // eslint-disable-line @typescript-eslint/no-explicit-any
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  const client = { sessionId: "q1", send: (type: string, data: unknown) => sent.push([type, data]), leave: () => {} } as any;
  room.onJoin(client, { location: "forest_pond", name: "Helper", guestKey: "test-guest-key-requests-1", protocol: PROTOCOL_VERSION });
  const seat = room.seatOf("q1")!;
  const now = new Date(2026, 11, 22, 12);
  const day = dayNumber(now);
  const request = requestsFor(day, content.requests, content.allFish(), content.settings).find((r) => r.keeper === "stall")!;
  const deliver = (data: unknown, at = now) => room.handleDeliver(client, data as never, at);
  const refusal = () => { const [type, data] = sent.at(-1)!; return type === "deliver_refused" ? data.reason : type; };

  for (let i = 0; i < request.count + 1; i++) seat.progress.addFish(request.fish, 2 - i * 0.1, 0);
  deliver({ keeper: "stall", day });
  assert.match(refusal(), /Walk up/, "not from across the pond");
  const stall = room.layout.areas.find((a) => a.kind === "stall")!;
  [seat.lastX, seat.lastZ] = [stall.center[0], stall.center[2]];
  deliver({ keeper: "stall", day: day - 1 });
  assert.match(refusal(), /new request/, "yesterday's request");
  deliver({ keeper: "general_stall", day });
  assert.match(refusal(), /Walk up/, "another stall's request");
  const before = sent.length;
  deliver({ keeper: "nobody", day });
  assert.equal(sent.length, before, "unknown keepers are ignored");

  deliver({ keeper: "stall", day });
  assert.deepEqual(sent.at(-1), ["delivered", { keeper: "stall", coins: request.coins, xp: request.xp, new_level: 0 }]);
  assert.equal(seat.progress.money, request.coins);
  assert.deepEqual(seat.progress.bag.map((f) => f.weightKg), [2], "the heaviest stays");

  for (let i = 0; i < request.count; i++) seat.progress.addFish(request.fish, 1, 0);
  deliver({ keeper: "stall", day });
  assert.match(refusal(), /already/, "once a day");
  assert.deepEqual(PlayerProgress.fromSave(seat.progress.toSave(), 10, () => true).requests, { day, done: ["stall"] }, "saved");
  deliver({ keeper: "stall", day: day + 1 }, new Date(2026, 11, 23, 0, 1));
  assert.ok(!/already/.test(refusal()), "a new day, a new request");
  room.onLeave(client);
});
