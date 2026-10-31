# Graphics freeze investigation — 25 October 2026

Reported symptoms: Indianapolis race froze after approximately 20 laps;
Phoenix practice froze after approximately 15 minutes. Audio remained audible,
and Windows was sluggish after Godot exited. Cause remains unconfirmed.

## Evidence

- The latest saved Indy frame report contains 77,489 frames averaging 17.29 ms,
  with a worst completed frame of 158.90 ms. The old recorder only writes at
  shutdown and cannot measure a frame that never completes.
- Saved game logs contain no out-of-memory or rendering failure message.
- Windows Application reports submitted today reference older WATCHDOG dumps
  dated April–September. They must not be attributed to today's freezes.
  The inspected System records did not establish a current graphics reset or
  memory-exhaustion event.
- Short headless load/run/unload checks for both tracks returned to three
  scene-tree nodes and zero orphan nodes.
- Initial rendered checks used the installed Godot 4.7.2, OpenGL Compatibility,
  NVIDIA 610.88 / RTX 4060 Ti, 960×540 window, seed 42, 32 AI, practice,
  normal mirrors and audio, incidents and car telemetry disabled. Each track
  ran for 60 seconds. Indy settled around 281 MiB of engine allocations and
  936 MiB of reported graphics allocations; Phoenix around 214 MiB and
  760 MiB respectively. Node/resource counts stayed constant after startup.
  Both scenes unloaded to three nodes and zero orphan nodes.
- Repeating both tracks in the same process left identical cleanup counts
  after the second Indy/Phoenix pair: 1,781 objects, three nodes, zero orphans,
  and approximately 115 MiB of engine allocations. The process did report four
  leaked OpenGL textures at shutdown, 349,524 bytes each (about 1.33 MiB total).
  Their source is unresolved. Minimal sky and dashboard/SubViewport probes did
  not reproduce those warnings. This is a concrete cleanup warning, but no
  sustained in-session texture growth or link to the reported freeze was shown.

These short checks do **not** reproduce the reported driving duration, a moving
player, race incidents, fullscreen rendering, or telemetry writes. They cannot
exclude slow/native/driver leaks or prove a driver fault. Engine allocation
counts are not Windows process private bytes, and rendering counters are not
total driver VRAM. There is no demonstrated leak fix in this change.

## Persistent diagnostics

`game/render/resource_diagnostics.gd`, attached by the FPS counter, now writes
`user://telemetry/resources_*.jsonl` every five seconds of wall time, including
formation and pauses. Each line is flushed without retaining a sample history
in memory. Samples include engine allocation bytes, system memory, object,
resource, node and orphan counts, renderer memory estimates, FPS and cumulative
physics/render frame counts. The header identifies the track, seed, mode and
process. Normal scene exit writes an explicit end record. Forced termination
leaves the already-written samples; it cannot record activity after the main
thread stops responding.

On this installation the files are under
`C:/Users/domhn/AppData/Roaming/Godot/app_userdata/Oval Racer/telemetry/`.
This is enabled when running the updated source project; existing exported
executables require rebuilding to include it.

For a repeatable longer rendered check, run the installed Godot executable
with:

```text
--path . --windowed --resolution 1280x720 --script tools/profile_session_resources.gd -- --seconds=1200 --cycles=2
```

Run only one benchmark at a time. The harness alternates Indy and Phoenix,
accelerates the practice departure schedule so the full field is exercised,
and unloads each scene between runs. It writes to `tmp/resource_soak/` and
prints cleanup counts. Default duration is 180 seconds per track for two
cycles. Use `--headless` only for simulation/cleanup checks; it cannot diagnose
GPU allocation problems. The harness parks the player and disables car
telemetry and incidents, so an actual driving session remains necessary to
match the original conditions.

`tools/validate_resource_diagnostics.gd` checks that samples can be read before
shutdown, the five-second throttle, session metadata/status, and the normal
exit marker. It passed, as did the existing rendered frame-diagnostics
regression. Sandbox restrictions prevented the existing regression's unrelated
player telemetry and the engine shader cache from writing to user data; the
new logger and soak harness were validated with workspace output paths.
