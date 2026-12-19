// Checks the server reads the location layouts the way the game built them: the points in
// area_checks were worked out by Godot itself, and the water map is the game's own.

import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { ContentDb } from "../src/content/contentDb.js";
import { areaAt, isInBounds, isInsideArea, isWater } from "../src/content/layouts.js";

const content = new ContentDb();

test("every built location has a layout", () => {
  assert.deepEqual(content.errors, []);
  assert.deepEqual([...content.layouts.keys()].sort(), ["coast_pier", "forest_pond", "mountain_lake", "quiet_lake"]);
});

test("inside/outside answers match Godot's for every area", () => {
  for (const id of content.layouts.keys()) {
    const layout = content.layouts.get(id)!;
    // eslint-disable-next-line @typescript-eslint/no-explicit-any
    const raw: any = JSON.parse(readFileSync(join(content.dataDir, "layouts", `${id}.json`), "utf8"));
    assert.ok(raw.area_checks.length >= 20);
    for (const check of raw.area_checks) {
      const area = layout.areas.find((a) => a.kind === check.kind && a.id === check.id)!;
      assert.equal(isInsideArea(area, check.point[0], check.point[2]), check.inside, `${id} ${check.kind} ${check.id} at ${check.point}`);
    }
  }
});

test("the pond's pier end is a fishing spot, the spawn is not", () => {
  const pond = content.layouts.get("forest_pond")!;
  const pierEnd = pond.areas.find((a) => a.id === "pier_end")!;
  assert.equal(areaAt(pond, "fishing_spot", pierEnd.center[0], pierEnd.center[2])?.id, "pier_end");
  assert.equal(areaAt(pond, "fishing_spot", pond.spawn[0], pond.spawn[2]), undefined);
});

test("water: the middle of each lake is water, the spawn and the island are not", () => {
  const pond = content.layouts.get("forest_pond")!;
  const lake = content.layouts.get("quiet_lake")!;
  assert.equal(isWater(pond, 0, 0), true);
  assert.equal(isWater(pond, pond.spawn[0], pond.spawn[2]), false);
  assert.equal(isWater(lake, 5, 0), true);
  assert.equal(isWater(lake, -3.5, -4.5), false, "the island");
  assert.equal(isWater(pond, 0, 8), false, "on the pier");
  assert.equal(isWater(pond, 999, 0), false, "off the map");
});

test("bounds", () => {
  const pond = content.layouts.get("forest_pond")!;
  assert.equal(isInBounds(pond, 0, 0), true);
  assert.equal(isInBounds(pond, 31, 0), false);
});
