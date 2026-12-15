# Where the AI can start a pass

The smallest openings at reference pace were at Richmond and Kansas. At Richmond
the formation blend plus three seconds of travel exceeded every available
passing straight. At Kansas the same rule left only 52 metres on the backstretch.
Shorter inside transitions opened 78 metres at Kansas, but neither 22-car
test recorded a completed pass. Keeping the inside lane open through the bends
made the difference in the field tests below.

## Test conditions

Run the headless check from the project root using Godot 4.7 with the native AI
extension available. Add `--track=richmond` or `--track=kansas` after the second
`--` for a single circuit.

```sh
godot --headless --path . --fixed-fps 120 --script res://tools/validate_passing_windows.gd -- --no-telemetry --duels
```

The test resets a driver at each reference point, places the player 20 m ahead
on the racing line and gives the AI a 7 m/s closing speed. It sums the length
of each segment where the driver chooses the player as a target and begins
moving into a passing lane. The values describe **where a move can start** in
this scenario. Traffic, speed differences, tow and the next corner can change
the decision. A wider opening alone does not predict more completed passes.

| Circuit | Before (m/lap) | After (m/lap) | Share of lap after |
|---|---:|---:|---:|
| Atlanta | 185.9 | 185.9 | 7.6% |
| Chicagoland | 238.9 | 238.9 | 10.0% |
| Gateway | 384.0 | 384.0 | 19.4% |
| Homestead | 376.1 | 376.1 | 15.7% |
| Indianapolis | 1,807.9 | 1,807.9 | 45.5% |
| Kansas | 52.0 | 755.1 | 31.3% |
| Kentucky | 205.8 | 205.8 | 8.6% |
| Michigan | 884.2 | 884.2 | 27.5% |
| Mile Oval | 607.9 | 607.9 | 38.5% |
| Nashville | 204.0 | 204.0 | 9.6% |
| Phoenix | 174.0 | 174.0 | 10.8% |
| Pikes Peak | 416.2 | 416.2 | 25.9% |
| Richmond | 0.0 | 72.1 | 6.0% |
| Surfers Paradise | 1,746.1 | 1,746.1 | 39.0% |
| Texas | 648.0 | 648.0 | 27.5% |

## How drivers check for room

Richmond and Kansas set `inside_pass_hold_s` in their track overrides. Before
an inside move the driver reserves the distance to change lanes, the specified
time at current speed and the distance to return. During the move it checks
the remaining transition, a 0.2 s settling allowance and the return. The driver
still checks traffic before merging. Both tracks retain the 3.4 m separation
requirement between the authored lines. Outside approaches and the other
circuits keep their previous clearance calculation.

| Setting | Richmond | Kansas |
|---|---:|---:|
| Full move to the inside | 100 m | 110 m |
| Time reserved to race | 1.0 s | 1.15 s |
| Full return from the inside | 110 m | 140 m |
| Formation release | 180 m | 110 m |
| Following reserve | 12 m | 20 m |

### Kansas

The imported racing line runs into the inside line at both sets of turns and
on the frontstretch. A following driver often gained speed on the backstretch
after the opportunity to pull out had already closed. Reducing the following
reserve to 12 m alone still gave zero recorded passes with seed 42. A smaller
reserve also caused contact in tests against a player holding the racing line.

The first Kansas revision moved the racing line outward where it approached the
inside limit. It targeted 4.2 m of spacing and smoothed that adjustment over an
80 m radius. The closest horizontal spacing was 3.95 m. The two passing limits
and 20 m following reserve stayed in place.
The line change increased the estimated reference lap from 27.331 s to
27.680 s. Subsequent Kansas speed tuning reduced it to 24.217 s. At this
pace the inside window covers 751.1 m (31.2%). The late-start checks
require waiting through corner exit, which can now occur before the
eight-second test ends.

### Kansas with three racing lines

The current builder narrows the lateral sweep of the racing line, leaving
4.2 m on both sides. Kansas marks the outside lane as continuous. The
driver checks its signed outward clearance at every sample before allowing
a pass to continue around the outside of a corner. The turn-in deadline
and traffic clearance checks still apply.

At reference pace the survey selected 450.2 m of inside starts and
374.7 m outside. The 36 straight approaches produced 12 completed passes
after Turn 2 and 6 after Turn 4. All 12 late approaches waited through
the bend. There were no contacts across these 48 cases.

## Moving tests

With `--duels`, the player holds a constant speed on the racing line for eight
seconds. Six starting points per window each use three combinations of initial
gap and closing speed. A pass counts only if the AI records the manoeuvre and
finishes ahead.

| Approach | Original | Inside-line revision | Kansas three-line revision |
|---|---:|---:|---:|
| Richmond, leaving Turn 4 | 0 of 18 | 9 of 18 | — |
| Kansas, leaving Turn 2 | 3 of 18 | 7 of 18 | 12 of 18 |
| Kansas, frontstretch after Turn 4 | 0 of 18 | 6 of 18 | 6 of 18 |

All 66 cases require zero car and wall contacts. The Kansas survey now
requires usable approaches on both sides. Another 12
Kansas cases start about 40 or 80 m before Turns 1 and 3. All require the
driver to wait. Richmond keeps its late-start check.

## Field observations and limits

The field runs use each circuit's 2001 roster, incidents disabled and the
unattended player parked. The 20-car Richmond field recorded two completed
AI passes in each run. At Kansas the test follows the 22 AI cars through
formation and 145 seconds after green. It checks each recorded pass against
the positions and body lengths of the two cars, including moves across the
timing line.

```sh
godot --headless --path . --fixed-fps 120 --script res://tools/validate_kansas_passing.gd -- --no-telemetry --seed=42
godot --headless --path . --fixed-fps 120 --script res://tools/validate_kansas_passing.gd -- --no-telemetry --seed=1234
```

| Kansas seed | Passes with 78 m window | Confirmed passes with revised line | Car contacts | Wall impacts | Road support losses |
|---|---:|---:|---:|---:|---:|
| 42 | 0 | 11 | 0 | 0 | 0 |
| 1234 | 0 | 10 | 0 | 0 | 0 |

In separate position traces of the same scenarios, the passing car was
still at least 8.6 m ahead one second after each of the 21 completions.
Opening only the frontstretch produced one completed pass with seed 42.

Repeating both runs with the same Kansas line after the shared
[queue and commitment changes](racecraft.md) gave the following results.

| Kansas seed | Previous attempts | Previous passes | New attempts | New confirmed passes |
|---|---:|---:|---:|---:|
| 42 | 65 | 11 | 41 | 12 |
| 1234 | 65 | 10 | 53 | 8 |
| Combined | 130 | 21 | 94 | 20 |

Both runs had zero car contacts, wall impacts and road support losses.
The share of recorded attempts that finished rose from 16.2% to 21.3%.
The AI started fewer attempts and completed one fewer pass overall.
The controlled Kansas duels still produced 7 and 6 passes respectively,
and all 12 late starts were rejected.

With the faster Kansas profile the same two fields recorded 6 and 1
confirmed passes respectively, with no contact, wall impacts or loss of
road support. Median personal bests over the 145 s window were 25.95 s
and 25.93 s. Seed 42 previously recorded a 29.61 s median. The controlled
duels retained 7 and 6 passes with no premature attempts.

Raising corner speeds and trimming the straight-line cap brought the
reference lap to 23.766 s and the inside window to 753.1 m (31.3%).
Seeds 42 and 1234 recorded 13 and 9 confirmed passes with median personal
bests of 25.14 s and 25.17 s. Neither field had contact, wall impacts or
loss of road support. The duels produced 12 and 6 passes, with all 12
late approaches waiting through the bend.

The three-line revision produced 15 passes from 31 attempts with seed 42
and 10 from 33 with seed 1234. Median personal bests were 24.99 s and
24.87 s. Relative positions sampled every 0.2 s at the closest longitudinal
gap indicated 20 inside and 5 outside completions. Neither run recorded
car contact, wall impacts or loss of support. Keeping the old requirement
to finish outside passes before turn-in on the same geometry produced
32 completions, all inside, and no successful frontstretch duel.

These are short opening runs. They do not measure pass frequency over a full
race with pit stops and tyre wear.

In a separate stress test the AI started 22 m behind a player travelling
30 m/s slower. Both circuits produced contact with the previous and revised
settings. The passing-window changes do not resolve this extreme closing case.
