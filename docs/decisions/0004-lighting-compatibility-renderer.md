# 0004: Lighting settings for the Compatibility renderer

Date: 2026-12-18 · Status: accepted

## Decision

Every 3D scene's `Environment` uses these starting values, tuned by measuring rendered pixels:

| Setting | Value | Why |
| --- | --- | --- |
| `ambient_light_source` | `AMBIENT_SOURCE_COLOR` | Sky ambient ignores `ambient_light_energy` in this renderer: even at 0 it lit the ground brighter than its own colour |
| `ambient_light_color` / `_energy` | sky-tinted colour (day: `#a8bccc`) / about 0.25 | Ambient light is much stronger here than its number suggests; 0.55 already erased shadows |
| `reflected_light_source` | `REFLECTION_SOURCE_DISABLED` | Sky reflections washed matte, flat-coloured surfaces out; the style doesn't need them |
| Sun `light_energy` | about 0.9 (daytime) | With neutral tonemapping, energy 1 lit the ground at exactly its physical value |
| `tonemap_mode` | Filmic | Brightens mid-tones a little; keep in mind when picking albedo colours |
| `fog_density` | about 0.003 to 0.005 | Fog whitens nearby ground noticeably at 0.008 |

## Consequences

- The day/night cycle (Milestone 1, step 3) animates the ambient colour and energy itself,
  instead of relying on the sky. That fits: it gives full control over the mood at each hour.
- Pick albedo colours slightly darker than they should look on screen (Filmic brightens them).
- The Milestone 0 test pond still uses sky ambient; it is a throwaway and is not updated.
