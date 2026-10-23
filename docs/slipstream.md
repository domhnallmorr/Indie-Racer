# Slipstream

Player and bicycle-physics AI use the same tow calculation. The follower's drag
is reduced by up to 9%; engine power and calculated airspeed are unchanged.
The human player's downforce also falls in dirty air, as described below.
Extra speed therefore depends on power, gearing, distance in the tow
and the existing corner/traffic constraints. There is no fixed speed bonus.

Wake targets are sampled at **10 Hz** for both AI and player, including the
player's dirty-air target. The existing build/release smoothing, aerodynamic
forces and car physics continue at the normal physics rate (currently 120 Hz).
`game/vehicle/slipstream_sampler.gd` holds targets between searches and staggers
cars by a stable name-based phase. The first sample after activation/reset is
immediate. Changes to nearby cars are detected at the next sample, within
100 ms at 120 Hz; follower disable, pit/ghost/retired state and low speed clear
the held targets immediately. The smoothed effect then fades normally.

This schedule applies to both Rust and GDScript. For a full-rate comparison,
append `-- --slipstream-hz=120 --no-telemetry` to the game command. The 10 Hz
default needs no flag. `tools/validate_slipstream_sampling.gd` checks cadence at
60/120/240 Hz physics, held targets, wake exits, exclusions, resets, long steps
and smoothing; the existing slipstream integration test checks both car types.

Initial gameplay tuning lives in `game/vehicle/slipstream.gd`:

- The wake extends 75 m behind a car, measured between vehicle origins. Full
  longitudinal strength is available at 7–10 m, fading smoothly to zero at 75 m.
  Overlapping cars (4.5 m or closer) do not generate a tow for each other.
- Half-width grows from 1.6 m by 0.015 m per metre behind the leader. Strength
  fades laterally from the centreline to the edge. Heading alignment and vertical
  separation also fade the effect, excluding oncoming cars and separate levels.
- The slower car's forward speed gates the wake: zero below 20 m/s, full above
  45 m/s. Only the strongest wake applies; a pack never stacks reductions.
- Exponential build/release time constants are 0.35/0.25 seconds. Leaving the
  wake restores drag without removing the speed already gained. Reset clears it.
- Pit-lane cars, ghosted cars, retired cars, disabled tow participants and cars
  on another track are excluded. `slipstream_enabled` can disable a car's
  participation for clean-air measurements.

The bicycle AI's existing planner already permits unrestricted speed on clear straights
and extends braking lookahead with actual speed. Its corner grip, following,
pit and caution limits remain in force; no tow bonus is added to these limits.
Clean-air downforce still grows with actual airspeed. There is no leader drag benefit.

The human player also receives a dirty-air penalty using the same wake geometry,
speed gates, eligibility and strongest-wake cap. At full strength, front downforce
falls by 20% and rear downforce by 10%, shifting aero balance rearward to encourage
understeer. These are initial gameplay values, set independently of drag reduction
by `MAX_FRONT_DOWNFORCE_LOSS` and `MAX_REAR_DOWNFORCE_LOSS` in `slipstream.gd`.
Unlike tow, dirty air remains at full longitudinal strength at positive gaps below
10 m, including close contact; it is zero beside or ahead of the leader. It builds
with a 0.35 s time constant and releases over 0.25 s. Reset clears both target and
strength. The reduced axle loads feed tyre forces and the reduced total load feeds
the steering assistance calculation; mechanical grip is unchanged. Bicycle AI
handling is unchanged. Set the player's `dirty_air_enabled` to false to compare clean-air
handling while retaining tow.

Current ICR2 rosters use reference-speed AI rather than force integration. They
share the wake geometry, eligibility and drag-reduction smoothing. Their tow
speed allowance approximates the power-limited relationship
`speed multiplier = (1 - drag reduction)^(-1/3)`, with a four-second response
to build speed and coast after pulling out. The allowance fades with track
curvature and previews upcoming profile speeds using a braking envelope. It is
applied before traffic, caution, pit and off-line safety limits. This is an
approximation for that controller; it does not change its clean-air profiles.

Reference-speed AI now also samples dirty air at the shared 10 Hz cadence and
smooths it with the same 0.35/0.25 s build/release response. At full wake strength,
`AI_MAX_DIRTY_AIR_SPEED_LOSS = 0.015` caps its corner-speed loss at 1.5%
(about 5 km/h at 330 km/h). This is a modest gameplay speed penalty, not a
downforce percentage or a calibrated equivalence to player handling. The cost
uses the complement of the existing curvature-based tow mask and previews
upcoming corners through the braking envelope. Where the legacy clean-air
planner skips preview, only the relative dirty/clean envelope cost is applied,
preserving that existing baseline and a smooth zero-strength transition.
Clear straights retain their tow benefit; approaches can slow for a dirty-air
corner. No cleaner-air line seeking is added. Existing traffic, passing and
groove rules remain in place. `dirty_air_enabled` on the reference car allows
independent A/B comparison, and reset clears both dirty-air target and strength.
`tools/validate_ai_dirty_air.gd -- --verify-ai-kernels --no-telemetry` checks
Indy corner loss, straight preservation, approach braking, monotonic response,
release, reset and native/reference agreement.
The initial Indy sweep passed 6,448 native/reference speed checks with zero
numerical difference; maximum observed target-speed loss was 5.78 km/h.
The seeded 32-car pack recorded zero road departures and two contact ticks both
with the effect enabled and with `--without-dirty-air`. The pack's strict
zero-contact check therefore fails in both cases; this is not a contact-free
validation or a long-race overtaking assessment.

Key 8 shows tow strength and current drag reduction. F11 player telemetry appends
`slipstream_target`, `slipstream_strength` and `slipstream_drag_reduction` as 0–1
fractions. These are prototype tuning values, not measured IndyCar wake data.
The panel also shows dirty-air strength and front/rear downforce loss. Telemetry
appends `dirty_air_target` and `dirty_air_strength` as 0–1 fractions.

Run `tools/validate_slipstream.gd` headlessly for wake geometry, pack limits,
player/AI participation, drag/downforce, speed gain, release and reset checks.
`tools/validate_slipstream_pack.gd` exercises a seeded 15-car field already on
track for one simulated minute, checking active towing, contacts and boundaries.
Pass `-- --without-tow` for a comparison with the same starting positions.
Add `--track=indianapolis` to exercise the 2001 IRL field at Indy.

Outside committed corner regions, racecraft follows a leader's established groove
on straights and within the 100 m corner-exit preview. Tactical following now
covers the full 75 m wake (`drafting_follow_max_gap_m`), including the former
30-40 m gap where passing could take priority over drafting.

Initial attacks require actual vehicle closing speed above 0.8 m/s. Requested
speed is not used as already-acquired momentum. The tow pull-out gap is the larger
of (a) the 9 m following reserve, 2 m margin and actual closing travel during the
lane blend plus 0.6 s; and (b) the same reserve and margin plus the stopping-distance
guard's braking room and 0.25 s closing travel. This allows a safe pull-out before
the collision guard erases the closing speed. Rapid closure needs more distance;
modest closure stays in the tow longer.

After two seconds of commitment and a completed lane change, an attack gaining
more than 0.2 m/s keeps its lane rather than repeatedly tucking in. A non-gaining
attack can safely regain its leader's tow immediately if the normal merge checks
permit it. Otherwise three continuous seconds at no more than 0.2 m/s gain on a
straight release the attack and apply the existing four-second retry cooldown.
Corner braking, unfinished blends and actual overlap reset this stalled timer.
Returning still requires front clearance through the whole blend and swept-path
and rear-traffic clearance. A blocked return holds its lane until safe. The longer
gap-loss and no-progress rules remain fallback protections.

AI telemetry reports `drafting`; its existing `opponent` column identifies the
car being followed in that state. `tools/validate_draft_racecraft.gd` checks Indy
approach timing, alternate-groove following, stalled-attempt recovery, overlap,
occupied lanes, rapid closure and tow-disabled behaviour. Add `-- --live` to run
a real T4-exit approach. Before the 16 October actual-speed update, seed
860551894 drafted for 4.80 s and pulled out at
20.53 m, and recorded zero contacts and road departures over 20 simulated seconds.
The four-second stalled-attempt fixture regained 0.37 peak tow strength without
contact in the 2026-10-15 run at 120 Hz physics / 60 Hz AI. It verifies both the
first return-to-tow decision and completion of the merge. Each scenario resets
traffic and driving-plan caches after repositioning the cars; reusing a previous
scenario's traffic snapshot could defer the first decision until the supplied
equal-speed pace had been replaced by the live speed profile. That caused a
false recovery failure, confirmed by invalidating just the traffic cache while
leaving the driving logic unchanged. Live durations now use simulated seconds
rather than assuming 60 physics frames per second. The seed-1234, 20-car Indy pack test recorded active towing with zero
contacts and road departures over one minute. Pack starting positions now scale
to the number of three-car groups, avoiding overlapping starts above 15 cars.

The reference AI caches track curvature, segment lengths and reference pace
weights when loading the track. Each braking-envelope query computes dynamic
fuel, tyre and lane factors once, and works in squared speeds until its final
result. This preserves the original envelope without repeating geometry and
state queries for every upcoming point on every car's physics tick.
`tools/validate_tow_planner.gd` compares the cached result against direct geometry
on both tracks, including changing fuel, tyres, driver pace and tow strength.
`tools/profile_slipstream.gd` measures the planner and wake queries separately;
`tools/profile_texas_start.gd` replays the Texas/2001 IRL formation and opening
30 seconds with `--headless --fixed-fps 60`. These CPU measurements exclude rendering.
