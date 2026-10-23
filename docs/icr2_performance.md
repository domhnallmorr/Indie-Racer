# ICR2 driver performance variation

ICR2 keeps each roster entry's authored `icr2_lap_s` as its baseline and adds
four small layers plus a race-long shape in `game/ai/icr2_performance.gd`. Positive offsets mean slower
lap times; negative offsets mean faster lap times.

| Layer | Range / behaviour |
| --- | --- |
| Weekend form | Uniform +/-0.25% by default, +/-0.4% for the 2001 roster; shared across qualifying, practice and race with the same weekend seed. |
| Qualifying/race aptitude | Default: fixed per driver identity, up to +/-0.15%, with an opposite race offset. The 2001 roster supplies separate authored qualifying offsets with no opposite race penalty; track compression applies to both baselines. |
| Stint character | A fresh draw per tyre set: ±0.10% starting offset and a trend reaching up to +/-0.15% (2001: +/-0.30%) after 25 green laps of driving time. The applied offset moves at no more than 0.0025 percentage points per second, including after tyre replacement. |
| Race form | Smooth transitions over 3–6 green laps of driving time. The amplitude is ±(0.10% + 0.20% × (1 − consistency/100)); typical 2001 ratings give about ±0.11–0.15%. |

With default settings, the original four layers stay within ±0.95%, including consistency zero
(±0.78% at consistency 85). With race-long shapes included, the final combined
offset is capped at ±1.0%. These are lap-target offsets,
not guaranteed changes to actual timed laps. They allow close drivers to trade
places while preserving the broader roster hierarchy. Track spread compression
affects the race baseline and authored qualifying gaps equally. Weekend, stint,
race-form and track-affinity offsets follow compression so all tracks retain
variation. The 2001 roster uses a wider weekend range; its final total still
uses the same +/-1% cap.

The final target is:

`(base_lap_target_s * (1 + performance_offset) + fuel_penalty + tyre_penalty) / (baseline_speed_scale * strength_speed_scale)`

Both native and GDScript planning already consume that shared target, as do
groove pace limits and tow braking preview. Fuel and tyre penalties remain
additive and retain their existing calibrations.

Qualifying uses weekend form plus qualifying aptitude. Practice and races use
weekend form plus race aptitude and the evolving stint/form layers. Dynamic
layers advance only while racing on track in a running session, and pause in
formation, under caution, in the pits and after the session ends. Driving time
divided by the track reference lap time supplies green-lap progress, avoiding
pit laps or caution laps advancing form. A new tyre set resets stint age and
draws new character, smoothly blending from the previous applied offset; race
form continues across stops. Race-long shapes follow the separate distance
timeline described below rather than the green-driving-time clock.

## Race-long shapes

Each driver receives a seeded shape per weekend from an independent random
stream, without changing the existing weekend, stint or form draws.

| Shape | Chance | Pace development |
| --- | ---: | --- |
| Steady | 50% | No race-long offset; existing fuel, tyre, stint and form effects still apply. |
| Gradual fade | 14% | Smoothly loses 0.10–0.35% relative to its starting baseline. |
| Gradual improvement | 14% | Smoothly gains 0.10–0.35% by the finish. |
| Late charger | 5% | Starts improving at 60–72% race distance, reaching a 0.30–0.50% gain by 93–100%. |
| Early peak | 9% | Starts 0.10–0.35% stronger, holds that advantage through 10–25%, then returns to baseline by 50–65%. |
| Mid-race sweet spot | 8% | Begins gaining at 10–25%, peaks at 45–60% with a 0.10–0.35% advantage, then returns to baseline by 80–95%. |

Strength and transition points vary subtly with the seed. All curves use smooth
transitions. These are underlying lap-target changes, so actual laps still
reflect fuel, tyres, drafting, traffic and the other performance layers. The
combined ±1% cap can limit a trend when several favourable/unfavourable layers
coincide. A late charger represents changing competitiveness; it does not
simulate track rubber physically.

All drivers use the leader's scored distance divided by scheduled race laps,
clamped to 0–100% and prevented from moving backwards. That shared timeline is
cached once per physics tick. It follows race distance even under caution;
pit stops and tyre changes never restart it, and lapped cars share the same
race phase. Qualifying, practice and formation have no race-long shape offset.
Shape selection is independent of grid position and current race position.

Independent random streams use each driver's existing variation seed, so fuel,
tyre wear, failures and strategy draws are unaffected. Default aptitude uses driver ID
instead and survives weekend seed changes. Optional roster `icr2_performance`
settings provide qualifying offsets, weekend ranges and track affinities; see
[the 2001 season balance](irl_2001_pace.md). Same roster, seed and driving
conditions repeat the same performance. Returning from qualifying to the weekend
retains the seed through the existing session selection. Starting a new random
weekend changes weekend/stint/form draws. No rubber banding uses race position.

ICR2 telemetry appends `weekend_offset`, `aptitude_offset`, `stint_offset`,
`race_form_offset`, `race_shape`, `race_distance_fraction`, `race_trend_offset`
and combined `performance_offset`. Pace offsets are fractional lap-time changes;
distance is -1 outside a race. The older bicycle controller is unchanged.
`driver.performance.enabled = false` isolates the historical calibration in
diagnostic fixtures.

Run `tools/validate_icr2_performance.gd` headlessly to check repeatability,
bounds, smoothness, fresh-set changes, qualifying/race order variation in the
2001 roster, actual controller target integration and session/caution/pit gating.
`tools/validate_icr2_race_trends.gd` checks all six curves, distribution across
10,000 seeds, deterministic selection, total bounds and timing/controller
integration through caution distance, pit service and qualifying exclusion.


## 2001 relative stint tuning (October 18)

The 2001 roster supplies `stint_trend_range: 0.003` and
`tyre_curve_range: 0.0055`. Other rosters retain the original stint trend and
no additional tyre curve. Season baselines, qualifying offsets and wear-rate
multipliers are unchanged. The new draws have their own random stream.

Every fresh set receives a pace-degradation character: 60% stay close to the
normal curve, 20% hold their pace longer and 20% fade more strongly. Strength
and onset vary with the seed. Physical tyre condition still falls using the
existing distance-based wear model. The new character modifies only the ICR2
pace penalty, without changing player tyre physics or physical tyre life.

For wear fraction `w`, the extra lap-target fraction is
`strength * 4*w*(1-w) * smoothstep(start, start+0.30, w)`, where start is
0.05-0.20 wear and signed strength is at most 0.0055. Most sets use at most
12% of that strength; hold/fade sets use 65-100%. Fresh and fully worn endpoints
match the original curve. The fractional offset uses the driver lap target,
capped at a 40-second reference on longer circuits. The final tyre penalty
remains nonnegative, and
validation checks that more wear never improves the underlying tyre curve.
The curve is separate from the capped form offset, just as ordinary tyre wear
is a separate penalty. Qualifying and disabled-performance diagnostics exclude
it. A new tyre set draws a new curve; race form and race-long trends continue.

`tools/validate_icr2_stint_balance.gd` checks 512 weekend seeds, two 25-lap
stints and 45 pairings per stint, using five-lap averages near the start/end.
It checks target changes, repeatability, bounds, monotonic degradation,
centering and the real controller target. These are target estimates; actual
seed-42 laps are recorded separately by `tools/measure_indy_clean_air.gd`.
