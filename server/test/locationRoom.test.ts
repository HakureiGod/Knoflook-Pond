// Checks LocationRoom's join and movement rules without a network: the room is created directly
// and given fake clients.

import { test } from "node:test";
import assert from "node:assert/strict";
import { LocationRoom, guestIdFor, TOP_SPEED, SKIP_COOLDOWN_MS } from "../src/rooms/LocationRoom.js";
import { PROTOCOL_VERSION } from "../src/protocol.js";
import { setTimeOfDay, timeOfDay } from "../src/systems/worldClock.js";
import { JsonProgressStore } from "../src/persistence/progressStore.js";
import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join as joinPath } from "node:path";

// Saves go to a throwaway folder, never to server/saves.
LocationRoom.store = new JsonProgressStore(mkdtempSync(joinPath(tmpdir(), "kp-saves-")));

// eslint-disable-next-line @typescript-eslint/no-explicit-any
function fakeClient(sessionId: string): any {
  const sent: Array<[string, unknown]> = [];
  const client = { sessionId, sent, left: 0 as number, send: (type: string, data: unknown) => sent.push([type, data]),
    leave: (code: number) => { client.left = code; } };
  return client;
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

test("joins are refused for old games, bad names and bad keys", () => {
  const room = makeRoom();
  assert.throws(() => join(room, fakeClient("b"), { protocol: PROTOCOL_VERSION - 1, guestKey: key(20) }), /out of date/);
  assert.throws(() => join(room, fakeClient("c"), { name: "x", guestKey: key(21) }), /3 to 16/);
  assert.throws(() => join(room, fakeClient("d"), { guestKey: "short" }), /guest key/);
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
  assert.equal(room.handleMove(client, { x: sx + 0.6 + TOP_SPEED * 0.1, y: sy, z: sz, yaw: 1 }, start + 100), true, "dashing for 0.1 s");
  assert.equal(room.handleMove(client, { x: sx + 20, y: sy, z: sz, yaw: 1 }, start + 200), false, "20 m in 0.1 s");
  const [type, data] = client.sent.at(-1)!;
  assert.equal(type, "move_rejected");
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  assert.ok(Math.abs((data as any).x - (sx + 0.6 + TOP_SPEED * 0.1)) < 1e-9, "snapped back to the last good spot");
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

test("joining again with the same key takes over and keeps the same bag", () => {
  const room = makeRoom();
  const first = fakeClient("t1");
  join(room, first, { guestKey: key(40) });
  room.seatOf("t1")!.progress.addFish("perch", 0.5, 0);
  const second = fakeClient("t2");
  join(room, second, { guestKey: key(40) });
  assert.equal(first.sent.at(-1)![0], "kicked", "the old window is told");
  assert.ok(first.left > 0, "and disconnected");
  room.onLeave(first); // the old connection's leave arrives after the new join
  assert.equal(room.seatOf("t2")!.progress.bag.length, 1, "the new connection has the same bag");
  room.onLeave(second);
});

test("progress is saved on leaving and loaded on the next join (also in a new room)", () => {
  const room = makeRoom();
  const client = fakeClient("s1");
  join(room, client, { guestKey: key(50) });
  const progress = room.seatOf("s1")!.progress;
  progress.addFish("pike", 3.1, 1700000000);
  progress.xp = 345;
  progress.money = 12;
  room.onLeave(client);
  const restarted = makeRoom(); // like a server restart: nothing kept in memory but the store
  const again = fakeClient("s2");
  join(restarted, again, { guestKey: key(50) });
  const loaded = restarted.seatOf("s2")!.progress;
  assert.equal(loaded.bag.length, 1);
  assert.equal(loaded.bag[0].fishId, "pike");
  assert.equal(loaded.xp, 345);
  assert.equal(loaded.money, 12);
  const welcome = again.sent.find((entry: [string, unknown]) => entry[0] === "progress")!;
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  assert.equal((welcome[1] as any).xp, 345, "the game is told on joining");
  restarted.onLeave(again);
});

test("selling works only at the stall and pays the server's prices", () => {
  const room = makeRoom();
  const client = fakeClient("m1");
  join(room, client, { guestKey: key(60) });
  const seat = room.seatOf("m1")!;
  const pike = seat.progress.addFish("pike", 3.0, 0)!;
  seat.progress.addFish("perch", 0.5, 0);
  room.handleSell(client, { uids: [pike.uid] });
  assert.deepEqual(client.sent.at(-1), ["sell_refused", { reason: "Walk up to the fish stall to sell." }]);
  assert.equal(seat.progress.bag.length, 2, "nothing sold away from the stall");
  const stall = room.layout.areas.find((a) => a.kind === "stall")!;
  seat.lastX = stall.center[0];
  seat.lastZ = stall.center[2];
  room.handleSell(client, { uids: [pike.uid, pike.uid, 9999, "x"] });
  const [type, data] = client.sent.at(-1)!;
  assert.equal(type, "sold");
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  assert.equal((data as any).count, 1, "a fish sells once, unknown ones are ignored");
  assert.ok(seat.progress.money > 0);
  assert.equal(seat.progress.bag.length, 1, "the perch is still there");
  room.onLeave(client);
});

function makeRoomAt(location: string): LocationRoom {
  const room = new LocationRoom();
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  (room as any).clock = { setInterval: () => ({}), setTimeout: () => ({ clear() {} }) };
  room.onCreate({ location });
  return room;
}

test("travel: refused below the level, approved at it, and the lake room checks again", () => {
  delete process.env.KP_DEV_UNLOCKS;
  const pond = makeRoom();
  const client = fakeClient("v1");
  join(pond, client, { guestKey: key(70) });
  pond.handleTravel(client, { location: "quiet_lake" });
  const [type, data] = client.sent.at(-1)!;
  assert.equal(type, "travel_refused");
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  assert.match((data as any).reason, /level 5/);
  pond.handleTravel(client, { location: "quiet_lake", skip: true });
  assert.equal(client.sent.at(-1)![0], "travel_refused", "the skip is ignored on a normal server");
  pond.handleTravel(client, { location: "forest_pond" });
  assert.equal(client.sent.at(-1)![0], "travel_refused", "already here");

  const lake = makeRoomAt("quiet_lake");
  assert.throws(() => lake.onJoin(fakeClient("v2"), { location: "quiet_lake", name: "Tester", guestKey: key(70), protocol: PROTOCOL_VERSION }),
    /level 5/, "joining the lake room directly is refused too");

  pond.seatOf("v1")!.progress.xp = 100000; // well past level 5
  pond.handleTravel(client, { location: "quiet_lake" });
  assert.deepEqual(client.sent.at(-1), ["travel_approved", { location: "quiet_lake" }]);
  pond.onLeave(client);
  const arriving = fakeClient("v3");
  lake.onJoin(arriving, { location: "quiet_lake", name: "Tester", guestKey: key(70), protocol: PROTOCOL_VERSION });
  assert.equal(lake.seatOf("v3")!.progress.xp, 100000, "progress came along");
  lake.onLeave(arriving);
});

test("travel: a development server honours the skip with a one-time pass", () => {
  process.env.KP_DEV_UNLOCKS = "1";
  const pond = makeRoom();
  const client = fakeClient("w1");
  join(pond, client, { guestKey: key(80) });
  pond.handleTravel(client, { location: "quiet_lake", skip: true });
  assert.equal(client.sent.at(-1)![0], "travel_approved");
  pond.onLeave(client);
  const lake = makeRoomAt("quiet_lake");
  const arriving = fakeClient("w2");
  lake.onJoin(arriving, { location: "quiet_lake", name: "Tester", guestKey: key(80), protocol: PROTOCOL_VERSION });
  assert.ok(lake.seatOf("w2"), "the pass let a level 1 player in");
  lake.onLeave(arriving);
  assert.throws(() => lake.onJoin(fakeClient("w3"), { location: "quiet_lake", name: "Tester", guestKey: key(80), protocol: PROTOCOL_VERSION }),
    /level 5/, "the pass works once");
  delete process.env.KP_DEV_UNLOCKS;
});

test("characters: valid ones are saved and shown, invalid ones ignored", () => {
  const room = makeRoom();
  const client = fakeClient("c1");
  join(room, client, { guestKey: key(90) });
  assert.equal(room.seatOf("c1")!.progress.appearance, null, "a new player has no character yet");
  room.handleAppearance(client, { species: "unicorn", body: 0, accent: 0 });
  room.handleAppearance(client, { species: "fox", body: 999, accent: 0 });
  room.handleAppearance(client, { species: "fox", body: 1.5, accent: 0 });
  assert.equal(room.seatOf("c1")!.progress.appearance, null, "nonsense is ignored");
  room.handleAppearance(client, { species: "fox", body: 7, accent: 0, extra: "ignored" });
  assert.deepEqual(room.seatOf("c1")!.progress.appearance, { species: "fox", body: 7, accent: 0, hat: "", face: "", neck: "", hair: "short", shirt: 0, trousers: 1 });
  const shown = room.state.players.get("c1")!;
  assert.deepEqual([shown.species, shown.body, shown.accent], ["fox", 7, 0], "everyone sees the fox");
  room.handleAppearance(client, { species: "human", body: 0, accent: 3, hair: "bun", shirt: 2, trousers: 999 });
  assert.deepEqual([shown.hair, shown.shirt, shown.trousers], ["bun", 2, 1], "hair and clothes; an unknown colour becomes the standard one");
  room.handleAppearance(client, { species: "fox", body: 7, accent: 0 });
  room.onLeave(client);
  const again = fakeClient("c2");
  join(makeRoom(), again, { guestKey: key(90) });
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  const welcome: any = again.sent.find((entry: [string, unknown]) => entry[0] === "progress")![1];
  assert.deepEqual(welcome.appearance, { species: "fox", body: 7, accent: 0, hat: "", face: "", neck: "", hair: "short", shirt: 0, trousers: 1 }, "saved and sent back on joining");
});

test("clothes: bought at the clothes stall only, and only owned clothes can be worn", () => {
  const room = makeRoom();
  const client = fakeClient("k1");
  join(room, client, { guestKey: key(95) });
  const seat = room.seatOf("k1")!;
  assert.deepEqual(seat.progress.owned, ["cap_red", "bandana_red"], "starter items");
  const last = () => client.sent.at(-1)!;
  room.handleBuy(client, { item: "beanie" });
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  assert.deepEqual(last(), ["buy_refused", { reason: "Walk up to the clothes stall to buy." }], "not at the stall");
  const stall = room.layout.areas.find((a) => a.kind === "clothes_stall")!;
  [seat.lastX, seat.lastZ] = [stall.center[0], stall.center[2]];
  room.handleBuy(client, { item: "beanie" });
  assert.deepEqual(last(), ["buy_refused", { reason: "You need 60 more coins." }]);
  room.handleBuy(client, { item: "cap_red" });
  assert.deepEqual(last(), ["buy_refused", { reason: "You already own that." }]);
  room.handleBuy(client, { item: "nonsense" });
  assert.deepEqual(last(), ["buy_refused", { reason: "That item isn't sold here." }]);

  room.handleAppearance(client, { species: "frog", body: 9, accent: 7, hat: "beanie" });
  assert.equal(seat.progress.appearance, null, "can't wear a beanie you don't own");
  seat.progress.money = 100;
  room.handleBuy(client, { item: "beanie" });
  assert.deepEqual(last(), ["bought", { item: "beanie" }]);
  assert.equal(seat.progress.money, 40);
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  const progress: any = client.sent.at(-2)![1];
  assert.deepEqual(progress.owned_cosmetics, ["cap_red", "bandana_red", "beanie"], "progress tells the game");
  room.handleAppearance(client, { species: "frog", body: 9, accent: 7, hat: "beanie", face: "sunglasses", neck: "cap_red" });
  assert.equal(seat.progress.appearance, null, "unowned sunglasses refuse the whole change");
  room.handleAppearance(client, { species: "frog", body: 9, accent: 7, hat: "beanie", neck: "cap_red" });
  assert.deepEqual(seat.progress.appearance, { species: "frog", body: 9, accent: 7, hat: "beanie", face: "", neck: "", hair: "short", shirt: 0, trousers: 1 },
    "a hat in the neck slot is dropped");
  assert.equal(room.state.players.get("k1")!.hat, "beanie", "everyone sees the beanie");
  room.onLeave(client);
  const again = fakeClient("k2");
  join(makeRoom(), again, { guestKey: key(95) });
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  const welcome: any = again.sent.find((entry: [string, unknown]) => entry[0] === "progress")![1];
  assert.deepEqual([welcome.money, welcome.owned_cosmetics, welcome.appearance.hat], [40, ["cap_red", "bandana_red", "beanie"], "beanie"], "saved");
});

test("gear: bought at the tackle stall, used, and bag upgrades in order", () => {
  const room = makeRoom();
  const client = fakeClient("g1");
  join(room, client, { guestKey: key(96) });
  const seat = room.seatOf("g1")!;
  const gear = seat.progress.gear;
  assert.deepEqual([gear.owned, gear.rod, gear.bobber, gear.baitInUse], [["old_rod", "red_bobber"], "old_rod", "red_bobber", ""], "starters");
  assert.equal(room.state.players.get("g1")!.bobberStyle, "red_bobber");
  const last = () => client.sent.at(-1)!;
  room.handleBuy(client, { item: "worms" });
  assert.deepEqual(last(), ["buy_refused", { reason: "Walk up to the tackle stall to buy." }], "not at the stall");
  const clothes = room.layout.areas.find((a) => a.kind === "clothes_stall")!;
  [seat.lastX, seat.lastZ] = [clothes.center[0], clothes.center[2]];
  room.handleBuy(client, { item: "worms" });
  assert.deepEqual(last(), ["buy_refused", { reason: "Walk up to the tackle stall to buy." }], "the clothes stall doesn't sell bait");
  const stall = room.layout.areas.find((a) => a.kind === "tackle_stall")!;
  [seat.lastX, seat.lastZ] = [stall.center[0], stall.center[2]];
  seat.progress.money = 300;
  room.handleBuy(client, { item: "bag_40" });
  assert.deepEqual(last(), ["buy_refused", { reason: "Buy the bigger bag first." }]);
  room.handleBuy(client, { item: "bag_30" });
  assert.deepEqual(last(), ["bought", { item: "bag_30" }]);
  assert.equal(seat.progress.capacity, 30, "bigger bag");
  room.handleBuy(client, { item: "worms" });
  room.handleBuy(client, { item: "bell_bobber" });
  assert.equal(seat.progress.money, 300 - 150 - 20 - 120);
  room.handleEquip(client, { kind: "rod", item: "master_rod" });
  assert.equal(gear.rod, "old_rod", "can't use a rod you don't own");
  room.handleEquip(client, { kind: "bobber", item: "bell_bobber" });
  room.handleEquip(client, { kind: "bait", item: "worms" });
  assert.deepEqual([gear.bobber, gear.baitInUse, gear.bait.worms], ["bell_bobber", "worms", 10]);
  assert.equal(room.state.players.get("g1")!.bobberStyle, "bell_bobber", "others see the bell bobber");
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  const progress: any = client.sent.at(-1)![1];
  assert.deepEqual(progress.gear, { owned: ["old_rod", "red_bobber", "bag_30", "bell_bobber"], bait: { worms: 10 }, rod: "old_rod", bobber: "bell_bobber", bait_in_use: "worms" });
  room.onLeave(client);
  const again = fakeClient("g2");
  join(makeRoom(), again, { guestKey: key(96) });
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  const welcome: any = again.sent.find((entry: [string, unknown]) => entry[0] === "progress")![1];
  assert.deepEqual([welcome.inventory.capacity, welcome.gear.bait_in_use, welcome.gear.bait.worms], [30, "worms", 10], "saved");
});

test("the room shows the server's weather", () => {
  const room = makeRoom();
  assert.ok(["clear", "cloudy", "rain", "fog"].includes(room.state.weather));
});

test("poses: known ones are shown to everyone, others ignored", () => {
  const room = makeRoom();
  const client = fakeClient("p1");
  join(room, client, { guestKey: key(97) });
  const shown = room.state.players.get("p1")!;
  room.handlePose(client, { pose: "sit_log" });
  assert.equal(shown.pose, "sit_log");
  room.handlePose(client, { pose: "backflip" });
  room.handlePose(client, { pose: 42 });
  assert.equal(shown.pose, "sit_log", "unknown poses are ignored");
  room.handlePose(client, { pose: "" });
  assert.equal(shown.pose, "");
});

test("skipping stones: water ahead, one throw per cooldown, the best is kept and shown to all", () => {
  const room = makeRoom();
  const shown: Array<[string, any]> = []; // eslint-disable-line @typescript-eslint/no-explicit-any
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  (room as any).broadcast = (type: string, data: unknown) => shown.push([type, data]);
  const client = fakeClient("k1");
  join(room, client, { guestKey: key(98) });
  const seat = room.seatOf("k1")!;
  [seat.lastX, seat.lastZ] = [10.3, 0]; // the east shore, facing the pond (-X)

  room.handleSkip(client, { angle: 20, power: 0.5, dx: 1, dz: 0 }, 10_000, 0);
  assert.deepEqual(client.sent.at(-1), ["skip_refused", { reason: "Stand at the water's edge to skip stones." }], "land ahead");
  room.handleSkip(client, { angle: "20", power: 0.5, dx: -1, dz: 0 }, 10_000, 0);
  assert.equal(shown.length, 0, "a broken message is ignored");

  room.handleSkip(client, { angle: 20, power: 0.5, dx: -2, dz: 0 }, 10_000, 1);
  assert.equal(shown.length, 1);
  const [type, data] = shown[0];
  assert.equal(type, "skipped");
  assert.deepEqual([data.id, data.skips, data.new_best, data.x, data.z, data.dx, data.dz], ["k1", 13, true, 10.3, 0, -1, 0]);
  assert.equal(seat.progress.bestSkips, 13);
  assert.equal(client.sent.at(-1)![0], "progress", "the new best is sent");

  room.handleSkip(client, { angle: 20, power: 0.5, dx: -1, dz: 0 }, 10_000 + SKIP_COOLDOWN_MS - 1, 1);
  assert.equal(shown.length, 1, "too soon");
  room.handleSkip(client, { angle: 999, power: -3, dx: -1, dz: 0 }, 10_000 + SKIP_COOLDOWN_MS, 0);
  assert.equal(shown.length, 2);
  assert.deepEqual([shown[1][1].skips, shown[1][1].new_best], [0, false], "out-of-range presses are clamped: plunk");
  assert.equal(seat.progress.bestSkips, 13);
});

test("props: buy at the General Store, put down with the rules, pick up, gone when the owner leaves", () => {
  const room = makeRoom();
  const shown: Array<[string, any]> = []; // eslint-disable-line @typescript-eslint/no-explicit-any
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  (room as any).broadcast = (type: string, data: unknown) => shown.push([type, data]);
  const client = fakeClient("pp1");
  join(room, client, { guestKey: key(97) });
  const seat = room.seatOf("pp1")!;
  seat.progress.money = 1000;
  room.handleBuy(client, { item: "campfire" });
  assert.deepEqual(client.sent.at(-1), ["buy_refused", { reason: "Walk up to the General Store to buy." }]);
  seat.progress.ownedProps.push("campfire", "lantern");
  [seat.lastX, seat.lastZ] = [0, 14];

  room.handlePlaceProp(client, { prop: "campfire", x: 0, z: 0, yaw: 0 });
  assert.deepEqual(client.sent.at(-1), ["prop_refused", { reason: "That's too far away." }]);
  [seat.lastX, seat.lastZ] = [0, 2];
  room.handlePlaceProp(client, { prop: "campfire", x: 0, z: 0, yaw: 0 });
  assert.deepEqual(client.sent.at(-1), ["prop_refused", { reason: "It can't go there." }], "not in the pond");
  [seat.lastX, seat.lastZ] = [1.5, 14];
  room.handlePlaceProp(client, { prop: "campfire", x: -0.5, z: 15.2, yaw: 1 });
  assert.deepEqual(client.sent.at(-1), ["prop_refused", { reason: "That would be in the way." }], "not on the signpost");
  [seat.lastX, seat.lastZ] = [5, 14];
  room.handlePlaceProp(client, { prop: "campfire", x: 5, z: 15.5, yaw: 1 });
  assert.equal(shown.at(-1)![0], "props");
  assert.equal(room.props.length, 1);
  assert.deepEqual([room.props[0].prop, room.props[0].owner], ["campfire", "pp1"]);
  room.handlePlaceProp(client, { prop: "deck_chair", x: 7, z: 15, yaw: 0 });
  assert.deepEqual(client.sent.at(-1), ["prop_refused", { reason: "You don't have that." }]);

  const other = fakeClient("pp2");
  join(room, other, { guestKey: key(96) });
  assert.deepEqual(other.sent.find((m: unknown[]) => m[0] === "props"), ["props", { list: room.props }], "a joining player sees the props");
  room.handlePickupProp(other, { key: room.props[0].key });
  assert.equal(room.props.length, 1, "only the owner can pick it up");

  room.handlePlaceProp(client, { prop: "lantern", x: 7, z: 15, yaw: 0 });
  assert.equal(room.props.length, 2);
  room.handlePickupProp(client, { key: room.props[1].key });
  assert.equal(room.props.length, 1);
  room.onLeave(client);
  assert.equal(room.props.length, 0, "the owner's props leave with them");
  assert.deepEqual(shown.at(-1), ["props", { list: [] }]);
});

test("instruments: holding one needs owning it, notes reach the others, not too fast", () => {
  const room = makeRoom();
  const heard: Array<[string, any, any]> = []; // eslint-disable-line @typescript-eslint/no-explicit-any
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  (room as any).broadcast = (type: string, data: unknown, options: unknown) => heard.push([type, data, options]);
  const client = fakeClient("ins1");
  join(room, client, { guestKey: key(95) });
  const player = room.state.players.get("ins1")!;
  room.handleNote(client, { n: 3 }, 1000);
  assert.equal(heard.length, 0, "not holding an instrument");
  room.handlePose(client, { pose: "play_guitar" });
  assert.equal(player.pose, "", "no guitar, no guitar pose");
  room.seatOf("ins1")!.progress.ownedProps.push("guitar");
  room.handlePose(client, { pose: "play_guitar" });
  assert.equal(player.pose, "play_guitar");
  room.handleNote(client, { n: 3 }, 1000);
  assert.equal(heard.length, 1);
  assert.deepEqual(heard[0][1], { id: "ins1", instrument: "guitar", n: 3 });
  assert.deepEqual(heard[0][2], { except: client }, "everyone but the player (they hear it already)");
  room.handleNote(client, { n: 4 }, 1030);
  assert.equal(heard.length, 1, "too fast");
  room.handleNote(client, { n: 8 }, 2000);
  room.handleNote(client, { n: "1" }, 2000);
  assert.equal(heard.length, 1, "only notes 0 to 7");
  room.handleNote(client, { n: 7 }, 2000);
  assert.equal(heard.length, 2);
  room.handlePlaceProp(client, { prop: "guitar", x: 1, z: 15, yaw: 0 });
  assert.deepEqual(client.sent.at(-1), ["prop_refused", { reason: "Play it instead (Props > Play)." }]);
});
