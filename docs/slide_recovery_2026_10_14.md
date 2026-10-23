# Slide recovery calibration — 14 October 2026

The driving model now broadens rear lateral post-peak falloff and closes the
throttle promptly on a lift. Stability and traction control remain at their
existing default of zero. This is empirical calibration of the existing tyre
model, not measured IndyCar tyre data or a reconstructed brush model.

## Cause and change

The current tyre model scales longitudinal and lateral elastic demand through
one radial envelope. Widening that entire envelope retains extra drive/braking
force as well as cornering force. The selected change evaluates rear lateral
falloff at twice the base width, while longitudinal force keeps the original
envelope at the same combined demand. The small-slip slope, peak, load curve,
front tyre response and 85% large-slip floor remain unchanged. Each component
is bounded by its fraction of the common peak; total force cannot exceed it.
Wheelspin/braking still consumes lateral support.

`rear_lateral_falloff_scale=2.0` in `tires.cfg` gives effective lateral width 4
with the existing base width 2. Setting it to 1 restores the shared envelope.

The former 3/s throttle ramp also applied to closing. Consequently, a lift from
full throttle could continue feeding wheelspin for 333 ms while the driver
countersteered. `throttle_release_rate_s=20` in `engine.cfg` reduces full closure
to 50 ms while preserving the 3/s opening ramp. Setting release to 3 restores
the previous actuator response. Engine/wheel inertia, clutch, differential and
coast torque remain active; wheel speeds are not reset when the driver lifts.
The response time is a provisional tuning value, not an engine measurement.

Archived parameter dictionaries lacking the new keys use the new model defaults;
replaying old controls therefore tests the current model rather than recreating
the original physics. Both A/B tools override these keys explicitly.

## Controlled comparison

`compare_slide_recovery.gd` compares the old calibration, each change in
isolation, and the selected pair. All candidates use the same synthetic driver.
Its countersteering feedback is `0.6*beta_deg - 0.08*yaw_deg_s`, capped at
16 road-wheel degrees and the actual available speed-dependent lock. No
production steering mapping is changed.

The earlier harness capped corrections at 8 degrees even where the car had
approximately 19 degrees available. That caused a nominal 0.2 s power catch to
reach about 89 degrees; allowing 16 degrees recovers it at 14.83 degrees without
a tyre change. This is a test-driver limitation, not evidence of additional
physical grip. These synthetic results cannot establish human reaction windows.

Fresh power-slide test: start at 25 m/s in second gear, settle at 20% throttle
and 2 degrees steering, then apply full throttle. Start the reaction timer at
3 degrees sideslip; correction releases to 10% throttle and countersteers with
the shared feedback. Maximum absolute sideslip:

| Correction delay after onset | Previous calibration | Selected calibration | Selected outcome |
| --- | ---: | ---: | --- |
| 0.0 s | 4.73° | 4.30° | Recovers |
| 0.1 s | 8.52° | 7.61° | Recovers |
| 0.2 s | 14.83° | 13.07° | Recovers |
| 0.3 s | 63.98° | 21.03° | Recovers above 20 m/s |
| 0.4 s | 89.61° | 89.56° | Spins |
| No correction | 89.80° | 89.74° | Spins |

At 0.2 s delay, recovery/settle time improves from 0.90 to 0.60 s. At 0.3 s,
the previous case nearly spins and ends at 6.13 m/s; the selected pair settles
in approximately 1.52 s and ends at 20.18 m/s. The timing is specific to this
controller and scenario, not a general guarantee of catchability.

Braking turn-in and heavy-braking steering reversal also recover through 0.3 s.
At that delay, their peaks change from 7.23 to 6.87 degrees and from 8.01 to
7.53 degrees respectively. Faster throttle closure causes a small increase
(less than 0.13 degrees) in the immediate braking-catch cases. Both slow and
fast steady-corner equilibria agree with the old calibration in this test.

## Validation and limitations

`validate_slide_recovery.gd` checks both directions at 0/0.1/0.2/0.3 s, steering
unwind and a full final second of stable motion, retained late/held-input spins,
and halving the internal integration step with identical outer input cadence.
The largest peak difference in the required catch cases is about 0.04 degrees.
It also checks zero load/grip, force budget, sign symmetry, unchanged front and
longitudinal forces, unchanged pre-peak response, monotonic lateral falloff,
the sliding floor, throttle closing/opening, and steady corner balance.

Passed: new slide-recovery validation, existing oversteer, tyre loads, steering,
driveline, bicycle model, gear shifts, optional fully assisted stability,
suspension setup/spin and force-feedback checks. The oversteer test's immediate catch improves from
4.65 to 3.10 degrees while holding throttle/steering still spins.

Existing recorded-handling failures were checked against the pre-change source:

- Surfers first-gear entry (170.5 s) violates its 5-degree contract before and
  after: 46.53 to 41.08 degrees. All four replay windows improve and continue to
  converge across input update rates. This failure is not fixed by this work.
- Texas recorded entry/exit/late lift cases violate their older bounds before
  and after. Peaks improve from 65.09/55.86/18.02 to 53.27/36.65/15.51 degrees.
  Engine braking and 60/120 Hz agreement remain present after the change.
- The older 200 km/h full-lock corner test requires radius below 122 m. The
  current working tree produces 126.468 m with both calibrations; the change
  does not account for that existing failure.
- Player scene validation fails its forward grass-re-entry assertion with
  exactly the same ending position before and after. The remaining pit,
  collision, reverse and banked-turn checks report no failures in that run.

The open-loop Surfers falloff recordings contain severe slides in several
windows with the current working tree. The selected calibration improves heavy
trail braking (89.60 to 75.06 degrees), first-gear exit (4.79 to 4.43 degrees)
and fast entry (49.50 to 34.49 degrees). Brake-to-power worsens modestly
(14.21 to 15.33 degrees), so the change is not a universal improvement.
The historical `clean_fast` name no longer describes a clean current-model
replay; both calibrations spin in that window.

Next assessment is a driven run, particularly lift-induced oversteer at speed
and brake-to-power transitions. The controlled comparison improves the recovery
window while preserving spin-out behaviour, but it does not certify every
setup, tyre condition, surface, input device or driver.

Run headless with:

```text
godot --headless --path . --script res://tools/validate_slide_recovery.gd
godot --headless --path . --script res://tools/compare_slide_recovery.gd
```

Results are written to `tmp/slide_recovery_validation.json` and
`tmp/slide_recovery_comparison.json`. The comparison accepts `-- --quick` to
skip the braking cases and recorded replays.
