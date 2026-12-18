// Checks LocationRoom's join and movement rules without a network: the room is created directly
// and given fake clients.

import { test } from "node:test";
import assert from "node:assert/strict";
import { LocationRoom, guestIdFor, RUN_SPEED } from "../src/rooms/LocationRoom.js";
import { PROTOCOL_VERSION } from "../src/protocol.js";
import { setTimeOfDay, timeOfDay } from "../src/systems/worldClock.js";

// eslint-disable-next-line @typescript-eslint/no-explicit-any
function fakeClient(sessionId: string): any {
  const sent: Array<[string, unknown]> = [];
  return { sessionId, sent, send: (type: string, data: unknown) => sent.push([type, data]) };
}

function makeRoom(): LocationRoom {
  const room = new LocationRoom();
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  (room as any).clock = { setInterval: () => ({}) };
  room.onCreate({ location: "forest_pond" });
  return room;
}

const key = (n: number) => `test-guest-key-${String(n).padStart(4, "0")}`;
const join = (room: LocationRoom, client: unknown, extra: Record<string, unknown> = {}) =>
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  room.onJoin(client as any, { location: "forest_pond", name: "Tester", guestKey: key(1), protocol: PROTOCOL_VERSION, ...extra });

test("joining puts the player at the spawn point", () => {
  const room = makeRoom();
  const client = fakeClient("a");
  join(room, client, { guestKey: key(10) });
  const player = room.state.players.get("a")!;
  assert.deepEqual([player.x, player.y, player.z], room.layout.spawn);
  assert.equal(player.name, "Tester");
  room.onLeave(client);
  assert.equal(room.state.players.size, 0);
});

test("joins are refused for old games, bad names, bad keys and double logins", () => {
  const room = makeRoom();
  assert.throws(() => join(room, fakeClient("b"), { protocol: PROTOCOL_VERSION - 1, guestKey: key(20) }), /out of date/);
  assert.throws(() => join(room, fakeClient("c"), { name: "x", guestKey: key(21) }), /3 to 16/);
  assert.throws(() => join(room, fakeClient("d"), { guestKey: "short" }), /guest key/);
  const first = fakeClient("e");
  join(room, first, { guestKey: key(22) });
  assert.throws(() => join(room, fakeClient("f"), { guestKey: key(22) }), /already playing/);
  room.onLeave(first);
  join(room, fakeClient("g"), { guestKey: key(22) }); // free again after leaving
});

test("unknown locations can't be created", () => {
  const room = new LocationRoom();
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  (room as any).clock = { setInterval: () => ({}) };
  assert.throws(() => room.onCreate({ location: "atlantis" }), /no place/);
});

test("walking speed is accepted, teleporting is refused and corrected", () => {
  const room = makeRoom();
  const client = fakeClient("h");
  join(room, client, { guestKey: key(30) });
  const [sx, sy, sz] = room.layout.spawn;
  const start = Date.now() + 10_000;
  assert.equal(room.handleMove(client, { x: sx + 0.6, y: sy, z: sz, yaw: 1 }, start), true, "a short step");
  assert.equal(room.handleMove(client, { x: sx + 0.6 + RUN_SPEED * 0.1, y: sy, z: sz, yaw: 1 }, start + 100), true, "running for 0.1 s");
  assert.equal(room.handleMove(client, { x: sx + 20, y: sy, z: sz, yaw: 1 }, start + 200), false, "20 m in 0.1 s");
  const [type, data] = client.sent.at(-1)!;
  assert.equal(type, "move_rejected");
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  assert.ok(Math.abs((data as any).x - (sx + 0.6 + RUN_SPEED * 0.1)) < 1e-9, "snapped back to the last good spot");
  assert.equal(room.handleMove(client, { x: 999, y: sy, z: sz, yaw: 1 }, start + 60_000), false, "off the map");
  assert.equal(room.handleMove(client, { x: "a", y: sy, z: sz, yaw: 1 }, start + 61_000), false, "nonsense");
});

test("guest ids are stable and don't reveal the key", () => {
  assert.equal(guestIdFor(key(1)), guestIdFor(key(1)));
  assert.notEqual(guestIdFor(key(1)), guestIdFor(key(2)));
  assert.ok(!guestIdFor(key(1)).includes("test"));
});

test("the world clock", () => {
  setTimeOfDay(23.5, 1_000_000);
  assert.ok(Math.abs(timeOfDay(1_000_000) - 23.5) < 1e-9);
  assert.ok(Math.abs(timeOfDay(1_000_000 + 60_000) - 0.5) < 1e-9, "one real minute later wraps past midnight");
});
