# Cockpit race leaders

During a race the top-left HUD shows P1–P3 in race order. **YOU** shows
your whole laps up (+) or down (−) against each driver. **CAR GAP** shows
where that car is on the circuit, in seconds along the shorter arc.
For example, **0L · 0.30 BACK** for P1 means the leader is three tenths
behind you on track. After the pass, **−1L · 0.30 AHEAD** means you need
to catch and pass that car to regain the lap. These are passage gaps,
not predictions of how soon a pass will happen. **~** marks an estimate.

# F2 standings

The driving black box's **F2 / Standings** page shows position, car number,
driver and gap to the player in seconds. Negative gaps mean ahead of the player.
Positive gaps mean behind. The player's row reads **PLAYER** with a gap of
**0.000**. Retired cars read **OUT** and unavailable comparisons show a dash.
Hover over the panel or scroll the standings to replace car numbers with
completed laps and **PIT**, the number of laps since each car's last service.

Race gaps compare interpolated start/finish timestamps for the latest scored lap
both cars have crossed. They stay fixed between crossings. This also measures
lapped cars against the player's crossing of that same lap, rather than
estimating a gap from speed or position. A race reset clears those timestamps.
Practice gaps compare personal best laps; qualifying gaps compare two-lap totals.
Those results also update only when a timed lap finishes.

The five-row window initially follows the player. Use **Up / Down**, the on-screen
buttons, or the mouse wheel over the black box to scroll through the whole field.
Manual scrolling keeps its selected positions as standings refresh.
**Follow Player** or pressing **F2** again restores automatic centering. These controls retain driving
input and do not use the cockpit eye-height keys.

Run `tools/validate_standings_gaps.gd` with Godot's `--headless --script` options
to check measured gaps, crossing updates, reset behavior and standings scrolling.

## F3 Relative

The closest car ahead on the circuit sits immediately above **PLAYER**.
The closest car behind sits immediately below. F3 shows up to three cars
each way, using the shorter distance around the circuit. Position numbers
still show the session standings. Pit-lane traffic and retired cars are excluded.

During a race, blue names and **−1L** mean a lap down on you. Soft red names
and **+1L** mean a lap up. Larger differences show the actual lap count.
Cars on the same lap have neutral names, including when you straddle the line.

Gaps use the same signs as F2. F3 samples track positions while open and
measures how long ago the car ahead passed the trailing car's current location.
A **~** marks a speed-based estimate until enough history is available.
A dash means there is no reliable time yet.

Run `tools/validate_track_relative.gd` to check passes, lapped traffic,
start/finish crossings and the change from estimated to measured times.
