// Codes for playing a character on another device.

import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join as joinPath } from "node:path";
import { MOVE_CODE_MINUTES, MoveCodes } from "../src/systems/moveCodes.js";
import { JsonProgressStore } from "../src/persistence/progressStore.js";
import { LocationRoom } from "../src/rooms/LocationRoom.js";
import { MoveRoom } from "../src/rooms/MoveRoom.js";
import { PROTOCOL_VERSION } from "../src/protocol.js";

const ana = { guestKey: "key-of-ana-000000000", name: "Ana", location: "quiet_lake" };

test("a code works once, however it's typed", () => {
  const codes = new MoveCodes();
  const code = codes.create(ana, 0);
  assert.match(code, /^[A-HJKMNP-Z2-9]{4}-[A-HJKMNP-Z2-9]{4}$/);
  assert.equal(codes.redeem("AAAA-AAAA", 1), null);
  assert.deepEqual(codes.redeem(` ${code.toLowerCase().replace("-", " ")} `, 1), ana);
  assert.equal(codes.redeem(code, 2), null, "used");
});

test("codes run out, and a new one replaces the old one", () => {
  const codes = new MoveCodes();
  const old = codes.create(ana, 0);
  const fresh = codes.create(ana, 1);
  assert.equal(codes.redeem(old, 2), null, "replaced");
  assert.equal(codes.redeem(fresh, 1 + MOVE_CODE_MINUTES * 60_000), null, "too old");
  for (const odd of [undefined, 5, "", {}, "x".repeat(1000)]) assert.equal(codes.redeem(odd), null);
});

test("only the real guest key gets a code, and the move room hands it over", () => {
  LocationRoom.store = new JsonProgressStore(mkdtempSync(joinPath(tmpdir(), "kp-move-")));
  const room = new LocationRoom();
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  (room as any).clock = { setInterval: () => ({}) };
  room.onCreate({ location: "forest_pond" });
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  const fake = (id: string) => { const sent: Array<[string, any]> = []; return { sent, client: { sessionId: id, send: (t: string, d: unknown) => sent.push([t, d]), leave: () => {} } as any }; };
  const phone = fake("m1");
  const guestKey = "test-guest-key-move-0001";
  room.onJoin(phone.client, { location: "forest_pond", name: "Mover", guestKey, protocol: PROTOCOL_VERSION });
  const before = phone.sent.length;
  room.handleMoveCode(phone.client, { key: "test-guest-key-of-another" }, 10_000);
  assert.equal(phone.sent.length, before, "someone else's key");
  room.handleMoveCode(phone.client, { key: guestKey }, 20_000);
  const [type, data] = phone.sent.at(-1)!;
  assert.deepEqual([type, data.minutes], ["move_code", MOVE_CODE_MINUTES]);
  room.onLeave(phone.client);

  const other = fake("m2");
  const move = new MoveRoom();
  assert.throws(() => move.onJoin(other.client, { protocol: PROTOCOL_VERSION, code: "WRONG" }), /doesn't work/);
  assert.throws(() => move.onJoin(other.client, { protocol: 1, code: data.code }), /out of date/);
  move.onJoin(other.client, { protocol: PROTOCOL_VERSION, code: data.code });
  assert.deepEqual(other.sent, [["moved", { key: guestKey, name: "Mover", location: "forest_pond" }]]);
});
