# Rust AI calculations

Windows x86-64, Godot 4.7+, pinned godot-rust 0.5.5. Rust is the required
runtime backend for slipstream arithmetic and racing speed preview. GDScript
owns controllers, candidate collection, pit routes, physics, racecraft and UI.
The old calculation formulas live in `tools/fixtures/gdscript_ai_reference.gd`
as a numerical test oracle, loaded only with `--verify-ai-kernels`.

The later slipstream sampling change runs wake searches at 10 Hz,
with player physics and smoothing at 120 Hz. AI simulation and smoothing now
run at 60 Hz, including close battles and pits; traffic decisions remain 15 Hz.
Use `--ai-hz=120` for the previous AI rate. The original Rust trial report used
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

`--ai-kernels=gdscript` is retired and reports an error. Older comparison
exports remain unchanged; use those to reproduce the historical trial.

The existing `--profile-indy-start` exported benchmark understands these flags.
Its JSON identifies the backend and any numerical verification failures. It
keeps normal graphics and runs formation plus the requested green sample.

## Boundary and semantics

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
