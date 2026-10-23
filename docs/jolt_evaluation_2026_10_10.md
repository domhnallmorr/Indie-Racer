# Jolt evaluation (10 October 2026)

Jolt is a promising replacement for the current GodotPhysics3D backend. It
substantially reduces AI motion-query cost in the Indy fixture while keeping
the tested road support and contact behaviour. Following the comparison, the
user selected Jolt as the project default for a driving trial at 120 Hz.
Switching only the backend without the compatibility fix would have left
duplicate pit-ghost exceptions active between AI cars.

## Compatibility fix

Both drivers update each car pair symmetrically. GodotPhysics3D effectively
deduplicates exceptions, but the installed Jolt implementation stores repeated
adds separately. Initial Jolt car-contact checks failed all AI/AI cases while
player/AI cases passed. A diagnostic counted two exceptions per AI/AI direction
and one per player/AI direction. Draining the duplicates restored the contacts.

`oval_driver.gd` now checks membership before adding an exception and drains
remaining entries when restoring contact. The existing state cache still
avoids physics-server mutations on unchanged pairs. This preserves the same
ghosting policy on both engines. The Michigan pit-merge regression additionally
asserts exactly one exception per excluded pair under either update order.

## Checks

After the fix, both backends pass:

- Matched-120-Hz car-contact fixtures with Indy, Texas, Mile Oval and Surfers
  configurations: AI rear/side contact, player/AI contact and arena barriers.
  These run on an artificial flat arena, not all four racing surfaces.
- Matched-120-Hz wall fixtures, including real straight and banked Mile walls.
- Texas banking heights, peak bank angles and fence alignment.
- Indy recorded corner controls and prescribed banking support at 60/120/240 Hz:
  no suspension-support losses or chassis-floor contact.
- Mile visual grounding, including a 60 m/s bank transition, at matched 60 Hz.
- Michigan pit merge at matched 60 Hz, including overlap deferral, contact
  restoration and both drivers' cached ghost-state transitions.

The older Texas surface-contact fixture retains two stale assertions under
both engines: its recorded face no longer resolves as expected, and the
old false wall response no longer reproduces. Its separate seam-stall case
retains 103.485 m/s and travels 1.733 m on Godot versus 1.736 m on Jolt.
These are not new Jolt failures. Existing ObjectDB exit-leak warnings occur
in some fixture teardowns.

The tests establish compatibility for these cases, not identical long races
or a human assessment of handling. Surface stepping remains enabled. This
comparison does not establish that Jolt permits removing the workaround.

## Instrumented AI cost

Godot 4.7.2 official Windows console binary, source project, sequential
Godot/Jolt/Jolt/Godot order. The Indy practice fixture uses 20 spaced AI cars,
seed 1326195860, a moving automated player, reduced road collider and 120 Hz.
Each run warms up for ten simulation seconds and samples twenty. Headless
`--fixed-fps 240` measures throughput, not displayed FPS. Nested categories
overlap. These instrumented runs precede the duplicate-exception fix; the
spaced cars do not exercise car contact during the measured window.

| Field cost per physics tick | Godot runs | Jolt runs |
| --- | --- | --- |
| AI driver total | 7.87 / 8.70 ms | 5.34 / 5.23 ms |
| Contact movement, inside total | 4.87 / 5.39 ms | 2.03 / 1.98 ms |
| Surface-step attempts, inside contacts | 2.55 / 2.83 ms | 0.59 / 0.58 ms |
| Visual grounding, inside total | 0.75 / 0.83 ms | 0.82 / 0.79 ms |

The two-run mean driver cost falls about 36%; mean step-attempt cost falls
about 78%. All twenty AI finish grounded, and player speed is approximately
315.2 km/h on both engines. Run variance remains visible in the Godot pair.

## Rendered comparison

Rendered source-game comparisons use the same fixture after the compatibility
fix, normal cockpit mirror/shadows, VSync and no instrumentation or fixed FPS.
The RTX 4060 Ti uses the Compatibility/OpenGL renderer. These are editor-binary
source-game results, not release-export FPS, and should not be compared directly
with the earlier 47–48 FPS release measurements.

The first Godot run (`render_godot_a`) ended at 1904x970 and is excluded from
the matched-resolution comparison. Subsequent samples end at 1920x1080.
The final repeat pair explicitly requests fullscreen and records the window
size throughout sampling, plus the selected physics backend.

| 1920x1080 sample | Mean FPS | p99 frame | Frames >33.333 ms | Frames >50 ms |
| --- | ---: | ---: | ---: | ---: |
| Godot B | 33.27 | 56.70 ms | 199 | 29 |
| Godot C | 31.39 | 61.07 ms | 251 | 28 |
| Jolt A | 59.98 | 33.42 ms | 13 | 0 |
| Jolt B | 59.54 | 22.31 ms | 10 | 0 |
| Jolt C | 59.62 | 33.09 ms | 10 | 0 |

The final C pair records 1920x1080 for every measured frame and explicitly
reports GodotPhysics3D versus Jolt Physics. All twenty AI finish grounded in
every rendered sample; player speed is approximately 315.2 km/h. Jolt repeatedly
reaches the VSync cap in this fixture. Occasional missed refreshes remain, and
short sequential samples do not establish hitch-free gameplay on every track.
Final numeric results are recorded in `builds/jolt_review/summary.json`.

## Reproduction

Run one mode at a time from PowerShell:

```powershell
./tools/profile_physics_engines.ps1 -Mode checks
./tools/profile_physics_engines.ps1 -Mode instrument
./tools/profile_physics_engines.ps1 -Mode render
```

Use `-Godot` to supply a different console executable. The runner refuses to
replace an existing root `override.cfg`. It creates a temporary engine override
before each launch and removes it in `finally`; it isolates APPDATA and restores
its previous value. Generated matched-timestep fixture wrappers live under
`tmp/jolt_review`; raw logs and JSON live under `builds/jolt_review`. Check logs
for successful completion as well as exit codes; a forced tick-limit exit is
not a passing assertion suite. Interrupted processes may require removing
the temporary override before normal play.

Each performance mode runs sequential Godot/Jolt/Jolt/Godot samples. Raw results
are overwritten by a repeat run, so copy the directory first when preserving
a comparison. Initial failure logs are retained as `car_*_jolt_before_fix.log`.

Jolt's enhanced internal-edge removal for motion queries is enabled by default
in this installed binary; no Jolt tuning settings were changed. Godot documents
its internal-edge handling and collision-margin differences in
[Using Jolt Physics](https://docs.godotengine.org/en/stable/tutorials/physics/using_jolt_physics.html).
