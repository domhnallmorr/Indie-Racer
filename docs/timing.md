# Practice lap timing

## Indianapolis race access lanes

Race timing gates include a 35 m inward extent at Indianapolis, covering the
authored NorthSlowLane through Turns 3/4 and the full pit-out pavement through
Turns 1/2. These surfaces extend beyond both the normal 20 m gates and the AI
pit-zone corridor. Previously, driving these lanes could miss a checkpoint and
discard a completed race lap. The outward extent and non-race gate widths are
unchanged; ordered checkpoints and height bounds still apply.

`tools/validate_indy_race_scoring.gd` checks 75 scored laps with two pit cycles
at three positions across the actual authored lane surfaces, plus shortcut
rejection. `tools/validate_indy_incident_schedule.gd` checks naturally scheduled
events and cautions with Indy, 200 laps and distance scaling enabled. Race
startup logs include the seed, incident mode, scale and AI schedule for diagnosis.

## Solo qualifying

Qualifying is an attempt-based session, with all entrants including the player
drawn into a shuffled running order using the session seed. The same seed
reproduces the order; a different seed changes the draw. Exact time ties use
this drawn order. Only the active entrant can leave its stall, drive,
or record timing crossings. There is no ten-minute session countdown or pace car.
AI attempts use their normal driving simulation with traffic tactics, drafting
and dirty air disabled.

Each car receives fresh tyres and a fixed low fuel load: six circuit-lap
equivalents, calculated from consumption per metre, capped at the car's normal
tank capacity. This covers pit transit, warm-up, two timed laps and reserve.
Tank capacity and race fuel settings are preserved; fuel adjustments are locked
for qualifying.

Leave the stall through the pit monitor as usual. The first forward finish-line
crossing begins one complete warm-up lap. The next crossing starts timed lap one;
the following two crossings complete timed laps one and two. The grid is ordered
by their unrounded **sum**, with exact ties retaining entrant order. Both laps
must be completed consecutively in the same attempt. Ordered checkpoints remain
mandatory. Reverse crossings, missed checkpoints at the finish, a reset with R,
returning to the garage, fuel exhaustion, or exceeding ten minutes after departure
end the attempt without a qualifying total. Partial attempts rank below all
completed attempts, in entrant order. Waiting for the player's initial departure
does not count against that limit.

After an attempt, the car is cleared directly to its stall before the next car
is released. There is no driven cooldown lap. The TV camera follows each active
AI entrant, both before and after the player's turn.
The HUD shows your place in the running order. Press **F7**, or click the
bottom-left fast-forward button, to toggle **8×** speed during AI attempts.
The simulation still drives every lap, with physics tick cadence increased to
preserve the simulation step size. Fast-forward continues across AI entrants
and automatically returns to normal speed for the player's turn, at session
completion, or when leaving qualifying. Your turn switches to the cockpit;
you can prepare and leave the stall at normal speed.
Press **9** for both timed laps, total,
gap and attempt status; the table scrolls for large fields and narrow windows.
When all entrants finish, the weekend menu shows combined times and the race
uses the resulting grid. Individual laps and attempt status are also retained
in the weekend results. Restarting qualifying starts a fresh set of attempts.

`game/race/qualifying_control.gd` owns release and attempt states;
`game/race/lap_timing.gd` supplies validated, interpolated lap-completion events.
`tools/validate_qualifying.gd` checks rules, UI, saved results and race grid
handoff. `tools/validate_qualifying_live.gd` drives actual AI attempts at the
mile oval, Texas and Indianapolis (run headless with `--fixed-fps 60`).
`tools/validate_qualifying_pit_exit.gd` reproduces the player's Indianapolis pit
exit crossing inside the finish gate's width and verifies that it cannot arm
timing or end the out-lap. Non-race sessions exclude pit-lane gate crossings;
race sessions retain pit-lane scoring. The HUD retains the player's attempt
result or failure reason while the AI runs.

## Practice and race displays

The bottom-right driving panel starts on **Lap Timing**. Hover to reveal its
clickable tabs or use **F1** (Lap Timing), **F2** (Standings), **F3** (Relative),
**F4** (Fuel), **F5** (Tyres) and **F6** (Tyre Loads) to change the display
without interrupting driving. It hides while the full session menu is open and
remembers the selected page when returning to Drive.

Lap Timing shows the current lap, laps to go in a race, position, current time,
last lap and best lap. Practice also shows the session time remaining. Untimed
out-laps show dashes. During a race, the footer compares the last lap to the
driver's best. [Standings](standings.md) shows up to five drivers with the
player highlighted in pale gold. Practice ranks by best lap and races use laps and track progress.
**F3** shows the nearest cars ahead and behind on the circuit, including lapped traffic.
The full field remains available on **9**. Fuel shows live US gallons/litres,
tank capacity, modelled consumption per lap, estimated range and pit service
status. Fuel turns red below three estimated laps remaining.

Press **9** to open/close the Timing screen in the shared race UI. It starts hidden
and works in cockpit and exterior views. Rows show position, driver, best lap,
last lap and completed timed laps. The player row is highlighted.

Practice positions are ordered by fastest best lap, with untimed drivers below
timed drivers. Equal best times retain registration order. These are practice
standings, not physical race positions. Times display minutes:seconds.milliseconds.

The first forward crossing of the painted start/finish line starts a timed lap;
the out-lap is not counted. A completed lap requires forward passage through the
three intermediate gates in order, then start/finish again. Pit-lane travel beside
the finish line cannot trigger it. Crossing backwards cancels the current lap.
R resets the player's active lap while preserving best/last times and completed
laps; the next finish-line crossing begins a fresh attempt.

`content/tracks/mile_oval/ai/timing_gates.json` defines the gates in track-local
metric coordinates. Start/finish is X=61.79594 m on the front straight, matching
the painted stripe. The other gates sit at the middle of each end and backstraight.
Crossing times are interpolated within a physics tick. This is ordered-checkpoint
validation, not comprehensive track-cut or all-wheels track-limit enforcement.

`game/race/lap_timing.gd` owns the results for all three cars; AI route-loop counters
are only driving diagnostics and are not used for official lap timing. Results
freeze when the practice session ends and are cleared by restarting the scene.
The cockpit's separate LAP/TIME placeholders are unchanged; the timing panel is
the live results display. No results persistence or race classification yet.

`tools/validate_timing.gd` tests interpolation, best laps, out-lap handling,
reverse/shortcuts/reset, sorting, key toggling and live AI timed laps. A graphical
run also writes `builds/timing_panel.png` for layout review.
