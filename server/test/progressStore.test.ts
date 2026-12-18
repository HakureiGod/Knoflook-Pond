import { test } from "node:test";
import assert from "node:assert/strict";
import { existsSync, mkdtempSync, readdirSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { JsonProgressStore, SAVE_VERSION } from "../src/persistence/progressStore.js";
import { PlayerProgress } from "../src/players/progress.js";

const dir = () => mkdtempSync(join(tmpdir(), "kp-store-"));
const GUEST = "0123456789abcdef";

test("save and load round trip, with no temporary file left", () => {
  const store = new JsonProgressStore(dir());
  const progress = new PlayerProgress(20);
  progress.addFish("perch", 0.42, 1700000000);
  progress.xp = 99;
  store.save({ version: SAVE_VERSION, guestId: GUEST, name: "Shiro", progress: progress.toSave(), savedAt: 1 });
  const loaded = store.load(GUEST)!;
  assert.equal(loaded.name, "Shiro");
  assert.deepEqual(loaded.progress, progress.toSave());
  assert.ok(!readdirSync(store.dir).some((f) => f.endsWith(".tmp")));
});

test("a new player has no save", () => {
  assert.equal(new JsonProgressStore(dir()).load(GUEST), null);
});

test("a damaged save is set aside and the player starts fresh", () => {
  const store = new JsonProgressStore(dir());
  writeFileSync(join(store.dir, `${GUEST}.json`), "{ this is not json");
  assert.equal(store.load(GUEST), null);
  assert.ok(!existsSync(join(store.dir, `${GUEST}.json`)), "moved away");
  assert.ok(readdirSync(store.dir).some((f) => f.includes(".broken-")), "kept as .broken");
});

test("odd guest ids are never used as file names", () => {
  const store = new JsonProgressStore(dir());
  assert.throws(() => store.save({ version: 1, guestId: "../../evil", name: "x", progress: new PlayerProgress(1).toSave(), savedAt: 0 }));
});

test("loading skips broken fish, keeps uids unique and never shrinks the bag", () => {
  const progress = PlayerProgress.fromSave({
    capacity: 5, nextUid: 2, xp: -10, money: 7.9,
    bag: [
      { uid: 4, fishId: "perch", weightKg: 0.5, caughtAt: 0 },
      { uid: 4, fishId: "pike", weightKg: 2, caughtAt: 0 }, // duplicate uid
      { uid: 6, fishId: "kraken", weightKg: 2, caughtAt: 0 }, // unknown fish
      { uid: 7, fishId: "pike", weightKg: 0, caughtAt: 0 }, // no weight
    ],
  }, 20, (id) => id !== "kraken");
  assert.equal(progress.bag.length, 1);
  assert.equal(progress.capacity, 20);
  assert.equal(progress.xp, 0);
  assert.equal(progress.money, 7);
  assert.ok(progress.nextUid > 4, "new fish get fresh uids");
});

test("the fish journal: counts, records, saving, and old saves started from the bag", () => {
  const progress = new PlayerProgress(20);
  assert.deepEqual(progress.recordCatch("perch", 0.5, 100), { newSpecies: true, newRecord: false });
  assert.deepEqual(progress.recordCatch("perch", 0.3, 200), { newSpecies: false, newRecord: false });
  assert.deepEqual(progress.recordCatch("perch", 0.9, 300), { newSpecies: false, newRecord: true });
  assert.deepEqual(progress.journal.perch, { count: 3, heaviest_kg: 0.9, first_at: 100 });
  assert.deepEqual(progress.toMessage().journal, progress.journal);

  const back = PlayerProgress.fromSave(JSON.parse(JSON.stringify(progress.toSave())), 20, () => true);
  assert.deepEqual(back.journal, progress.journal);
  const broken = PlayerProgress.fromSave({ journal: { kraken: { count: 1, heaviest_kg: 1, first_at: 0 }, pike: { count: 0, heaviest_kg: 1 } } },
    20, (id) => id !== "kraken");
  assert.deepEqual(broken.journal, {}, "unknown fish and empty entries are skipped");

  const old = PlayerProgress.fromSave({ bag: [
    { uid: 1, fishId: "bluegill", weightKg: 0.2, caughtAt: 10 },
    { uid: 2, fishId: "bluegill", weightKg: 0.4, caughtAt: 20 },
  ] }, 20, () => true);
  assert.deepEqual(old.journal, { bluegill: { count: 2, heaviest_kg: 0.4, first_at: 10 } });
});
