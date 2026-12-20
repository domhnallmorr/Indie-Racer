# Two-wide AI racing prototype

For the current bounce response, stopping-distance guard, side-by-side room and
reduced straight-line speed spread, see [car contacts and pace](car_contacts.md).

Mile Oval practice now supports deliberate inside/outside passing, leaving room
through corners, holding a lane alongside another car, and returning to the fast
line once clear. It is enabled by the track's `ai/racing_corridor.json`. Missing
corridor data preserves the previous single-line driver. Stale or invalid corridor
geometry is rejected, with a warning when supplied to the driver.

Failed passing targets are released even when another car is nearby. Returning
to the racing line still requires a clear path, so abandoning a distant opponent
does not force a move across an occupied lane. This prevents the Michigan
Buhl/Boat/Calkins queue from preserving targets hundreds of metres ahead.

An attempt also ends early when the target stays more than 20 metres ahead and
at least 8 metres farther away than the best gap during that attempt for three
continuous seconds. This timer starts only after two seconds of commitment and
with the lane transition complete; recovering below either gap threshold resets
it. Close battles keep their commitment. Abandonment retains the four-second
retry cooldown and the existing swept-path clearance checks before returning to
RACE, including protection for rear traffic and cars alongside. These thresholds
are `passing_losing_min_gap_m`, `passing_losing_gap_growth_m`, and
`passing_losing_duration_s` in the shared tuning file. The existing 50-second
no-progress timeout remains as a fallback.

On a straight, a car can get stuck behind a slower leader before choosing a
passing lane. The AI checks for two continuous seconds behind the same car
with a planned pace advantage above the closing threshold (normally 0.8 m/s).
The follower must be within the collision guard gap plus the overlap distance
(13.5 m with the shared settings), losing at most 0.2 m/s and still below or
at the normal pull-out threshold. A faster approach can use the normal attack
immediately. A clean-air profile alone cannot release a speed-matched follower.

Changing leaders, losing the pace advantage, entering a corner or moving
between lanes resets the wait. The driver can recognise a queue during a
cooldown and act once it expires. A blocked exit is checked again on each
traffic update. Pass forecasts, corner entry, overlap and traffic along the
whole path still govern the choice. If an existing passing groove gets
blocked, the driver checks RACE first, then the opposite groove.

The lane planner preserves a new attack for two seconds, through the lane
change and while the car is gaining more than 0.2 m/s. Safety checks stay
active throughout. When a driver abandons an attack to regain the tow, the
driver waits two seconds before retrying. A stalled or losing attempt keeps
the four-second cooldown. Each new attempt starts with fresh progress timers.
See `tools/validate_racecraft_queue.gd`, `tools/validate_indy_tow_release.gd`
and `tools/validate_close_following.gd` for the queue and recovery scenarios.

Completed passes no longer require a fixed 22 m lead. Rear clearance uses the
actual collision-box rear/nose extents (4.35 m combined for two open-wheel cars),
a 2 m bumper margin, and the distance the rear car could close during the remaining
lane blend plus a 0.6 s settling allowance. At 105 m/s, a return to RACE at
Texas takes 0.67 s from the outside (70 m) or 2.10 s from the inside (220 m).
The two-second minimum pass commitment remains. Equal-speed rear traffic
needs approximately 6.35 m between car origins. Faster rear traffic requires
more clearance. The margin and settling
allowance are tunable as `rear_merge_bumper_margin_m` and `rear_merge_settle_s`.
The same prediction governs rear lane-clear checks; side-room steering releases
continuously as bumper clearance rises from zero to the margin. Other overlapping
cars still block the return independently. Front-traffic planning is unchanged.

## Lapped traffic

Under green, an AI car can ease off briefly when the race leader catches it.
The leader can be the player or an AI. The car ahead keeps its usual line
and the leader still has to find a way past. The player's controls are
unchanged. This behaviour does not depend on driver personality.

The same car must be the nearest car behind from at least 50 m back to
within 15 m, or the track's following reserve plus 3 m if that is larger.
At Kansas this means 23 m. Timing progress must also put the pursuer about
a lap or more ahead in the race. This accounts for a pair straddling the
timing line, where completed lap counts alone can be misleading.

A car that unlaps itself therefore keeps racing, even if the leader stays
in its slipstream. Waiting longer does not trigger a lift. Another chance
requires a new catch from at least 50 m away. When both AI drivers have
a lap-time estimate, the quicker car ahead also keeps its pace.

On a clear straight each eligible catch gets one seeded draw. There is a
25% chance of no lift. Otherwise the AI picks a reduction between 0.2 and
0.65 m/s (0.7 to 2.3 km/h), capped at 0.75% of the target. The lift lasts
at most 2.5 seconds and ends early on overlap or corner entry. An existing
braking or traffic limit takes priority. The advisory has its own random
stream so it leaves pit strategy and other race events independent.

The traffic reason is `blue_flag_lift` while the target is reduced.
Run the seeded cases and the driven Indianapolis catch and unlap with

```sh
godot --headless --path . --fixed-fps 120 --script res://tools/validate_lapped_traffic.gd -- --live --no-telemetry
```

## Tuning

`content/racecraft.json` is the game-wide source for tactical thresholds: pass
status distance, blend distance, commitment/abandonment limits, overlap handling,
road-edge reserve, collision guard, and the passing-speed factor. All values use
metres or seconds.

The passing-speed factor is neutral (`1.0`), including the built-in fallback.
Committing to an overtake does not increase the AI's target pace in corners or
on straights. Passes rely on the existing driver pace difference and lane
selection; abandoning an attempt no longer removes an artificial speed bonus.
This factor remains available for explicit track tuning, but is not drafting.

`green_launch_guard_delay_s` suspends only the close-range collision guard for the
opening launch from formation. `green_launch_lane_hold_s` keeps each car in its
formation row for a minimum duration. Formation and launch use fixed lateral
positions relative to the track corridor, rather than offsets/blends of the
racing line (which moves across the track). After the timer, a car waits while
another car is alongside within `nearby_room_gap_m`, then blends to RACE only
when the lane-clear check permits it. Traffic protection resumes independently
when the guard delay expires. Mile Oval's row centres are 6 metres apart.

`green_launch_acceleration_mps2` and `green_launch_acceleration_window_s` cap
the initial kinematic acceleration without affecting race pace. The default is
8 m/s² for five seconds. On tracks without launch zones, `green_launch_row_delay_s` delays each two-car grid row
by 0.1 seconds, so the front row launches first and later rows spread subtly
down the straight.
The driver keeps built-in values only as a safe fallback if that file is invalid.

A track can override only the values it needs by adding
`content/tracks/<track_id>/ai/racecraft.json`:

```json
{
  "schema_version": 1,
  "overrides": {
    "lane_blend_distance_m": 45.0,
    "passing_commit_max_gap_m": 80.0
  }
}
```

Overrides are validated independently, so an invalid field retains the game-wide
value rather than disabling the AI corridor.

## Track paths

`tools/build_racing_corridor.py` reads the current racing line and the track
generator's geometry definitions without running Blender or changing either file.
It produces car-centre boundaries at -8/+8 metres from road centre, leaving reserve
inside the physical -10/+10 metre racing surface. The inside groove uses
`-4 + 0.35 * fast_line_offset`; the outside uses `3.5 + 0.35 * fast_line_offset`.
Both follow the actual banking and remain 7.5 metres apart laterally. The generous
separation accommodates the current steering controller's tracking error.

All paths share racing-line sample indices and wrap across the lap seam. The file
includes the reference points so editing the race line cannot silently leave the
passing paths misaligned. Run `python tools/build_racing_corridor.py` after changing
the racing line. This generator is specific to Mile Oval; other tracks need their
own authored, validated corridors.

## Decisions and control

`game/ai/racecraft.gd` owns decisions and path selection; `oval_driver.gd` still
drives the shared vehicle physics with steering, throttle and brake inputs.
Nearby rivals, including the player, are projected into distance around the lap
and lateral distance from road centre. Racing cars use their path-index hint;
vehicles without a racing index use an exact spatially indexed projection. Results
for unchanged positions are cached; see [performance](performance.md). Cars outside the racing
surface band are excluded, while pit-exit driving retains its existing controls.

Before starting a tactical lane change, the planner requires enough forward
distance to the next corner hold region for the full lane blend plus 0.2 seconds
at the current speed to settle. Blend distance scales with the change in lane:
at Indy, inside to outside needs 180 m, while inside to RACE needs 90 m, before
the settling allowance. This check covers new passes, queued-pass replanning,
tow merges and returns to RACE, and rejects a choice before registering a new
opponent or draft leader. The next protected sample is cached at track setup,
including across the lap seam; decisions use the car's projected track position.
When a new return is too late, telemetry reports `holding_lane`.

Indianapolis additionally loads `ai/groove_speed.json`. The optional profile
measures outward displacement from RACE in physical metres. The first 1.25 m is
free; between 1.25 and 3.75 m the corner-speed loss rises smoothly to 10%. The
weight fades in over 100 m after the authored region's 20 m entry padding, and
the high-line cost releases only over the final 15% of the region. The previous
3.5% inside exit-speed cost is now zero, removing the earlier high-line exit
advantage. This is an Indy single-groove gameplay calibration, not measured tyre
grip. Other track settings are unaffected.

RACE's normal reference pace remains unrestricted. The envelope includes actual
outward track position as well as the selected/target groove, so side-room
steering cannot bypass it by retaining RACE. Native braking preview includes
future lower limits; tow cannot exceed them. The fixed-groove T3 comparison
measured high/low entry speeds of 322.59/362.22 km/h and late-corner exit speeds
of 311.81/339.16 km/h, with no contacts or departures. The normal moving-line
comparison differed by less than 0.000001 km/h. These are controlled sampled
points, not general race lap minima.

RACE is the default passing path when the leader is already off it and the
swept path is clear. Initial attacks consider RACE first in that situation.

Tracks with a groove-speed profile also check launch progress for inside,
outside and RACE attacks. The forecast advances both cars in 0.25 s steps using
actual initial speed, clean-air reference pace, the acceleration envelope,
residual tow release, lane length and groove braking limits. It requires a
gaining overlap within the six-second straight preview, or by the first 35% of
the next corner (up to eight seconds total). Entry overlap is sufficient; the
attacker need not clear the opponent before the turn. The existing outside
corner-cost veto still applies. This bounded estimate does not model every
future traffic decision or guarantee the attempt will succeed.

If neither lane forecasts overlap at the normal tow pull-out threshold, the
car can keep following with `passing_wait_reason=waiting_for_run`. Existing
lane-clear, front-merge and collision-speed checks still apply. Acceleration
queries accept an optional wake value for the forecast; normal movement uses
the actual wake. `tools/validate_indy_attack_forecast.gd` checks the recorded
Fisher/Boat approach, requested pace without momentum, strong-run acceptance,
existing overlap, safe following and read-only queries.

Tow preparation now tests holds from 0.5 to 2.5 s, including acceleration
before and during the actual lane blend. It rejects a hold which consumes the
following reserve before lateral separation. With a useful forecast and a
clear escape, `passing_wait_reason=building_run` permits existing tow-assisted
acceleration. The guard then reserves 9 m plus 0.25 s of relative closing travel
and braking distance for that relative speed. The short-gap proportional cap
still applies. This is rechecked against the protected lane on every traffic
query, including while an accepted pull-out starts to develop separation.

Preparation requires both cars above 75 m/s, eligible for slipstream, no corner
or launch commitment, a non-braking leader, and an unblocked escape fitting
before corner entry. The ordinary full-speed stopping guard remains for other
traffic and when those conditions fail. The forecast does not reserve the lane
against future decisions by other cars; current swept-path checks may revoke it.
No engine, wake strength or acceleration calibration is boosted by preparation.

Within six seconds of the next corner, a car without actual lateral overlap
cannot start or retain an outside commitment. Existing early attacks and high
tow choices are reassessed every update, including across the lap seam. The
return window expands if the blend and settling reserve need more room. The
car releases the attack and returns to RACE, subject to swept-path and rear
clearance. An unsafe return waits rather than cutting across traffic. Once
overlap ends in the corner, a safe return from the high groove is also allowed.
Inside groove commitments retain their existing corner hold behaviour.

The separate groove-cost forecast evaluates whether an outside pass can clear
the leader before entry or gain enough through the corner to cover the gap and
bumper clearance. The forecast includes the outside path's extra distance and
its groove speed loss, each driver's reference pace, and an observed slower
leader. Both initial attacks and queued-pass replanning use this check. Existing
overlap and lane commitment retain their safety/return rules. Other tracks have
no groove profile and keep their existing speed/passing behaviour.

`tools/validate_indy_groove_speed.gd -- --live --no-telemetry --verify-ai-kernels`
checks all four corners, fractional lane displacement, physical high-line
protection, straight-line speed, early braking and pass selection. Across 1,342
normal-line/tow samples, target speeds were identical with the feature enabled
or disabled. The fixed-groove T3 driving comparison preserved normal entry,
corner and exit speed within 0.000001 km/h. The earlier pre-single-groove T3 run
measured high/low entry speeds of 330.51/361.42 km/h and late-corner exit speeds
of 338.88/330.00 km/h. Both paths exited with zero contacts or road departures.
These are sampled points in that controlled fixture, not general lap minima.
The test fixes fuel, tyres and road support between runs.
Unser's late-move and live drafting regressions pass. The five-track arithmetic
check covers 8,406 cases with zero speed/path error; native groove calculations
also match the independent GDScript oracle.

Drivers normally hold RACE or the committed inside groove through the corner.
They keep the outside groove for side-by-side room or while a return is blocked.
An existing lane change pauses if the path becomes unsafe. New passes, queue
replanning and moves back into the tow wait until the corner ends. A driver
who has completed or abandoned a pass can return to a clear racing line in
the bend. Collision braking, side-room steering, rear-traffic clearance and
green-start release remain active.
Telemetry reports `corner_hold` when holding a corner lane without an active
battle or a side-room status.

Each track supplies `ai/corner_regions.json`. Regions use entry/exit sample
indices (entry inclusive, exit exclusive), corresponding reference positions,
and the racing-line point count. The authored regions begin 20 m before each
turn and end 20 m beyond it. Indy has four separate turns; the other current
ovals hold each continuous two-turn sweep. Mile Oval's final sweep wraps across
the lap seam. Stale markers, overlapping regions, duplicate names and invalid
indices reject the file. Missing or invalid files use a cached road-centre
curvature fallback with separate entry/exit thresholds and 50 m of straight
before release. Geometry is checked at configuration; ticks use cached region
and next-corner indices.

`tools/validate_corner_commitment.gd -- --live` covers Ward's recorded T4
opportunity, exit reassessment, existing passes, blocked lane blends, braking,
side room, queued attacks, all four authored tracks, stale-data fallback and
lap-seam regions. In the three-car run with seed 1967411212 at 105 strength,
Ward held RACE throughout T4 and reassessed on exit. The run recorded zero
contacts and road departures.

`tools/validate_indy_corner_approach.gd -- --live --no-telemetry` uses the saved
Unser/Giaffone samples from 2026-10-15 (seed 1730605459, strength 110). At 96.0 s,
the old decision selected outside with about 80 m to the T3 hold region. The
regression restores Unser's preceding inside selection and verifies that this
late attack is rejected, while the same opportunity earlier on the straight
remains available. It also covers shorter moves, settling distance, drafting,
queued attacks, completed-pass returns, existing blends and the lap seam.
The two-car moving reconstruction held inside for all 520 T3 physics frames,
reached the exit with no contacts or departures, and maintained at least
338.87 km/h. It reconstructs the recorded decision and initial traffic state;
the telemetry is not a complete deterministic snapshot of the original field.

An approaching faster car can pull out when it has enough measured closing
speed or meets the sustained queue conditions above. The closest leader is
considered first, so a further car cannot hide a nearer obstruction.
On straights and corner exits, tow-enabled cars first follow the leader's
established groove, delaying the pull-out according to closing speed and lane
blend time. A stalled attempt can safely return behind the leader to regain the
tow. See [slipstream decisions and validation](slipstream.md).
Lane checks inspect present and two-second projected
longitudinal gaps and the lateral space the manoeuvre crosses. A leading AI holds
its established groove while an attacker uses a clearly separated passing groove.
This avoids an early defensive pull to the inside and requires the attacker to
complete the move. Established overlap takes priority over the clean-air line. A
blocked lane change holds the existing target instead of crossing another car.
The `leaving room` status is reserved for a committed attacker less than ten metres
behind that is predicted to reach bumper overlap within roughly one second; distant
closing traffic leaves the driver in the normal `clear` state.

A centre-line follower behind a car does not block that car from moving away into a
clear passing groove. A rear car blocks the move only when it already occupies, or
has committed to, that same destination groove. This prevents single-file queues
from becoming a lane-change deadlock.

A close same-line leader does not block moving away into a clear passing groove.
The projected longitudinal gap must remain above the bumper-overlap threshold
plus 2 m throughout the remaining lane blend. A car crossing the swept path,
occupying the destination or already committed to it still blocks the move.
The longitudinal collision guard remains active until lateral clearance exists.
This allows a faster car to escape the 9 m following equilibrium without cutting
through its leader or a neighbouring car. No artificial passing speed is added.

Texas's passing grooves are 7.6 m apart within the existing 16 m car-centre
corridor. The former 5.2 m spacing could leave both grooves less than the 3.2 m
clearance requirement from RACE, preventing a follower from making a usable move.
The clean-air racing line, track width and speed profiles are unchanged.
`tools/validate_close_following.gd -- --live` exercises a close three-car queue,
safe pull-out, occupied/crossing lanes, fast closure and a completed live pass.
Run `tools/validate_texas_racecraft.gd` with `--headless --fixed-fps 60` for the
18-car formation and opening minute, checking passes, contacts and road bounds.

With the shared settings, an established attack stalls after three continuous
seconds on a straight with no overlap and at most 0.2 m/s of closing speed.
The driver also abandons an attempt if the opponent gets more than 60 m ahead
after the initial commitment, or if the gap has failed to improve for 50 seconds
and the opponent is still more than 20 m ahead. The HUD uses `closing` until
the opponent is within ten metres on a passing groove.

The shared lane blend distance is 50 m per groove, with a longer 220 m return
from the inside. Tracks can override these distances. Steering lookahead and
the braking envelope sample the blended path. Cars keep following protection
until actual and intended lateral clearance are sufficient. Racecraft leaves
vehicle grip, engine power and position to the driving physics.

Road normals use a bounded spatial cache because the planned paths now move.
Clean-air driving retains the calibrated ideal line and vehicle-dependent speed
planner. Pit departure, speed limiting and merge commitment remain separate.

## Observing and validating

Restart practice, then use **6/7** to follow opponents. The followed driver's HUD
shows `closing`, `passing inside`, `passing outside`, `alongside`, `leaving room`, `holding lane`
or `returning` as appropriate. Existing F12 AI telemetry also records the state,
current/target lane blend, opponent and completed-pass count. Traffic reasons keep
following and `road_edge` speed constraints separate from tactical state.

- `tools/validate_racecraft_rules.gd`: automatic selection, lap-seam gaps, occupied
  lanes, rear closing traffic, return clearance, edge response, timeout/cooldown,
  path bounds and stale-path rejection.
- `tools/validate_launch_geometry.gd`: formation-to-green target continuity for
  both rows around the track, plus release when the lane becomes clear.
- `tools/validate_green_launch.gd`: full formation and 12 seconds after green,
  checking car contacts, overlap separation and row-release staggering.
  Run headless with `--fixed-fps 120`; the undriven player is parked in the pits.
  Seed 42 after the lane-hold fix: zero AI contact frames over 30 racing seconds,
  minimum overlap separation 4.02 m, and three cars released to normal racecraft.
- `tools/validate_racecraft.gd`: 120 simulated seconds each for inside, outside and
  automatically selected passes, using the normal 1/60-second vehicle step. Checks
  actual pass completion, corner overlap, car-to-car contacts and road clearance.
  Run with a renderer and `-- --capture` to save `builds/racecraft_corner.png` at
  the first side-by-side corner; capture mode is a visual fixture, not a test run.
- `tools/validate_full_field.gd`: five-minute seed-1234 field, with completed-pass,
  vehicle-contact and road-clearance checks in addition to departures and laps.
- Existing AI, planner, traffic and logging validators cover the shared behaviour.

The two-car scenarios with a 0.82 cornering-utilisation leader completed all three
passes without contact, including corner overlap. Minimum lateral separation was
7.38-7.52 metres during overlap; maximum road-centre offset was 6.63 metres. The
reference roster retained 23.833/23.835-second best laps. A rendered corner capture
was inspected to confirm that both cars occupy distinct grooves on the road.

The final five-minute seed-1234 field produced 94 attempts and 14 completed passes,
zero AI-to-AI contact ticks and zero ticks beyond the nine-metre road-centre
clearance threshold. Maximum actual offset was 8.610 metres. All 15 cars joined by
114.8 seconds and completed 6-9 timed laps; no unobstructed merge stops occurred.
The first field run exposed a brief edge excursion; the seven-metre tracking-error
speed response was added and the full field rerun with the original threshold.

The headless simulation profiler measured about 12.45 ms for all 15 driver updates
in its warmed, five-second fixture on this machine. This is not a rendered FPS
guarantee or a worst-case pack-racing benchmark.

## Limits

This is a two-wide prototype: no deliberate blocking, three-wide strategy,
panic paths, crash recovery, race starts, flags or pit-return strategy. Drivers use
simple gap prediction and can abandon viable attempts or remain in queues. The
player is included in proximity checks, but unpredictable moves and collisions
are not guaranteed recoverable. Wider fields, different seeds, car dimensions and
new tracks need further validation. Race-line error can legitimately exceed the
old five-metre threshold during a pass; road-centre clearance is the field safety
metric now, while the isolated reference run still checks the ideal line.

## Race pack release (September 2026)

The green-start lane hold now ends after its configured timer, even with a car
alongside. Steering blends out of the physical formation lane while the normal
lane planner and side-room correction remain active. Collision avoidance checks
the actual protected steering path rather than only the desired passing lane;
3.1 m lateral separation at both the current position and planned path permits
independent pace. Same-lane braking and occupied-lane checks remain active.

If a trailing car stays beside the same neighbour for six seconds with less than
0.5 m/s relative speed, it can ease off by 1.5 m/s for up to four seconds. A
16-second cooldown prevents repeated yielding; car names break a dead-even tie.
This only creates longitudinal room: it does not authorize a lane change through
another car. The normal pass planner can try again once a safe opportunity exists.

The seed-1234, 15-car diagnostic over 150 seconds after green recorded zero
AI-to-AI contact frames and all cars released their launch constraint. Casey
Grant's latest lap improved from 24.256 s in the previous traffic run to 21.993 s,
matching its prior clear-track pace. This is one automated race configuration,
not a guarantee for every grid or player interaction. The roster was unchanged.

Checks: `validate_pack_release.gd` covers transient and sustained overlap,
one-sided yielding, cooldown, launch release and same-lane protection;
`validate_ai_safety.gd`, `validate_racecraft_rules.gd` and `validate_green_launch.gd`
cover braking, lane occupancy and the start. The live inside-pass scenario also
completed without contact, with minimum overlap separation of 3.28 m.
`diagnose_race_pace.gd` now records contact frames, yield ticks and launch weight
alongside its lap times and traffic-guard statistics.


## Buddy/Buhl corner-return regression

`tools/validate_buddy_corner_return.gd -- --live --no-telemetry` reconstructs
Buddy Lazier's last-lap Buhl chase from the 15 October 2026 19:37 telemetry:
the T4 exit decision and the already-high approach at sample 1871, about 10 m
behind Buhl. It checks the return across the lap seam, RACE at T1 entry, genuine
overlap, blocked rear clearance, and a moving two-car T1 run. This is a fixture
from the recorded situation, not a replay of the entire race.
