# Conventions

Read this before writing code. It is short on purpose.

## Architecture rules

1. **Outcomes come from the authority.** Features send intents to `GameSession.authority`
   (cast, hook, sell, buy, travel). They never change inventory, money or XP themselves.
2. **Call down, signal up.** A parent may call methods on its children. A child never calls its
   parent; it emits a signal.
3. **The event bus is for broadcasts only.** `EventBus` carries announcements several unrelated
   features care about (toasts, level-up). Every event is declared in `autoloads/event_bus.gd`.
4. **Data is looked up by ID.** Pass `&"golden_carp"`, not a copy of its stats.
   `ContentDB.fish(&"golden_carp")` returns the definition.
5. **`core/` has no scenes and no nodes.** It holds rules, state and data classes, so it can be
   tested and mirrored on the server.
6. **Features don't reach into each other.** Fishing does not touch HUD internals; it emits a signal.
7. **Autoloads stay few** (currently `EventBus`, `ContentDB`, `GameSession`). A new one needs a reason
   written in `docs/decisions/`.
8. **`addons/` is third-party code only**, except `addons/pond_maps`, our own map editor: Godot only loads
   plugins from there. It isn't exported with the game; what the game needs of it is in `features/maps`.

## Physics layers

| Layer | Name | Used for |
| --- | --- | --- |
| 1 | world | Everything solid: ground, trees, rocks, buildings |
| 2 | camera_only | Shapes only the camera bumps into, such as tree crowns |
| 3 | water | Areas marking water surfaces (where a bobber can land); not solid |
| 4 | player_blockers | Invisible walls that stop the player but not the camera (shorelines, pier railings) |

The player collides with layers 1 and 4 (mask 9); the camera with layers 1 and 2 (mask 3).

## GDScript style

- Static typing everywhere: `var speed: float = 4.0`, `func roll(rng: RandomNumberGenerator) -> FishDef:`.
  The project warns about untyped declarations.
- Tabs for indentation (Godot default).
- Doc comments with `##` on classes and public functions.
- Keep scripts small. If a script passes ~300 lines, it probably does two jobs.

## Naming

| Thing | Style | Example |
| --- | --- | --- |
| Files and folders | snake_case | `fishing_controller.gd`, `forest_pond/` |
| Classes (`class_name`) and nodes | PascalCase | `FishingController`, `Bobber` |
| Functions and variables | snake_case | `request_cast()`, `bite_window` |
| Constants and enums | CONSTANT_CASE | `MAX_CAST_DISTANCE` |
| Signals | past tense, snake_case | `fish_caught`, `cast_started` |
| Private members | leading underscore | `_current_spot` |
| Data IDs (shared with server) | snake_case strings | `"golden_carp"`, `"forest_pond"` |
| Network messages | snake_case strings | `"request_cast"`, `"catch_result"` |
| Server code (TypeScript) | camelCase / PascalCase | `FishingSystem`, `rollFish()` |

## Game data

- All game data is JSON in `client/data/`. The server reads the same files.
- Each file has a `"version"` number. Raise it when the shape of the data changes.
- IDs are lowercase English with underscores and never change once players have them in a save.
- A fish without a sprite file is fine: the game shows a placeholder silhouette tinted with its
  `placeholder_color`.

## Commits

- Small commits that do one thing, with a message saying what and why:
  `Add ContentDB validation for fish locations`.
- Never commit secrets (`.env`, keystores, API keys).
