# F2 standings

The driving black box's **F2 / Order** page shows position, driver, gap to the
player in seconds and completed laps. Negative gaps mean ahead of the player;
positive gaps mean behind. The player's row reads **PLAYER**, retired cars read
**OUT**, and unavailable comparisons show a dash.

Race gaps compare interpolated start/finish timestamps for the latest scored lap
both cars have crossed. They stay fixed between crossings. This also measures
lapped cars against the player's crossing of that same lap, rather than
estimating a gap from speed or position. A race reset clears those timestamps.
Practice gaps compare personal best laps; qualifying gaps compare two-lap totals.
Those results also update only when a timed lap finishes.

The five-row window initially follows the player. Use **Up / Down**, the on-screen
buttons, or the mouse wheel over the black box to scroll through the whole field.
Manual scrolling keeps its selected positions as standings refresh.
**Follow Player** restores automatic centering. These controls retain driving
input and do not use the cockpit eye-height keys.

Run `tools/validate_standings_gaps.gd` with Godot's `--headless --script` options
to check measured gaps, crossing updates, reset behavior and standings scrolling.
