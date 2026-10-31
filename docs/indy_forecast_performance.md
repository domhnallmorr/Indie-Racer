# Indy attack forecast performance regression

The new attack/tow lookahead was too expensive for a full field. The 32-car
single-file stress snapshot took a median 419.321 ms per complete traffic
planning pass. Forecast queries accounted for 381.227 ms per pass. This did not
show up adequately in the earlier three-car experiment.

The integration loop now runs in the existing Rust speed-profile backend.
Track geometry is configured once. Each query supplies compact current car
snapshots, including fuel/performance pace and acceleration parameters. The
native loop preserves the original 0.25 s steps, braking previews, wake release,
lane geometry, overlap conditions and clearance calculation.

Repeated inputs/results and clearance/lateral calculations are reused only
within one synchronous traffic update. Caches are cleared before returning to
movement and live guarding. No traffic cadence, physics cadence, rendering
settings or racing thresholds were reduced to obtain the improvement. The
original script forecast remains a verification-only oracle.

## CPU comparison

`tools/profile_indy_attack_forecast.gd` uses identical 32-car queue, two-wide and
spread snapshots, with 12 complete updates per layout. Values are CPU planning
costs, not displayed frame times. Runs were sequential, without verification or
other benchmark processes competing for CPU.

| Layout | Before median | Optimized median | Forecasts disabled median |
| --- | ---: | ---: | ---: |
| Queue | 419.321 ms | 27.695 ms | 9.067 ms |
| Two-wide | 10.429 ms | 10.679 ms | 10.550 ms |
| Spread | 2.348 ms | 2.488 ms | 2.351 ms |

The queue's forecast portion falls from 381.227 to 8.636 ms per pass. Blocked
two-wide and spread snapshots make no forecast queries, so their timings remain
close to the control. Raw outputs are under `builds/forecast_performance/` as
`before.json`, `disabled.json`, `final.json` and `summary.json`.

## Rendered full field

A natural race start used all 32 AI plus the autopiloted player, normal
mirrors/shadows/audio, no telemetry, and no instrumentation or fixed-FPS flag.
The recorded window size was 1920 x 1080 on the RTX 4060 Ti. Formation took
47.68 simulated seconds; the opening green sample covered 15 simulated seconds.

| Phase | Mean FPS | p95 frame time | p99 frame time |
| --- | ---: | ---: | ---: |
| Formation | 59.09 | 17.18 ms | 19.95 ms |
| Opening green | 47.25 | 29.37 ms | 31.77 ms |

The opening green sample still contains one 593.65 ms hitch and is not locked
to 60 FPS. The sandbox also reported an unavailable shader cache; this report
does not assign the hitch a cause. These results establish the removal of the
large planning regression, not perfect full-field frame pacing. See
`rendered_start.json` and `tmp/native_forecast_rendered.log`.

An initial instrumented headless run exposed an invalid `requested_speed` read
when the rival was the player autopilot's ordinary `oval_driver`. Tow preparation
now requires the rival to support the ICR2 forecast interface. The subsequent
rendered run had no script errors. Do not use that preliminary headless run as
a clean performance control.

## Validation and use

- `validate_indy_attack_forecast.gd -- --verify-ai-kernels --no-telemetry`:
  241 numerical comparisons, zero error, plus cache-lifetime and safety checks.
- The three-car, three-circuit replay with native verification has exactly the
  same frames, decision events and summary as `builds/indy_single_groove/after.json`.
  Its 1,818 forecast comparisons differ by at most 1.14e-13; 42,804 speed and
  7,138 wake checks also pass.
- `validate_indy_groove_speed.gd -- --verify-ai-kernels --no-telemetry`:
  1,342 normal-line samples unchanged, 4,096 speed checks and 14 forecast checks,
  with zero verification failures.
- Rust release build, Rust formatting and whitespace checks pass.

The release DLL is rebuilt in `game/ai/native/bin/indy_ai_kernels.dll`.
Fully close and reopen Godot before trying the fix: the extension is not
reloadable. An existing exported game needs a fresh export containing this DLL.
