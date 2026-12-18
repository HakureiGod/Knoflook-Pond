# 0005: Game rules exist twice, kept equal by shared test vectors

Date: 2026-12-18 · Status: accepted

## Decision

- The rules that decide outcomes exist in GDScript (`client/core/rules/`, used offline) and in
  TypeScript (`server/src/rules/`, used online): catch, reel, economy, progression, travel.
- Both read the same data, `client/data/*.json`. The server finds it at `../client/data`, or at
  `KP_DATA_DIR` if that is set.
- `client/tests/tools/export_rule_vectors.gd` writes `client/tests/vectors/rule_vectors.json`:
  fixed inputs with the game's exact answers (every fish's price and XP, levels, travel answers,
  which fish bite per location, hour and weather, and 60 whole reel fights).
- `client/tests/test_rule_vectors.gd` fails if that file no longer matches the game.
  `server/test/vectors.test.ts` fails if the server gives any different answer.

## Why

The server must decide exactly what the game would: the reel fight in particular is replayed on
the server from the player's presses, so one rounding difference would turn a landed fish into a
lost one. Running GDScript on the server, or TypeScript in the game, would cost more than keeping
two small copies honest with tests.

## Rules for changing a rule

1. Change the GDScript rule (and its tests), then rebuild the vectors:
   `godot --headless --path client -s res://tests/tools/export_rule_vectors.gd`
2. Change the TypeScript copy until `npm test` passes in `server/`.
3. In the reel simulation, use only `+ - * /` and comparisons, in the same order on both sides.
   `sin`, `pow` and similar may differ slightly between Godot and Node.js.

Chance-based rules (which fish, its weight, when it bites) use each side's own random generator.
Those are checked by their odds over many rolls, not by exact answers.
