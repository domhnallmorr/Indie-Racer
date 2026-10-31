# Indianapolis profile planner prototype

Current startup defaults (30 October): Indianapolis uses the active F9 profile
planner, +50% AI draft, 60 Hz AI movement/contact handling and 30 Hz steering/
speed planning, including close traffic and pits. Other tracks retain their
authored cadence/guards. These settings load during ordinary menu play; no
trial launcher or startup flags are required. F9 switches to existing AI and
back; Ctrl+F9 switches draft strength independently. The separate run-action
controller remains opt-in. Active planner traces are off unless a log directory
is explicitly requested, so default driving does not add trace-file writes.
The earlier trial reports below describe their then-current settings.

Inside-to-RACE returns now use 220 m of blending distance at Indianapolis
(attacks retain 90 m). Corner and front/rear merge checks use the same return
duration. A late T1-exit return, such as Greg Ray's 30 October run, no longer
fits in the short chute: the car holds its inside path through T2 and returns
gradually on the back straight when traffic permits. The inside-recovery
validator covers this recorded position, deferred completion, blend rate,
overlap and blocked merges.

Latest driving trial: failed inside passes are reconsidered at corner exit.
After two seconds of commitment, a car over 12 m behind, gaining no more than
0.2 m/s, releases its attack if it has lost over 2 m from its best gap or made
no progress for over two seconds. Overlap retains commitment. Return to RACE
still needs blend/settle distance and front/rear clearance. This releases failed
attacks in the
T1–T2 short chute, which cannot satisfy the older three-second straight stall
timer; the return itself waits for enough room for the gentler blend.
The profile overlay respects recovery cooldowns. The real-geometry
validator `tools/validate_indy_inside_recovery.gd` covers failed, gaining,
overlapping and blocked returns.

Indianapolis `driver_pace_spread` is now 2.0 (previously 1.0), doubling roster
lap-target differences around the track reference. Top-ten target spread grows
from 0.215 to 0.430 s; full-roster target spread grows from 0.800 to 1.601 s.
These are tuning targets, not a historical lap-time fit or measured race gaps.
The fastest target also becomes about 0.124 s faster because the existing
formula is centred on the track reference. Qualifying uses the same scale.
Other tracks retain their own settings. The +50% draft trial and disabled
tow-seeking lane changes continue. Restore the earlier pace calibration by
setting `driver_pace_spread` to 1.0 in Indianapolis `ai/race.lp.json` and its
generator, `tools/build_indianapolis.py`.

Measured clean-air laps across all 32 cars (seed 42, strength 100, fixed 20 gal,
warm tyres, no traffic/tow/form variation) widened the fastest-to-tenth spread
from 0.142 to 0.325 s and full-field spread from 0.675 to 1.267 s. The fastest
car averaged 39.125 s before and 39.025 s after; the slowest 39.800 and 40.292 s.
Each car contributed two complete laps after the 80 s settling period, measured
at 120 Hz. These are isolated driven laps, not projected race gaps. Evidence:
`builds/indy_pace_before.json`, `builds/indy_pace_after.json`, and
`builds/indy_pace_comparison.json`. In-traffic best laps can still cluster due
to tow, so field spread needs the next driving test.

The prototype supports `off`, `shadow`, and experimental `active` selection.
Normal play now defaults to `active`. In Indianapolis, press **F9** to toggle the whole
field between existing AI and active profile lane selection. An on-screen label
shows the current mode; press F9 again to return to the existing AI.

The subsequent **+50% AI draft trial** is enabled at Indianapolis independently
of profile selection. **Ctrl+F9** toggles normal/stronger draft; F9 toggles the
profile planner. The badge shows both selections. The drag saving rises from
9% to 13.5%; player draft and other tracks retain normal strength. To compare
the complete original configuration, select both existing AI with F9 and normal
draft with Ctrl+F9. See `docs/slipstream.md` for results and startup overrides.
The retained-behaviour comparisons below predate this separate draft trial and
use normal draft strength (`--draft-scale=1.0` in the six-car recorder).

Active mode evaluates profiles at 2 Hz and rechecks cached choices against
current traffic every planning update. It retains existing pass viability,
corner/alongside restrictions, final clearance, lane blending, speed planning
and collision protection. It replaces the final lane preference, not the entire
encounter lifecycle. This is an experimental tactical overlay for driving tests.
Optional startup argument: `--indy-planner=active`. The F9 switch works without
command-line arguments. Nothing is saved permanently.

This adapts the NR2003 investigation's preparation architecture to this game's
metres, seconds, calibrated speed profiles and authored grooves. It does not
claim to reproduce NR2003's native speed solver, numerical rounding or decisions.

## Enable and roll back

Select Indianapolis normally and add these user arguments after Godot's `--`:

```text
--indy-planner=shadow --indy-planner-log-dir=res://builds/indy_profile_shadow_logs
```

With no log-directory argument, files go to `user://telemetry/indy_planner`.
The option applies only to ICR2 drivers with the Indianapolis profile and a valid
racing corridor. Other tracks continue using their existing AI. The argument
does not persist a preference or change track assets.

To roll back the line planner, use F9 or explicitly start with:

```text
--indy-planner=off
```

For an already-running driver, call:

```gdscript
driver.set_profile_planner_mode("off")
```

This flushes and closes its log and releases the observer/profile cache. No
legacy racecraft state needs restoration because shadow decisions never write
it. `set_profile_planner_mode("shadow", directory)` enables an individual driver;
`get_profile_planner_status()` returns its mode, readiness/error and log path.
Unsupported modes fail closed to `off`. Invalid profile or
log configuration leaves shadow mode off. Active mode can run without its
optional log if the profile is valid but storage is unavailable. Reconfiguration
closes any prior observer before accepting new track data.

Source edits include new modules/tools, driver and racecraft hooks, and an
autoload for the F9 switch/badge. Existing uncommitted project work was preserved. A local
copy of that file before this task is in
`tmp/indy_profile_prototype_before/icr2_driver.gd`; do not overwrite later work
with that snapshot. Runtime `off` is the supported rollback, without reverting
other project changes.

## Profile adapter

`game/ai/line_profile_adapter.gd` prepares three station-aligned grooves:
inside (`-1`), race (`0`) and outside (`+1`). It caches:

- Existing reference speed caps, with station-dependent driver rating scaling.
- Existing groove-speed factors and circular braking constraints.
- Actual 3D groove segment lengths and cumulative traversal estimates, including
  the closing segment.
- Upcoming narrow groove-separation conditions using an explicit metre margin.

Queries use a shared racing-line progress coordinate so all alternatives cover
the same track interval despite their different path lengths. The observer uses
a six-second-distance horizon clamped to 60–600 metres and samples from the
current station. Fuel, tyre and performance pace are applied through the current
lap-target ratio at observation time.

These are **static calibrated-cap previews**. They omit live acceleration,
tow/dirty-air forecasts, the separate tactical speed array and the full native
speed planner's changing constraints. Uniform live pace scaling does not rerun
the braking solve. The adapter does not read NR2003 LP files or insert unknown
native constants into the game's physics.

## Planner interface and observation

`game/ai/profile_tactical_planner.gd` exposes a pure
`evaluate(snapshot: Dictionary) -> Dictionary` interface. The snapshot supplies
current speed/lane, legacy target, horizon, encounters, and per-candidate travel
time, lateral position, clearance and corner-transition gates. The result gives
the chosen lane, reason, eligibility/rejection, limiting opponent, traversal
time, traffic delay, lane-change cost and total score for each candidate.

The initial policy compares profile time with a constant-speed queue estimate,
adds a lane-change cost and retains a legacy commitment within a small score
margin. These are explicit experimental SI assumptions, not recovered NR2003
weights. It rejects nonfinite input and falls back to the legacy target. It
performs no scene queries, random draws or live writes.

In shadow mode, `game/ai/profile_planner_shadow.gd` observes after a normal legacy
traffic update through an ICR2-driver override. It uses that update's cached
traffic snapshot and read-only clearance/corner queries. Shadow observations do
not call the attack forecast or reproject cars. Active run arbitration uses the
production forecast within the normal planning cache lifetime. Observations are
skipped during pits, formation, launch holds and ghost operation.

Shadow mode does not change tactical selection. Active mode can replace its
lane preference; both retain the speed planner, steering, collision guard,
simulation cadence and vehicle physics. Rolling back active mode lets legacy
racecraft resume from the current encounter/lane state, rather than restoring
an old snapshot that could force an unsafe instantaneous lane change.

## Decision logs

Each car gets a unique `indy_profile_<car>_<time>.jsonl` file. The first row
records the schema, profile summary, policy and limitations. Decision rows contain
the legacy target/state, shadow choice, candidate scores/rejections, nearby cars,
upcoming conditions and a disagreement flag. Valid decisions also include the
pure evaluator's complete input snapshot for replay.

Shadow sampling is at most once per simulated second per car, with car-dependent
phases. Active selection/logging is at 2 Hz. Rows flush every four decisions and on rollback/exit. Each
file is capped at 3,600 decision rows; a final `log_limit` record closes it and
stops shadow work; active control continues after its log closes. Regular driving telemetry settings remain separate: explicit
shadow opt-in requests these experiment logs even when regular telemetry is off.

Useful first review: queue disagreements. The current planner includes earned
momentum/tow and corner rules that this simple preview does not model; a different
choice is a diagnostic, not evidence that the shadow choice is better.

## Validation and repeatable field smoke

Run these with the installed Godot console, `--headless --path . --script`:

```text
tools/validate_line_profile_adapter.gd
tools/validate_profile_tactical_planner.gd
tools/validate_indy_profile_shadow.gd
tools/validate_indy_profile_active.gd
tools/validate_indy_profile_run.gd
tools/validate_traffic_cadence.gd
tools/validate_driving_plan_cadence.gd
tools/validate_indy_attack_forecast.gd
```

All pass on Godot 4.7.2. The integration validator uses the actual Indianapolis
scene, compares binary snapshots of live driver/car/craft/groove/cache state,
and replays an identical scheduled traffic tick with shadow enabled and disabled.
It also checks finite JSONL, logged-decision replay, per-driver opt-in, log limits,
track gating and rollback. Existing attack-forecast regression outputs match the
pre-change baseline, including 225 native cases with zero failures.

For a reproducible 32-car queue/two-wide smoke and logging check:

```powershell
& 'C:/Users/domhn/Documents/Godot_v4.7.2-stable_win64/Godot_v4.7.2-stable_win64_console.exe' --headless --path . --script tools/profile_indy_profile_shadow.gd -- --indy-planner=shadow --indy-planner-log-dir=res://builds/indy_profile_shadow_logs
```

The tool writes `builds/indy_profile_shadow_smoke.json`, including log paths,
CPU measurements and rollback counts. Seed 42 produced 192 decision rows across
32 cars; rollback removed all 32 observers. There were 93 disagreements out of
96 queue decisions and 6 out of 96 two-wide decisions.

The initial deliberately batched field measurements were 37.380 ms median for
queue observation and 35.797 ms for two-wide observation. These measure all 32
observers at once, including serialization; runtime sampling is staggered at
1 Hz per car. They are neither rendered frame times nor evidence of improved
race quality. Setup includes scene/track loading as well as profile construction.

The next step is to inspect logged disagreements, add missing momentum effects
where they change the ranking, and only then trial actual control in repeatable
two/three-car scenarios.

## Following and passing audit after the first driving test

The active handoff now preserves pass timers, best-gap history and attempt count
when it continues the same accepted target/opponent. Previously, disagreement
with the legacy recommendation could reset those fields even when the selected
target had not changed. New attempts are counted when a genuinely new pass starts.

Active mode has a narrow outside-approach exception to the legacy six-second
exclusion: **actual** closing speed must support full bumper clearance before
entry, with separate time for the remaining lane blend, settling and any tow
build wait. Launch holds, braking leaders, mid-corner starts, current clearance,
pass viability and final geometry checks still apply. Off/shadow retain the
legacy approach rule. This does not permit an outside corner pass merely because
the driver requests a higher speed.

Decision schema 2 records an `application` object after the final lane/blend
checks: requested and final lane, veto/continuation reason, blocked blend and pass
timer. Every active log also ends with control-outcome counts on close. This
distinguishes a proposed lane from one the controller accepted. Direct evaluation
without a driving update is labelled `evaluation_only`.

The audit left the 9 m collision-guard parameter and authored 10% outside corner
speed penalty unchanged. Equal-speed following at that margin matches the leader,
closer traffic slows the follower, and a stopped leader retains emergency braking.
The INI's annotated car-length value has not been transplanted into this response.

An important geometric bottleneck remains: OUTSIDE is within the existing 3.2 m
planning reserve of RACE at 1,312/2,012 stations (65.2%). In the controlled approach
case it was only 1.676 m away; with the inside route occupied, the production
planner correctly kept following. Permission to finish before the corner cannot
manufacture a separate passing route. This supports further work on coherent
alternative-path geometry/entry behaviour, rather than forcing unsafe clearance.

Validation: `tools/validate_indy_profile_racecraft.gd` covers qualified admission,
launch/wait/braking restrictions, occupied lanes, preserved commitment, unchanged
following response, real production decisions and rollback. A seeded one-lap
three-car run before/after finished in 39.4 simulated seconds with zero car or
wall contacts in both runs. Its trajectories were unchanged; no improvement in
overtaking or full-field train formation is claimed from that smoke test.
Evidence is in `builds/indy_train_audit/`.

Known baseline limitation: the older `validate_indy_corner_approach.gd` fixture
fails three assertions with both the pre-audit racecraft source and the updated
source (early Unser pull-out, an underway blend and seam approach). It also
reports unavailable player telemetry storage in this environment. These failures
were reproduced using the saved old source in memory, without restoring project
files; they are not counted as passing regression checks or repaired here.

## Live run decisions and six-car reproduction

`game/ai/profile_run_planner.gd` adds a bounded action preview for a settled car
following RACE on a straight. It compares pulling out now with another 0.5–2.5 s
in the tow, using the existing native acceleration, wake-release, path-length and
corner-speed forecast. A new intervention must forecast **full car clearance**,
including the existing rear bumper margin, with positive closing speed. The
first viable hold time is preferred; no qualifying action abandons the extra
proposal and lets the previous profile/legacy handoff continue normally.

**Run actions default to observation only**, including when F9 enables the
profile experiment. Controlled comparisons did not establish improved racing,
so the extra controller is not applied to normal active profile behaviour.
For deliberate candidate testing, add `--indy-run-actions` after Godot's `--`,
alongside `--indy-planner=active`. F9/off still rolls everything back. The log
header, every application row and driver status identify `run_actions_enabled`.

The forecast entry point now accepts an optional signed remaining-gap goal.
Legacy callers still target overlap and produce the same numerical results.
The full-clearance goal has its own cache key and numerical-oracle check; the
Rust solver and vehicle physics are unchanged. This is an open-loop forecast,
not a guarantee that a pass or subsequent merge will succeed.

Only active mode with that extra opt-in can apply a new run action. Building retains the draft leader
and checked escape; pulling out creates one encounter with preserved progress
timers. Existing corner holds, launch restrictions, braking-leader exclusions,
swept-path/rear clearance and final speed guards still apply. Cached escape and
corner permission are rechecked every traffic update. The legacy encounter
lifecycle still abandons stalled/losing attacks. F9/off releases all new policy
state and resumes the existing AI from the current physical lane/encounter.

Active log schema 3 adds the run action, completion goal, input speeds/tow,
candidate hold times, forecasts and current application outcome. A lane already
matching the legacy selection is now labelled agreement before clearance is
tested; following an occupied RACE groove is not falsely counted as a rejected
lane change.

`tools/record_indy_train.gd` reproduces six live cars, initially 22 m apart at
100 m/s, with seed 42, matched clean-air pace, warm tyres and equal fuel. Scenarios
`equal`, `faster_second` and `faster_third` give the nominated follower a 1.5%
pace advantage. Physics, slipstream, traffic planning and collision checks run
normally; unused cars/player are disabled. This is a controlled practice fixture,
not a complete race start, pit cycle or full-field validation. Example:

```powershell
& 'C:/Users/domhn/Documents/Godot_v4.7.2-stable_win64/Godot_v4.7.2-stable_win64_console.exe' --headless --fixed-fps 120 --path . --script tools/record_indy_train.gd -- --scenario=faster_third --seconds=180 --output=res://builds/indy_run/manual/faster_third.json
```

The first trial allowed extra moves on an overlap forecast. It passed the second
car sooner (34.6 s versus 50.6 s), but reached the leader later (71.7 s versus
58.6 s). That trial is not the final control policy. Requiring full clearance
and preserving the previous handoff when there is no qualifying extra action
avoids treating early overlap as evidence of a better race outcome.

Evidence and final comparisons are in `builds/indy_run/validated/` and
`builds/indy_run/summary.json`. The pre-change comparison is the previous active
profile experiment, not the default off-mode AI. A saved wrapper is loaded in
memory for baseline reruns; production source files are never restored over
later edits. Equal-pace train formation alone does not prove a pathfinding bug,
and this work does not claim to eliminate trains.

The full-clearance candidate was also slower through the two leading cars:
51.1/68.7 s versus the previous active policy's 50.6/58.6 s. Both 180 s runs
recorded two contact-flagged physics steps on the leading car and no wall events.
The equal-pace and faster-second 60 s cases had zero contact-flagged steps and
wall events. These results support keeping the added controller opt-in and
using its forecasts as diagnostics, rather than recommending it as a fix.
`builds/indy_run/retained/` verifies the final default observation configuration.
Its full 180 s trace (1,801 sampled frames, including lane, speed and encounter
state) is identical to the saved previous active policy. Targeted run, shadow,
active/F9 and racecraft checks pass, and the existing 225-case forecast regression
plus the new 30 run-goal oracle checks report zero numerical error. All 1,144
retained JSONL records parse with finite values. The older corner-approach
fixture failures documented above remain separate known baseline limitations.

The next investigation should compare predicted and actual pass completion
through the authored grooves, including lane convergence and corner exit.
Additional raw tow pace or a smaller safety margin would not resolve those
prediction/geometry limitations. No new speed bonus, outside-corner penalty
change, collision-guard reduction or player input change was introduced here.
