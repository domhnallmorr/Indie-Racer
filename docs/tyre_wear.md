# Practice and race tyre wear

At Indianapolis, player tyre wear is reduced by 10% after the shared stint
calibration. This applies to rolling and scrub wear in every session that
consumes tyres; AI wear and other tracks keep their existing rates.

Practice, private testing and races track four tyre conditions, ordered FL, FR,
RL, RR. Formation, pit-lane travel, stationary service and qualifying do not
consume tyres. Conditions are clamped to 0-100%; service replaces all four.

The player and bicycle physics use each wheel's contact load and slip velocities.
Each physics substep accumulates effective wear metres:

- Rolling wear = contact speed * time * (0.75 + 0.25 * load ratio), where
  load ratio = wheel load / (total contact load * static wheel share).
  Each wheel's reference share is half the configured axle weight fraction.
  At 43% front weight the references are 21.5% per front and 28.5% per rear.
  The static split gives equal rolling wear at equal speeds. Changes in aero
  balance and longitudinal or lateral load transfer still affect wear.
  Loaded outside tyres wear faster; unloaded tyres do not wear. Normalizing by
  total load keeps downforce from multiplying the baseline rolling wear.
- Extra scrub wear = 0.5 * slip work / static wheel load * slide multiplier. Slip work sums absolute
  longitudinal force * wheelspin/lock-up velocity and lateral force * sideways
  contact velocity, integrated over time. Normal cornering scrub contributes;
  large slides, wheelspin and locked wheels increase it. Stationary wheelspin
  can wear a loaded tyre; airborne wheelspin cannot.
- The slide multiplier is exactly 1 up to peak combined-slip demand (1.0).
  Above peak it is `1 + 8 * clamp(demand - 1, 0, 1)^2`, capped at 9.
  Demand 1.25 gives 1.5x scrub wear, 1.5 gives 3x, and 2.0 or above gives 9x.
  This amplifies only scrub wear; rolling wear is unchanged. It uses force
  demand rather than delivered grip usage, which falls after breakaway.
  Lateral slides, wheelspin, lock-ups and mixed slip share the same curve.
  Wear accumulates for the actual time spent sliding, with no delayed threshold
  or lingering penalty after recovery. A short excursion costs less than a
  sustained slide; unloaded contacts still do not wear.
- Each wheel's condition scales its own tyre force capacity, so front wear
  changes front grip and rear wear changes rear grip. No second aggregate grip
  penalty is applied to the physical car.

The scrub coefficient `TYRE_SCRUB_WEAR_SCALE` in `bicycle_model.gd` is provisional
(gameplay tuning, not measured rubber loss). Wear uses every physics substep
rather than a single final slip sample. Physical contact travel can differ from
actual chassis distance during collisions; fuel still uses actual travel.

Profile-driven AI has no contact-slip simulation and currently consumes equal
rolling wear on all four tyres from distance. Its pace penalty uses average
condition. It does not invent sliding estimates from the racing line.

Initial tuning lives in `game/vehicle/player_state.gd`:

- Baseline: one percentage point per 1,609.344 metres, or 100 nominal mile laps
  from fresh to fully worn. Fuel capacity does not change tyre life.
- Indianapolis scales tyre life by 35/24 to match its 35-lap full-tank fuel range.
  Wear per metre is 24/35 of the previous value for both player and AI, preserving
  end-of-stint condition at the same driving style. This applies to contact/slip
  wear as well as profile AI distance wear, and persists with smaller race tanks.
- Every car, including the player, receives a seeded wear multiplier in practice
  and races. A separate random stream preserves fuel and failure draws. The
  multiplier persists through pit stops; the same session seed and car identity
  repeat the setups, independently of grid position.
- Player and bicycle AI: each tyre's grip follows `1 - 0.30 * (1 - condition)^2`.
  Grip is 100% fresh, 92.5% at half condition, 80.8% at 20% condition and 70%
  when exhausted. The bicycle AI
  planner also accounts for the reduced grip.
- Reference-profile AI: target lap time gains up to 2.0 seconds, separately from
  the existing fuel-weight penalty. These are provisional gameplay values, not a
  measured equivalence to the player's grip loss.

Player and AI tyre changes run concurrently with fuel delivery and take at
least six seconds. See [race stop timing](race_pitstops.md) for delays.
F5 shows average condition in the
header and a percentage and bar beside each wheel on the car diagram. The wheels
and bars show green above 50%, amber above 25% and red at 25% or below.
Practice pit-box arrivals restore fresh tyres for the next stint.
At zero condition the penalty stays capped; there are no punctures or retirements.
AI pit decisions remain fuel-driven. Compounds, flat spots and tyre-driven pit strategy are future
extensions. Telemetry appends `fl_condition`, `fr_condition`, `rl_condition`, and
`rr_condition` columns (0-1).

## Simple tyre temperature

Practice, private testing and races start with cold tyres, with no warmers.
Every replacement set is also cold. All four tyres share one warm-up state:

| Full laps on this set | Temperature progress | Temperature grip factor | Default profile AI lap penalty |
| --- | --- | --- | --- |
| Cold / leaving pits | 0% | 92.5% | +2.0 s |
| Outlap completed | 12.5% | 93.4375% | +1.75 s |
| 1 after outlap | 37.5% | 95.3125% | +1.25 s |
| 2 after outlap | 62.5% | 97.1875% | +0.75 s |
| 3 after outlap | 87.5% | 99.0625% | +0.25 s |
| 4+ | 100% | 100% | +0.0 s |

These are provisional gameplay settings in `player_state.gd`. Temperature grip
multiplies each physical tyre's existing wear and puncture factors; profile AI
adds its temperature penalty to its wear and fuel penalties. No grip or pace
bonus remains once fully warm. The AI time penalty is a tuning approximation,
not a measured equivalent of the player's physical grip reduction.
Phoenix's AI profile sets `cold_tyre_penalty_scale` to 0.625, for a fully
cold lap-target penalty of 1.25 s that tapers to zero with the same warm-up.

The first on-track forward start/finish crossing on a set awards a one-off
outlap credit worth half a normal lap's temperature gain. This also applies to
a set fitted partway through a timed lap; it never inherits a full lap from
the preceding set. Subsequent heating requires valid full laps through the
ordered timing gates. Reverse crossings and skipped gates cannot add full-lap
heat, and repeating the finish crossing cannot repeat the outlap credit.
Pit-lane completions earn no heat. Formation does not heat
tyres; valid caution laps do. There is no cooling, overheating or speed-dependent
heating. Qualifying retains its existing fixed grip and disabled tyre wear.

F5 displays cold/warming/at-temperature status, completed warm-up laps and the
temperature grip factor alongside tyre condition. Telemetry appends
`tyre_warmup_laps`, `tyre_temperature_fraction` (0-1), and
`tyre_temperature_grip`, with warm-up constants in the run metadata.

Validation: `--headless --path . --script res://tools/validate_tyre_temperature.gd`.

Variation settings live in `content/vehicles/open_wheel/physics/tyre_wear.cfg`:

```ini
[variation]
enabled=true
min_multiplier=0.85
max_multiplier=1.15
```

Lower multipliers preserve tyres longer; 0.85 means 15% slower wear and 1.15
means 15% faster wear. Set `enabled=false` for baseline 1.0 wear on every car;
this disables variation, not wear itself. Bounds must be finite and positive,
with minimum no greater than maximum. Equal bounds give a fixed multiplier.
Missing or invalid configuration warns and falls back to baseline wear.
Settings are loaded at session start; start a new session after editing.
At full temperature, fresh-tyre grip is unchanged; fully worn physical tyres
lose 30% capacity. The profile AI wear penalty remains the provisional two seconds,
with a separate cold-tyre penalty during warm-up.

Validation: `--headless --path . --script res://tools/validate_tyre_wear.gd`.

Indy calibration (16 October 2026): the first four-wheel tuning exhausted the
right rear with 8.45 gallons remaining. The recorded stint ended with 5.47 gal
and FL/FR/RL/RR at 55.5/6.3/23.2/0%. Strong linear load weighting and the initial
4.0 scrub coefficient consumed tyres too quickly in normal oval cornering.
The revised load sensitivity is 0.25 and scrub coefficient is 0.5. Replaying
recorded contact totals and extrapolating to 35 gallons leaves the worst tyre
at about 19% even with the maximum 1.15 wear multiplier. This is a projection
at recorded forces and driving; stronger worn grip loss can change future
slip, pace and wear, so an on-track stint remains necessary for final tuning.

`tools/analyse_tyre_stint.py path/to/practice.csv` summarizes a single stint;
`tools/fixtures/indy_tyre_stint_2026_10_16.json` retains the recorded contact
integrals for the wear regression. Telemetry metadata now records the wear
multiplier, coefficients and grip curve to support further comparisons.

Post-peak calibration: a controlled 90 m/s, 2000 N front contact test produces
about 2.60x total wear at twice peak demand versus peak demand, including the
real tyre curve's force falloff. This is an illustrative test, not a fixed total
wear multiplier: actual total wear depends on contact load, force and slip speed.
The recorded Indy fixture includes post-peak weighted scrub integrals; its
full-tank projection still leaves more than 15% on each tyre at 1.15 wear rate.
Telemetry wear metadata identifies this model as `load_scrub_v4` and records
its post-peak gain and cap.

## Rolling wear comparison, 15 December 2026

Rear excess is total rear wear divided by total front wear, minus one.
These estimates hold driving and scrub fixed. They exclude feedback from
changes in grip. The right rear remained the most worn tyre in every sample.

| Recording | Set | v3 rear excess | v4 rear excess |
|---|---:|---:|---:|
| Atlanta, 14 Dec, 15-40-56 | 1 | 11.7% | 4.7% |
| Indianapolis, 13 Dec, 13-19-07 | 1 | 9.7% | 3.7% |
| Indianapolis, 13 Dec, 13-19-07 | 2 | 11.6% | 4.5% |
| Indianapolis, 13 Dec, 13-19-07 | 3 | 11.6% | 4.5% |
| Indianapolis, 16 Oct fixture, replaying both formulas | 1 | 11.8% | 4.8% |

For December v3 CSVs, use `python tools/analyse_tyre_stint.py path/to/practice.csv --stint 1 --life-m 192084.39375`
for Atlanta or use `--life-m 260773.333333` for Indy. The recorded metadata
contains base life, so these values include the circuit's fuel range adjustment
and Indy's player discount. Compare `last.conditions` with `v4_conditions`.
The analyser applies the rolling difference on frames with recorded wear.
The historical `load_weighted_contact_m` integral uses a 25% reference per
wheel. Divide it by twice the static axle fraction before blending it with
plain distance for v4.
