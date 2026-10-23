# 2001 IRL season balance

The October 18 rebalance replaces the Indy-qualifying-only race hierarchy.
Race pace and qualifying ability are separate authored estimates informed by
all 13 rounds of the [official season box scores](https://doctorindy.com/wp-content/uploads/2026/04/2001_IRL_OfficialBoxScores.pdf).
The extracted evidence is stored in `content/rosters/irl_2001/season_evidence.json`;
each entry also carries its own season summary and rationale in the manifest.
`tools/research_irl_2001.py PDF_PATH` regenerates the evidence with pypdf.
It verifies complete finishing orders and that lap-leader intervals sum to race
length on every round. The rotated finale's lap-leader summary is transcribed
explicitly; DNS entries remain in the raw evidence but are excluded from starts.

The [season standings](https://www.champcarstats.com/year/2001i.htm) provide a
cross-check: Hornish won three times and the championship; Buddy Lazier won four
times; Sharp finished third, with one win and three poles. Greg Ray took four
poles and led substantial mileage despite retirements. A retirement does not
itself imply poor pace, and qualifying speed does not determine consistency.
Starting position is supporting evidence, not a qualifying-speed measurement:
Indy's multi-day procedure and inherited cars make that distinction essential.

The table below contains gameplay estimates, not measured historical percentage
deficits. Running finishes, laps led, qualifying strength and competitive peaks
inform the estimates together; no single finishing-position formula determines
speed. Hornish and Buddy Lazier are closest on repeatable race pace, with Sharp,
Ray, Cheever and Jaques Lazier credible challengers. Boat, Giaffone and Salazar
retain strong race competitiveness without converting points directly to speed.

Limited-start guests receive conservative competitive priors rather than a
penalty for missing IRL rounds. Indy evidence informs their oval pace; the
[2001 CART standings](https://speedcenter.com/archive/races01/01standings.html)
support competitive Penske and Andretti estimates (de Ferran champion,
Andretti third, Castroneves fourth). CART standings do not provide an exact
cross-series speed conversion. Stewart and Luyendyk remain limited-sample
estimates; Gordon's 22 laps led at Indy prevent his 21st-place finish from
being treated as a direct speed rating.

## Runtime behaviour

`icr2_lap_s` now represents season race pace. The old field-average input is
preserved (within rounding), so the rebalance does not add a global speed boost.
Hornish's new input is 21.030577 seconds; these are legacy Mile Oval inputs,
not promised timed laps. Track reference pace, strength, fuel, tyre and speed
calibration remain in force. The original Indy qualifying mph is retained as
historical metadata, not used to generate the race baseline.

Each entry has optional `icr2_performance` settings:

- `qualifying_offset`: fractional change from its race baseline. Track roster
  compression applies equally to race and qualifying gaps. It has no opposite
  race penalty. Without this field, other rosters retain identity-seeded aptitude.
- `weekend_range`: +/-0.004 for 2001, shared across qualifying/practice/race for
  the same weekend seed. Other rosters retain the +/-0.0025 default.
- `track_offsets`: small additional affinities in both qualifying and racing.
  Penske benefit at Indy; Hornish and Buddy Lazier favour the short-oval proxy;
  Sharp and Buhl benefit at Texas. These are authored estimates based on the
  relevant 2001 evidence. Michigan and Surfers receive no invented historical
  affinities. The 2001 IRL season supplies no road-course calibration.

Existing smooth form, stint changes and distance-based race shapes remain.
The combined offset still caps at +/-1%. Weekend variation is independent of
race position; the same seed reproduces the same draws. Consistency is authored
separately (Hornish 91-97, Buddy Lazier 83-89, Sharp 85-91); cornering, braking
and throttle ranges remain modest supporting gameplay estimates.

## Authored gaps and evidence

Gaps are relative to the season race anchor before track compression, track
affinity, form, fuel and tyres. Qualifying and race use the same time anchor.
Poles below count first grid positions in the box scores; they are corroborated
against the season record, not inferred from a finishing result.

| Driver | Race gap | Qualifying gap | Starts | Wins | Poles | Laps led |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Sam Hornish Jnr. | 0.00% | 0.12% | 13 | 3 | 2 | 763 |
| Buddy Lazier | 0.05% | 0.30% | 13 | 4 | 0 | 437 |
| HÃ©lio Castroneves | 0.12% | 0.20% | 2 | 1 | 0 | 56 |
| Gil de Ferran | 0.15% | 0.15% | 2 | 0 | 0 | 30 |
| Scott Sharpe | 0.25% | 0.04% | 13 | 1 | 3 | 166 |
| Greg Ray | 0.32% | 0.00% | 10 | 1 | 4 | 363 |
| Michael Andretti | 0.38% | 0.65% | 1 | 0 | 0 | 16 |
| Eddie Cheever | 0.40% | 0.35% | 13 | 1 | 0 | 173 |
| Jaques Lazier | 0.45% | 0.18% | 10 | 1 | 2 | 139 |
| Robbie Buhl | 0.55% | 0.42% | 13 | 0 | 0 | 103 |
| Felipe Giaffone | 0.65% | 0.65% | 13 | 0 | 0 | 51 |
| Jimmy Vasser | 0.65% | 0.70% | 1 | 0 | 0 | 0 |
| Tony Stewart | 0.68% | 0.55% | 1 | 0 | 0 | 13 |
| Eliseo Salazar | 0.70% | 0.78% | 13 | 0 | 0 | 82 |
| Mark Dismore | 0.72% | 0.28% | 13 | 0 | 1 | 54 |
| Billy Boat | 0.75% | 0.85% | 13 | 0 | 0 | 26 |
| Bruno Junqueira | 0.75% | 0.65% | 1 | 0 | 0 | 0 |
| Jeff Ward | 0.85% | 0.38% | 12 | 0 | 1 | 50 |
| Robby Gordon | 0.85% | 0.40% | 1 | 0 | 0 | 22 |
| Al Unser Jr. | 0.90% | 1.05% | 13 | 1 | 0 | 76 |
| Donnie Beechler | 1.00% | 0.85% | 9 | 0 | 0 | 1 |
| Arie Luyendyk | 1.00% | 0.55% | 1 | 0 | 0 | 1 |
| Sarah Fisher | 1.12% | 1.05% | 13 | 0 | 0 | 0 |
| Airton DarÃ© | 1.15% | 1.15% | 13 | 0 | 0 | 6 |
| Buzz Calkins | 1.25% | 1.30% | 13 | 0 | 0 | 0 |
| Robbie McGehee | 1.35% | 1.40% | 11 | 0 | 0 | 13 |
| Shigeaki Hattori | 1.55% | 1.60% | 11 | 0 | 0 | 0 |
| Davey Hamilton | 1.65% | 1.60% | 5 | 0 | 0 | 0 |
| Didier AndrÃ© | 1.75% | 1.80% | 12 | 0 | 0 | 0 |
| Jeret Schroeder | 1.80% | 1.70% | 7 | 0 | 0 | 0 |
| Jon Herb | 1.95% | 1.95% | 6 | 0 | 0 | 0 |
| Cory Witherill | 2.05% | 2.00% | 2 | 0 | 0 | 0 |

## Reproduction and validation

`python tools/tune_irl_2001_pace.py` rebuilds settings, ratings and provenance;
`--check` verifies without writing. Driver identities, grid and liveries are
preserved. The generator is offline once the evidence JSON exists.

Run Godot headlessly with `--path . --script SCRIPT`:

- `tools/validate_irl_2001_balance.gd`: 2,048 seeds on all five runtime profiles,
  qualifying/race leaders and 10%, 50%, 90% race phases, deterministic replay,
  offset bounds and live controller integration on Mile Oval, Indy and Texas.
  `-- --live-only` runs just the controller integration checks.
- `tools/measure_irl_2001_laps.gd` with `--fixed-fps 60`: eight seeds, ten leading
  drivers, actual clean-air timed laps at Mile Oval. Fuel, tyre condition and
  temperature are held equal. The first two laps are excluded from means.
- `tools/validate_irl_2001.gd`: roster identities, liveries and season-relative
  reference-speed ordering under equal fuel and tyres, with form disabled.
- `tools/validate_icr2_performance.gd`: smoothness, repeatability, pit/caution
  gating, tyre changes and actual live driving with performance variation.
- `tools/validate_rosters.gd`: roster loading and invalid-setting rejection.

Machine-readable sweep and timed-lap reports are written to `builds/`.
Target sweeps describe underlying competitiveness, not race-win probabilities;
actual results still depend on traffic, drafting, strategy and failures.

## October 18 verification results

The 2,048-seed sweep passed on all five runtime profiles (10,240 track/weekend
scenarios). Both qualifying and race baselines use each track's actual roster
compression; weekend form and affinities follow that compression. The final
integration checks loaded all 32 controllers on three representative ovals and
verified separate qualifying/race targets with equal, fully warm fresh tyres.

| Track | Distinct quickest race starters | Sharp quickest at race start | Different qualifying/race leader |
| --- | ---: | ---: | ---: |
| Mile Oval | 9 | 3.9% | 65.4% |
| Indianapolis | 9 | 6.0% | 56.7% |
| Texas | 17 | 19.3% | 45.9% |
| Michigan | 18 | 9.4% | 48.8% |
| Surfers Paradise | 21 | 9.1% | 44.6% |

These percentages describe equal-condition lap targets, not win shares. The
race-phase sweep additionally sampled smooth stint/form/trend evolution at
10%, 50% and 90% of race distance. There is no race-position input or guaranteed
rotation of leaders. Penske are favoured at Indy; Hornish and Buddy Lazier
have the strongest mean race targets on neutral and short-oval profiles.
The preserved field-average legacy input is 21.2132147 seconds.

Roster identity/livery/speed-order checks, malformed-setting rejection,
64-seed performance smoothness/integration checks, 10,000-seed race-shape checks,
and full-field practice/race spawning on all five runtime tracks passed.
The field-spawn harness emitted an ObjectDB cleanup warning at exit; its spawn
and runtime assertions passed.

The eight-seed timed-lap check also passed: Hornish was quickest in three runs,
Castroneves in three, and Buddy Lazier in two. Each run compared ten leading
drivers over 180 simulated seconds at Mile Oval, excluding the first two laps
and holding fuel at 20 gallons, fresh tyre condition and fully warm tyres.
Full measured laps are in `builds/irl_2001_timed_laps.json`; the statistical
report is `builds/irl_2001_balance.json`. This is clean-air pace validation,
not an eight-race championship or a prediction of race-win shares.


## Subsequent stint variation tune

The season race/qualifying baselines above are unchanged. The 2001 roster now
uses a +/-0.30% stint trend (previously +/-0.15%) and an independent tyre-set
pace curve. Physical wear multipliers remain 0.85-1.15. See the implementation
and bounds in [ICR2 performance](icr2_performance.md).

A 512-seed target sweep covered 46,080 driver pairings across 1,024 stints.
25.1% of pairings changed by 0.2-0.4 seconds; 3.0% changed by more than 0.4.
Those are model-target estimates, not measured lap probabilities. Repeatability,
monotonic tyre degradation, curve bounds, centering, qualifying exclusion and
live controller target integration passed. Original performance and roster
validation also passed.

The actual seed-42 Indy run repeated all 500 measured laps under the same
conditions as the previous wear-enabled run: ten drivers, 50 laps, strength 100,
20 gallons fixed fuel, fully warm tyres, fresh sets after lap 25, no traffic,
drafting, incidents or pit-lane travel. Relative changes compare five-lap
averages at laps 3-7 versus 21-25, and 26-30 versus 46-50.

| Metric | Previous | Tuned |
| --- | ---: | ---: |
| Largest relative gain, first stint | 0.222 s | 0.396 s |
| Largest relative gain, second stint | 0.193 s | 0.272 s |
| Pairings changing 0.2-0.4 s, first stint | 3/45 | 11/45 |
| Pairings changing 0.2-0.4 s, second stint | 0/45 | 8/45 |

Cheever gained 0.396 seconds relative to Buhl in stint one; Buddy Lazier gained
0.272 relative to Greg Ray in stint two. Neither stint had a pair exceeding
0.4 seconds in this measured run. These are changes in relative lap pace,
not cumulative race gaps or guarantees for every seed.

`builds/indy_stint_comparison.png` and `.svg` show measured before/after laps
on identical axes; the `.json` report contains all paired measurements.
`builds/indy_clean_air_tuned_50_laps.json` and `indy_clean_air_tuned.csv` retain
the new raw data, while the earlier wear-enabled run remains intact.
`tools/plot_indy_stint_comparison.py BEFORE_JSON AFTER_JSON` regenerates the
comparison. The original seed-sweep figures earlier in this document describe
the model before this subsequent stint tune.
