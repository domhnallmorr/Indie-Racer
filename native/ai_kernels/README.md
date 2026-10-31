# Rust AI calculations

Windows x86-64, Godot 4.7+, pinned godot-rust 0.5.5. Rust is the required
runtime backend for slipstream arithmetic and racing speed preview. GDScript
owns controllers, candidate collection, pit routes, physics, racecraft and UI.
The old calculation formulas live in `tools/fixtures/gdscript_ai_reference.gd`
as a numerical test oracle, loaded only with `--verify-ai-kernels`.

The later slipstream sampling change runs wake searches at 10 Hz,
with player physics and smoothing at 120 Hz. AI simulation and smoothing now
run at 60 Hz, including close battles and pits; traffic decisions remain 15 Hz.
Use experimental `--ai-hz=30` to evaluate the full AI bundle at 30 Hz, or
`--ai-hz=120` for the previous AI rate. The 30 Hz trial improves FPS but has a
close-traffic contact regression; 60 Hz remains the default. It does not
reduce world/player physics or the configured 15 Hz traffic / 10 Hz wake rates.
The original Rust trial report used
120 Hz wake searches; `--slipstream-hz=120` restores that search-rate setting
(actual queries cannot exceed the car's update rate).

## Build

From the repository root, run `./tools/build_rust_ai.ps1`. Requires a Rust MSVC
toolchain and its Windows linker. Cargo dependencies are locked in `Cargo.lock`;
download/build caches stay in `tmp/rust_ai/`. The script generates the DLL in
`game/ai/native/bin/`, which is ignored by Git. The extension descriptor in
`game/ai/native/indy_ai.gdextension` is source-controlled. Build before opening
a fresh checkout in Godot; missing libraries stop startup with a build hint.

Release optimization is used for normal play, including when Godot runs from the
editor. `-Profile debug` is available for native debugging, but is unsuitable
for performance comparisons. The library retains gdext's default safeguards.
Close game/editor instances that loaded the DLL before replacing it.

## Run and verify

Normal editor play and direct EXE launch use Rust automatically. Optional
arguments go after Godot's `--` separator:

* `--ai-kernels=rust`: accepted for existing Rust benchmark commands.
* `--verify-ai-kernels`: compare Rust with the test-only GDScript formulas on
  identical live inputs. Rust still drives the car. Do not use this for timing.
* `--no-telemetry`: disable AI and player driving telemetry for the run.
* `--ai-plan-hz=30` / `--ai-plan-hz=60`: override steering/speed planning cadence,
  leaving movement/contact handling at the selected AI rate (normally 60 Hz).
  Indianapolis now defaults to strict 30 Hz planning through its track profile;
  other tracks keep their authored rates. `--ai-plan-guarded` restores optional
  close-traffic/pit full-rate overrides; `--ai-plan-strict` disables them.
  Mode/ghost transitions always refresh immediately. See `docs/performance.md`.

`--ai-kernels=gdscript` is retired and reports an error. Older comparison
exports remain unchanged; use those to reproduce the historical trial.

The existing `--profile-indy-start` exported benchmark understands these flags.
Its JSON identifies the backend and any numerical verification failures. It
keeps normal graphics and runs formation plus the requested green sample.

## Boundary and semantics

`IndyDirtyAirTrail` stores one source's recent driven path in a bounded native
deque and projects dirty-air observers onto it. GDScript supplies poses, physics
frame/rate, speed and track identity and retains eligibility/search cadence.
The 1.5 m sample spacing, 90 m retained trail, reset/teleport rules and returned
local source frame match the original script. Only the nearest segment's frame
is built. Tow still uses the actual source transform and its existing kernel.
`tools/fixtures/dirty_air_wake_reference.gd` records a separate oracle history
only with `--verify-ai-kernels`; reports include path checks and maximum error.
Build the DLL after this API change. `validate_dirty_air_path.gd`,
`diagnose_indy_corner_dirty_air.gd` and `profile_dirty_air_wake.gd` cover geometry,
driven behaviour and isolated CPU cost respectively.

Speed profiles are copied once into native `Vec<f64>` storage per driver.
Live pace, fuel/tyre factor, lane, tow and car dynamics are scalar call inputs.
Optional groove geometry is also cached once. `groove_speed_limit` supplies an
additional braking envelope from physical outward displacement and corner phase;
GDScript combines it with the base result and owns the passing-cost forecast.
Indianapolis enables it through `ai/groove_speed.json`. Build the DLL after
updating this API; `validate_indy_groove_speed.gd` covers the native/reference
comparison and fixed-line movement with `--live --verify-ai-kernels`.
GDScript retains pit-exit route handling and deciding whether tactical limits
apply. Changing authored profile arrays requires rebuilding the cached profile,
just as it does for the existing precomputed GDScript weights.

Slipstream eligibility and candidate collection remain in GDScript. Each query
passes all current candidates to Rust in one call using reusable packed buffers.
There is no engine access inside the native arithmetic loop. This deliberately
keeps current sequential movement/contact semantics: no once-per-tick snapshot,
delayed opponent state or worker threads. The benchmark includes data-gathering
and transfer costs, so it measures the practical gain of this boundary.

Godot vector operations use f32, while script scalar calculations use f64.
The Rust code preserves this distinction and operation order; no fast-math
flags or unsafe arithmetic optimizations are enabled.

## Verification

The attack/tow forecast also runs inside `IndySpeedProfile`. Racing-line,
alternative-lane and distance geometry is loaded once per profile. Each forecast
passes compact live car snapshots, then integrates the original 0.25 s steps
entirely in Rust, including braking preview, tow release and lane lengths.
There are no GDScript callbacks or engine-property queries in that loop.

Within one synchronous traffic decision, snapshot inputs and repeated forecast,
lane-offset and clearance queries are reused. These caches are cleared before
returning to live movement/speed guarding; they do not persist between decisions
or reduce the normal traffic update rate. Current safety queries retain their
fresh inputs.

`tools/fixtures/attack_forecast_reference.gd` retains the original script
calculation as an oracle. `validate_indy_attack_forecast.gd` with
`--verify-ai-kernels` checks straight/corner/lap-seam cases, fractional lanes,
hold times, tow preparation and safety fallback. `profile_indy_attack_forecast.gd`
measures complete 32-car traffic updates in queue, two-wide and spread layouts.
Use `--without-forecasts` for its baseline. Those timings are CPU costs, not FPS.

Run Godot headless, `--path . --script res://tools/<test>.gd`, followed by
`-- --no-telemetry --ai-kernels=rust --verify-ai-kernels`:

* `validate_rust_slipstream`: wake boundaries and random multi-leader geometry.
* `validate_pack_work_reuse`: all five track profiles and varied live car state.
* `validate_slipstream`: integration, player/AI, dirty air and exclusions.

For full-field trace comparison use `tools/profile_indy_race_start.tscn` with
`--headless --fixed-fps 120`, then `-- --no-telemetry --verify --instrument
--seconds=20 --ai-kernels=rust --output=<path>`. Here `--verify` captures car
checkpoints; it does not enable the extra native/GDScript shadow calculations.
Headless timing is CPU throughput, not displayed FPS.

## Export

Build the library before exporting. A normal Godot Windows export includes the
GDExtension library. For `--export-pack`, copy
`game/ai/native/bin/indy_ai_kernels.dll` beside the EXE at that relative path.
Other platforms require an additional library build and descriptor entry.
