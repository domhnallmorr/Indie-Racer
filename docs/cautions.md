# Full-course cautions

Engine, transmission, half-shaft failures and turn-only spins call a full-course
yellow. Turbo/electronics failures instead return
to their box along the inside line without a yellow; see [retirements](race_events.md).
**F8** calls a manual test
caution during a running race. Practice, qualifying and the initial formation
do not accept cautions. Contacts do not yet trigger them.

Race Control closes the pits immediately and records the physical queue behind
the leading active car. The pace car leaves its bay along the pit route, waits
to pick up that leader, and circulates at the track's pace speed (80 km/h on
Mile Oval). Cars catch the train at up to 130 km/h and form a single file with
25-metre target spacing. Player steering remains manual; throttle/brake
assistance limits speed to the assigned queue target. The HUD names the car to
follow and instructs a player who passes it to let it back through.

Pits open once the field has gathered and at least 15 seconds have elapsed,
at a point where the entire queue can take the same first pit opportunity.
If the train straddles an AI pit-decision window or the physical pit entrance,
opening waits until the tail has cleared it, with advance notice for the leader.
Cars already in the pits or committed to entry when yellow appeared may finish
their stop. A new normal player stop waits for opening before service starts.
Emergency refuelling is permitted with one nominal green lap of fuel or less.
Pit returns receive their place at a shared blend timing plane on the exit
apron (60 m before the final authored pit-path point). Crossing order relative
to track traffic determines the insertion point in the existing caution train;
the entire train no longer has to pass before a car can leave. This is a game
blend-line implementation, not a claim of an exact historical Indy line location.
The same rule applies to the player and AI. The HUD names the predecessor and
requests yielding if the player gets ahead of that slot. Longitudinal assistance
also applies on the apron after the blend crossing. Physical merge-clearance
checks remain separate from timing order.

Non-collidable pit cars still follow other pit traffic at a safe distance,
including the player. Stall release checks also see non-collidable moving cars.
Collision exceptions prevent physics problems; they do not disable spacing.

When pits open, each AI makes one seeded decision for this caution. It stays
out if current fuel covers the remaining race distance plus one reserve lap
at green consumption, or pits if a full tank would cover that distance.
Otherwise, pit chances by remaining tank fraction are: 70% or more: 0%;
60–70%: 15%; 40–60%: 30%; 30–40%: 50%; below 30%: 100%.
Each lower boundary belongs to its band (exactly 60% gives a 15% chance).
Remaining distance uses the race leader's progress at opening, including laps
completed under yellow. Decisions persist without rerolling; committing to a
stop consumes the decision. Cars already committed do not receive another
strategic stop. Low-fuel stops still override a stay-out decision, using the
usual pit threshold when open and one green lap of fuel when closed.
After at least one
pace-car lap with pits open, completed AI pit cycles and a gathered field,
Race Control announces one to green and switches off the amber lights. A further full pace-car lap precedes the
return to the pits. The leader crossing the existing Turn 4 green point with
the pace car clear and the queue formed releases everyone to racing. Another
incident cancels an announced restart. The same pace car supports repeated
cautions.

Each restart defers scripted spins and debris for ten laps of the leader's
progress from the green point. Pending incidents remain scheduled; they are not
cancelled. Mechanical failures and manual cautions remain possible during this
window. Punctures permit emergency service even while pits are closed.

These are deliberately simplified game rules, not a particular season's
rulebook. Lapped cars retain their physical place in the train. There are no
wave-arounds, free laps, double-file restarts or closed-pit time penalties.
Timing continues under yellow, pit-lane laps still count, and restarts never
reset the clock or lap counts. A race can finish under yellow at its configured
lap distance. A player who stops on the circuit or ignores the assigned order
can hold up the restart; use R to recover to the pits if stranded.

The distance-based fuel model uses 45% of normal burn during yellow for both
player and AI. This is a tunable gameplay approximation, not measured engine
fuel flow. The Fuel panel continues to show range at green pace, to avoid
suggesting that a yellow-only range is sufficient to finish after the restart.

`game/race/race_control.gd` owns the rules separately from `Session.Status`.
The session stays RUNNING so timing, pit servicing and recovery continue.
The formation driver is reused for caution driving; ordinary racecraft resumes
at green. Pace-car deployment and circulation are in `game/race/pace_car.gd`.

Validation: run Godot headless with `--script res://tools/validate_caution_rules.gd`
for lapped-car ordering, pit permissions, emergency fuel, duplicate incidents
and restart invariants. `--script res://tools/validate_cautions.gd` exercises a
live full-field failure, field pickup, fuel stops, restart, repeat deployment
and a finish under yellow. Add `-- --small` for the two-car roster, or
`-- --mixed --fast-start` for a split-field pit strategy with a seeded moving grid.
`--script res://tools/validate_caution_pit_opening.gd` checks that a gathered
field straddling the pit-decision point stays closed, then gives every car the
same first stop in queue order on both Mile Oval and Texas.
`--script res://tools/validate_caution_strategy.gd` checks fuel bands, finish
reserve, seeded choices, persistent decisions, emergency overrides and fresh
decisions on subsequent cautions.

## Lightweight race events

Race sessions write flushed JSON Lines in `user://race_events/race_*.jsonl`,
independently of the player/AI telemetry switches. On Windows the default is
`%APPDATA%/Godot/app_userdata/Oval Racer/race_events/`. Records include the seed,
track, race distance, caution phases and queue order, pit commitments/entry/exit,
service transitions, retirements, lap completions, blend crossings and assigned
blend order. Car events include scored position and laps. There are no continuous
car-position samples. Files flush per event so completed records survive a crash.
An unwritable directory disables event logging without stopping the race.

`tools/validate_indy_caution_blend.gd` exercises the 33-car 2001 Indianapolis
field with telemetry disabled, mixed stay-out/pit strategy, player rejoin rules,
ghost spacing, pit cycles and restart. Its repeatable player uses an autopilot;
production driving and race-control routines run with HUD/audio work disabled.
The field uses reference kinematics in the player slot after checking the real
player's rejoin contract. The default integration step is 30 Hz; pass
`-- --no-telemetry --full-rate` for the 120 Hz variant. The focused
`tools/validate_blend_order.gd` test covers interpolated same-update crossings,
player/AI parity, duplicate protection and start/finish wrapping.
