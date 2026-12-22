// Fishing contests: when they run, the standings, the prizes, and paying out in a room.

import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join as joinPath } from "node:path";
import { Contest } from "../src/systems/contest.js";
import { JsonProgressStore } from "../src/persistence/progressStore.js";
import { LocationRoom } from "../src/rooms/LocationRoom.js";
import { PROTOCOL_VERSION } from "../src/protocol.js";
import { content } from "../src/content/shared.js";

const MIN = 60_000;
const settings = { everyMinutes: 30, minutes: 10, announceSeconds: 60, kinds: ["biggest" as const, "most" as const], prizes: [200, 100, 50],
  takingPart: 20, alone: 30, coinsFactor: { lake: 1.5 }, trophy: "golden_cup" };
const HOUR = 1000 * 60 * MIN; // on the hour, an even half hour: "biggest"

test("a contest is announced, runs ten minutes and ends, every half hour", () => {
  const contest = new Contest(settings, "pond");
  assert.equal(contest.update(HOUR - 5 * MIN), "");
  assert.equal(contest.update(HOUR - MIN), "soon");
  assert.equal(contest.endsAt, HOUR);
  assert.equal(contest.kind, "biggest");
  assert.equal(contest.update(HOUR - 1), "");
  assert.equal(contest.update(HOUR), "on");
  assert.equal(contest.update(HOUR + 10 * MIN - 1), "");
  assert.equal(contest.update(HOUR + 10 * MIN), "over");
  assert.equal(contest.update(HOUR + 10 * MIN + 1), "", "over once");
  assert.equal(contest.update(HOUR + 29.5 * MIN), "soon");
  assert.equal(contest.kind, "most", "the kinds take turns");
});

test("walking into an empty place starts a contest that's still going, but not in its last two minutes", () => {
  assert.equal(new Contest(settings, "pond").update(HOUR + 7 * MIN), "on");
  assert.equal(new Contest(settings, "pond").update(HOUR + 9 * MIN), "");
});

test("the heaviest fish wins, the first to get there wins a tie, and leavers drop out", () => {
  const contest = new Contest(settings, "lake");
  assert.equal(contest.landed("a", "Ana", "carp", 3, HOUR - 1), false, "before it starts");
  contest.update(HOUR);
  assert.equal(contest.landed("a", "Ana", "carp", 3, HOUR + 1), true);
  assert.equal(contest.landed("a", "Ana", "carp", 2, HOUR + 2), false, "a lighter one changes nothing");
  contest.landed("b", "Bo", "carp", 3, HOUR + 3);
  contest.landed("c", "Cy", "eel", 1, HOUR + 4);
  contest.landed("d", "Di", "sturgeon", 40, HOUR + 5);
  contest.landed("e", "Ed", "carp", 0.5, HOUR + 6);
  contest.update(HOUR + 10 * MIN);
  assert.equal(contest.landed("e", "Ed", "carp", 9, HOUR + 10 * MIN), false, "too late");
  const { payouts } = contest.finish(new Set(["a", "b", "c", "e"]));
  assert.deepEqual(payouts, [
    { guestId: "a", rank: 1, coins: 300, win: true }, { guestId: "b", rank: 2, coins: 150, win: false },
    { guestId: "c", rank: 3, coins: 75, win: false }, { guestId: "e", rank: 4, coins: 30, win: false }]);
});

test("fishing alone earns a little, but isn't a win", () => {
  const contest = new Contest(settings, "pond");
  contest.update(HOUR + 30 * MIN);
  contest.landed("a", "Ana", "perch", 1, HOUR + 31 * MIN);
  contest.landed("a", "Ana", "perch", 1, HOUR + 32 * MIN);
  assert.equal(contest.standings()[0].value, 2, "counting fish");
  contest.update(HOUR + 40 * MIN);
  assert.deepEqual(contest.finish(new Set(["a"])).payouts, [{ guestId: "a", rank: 1, coins: 30, win: false }]);
});

test("the room pays the winner coins, the cup and the medal", () => {
  LocationRoom.store = new JsonProgressStore(mkdtempSync(joinPath(tmpdir(), "kp-contest-")));
  const room = new LocationRoom();
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  (room as any).clock = { setInterval: () => ({}) };
  room.onCreate({ location: "forest_pond" });
  const sent: Record<string, Array<[string, any]>> = { c1: [], c2: [] }; // eslint-disable-line @typescript-eslint/no-explicit-any
  for (const id of ["c1", "c2"]) {
    // eslint-disable-next-line @typescript-eslint/no-explicit-any
    const client = { sessionId: id, send: (type: string, data: unknown) => sent[id].push([type, data]), leave: () => {} } as any;
    room.clients.push(client);
    room.onJoin(client, { location: "forest_pond", name: `Player ${id}`, guestKey: `test-guest-key-contest-${id}`, protocol: PROTOCOL_VERSION });
  }
  const start = Math.ceil(Date.now() / (30 * MIN)) * 30 * MIN;
  room.contest = new Contest(content.contests, "forest_pond");
  room.updateContest(start);
  assert.equal(sent.c1.at(-1)![1].phase, "on");
  room.contest.landed(room.seatOf("c1")!.guestId, "One", "pike", 5, start + 1);
  room.contest.landed(room.seatOf("c2")!.guestId, "Two", "perch", 1, start + 2);
  room.contest.landed(room.seatOf("c1")!.guestId, "One", "pike", 6, start + 3);
  room.updateContest(start + 10 * MIN);
  const winner = room.seatOf("c1")!.progress;
  assert.equal(winner.money, 200);
  assert.ok(winner.ownedProps.includes("golden_cup") && winner.owned.includes("gold_medal"));
  assert.deepEqual(room.seatOf("c2")!.progress.stats, { contests: 1 });
  const [type, result] = sent.c2.at(-1)!;
  assert.equal(type, "contest");
  assert.deepEqual([result.phase, result.rank, result.coins, result.win, result.fishers], ["over", 2, 100, false, 2]);
  assert.deepEqual(result.rows.map((r: { mine: boolean }) => r.mine), [false, true]);
  for (const client of [...room.clients]) room.onLeave(client);
});
