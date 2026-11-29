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

## Atlanta recurrence — 1 November 2026

The user confirmed the practice session ending at 14:45:59, followed by a
sluggish Windows desktop. The saved resource log is
`resources_2026-11-01T14-43-56_26524_15025.jsonl`; the matching frame report is
`frame_times_2026-11-01T14-45-59_138376.json`. Copies of both and the engine log
were preserved under `tmp/freeze_2026-11-01/` before further test launches.
This session used 27 AI, seed 138291583, fullscreen 1920×1080, OpenGL
Compatibility and NVIDIA 610.88.

The first sustained slow frame began approximately 109 seconds into practice
(14:45:45). The last 118 recorded frames averaged 119.26 ms, roughly 8.4 FPS,
and the game stayed slow until normal shutdown at 123.35 seconds. Physics
and rendered-frame counters continued advancing; most slow frames ran the
maximum eight physics steps. The player's position and speed continued
changing. This establishes a persistent slowdown, even though the visible
picture appeared frozen, rather than a complete main-loop stop.

There was no corresponding memory climb:

| Sample | Engine allocations | Reported graphics memory | Free physical RAM | Nodes / resources |
| --- | ---: | ---: | ---: | ---: |
| 105 s, before slowdown | 228.65 MiB | 786.76 MiB | 20.01 GiB | 9,720 / 360 |
| 115 s, during slowdown | 228.73 MiB | 786.76 MiB | 20.01 GiB | 9,720 / 360 |
| 120 s, during slowdown | 229.73 MiB | 778.51 MiB | 20.00 GiB | 9,720 / 360 |

This argues against RAM exhaustion or accumulating game nodes/textures as
the immediate cause. It does not exclude native/driver allocations invisible
to Godot's counters. Physics monitor snapshots rose to 10–17 ms during the
slowdown. These are per-physics-frame snapshots, not a measurement of total
physics time across all eight catch-up steps, so they cannot establish the
CPU/GPU split of each displayed frame. See the
[Godot Performance reference](https://docs.godotengine.org/en/stable/classes/class_performance.html).

Windows recorded a restart at 14:47:48.5. The inspected events did not identify
a fresh display-driver reset, memory exhaustion, WHEA error or CPU firmware
throttling event at the failure. LiveKernelEvent reports submitted after the
restart again referenced April–September dumps, not this incident. The
cause remains open: increased simulation work, CPU contention/throttling,
or a graphics/driver stall require measurements during the incident.

### Independent machine recording

Double-click `Play with diagnostics.cmd` in the project directory. It launches
the existing sibling export `../indie_racer_export/indie_racer.exe` through
`tools/start_game_diagnostics.ps1`; **no re-export is needed** for this recorder.
The console prints the output path. Keep it open during play and leave it
running for 30 seconds after closing the game, so it records the reported
desktop slowdown too. It then exits automatically. Closing the recorder does
not terminate the game.

Flushed JSONL samples go to `tmp/machine_diagnostics/`. Every five seconds the
recorder samples the game's Windows private bytes and working set, game CPU
time, overall CPU usage, physical/commit availability, and NVIDIA GPU memory,
utilization, temperature, clocks, power and throttle-reason mask. It is a
separate process, so Godot's main-thread stall cannot directly stop sampling.
A stalled NVIDIA query times out after 1.5 seconds and records the error.
This is diagnostic collection, not a claimed freeze fix, and does not change
rendering, physics, drivers or machine settings.

The sampler was checked under Windows PowerShell 5.1 for valid flushed output
and NVIDIA/system counters; a short-lived child verified live process-memory
sampling and continued recording after exit. A headless menu-only launch of
the existing exported game verified the real executable path and lifecycle.
This does not reproduce or resolve the rendering freeze.

## Pikes Peak recurrence — 3 November 2026

Automatic logs survived despite launching without the diagnostic CMD. Practice
started at 17:46:01 with 21 AI, seed 897694321, Godot 4.7.2, OpenGL Compatibility
and NVIDIA 610.88. After approximately 380 seconds (around 17:52:21), frame
times abruptly changed from normal 60 FPS to approximately 120 ms / 8 FPS.
The slowdown persisted until normal exit at 17:52:28. Physics/render counters
and player position/speed continued advancing, with eight physics steps on
most slow frames, matching the Atlanta failure pattern.

Engine allocations remained around 200–201 MiB. Reported graphics allocation
was approximately 585 MiB before the slowdown and decreased to 577 MiB in the
final sample; nodes/resources stayed at 7,740 / 349. Free physical RAM remained
approximately 17.9 GiB. No allocation surge or out-of-memory error appears in
these records. This again argues against memory exhaustion as the immediate
cause, without excluding untracked native/driver allocations.

Source records:
`resources_2026-11-03T17-46-01_12760_13773.jsonl` and
`frame_times_2026-11-03T17-52-28_401272.json`. Copies and the engine log are saved
in `tmp/freeze_2026-11-03/`. Independent CPU utilization, Windows process memory,
GPU clocks/temperature/throttle state and post-game desktop data were not
recorded for this run. The triggering cause remains unconfirmed; the existing
`Play with diagnostics.cmd` is still the next targeted capture.

## Automatic machine recording — 3 November 2026

Normal Windows game startup now launches the machine recorder automatically
through the `MachineDiagnostics` autoload. The exported PCK includes
`tools/start_game_diagnostics.ps1`; the game extracts a versioned copy into
`user://telemetry/` and starts hidden PowerShell attached to the existing game
PID. It starts once per process, including time spent in the menu, and runs
independently until 30 seconds after the game exits. Headless tools skip it
unless the explicit diagnostic test switch is supplied.

New `machine_*.jsonl` logs are beside the in-game resource logs under
`%APPDATA%/Godot/app_userdata/Oval Racer/telemetry/`. Recording does not require
the CMD launcher. A per-game-process mutex prevents duplicate recorders if
the older launcher is used. Missing NVIDIA tooling is recorded as an error
while CPU and memory sampling continues.

Source and release-export startup were exercised with live process-memory,
CPU and NVIDIA samples. The release recorder survived parent exit, captured
seven post-exit samples spanning 30 seconds, and then ended normally. A path
containing spaces was also tested. The normal sibling export was rebuilt;
the previous executable, PCK and native libraries were preserved in
`tmp/export_before_automatic_diagnostics_2026-11-03/`.

## Phoenix recurrence — 28 November 2026

The fullscreen 1920×1080 Phoenix race ran with 27 AI, seed 1574989654,
Godot 4.7.2 and NVIDIA 610.88 using native OpenGL Compatibility. Around
13:35:18, nearly 31 minutes after the resource log started, the frame rate
fell abruptly from 60 FPS to about 8 FPS. The final 122 recorded frames
averaged 127.0 ms. Of those, 121 ran eight physics steps, the configured
engine limit. The player and race continued moving under caution. The switch
to windowed mode came roughly 10 seconds after onset and the slowdown persisted
until the game exited normally at 13:35:33. Windows recorded a user-initiated
restart at 13:36:03.

| Measurement | Before at 13:35:15–17 | During at 13:35:25–27 |
| --- | ---: | ---: |
| Free physical RAM | 22.6 GiB | 22.6 GiB |
| Game private bytes | 1,550 MiB | 1,550 MiB |
| GPU memory used | 1,690 MiB | 1,690 MiB |
| GPU temperature | 53 °C | 51 °C |
| GPU graphics/memory clocks | 765 / 5,001 MHz | 210 / 405 MHz |
| GPU performance state | P3 | P8 |
| Game CPU consumption | 112% of one logical CPU | 46% of one logical CPU |

Game node, resource and reported graphics allocation counts were steady.
The GPU clock and process CPU drops point toward time spent waiting somewhere
in the frame loop. The five-second machine samples cannot establish which
changed first or identify the wait. The GPU clock reason mask remained `0x1`
on both sides of the drop, the GPU idle flag in NVIDIA's documentation.
The evidence makes memory exhaustion, overheating and sustained CPU saturation
unlikely as immediate triggers. Physics catch-up makes the slowdown worse
once frames run long. [NVIDIA clock reason flags](https://docs.nvidia.com/deploy/nvml-api/latest/api/group__nvmlClocksEventReasons.html)

No display-driver reset, WHEA or memory-exhaustion event appeared in the
Windows logs around the collapse. The `LiveKernelEvent` reports logged just
after restarting referenced watchdog dumps from April–September. Those reports
establish a history of graphics timeouts. The cause of the November incident
remains open. [Microsoft graphics timeout reference](https://learn.microsoft.com/en-us/windows-hardware/drivers/debugger/bug-check-0x117---video-tdr-timeout-detected)

The original engine log, race events, frame report, resource samples and
machine samples are archived locally in `tmp/freeze_2026-11-28/`.

### Renderer comparison

The moving-player Phoenix pack fixture ran 27 opponents with the incident seed,
five simulated seconds of warm-up and 12 simulated seconds of measurement. Native
OpenGL and Vulkan both ran at 1920×1080 with VSync and a 60 FPS cap. Shader cache
and player telemetry writes to user data were unavailable during the probes.

| Backend | Mean FPS | 99th-percentile frame time |
| --- | ---: | ---: |
| Compatibility / native OpenGL | 59.1 | 29.5 ms |
| Mobile / Vulkan | 60.0 | 18.1 ms |

Neither run reproduced the sustained collapse. A separate ANGLE/D3D11 attempt
averaged 11.4 FPS across fullscreen and windowed samples. Vulkan also launched
the existing Windows export to the menu and exited successfully. The Vulkan
probe covered startup and short packed-field performance. The original incident
took about 31 minutes, so long-race stability remains unverified.

### Vulkan trial for regular play

Double-click `Play source with Vulkan.cmd` in the project folder. It starts
the current source game with Mobile/Vulkan and the independent machine recorder.
The launcher uses the installed Godot 4.7.2 under Documents. Pass a Godot
executable path as the first argument if that installation moves. To return
to native OpenGL, launch the game as usual.

The source game records the actual rendering method and driver in its resource
and frame logs. The resource log writes and flushes a `slowdown_started` record
after two consecutive one-second windows at 20 FPS or below. It records the
start of the first slow window and adds a `slowdown_recovered` record when a
full window reaches 30 FPS. The samples include focus, window mode, VSync and
engine timing snapshots. The launcher's independent machine samples are under
`tmp/machine_diagnostics/` and continue for 30 seconds after the game exits.

The source launcher and both diagnostics validators passed. A Vulkan practice
soak ran for 60 seconds each at Indianapolis and Phoenix with AI on track and
the player parked. Both sessions completed with zero sustained slowdown events.
The resource logs captured Mobile/Vulkan, and the machine recorder captured the
game's normal exit. The soak does not cover the reported race duration or a
human-driven race.

For a one-run comparison with the existing Windows export, run this from the
project directory in PowerShell.

```powershell
& ..\indie_racer_export\indie_racer.exe --rendering-method mobile --rendering-driver vulkan
```
