# Indy two-car experiment

`tools/record_indy_duel.gd` records a controlled three-circuit flying-start duel
between Airton Daré and Sarah Fisher. It runs the current production ICR2 AI,
movement, traffic planning, drafting, groove speeds and contact handling at
120 physics steps per second. It is an isolated racing experiment, not a full
race session with formation, scoring, cautions or pit strategy.

Seed 42, strength 100, warm tyres, 20 gallons initial fuel. Fisher starts 45 m
ahead near the Turn 4 exit. The experiment sets Daré's pace scale to 1.02 and
Fisher's to 0.99 to encourage a passing interaction. Fuel evolves normally.
Other cars and the player are disabled and removed from collision/traffic
consideration. Incidents, pit cycles and mechanical failures are disabled.
No production tuning or driving code is changed by these tools.

From the project directory (substitute your Godot executable):

```powershell
& 'C:/Users/domhn/Documents/Godot_v4.7.2-stable_win64/Godot_v4.7.2-stable_win64_console.exe' --headless --path . --fixed-fps 120 --log-file "$PWD/tmp/indy_duel.log" --script tools/record_indy_duel.gd -- --laps=3
python tools/build_indy_duel_replay.py builds/indy_duel/trace.json builds/indy_duel/replay.html
```

The output is an HTML fragment for the inline visualization viewer. For a
standalone preview, use the visualization skill's `scripts/render.py` to wrap
it. The trace and generated previews live under ignored `builds/indy_duel/`.
The recorder also accepts `--output=res://builds/other/trace.json` and laps 1–20.
It also accepts `--no-attack-forecast` for the original launch decision.
Use `--no-tow-run` to retain the forecast-only following guard for comparison.
Pass `--cars=3` to add Billy Boat approximately 90 m ahead of Daré with pace
scale 0.98. The default three-car trace is `builds/indy_three/trace.json`;
`--cars=2` retains the original setup. The replay builder accepts either trace.
The current lateral view places inward (negative metres) at the top and outward
(positive metres) at the bottom, including car positions and chosen-lane marks.

The three-car run completed in 118.5 simulated seconds. Final order was Daré,
Fisher, Boat. Fisher's pass counter incremented at 67.5 s; Daré's two attempts
were recorded as aborted even though he ultimately led on physical progress.
The replay preserves that distinction between position and tactical counters.
Fisher recorded two car-contact physics steps; all three recorded zero wall
impacts. Contact-step totals are not a count of distinct collision incidents.

## Reading the replay

- The overview shows recorded track-local X/Z positions. Marker sizes are
  enlarged to make both cars visible.
- The unwrapped view magnifies lateral separation. Forward positions use
  continuously unwrapped progress from the same experiment origin, retaining
  Fisher's initial lead. The longitudinal scale expands when the cars separate.
- Filled cars show actual positions; hollow marks show the chosen lane at that
  point. Lane targets are distinct from actual positions and steering lookahead.
- Shading is the AI driving corridor, not all paved surface. Indy currently
  uses the legacy lateral coordinate: distance outward from the inner corridor
  boundary minus 8 m. Zero is not necessarily the physical road centre. The
  corridor's outer boundary varies with its recorded geometric width.
- Position/speed data is sampled at 10 Hz and interpolated for animation.
  Discrete decisions are observed at 120 Hz. Previous/next decision skips
  speed-constraint-only changes but retains state, lane, blocked, pass and abort
  changes. Every constraint transition remains in the JSON event log and the
  current readout.
- Explanations translate reported states and traffic constraints. They do not
  claim to log every rejected candidate or prove a unique cause for a decision.
- Lap equivalents count from the flying-start marker rather than the track's
  scoring line. Capture stops at the first 10 Hz sample where all cars have
  passed three circuit lengths from the common experiment origin.

## Validation

The builder checks schema, finite numbers, increasing sample times, field
counts, unwrapped forward progress and the inline size limit. The browser check
`tools/check_indy_duel_replay.cjs` accepts an absolute wrapped preview path and
a directory containing the Playwright package; it exercises seek, decision
navigation, play/pause, end bounds and narrow layout, saving review screenshots.

The initial three-circuit run completed in 117.9 simulated seconds: one Daré
attempt and one completed pass, no aborts, no recorded car-contact steps and no
wall impacts. The first passing commitment appeared at about 14.75 s, the pass
counter incremented at about 36.82 s, and the return to RACE began at about
40.08 s. These observations apply to this seed, setup and current working tree.

## Passing forecast comparison

The original three-car trace is preserved in `builds/indy_pass_forecast/before.json`;
the repeat with the new launch forecast is `after.json`. Build a synchronized
comparison with:

```powershell
python tools/build_indy_duel_replay.py builds/indy_pass_forecast/after.json builds/indy_pass_forecast/replay.html --baseline builds/indy_pass_forecast/before.json
```

Comparison replays embed positions at 5 Hz to keep both runs under the inline
size limit; full source traces retain 10 Hz positions and 120 Hz observations
of decision changes. Selecting a run preserves replay time. The readout reports
when the planner stays in the tow because neither lane forecasts overlap.

In the repeat Fisher stays in the tow at 23.083 s and makes no attacks during
the three circuits. Daré records two attempts, one completed pass and one abort,
versus two attempts and two aborts previously. The physical finish order changes
from Daré/Fisher/Boat to Daré/Boat/Fisher. Contact steps change from [0,2,0] to
[0,0,0]; both runs have zero wall impacts. Completion takes 118.6 s versus 118.5 s.
This removes the observed weak launch but also makes Fisher more patient for
the whole run; it is one controlled experiment, not broad racecraft calibration.

Targeted forecast, live drafting/recovery and groove/native-equivalence checks
pass. `validate_racecraft_rules.gd` still fails its equal-speed queue-escape and
leaving-room-status assertions. A copy using the racecraft code from before the
forecast changes reproduces the same two failures; those pre-existing fixture
issues are outside this experiment.

## Coordinated tow preparation

`builds/indy_tow_coordination/before.json` preserves the forecast-only run.
`after.json` records the coordinated tow/attack decision with the identical
seed, drivers and starting setup. The replay selector preserves time across
these runs. New traces also include `pace_before_traffic_kph`, displayed beside
the final speed request; acceleration and corner handling still determine the
actual speed. A nonzero wake therefore need not translate to the full requested
speed immediately. Source traces remain at 10 Hz and replay comparisons at 5 Hz.

Fisher begins `building_run` at 23.367 s and selects the inside attack at 24.3 s.
Her actual gap is about 15.35 m then, with 1.73 m/s closing speed. At 30 s she is
4.70 m behind Boat and closing at 1.54 m/s, versus 11.24 m and 0.51 m/s in the
forecast-only run. She subsequently reaches overlap and a prolonged battle.
The experiment finishes at 118.9 s with no car-contact steps or wall impacts.
Physical order is Fisher/Daré/Boat. The tactical counters record one aborted
attempt each for Fisher and Daré; they are not a count of all physical position
changes, including later moves after a target is released.

The focused fixture checks that 2.5 s of tow buildup makes the recorded approach
viable but a 3 s hold is too late. It also verifies immediate cancellation for
an occupied escape, a braking/stopped leader and insufficient corner-entry room.
Live drafting/recovery and native groove checks pass, as do replay comparison,
seek, playback and narrow-layout checks.

## Indy single-groove balance

The next experiment preserves the coordinated-tow run as
`builds/indy_single_groove/before.json` and uses the revised Indy-only profile in
`after.json`. The profile is also embedded in new traces for reproducibility.
Build its comparison using `--before-label "Previous groove balance"` and
`--after-label "Indy single-groove tuning"` with those paths.

The high-line cost now reaches 10% at 3.75 m outward from RACE, with a 1.25 m
free band, and releases over only the final 15% of each corner region. Inside
exit loss is zero. This replaces the former early high-line recovery and 3.5%
inside exit loss. Fixed-groove T3 tests measured high/low entry speeds of
322.59/362.22 km/h and late-corner exit speeds of 311.81/339.16 km/h. Normal
moving-line speed remained equivalent within 0.000001 km/h. There were no
contacts or departures in these isolated tests; 8,605 native/reference speed
checks had zero error.

In the three-car repeat, Fisher completes the inside pass of Boat at 35.833 s.
Boat later takes the inside and completes a pass back at 52.983 s. This avoids
the earlier persistent side-by-side stalemate, without favouring a named driver.
The run completes at 118.9 s, with no wall impacts. Fisher records contact on
two consecutive observation ticks at 52.817 and 52.825 s during the second
battle; a contact flag can persist across two 120 Hz observations of a 60 Hz AI
step, so these are not two independently counted impacts. Final physical order
is Daré/Boat/Fisher. The reference-to-track lateral mapping and the existing
side-room steering remain as described above.
