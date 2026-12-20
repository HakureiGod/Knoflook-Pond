// The record board's memory (systems/records.ts) and the `records` message.

import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join as joinPath } from "node:path";
import { RecordBook } from "../src/systems/records.js";
import { JsonProgressStore, SAVE_VERSION } from "../src/persistence/progressStore.js";
import { PlayerProgress } from "../src/players/progress.js";
import { LocationRoom, RECORDS_MIN_GAP_MS } from "../src/rooms/LocationRoom.js";
import { PROTOCOL_VERSION } from "../src/protocol.js";

const ORDER = ["perch", "roach", "carp"];

test("the book keeps each player's latest name, skips and journal", () => {
  const book = new RecordBook();
  book.update("a1", "Ana", 7, { perch: { count: 2, heaviest_kg: 0.5, first_at: 1 } });
  book.update("b2", "Bo", 3, { perch: { count: 1, heaviest_kg: 0.9, first_at: 1 }, roach: { count: 4, heaviest_kg: 0.2 } });
  book.update("a1", "Ana Banana", 8, { perch: { count: 3, heaviest_kg: 0.6 } });
  const seenByAna = book.boardFor("a1", ORDER);
  assert.equal(seenByAna.players, 2);
  assert.deepEqual(seenByAna.skips.map((r) => [r.name, r.value, r.mine]), [["Ana Banana", 8, true], ["Bo", 3, false]]);
  assert.deepEqual(seenByAna.fish.map((f) => [f.fish, f.name, f.kg]), [["perch", "Bo", 0.9], ["roach", "Bo", 0.2]]);
  assert.deepEqual(seenByAna.me, { kinds: { rank: 2, value: 1 }, skips: { rank: 1, value: 8 }, caught: { rank: 2, value: 3 }, fish_records: 0 });
  assert.deepEqual(book.boardFor("nobody", ORDER).me, {}, "a stranger has no places");
});

test("broken journal entries are left out", () => {
  const book = new RecordBook();
  book.update("a1", "Ana", -4, { perch: { count: 0, heaviest_kg: 1 }, roach: { count: 1, heaviest_kg: -1 }, carp: "big", pike: null });
  const seen = book.boardFor("a1", ORDER);
  assert.deepEqual(seen.fish, []);
  assert.deepEqual(seen.me, { kinds: { rank: 0, value: 0 }, skips: { rank: 0, value: 0 }, caught: { rank: 0, value: 0 }, fish_records: 0 });
});

test("the book starts from the saves", () => {
  const store = new JsonProgressStore(mkdtempSync(joinPath(tmpdir(), "kp-records-")));
  const progress = new PlayerProgress(10);
  progress.bestSkips = 11;
  progress.recordCatch("carp", 3.25, 100);
  store.save({ version: SAVE_VERSION, guestId: "0123456789abcdef", name: "Saved Sam", progress: progress.toSave(), savedAt: 1 });
  assert.equal(store.list().length, 1);
  const book = new RecordBook(store.list());
  const seen = book.boardFor("0123456789abcdef", ORDER);
  assert.deepEqual(seen.fish, [{ fish: "carp", kg: 3.25, name: "Saved Sam", mine: true }]);
  assert.equal(seen.me.skips?.value, 11);
});

test("the records message answers with the board, at most once a second", () => {
  LocationRoom.store = new JsonProgressStore(mkdtempSync(joinPath(tmpdir(), "kp-records-room-")));
  const room = new LocationRoom();
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  (room as any).clock = { setInterval: () => ({}) };
  room.onCreate({ location: "forest_pond" });
  const sent: Array<[string, any]> = []; // eslint-disable-line @typescript-eslint/no-explicit-any
  const client = { sessionId: "r1", send: (type: string, data: unknown) => sent.push([type, data]), leave: () => {} };
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  room.onJoin(client as any, { location: "forest_pond", name: "Recorder", guestKey: "test-guest-key-records-1", protocol: PROTOCOL_VERSION });
  room.seatOf("r1")!.progress.bestSkips = 5;
  room.saveProgress("r1");
  room.handleRecords(client as never, 10_000);
  const answer = sent.at(-1)!;
  assert.equal(answer[0], "records");
  assert.deepEqual(answer[1].skips, [{ name: "Recorder", value: 5, mine: true }]);
  assert.equal(answer[1].me.skips.rank, 1);
  const count = sent.length;
  room.handleRecords(client as never, 10_000 + RECORDS_MIN_GAP_MS - 1);
  assert.equal(sent.length, count, "too soon");
  room.handleRecords(client as never, 10_000 + RECORDS_MIN_GAP_MS);
  assert.equal(sent.length, count + 1);
  room.onLeave(client as never);
});
