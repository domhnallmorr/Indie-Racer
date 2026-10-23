# Indy AI road lookup comparison — 11 October 2026

## Scope and switch

The experimental lookup is **off by default**. Enable
`debug/performance/indy_ai_road_lookup` in Project Settings, or launch with
`-- --indy-road-lookup`. `-- --no-indy-road-lookup` forces the original path
even when the project setting is enabled. Restart the session after changing it.

Only Indianapolis reference AI uses this path. The player retains suspension,
road rays and physical road collision. The original 32,192-triangle road collider
is unchanged: the earlier collider simplification was reverted after player
suspension seam problems. Pit lanes and ghost cars use physical support.

## Implementation

`game/vehicle/indy_road_lookup.gd` builds a 1 m spatial index directly from the
existing collider's triangle planes and footprints. Fully covered, nearly planar
cells store one plane; other cells retain triangle containment checks. Interior
certification bounds plane height differences to 0.25 mm and normal differences
to 0.2 degrees. The current road builds 71,188 cells, including 28,062 certified
interior cells, in about 1.1–1.4 seconds at track load.

Each AI checks the destination's four collision-box bottom corners. Valid road
support replaces road sweeps, surface stepping and the four visual grounding
rays. `move_and_slide()` and the existing horizontal wall/car impulse model still
run, excluding only the road body. Native grounding returns at road edges, pits,
airborne positions, abrupt height changes, excessive contact drift or unsupported
body tilt. A collision that displaces the car outside the table restores physical
floor snapping immediately. Support helpers keep visuals and AI telemetry valid
without misrepresenting native `is_on_floor()`.

This index assumes the current upright, unscaled Indy track transform and its
non-overlapping road ribbon. It is not a general terrain or jump model.

## Controls

All 32 AI are deployed, unghosted and moving from the start, with practice
cycling and retirements disabled. Same roster and seed (`1180272082`), 120 Hz,
Jolt, moving cockpit player, normal mirrors/shadows, VSync, fullscreen 1920×1080.
Ten seconds warm-up, then 30 simulation seconds sampled. Spread cars cover the
whole lap; pack cars start two wide, 14 m between rows. Runs execute sequentially.
These are repeatable fixtures, not a replay of the user's human practice laps.

## Source-build rendered results

| Layout | Original road movement | Lookup | Original p99 | Lookup p99 |
| --- | ---: | ---: | ---: | ---: |
| Spread | 16.40 FPS | 43.06 FPS | 69.34 ms | 33.89 ms |
| Pack | 10.82 FPS | 12.81 FPS | 99.89 ms | 86.38 ms |

The spread improvement is 2.63×. Frames over 50 ms drop from 460 to 1.
The pack improves only 18%; all 451 sampled frames remain over 50 ms. Its
30 simulation seconds take 41.67 wall seconds originally and 35.20 with lookup.
All 32 AI finish both lookup layouts grounded and at racing speed. The pack's
lookup has only 24 fallback ticks across all cars, including warm-up: the low FPS
is not explained by widespread fallback to the road collider.

**This does not achieve 60 FPS at 120 Hz.** The lookup is a useful optimization,
but cannot by itself make a fully active, tightly packed 32-car field affordable.

## Release-build comparison

With the same fixture and rendering settings, the Windows release template
improves the spread layout from **29.24 to 56.99 FPS**. Original p99 is 43.00 ms;
lookup p99 is 25.95 ms. Both runs have zero measured frames over 50 ms. Physics
monitor medians drop from 7.682 to 5.868 ms. Release is substantially faster than
the source build, but even the spread result does not demonstrate stable 60 FPS.

The packed release field improves from **12.45 to 15.42 FPS**. Original p99 is
87.67 ms; lookup p99 is 76.27 ms. Both have 450 measured frames over 50 ms.
Median physics monitor time drops from 10.086 to 8.406 ms, still above the
8.333 ms tick budget. Draw-call medians are almost identical: 6,916 original,
6,909 lookup. Rendering settings remain unchanged for these comparisons.

The spread release comparison runs original then lookup; the packed release
comparison runs lookup then original. These are single short runs per control,
not confidence intervals. The packed result is roughly a 24% gain and remains
far from the target, despite the large spread-field improvement.

## Instrumented headless costs

Spread, 10 s warm-up and 20 s measurement, milliseconds per physics tick for
the whole AI field:

| Cost | Original | Lookup |
| --- | ---: | ---: |
| AI driver total | 9.532 | 6.824 |
| Movement, including contacts/visual grounding/zones | 5.976 | 3.554 |
| Contact movement, including surface stepping | 3.409 | 1.510 |
| Surface stepping | 0.983 | 0 |
| Visual grounding | 1.357 | 0.885 |

These are nested categories: do not add them together. Instrumentation has
overhead and headless FPS is throughput, not displayed FPS. These runs preceded
the final current-support cache optimization and stricter airborne capture guard.
The subsequent lookup pack instrument records 7.052 ms AI driver total,
1.209 ms slipstream, 0.766 ms racecraft, 0.674 ms speed planning and 0.522 ms
traffic speed. Rendered pack physics monitor medians remain 11.974 ms original
and 9.850 ms lookup, both exceeding the 8.333 ms tick budget. Headless and
rendered timings are different controls and cannot establish a GPU bottleneck.

## Validation

`tools/validate_indy_road_lookup.gd` compares every original triangle centroid
and 6,000 deterministic points against Jolt ray support. Maximum observed height
error is 0.162 mm; normal error 0.035 degrees. Two boundary samples require a
native road hit within 1 mm because Jolt misses their exact edge position; these
are counted separately rather than silently skipped.

115,075 checks pass, including real-road rear and side contacts, preserved racing
momentum, banked visual tyre grounding against native rays, an actual Indy wall
impact, edge fallback, falling/landing and pit-ghost restoration of road collision.
The existing Indy 120 Hz rear/sideswipe player/AI contact comparison also passes,
as does the existing Mile static and 60 m/s transition visual-grounding check.
The contact fixture retains ObjectDB leak warnings at exit. These checks do not
replace a human driving trial or prove every possible pile-up and edge crossing safe.

## Reproduction

From the repository, substitute the installed Godot console executable:

```powershell
& $godot --path . --fullscreen --resolution 1920x1080 res://tools/profile_indy_practice.tscn -- --no-indy-road-lookup --hz=120 --seconds=30 --warmup=10 --moving-player --output=res://builds/indy_lookup/baseline_render.json
& $godot --path . --fullscreen --resolution 1920x1080 res://tools/profile_indy_practice.tscn -- --indy-road-lookup --hz=120 --seconds=30 --warmup=10 --moving-player --output=res://builds/indy_lookup/lookup_render.json
& $godot --headless --path . --fixed-fps 240 --script res://tools/validate_indy_road_lookup.gd -- --indy-road-lookup
```

Add `--layout=pack` for the packed comparison. For CPU categories use
`--headless --fixed-fps 240` and add `--instrument` after the argument separator.
Raw JSON and logs are in `builds/indy_lookup/`; benchmark user data is isolated
under `tmp/indy_lookup/`, which is excluded from Godot import by `.gdignore`.

The working release comparison executable is
`builds/indy_lookup/indy_lookup_console.exe`. It uses the installed Windows
release template with `indy_lookup.pck` exported from this source. Use the same
arguments after `--`, adding `--profile-indy`, and an absolute `--output` path.
The first packed-project attempt could not write `project.binary` in the sandbox
temporary directory; setting both `TMP` and `TEMP` to a workspace directory
produced a working pack. Export retains a configuration safe-save diagnostic;
the benchmark game loads, records results and exits successfully.
