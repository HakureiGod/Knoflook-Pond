// Location layouts: where fishing spots, stalls, signposts and water are, exported from the game by
// client/tests/layout_export.gd into client/data/layouts/<location>.json. The server uses them to
// check positions ("is this player at a fishing spot?", "did the bobber land on water?").

import { readFileSync } from "node:fs";
import { join } from "node:path";

export type Vec3 = [number, number, number];
export type AreaKind = "fishing_spot" | "stall" | "clothes_stall" | "tackle_stall" | "general_stall" | "signpost";

/** A box on the ground, turned by `yaw` radians around the vertical axis (Godot's rotation.y). */
export interface Area {
  kind: AreaKind;
  id: string;
  center: Vec3;
  size: Vec3;
  yaw: number;
}

export interface Layout {
  location: string;
  bounds: { minX: number; minZ: number; maxX: number; maxZ: number };
  spawn: Vec3;
  areas: Area[];
  water: { cell: number; minX: number; minZ: number; columns: number; rows: string[] };
}

export function loadLayout(dataDir: string, locationId: string): Layout {
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  const raw: any = JSON.parse(readFileSync(join(dataDir, "layouts", `${locationId}.json`), "utf8"));
  return {
    location: raw.location,
    bounds: { minX: raw.bounds.min_x, minZ: raw.bounds.min_z, maxX: raw.bounds.max_x, maxZ: raw.bounds.max_z },
    spawn: raw.spawn,
    areas: raw.areas,
    water: { cell: raw.water.cell, minX: raw.water.min_x, minZ: raw.water.min_z, columns: raw.water.columns, rows: raw.water.rows },
  };
}

/** True if (x, z) lies inside the area's box, seen from above (height is ignored). */
export function isInsideArea(area: Area, x: number, z: number): boolean {
  const dx = x - area.center[0];
  const dz = z - area.center[2];
  // Undo the box's turn: Godot turns a local point (lx, lz) by yaw to (lx*cos + lz*sin, -lx*sin + lz*cos).
  const cos = Math.cos(area.yaw);
  const sin = Math.sin(area.yaw);
  const localX = dx * cos - dz * sin;
  const localZ = dx * sin + dz * cos;
  return Math.abs(localX) <= area.size[0] / 2 && Math.abs(localZ) <= area.size[2] / 2;
}

/** The first area of `kind` (optionally with `id`) that contains (x, z), or undefined. */
export function areaAt(layout: Layout, kind: AreaKind, x: number, z: number, id?: string): Area | undefined {
  return layout.areas.find((a) => a.kind === kind && (id === undefined || a.id === id) && isInsideArea(a, x, z));
}

/** True if a bobber landing at (x, z) would be in the water, by the game's own water map. */
export function isWater(layout: Layout, x: number, z: number): boolean {
  const { cell, minX, minZ, columns, rows } = layout.water;
  const i = Math.floor((x - minX) / cell);
  const j = Math.floor((z - minZ) / cell);
  if (i < 0 || j < 0 || i >= columns || j >= rows.length) return false;
  return rows[j][i] === "1";
}

export function isInBounds(layout: Layout, x: number, z: number): boolean {
  const b = layout.bounds;
  return x >= b.minX && x <= b.maxX && z >= b.minZ && z <= b.maxZ;
}
