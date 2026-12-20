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

The driving HUD and TV coverage show the time since yellow, pit status and
the current reason for waiting. After the initial incident message, look for
pace-car pickup, the number of cars in line and the first gap, pit activity,
wave-around returns and distance to pace-car departure. The clock continues
across phase changes. A cancelled restart shows the new incident.

Pits can open after 15 seconds once the leader is 8–60 m behind the pace car
and at least 75% of the on-track queue forms one group from the front with
gaps of at most 100 m. The whole queue must still be in order with at least
5 m between cars, below the catch-up speed plus 1 m/s, and able to take the
same first pit opportunity.
If the train straddles an AI pit-decision window or the physical pit entrance,
opening waits until the tail has cleared it, with advance notice for the leader.
Cars already in the pits or committed to entry when yellow appeared may finish
their stop. A new normal player stop waits for opening before service starts.
AI pit membership follows the driver's pit-cycle state. At Phoenix the pit-lane
boundary excludes the racing surface where the exit rejoins the track. A player
already circulating ahead of the deploying pace car keeps their place in the
physical queue and can catch the car ahead at up to 130 km/h (81 mph).
Emergency refuelling is permitted with one nominal green lap of fuel or less.
Entering under that exception means rejoining at the rear. If the pits are
still closed when service starts, the crew provides fuel only, targeting two
green laps. If the pits open on the way to the stall, normal service is
available. Opening mid-service does not change a stop already underway.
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
60–70%: 15%; 30–40%: 50%; below 30%: 100%.

From 40% up to but excluding 60%, the AI compares the number of stops
to the finish if it pits now or stays out. It counts the current stop and
allows one green lap of reserve per stint, assuming no further cautions.
The front and rear thirds each contain the nearest whole number of cars
to one third of the active field. The remaining cars form the middle third.

| Scored position | Same number of stops | Extra stop if pitting now |
| --- | ---: | ---: |
| Front third | 65% | 10% |
| Middle third | 85% | 25% |
| Rear third | 95% | 50% |

Cars without a scored position retain the 30% chance in this band.

If the scored leader at pit opening stays out and the active field has at least
18 cars, the 70%-or-more band instead gives
the last five cars a 66% chance and the five immediately ahead a 40% chance;
all higher positions remain at 0%. Positions and field size are taken from
the scored running order when pits open, including the player and excluding
retired or withdrawing cars. Ordinary AI pit choices are resolved before these
top-up choices. A leader already pitting or choosing a stop disables the extra
chances; a subsequent leader pit commitment also suppresses uncommitted top-up
stops. For a player leader, actual pit entry determines this condition.
The fuel-to-finish rules above still take priority.
Each lower boundary belongs to its band (exactly 60% gives a 15% chance).
Remaining distance uses the race leader's progress at opening, including laps
completed under yellow. Decisions persist without rerolling; committing to a
stop consumes the decision. Cars already committed do not receive another
strategic stop. Low-fuel stops still override a stay-out decision, using the
usual pit threshold when open and one green lap of fuel when closed.
Lapped AI may delay a non-emergency stop or attempt a fuel-only short-fill
when an AI leader plans to pit. Short-fill estimates include travel to pit entry,
pit-lane transit, stall connectors and fuel delivery; a seeded choice adds driver
variation. At least three green laps of fuel are required to delay service.
Punctures and tyres below 45% condition rule out this gamble. A short-fill aims
for roughly eight green laps plus reserve; actual blend-line order, not the
prediction, determines wave-around eligibility. Human future stop duration is
not predicted.

After at least one pace-car lap with pits open, completed pit cycles and a
gathered field, cars between the pace car and the scored race leader receive
a wave-around. This includes cars that made a stop and beat the leader to the
blend line. The scored leader must have rejoined before eligibility is checked.
Eligible cars move to the tail of the assigned queue, pass the pace car on an
offset lane, and catch the rear at up to 180 km/h. Normal ordered timing gates
score the distance; granting a wave never changes scored lap totals. The player
receives the same permission and retains manual steering.

Normal pit entry/service closes during this phase; emergency fuel and puncture
service remain available. Race Control holds the restart until the wave cars
have gathered, then reopens pits. Race Control allows five seconds for the
pit-open radio call before checking for one to green. Strategy
choices do not reroll on reopening; normal low-fuel overrides remain available.
Only one wave-around round is allowed per caution, so subsequent pit stops cannot
produce another lap recovery in that same caution. Retiring or pitting during
a wave removes that car from the pending group without awarding any lap.

With completed pit cycles and the full queue formed at 5–45 m gaps,
Race Control announces one to green and switches off the amber lights.
The pace car aims for the next available pit approach, allowing at least
five seconds of notice at pace speed. The field must still be gathered and
pit cycles clear at departure. With the pace car clear and the queue formed, the leader
launches within the track-authored final-corner zone. Green follows acceleration
(or the zone end for a hesitant player), and followers react to the car immediately
ahead after 0.075-0.15 seconds. See [starts and restarts](pace_car.md). Another
incident cancels an announced restart. The same pace car supports repeated
cautions.

Each restart defers scripted spins and debris for seven laps of the leader's
progress from the return to green. Pending incidents remain scheduled; they are not
cancelled. Mechanical failures and manual cautions remain possible during this
window. Punctures permit emergency service even while pits are closed.

These are deliberately simplified game rules, not a particular season's
rulebook. Lapped cars retain their physical place in the train unless granted a wave-around. There are no
automatic free-lap awards, double-file restarts or closed-pit time penalties.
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
`--script res://tools/validate_phoenix_caution.gd` checks Phoenix's overlapping
exit zone and a full 27-car caution through restart. Add `-- --rules-only` for
the focused exit-zone tests, including a lap-down player catching the tail.
`--script res://tools/validate_track_cautions.gd` discovers every race-enabled
track. It checks a player under yellow on the racing line, reference line,
inside and outside grooves, and both corridor edges. It also samples across
the racing pavement and follows a real pit departure through the blend line.
Use `-- --rules-only` for this sweep and the AI pit-membership checks. The
report is saved in `user://track_cautions/report.json`. The default run also
drives two AI cars through a caution to green at 30 Hz and saves its report
in `tmp/track_cautions/report.json`.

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

`tools/validate_wave_around.gd` checks blend-line eligibility, player/AI parity,
multi-car grants, no direct lap credits, seeded short-fill planning, physical
AI catch-up, gate-scored lap recovery and a real restart. Use `-- --pit-cycle`
to run both cars through pit service before the wave, or `-- --track=indianapolis`
for the longer-circuit test.
